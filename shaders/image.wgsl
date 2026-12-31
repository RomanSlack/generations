// Fills the frame with img0, punching in on the pulse. p.x: punch amount, p.y: slow push over the clip, p.z: tint with col[1]
fn scene(uv: vec2f) -> vec3f {
  let sz = vec2f(textureDimensions(img0));
  let half = u.res.xy / min(u.res.x, u.res.y);
  let k = max(half.x / sz.x, half.y / sz.y) * (1.0 + u.p.x * u.audio.w + u.p.y * u.beat.z);
  let c = textureSampleLevel(img0, samp, uv * vec2f(0.5, -0.5) / (sz * k) + 0.5, 0.0).rgb;
  return mix(c, dot(c, vec3f(0.3, 0.6, 0.1)) * pal(0.0), u.p.z);
}
