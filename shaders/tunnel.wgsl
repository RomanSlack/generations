// Checker tunnel, lurches forward per beat, thins out over the clip. p.x: segments, p.y: twist, p.z: squareness
fn scene(uv0: vec2f) -> vec3f {
  let b = snap(u.beat.x);
  let uv = rot(b * 0.13) * uv0;
  let r = max(mix(length(uv), max(abs(uv.x), abs(uv.y)), u.p.z), 1e-3);
  let z = 0.9 / r + b * 0.5;
  let a = atan2(uv.y, uv.x) / TAU * u.p.x + u.p.y * (0.9 / r) + b * 0.25;
  let ring = floor(z * 1.5);
  let on = fract((floor(a) + ring) * 0.5) * 2.0;
  let thin = mix(0.5, 0.10, u.beat.z * u.beat.z);
  let gate = fill((abs(fract(a) - 0.5) - thin) * r * 0.6);
  let fog = smoothstep(0.04, 0.55, r);
  let c = mix(ink(), pal(ring), on * gate * fog * (0.65 + 0.5 * u.audio.y));
  return mix(c, pal(floor(u.beat.x)), fill(r - 0.03 - 0.07 * u.audio.w));
}
