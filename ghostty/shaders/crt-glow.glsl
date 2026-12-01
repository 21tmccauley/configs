// crt-glow — bettercrt and glow-rgbsplit-twitchy merged into a single pass.
//
//   custom-shader = shaders/crt-glow.glsl
//
// ── provenance ───────────────────────────────────────────────────────
// Combines two shaders from https://github.com/0xhckr/ghostty-shaders :
//
//   bettercrt.glsl  (curvature + scanlines)
//     Original: https://www.shadertoy.com/view/WsVSzV
//     Licensed under Shadertoy's default, CC BY-NC-SA 3.0.
//     Modified by April Hall (arithefirst), via m-ahdal/ghostty-shaders.
//
//   glow-rgbsplit-twitchy.glsl  (chromatic aberration + Oklab bloom)
//     Based on kalgynirae's glow shader
//       https://github.com/kalgynirae/dotfiles/blob/main/ghostty/glow.glsl
//     and NickWest's Chromatic Aberration
//       https://www.shadertoy.com/view/Mds3zn
//     Oklab transforms: https://bottosson.github.io/posts/oklab/
//     Bloom sample kernel: https://gist.github.com/qwerasd205
//
// This merge inherits CC BY-NC-SA 3.0 from bettercrt: share-alike, and
// non-commercial. Fine for your own terminal; not for a product.
//
// ── why one pass rather than two custom-shader lines ─────────────────
// Ghostty chains custom shaders, each reading the previous one's output, and
// both orderings are wrong. CRT first: the glow blooms the scanlines and the
// darkening trips the brightness cutoffs, so almost nothing glows. Glow first:
// the bloom is computed on flat coordinates and then warped, so it detaches
// from the curve it is supposed to sit on.
//
// A real tube does this in one order — phosphor glows at the screen surface,
// then the glass geometry bends all of it — so that is the order here:
//
//   1. warp the sampling coordinate (tube geometry)
//   2. split R and B about it (signal / lens artifact)
//   3. bloom in Oklab, sampling neighbours in the SAME warped space
//   4. scanlines last, so the glow never blooms them
//
// ── tunables ─────────────────────────────────────────────────────────
const float WARP        = 0.25;  // tube curvature; 0 = flat panel
const float SCAN        = 0.50;  // darkness between scanlines; 0 = off
const float ABBERATION  = 0.05;  // R/B separation
const float TWITCH      = 1.0;   // how much the separation jitters; 0 = steady
const float DIM_CUTOFF  = 0.35;  // below this lightness a pixel gathers glow
const float BRIGHT_CUTOFF = 0.65;
const float GLOW_CHROMA = 0.30;  // colour bleed from neighbours
const float GLOW_DIM    = 0.05;  // lightness bleed from mid neighbours
const float GLOW_BRIGHT = 0.10;  // ...and from bright ones
const float LIFT        = 1.2;   // lightness boost on already-bright pixels

// Shown outside the tube, where the warp pushes past the screen edge.
// Catppuccin Mocha base — set to vec3(0.0) for a hard black bezel instead.
const vec3  BEZEL = vec3(0.1176, 0.1176, 0.1804);

// ── sRGB <-> linear, from https://bottosson.github.io/posts/colorwrong/ ──
float f(float x) {
    if (x >= 0.0031308) return 1.055 * pow(x, 1.0 / 2.4) - 0.055;
    return 12.92 * x;
}

float f_inv(float x) {
    if (x >= 0.04045) return pow((x + 0.055) / 1.055, 2.4);
    return x / 12.92;
}

// ── Oklab <-> linear sRGB ────────────────────────────────────────────
vec4 toOklab(vec4 rgb) {
    vec3 c = vec3(f_inv(rgb.r), f_inv(rgb.g), f_inv(rgb.b));
    float l = 0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b;
    float m = 0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b;
    float s = 0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b;
    float l_ = pow(l, 1.0 / 3.0);
    float m_ = pow(m, 1.0 / 3.0);
    float s_ = pow(s, 1.0 / 3.0);
    return vec4(
        0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_,
        1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_,
        0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_,
        rgb.a
    );
}

vec4 toRgb(vec4 oklab) {
    vec3 c = oklab.rgb;
    float l_ = c.r + 0.3963377774 * c.g + 0.2158037573 * c.b;
    float m_ = c.r - 0.1055613458 * c.g - 0.0638541728 * c.b;
    float s_ = c.r - 0.0894841775 * c.g - 1.2914855480 * c.b;
    float l = l_ * l_ * l_;
    float m = m_ * m_ * m_;
    float s = s_ * s_ * s_;
    vec3 linear_srgb = vec3(
         4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
    );
    return vec4(
        clamp(f(linear_srgb.r), 0.0, 1.0),
        clamp(f(linear_srgb.g), 0.0, 1.0),
        clamp(f(linear_srgb.b), 0.0, 1.0),
        oklab.a
    );
}

// ── bloom kernel: 24 taps on a spiral, weight falling with radius ────
const vec3[24] samples = {
  vec3(0.1693761725038636, 0.9855514761735895, 1),
  vec3(-1.333070830962943, 0.4721463328627773, 0.7071067811865475),
  vec3(-0.8464394909806497, -1.51113870578065, 0.5773502691896258),
  vec3(1.554155680728463, -1.2588090085709776, 0.5),
  vec3(1.681364377589461, 1.4741145918052656, 0.4472135954999579),
  vec3(-1.2795157692199817, 2.088741103228784, 0.4082482904638631),
  vec3(-2.4575847530631187, -0.9799373355024756, 0.3779644730092272),
  vec3(0.5874641440200847, -2.7667464429345077, 0.35355339059327373),
  vec3(2.997715703369726, 0.11704939884745152, 0.3333333333333333),
  vec3(0.41360842451688395, 3.1351121305574803, 0.31622776601683794),
  vec3(-3.167149933769243, 0.9844599011770256, 0.30151134457776363),
  vec3(-1.5736713846521535, -3.0860263079123245, 0.2886751345948129),
  vec3(2.888202648340422, -2.1583061557896213, 0.2773500981126146),
  vec3(2.7150778983300325, 2.5745586041105715, 0.2672612419124244),
  vec3(-2.1504069972377464, 3.2211410627650165, 0.2581988897471611),
  vec3(-3.6548858794907493, -1.6253643308191343, 0.25),
  vec3(1.0130775986052671, -3.9967078676335834, 0.24253562503633297),
  vec3(4.229723673607257, 0.33081361055181563, 0.23570226039551587),
  vec3(0.40107790291173834, 4.340407413572593, 0.22941573387056174),
  vec3(-4.319124570236028, 1.159811599693438, 0.22360679774997896),
  vec3(-1.9209044802827355, -4.160543952132907, 0.2182178902359924),
  vec3(3.8639122286635708, -2.6589814382925123, 0.21320071635561041),
  vec3(3.3486228404946234, 3.4331800232609, 0.20851441405707477),
  vec3(-2.8769733643574344, 3.9652268864187157, 0.20412414523193154)
};

// four sines with coprime-ish periods, so the jitter never settles into a loop
float offsetFunction(float t) {
    float amount = 1.0;
    const float periods[4] = {6.0, 16.0, 19.0, 27.0};
    for (int i = 0; i < 4; i++) {
        amount *= 1.0 + 0.5 * sin(t * periods[i]);
    }
    return amount * periods[3];
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    // ── 1. tube geometry ─────────────────────────────────────────────
    vec2 uv = fragCoord / iResolution.xy;
    vec2 dc = abs(0.5 - uv);
    dc *= dc;                                   // squared distance from centre
    uv.x -= 0.5; uv.x *= 1.0 + (dc.y * (0.3 * WARP)); uv.x += 0.5;
    uv.y -= 0.5; uv.y *= 1.0 + (dc.x * (0.4 * WARP)); uv.y += 0.5;

    // The warp expands uv past [0,1] near the edges. Left alone the sampler
    // clamps and smears the edge row of pixels down the whole border, so mask
    // it to the bezel instead — feathered over one pixel to keep the curve
    // from going jagged.
    vec2 outPx = max(-uv, uv - 1.0) * iResolution.xy;
    float tube = 1.0 - smoothstep(-0.5, 0.5, max(outPx.x, outPx.y));
    if (tube <= 0.0) {                          // fully outside: skip the bloom
        fragColor = vec4(BEZEL, 1.0);
        return;
    }

    // ── 2. chromatic aberration, twitching over time ─────────────────
    float off = ABBERATION * offsetFunction(iTime) * TWITCH / iResolution.x;
    vec3 col;
    col.r = texture(iChannel0, vec2(uv.x - off, uv.y)).r;
    col.g = texture(iChannel0, uv).g;
    col.b = texture(iChannel0, vec2(uv.x + off, uv.y)).b;

    // ── 3. phosphor bloom, in Oklab so the bleed is perceptual ───────
    vec4 source = toOklab(vec4(col, 1.0));
    vec4 dest = source;

    if (source.x > DIM_CUTOFF) {
        dest.x *= LIFT;                         // already lit: just lift it
    } else {
        vec2 texel = vec2(1.414) / iResolution.xy;
        vec3 glow = vec3(0.0);
        for (int i = 0; i < 24; i++) {
            vec3 s = samples[i];
            float weight = s.z;
            // sampled in warped space, so the bloom sits on the curve
            vec4 c = toOklab(texture(iChannel0, uv + s.xy * texel));
            if (c.x > DIM_CUTOFF) {
                glow.yz += c.yz * weight * GLOW_CHROMA;
                if (c.x <= BRIGHT_CUTOFF) glow.x += c.x * weight * GLOW_DIM;
                else                      glow.x += c.x * weight * GLOW_BRIGHT;
            }
        }
        dest.xyz += glow.xyz;
    }

    vec3 lit = toRgb(dest).rgb;

    // ── 4. scanlines last, so the bloom never smears them ────────────
    float apply = abs(sin(fragCoord.y) * 0.25 * SCAN);
    vec3 scanned = mix(lit, vec3(0.0), apply);

    fragColor = vec4(mix(BEZEL, scanned, tube), 1.0);
}
