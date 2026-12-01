#!/usr/bin/env node
// Checks a piece against the ascii.rest contract and times it.
//
//   node check-piece.mjs <piece.js> [--print 0,5,10]
//
// Every frame over the loop must be exactly `rows` lines of `cols` characters (by
// code point, so ·•● count as one), colour indices must stay inside the palette,
// a frame should cost well under 1000 / fps ms, and if meta.loop is set, frame(t)
// must equal frame(t + loop) in text and colour. --print dumps text frames at
// those times (useful for text pieces; colour pieces look like dots without colour).
import { pathToFileURL } from "node:url";
import { resolve } from "node:path";

const file = process.argv[2];
if (!file) {
    console.error("usage: node check-piece.mjs <piece.js> [--print 0,5,10]");
    process.exit(1);
}
const m = await import(pathToFileURL(resolve(file)).href);
const { meta } = m;
const problems = [];
for (const key of ["name", "category", "note", "cols", "rows", "fps"]) if (meta?.[key] === undefined) problems.push(`meta.${key} missing`);
if (typeof m.default !== "function") problems.push("no default export function");
if (problems.length) {
    console.error(problems.join("\n"));
    process.exit(1);
}

const t0 = performance.now();
const frame = m.default();
const init = performance.now() - t0;
const colored = Array.isArray(meta.palette);
const color = colored ? new Uint8Array(meta.cols * meta.rows) : undefined;
const span = meta.loop || 20;
let bad = 0, badColor = 0, n = 0;
const start = performance.now();
for (let t = 0; t < span; t += 1 / meta.fps * 3, n++) {
    const s = frame(t, colored ? { color } : {});
    const lines = s.split("\n");
    if (lines.length !== meta.rows || lines.some((l) => [...l].length !== meta.cols)) {
        if (bad++ < 3) console.error(`t=${t.toFixed(2)}: ${lines.length} rows, widths ${[...new Set(lines.map((l) => [...l].length))].join(",")}`);
    }
    if (colored && color.some((c) => c >= meta.palette.length)) badColor++;
}
const per = (performance.now() - start) / n;

// a piece that says it loops must draw the same picture one loop later
let seam = 0;
if (meta.loop) {
    for (let i = 0; i < 24; i++) {
        const t = (i * meta.loop) / 24 + 0.37;
        const ca = colored ? new Uint8Array(meta.cols * meta.rows) : undefined, cb = colored ? new Uint8Array(meta.cols * meta.rows) : undefined;
        const a = frame(t, colored ? { color: ca } : {}), b = frame(t + meta.loop, colored ? { color: cb } : {});
        let diff = 0;
        const la = [...a], lb = [...b];
        for (let k = 0; k < Math.max(la.length, lb.length); k++) if (la[k] !== lb[k]) diff++;
        if (colored) for (let k = 0; k < ca.length; k++) if (ca[k] !== cb[k]) diff++;
        if (diff) {
            if (seam++ < 3) console.error(`loop seam: t=${t.toFixed(2)} and t+${meta.loop} differ in ${diff} cells (something moves a non-whole number of cycles per loop)`);
        }
    }
}
const warnings = [];
if ([...meta.note].length > 72) warnings.push(`note is ${[...meta.note].length} characters (limit 72)`);
if (meta.fps && meta.still === undefined) warnings.push("no meta.still: readers who prefer reduced motion get t=0");
console.log(`${meta.name}: ${meta.cols}x${meta.rows} @ ${meta.fps}fps${colored ? `, ${meta.palette.length} colours` : ", text"}`);
console.log(`init ${init.toFixed(0)} ms, ${per.toFixed(2)} ms/frame (budget ${(1000 / meta.fps).toFixed(0)} ms), ${n} frames over ${span}s`);
for (const w of warnings) console.log("warning: " + w);
const failed = bad || badColor || seam;
console.log(failed ? `FAIL: ${bad} misshapen frames, ${badColor} with colour out of range, ${seam} of 24 loop checks differ` : `ok: every frame is the right shape${meta.loop ? " and it loops exactly" : ""}`);

const pi = process.argv.indexOf("--print");
if (pi > 0) for (const t of process.argv[pi + 1].split(",").map(Number)) console.log(`--- t=${t}\n${frame(t, colored ? { color } : {}).replace(/ +$/gm, "")}`);
process.exit(failed ? 1 : 0);
