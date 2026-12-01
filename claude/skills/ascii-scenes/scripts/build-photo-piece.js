#!/usr/bin/env node
// Turns a photo into an animated ascii.rest piece (200 x 100 colour cells).
//
//   node build-photo-piece.js <config.json> <out-piece.js> [--preview <dir>]
//
// Steps: shrink the photo (macOS `sips`), crop a 2:1 band and average it to 200 x 100,
// paint out what `remove` lists by cloning nearby texture, find the horizon, fit a
// palette to the colours the piece will draw, and fill the template. If <out-piece.js>
// already exists, its CUSTOM block is carried over, so hand-written effects survive.
// --preview writes original.png and cleaned.png (4 px per cell) with a grid every 10
// cells (brighter every 50), the horizon in red and the removal boxes in yellow.
// See the skill's SKILL.md for every config field.
const fs = require('fs');
const path = require('path');
const os = require('os');
const { execFileSync } = require('child_process');

const [configPath, outPath] = process.argv.slice(2);
const previewDir = process.argv.includes('--preview') ? process.argv[process.argv.indexOf('--preview') + 1] : null;
if (!configPath || !outPath) {
  console.error('usage: node build-photo-piece.js <config.json> <out-piece.js> [--preview <dir>]');
  process.exit(1);
}
const cfg = JSON.parse(fs.readFileSync(configPath, 'utf8'));
const fail = (msg) => { console.error('error: ' + msg); process.exit(1); };
const W = 200, H = 100;
if (!cfg.title || !cfg.note) fail('config needs "title" and "note"');
if ([...cfg.note].length > 72) fail(`note is ${[...cfg.note].length} characters; the contract allows 72`);
const image = path.resolve(path.dirname(configPath), cfg.image);

// ---- 1. shrink with sips, then crop a 2:1 band and average to 200 x 100 in here ----
// (sips' own --cropOffset misbehaves at the edges, so it only resizes)
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'ascii-scenes-'));
const sips = (...args) => execFileSync('sips', args, { stdio: 'pipe' }).toString();
const dims = sips('-g', 'pixelWidth', '-g', 'pixelHeight', image);
const iw = +dims.match(/pixelWidth: (\d+)/)[1], ih = +dims.match(/pixelHeight: (\d+)/)[1];
sips('-Z', '1600', '-s', 'format', 'bmp', image, '--out', path.join(tmp, 'big.bmp'));

function readBmp(file) {
  const b = fs.readFileSync(file), off = b.readUInt32LE(10), w = b.readInt32LE(18), hRaw = b.readInt32LE(22);
  const h = Math.abs(hRaw), bpp = b.readUInt16LE(28) / 8, row = Math.ceil((w * bpp) / 4) * 4;
  const px = new Float32Array(w * h * 3);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) for (let c = 0; c < 3; c++) {
    px[(y * w + x) * 3 + c] = b[off + (hRaw < 0 ? y : h - 1 - y) * row + x * bpp + 2 - c] / 255;
  }
  return { w, h, px };
}
const big = readBmp(path.join(tmp, 'big.bmp'));
const sc = big.w / iw; // photo pixels -> working pixels
let cw = big.w, ch = Math.floor(big.w / 2);
if (ch > big.h) (ch = big.h), (cw = big.h * 2);
const cy = cfg.crop?.y !== undefined ? Math.round(cfg.crop.y * sc) : Math.round((big.h - ch) / 2);
const cx = cfg.crop?.x !== undefined ? Math.round(cfg.crop.x * sc) : Math.round((big.w - cw) / 2);
if (cy < 0 || cy + ch > big.h || cx < 0 || cx + cw > big.w) {
  fail(`crop doesn't fit: a ${Math.round(cw / sc)}x${Math.round(ch / sc)} band at x=${Math.round(cx / sc)}, y=${Math.round(cy / sc)} in a ${iw}x${ih} photo (y can go up to ${Math.floor((big.h - ch) / sc)})`);
}
const original = new Float32Array(W * H * 3);
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
  const x0 = cx + Math.floor((x * cw) / W), x1 = cx + Math.floor(((x + 1) * cw) / W);
  const y0 = cy + Math.floor((y * ch) / H), y1 = cy + Math.floor(((y + 1) * ch) / H);
  for (let c = 0; c < 3; c++) {
    let s = 0, n = 0;
    for (let yy = y0; yy < Math.max(y1, y0 + 1); yy++) for (let xx = x0; xx < Math.max(x1, x0 + 1); xx++) (s += big.px[(yy * big.w + xx) * 3 + c]), n++;
    original[(y * W + x) * 3 + c] = s / n;
  }
}

// ---- 2. paint out what `remove` lists ---------------------------------------------
// remove is one pass or a list of passes, each run on the previous one's result.
// A pass: rects [[x0, y0, x1, y1], ...] in cells (x1/y1 exclusive) to replace; line,
// a polyline splitting each column into above (background) and below (ground); above
// and below are clone offsets {dx, dy}, or {left, right, blend: [x0, x1]} to crossfade
// two offsets across columns x0..x1. Small subjects need short offsets; a subject
// with gear on both sides is easier in two passes.
const masks = [];
function inpaint(img, rm) {
  const mask = new Uint8Array(W * H);
  for (const [x0, y0, x1, y1] of rm.rects) for (let y = Math.max(0, y0); y < Math.min(H, y1); y++) for (let x = Math.max(0, x0); x < Math.min(W, x1); x++) mask[y * W + x] = 1;
  masks.push(mask);
  const line = rm.line || [[0, H], [W, H]];
  const lineY = (x) => { // carries on past its ends along the first and last segments
    let i = 1;
    while (i < line.length - 1 && x > line[i][0]) i++;
    const [ax, ay] = line[i - 1], [bx, by] = line[i];
    return ay + ((by - ay) * (x - ax)) / (bx - ax);
  };
  const cl = (v, hi) => Math.max(0, Math.min(hi, v));
  let ghosts = 0, clamped = 0;
  const src = (o, x, y) => {
    const sx = x + (o.dx || 0), sy = y + (o.dy || 0);
    if (sx < 0 || sx >= W || sy < 0 || sy >= H) clamped++;
    else if (mask[sy * W + sx]) ghosts++;
    return (cl(sy, H - 1) * W + cl(sx, W - 1)) * 3;
  };
  const out = Float32Array.from(img);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    if (!mask[y * W + x]) continue;
    const fill = y < lineY(x) ? rm.above : rm.below;
    if (!fill) fail('remove needs "above" and/or "below" fills for the cells on each side of its line');
    if (fill.left) {
      const k = Math.max(0, Math.min(1, (x - fill.blend[0]) / (fill.blend[1] - fill.blend[0])));
      const a = k < 1 ? src(fill.left, x, y) : 0, b = k > 0 ? src(fill.right, x, y) : 0;
      for (let c = 0; c < 3; c++) out[(y * W + x) * 3 + c] = (k < 1 ? img[a + c] * (1 - k) : 0) + (k > 0 ? img[b + c] * k : 0);
    } else {
      const a = src(fill, x, y);
      for (let c = 0; c < 3; c++) out[(y * W + x) * 3 + c] = img[a + c];
    }
  }
  if (ghosts) console.warn(`warning: ${ghosts} cloned cells were copied from inside the removal area, so traces of the subject may show; move the offsets further out`);
  if (clamped) console.warn(`warning: ${clamped} cloned cells reached past the frame edge and were clamped; shorten those offsets`);
  // soften seams: blur the mask's edge ring and the cells along the split line
  const soft = Float32Array.from(out);
  for (let y = 1; y < H - 1; y++) for (let x = 1; x < W - 1; x++) {
    const m = mask[y * W + x];
    const edge = [[1, 0], [-1, 0], [0, 1], [0, -1]].some(([dx, dy]) => mask[(y + dy) * W + x + dx] !== m);
    if (!edge && !(m && Math.abs(y - lineY(x)) < 1)) continue;
    for (let c = 0; c < 3; c++) {
      let s = 0;
      for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) s += out[((y + dy) * W + x + dx) * 3 + c];
      soft[(y * W + x) * 3 + c] = s / 9;
    }
  }
  return soft;
}
let img = original;
for (const pass of [].concat(cfg.remove || [])) if (pass.rects?.length) img = inpaint(img, pass);

// ---- 3. horizon: where each column stops being sky ---------------------------------
// auto: walk down each column while the colour stays close to the sky above it.
// {"row": 34} fixes it; {"line": [[x, y], ...]} draws it; false means no sky at all.
const hzCfg = cfg.horizon ?? {};
const at = (x, y, c) => img[(y * W + x) * 3 + c];
let hz;
if (hzCfg === false) hz = new Array(W).fill(0);
else if (hzCfg.row !== undefined) hz = new Array(W).fill(hzCfg.row);
else if (hzCfg.line) {
  const L = hzCfg.line;
  hz = Array.from({ length: W }, (_, x) => {
    let i = 1;
    while (i < L.length - 1 && x > L[i][0]) i++;
    const [ax, ay] = L[i - 1], [bx, by] = L[i];
    return Math.round(ay + ((by - ay) * (x - ax)) / (bx - ax));
  });
} else {
  const tol = hzCfg.tolerance ?? 0.09, start = hzCfg.start ?? 2;
  hz = [];
  for (let x = 0; x < W; x++) {
    const ref = [0, 1, 2].map((c) => (at(x, 0, c) + at(x, 1, c) + at(x, 2, c)) / 3);
    let y = start;
    while (y < H) {
      const d = Math.hypot(at(x, y, 0) - ref[0], at(x, y, 1) - ref[1], at(x, y, 2) - ref[2]);
      if (d > tol) break;
      for (let c = 0; c < 3; c++) ref[c] += (at(x, y, c) - ref[c]) * 0.35; // follow the sky's gradient
      y++;
    }
    hz.push(y);
  }
  hz = hz.map((_, x) => { const w = []; for (let d = -3; d <= 3; d++) w.push(hz[Math.max(0, Math.min(W - 1, x + d))]); return w.sort((a, b) => a - b)[3]; });
  hz = hz.map((y) => Math.max(hzCfg.min ?? 0, Math.min(hzCfg.max ?? H, y)));
}

// ---- 4. palette: dots are drawn at their hue scaled by brightness / max(peak, 0.3),
// times a dot-size factor, so fit k-means to colours normalised the same way ----------
let seed = 1;
const rand = () => ((seed = Math.imul(seed ^ (seed >>> 15), 2246822507) + 0x9e3779b9) >>> 0) / 4294967296; // repeatable
const samples = [];
// with one dot size everywhere (glyphs like " ●●●●") dots carry their true colour, so fit to
// the colours themselves, plus darker copies for any dimming the motion does
const glyphSet = new Set([...((cfg.effects?.glyphs ?? ' ·•●█') + (cfg.effects?.skyGlyphs ?? ''))].filter((g) => g !== ' '));
const uniform = glyphSet.size === 1;
const addHue = uniform
  ? (r, g, b) => { for (const f of [1, 0.8, 0.62, 0.45]) samples.push([r * f, g * f, b * f]); }
  : (r, g, b) => { const p = Math.max(r, g, b, 0.3); for (const f of [1, 0.86, 0.72, 0.58, 0.44]) samples.push([(r / p) * f, (g / p) * f, (b / p) * f]); };
for (let k = 0; k < W * H * 3; k += 6) { addHue(img[k], img[k + 1], img[k + 2]); addHue(img[k] * 1.06, img[k + 1] * 1.01, img[k + 2] * 0.94); }
for (let i = 0; i < 400; i++) addHue(0.85 + 0.15 * rand(), 0.88 + 0.12 * rand(), 0.92 + 0.08 * rand());
const ground = cfg.ground || '#2a2d36';
const extra = cfg.palette?.extra || [];
const K = cfg.palette?.size ?? Math.min(58, 61 - extra.length);
if (K + extra.length + 3 > 64) fail(`palette: ${K} fitted + ${extra.length} extra + 3 fixed colours is more than 64`);
let cent = [samples[0]];
const d2 = (a, b) => (a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2;
while (cent.length < K) {
  const d = samples.map((s) => Math.min(...cent.map((c) => d2(s, c))));
  let r = rand() * d.reduce((a, b) => a + b), i = 0;
  while ((r -= d[i]) > 0 && i < d.length - 1) i++;
  cent.push(samples[i]);
}
for (let it = 0; it < 12; it++) {
  const sum = cent.map(() => [0, 0, 0, 0]);
  for (const s of samples) { let best = 0, bd = 1e9; cent.forEach((c, i) => { const d = d2(s, c); if (d < bd) (bd = d), (best = i); }); sum[best][0] += s[0], sum[best][1] += s[1], sum[best][2] += s[2], sum[best][3]++; }
  cent = cent.map((c, i) => (sum[i][3] ? sum[i].slice(0, 3).map((v) => v / sum[i][3]) : c));
}
const toHex = (c) => '#' + c.map((v) => Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16).padStart(2, '0')).join('');
const palette = [...new Set([...cent.map(toHex), '#1c1d24', ground, '#ffffff', ...extra.map((s) => s.toLowerCase())])].sort();

// ---- 5. fill the template, keeping an existing CUSTOM block ------------------------
const D = {
  clouds: { cover: 0.56, opacity: 1 },
  shadows: { far: 0.45, near: 0.2, nearFrom: 14, nearTo: 40 },
  warmth: 0.4, contrast: 0.3, saturation: 1,
  // dots that end in a solid block, so bright areas merge instead of showing the cell
  // grid; the sky's curve stops a little short of full so it keeps some grain
  tone: { lift: 0.16, gain: 0.95, gamma: 0.72 }, skyTone: { gain: 0.82 }, dither: 'noise', glyphs: ' ·•●█',
  sparkle: true, birds: [], water: false, fog: false,
};
const E = { ...D, ...(cfg.effects || {}) };
for (const key of ['clouds', 'shadows', 'tone']) if (E[key] && cfg.effects?.[key]) E[key] = { ...D[key], ...cfg.effects[key] };
if (E.skyTone) E.skyTone = { ...E.tone, ...E.skyTone }; // fields left out follow the land's tone
if (E.water) E.water = { strength: 0.25, speed: 2, density: 20, glitter: 0.02, blue: 0.06, ...E.water };
if (E.fog) E.fog = { top: 30, bottom: 45, strength: 0.5, ...E.fog };
const loop = cfg.loop || 48;
const esc = (s) => String(s).replace(/\\/g, '\\\\').replace(/"/g, '\\"');
const slug = cfg.slug || cfg.title.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
const bytes = Buffer.from(Array.from(img, (v) => Math.round(Math.max(0, Math.min(1, v)) * 255)));
let out = fs.readFileSync(path.join(__dirname, '..', 'assets', 'photo-piece.template.js'), 'utf8')
  .replace('__SLUG__', slug)
  .replace('__DESCRIPTION__', cfg.description || cfg.note)
  .replace('__TITLE__', esc(cfg.title))
  .replace('__NOTE__', esc(cfg.note))
  .replace('__LOOP__', String(loop))
  .replace('__STILL__', String(cfg.still ?? 0))
  .replace('__GROUND__', ground)
  .replace('__PALETTE__', palette.map((p) => JSON.stringify(p)).join(', '))
  .replace('__HORIZON__', JSON.stringify(hz))
  .replace('__EFFECTS__', JSON.stringify(E))
  .replace('__PIXELS__', bytes.toString('base64'));
const BLOCK = /\/\/ ==== CUSTOM BEGIN[\s\S]*?\/\/ ==== CUSTOM END ====/;
if (fs.existsSync(outPath)) {
  const kept = fs.readFileSync(outPath, 'utf8').match(BLOCK);
  if (kept) { out = out.replace(BLOCK, () => kept[0]); console.log('kept the CUSTOM block from the existing file'); }
}
fs.writeFileSync(outPath, out);
console.log(`wrote ${outPath}: ${(out.length / 1024).toFixed(0)} KB, ${palette.length} colours, horizon rows ${Math.min(...hz)}-${Math.max(...hz)}`);

// ---- 6. previews ---------------------------------------------------------------------
if (previewDir) {
  fs.mkdirSync(previewDir, { recursive: true });
  const S = 4;
  const writePng = (name, data, overlay) => {
    const w = W * S, h = H * S, b = Buffer.alloc(54 + w * 3 * h);
    b.write('BM', 0); b.writeUInt32LE(b.length, 2); b.writeUInt32LE(54, 10); b.writeUInt32LE(40, 14);
    b.writeInt32LE(w, 18); b.writeInt32LE(-h, 22); b.writeUInt16LE(1, 26); b.writeUInt16LE(24, 28);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      const gx = Math.floor(x / S), gy = Math.floor(y / S), k = (gy * W + gx) * 3, p = 54 + (y * w + x) * 3;
      let rgb = [data[k], data[k + 1], data[k + 2]];
      const onGrid = (v) => v % S === 0 && Math.floor(v / S) % 10 === 0;
      if (onGrid(x) || onGrid(y)) {
        // a light line on dark ground, a dark line on light, stronger every 50 cells
        const major = (onGrid(x) && gx % 50 === 0) || (onGrid(y) && gy % 50 === 0);
        const ink = 0.3 * rgb[0] + 0.59 * rgb[1] + 0.11 * rgb[2] > 0.5 ? 0 : 1, k = major ? 0.75 : 0.4;
        rgb = rgb.map((v) => v * (1 - k) + ink * k);
      }
      const o = overlay(gx, gy, x % S, y % S);
      if (o) rgb = o;
      for (let c = 0; c < 3; c++) b[p + 2 - c] = Math.round(Math.max(0, Math.min(1, rgb[c])) * 255);
    }
    const bmp = path.join(tmp, name + '.bmp');
    fs.writeFileSync(bmp, b);
    sips('-s', 'format', 'png', bmp, '--out', path.join(previewDir, name + '.png'));
  };
  const masked = (gx, gy) => masks.some((m) => m[gy * W + gx]);
  const boxEdge = (gx, gy, sx, sy) => masked(gx, gy) && ((sx === 0 && !masked(gx - 1, gy)) || (sx === S - 1 && !masked(gx + 1, gy)) || (sy === 0 && !masked(gx, gy - 1)) || (sy === S - 1 && !masked(gx, gy + 1)));
  const horizonEdge = (gx, gy, sx, sy) => hzCfg !== false && gy === hz[gx] && sy === 0;
  writePng('original', original, (gx, gy, sx, sy) => (boxEdge(gx, gy, sx, sy) ? [1, 0.9, 0] : null));
  writePng('cleaned', img, (gx, gy, sx, sy) => (horizonEdge(gx, gy, sx, sy) ? [1, 0.15, 0.1] : null));
  console.log(`previews in ${previewDir}: original.png (removal boxes yellow), cleaned.png (horizon red); 4 px per cell, grid every 10 cells, brighter every 50`);
}
fs.rmSync(tmp, { recursive: true, force: true });
