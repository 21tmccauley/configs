#!/usr/bin/env node
// Renders a piece's frames to a PNG, without a browser, so you can look at it.
//
//   node render-frames.mjs <piece.js> <out.png> [--t 0,12,24] [--px 4] [--region x0,y0,x1,y1]
//
// --px 4 is about what a reader sees (a 200-column piece in a 720-800 px column);
// use 7-10 with --region (cells, x1/y1 exclusive) to inspect a detail.
//
// Frames are stacked top to bottom, one per time. Each cell is drawn as a round
// dot sized by its character (· small, • medium, ● large, blocks and letters full),
// in its palette colour on the ground, which is close to how the library's canvas
// player looks. Text pieces draw light ink on dark. Needs macOS `sips` for the PNG
// (without it, the .bmp next to the output is the same picture).
import { pathToFileURL } from "node:url";
import { resolve, dirname, join } from "node:path";
import { writeFileSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { execFileSync } from "node:child_process";

const [file, out] = process.argv.slice(2);
if (!file || !out) {
    console.error("usage: node render-frames.mjs <piece.js> <out.png> [--t 0,12,24] [--px 5]");
    process.exit(1);
}
const arg = (name, d) => (process.argv.includes(name) ? process.argv[process.argv.indexOf(name) + 1] : d);
const m = await import(pathToFileURL(resolve(file)).href);
const { cols, rows, palette, ground = "#151515", cell = 2, loop = 20 } = m.meta;
const times = arg("--t", [0, loop / 3, (2 * loop) / 3].map((v) => +v.toFixed(1)).join(",")).split(",").map(Number);
const px = Number(arg("--px", 4));
const [rx0, ry0, rx1, ry1] = arg("--region", `0,0,${cols},${rows}`).split(",").map(Number);
const rc = rx1 - rx0, rr = ry1 - ry0;
const cw = px, ch = palette ? px * cell : px * 2, gap = 6;
const hex = (s) => [1, 3, 5].map((i) => parseInt(s.slice(i, i + 2), 16));
const pal = palette ? palette.map(hex) : null;
const bg = hex(ground), ink = [225, 225, 225];
// dot radii as a share of the cell, matched to how much of a cell each glyph inks
const SIZE = { " ": 0, "·": 0.11, ".": 0.11, "•": 0.21, ":": 0.18, "●": 0.34 };

const W = rc * cw, H = times.length * (rr * ch + gap) - gap;
const img = Buffer.alloc(W * H * 3);
for (let i = 0; i < W * H; i++) img.set(bg, i * 3);
const frame = m.default();
times.forEach((t, fi) => {
    const color = pal ? new Uint8Array(cols * rows) : undefined;
    const lines = frame(t, color ? { color } : {}).split("\n").map((l) => [...l]);
    const oy = fi * (rr * ch + gap);
    for (let y = ry0; y < ry1; y++) for (let x = rx0; x < rx1; x++) {
        const c = lines[y]?.[x] ?? " ";
        const size = c in SIZE ? SIZE[c] : 0.42;
        if (!size) continue;
        const rgb = pal ? pal[color[y * cols + x]] : ink;
        if (c === "█") { // a full block fills its cell
            for (let yy = 0; yy < ch; yy++) for (let xx = 0; xx < cw; xx++) img.set(rgb, ((oy + (y - ry0) * ch + yy) * W + (x - rx0) * cw + xx) * 3);
            continue;
        }
        const cx = (x - rx0) * cw + cw / 2, cy = oy + (y - ry0) * ch + ch / 2, r = size * Math.min(cw, ch) + 0.3;
        for (let yy = Math.floor(cy - r); yy <= cy + r; yy++) for (let xx = Math.floor(cx - r); xx <= cx + r; xx++) {
            if (xx < 0 || yy < 0 || xx >= W || yy >= H || (xx + 0.5 - cx) ** 2 + (yy + 0.5 - cy) ** 2 > r * r) continue;
            img.set(rgb, (yy * W + xx) * 3);
        }
    }
});

const tmp = mkdtempSync(join(tmpdir(), "render-"));
const bmp = join(tmp, "f.bmp"), row = Math.ceil((W * 3) / 4) * 4, b = Buffer.alloc(54 + row * H);
b.write("BM", 0); b.writeUInt32LE(b.length, 2); b.writeUInt32LE(54, 10); b.writeUInt32LE(40, 14);
b.writeInt32LE(W, 18); b.writeInt32LE(-H, 22); b.writeUInt16LE(1, 26); b.writeUInt16LE(24, 28);
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const p = 54 + y * row + x * 3, k = (y * W + x) * 3;
    b[p] = img[k + 2], b[p + 1] = img[k + 1], b[p + 2] = img[k];
}
writeFileSync(bmp, b);
try {
    execFileSync("sips", ["-s", "format", "png", bmp, "--out", resolve(out)], { stdio: "pipe" });
} catch {
    writeFileSync(resolve(out).replace(/\.png$/, ".bmp"), b);
    console.log("sips not available; wrote a .bmp instead");
}
rmSync(tmp, { recursive: true, force: true });
console.log(`rendered t=${times.join(", ")} to ${out} (${W}x${H})`);
