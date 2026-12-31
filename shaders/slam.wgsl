// One-beat explosion: rays behind a shockwave. p.x: ray count
fn scene(uv: vec2f) -> vec3f {
  let a = clamp(u.beat.y, 0.0, 1.0);
  let r = length(uv);
  let wave = 2.6 * (1.0 - pow(1.0 - a, 3.0));
  let ang = atan2(uv.y, uv.x) / TAU * u.p.x + a * 1.2;
  let edge = (abs(fract(ang) - 0.5) - 0.25) * r * TAU / u.p.x;
  let rays = mix(pal(1.0), pal(2.0), fill(edge));
  var c = mix(rays, pal(0.0), fill(wave * 0.72 - r));
  c = mix(ink(), c, fill(r - wave));
  c = mix(c, pal(3.0), fill(abs(r - wave) - 0.10 * (1.0 - a)));
  return mix(c, ink(), fill(r - 0.75 * a * a));
}
