// WAR: one 3D mountain, several shots. p.x picks the shot:
// 0 artillery  1 flyover  2 recon map  3 barrage  4 grenade  5 flashbang  6 shell shock  7 climb  8 charge  9 detonation
// p.y: variant / seed (map: 1 = paper white). colors: [ink, ivory, orange, -, -]

// ---------- terrain ----------
fn noised(x: vec2f) -> vec3f {
  let i = floor(x); let f = fract(x);
  let w = f * f * (3.0 - 2.0 * f); let dw = 6.0 * f * (1.0 - f);
  let a = hash(i); let b = hash(i + vec2f(1.0, 0.0)); let c = hash(i + vec2f(0.0, 1.0)); let d = hash(i + 1.0);
  let k = a - b - c + d;
  return vec3f(a + (b - a) * w.x + (c - a) * w.y + k * w.x * w.y, dw * (vec2f(b - a, c - a) + k * w.yx));
}
fn H(p: vec2f, oct: i32) -> f32 {
  var q = p * 0.95 + vec2f(41.3, 17.7); var a = 0.0; var b = 1.0; var d = vec2f(0.0);
  for (var i = 0; i < oct; i++) {
    let n = noised(q); d += n.yz; a += b * n.x / (1.0 + dot(d, d)); b *= 0.5;
    q = mat2x2f(1.6, 1.2, -1.2, 1.6) * q;
  }
  let r = length(p); let ang = atan2(p.y, p.x);
  let rr = r * (1.0 + 0.20 * sin(ang * 3.0 + 1.0 + r) + 0.10 * sin(ang * 7.0 - 2.0 * r));
  return 0.62 * a + 2.0 * pow(max(0.0, 1.0 - rr / 2.9), 1.5);
}
fn summit() -> vec3f { return vec3f(0.0, H(vec2f(0.0), 7), 0.0); }
fn trace(ro: vec3f, rd: vec3f) -> f32 {
  var t = 0.03;
  for (var i = 0; i < 150; i++) {
    let p = ro + rd * t;
    if (t > 20.0 || (rd.y > 0.0 && p.y > 3.4)) { return -1.0; }
    let d = p.y - H(p.xz, 6);
    if (d < 0.0008 * t) { return t; }
    t += max(d * 0.42, 0.0015 * t);
  }
  return t;
}
fn normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(max(0.0012 * t, 0.0008), 0.0);
  return normalize(vec3f(H(p.xz - e.xy, 9) - H(p.xz + e.xy, 9), 2.0 * e.x, H(p.xz - e.yx, 9) - H(p.xz + e.yx, 9)));
}
fn shadow(p: vec3f, lp: vec3f) -> f32 {
  let v = lp - p; let L = length(v); let d = v / L; var t = 0.03; var s = 1.0;
  for (var i = 0; i < 26; i++) {
    if (t > L) { break; }
    let q = p + d * t; let g = q.y - H(q.xz, 5);
    s = min(s, 14.0 * g / t); if (s < 0.0) { break; }
    t += clamp(g * 0.7, 0.03, 0.4);
  }
  return clamp(s, 0.0, 1.0);
}
fn fbm(p0: vec2f) -> f32 {
  var p = p0; var s = 0.0; var a = 0.55;
  for (var i = 0; i < 5; i++) { s += a * noise(p); p = rot(0.6) * p * 2.03 + 7.1; a *= 0.48; }
  return s;
}

// ---------- the Claude starburst, as a solid object ----------
// signed distance to the mark (1 unit wide, centred, y up), from assets/claude_sdf.png in img0
fn texel(i: vec2i) -> f32 { let c = textureLoad(img0, clamp(i, vec2i(0), vec2i(511)), 0).rg; return (c.r * 65280.0 + c.g * 255.0) / 65535.0 - 0.5; }
fn mark(p: vec2f) -> f32 {
  let q = clamp(p, vec2f(-0.74), vec2f(0.74)); let x = (vec2f(q.x, -q.y) / 1.5 + 0.5) * 512.0 - 0.5;
  let i = vec2i(floor(x)); let f = fract(x);
  return mix(mix(texel(i), texel(i + vec2i(1, 0)), f.x), mix(texel(i + vec2i(0, 1)), texel(i + 1), f.x), f.y) + length(p - q);
}
var<private> LC: vec3f = vec3f(0.0, -99.0, 0.0); // centre
var<private> LX: vec3f = vec3f(1.0, 0.0, 0.0);
var<private> LZ: vec3f = vec3f(0.0, 0.0, 1.0);
var<private> LS: f32 = 1.0;  // width in world units
var<private> LE: f32 = 0.0;  // orange emission
var<private> LH: f32 = 0.0;  // white heat
fn mark3(q: vec3f) -> f32 { let d = vec2f(mark(q.xy), abs(q.z) - 0.055); return length(max(d, vec2f(0.0))) + min(max(d.x, d.y), 0.0) - 0.003; }
fn mark_local(p: vec3f) -> vec3f { let v = p - LC; return vec3f(dot(v, LX), v.y, dot(v, LZ)) / LS; }
fn mark_trace(ro: vec3f, rd: vec3f) -> f32 {
  let oc = ro - LC; let b = dot(oc, rd); let h = b * b - dot(oc, oc) + 0.42 * LS * LS;
  if (h < 0.0 || -b + sqrt(h) < 0.0) { return -1.0; }
  var t = max(-b - sqrt(h), 0.01); let end = -b + sqrt(h);
  for (var i = 0; i < 70; i++) {
    let d = mark3(mark_local(ro + rd * t)) * LS;
    if (d < 0.0004 * t) { return t; }
    t += d; if (t > end) { break; }
  }
  return -1.0;
}
fn mark_shade(ro: vec3f, rd: vec3f, t: f32, l: Light) -> vec2f {
  let p = ro + rd * t; let q = mark_local(p); let h = vec2f(0.003, 0.0);
  let nl = normalize(vec3f(mark3(q + h.xyy) - mark3(q - h.xyy), mark3(q + h.yxy) - mark3(q - h.yxy), mark3(q + h.yyx) - mark3(q - h.yyx)));
  let n = nl.x * LX + nl.y * vec3f(0.0, 1.0, 0.0) + nl.z * LZ;
  let v = l.p - p; let ld = normalize(v); let I = l.i * 4.0 / (1.0 + 0.35 * dot(v, v));
  let grain = 0.75 + 0.5 * noise(vec2f(q.x * 9.0 + q.y * 5.0, q.y * 160.0)); // brushed metal
  let fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
  var c = vec2f(0.012 + I * (0.10 * max(dot(n, ld), 0.0) + 1.2 * pow(max(dot(n, normalize(ld - rd)), 0.0), 24.0)) * grain + 0.25 * fres * (0.2 + I), 0.0);
  if (abs(nl.z) > 0.6) {
    let rim = exp(mark(q.xy) * 110.0); // hot along every edge
    let core = 0.62 + 0.38 * fbm(q.xy * 7.0 + vec2f(0.0, -0.25 * u.res.z));
    c.y = LE * (0.72 * core * (0.8 + 0.2 * grain) + 0.35 * rim); c.x += LE * 0.9 * rim * rim;
  } else { c.y = LE * 0.55 * exp(-(q.z + 0.055) * 16.0); } // light bleeding down the sides from the front
  return mix(c, vec2f(3.0 - 2.4 * step(abs(nl.z), 0.6), 0.25), LH);
}

// ---------- camera and light ----------
struct Cam { ro: vec3f, r: vec3f, u: vec3f, f: vec3f, z: f32 };
fn look(ro0: vec3f, ta: vec3f, z: f32) -> Cam {
  var ro = ro0; ro.y = max(ro.y, H(ro.xz, 5) + 0.16);
  let f = normalize(ta - ro); let r = normalize(cross(vec3f(0.0, 1.0, 0.0), f));
  return Cam(ro, r, cross(f, r), f, z);
}
fn ray(c: Cam, uv: vec2f) -> vec3f { return normalize(uv.x * c.r + uv.y * c.u + c.z * c.f); }
fn proj(c: Cam, p: vec3f) -> vec2f { let v = p - c.ro; return vec2f(dot(v, c.r), dot(v, c.u)) * c.z / max(dot(v, c.f), 0.01); }
struct Light { p: vec3f, i: f32, o: f32 }; // position, white intensity, orange intensity

// returns (white, orange, distance or -1)
fn world(ro: vec3f, rd: vec3f, l: Light, amb: f32, day: f32) -> vec3f {
  let t = trace(ro, rd);
  let ld = normalize(l.p - ro);
  let g = pow(max(dot(rd, ld), 0.0), 18.0) + 0.18 * pow(max(dot(rd, ld), 0.0), 3.0);
  let cl = fbm(rd.xz / (abs(rd.y) + 0.22) * 1.6 + vec2f(u.res.z * 0.06, 0.0));
  var sky = vec2f(0.012 + cl * cl * (0.05 + l.i * g * 2.4), cl * cl * l.o * g * 1.6);
  sky.x = mix(sky.x, 1.5 - 1.3 * cl * cl, day);
  sky.y += cl * cl * LE * 0.55 * pow(max(dot(rd, normalize(LC - ro)), 0.0), 40.0);
  let tm = mark_trace(ro, rd);
  if (tm > 0.0 && (t < 0.0 || tm < t)) { return vec3f(mix(mark_shade(ro, rd, tm, l), vec2f(0.95, 0.0), day * 0.35), tm); }
  if (t < 0.0) { return vec3f(sky, -1.0); }
  let p = ro + rd * t; let n = normal(p, t);
  let v = l.p - p; let dl = length(v);
  let lam = max(dot(n, v / dl), 0.0);
  var s = 0.0; if (lam > 0.0 && l.i + l.o > 0.01) { s = shadow(p + n * 0.01, l.p); }
  let snow = smoothstep(0.50, 0.72, n.y + 0.25 * (noise(p.xz * 14.0) - 0.5) + 0.05 * p.y);
  let alb = mix(0.05, 0.95, snow);
  let e = lam * s * 5.0 / (1.0 + 0.35 * dl * dl);
  let a = amb * (0.35 + 0.65 * n.y);
  var c = vec2f(alb * (l.i * e + a), (alb + 0.12) * l.o * e);
  if (LE > 0.01) {
    let g0 = LC - LZ * 0.55 * LS; let gv = g0 - p; let gd = length(gv); let gl = max(dot(n, gv / gd), 0.0);
    if (gl > 0.0 && gd < 5.0) { c.y += (alb + 0.10) * LE * gl * shadow(p + n * 0.01, g0) * 1.5 / (1.0 + 2.2 * gd * gd); }
  }
  let fog = 1.0 - exp(-t * t * mix(0.006, 0.030, day));
  c = mix(c, vec2f(mix(0.012 + 0.35 * l.i * g, 0.95, day), 0.3 * l.o * g), fog);
  return vec3f(c, t);
}
// put the mark over the summit, facing the camera with a yaw offset
fn place(c: Cam, yaw: f32, size: f32) {
  let f = normalize(vec3f(c.f.x, 0.0, c.f.z));
  LX = cos(yaw) * c.r + sin(yaw) * f; LZ = -sin(yaw) * c.r + cos(yaw) * f;
  LS = 0.95 * size; LC = summit() + vec3f(0.0, 0.475 * size + 0.05 + 0.012 * sin(u.res.z * 1.7), 0.0);
}
// volumetric shafts and halo thrown by the mark
fn shafts(c: Cam, uv: vec2f) -> f32 {
  let pc = proj(c, LC); let R = length(uv - pc);
  if (R > 2.2 || dot(LC - c.ro, c.f) < 0.1) { return 0.0; }
  var s = 0.0; var w = 1.0; var tot = 0.0; let j = hash(uv * 731.0 + u.res.z);
  var halo = 0.0;
  for (var i = 0; i < 22; i++) {
    let rd = ray(c, mix(uv, pc, (f32(i) + j) / 22.0 * 0.92));
    let tt = dot(LC - c.ro, LZ) / dot(rd, LZ); let q = mark_local(c.ro + rd * tt);
    let d = mark(q.xy); if (i == 0) { halo = exp(-max(d, 0.0) * 7.0); }
    s += w * smoothstep(0.015, -0.015, d); tot += w; w *= 0.93;
  }
  let sz = LS * c.z / dot(LC - c.ro, c.f);
  let a = atan2(uv.y - pc.y, uv.x - pc.x);
  let streak = 0.55 + 0.9 * noise(vec2f(a * 14.0, u.res.z * 0.7));
  return s / tot * streak * exp(-R / sz * 0.9) * 1.5 * smoothstep(-0.02, 0.05, -log(halo) / 7.0 + 0.02) + halo * 0.24;
}
fn comp(c: vec2f) -> vec3f {
  let w = pow(1.0 - exp(-1.9 * max(c.x, 0.0)), 1.12);
  return mix(ink(), pal(0.0), w) * (1.0 - 0.6 * clamp(c.y, 0.0, 1.0)) + pal(1.0) * min(c.y, 1.05);
}
fn h3(k: f32, s: f32) -> vec3f { return vec3f(hash(vec2f(k, s)), hash(vec2f(k, s + 31.0)), hash(vec2f(k, s + 57.0))); }

// ---------- war stuff ----------
fn segd(p: vec2f, a: vec2f, b: vec2f) -> f32 { let v = b - a; return length(p - a - v * clamp(dot(p - a, v) / dot(v, v), 0.0, 1.0)); }
fn tracers(uv: vec2f, n: i32, seed: f32) -> f32 {
  var o = 0.0;
  for (var i = 0; i < n; i++) {
    let ph = u.beat.x * 0.75 + f32(i) * 0.137; let k = floor(ph); let a = fract(ph);
    let r = h3(k + f32(i) * 13.0, seed);
    let side = select(-1.0, 1.0, r.x > 0.5);
    let o0 = vec2f(side * (1.2 + r.y), -0.9 + 0.5 * r.z);
    let v = vec2f(-side * (1.6 + r.z), 1.0 + 0.9 * r.y);
    let s1 = a * 2.0; let s0 = max(s1 - 0.16, 0.0); let gr = vec2f(0.0, -0.32);
    let d = segd(uv, o0 + v * s0 + gr * s0 * s0, o0 + v * s1 + gr * s1 * s1);
    o += fill(d - 0.0035) + 0.25 * exp(-d * 60.0);
  }
  return o;
}
// expanding smoke ball standing in the 3D scene: (white, orange, cover)
fn burst(ro: vec3f, rd: vec3f, t: f32, p: vec3f, age: f32, size: f32) -> vec3f {
  let tc = dot(p - ro, rd);
  if (age < 0.0 || tc < 0.0 || (t > 0.0 && tc > t + size * 0.8)) { return vec3f(0.0); }
  let R = size * (1.0 - exp(-3.2 * age)) + 0.02;
  let q = (ro + rd * tc - p - vec3f(0.0, R * 0.55 + 0.05 * age, 0.0)) / R;
  let r = length(q * vec3f(1.0, 0.75, 1.0));
  let side = normalize(vec3f(rd.z, 0.0, -rd.x));
  let n = fbm(vec2f(dot(q, side), q.y) * 2.4 + p.xz * 9.0 - vec2f(0.0, 0.8 * age));
  let cover = smoothstep(0.12, 0.55, (1.0 - r) + (n - 0.52) * 1.5) * smoothstep(1.0, 0.65, r) * exp(-0.55 * age);
  let hot = exp(-3.0 * age);
  return vec3f(n * n * 1.1 + 2.5 * hot * (1.0 - r), smoothstep(0.75, 0.2, r + n * 0.3) * exp(-1.3 * age) * 0.9, cover);
}
fn beam(ro: vec3f, rd: vec3f, t: f32, s: vec3f, d: vec3f, w: f32) -> f32 {
  let w0 = ro - s; let b = dot(rd, d); let e = dot(d, w0); let k = dot(rd, w0); let den = max(1.0 - b * b, 1e-4);
  let tr = (b * e - k) / den; let sb = (e - b * k) / den;
  if (tr < 0.0 || sb < 0.0 || (t > 0.0 && tr > t)) { return 0.0; }
  let x = length(w0 + rd * tr - d * sb) / (w * (0.3 + sb));
  return exp(-x * x) * 0.5 / (0.6 + 0.5 * sb);
}
fn ash(uv0: vec2f, v: vec2f, scale: f32) -> f32 {
  var o = 0.0;
  for (var i = 0; i < 3; i++) {
    let s = scale * (1.0 + 0.7 * f32(i));
    let uv = (uv0 - v * u.res.z * (1.0 - 0.22 * f32(i))) * s + f32(i) * 19.0;
    let id = floor(uv); let r = h3(id.x + id.y * 57.0, f32(i));
    let q = fract(uv) - 0.5 - (r.xy - 0.5) * 0.7 - 0.12 * vec2f(sin(u.res.z * 3.0 + r.z * 40.0), 0.0);
    o += smoothstep(0.09 * r.z + 0.02, 0.0, length(q)) * step(0.45, r.x);
  }
  return o;
}

// ---------- shots ----------
fn artillery(uv: vec2f) -> vec3f {
  let b = u.beat.x; let k = floor(b); let a = fract(b); let S = summit(); let cut = floor(u.beat.y / 4.0);
  var c = look(vec3f(0.9 - 0.02 * b, 1.0, -6.2 + 0.05 * b), S - vec3f(0.0, 0.75, 0.0), 1.9);
  if (cut == 1.0) { c = look(vec3f(-4.4 + 0.05 * b, 0.9, -2.6), S - vec3f(0.0, 0.55, 0.0), 2.0); }
  if (cut == 2.0) { c = look(vec3f(2.3, 1.5, -2.6 + 0.06 * b), S - vec3f(0.0, 0.25, 0.0), 1.9); }
  let r = h3(k, 3.0); let back = step(0.5, fract(k * 0.5) + 0.01); // alternate: silhouette, then reveal the face
  let sd = select(-1.0, 1.0, r.x > 0.5);
  let lp = mix(c.ro + c.r * sd * (2.2 + r.y) + c.u * 1.3 + c.f * 2.4, S + c.f * 1.8 + c.r * sd * (0.6 + 1.6 * r.y) - vec3f(0.0, 0.5, 0.0), back);
  let I = exp(-4.2 * a) * mix(1.3, 2.6, back) * (0.6 + 0.4 * smoothstep(0.0, 6.0, b));
  place(c, (hash(vec2f(cut, 4.0)) - 0.5) * 0.9 + 0.02 * b, 1.0);
  LE = smoothstep(0.0, 7.0, b + 0.8) * (0.55 + 0.65 * exp(-3.0 * a));
  let us = uv + (r.xy - 0.5) * 0.03 * exp(-8.0 * a);
  let rd = ray(c, us);
  let w = world(c.ro, rd, Light(lp, I, 0.0), 0.022, 0.0);
  var o = w.y;
  if (w.z < 0.0) { o += tracers(uv, i32(clamp(b - 5.0, 0.0, 7.0)), 5.0); }
  o += LE * shafts(c, us);
  return comp(vec2f(w.x, o));
}
fn flyover(uv0: vec2f) -> vec3f {
  let b = u.beat.x; let s = mix(b, snap(b), 0.55) * 0.62;
  let ang = 2.6 + s * 0.42; let R = 3.4 - 0.10 * s;
  let at = vec2f(cos(ang), sin(ang)) * R; let nx = vec2f(cos(ang + 0.45), sin(ang + 0.45)) * (R - 0.25);
  var g = 0.0; for (var i = 0; i < 5; i++) { g = max(g, H(mix(at, nx, f32(i) * 0.25), 4)); }
  let c = look(vec3f(at.x, g + 0.16, at.y), vec3f(nx.x, g + 0.02, nx.y), 1.15);
  let a = fract(b); let k = floor(b); let r = h3(k, 8.0);
  let uv = rot(-0.38 + 0.12 * sin(b * 0.8)) * uv0 + (r.xy - 0.5) * 0.05 * exp(-7.0 * a);
  let rd = ray(c, uv);
  place(c, 0.3, 1.0); LE = 0.6 + 0.6 * exp(-3.0 * a);
  let q = nx * 0.82; let P = vec3f(q.x, H(q, 5) + 0.05, q.y);
  let w = world(c.ro, rd, Light(P + vec3f(0.0, 0.9, 0.0), 0.35 + 1.7 * exp(-3.5 * a), 0.0), 0.05, 0.0);
  let bu = burst(c.ro, rd, w.z, P, a * 1.4, 0.42);
  var o = vec2f(mix(w.x, bu.x, bu.z), mix(w.y, bu.y, bu.z));
  o.y += tracers(uv0, 12, 9.0) + LE * shafts(c, uv);
  return comp(o);
}
fn recon(uv0: vec2f) -> vec3f {
  let b = u.beat.x; let k = floor(b); let a = fract(b);
  let zoom = 2.6 * pow(0.80, snap(u.beat.y));
  let uv = rot(0.5 + 0.10 * snap(u.beat.y)) * uv0; let p = uv * zoom;
  let v = H(p, 6) * 16.0; let fw = max(fwidth(v), 1e-4);
  let minor = 1.0 - smoothstep(0.6, 1.6, (0.5 - abs(fract(v) - 0.5)) / fw);
  let v5 = v / 4.0; let major = 1.0 - smoothstep(1.2, 2.4, (0.5 - abs(fract(v5) - 0.5)) / max(fwidth(v5), 1e-4));
  let hatch = step(0.62, fract((uv0.x + uv0.y) * 46.0)) * step(28.0, v) * 0.5;
  let gr = abs(fract(uv0 * 2.0) - 0.5); let grid = fill((0.5 - max(gr.x, gr.y)) * 0.5 - 0.0008) * 0.35;
  var L = max(max(minor * 0.55, major), max(hatch, grid));
  var o = 0.0;
  for (var i = 0; i < 6; i++) {
    let kk = k - f32(i); if (kk < b - u.beat.y - 0.5) { continue; }
    let r = h3(kk, 21.0); let q = (r.xy - 0.5) * 1.5 * (1.0 - u.p.y); let age = b - kk;
    let T = rot(-0.5 - 0.10 * snap(u.beat.y)) * (q / zoom * 1.4); let d = uv0 - T;
    o = max(o, fill(length(d) - 0.022));
    o = max(o, fill(abs(length(d) - 0.55 * (1.0 - exp(-3.0 * age))) - 0.010 * exp(-1.2 * age)) * exp(-0.8 * age));
    if (i == 0) { o = max(o, fill(min(abs(d.x), abs(d.y)) - 0.0030) * step(0.06, length(d))); }
  }
  let md = mark(uv0 / 0.42) * 0.42;
  L *= smoothstep(0.015, 0.05, md); o *= smoothstep(0.012, 0.03, md);
  o = max(o, max(fill(md), (0.55 - 0.3 * u.p.y) * exp(-max(md, 0.0) * 16.0) * (0.4 + 0.6 * exp(-3.0 * a))));
  let paper = mix(L, 1.0 - L, u.p.y);
  return mix(mix(ink(), pal(0.0), paper), pal(1.0), o);
}
fn barrage(uv0: vec2f) -> vec3f {
  let b = u.beat.x; let k = floor(b); let a = fract(b); let S = summit();
  let r = h3(k, 40.0 + u.p.y); // new camera every beat
  let ang = r.x * TAU; let R = 1.9 + 1.7 * r.y;
  let c = look(vec3f(cos(ang) * R, 0.7 + 1.3 * r.z, sin(ang) * R), S * vec3f(1.0, 0.86 + 0.16 * r.y, 1.0), 1.35 + 0.25 * a);
  let uv = rot((r.z - 0.5) * 0.7) * uv0 + (h3(floor(u.res.z * 30.0), 2.0).xy - 0.5) * 0.05 * exp(-3.0 * a);
  let rd = ray(c, uv);
  place(c, (r.x - 0.5) * 1.3, 1.0); LE = 0.65 + 0.7 * exp(-3.0 * a);
  let base = -normalize(c.f.xz); let sd = vec2f(-base.y, base.x);
  let q0 = base * 0.95 + sd * (r.y - 0.5) * 0.9; let q1 = base * 0.55 - sd * (r.z - 0.2) * 1.1;
  let P0 = vec3f(q0.x, H(q0, 5), q0.y); let P1 = vec3f(q1.x, H(q1, 5), q1.y);
  let w = world(c.ro, rd, Light(P0 + vec3f(base.x * 0.35, 0.55, base.y * 0.35), 0.12 + 1.15 * exp(-3.4 * a), 0.0), 0.03, 0.0);
  var o = w.xy;
  let b1 = burst(c.ro, rd, w.z, P1, a - 0.35, 0.40); o = mix(o, b1.xy, b1.z);
  let b0 = burst(c.ro, rd, w.z, P0, a + 0.08, 0.55); o = mix(o, b0.xy, b0.z);
  for (var i = 0; i < 3; i++) {
    let f = f32(i); let g = sd * (f - 1.0) * 1.6 - base * 1.4;
    let d = normalize(vec3f(sin(b * 0.9 + f * 2.0) * 0.5, 1.0, cos(b * 0.7 + f) * 0.5));
    o.x += 0.55 * beam(c.ro, rd, w.z, vec3f(g.x, 0.5, g.y), d, 0.07);
  }
  o.y += tracers(uv0, 9, 14.0 + k) + LE * shafts(c, uv);
  return comp(o);
}
fn can(p: vec3f) -> f32 { // flashbang body
  let r = length(p.xz);
  let body = max(r - 0.20, abs(p.y) - 0.52);
  let caps = max(r - 0.25, abs(abs(p.y) - 0.50) - 0.07);
  let top = max(r - 0.10, abs(p.y - 0.66) - 0.12);
  let lever = max(max(abs(p.x - 0.20) - 0.03, abs(p.z) - 0.05), abs(p.y - 0.42) - 0.36);
  let s = TAU / 6.0; let an = atan2(p.z, p.x); let a = an - s * round(an / s);
  let hole = length(vec2f(a * 0.20, p.y - 0.25 * clamp(round(p.y / 0.25), -1.0, 1.0))) - 0.055;
  return min(min(max(body, -max(hole, 0.13 - r)), caps), min(top, lever));
}
fn grenade(uv: vec2f) -> vec3f {
  let t = u.beat.z; let S = summit();
  let c = look(vec3f(0.5, 0.9, -5.2), S - vec3f(0.0, 0.45, 0.0), 1.9);
  place(c, 0.0, 1.0); LE = 0.8 * (1.0 - t) * (1.0 - t);
  let w = world(c.ro, ray(c, uv), Light(S + vec3f(0.8, 0.2, 2.0), 0.55 * (1.0 - t), 0.0), 0.022, 0.0);
  var col = comp((w.xy + vec2f(0.0, LE * shafts(c, uv))) * (1.0 - 0.65 * t));
  // slow-motion arc towards the lens
  let e = pow(t, 1.35);
  let pos = vec3f(mix(1.7, 0.0, t), mix(0.5, 0.0, t) + 0.95 * sin(t * 3.14159) * (1.0 - 0.4 * t), mix(7.0, 0.95, e));
  let rd = normalize(vec3f(uv, 1.6)); let ax = t * 6.3 + 0.75; let ay = t * 5.6 + 0.2;
  var s = max(length(pos) - 1.0, 0.05); var hit = false; var q = vec3f(0.0);
  let yz = rot(ax); let xy = rot(ay);
  for (var i = 0; i < 70; i++) {
    var p = rd * s - pos; let m = yz * p.yz; p = vec3f(p.x, m); let n = xy * p.xy; p = vec3f(n, p.z);
    q = p; let d = can(p); if (d < 0.0008 * s) { hit = true; break; }
    s += d * 0.8; if (s > length(pos) + 1.2) { break; }
  }
  if (hit) {
    let h = vec2f(0.0015, 0.0);
    let n = normalize(vec3f(can(q + h.xyy) - can(q - h.xyy), can(q + h.yxy) - can(q - h.yxy), can(q + h.yyx) - can(q - h.yyx)));
    var l0 = normalize(vec3f(-0.7, 0.8, -0.5)); // light direction into object space
    let m = yz * l0.yz; l0 = vec3f(l0.x, m); let n2 = xy * l0.xy; l0 = vec3f(n2, l0.z);
    var v0 = -rd; let m3 = yz * v0.yz; v0 = vec3f(v0.x, m3); let n4 = xy * v0.xy; v0 = vec3f(n4, v0.z);
    let dif = max(dot(n, l0), 0.0); let spec = pow(max(dot(n, normalize(l0 + v0)), 0.0), 40.0); let rim = pow(1.0 - max(dot(n, v0), 0.0), 3.0);
    let band = step(abs(q.y - 0.375), 0.045) * step(0.17, length(q.xz));
    let core = step(length(q.xz), 0.165) * step(abs(q.y), 0.45); // charge glowing through the holes
    let arm = smoothstep(0.35, 1.0, t);
    col = comp(vec2f((0.03 + 0.30 * dif + 1.3 * spec + 0.55 * rim) * (1.0 - band), band * (0.35 + 0.8 * dif) + core * (0.15 + 1.2 * arm)));
  }
  return col;
}
fn flashbang(uv: vec2f) -> vec3f {
  let f = u.beat.y;
  if (f < 0.09) { // two frames of hard negative before the eye gives up
    let S = summit(); let c = look(vec3f(0.5, 0.9, -5.2), S - vec3f(0.0, 0.45, 0.0), 1.9);
    place(c, 0.0, 1.0); let v = uv - proj(c, LC); let rd = ray(c, uv);
    let t = max(trace(c.ro, rd), mark_trace(c.ro, rd)); let ang = atan2(v.y, v.x);
    let ray_ = step(0.55, noise(vec2f(ang * 9.0, 3.0))) * step(0.42, length(v));
    return mix(pal(0.0), ink(), max(step(0.0, t), ray_));
  }
  return pal(0.0) * 1.05;
}
fn shellshock(uv0: vec2f) -> vec3f {
  let y = u.beat.y; let b = u.beat.x; let a = fract(b); let S = summit();
  let hold = floor(b * 4.0) / 4.0; // eyes only catch up 4 times a beat
  let up = smoothstep(0.0, 13.0, y);
  let roll = mix(1.35, 0.06, up) + 0.10 * sin(hold * 0.9);
  let uv = rot(roll) * uv0 + vec2f(0.10 * sin(hold * 0.7), 0.07 * sin(hold * 1.1)) * (1.0 - 0.6 * up);
  let c = look(vec3f(-1.5 + 0.05 * hold, 1.0, -4.6 + 0.06 * hold), S - vec3f(0.0, 0.70 - 0.3 * up, 0.0), 1.45);
  let day = 1.0 - 0.45 * up;
  place(c, 0.0, 1.0); LE = up * (0.5 + 0.6 * exp(-3.0 * a));
  let l = Light(S + vec3f(-2.0, 1.5, -2.0), 0.5, 0.0);
  let sep = vec2f(0.16 * exp(-0.16 * y) * (0.6 + 0.4 * sin(hold * 1.7)), 0.02);
  let r1 = ray(c, uv + sep); let r2 = ray(c, uv - sep);
  let w1 = world(c.ro, r1, l, 0.10, day); let w2 = world(c.ro, r2, l, 0.10, day);
  var o = 0.5 * (w1.xy + w2.xy);
  // fires left burning on the rock
  if (w1.z > 0.0) {
    let p = c.ro + r1 * w1.z;
    let m = smoothstep(0.60, 0.82, noise(p.xz * 7.0)) * smoothstep(1.0, 6.0, y) * smoothstep(2.6, 4.2, w1.z);
    o.y += m * (0.10 + 1.5 * smoothstep(0.50, 0.72, 0.6 * noise(p.xz * 55.0 + vec2f(0.0, hold * 0.5)) + 0.4 * noise(p.xz * 170.0)));
  }
  // black smoke columns, one new shell every two beats
  for (var i = 0; i < 3; i++) {
    let k = floor(b * 0.5) - f32(i); let r = h3(k, 77.0); let q = vec2f(-1.3 + 2.4 * r.x, -1.4 + 0.8 * r.y);
    let bu = burst(c.ro, r1, w1.z, vec3f(q.x, H(q, 5), q.y), (b * 0.5 - k) * 0.9, 0.55);
    o = mix(o, vec2f(0.05 + 0.10 * bu.x, bu.y), bu.z * step(2.0, y));
  }
  o.x *= 1.0 - 0.75 * clamp(ash(uv0, vec2f(0.10, -0.35), 7.0), 0.0, 1.0);
  // the flash burned into the retina: stays put while the world sways
  let bn = exp(-0.20 * y); let bs = 1.35;
  let d = mark((RAW - vec2f(0.05 * sin(y * 0.8), 0.03 * cos(y * 0.6))) / bs) * bs;
  o.x *= 1.0 - 0.94 * bn * smoothstep(0.02, -0.02, d);
  o.y += bn * (1.0 * exp(-pow(d * 26.0, 2.0)) + 0.35 * exp(-abs(d) * 7.0));
  // vision closing in with the pulse
  let tun = smoothstep(1.0 + 0.6 * (1.0 - u.audio.y), 0.35, length(RAW) * (0.62 + 0.10 * up));
  o *= mix(1.0, tun, smoothstep(1.0, 5.0, y));
  return mix(comp(o), pal(0.0) * 1.05, exp(-0.62 * y));
}
fn climb(uv0: vec2f) -> vec3f {
  let z = u.beat.z; let b = u.beat.x; let a = fract(b); let k = floor(b); let S = summit();
  let e = (mix(b, snap(b), 0.6) - (b - u.beat.y)) / u.beat.w;
  let ang = -1.9 + 2.3 * e; let R = mix(3.0, 1.75, e);
  let c = look(vec3f(cos(ang) * R, mix(0.9, S.y - 0.05, pow(e, 0.8)), sin(ang) * R), S + vec3f(0.0, mix(-0.20, 0.38, e), 0.0), 1.5);
  let r = h3(k, 90.0); let uv = rot(0.12 * sin(b * 0.6)) * uv0 + (r.xy - 0.5) * 0.03 * exp(-8.0 * a);
  let rd = ray(c, uv); let sd = select(-1.0, 1.0, fract(k * 0.5) > 0.2);
  place(c, mix(1.15, -0.12, e), 1.0); LE = 0.65 + 0.55 * exp(-3.0 * a);
  let I = 2.0 * exp(-3.6 * a) * (1.0 - 0.8 * z) + 0.10;
  let w = world(c.ro, rd, Light(S + c.r * sd * 1.7 + vec3f(0.0, 0.5, 0.0) - c.f * 0.8, I, 0.0), 0.035 * (1.0 - z), 0.0);
  var o = w.xy;
  for (var i = 0; i < 2; i++) {
    let f = f32(i) * 2.0 - 1.0; let d = normalize(c.u + c.r * (0.7 * sin(b * 0.55 + f * 1.3)) + c.f * 0.3);
    o.x += (0.8 - 0.7 * z) * beam(c.ro, rd, w.z, c.ro + c.f * R * 1.5 + c.r * f * 1.3 - c.u * 1.4, d, 0.06);
  }
  o.y += 1.1 * clamp(ash(uv0, vec2f(-0.25, 0.55), 6.0), 0.0, 1.0) * (0.4 + 0.6 * u.audio.y);
  o.y += LE * shafts(c, uv);
  return comp(o);
}
fn last_cam(push: f32) -> Cam { let S = summit(); return look(vec3f(0.35, 0.95, -5.0 + push), S - vec3f(0.0, 0.38, 0.0), 1.9); }
fn charge(uv0: vec2f) -> vec3f {
  let z = u.beat.z; let c = last_cam(0.25 * z); let f = floor(u.res.z * 60.0);
  let uv = uv0 + (h3(f, 6.0).xy - 0.5) * 0.02 * z * z * z;
  place(c, 0.0, 1.0);
  LE = (0.05 + 1.35 * z * z * z) * (1.0 - 0.45 * step(0.72, hash(vec2f(floor(u.res.z * 24.0), 8.0))) * (1.0 - z));
  let w = world(c.ro, ray(c, uv), Light(vec3f(0.0, 9.0, 0.0), 0.0, 0.0), 0.008, 0.0);
  var o = w.xy; o.y += LE * shafts(c, uv) * 1.2;
  // embers dragged into it
  let v = uv - proj(c, LC);
  for (var i = 0; i < 60; i++) {
    let h = h3(f32(i), 12.0); let ph = fract(h.x + u.beat.y * (0.35 + 0.35 * h.y)); let an = h.z * TAU + 0.8 * ph;
    let r1 = 0.10 + 1.7 * pow(1.0 - ph, 1.6); let r2 = r1 + 0.10 * (1.0 - ph) * (0.4 + z); let dir = vec2f(cos(an), sin(an));
    o.y += fill(segd(v, dir * r1, dir * r2) - 0.0016) * smoothstep(0.0, 0.3, ph) * (0.35 + 0.8 * z);
  }
  return comp(o);
}
fn detonation(uv0: vec2f) -> vec3f {
  let a = clamp(u.beat.y, 0.0, 1.0); let S = summit(); let c = last_cam(0.25 + 0.5 * a);
  let uv = uv0 + (h3(floor(u.res.z * 60.0), 4.0).xy - 0.5) * 0.05 * (1.0 - a);
  place(c, 0.0, 1.0 + 0.12 * a); LE = 1.2 * (1.0 - a); LH = 1.0;
  let rd = ray(c, uv); let w = world(c.ro, rd, Light(S + vec3f(0.0, 0.45, 0.0) - c.f * 0.9, 2.4 * (1.0 - a), 0.0), 0.0, 0.0);
  let v = uv - proj(c, LC); let r = length(v); let ang = atan2(v.y, v.x);
  let R = 2.7 * (1.0 - pow(1.0 - a, 3.2));
  var sky = ink();
  let spikes = R * (0.72 + 0.35 * noise(vec2f(ang * 11.0, 2.0)) * noise(vec2f(ang * 31.0, 5.0)) * 2.0);
  sky = mix(sky, pal(0.0), fill(r - spikes));
  sky = mix(sky, pal(1.0), fill(r - R * 0.80));
  sky = mix(sky, pal(0.0), fill(abs(r - R * 0.42) - 0.035 * (1.0 - a)));
  // rock blown off the summit
  for (var i = 0; i < 44; i++) {
    let h = h3(f32(i), 66.0); let g = -0.3 + h.x * 3.74; let sp = 0.5 + 1.9 * h.y;
    let q = v - vec2f(cos(g), sin(g)) * sp * (1.0 - exp(-2.2 * a)) + vec2f(0.0, 0.35 * a * a);
    let m = rot(h.z * 6.0 + a * 9.0) * q; sky = mix(sky, ink(), fill(max(max(dot(m, vec2f(0.2 + h.x, 0.9)), dot(m, vec2f(-1.3, 0.3 + h.y))), dot(m, vec2f(0.8, -1.1 - h.z))) - 0.008 - 0.024 * h.z * h.z));
  }
  if (w.z < 0.0) { return sky; }
  return comp(w.xy);
}

// ---------- camera shake ----------
var<private> RAW: vec2f; // unshaken screen position, for things stuck to the eye
// how hard each shot shakes: x = kick on the beat, y = handheld drift, z = constant rumble
fn shake_amount(shot: i32) -> vec3f {
  switch shot {
    case 0: { return vec3f(1.0, 1.0, 0.0); }
    case 1: { return vec3f(1.3, 1.6, 0.25); }
    case 2: { return vec3f(0.8, 0.3, 0.0); }
    case 3: { return vec3f(1.7, 1.4, 0.35); }
    case 4: { return vec3f(0.0, 0.7, 0.0); }
    case 6: { return vec3f(0.9, 1.8, 0.0); }
    case 7: { return vec3f(1.0 - 0.5 * u.beat.z, 1.0, 0.0); }
    case 8: { return vec3f(0.0, 0.5, 1.1 * u.beat.z * u.beat.z); }
    default: { return vec3f(2.6, 0.5, 0.8 * (1.0 - u.beat.z)); }
  }
}
fn shaken(uv: vec2f) -> vec2f {
  let k = shake_amount(i32(u.p.x)); let b = u.beat.x; let a = fract(b); let t = u.res.z;
  let r = h3(floor(b), 300.0);
  let accent = select(0.8, 1.35, fract(floor(b) * 0.25) == 0.0); // first beat of the bar hits harder
  let kick = k.x * accent * exp(-5.0 * a);
  let ang = r.x * TAU;
  let swing = vec2f(cos(ang), sin(ang)) * cos(a * 21.0) + 0.5 * vec2f(-sin(ang), cos(ang)) * sin(a * 33.0);
  let hand = vec2f(noise(vec2f(t * 1.7, 1.0)) + 0.4 * noise(vec2f(t * 5.1, 2.0)), noise(vec2f(t * 1.5, 3.0)) + 0.4 * noise(vec2f(t * 4.7, 4.0))) - 0.7;
  let rum = h3(floor(t * 60.0), 310.0).xy - 0.5;
  let off = kick * 0.095 * swing + k.y * 0.034 * hand + k.z * 0.020 * rum;
  let roll = kick * 0.045 * (r.y - 0.5) * 2.0 * cos(a * 17.0) + k.y * 0.010 * (noise(vec2f(t * 1.1, 9.0)) - 0.5);
  return rot(roll) * uv * (1.0 - 0.07 * kick) + off;
}

fn scene(uv_: vec2f) -> vec3f {
  RAW = uv_; let uv = shaken(uv_);
  switch i32(u.p.x) {
    case 0: { return artillery(uv); }
    case 1: { return flyover(uv); }
    case 2: { return recon(uv); }
    case 3: { return barrage(uv); }
    case 4: { return grenade(uv); }
    case 5: { return flashbang(uv); }
    case 6: { return shellshock(uv); }
    case 7: { return climb(uv); }
    case 8: { return charge(uv); }
    default: { return detonation(uv); }
  }
}
