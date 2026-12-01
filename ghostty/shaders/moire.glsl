// moiré — ring systems laid over one another at slightly different pitches.
// Where they disagree the beat frequency draws rosettes far larger than either.
// No noise in this one: the interference is the whole pattern.
//
//   custom-shader = shaders/moire.glsl

// ── tunables ─────────────────────────────────────────────────────────
const vec3  BG      = vec3(0.1176, 0.1176, 0.1804); // Catppuccin Mocha base #1e1e2e
const float DIM     = 0.50;
const int   SOURCES = 3;     // ring systems (1–5)
const float PITCH   = 15.0;  // ring spacing, px
const float GRATING = 0.35;  // strength of the linear grating laid across
const float SPREAD  = 0.34;  // orbit radius, fraction of the short side
const float LEVELS  = 5.0;   // shades
const float SOFT    = 0.30;  // edge softness
const float SPEED   = 0.10;  // drift speed
const float PIXEL   = 3.0;   // chunk it, so the beat aliases the way it should

// flat plateaus with a short crossfade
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
  return pow(mix(pow(a, vec3(2.2)), pow(b, vec3(2.2)), f), vec3(1.0/2.2));
}

// ── interference ─────────────────────────────────────────────────────
const float TAU = 6.28318530718;

vec3 pattern(vec2 frag){
  vec2 px = floor(frag / PIXEL) * PIXEL;
  float T = iTime * SPEED * 6.0;
  float orbit = SPREAD * min(iResolution.x, iResolution.y) * 0.5;

  float acc = 0.0;
  for (int k = 0; k < SOURCES; k++){
    float fk = float(k);
    float a = T * (0.17 + fk * 0.043) + fk * 2.2;
    vec2 c = iResolution.xy * 0.5
           + vec2(cos(a), sin(a * 0.83 + fk)) * orbit * (1.0 - fk * 0.12);
    acc += sin(length(px - c) * TAU / (PITCH * (1.0 + 0.11 * fk)));
  }

  float ga = T * 0.09;
  acc += GRATING * sin(dot(px, vec2(cos(ga), sin(ga))) * TAU / (PITCH * 1.37));

  float v = clamp(0.5 + 0.5 * acc / (float(SOURCES) + GRATING), 0.0, 1.0);
  return ramp(plateau(v, LEVELS, SOFT));
}

void mainImage(out vec4 fragColor, in vec2 fragCoord){
  vec3 pat = mix(BG, pattern(fragCoord), DIM);
  vec4 term = texture(iChannel0, fragCoord / iResolution.xy);
  float ink = smoothstep(0.012, 0.055, distance(term.rgb, BG));
  fragColor = vec4(mix(pat, term.rgb, ink), 1.0);
}
