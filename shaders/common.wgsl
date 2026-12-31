struct U {
  res: vec4f,    // width, height, seconds, dt
  beat: vec4f,   // song beat, beat inside clip, clip progress 0..1, clip length in beats
  audio: vec4f,  // low, mid, high, hit (0..1)
  p: vec4f,      // clip params
  fx: vec4f,     // trail, trail zoom, chroma, glow
  col: array<vec4f, 5>,
};
@group(0) @binding(0) var<uniform> u: U;
@group(0) @binding(1) var samp: sampler;
@group(0) @binding(2) var img0: texture_2d<f32>;
@group(0) @binding(3) var img1: texture_2d<f32>;
@group(0) @binding(4) var img2: texture_2d<f32>;
@group(0) @binding(5) var img3: texture_2d<f32>;

@vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
  return vec4f(f32(i32(i & 1u) * 4 - 1), f32(i32(i >> 1u) * 4 - 1), 0.0, 1.0);
}
const TAU = 6.2831853;
// centred, y up, short side spans -1..1 (works for wide and vertical)
fn to_uv(px: vec2f) -> vec2f { let m = min(u.res.x, u.res.y); return (px - 0.5 * u.res.xy) * vec2f(2.0, -2.0) / m; }
fn ink() -> vec3f { return u.col[0].rgb; }
fn pal(i: f32) -> vec3f { let k = i32(floor(i)); return u.col[((k % 4) + 4) % 4 + 1].rgb; }
fn fill(d: f32) -> f32 { let px = 2.0 / min(u.res.x, u.res.y); return 1.0 - smoothstep(-px, px, d); } // antialiased inside of an SDF
fn snap(b: f32) -> f32 { return floor(b) + 1.0 - pow(1.0 - fract(b), 4.0); } // beat time that jumps then settles
fn rot(a: f32) -> mat2x2f { return mat2x2f(cos(a), sin(a), -sin(a), cos(a)); }
fn hash(p: vec2f) -> f32 { var q = fract(vec3f(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
fn noise(p: vec2f) -> f32 {
  let i = floor(p); let f = fract(p); let s = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  return mix(mix(hash(i), hash(i + vec2f(1.0, 0.0)), s.x), mix(hash(i + vec2f(0.0, 1.0)), hash(i + 1.0), s.x), s.y);
}
