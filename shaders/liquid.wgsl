// Acid contour liquid, shoved forward on every beat. p.x: band count, p.y: zoom, p.z: flow per beat
fn fbm(p0: vec2f) -> f32 {
  var p = p0; var s = 0.0; var a = 0.5;
  for (var i = 0; i < 4; i++) { s += a * noise(p); p = rot(0.6) * p * 2.02 + 11.3; a *= 0.45; }
  return s;
}
fn scene(uv: vec2f) -> vec3f {
  let t = snap(u.beat.x) * u.p.z;
  let q = uv * u.p.y * (1.0 - 0.06 * u.audio.w);
  let w = vec2f(fbm(q + vec2f(t, 0.0)), fbm(q + vec2f(5.2, 1.3 - t)));
  let v = fbm(q + 2.6 * w + vec2f(0.0, 0.5 * t)) * u.p.x + t * 2.0;
  let k = floor(v);
  let f = fract(v);
  let line = smoothstep(0.0, 1.0, min(f, 1.0 - f) / max(fwidth(v), 1e-4) - 1.0);
  let odd = fract(k * 0.5) * 2.0;
  let base = mix(mix(ink(), pal(k * 0.5), 0.10), pal(k * 0.5 + floor(u.beat.x / 4.0)), odd);
  return mix(ink(), base * (0.72 + 0.45 * u.audio.y), line);
}
