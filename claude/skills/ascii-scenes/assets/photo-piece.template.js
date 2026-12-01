// __SLUG__: __DESCRIPTION__
// Made from a photo by the ascii-scenes skill (build-photo-piece.js). EFFECTS is
// the built-in motion; the CUSTOM block at the bottom is yours and survives a
// rebuild. The photo data sits at the very end of the file.
// Follows the ascii.rest piece contract: https://github.com/bas3line/ascii

export const meta = {
    name: "__TITLE__",
    category: "scenes",
    note: "__NOTE__",
    cols: 200,
    rows: 100,
    cell: 1,
    fps: 15,
    loop: __LOOP__,
    still: __STILL__,
    ground: "__GROUND__",
    palette: [__PALETTE__],
};

// what moves, and how much (see the skill's SKILL.md for every field)
const EFFECTS = __EFFECTS__;

const W = 200, H = 100, LOOP = meta.loop;
const DOTS = " ·•●";
const COVER = [0, 0.3, 0.6, 1];
const BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5].map((v) => v / 16 - 0.47);
const TAU = 2 * Math.PI;

function hash(x, y, z = 0) {
    let h = Math.imul(x | 0, 374761393) + Math.imul(y | 0, 668265263) + Math.imul(z | 0, 1442695041);
    h = Math.imul(h ^ (h >>> 13), 1274126177);
    return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}
// Value noise that wraps every `period` lattice cells in its FIRST argument only.
// Put the axis that moves first: noise(x - t * v, y, P) drifts sideways,
// noise(y - t * v, x, P) falls. Move a whole number of periods per loop.
function noise(x, y, period) {
    const xi = Math.floor(x), yi = Math.floor(y);
    const fx = x - xi, fy = y - yi;
    const u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
    const x0 = ((xi % period) + period) % period, x1 = (x0 + 1) % period;
    const a = hash(x0, yi), b = hash(x1, yi), c = hash(x0, yi + 1), d = hash(x1, yi + 1);
    return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
function fbm(x, y, octaves, period) {
    let s = 0, n = 0, amp = 0.5, f = 1;
    for (let i = 0; i < octaves; i++) {
        s += amp * noise(x * f, y * f, period * f);
        n += amp;
        amp *= 0.5;
        f *= 2;
    }
    return s / n;
}
const clamp = (v) => (v < 0 ? 0 : v > 1 ? 1 : v);
const smooth = (a, b, v) => {
    const k = clamp((v - a) / (b - a));
    return k * k * (3 - 2 * k);
};
const mix = (a, b, k) => a + (b - a) * k;
const hex = (s) => [1, 3, 5].map((i) => parseInt(s.slice(i, i + 2), 16) / 255);
// a whole number of cycles per loop, so anything timed by it repeats exactly
const perLoop = (n) => (TAU * Math.max(1, Math.round(n))) / LOOP;
const inPoly = (poly, x, y) => {
    let inside = false;
    for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
        const [xi, yi] = poly[i], [xj, yj] = poly[j];
        if (yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) inside = !inside;
    }
    return inside;
};

function decode(b64) {
    const s = typeof atob === "function" ? atob(b64) : Buffer.from(b64, "base64").toString("binary");
    const out = new Float32Array(s.length);
    for (let i = 0; i < s.length; i++) out[i] = s.charCodeAt(i) / 255;
    return out;
}

// noise fields are CP lattice cells around and cross a whole number of times a loop
const CP = 12;
const WIND = CP / LOOP;

export default function piece() {
    const P = meta.palette.map(hex);
    const lut = new Uint16Array(32768).fill(65535);
    const nearest = (r, g, b) => {
        const k = (Math.min(31, (r * 31.99) | 0) << 10) | (Math.min(31, (g * 31.99) | 0) << 5) | Math.min(31, (b * 31.99) | 0);
        if (lut[k] !== 65535) return lut[k];
        let best = 0, bd = 1e9;
        for (let i = 0; i < P.length; i++) {
            const dr = P[i][0] - r, dg = P[i][1] - g, db = P[i][2] - b;
            const d = 0.3 * dr * dr + 0.5 * dg * dg + 0.2 * db * db;
            if (d < bd) (bd = d), (best = i);
        }
        return (lut[k] = best);
    };
    const { clouds, shadows, warmth, contrast, saturation, tone, skyTone, sparkle, birds, water, fog } = EFFECTS;
    // the four glyphs for empty, small, medium and large, on land and in the sky
    // glyph ramps, darkest first: " ·•●" draws in dots; adding "█" as a fifth step lets the
    // brightest areas (sky, snow, sunlit rock) merge into solid fields with no grid
    const LAND = [...(EFFECTS.glyphs || DOTS)], SKY = [...(EFFECTS.skyGlyphs || EFFECTS.glyphs || DOTS)];
    const coverOf = (ramp) => (ramp.length === 4 ? COVER : ramp.map((_, i) => i / (ramp.length - 1)));
    const LAND_COVER = coverOf(LAND), SKY_COVER = coverOf(SKY);
    // one glyph in every step (" ●●●●"): every dot is the same size, so tone has to live in
    // the colour itself rather than in dot size; draw each cell in its true colour
    const UNIFORM = new Set([...LAND, ...SKY].filter((g) => g !== " ")).size === 1;
    const UNI = LAND.find((g) => g !== " "); // and overlays (lights, glints, birds) use that glyph too
    // the dither threshold per cell, fixed so dots don't crawl. "bayer" is the classic
    // 4x4 ordered matrix (regular, reads as a screen door on flat areas); "noise" is
    // interleaved-gradient noise (even but irregular); "cluster" adds slow noise so dots
    // gather into larger patches of big and small, like film grain. ign is the random part
    const THRESH = new Float32Array(W * H);
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
        // per-cell random threshold, the mean of two hashes so it rarely clumps; formula-based
        // noise (interleaved gradient, R2) has a lattice that shows as stripes with few glyphs
        const ign = (hash(x, y, 71) + hash(x, y, 72)) / 2 - 0.5;
        const clump = noise(x * 0.21, y * 0.42, 64) + 0.5 * noise(x * 0.47, y * 0.9 + 17, 64) - 0.75;
        THRESH[y * W + x] = EFFECTS.dither === "bayer" ? BAYER[(y & 3) * 4 + (x & 3)] : EFFECTS.dither === "cluster" ? ign * 0.6 + clump * 1.1 : ign * 1.6;
    }

    // --- built once --------------------------------------------------------------
    const base = decode(PIXELS);
    const N = W * H;
    const sky = new Uint8Array(N), depth = new Float32Array(N), wet = new Float32Array(N);
    const glints = [];
    for (let y = 0; y < H; y++) {
        for (let x = 0; x < W; x++) {
            const k = y * W + x;
            const d = y - HORIZON[x];
            sky[k] = d < 0 ? 1 : 0;
            depth[k] = d;
            const r = base[k * 3], g = base[k * 3 + 1], b = base[k * 3 + 2];
            if (water && d >= 0) {
                // water: inside the drawn outline, or blue enough below the horizon
                const blue = b - Math.max(r, g * 0.85);
                wet[k] = water.polygon ? (inPoly(water.polygon, x + 0.5, y + 0.5) ? 1 : 0) : smooth(water.blue ?? 0.06, (water.blue ?? 0.06) + 0.08, blue);
            }
            // glints: on water when there is water, otherwise on bright cool cells (snow, ice, wet rock)
            const bright = 0.3 * r + 0.59 * g + 0.11 * b;
            const spot = water ? wet[k] > 0.5 && bright > 0.25 && bright < 0.85 : sparkle && d > 2 && bright > 0.78 && b > r;
            if (spot && hash(x, y, 11) < (water ? water.glitter ?? 0.02 : 0.5)) {
                glints.push({ k, rate: perLoop(4 + hash(x, y, 12) * 14), phase: hash(x, y, 13) * TAU });
            }
        }
    }

    const R = new Float32Array(N), G = new Float32Array(N), B = new Float32Array(N);
    const over = new Int8Array(N);
    const overCol = new Int16Array(N);
    // what the CUSTOM block gets to work with
    const ctx = { W, H, LOOP, base, sky, depth, wet, R, G, B, over, overCol, nearest, noise, fbm, hash, smooth, mix, clamp, perLoop, inPoly, HORIZON, toneFor: null };
    customInit(ctx);

    const waterLaps = Math.max(1, Math.round(water?.speed ?? 2)); // whole periods per loop
    const fogCol = fog?.color ? hex(fog.color) : [0.86, 0.88, 0.9];
    const curve = (v) => (contrast ? mix(v, v * v * (3 - 2 * v), contrast) : v);
    const satur = (r, g, b) => {
        if (saturation === 1) return [r, g, b];
        const l = 0.3 * r + 0.59 * g + 0.11 * b;
        return [l + (r - l) * saturation, l + (g - l) * saturation, l + (b - l) * saturation];
    };

    return (time, { color } = {}) => {
        const t = time;
        const drift = t * WIND;
        // the light warms toward evening and back once a loop (warmth 0..1)
        const warm = (0.5 - 0.5 * Math.cos((TAU * t) / LOOP)) * warmth;
        over.fill(-1);

        for (let y = 0; y < H; y++) {
            for (let x = 0; x < W; x++) {
                const k = y * W + x;
                let r = base[k * 3], g = base[k * 3 + 1], b = base[k * 3 + 2];
                if (sky[k]) {
                    if (clouds) {
                        // fair-weather clouds drifting along, greyer underneath
                        const n = fbm(x * 0.03 + drift, y * 0.085, 4, CP);
                        const c = smooth(clouds.cover, clouds.cover + 0.18, n) * smooth(1, 9, y) * smooth(HORIZON[x] + 1, HORIZON[x] - 7, y) * (clouds.opacity ?? 1);
                        if (c > 0) {
                            const under = smooth(0.6, 0.5, fbm(x * 0.03 + drift, (y + 2) * 0.085, 3, CP));
                            const v = 0.97 - 0.12 * under;
                            r = mix(r, v, c), g = mix(g, v, c), b = mix(b, v + 0.02, c);
                        }
                    }
                    const low = smooth(5, HORIZON[x], y);
                    r += 0.06 * warm * low, b -= 0.05 * warm * low;
                } else {
                    let lit = 1;
                    const d = depth[k] + 4;
                    if (shadows && !(wet[k] > 0.5 && shadows.water === false)) {
                        // cloud shadows on the ground in perspective: far rows get small, quick patches
                        const n = fbm(((x - 100) / d) * 1.5 + drift, 40 / d, 3, CP);
                        lit = 1 - smooth(0.52, 0.66, n) * mix(shadows.far, shadows.near, smooth(shadows.nearFrom, shadows.nearTo, depth[k]));
                    }
                    if (wet[k] > 0) {
                        // ripples: horizontal streaks that roll toward the viewer. Depth runs
                        // along log(rows below the horizon) so far water packs into thin lines,
                        // and sideways frequency stops growing near the viewer so streaks stay long
                        const z = Math.log(depth[k] + 1.5) * (water.density ?? 20);
                        const across = x * 0.03 * Math.min(1, 30 / d);
                        const n = fbm(z * 0.5 - drift * waterLaps, across, 3, CP);
                        const crest = smooth(0.55, 0.75, n), trough = smooth(0.45, 0.3, n);
                        const s = (water.strength ?? 0.25) * wet[k];
                        r = mix(r, r * 0.7, trough * s) + crest * s * 0.35;
                        g = mix(g, g * 0.75, trough * s) + crest * s * 0.4;
                        b = mix(b, b * 0.85, trough * s) + crest * s * 0.45;
                    }
                    r = curve(r), g = curve(g), b = curve(b);
                    if (saturation !== 1) [r, g, b] = satur(r, g, b);
                    r *= lit * (1 + 0.1 * warm), g *= lit * (1 + 0.02 * warm), b *= lit * (1 - 0.12 * warm);
                }
                if (fog) {
                    // a band of fog sliding along, thickening and thinning once a loop
                    const band = smooth(fog.top - 3, fog.top + 3, y) * smooth(fog.bottom + 3, fog.bottom - 3, y);
                    if (band > 0) {
                        const n = fbm(x * 0.025 - drift, y * 0.12, 3, CP);
                        const a = band * smooth(0.4, 0.7, n) * fog.strength * (0.75 + 0.25 * Math.cos((TAU * t) / LOOP));
                        r = mix(r, fogCol[0], a), g = mix(g, fogCol[1], a), b = mix(b, fogCol[2], a);
                    }
                }
                R[k] = r, G[k] = g, B[k] = b;
            }
        }

        // glints: each flashes a whole number of times a loop
        const glintCol = nearest(1, 1, 0.97);
        for (const s of glints) {
            const v = Math.pow(Math.max(0, Math.sin(t * s.rate + s.phase)), 24);
            if (v < 0.35) continue;
            over[s.k] = v > 0.7 ? 3 : 2;
            overCol[s.k] = glintCol;
        }

        // birds riding thermals in slow ellipses, twice round a loop
        const DARK = nearest(0.11, 0.11, 0.14);
        (birds || []).forEach((bd, i) => {
            const a = (TAU * 2 * t) / LOOP + i * 2.4;
            const x = Math.round(bd.cx + bd.rx * Math.cos(a));
            const y = Math.round(bd.cy + bd.ry * Math.sin(a));
            if (x < 0 || x >= W || y < 0 || y >= H) return;
            over[y * W + x] = Math.floor((t * 3 + i) % 4) === 0 ? 1 : 2;
            overCol[y * W + x] = DARK;
        });

        customFrame(t, ctx);

        // --- to characters and palette colours -----------------------------------
        const rows = [];
        for (let y = 0; y < H; y++) {
            let line = "";
            for (let x = 0; x < W; x++) {
                const k = y * W + x;
                if (over[k] >= 0) {
                    line += UNIFORM ? UNI : DOTS[over[k]];
                    if (color) color[k] = overCol[k];
                    continue;
                }
                const cr = clamp(R[k]), cg = clamp(G[k]), cb = clamp(B[k]);
                const peak = Math.max(cr, cg, cb, 1e-4);
                // the tone curve: how big a dot each brightness gets
                const tn = skyTone && sky[k] ? skyTone : tone;
                const level = ctx.toneFor ? ctx.toneFor(k, peak) : clamp(tn.lift + tn.gain * Math.pow(peak, tn.gamma));
                const ramp = sky[k] ? SKY : LAND, cover = sky[k] ? SKY_COVER : LAND_COVER, top = ramp.length - 1;
                const step = Math.max(0, Math.min(top, Math.round(level * top + THRESH[k])));
                line += ramp[step];
                if (color && UNIFORM) {
                    color[k] = nearest(cr, cg, cb);
                } else if (color) {
                    // small dots are drawn brighter to make up for their size, but dark
                    // cells are not lifted past their own hue, so shadows stay dark
                    const want = step ? Math.min(1, (level + 0.06) / cover[step]) : 0;
                    const s = ((0.45 + 0.55 * want) * (0.55 + 0.45 * smooth(0.1, 0.45, level))) / Math.max(peak, 0.3);
                    color[k] = nearest(clamp(cr * s), clamp(cg * s), clamp(cb * s));
                }
            }
            rows.push(line);
        }
        return rows.join("\n");
    };
}

// ==== CUSTOM BEGIN: kept as-is when build-photo-piece.js rebuilds this file ====
// customInit runs once; customFrame runs every frame after the built-in effects and
// before the picture is turned into dots. Work in ctx: R/G/B (colour per cell, 0..1),
// over/overCol (claim a cell: dot size 1-3 and a palette index from ctx.nearest),
// base (the photo), sky/depth/wet masks, HORIZON, and ctx.toneFor = (k, peak) => level
// to change the tone curve for some cells. Time anything with ctx.perLoop(n) or a
// whole number of noise periods per loop so the piece repeats exactly.
function customInit(ctx) {}
function customFrame(t, ctx) {}
// ==== CUSTOM END ====

// the photo, 200 by 100, as rgb bytes; and where each column meets the sky
const HORIZON = __HORIZON__;
const PIXELS = "__PIXELS__";
