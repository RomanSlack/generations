// img0: scene, img1: previous frame. Shake, chroma split, glow, trails, vignette, grain
struct Out { @location(0) hist: vec4f, @location(1) final_: vec4f };
@fragment fn fs(@builtin(position) pos: vec4f) -> Out {
  let f = floor(u.res.z * 60.0);
  let kick = u.audio.x;
  let shake = (vec2f(hash(vec2f(f, 3.0)), hash(vec2f(f, 9.0))) - 0.5) * 0.022 * kick;
  let s = pos.xy / u.res.xy + shake;
  let dir = s - 0.5;
  let ca = dir * u.fx.z * (0.25 + u.audio.w + kick);
  var c = vec3f(textureSampleLevel(img0, samp, s + ca, 0.0).r, textureSampleLevel(img0, samp, s, 0.0).g, textureSampleLevel(img0, samp, s - ca, 0.0).b);
  var g = vec3f(0.0);
  for (var i = 0; i < 24; i++) {
    let a = f32(i) * 2.39996;
    let o = vec2f(cos(a), sin(a)) * sqrt(f32(i) + 0.5) * 0.011 * min(u.res.x, u.res.y) / u.res.xy;
    g += textureSampleLevel(img0, samp, s + o, 0.0).rgb;
  }
  c += (g / 24.0) * u.fx.w * (0.5 + 0.7 * u.audio.y);
  let ps = (pos.xy / u.res.xy - 0.5) * (1.0 - u.fx.y) + 0.5;
  let inside = step(0.0, min(min(ps.x, ps.y), min(1.0 - ps.x, 1.0 - ps.y))); // nothing trails in from off-screen
  let prev = textureSampleLevel(img1, samp, ps, 0.0).rgb * inside;
  c = max(c, prev * u.fx.x);
  var o: Out;
  o.hist = vec4f(min(c, vec3f(1.5)), 1.0);
  let vig = 1.0 - 0.28 * dot(dir, dir) * 2.0;
  let n = hash(pos.xy + f * 17.0) - 0.5;
  o.final_ = vec4f(c * vig + n * 0.055, 1.0);
  return o;
}
