// wasatch-dusk: the Salt Lake valley looking east just after sunset. Alpenglow
// burns on the Wasatch peaks, the earth's shadow climbs the range, stars come
// out, the valley grid lights up and I-15 streams below the inversion haze.
// A slow 40 second swing from dusk to night and back.
// Follows the ascii.rest piece contract: https://github.com/bas3line/ascii

export const meta = {
    name: "wasatch dusk",
    category: "scenes",
    note: "alpenglow fades off the wasatch as the valley lights come on",
    cols: 200,
    rows: 100,
    cell: 1,
    fps: 15,
    still: 15,
    ground: "#070910",
    palette: [
        // night and sky blues
        "#070910", "#0b0f1c", "#111829", "#172038", "#1e2a4a", "#27365c", "#33456e", "#445782", "#586b96",
        // violets and mauves
        "#2a2440", "#3b3156", "#4e3f68", "#63507a", "#7a6388", "#927696",
        // the belt of venus and the alpenglow
        "#b7849a", "#d495a6", "#e8a9b4", "#f2bcc0", "#f7d0cc",
        // embers and peach
        "#f0a37a", "#e88a5c", "#d9744a", "#ffcf9e",
        // snow, lit and in shadow
        "#c9cfe0", "#e3e7f2", "#f6f7fb", "#ffffff", "#6f7894", "#8790aa", "#a3aac0",
        // the valley floor and its smog
        "#0d0f1a", "#14141f", "#1d1a26", "#2a2230", "#3a2e35",
        // city lights: sodium, warm and cool white, tail lights
        "#ffb347", "#ffcc80", "#ffe9c4", "#dfe8ff", "#ff4a3d", "#ff8a3d",
    ],
};

const W = 200, H = 100;
const LOOP = 40;
const FLOOR = 74; // the valley floor starts here
const VX = 100, VY = 66; // where the valley's streets converge

const DOTS = " ·•●";
const COVER = [0, 0.3, 0.6, 1];
const BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5].map((v) => v / 16 - 0.47);

function hash(x, y, z = 0) {
    let h = Math.imul(x | 0, 374761393) + Math.imul(y | 0, 668265263) + Math.imul(z | 0, 1442695041);
    h = Math.imul(h ^ (h >>> 13), 1274126177);
    return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}
// Value noise, wrapping every `period` lattice cells in x when period > 0.
function noise(x, y, period) {
    const xi = Math.floor(x), yi = Math.floor(y);
    const fx = x - xi, fy = y - yi;
    const u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
    let x0 = xi, x1 = xi + 1;
    if (period) {
        x0 = ((xi % period) + period) % period;
        x1 = (x0 + 1) % period;
    }
    const a = hash(x0, yi), b = hash(x1, yi), c = hash(x0, yi + 1), d = hash(x1, yi + 1);
    return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
function fbm(x, y, octaves, period = 0) {
    let s = 0, n = 0, amp = 0.5, f = 1;
    for (let i = 0; i < octaves; i++) {
        s += amp * noise(x * f, y * f, period * f);
        n += amp;
        amp *= 0.5;
        f *= 2;
    }
    return s / n;
}
// Sharp-crested noise for ridgelines and gullies.
const ridged = (x, y, octaves) => 1 - Math.abs(fbm(x, y, octaves) * 2 - 1);

const clamp = (v) => (v < 0 ? 0 : v > 1 ? 1 : v);
const smooth = (a, b, v) => {
    const k = clamp((v - a) / (b - a));
    return k * k * (3 - 2 * k);
};
const mix = (a, b, k) => a + (b - a) * k;
const hex = (s) => [1, 3, 5].map((i) => parseInt(s.slice(i, i + 2), 16) / 255);
const mix3 = (a, b, k, out) => {
    out[0] = mix(a[0], b[0], k), out[1] = mix(a[1], b[1], k), out[2] = mix(a[2], b[2], k);
    return out;
};
function ramp(stops, v, out) {
    let i = 1;
    while (i < stops.length - 1 && v > stops[i][0]) i++;
    const a = stops[i - 1], b = stops[i];
    return mix3(a[1], b[1], clamp((v - a[0]) / (b[0] - a[0])), out);
}
const stops = (list) => list.map(([v, c]) => [v, hex(c)]);

// The sky from the top of the frame to the foot of the range, at dusk and at night.
// Dusk has the belt of venus: a pink band over the blue-grey of the earth's shadow.
const SKY_DUSK = stops([
    [0, "#18224a"], [0.28, "#2b3768"], [0.44, "#4e5486"], [0.56, "#a888aa"],
    [0.63, "#d49cb4"], [0.72, "#8a86a8"], [1, "#6a7090"],
]);
// night keeps a glow at the horizon: the valley's light thrown up into the haze
const SKY_NIGHT = stops([
    [0, "#05070f"], [0.28, "#0d1328"], [0.5, "#1c2444"], [0.72, "#2c2c4c"], [1, "#4a3448"],
]);

// The range, back to front: the high wall of peaks, the mid ridges, the bench.
// The wall stands `wall` cells high all along; each peak is [x, height, reach],
// a pointed rise on top of it, and detail adds crags.
const LAYERS = [
    { base: 63, wall: 8, peaks: [[18, 12, 16], [54, 19, 15], [90, 25, 13], [117, 20, 12], [151, 29, 16], [186, 14, 15]], detail: 9, scale: 0.055, haze: 0.28, snow: true },
    { base: 68, wall: 3, peaks: [[12, 6, 16], [46, 9, 18], [100, 7, 15], [138, 10, 17], [194, 6, 14]], detail: 4, scale: 0.06, haze: 0.16, snow: false },
    { base: 74, wall: 2, peaks: [[30, 3, 22], [86, 4, 24], [130, 2.5, 20], [178, 4, 22]], detail: 1.5, scale: 0.05, haze: 0.05, snow: false },
];

const C = (s) => hex(s);
const ROCK_SHADOW = C("#34345a"), ROCK_GLOW = C("#d8826a"), ROCK_NIGHT = C("#090b14");
const SNOW_SHADOW = C("#8790aa"), SNOW_GLOW = C("#ffdcb8"), SNOW_NIGHT = C("#6a7598");
const FLOOR_DUSK = C("#2a2632"), FLOOR_NIGHT = C("#0b0d16");
const HAZE_DUSK = C("#7e6c8a"), HAZE_NIGHT = C("#3a2e35");
const LIGHTS = [C("#ffb347"), C("#ffe9c4"), C("#dfe8ff")];
const HEAD = C("#ffe9c4"), TAIL = C("#ff4a3d");
const STAR = C("#f6f7fb");

export default function wasatchDusk() {
    const P = meta.palette.map(hex);
    const N = W * H;
    const lut = new Uint8Array(32768).fill(255);
    const nearest = (r, g, b) => {
        const k = (Math.min(31, (r * 31.99) | 0) << 10) | (Math.min(31, (g * 31.99) | 0) << 5) | Math.min(31, (b * 31.99) | 0);
        if (lut[k] !== 255) return lut[k];
        let best = 0, bd = 1e9;
        for (let i = 0; i < P.length; i++) {
            const dr = P[i][0] - r, dg = P[i][1] - g, db = P[i][2] - b;
            const d = 0.3 * dr * dr + 0.5 * dg * dg + 0.2 * db * db;
            if (d < bd) (bd = d), (best = i);
        }
        return (lut[k] = best);
    };

    // --- built once: ridgelines, rock texture, snow, city lights -------------
    const top = LAYERS.map((L, li) => {
        const row = new Float32Array(W);
        for (let x = 0; x < W; x++) {
            let h = 0;
            for (const [px, ph, pw] of L.peaks) h = Math.max(h, ph * Math.exp(-Math.abs(x - px) / pw));
            h += L.wall + L.detail * (ridged(x * L.scale, li * 9.3, 4) - 0.35);
            row[x] = L.base - Math.max(1, h);
        }
        return row;
    });
    // a surface for the faces: height falls away below the crest, cut by gullies;
    // its slope across x says whether a face turns toward the last light or away
    const surface = (li, x, y) => {
        const xc = Math.max(0, Math.min(W - 1, Math.round(x)));
        return (LAYERS[li].base - top[li][xc]) * 0.8 - (y - top[li][xc]) * 0.35 + 5 * ridged(x * 0.11 + li * 40, y * 0.05, 3);
    };
    const minTop = top.map((row) => Math.min(...row));

    // which layer each cell shows (-1 sky, 3 floor), its altitude and texture
    const layer = new Int8Array(N), alt = new Float32Array(N), tex = new Float32Array(N), snow = new Float32Array(N);
    for (let y = 0; y < H; y++) {
        for (let x = 0; x < W; x++) {
            const k = y * W + x;
            if (y >= FLOOR) { layer[k] = 3; continue; }
            let li = -1;
            for (let i = LAYERS.length - 1; i >= 0; i--) if (y + 0.5 >= top[i][x]) { li = i; break; }
            layer[k] = li;
            if (li < 0) continue;
            const L = LAYERS[li];
            alt[k] = clamp((L.base - y) / (L.base - minTop[li]));
            // faces rising to the right turn west, toward the light; the crest catches a rim
            const gully = ridged(x * 0.13 + li * 40, y * 0.045, 3);
            const slope = (surface(li, x + 1, y) - surface(li, x - 1, y)) / 2;
            const rim = y - top[li][x] < 1.2 ? 0.2 : 0;
            tex[k] = clamp(0.55 + 0.35 * Math.tanh(slope * 0.9) + 0.15 * gully + rim) * 1.15;
            if (L.snow) snow[k] = smooth(0.42, 0.7, alt[k] + 0.3 * (fbm(x * 0.14, y * 0.3, 3) - 0.5)) * (0.55 + 0.45 * gully);
        }
    }

    // the valley grid: lights cluster on streets that run toward the range
    const lights = [];
    // a few homes up on the bench and in the canyon mouths
    for (let y = 60; y < FLOOR; y++) {
        for (let x = 0; x < W; x++) {
            const li = layer[y * W + x];
            if (li < 1 || hash(x, y, 5) > (li === 2 ? 0.05 : 0.012)) continue;
            lights.push({ k: y * W + x, x, y, col: hash(x, y, 2) < 0.7 ? 0 : 1, on: 0.2 + hash(x, y, 3) * 0.6, tw: hash(x, y, 4), near: 0 });
        }
    }
    for (let y = FLOOR + 1; y < H; y++) {
        const d = y - VY;
        for (let x = 0; x < W; x++) {
            const a = (x - VX) / d, wz = 1 / d;
            const ns = smooth(0.82, 1, 0.5 + 0.5 * Math.cos(2 * Math.PI * a * 1.25));
            const ew = smooth(0.78, 1, 0.5 + 0.5 * Math.cos(2 * Math.PI * wz * 60));
            // the far valley packs more city into each cell
            const density = (0.06 + 0.42 * Math.max(ns, ew)) * (1 + 1.6 * (1 - smooth(FLOOR, H, y)));
            if (hash(x, y, 1) >= density * 0.55) continue;
            const h2 = hash(x, y, 2);
            lights.push({
                k: y * W + x, x, y,
                col: h2 < 0.55 ? 0 : h2 < 0.85 ? 1 : 2,
                on: hash(x, y, 3) * 0.75, // lights switch on in a scatter as it darkens
                tw: hash(x, y, 4),
                near: smooth(FLOOR, H, y),
            });
        }
    }

    // I-15 crossing the valley floor
    const hwy = (x) => 96 - (17 * x) / W;
    const CARS = 26;

    // --- per frame ------------------------------------------------------------
    const R = new Float32Array(N), G = new Float32Array(N), B = new Float32Array(N);
    const over = new Int8Array(N); // cells a light, star or car has claimed: -1 none
    const overC = new Float32Array(N * 3), overL = new Float32Array(N);
    const tmp = [0, 0, 0], a3 = [0, 0, 0], b3 = [0, 0, 0];

    return (time, { color } = {}) => {
        const t = time;
        // 0 at dusk, 1 at full night; it lingers at both ends
        const night = smooth(0.08, 0.92, 0.5 - 0.5 * Math.cos((2 * Math.PI * t) / LOOP));
        const glow = 1 - smooth(0.15, 0.6, night); // how much alpenglow is left
        const shadowLine = mix(0.12, 1.15, smooth(0, 0.55, night)); // the earth's shadow climbing
        over.fill(-1);

        mix3(HAZE_DUSK, HAZE_NIGHT, night, a3);
        const hz = [a3[0], a3[1], a3[2]];

        for (let y = 0; y < H; y++) {
            const v = Math.min(1, y / 66);
            ramp(SKY_DUSK, v, a3);
            ramp(SKY_NIGHT, v, b3);
            const skyR = mix(a3[0], b3[0], night), skyG = mix(a3[1], b3[1], night), skyB = mix(a3[2], b3[2], night);
            // the inversion: a lid of haze over the foot of the range and the valley
            const band = smooth(50, 68, y) * smooth(92, 74, y);
            for (let x = 0; x < W; x++) {
                const k = y * W + x;
                const li = layer[k];
                let r, g, b;
                if (li < 0) {
                    r = skyR, g = skyG, b = skyB;
                } else if (li === 3) {
                    const near = smooth(FLOOR, H, y);
                    mix3(FLOOR_DUSK, FLOOR_NIGHT, night, tmp);
                    const f = 1 - 0.35 * near;
                    r = tmp[0] * f, g = tmp[1] * f, b = tmp[2] * f;
                } else {
                    const s = snow[k];
                    const lit = smooth(shadowLine - 0.07, shadowLine + 0.07, alt[k]) * glow;
                    mix3(ROCK_SHADOW, SNOW_SHADOW, s, a3);
                    mix3(ROCK_GLOW, SNOW_GLOW, s, b3);
                    mix3(a3, b3, lit, tmp);
                    mix3(ROCK_NIGHT, SNOW_NIGHT, s, a3);
                    mix3(tmp, a3, smooth(0.3, 0.85, night), tmp);
                    const tx = tex[k];
                    // farther ridges sink into the sky's colour
                    const hzK = LAYERS[li].haze;
                    r = mix(tmp[0] * tx, skyR, hzK), g = mix(tmp[1] * tx, skyG, hzK), b = mix(tmp[2] * tx, skyB, hzK);
                }
                if (band > 0) {
                    const h = band * (0.05 + 0.4 * smooth(0.35, 0.8, fbm(x * 0.03 + t * 0.06, y * 0.22, 3)));
                    r = mix(r, hz[0], h), g = mix(g, hz[1], h), b = mix(b, hz[2], h);
                }
                R[k] = r, G[k] = g, B[k] = b;
            }
        }

        // stars, only in clear sky, more of them as it darkens
        const starK = smooth(0.25, 0.8, night);
        if (starK > 0) {
            for (let y = 0; y < 56; y++) {
                for (let x = 0; x < W; x++) {
                    const k = y * W + x;
                    if (layer[k] !== -1 || hash(x, y, 7) > 0.02) continue;
                    const h = hash(x, y, 8);
                    const b = starK * (1.1 - y / 55) * (0.6 + 0.4 * Math.sin(t * (1.2 + h * 2.5) + h * 40)) * (0.6 + h);
                    if (b < 0.12) continue;
                    over[k] = b > 0.55 ? 2 : 1;
                    overC[k * 3] = STAR[0], overC[k * 3 + 1] = STAR[1], overC[k * 3 + 2] = STAR[2];
                    overL[k] = Math.min(1, b);
                }
            }
        }

        // city lights, switching on as the light goes, shimmering through the haze
        const cityOn = night + 0.18;
        for (const L of lights) {
            const on = smooth(L.on, L.on + 0.1, cityOn);
            if (on <= 0) continue;
            const shimmer = 0.7 + 0.3 * Math.sin(t * (2 + L.tw * 4) + L.tw * 30) * (1 - L.near);
            const b = on * shimmer * (0.8 + 0.2 * L.near);
            if (b < 0.15) continue;
            const c = LIGHTS[L.col];
            over[L.k] = b > 0.7 && L.near > 0.5 ? 3 : b > 0.45 ? 2 : 1;
            overC[L.k * 3] = c[0], overC[L.k * 3 + 1] = c[1], overC[L.k * 3 + 2] = c[2];
            overL[L.k] = b;
        }

        // traffic: headlights heading north in one lane, tail lights south in the other
        for (let lane = 0; lane < 2; lane++) {
            for (let i = 0; i < CARS; i++) {
                const sp = 0.012 * (1 + hash(i, lane, 9) * 0.5);
                let u = (i / CARS + hash(i, lane, 10) * 0.03 + t * sp) % 1;
                if (lane === 1) u = 1 - u;
                const x = Math.floor(u * W);
                const y = Math.round(hwy(x)) + lane;
                if (y < FLOOR || y >= H) continue;
                const k = y * W + x;
                const c = lane === 0 ? HEAD : TAIL;
                over[k] = 2;
                overC[k * 3] = c[0], overC[k * 3 + 1] = c[1], overC[k * 3 + 2] = c[2];
                overL[k] = 0.9;
            }
        }

        // --- to characters and palette colours ---------------------------------
        const rows = [];
        for (let y = 0; y < H; y++) {
            let line = "";
            for (let x = 0; x < W; x++) {
                const k = y * W + x;
                if (over[k] >= 0) {
                    line += DOTS[over[k]];
                    if (color) {
                        const l = overL[k];
                        color[k] = nearest(clamp(overC[k * 3] * l + R[k] * (1 - l)), clamp(overC[k * 3 + 1] * l + G[k] * (1 - l)), clamp(overC[k * 3 + 2] * l + B[k] * (1 - l)));
                    }
                    continue;
                }
                const cr = R[k], cg = G[k], cb = B[k];
                const peak = Math.max(cr, cg, cb, 1e-4);
                // the range keeps a little texture at dusk, then goes to silhouette
                const floor = layer[k] < 0 ? 0.18 : layer[k] === 3 ? 0.12 : 0.22 * (1 - night);
                const level = clamp(floor + (1 - floor) * Math.pow(peak, 0.85) * 0.95);
                const step = Math.max(0, Math.min(3, Math.round(level * 3 + BAYER[(y & 3) * 4 + (x & 3)])));
                line += DOTS[step];
                if (color) {
                    // small dots are drawn brighter to make up for their size
                    const want = step ? Math.min(1, (level + 0.06) / COVER[step]) : 0;
                    const s = ((0.3 + 0.7 * want) * (0.4 + 0.6 * smooth(0.14, 0.5, level))) / peak;
                    color[k] = nearest(clamp(cr * s), clamp(cg * s), clamp(cb * s));
                }
            }
            rows.push(line);
        }
        return rows.join("\n");
    };
}
