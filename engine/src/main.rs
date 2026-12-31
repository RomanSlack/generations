// Headless GPU renderer: timeline.json + WGSL shaders + audio -> mp4
// vj [timelines/war.json] [--from SEC] [--to SEC] [--size WxH] [--out FILE]
use serde::Deserialize;
use std::{collections::{HashMap, VecDeque}, io::Write, path::{Path, PathBuf}, process::{Command, Stdio}, sync::mpsc, time::Instant};

#[derive(Deserialize)]
struct Timeline { size: [u32; 2], fps: u32, audio: String, bpm: f32, offset: f32, clips: Vec<Clip> }

#[derive(Deserialize)]
struct Clip {
    from: f32, // beats
    to: f32,
    shader: String,
    colors: [String; 5], // [0] is the background ink
    #[serde(default)] params: [f32; 4],
    #[serde(default)] fx: [f32; 4], // trail, trail zoom, chroma, glow
    #[serde(default)] images: Vec<String>, // up to 4, bound as img0..img3
}

#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
struct Uniforms { res: [f32; 4], beat: [f32; 4], audio: [f32; 4], p: [f32; 4], fx: [f32; 4], col: [[f32; 4]; 5] }

const HDR: wgpu::TextureFormat = wgpu::TextureFormat::Rgba16Float;
const LDR: wgpu::TextureFormat = wgpu::TextureFormat::Rgba8Unorm;
const RING: usize = 4;

fn hex(s: &str) -> [f32; 4] {
    let v = u32::from_str_radix(s.trim_start_matches('#'), 16).unwrap_or_else(|_| panic!("bad color {s}"));
    [(v >> 16 & 255) as f32 / 255., (v >> 8 & 255) as f32 / 255., (v & 255) as f32 / 255., 1.]
}

// ---------- audio: per-frame [low, mid, high, hit], each normalised over the whole song ----------
fn biquad(x: &[f32], fc: f32, sr: f32, high: bool) -> Vec<f32> {
    let w = std::f32::consts::TAU * fc / sr;
    let (c, a) = (w.cos(), w.sin() / 2f32.sqrt());
    let (b0, b1) = if high { ((1. + c) / 2., -(1. + c)) } else { ((1. - c) / 2., 1. - c) };
    let (a0, a1, a2) = (1. + a, -2. * c, 1. - a);
    let (mut x1, mut x2, mut y1, mut y2) = (0., 0., 0., 0.);
    x.iter().map(|&v| {
        let y = (b0 * v + b1 * x1 + b0 * x2 - a1 * y1 - a2 * y2) / a0;
        x2 = x1; x1 = v; y2 = y1; y1 = y;
        y
    }).collect()
}

fn audio_features(path: &Path, fps: u32) -> Vec<[f32; 4]> {
    const SR: f32 = 44100.;
    let out = Command::new("ffmpeg").args(["-v", "error", "-i"]).arg(path)
        .args(["-map", "0:a", "-ac", "1", "-ar", "44100", "-f", "f32le", "-"]).output().expect("ffmpeg decode");
    assert!(out.status.success(), "audio decode failed: {}", String::from_utf8_lossy(&out.stderr));
    let x: Vec<f32> = bytemuck::pod_collect_to_vec(&out.stdout);
    let hop = SR / fps as f32;
    let env = |y: Vec<f32>| -> Vec<f32> {
        let e: Vec<f32> = (0..(y.len() as f32 / hop) as usize).map(|i| {
            let w = &y[(i as f32 * hop) as usize..((i + 1) as f32 * hop) as usize];
            (w.iter().map(|v| v * v).sum::<f32>() / w.len() as f32).sqrt()
        }).collect();
        let mut s = e.clone();
        s.sort_by(f32::total_cmp);
        let n = s[s.len() * 995 / 1000].max(1e-6);
        e.iter().map(|v| (v / n).min(1.2)).collect()
    };
    let decay = |e: &[f32], half: f32| -> Vec<f32> {
        let k = 0.5f32.powf(1. / (half * fps as f32));
        let mut h = 0f32;
        e.iter().map(|&v| { h = v.max(h * k); h }).collect()
    };
    let low = env(biquad(&biquad(&x, 120., SR, false), 120., SR, false));
    let mid = env(biquad(&biquad(&x, 300., SR, true), 3000., SR, false));
    let high = env(biquad(&biquad(&x, 5000., SR, true), 5000., SR, true));
    let rise: Vec<f32> = (0..mid.len()).map(|i| if i == 0 { mid[0] } else { (mid[i] - mid[i - 1]).max(0.) }).collect();
    let (low, high, hit) = (decay(&low, 0.05), decay(&high, 0.03), decay(&rise, 0.07));
    let mid = decay(&mid, 0.04);
    (0..low.len()).map(|i| [low[i], mid[i], high[i], hit[i].min(1.)]).collect()
}

// ---------- gpu ----------
struct Gpu { dev: wgpu::Device, q: wgpu::Queue, bgl: wgpu::BindGroupLayout, samp: wgpu::Sampler, ubuf: wgpu::Buffer }

impl Gpu {
    fn new() -> Self {
        let inst = wgpu::Instance::new(&wgpu::InstanceDescriptor { backends: wgpu::Backends::VULKAN, ..Default::default() });
        let ad = pollster::block_on(inst.request_adapter(&wgpu::RequestAdapterOptions {
            power_preference: wgpu::PowerPreference::HighPerformance, ..Default::default() })).expect("no GPU");
        eprintln!("gpu: {}", ad.get_info().name);
        let (dev, q) = pollster::block_on(ad.request_device(&wgpu::DeviceDescriptor {
            required_limits: ad.limits(), ..Default::default() })).expect("device");
        let vis = wgpu::ShaderStages::FRAGMENT;
        let mut e = vec![
            wgpu::BindGroupLayoutEntry { binding: 0, visibility: vis, count: None,
                ty: wgpu::BindingType::Buffer { ty: wgpu::BufferBindingType::Uniform, has_dynamic_offset: false, min_binding_size: None } },
            wgpu::BindGroupLayoutEntry { binding: 1, visibility: vis, count: None,
                ty: wgpu::BindingType::Sampler(wgpu::SamplerBindingType::Filtering) }];
        e.extend((2..6).map(|b| wgpu::BindGroupLayoutEntry { binding: b, visibility: vis, count: None,
            ty: wgpu::BindingType::Texture { sample_type: wgpu::TextureSampleType::Float { filterable: true },
                view_dimension: wgpu::TextureViewDimension::D2, multisampled: false } }));
        let bgl = dev.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor { label: None, entries: &e });
        let m = wgpu::AddressMode::MirrorRepeat;
        let samp = dev.create_sampler(&wgpu::SamplerDescriptor { address_mode_u: m, address_mode_v: m,
            mag_filter: wgpu::FilterMode::Linear, min_filter: wgpu::FilterMode::Linear, ..Default::default() });
        let ubuf = dev.create_buffer(&wgpu::BufferDescriptor { label: None, size: size_of::<Uniforms>() as u64,
            usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST, mapped_at_creation: false });
        Gpu { dev, q, bgl, samp, ubuf }
    }
    fn tex(&self, w: u32, h: u32, format: wgpu::TextureFormat) -> wgpu::Texture {
        use wgpu::TextureUsages as U;
        self.dev.create_texture(&wgpu::TextureDescriptor { label: None, mip_level_count: 1, sample_count: 1, format, view_formats: &[],
            size: wgpu::Extent3d { width: w, height: h, depth_or_array_layers: 1 }, dimension: wgpu::TextureDimension::D2,
            usage: U::TEXTURE_BINDING | U::RENDER_ATTACHMENT | U::COPY_SRC | U::COPY_DST })
    }
    fn image(&self, path: &Path) -> wgpu::TextureView {
        let im = image::open(path).unwrap_or_else(|e| panic!("{}: {e}", path.display())).to_rgba8();
        let t = self.tex(im.width(), im.height(), LDR);
        self.q.write_texture(t.as_image_copy(), &im, wgpu::TexelCopyBufferLayout {
            offset: 0, bytes_per_row: Some(4 * im.width()), rows_per_image: None }, t.size());
        t.create_view(&Default::default())
    }
    fn bind(&self, views: [&wgpu::TextureView; 4]) -> wgpu::BindGroup {
        let mut e = vec![wgpu::BindGroupEntry { binding: 0, resource: self.ubuf.as_entire_binding() },
            wgpu::BindGroupEntry { binding: 1, resource: wgpu::BindingResource::Sampler(&self.samp) }];
        e.extend(views.iter().enumerate().map(|(i, v)| wgpu::BindGroupEntry { binding: i as u32 + 2, resource: wgpu::BindingResource::TextureView(v) }));
        self.dev.create_bind_group(&wgpu::BindGroupDescriptor { label: None, layout: &self.bgl, entries: &e })
    }
    fn pipeline(&self, dir: &Path, name: &str, targets: &[wgpu::TextureFormat]) -> wgpu::RenderPipeline {
        let read = |n: &str| std::fs::read_to_string(dir.join(n)).unwrap_or_else(|e| panic!("shaders/{n}: {e}"));
        let mut src = read("common.wgsl") + &read(&format!("{name}.wgsl"));
        if targets.len() == 1 { src += "\n@fragment fn fs(@builtin(position) p: vec4f) -> @location(0) vec4f { return vec4f(scene(to_uv(p.xy)), 1.0); }\n"; }
        let m = self.dev.create_shader_module(wgpu::ShaderModuleDescriptor { label: Some(name), source: wgpu::ShaderSource::Wgsl(src.into()) });
        let layout = self.dev.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor { label: None, bind_group_layouts: &[&self.bgl], push_constant_ranges: &[] });
        let t: Vec<_> = targets.iter().map(|&f| Some(wgpu::ColorTargetState::from(f))).collect();
        self.dev.create_render_pipeline(&wgpu::RenderPipelineDescriptor { label: Some(name), layout: Some(&layout),
            vertex: wgpu::VertexState { module: &m, entry_point: Some("vs"), compilation_options: Default::default(), buffers: &[] },
            fragment: Some(wgpu::FragmentState { module: &m, entry_point: Some("fs"), compilation_options: Default::default(), targets: &t }),
            primitive: Default::default(), depth_stencil: None, multisample: Default::default(), multiview: None, cache: None })
    }
}

fn pass(enc: &mut wgpu::CommandEncoder, pipe: &wgpu::RenderPipeline, bg: &wgpu::BindGroup, outs: &[&wgpu::TextureView]) {
    let at: Vec<_> = outs.iter().map(|v| Some(wgpu::RenderPassColorAttachment { view: v, depth_slice: None, resolve_target: None,
        ops: wgpu::Operations { load: wgpu::LoadOp::Clear(wgpu::Color::BLACK), store: wgpu::StoreOp::Store } })).collect();
    let mut p = enc.begin_render_pass(&wgpu::RenderPassDescriptor { color_attachments: &at, ..Default::default() });
    p.set_pipeline(pipe);
    p.set_bind_group(0, bg, &[]);
    p.draw(0..3, 0..1);
}

fn main() {
    let (mut tl_path, mut from, mut to, mut size, mut out) = (PathBuf::from("timelines/war.json"), 0f32, None::<f32>, None::<[u32; 2]>, PathBuf::from("out/preview.mp4"));
    let mut args = std::env::args().skip(1);
    while let Some(a) = args.next() {
        let mut val = || args.next().unwrap_or_else(|| panic!("{a} needs a value"));
        match a.as_str() {
            "--from" => from = val().parse().expect("--from seconds"),
            "--to" => to = Some(val().parse().expect("--to seconds")),
            "--out" => out = val().into(),
            "--size" => { let v = val(); let (w, h) = v.split_once('x').expect("--size WxH"); size = Some([w.parse().unwrap(), h.parse().unwrap()]) }
            _ => tl_path = a.into(),
        }
    }
    let tl: Timeline = serde_json::from_str(&std::fs::read_to_string(&tl_path).expect("timeline")).expect("timeline.json");
    let root = PathBuf::from("."); // render.sh runs from the repo root
    let [w, h] = size.unwrap_or(tl.size);
    let fps = tl.fps as f32;
    let sec = |b: f32| tl.offset + b * 60. / tl.bpm;
    let to = to.unwrap_or_else(|| sec(tl.clips.last().unwrap().to));
    let (f0, f1) = ((from * fps).round() as usize, (to * fps).round() as usize);

    let audio_path = root.join(&tl.audio);
    let feats = audio_features(&audio_path, tl.fps);
    let g = Gpu::new();
    let shaders = root.join("shaders");
    let mut pipes = HashMap::new();
    for c in &tl.clips { pipes.entry(c.shader.clone()).or_insert_with(|| g.pipeline(&shaders, &c.shader, &[HDR])); }
    let post = g.pipeline(&shaders, "post", &[HDR, LDR]);

    let view = |t: &wgpu::Texture| t.create_view(&Default::default());
    let blank = view(&g.tex(1, 1, LDR));
    let mut images = HashMap::new();
    for i in tl.clips.iter().flat_map(|c| &c.images) { images.entry(i.clone()).or_insert_with(|| g.image(&root.join(i))); }
    let clip_bg: Vec<_> = tl.clips.iter().map(|c| {
        let v = |i: usize| c.images.get(i).map_or(&blank, |n| &images[n]);
        g.bind([v(0), v(1), v(2), v(3)])
    }).collect();
    let scene = view(&g.tex(w, h, HDR));
    let hist = [view(&g.tex(w, h, HDR)), view(&g.tex(w, h, HDR))];
    let final_tex = g.tex(w, h, LDR);
    let final_view = view(&final_tex);
    let post_bg = [g.bind([&scene, &hist[1], &blank, &blank]), g.bind([&scene, &hist[0], &blank, &blank])];

    let stride = (w * 4).next_multiple_of(256);
    let bufs: Vec<_> = (0..RING).map(|_| g.dev.create_buffer(&wgpu::BufferDescriptor { label: None, size: (stride * h) as u64,
        usage: wgpu::BufferUsages::COPY_DST | wgpu::BufferUsages::MAP_READ, mapped_at_creation: false })).collect();

    let mut ff = Command::new("ffmpeg").args(["-v", "error", "-y", "-filter_threads", "8", "-f", "rawvideo", "-pix_fmt", "rgba"])
        .args(["-s", &format!("{w}x{h}"), "-r", &tl.fps.to_string(), "-i", "-"])
        .args(["-ss", &(f0 as f32 / fps).to_string(), "-t", &((f1 - f0) as f32 / fps).to_string(), "-i"]).arg(&audio_path)
        .args(["-map", "0:v", "-map", "1:a", "-vf", "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p"])
        .args(["-c:v", "h264_nvenc", "-preset", "p4", "-rc", "vbr", "-cq", "24", "-b:v", "0"])
        .args(["-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv"])
        .args(["-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart"]).arg(&out)
        .stdin(Stdio::piped()).spawn().expect("ffmpeg");
    let mut pipe = ff.stdin.take().unwrap();
    let (tx, rx) = mpsc::sync_channel::<Vec<u8>>(8);
    let writer = std::thread::spawn(move || for f in rx { pipe.write_all(&f).expect("ffmpeg pipe closed"); });

    let start = Instant::now();
    let mut queue: VecDeque<(usize, wgpu::SubmissionIndex)> = VecDeque::new();
    let drain = |(b, idx): (usize, wgpu::SubmissionIndex)| {
        let s = bufs[b].slice(..);
        s.map_async(wgpu::MapMode::Read, |r| r.expect("map"));
        g.dev.poll(wgpu::PollType::Wait { submission_index: Some(idx), timeout: None }).expect("poll");
        let mut px = Vec::with_capacity((w * h * 4) as usize);
        for r in s.get_mapped_range().chunks(stride as usize) { px.extend_from_slice(&r[..(w * 4) as usize]); }
        bufs[b].unmap();
        tx.send(px).expect("writer died");
    };
    for f in f0..f1 {
        let t = f as f32 / fps;
        let beat = (t - tl.offset) * tl.bpm / 60.;
        let ci = tl.clips.iter().rposition(|c| beat >= c.from).unwrap_or(0);
        let c = &tl.clips[ci];
        let len = c.to - c.from;
        let u = Uniforms { res: [w as f32, h as f32, t, 1. / fps], beat: [beat, beat - c.from, ((beat - c.from) / len).clamp(0., 1.), len],
            audio: feats.get(f).copied().unwrap_or_default(), p: c.params, fx: c.fx, col: std::array::from_fn(|i| hex(&c.colors[i])) };
        g.q.write_buffer(&g.ubuf, 0, bytemuck::bytes_of(&u));
        let mut enc = g.dev.create_command_encoder(&Default::default());
        pass(&mut enc, &pipes[&c.shader], &clip_bg[ci], &[&scene]);
        pass(&mut enc, &post, &post_bg[f % 2], &[&hist[f % 2], &final_view]);
        if queue.len() == RING { drain(queue.pop_front().unwrap()); }
        enc.copy_texture_to_buffer(final_tex.as_image_copy(), wgpu::TexelCopyBufferInfo { buffer: &bufs[f % RING],
            layout: wgpu::TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(stride), rows_per_image: None } }, final_tex.size());
        queue.push_back((f % RING, g.q.submit([enc.finish()])));
    }
    while let Some(x) = queue.pop_front() { drain(x); }
    drop(tx);
    writer.join().unwrap();
    assert!(ff.wait().unwrap().success(), "ffmpeg failed");
    let s = start.elapsed().as_secs_f32();
    eprintln!("{} frames {w}x{h} in {s:.1}s ({:.0} fps, {:.1}x realtime) -> {}", f1 - f0, (f1 - f0) as f32 / s, (f1 - f0) as f32 / fps / s, out.display());
}
