// contours — iso-lines traced through a drifting scalar field, with every
// fifth line weighted like an index contour on a survey map.
//
//   custom-shader = shaders/contours.glsl

// ── tunables ─────────────────────────────────────────────────────────
const vec3  BG     = vec3(0.1176, 0.1176, 0.1804); // Catppuccin Mocha base #1e1e2e
const float DIM    = 0.75;
const float LINES  = 11.0;  // contours between floor and ceiling
const float SCALE  = 0.9;   // noise scale
const float SPEED  = 0.07;  // morph speed
const float WEIGHT = 1.1;   // line weight, px
const float INDEX  = 5.0;   // every Nth contour drawn heavy
const float DRIFT  = 1.4;   // slow pan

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

// ── iso-lines ────────────────────────────────────────────────────────
// no marching squares needed on a GPU: measure the distance to the nearest
// integer level in field units, then let fwidth give it a constant px width
vec3 pattern(vec2 frag){
  vec2 drift = vec2(sin(iTime*0.047), cos(iTime*0.031)) * DRIFT * 60.0;
  float v = fieldAt(vec3((frag + drift) * SCALE * 0.01, iTime * SPEED));

  float u = v * (LINES + 1.0);
  float d = min(fract(u), 1.0 - fract(u));   // distance to nearest contour
  float aa = fwidth(u);
  if (aa <= 0.0) return ramp(0.04);

  float band = floor(u);
  float major = step(abs(mod(band, INDEX)), 0.5);
  float w = WEIGHT * mix(0.75, 1.7, major);
  float line = 1.0 - smoothstep(0.0, aa * w, d);

  vec3 base = ramp(0.04);
  vec3 col  = ramp(0.30 + clamp(band / LINES, 0.0, 1.0) * 0.68);
  return mix(base, col, line);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord){
  vec3 pat = mix(BG, pattern(fragCoord), DIM);
  vec4 term = texture(iChannel0, fragCoord / iResolution.xy);
  float ink = smoothstep(0.012, 0.055, distance(term.rgb, BG));
  fragColor = vec4(mix(pat, term.rgb, ink), 1.0);
}
