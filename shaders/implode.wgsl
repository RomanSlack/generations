// The frame gets sucked into a single point before the drop
fn scene(uv: vec2f) -> vec3f {
  let t = u.beat.z;
  let r = length(uv);
  let j = vec2f(hash(vec2f(floor(u.res.z * 30.0), 1.0)), hash(vec2f(floor(u.res.z * 30.0), 2.0))) - 0.5;
  let R = 2.3 * pow(1.0 - t, 3.0) + 0.022 + 0.02 * u.audio.z;
  var c = mix(ink(), pal(0.0), fill(length(uv + j * 0.03 * t) - R));
  for (var i = 0; i < 4; i++) {
    let rr = R + 1.6 * fract(f32(i) * 0.25 - u.beat.y * 0.75) * (1.0 - 0.4 * t);
    c = mix(c, pal(f32(i)), fill(abs(r - rr) - 0.004) * 0.8);
  }
  return c;
}
