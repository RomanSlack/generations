// A disc is born on every beat and grows out. p.x: 0 thin rings, 1 solid discs. p.y: off-centre drift per bar
fn scene(uv: vec2f) -> vec3f {
  let b = u.beat.x;
  var c = ink();
  for (var i = 9; i >= 0; i--) {
    let k = floor(b) - f32(i);
    if (k < 0.0) { continue; }
    let age = b - k;
    let bar = floor(k / 4.0);
    let ctr = u.p.y * (vec2f(hash(vec2f(bar, 1.0)), hash(vec2f(bar, 7.0))) - 0.5) * vec2f(1.6, 0.7);
    let r = 0.16 + 3.0 * (1.0 - exp(-0.32 * age)) * (0.6 + 0.4 * (1.0 - exp(-6.0 * age)));
    let d = length(uv - ctr) - r;
    let ring = fill(abs(d) - 0.012 - 0.05 * exp(-age * 1.5)) * exp(-age * 0.45);
    c = mix(c, pal(k), mix(ring, fill(d), u.p.x));
  }
  // centre dot thumps with the pulse
  let ctr = u.p.y * (vec2f(hash(vec2f(floor(b / 4.0), 1.0)), hash(vec2f(floor(b / 4.0), 7.0))) - 0.5) * vec2f(1.6, 0.7);
  return mix(c, mix(pal(floor(b / 4.0)), ink(), u.p.x), fill(length(uv - ctr) - 0.05 - 0.13 * u.audio.y));
}
