// dither — a smooth field forced through an ordered Bayer matrix. Too few
// shades to render it honestly, so the error becomes the texture.
//
//   custom-shader = shaders/dither.glsl

// ── tunables ─────────────────────────────────────────────────────────
const vec3  BG     = vec3(0.1176, 0.1176, 0.1804); // Catppuccin Mocha base #1e1e2e
const float DIM    = 0.60;
const float PIXEL  = 5.0;   // chunky pixel size, px
const float LEVELS = 4.0;   // shades available to dither between
const float SCALE  = 1.0;   // noise scale
const float SPEED  = 0.08;  // morph speed
const float DRIFT  = 1.2;   // slow pan

// ── noise ────────────────────────────────────────────────────────────
vec3 hash33(vec3 p){
  p = vec3(dot(p, vec3(127.1, 311.7,  74.7)),
           dot(p, vec3(269.5, 183.3, 246.1)),
           dot(p, vec3(113.5, 271.9, 124.6)));
  return -1.0 + 2.0 * fract(sin(p) * 43758.5453123);
}

float gnoise(vec3 p){
  vec3 i = floor(p), f = fract(p);
  vec3 u = f*f*f*(f*(f*6.0-15.0)+10.0);
  return mix(mix(mix(dot(hash33(i+vec3(0,0,0)), f-vec3(0,0,0)),
                     dot(hash33(i+vec3(1,0,0)), f-vec3(1,0,0)), u.x),
                 mix(dot(hash33(i+vec3(0,1,0)), f-vec3(0,1,0)),
                     dot(hash33(i+vec3(1,1,0)), f-vec3(1,1,0)), u.x), u.y),
             mix(mix(dot(hash33(i+vec3(0,0,1)), f-vec3(0,0,1)),
                     dot(hash33(i+vec3(1,0,1)), f-vec3(1,0,1)), u.x),
                 mix(dot(hash33(i+vec3(0,1,1)), f-vec3(0,1,1)),
                     dot(hash33(i+vec3(1,1,1)), f-vec3(1,1,1)), u.x), u.y), u.z);
}

float fbm(vec3 p){
  return (gnoise(p) + 0.5 * gnoise(p * vec3(2.03, 2.03, 1.61)
                                     + vec3(11.3, -7.1, 3.3))) / 1.5;
}

float fieldAt(vec3 p){ return clamp(0.5 + fbm(p) * 0.85, 0.0, 1.0); }

// flat plateaus with a short crossfade — this is what lets neighbouring
// tiles land on an identical shade and read as one larger shape
float plateau(float v, float L, float w){
  float u = v * L;
  float i = floor(u), f = u - i;
  float e = min(0.499, w * 0.5);
  float s = clamp((f - (0.5 - e)) / (2.0 * e), 0.0, 1.0);
  return (i + s*s*(3.0-2.0*s)) / L;
}

// ── palette: Catppuccin Mocha's own surface ramp ─────────────────────
const vec3 P0 = vec3(0.067,0.067,0.106); // crust    #11111b
const vec3 P1 = vec3(0.094,0.094,0.145); // mantle   #181825
const vec3 P2 = vec3(0.118,0.118,0.180); // base     #1e1e2e
const vec3 P3 = vec3(0.192,0.196,0.267); // surface0 #313244
const vec3 P4 = vec3(0.271,0.278,0.353); // surface1 #45475a
const vec3 P5 = vec3(0.345,0.357,0.439); // surface2 #585b70
const vec3 P6 = vec3(0.424,0.439,0.525); // overlay0 #6c7086

vec3 ramp(float t){
  t = clamp(t, 0.0, 1.0) * 6.0;
  float k = min(floor(t), 5.0), f = t - k;
  vec3 a, b;
  if      (k < 1.0) { a = P0; b = P1; }
  else if (k < 2.0) { a = P1; b = P2; }
  else if (k < 3.0) { a = P2; b = P3; }
  else if (k < 4.0) { a = P3; b = P4; }
  else if (k < 5.0) { a = P4; b = P5; }
  else              { a = P5; b = P6; }
  // interpolate in linear light so the ramp steps evenly
  return pow(mix(pow(a, vec3(2.2)), pow(b, vec3(2.2)), f), vec3(1.0/2.2));
}

// ── ordered dither ───────────────────────────────────────────────────
// recursive Bayer: each level adds two more bits of threshold detail
float bayer2(vec2 a){ a = floor(a); return fract(a.x * 0.5 + a.y * a.y * 0.75); }
#define bayer4(a) (bayer2(0.5*(a)) * 0.25 + bayer2(a))
#define bayer8(a) (bayer4(0.5*(a)) * 0.25 + bayer2(a))

vec3 pattern(vec2 frag){
  vec2 px = floor(frag / PIXEL);
  vec2 drift = vec2(sin(iTime*0.047), cos(iTime*0.031)) * DRIFT * 60.0 / PIXEL;

  float v = fieldAt(vec3((px + drift) * SCALE * 0.01 * PIXEL, iTime * SPEED));

  float L = LEVELS - 1.0;
  float thr = bayer8(px) - 0.5;              // ±0.5 of one quantisation step
  float q = clamp(floor(v * L + thr + 0.5), 0.0, L);
  return ramp(q / L);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord){
  vec3 pat = mix(BG, pattern(fragCoord), DIM);
  vec4 term = texture(iChannel0, fragCoord / iResolution.xy);
  float ink = smoothstep(0.012, 0.055, distance(term.rgb, BG));
  fragColor = vec4(mix(pat, term.rgb, ink), 1.0);
}
