// Mirrored columns stepping on 8th notes, more of them light up as the clip goes. p.x: column count
fn scene(uv: vec2f) -> vec3f {
  let asp = u.res.xy / min(u.res.x, u.res.y);
  let n = u.p.x;
  let x = (uv.x / asp.x * 0.5 + 0.5) * n;
  let id = floor(x);
  let step8 = floor(u.beat.x * 2.0);
  let e = 1.0 - pow(1.0 - fract(u.beat.x * 2.0), 3.0);
  let h0 = 0.5 + 0.5 * sin(id * 0.9 + (step8 - 1.0) * 2.1);
  let h1 = 0.5 + 0.5 * sin(id * 0.9 + step8 * 2.1);
  let lit = step(abs(id + 0.5 - n * 0.5) / (n * 0.5), 0.25 + 0.85 * u.beat.z);
  let h = asp.y * mix(h0, h1, e) * (0.45 + 0.75 * u.beat.z) * lit + 0.02 + 0.10 * u.audio.z;
  let gap = (abs(fract(x) - 0.5) - 0.5 + 0.10 * (1.0 - u.beat.z)) * 2.0 * asp.x / n;
  var c = mix(ink(), pal(id + floor(u.beat.x)), fill(max(abs(uv.y) - h, gap)));
  // a hard horizontal cut of the next colour on each beat
  let cut = fill(abs(uv.y) - 0.35 * u.audio.w);
  return mix(c, pal(floor(u.beat.x) + 2.0), cut);
}
