# Piece craft

How ascii.rest pieces work, how the colour scenes get their look, and what has gone wrong before.

## Contents
1. The contract
2. Text pieces vs colour pieces
3. The colour-scene technique (halftone + palette)
4. Motion that loops
5. Building a scene from layers, and recipes for photo scenes (water, falls, fog, boats, city lights)
6. Lessons from earlier pieces
7. Embedding anywhere

## 1. The contract

A piece is an ES module:

```js
export const meta = {
  name: "wasatch dusk",   // lowercase display name
  category: "scenes",     // scenes, shapes, space, physics, nature, creatures, objects, generative, effects, ui, data, type, logos, ...
  note: "alpenglow fades off the wasatch as the valley lights come on", // lowercase, at most 72 chars
  cols: 200, rows: 100,   // every frame is exactly this many cells
  fps: 15,                // 0 for a still
  // optional:
  loop: 40,               // seconds, if it repeats exactly (used for SVG export)
  still: 15,              // the moment shown to readers who prefer reduced motion
  palette: ["#070910", /* up to 64 */],  // makes it a colour piece, drawn on a canvas
  ground: "#070910",      // colour behind a colour piece
  cell: 1,                // canvas cell height in cell widths: 2 (character-shaped, default) or 1 (square)
};

export default function myPiece(options) {
  // build anything expensive once, here
  return (t, env = {}) => {
    // env.paper: true when ink is dark on a light page (text pieces can flip a shading ramp)
    // env.color: for colour pieces, a Uint8Array(cols * rows) to fill with palette indices
    return "rows joined by \n, each exactly cols characters";
  };
}
```

The player handles timing, sizing, pausing when the piece is off-screen or the tab is hidden, and reduced motion (it shows `still`). Widths are counted in code points, so `·`, `•` and `●` each count as one. Use only characters that are one cell wide in every monospace font: ASCII, box drawing (U+2500–257F), blocks (U+2580–259F) and `· • ●`. The library ships a small fallback font for the box-drawing and block ranges.

## 2. Text pieces vs colour pieces

- **Text pieces** (no palette) draw in the element's `color` and `font-size`. On a site with light and dark themes they follow the theme for free. Best for diagrams, UI, type and story pieces. Size them with CSS `font-size`; a 64-column piece fits a 720 px column at about 15 px.
- **Colour pieces** draw on a canvas as wide as the element, with their own `ground`. They don't follow the theme, so treat them like a photo. Best for scenes. Use `cell: 1` and 200×100 for a 2:1 picture with square cells.

## 3. The colour-scene technique

Every colour scene here (and the library's `cloud-sea`) uses the same pipeline. Copy it rather than inventing a new one:

1. **Work in real colour.** Compute an RGB value from 0 to 1 for every cell, as a shader would: gradients, noise, lighting.
2. **Halftone the brightness into dot size.** The ramp is `" ·•●█"` (see the grid problem below), or `" ·•●"` for dark scenes. `level = f(peak)`, where peak is the brightest channel. Add a 4×4 Bayer dither (`BAYER[(y & 3) * 4 + (x & 3)]`) before rounding to a step from 0 to 3. Dot size carries the light; the eye reads larger dots as brighter.
3. **Colour each dot at full strength, but not the darkest ones.** Divide the RGB by `max(peak, 0.3)` so a small dot in a mid-tone still shows its true hue, then scale by a factor that dims only the smallest steps. The floor of 0.3 matters: dividing near-black cells by their own tiny peak lifts them to full brightness, and a dark pine forest became a pale mint haze that way. Snap to the palette with a 32×32×32 lookup table (`nearest()`), which keeps it fast.
4. **The palette** holds up to 64 colours. Pick them to cover the hues the scene actually uses at full strength. For photos, `build-photo-piece.js` fits them by k-means to peak-normalised hues.

The **tone curve** in step 2 sets the mood:
- Night or dusk scenes: `level = floor + (1 - floor) * peak^0.85 * 0.95` with a low floor. Dark areas become empty ground, which is moody and right.
- Daylight and photos: `level = 0.16 + 0.95 * peak^0.72`. Without this lift, midtones turn into small dots on a dark ground and the whole picture goes muddy (this happened on the first summit render).

**The grid problem.** Every character sits in a fixed cell, so a flat bright area drawn as one dot per cell shows the lattice itself, like a screen door. An ordered (Bayer) dither makes it worse by adding its own repeating pattern. Different dithers didn't fix it, and shrinking the sky's dots just let the dark ground through and turned the sky murky. What works is ending the glyph ramp in a solid block, `" ·•●█"`: the brightest cells merge into a continuous field, and the dots carry the midtones and shadows. Use the same ramp on land and sky so the horizon isn't a change of style, and let the sky stop just short of full (`skyTone.gain` about 0.82) so it keeps a little grain. With five steps, round `level * 4` instead of `level * 3`, and take each step's coverage as `i / 4` for the colour compensation.

Cost: aim for under 3 ms a frame at 200×100 (the budget at 15 fps is 67 ms). Build static fields (terrain, textures, masks, star positions) once, outside the frame function. Per frame, do only what moves.

## 4. Motion that loops

- Drive slow cycles with cosines of `t / LOOP` (day to night: `0.5 - 0.5 * cos(2πt / LOOP)`, then `smooth()` it to linger at both ends).
- Drift noise with a **periodic** value noise. `noise(a, b, period)` wraps only in its first argument, so put the moving axis first: `noise(x - t * v, y, P)` drifts sideways, and `noise(y - t * v, x, P)` falls (waterfalls, rain, rising mist). Choose the speed so the drift covers a whole number of periods per loop: `WIND = PERIOD / LOOP`, times an integer. 1.3 periods per loop left a visible jump of 5,600 cells.
- Per-element variety comes from a stable `hash(x, y, salt)`. Never use `Math.random()` inside a frame, or it flickers and won't loop.
- Twinkle and shimmer: `sin(t * rate + phase)` with the phase taken from the hash and the rate a whole number of cycles per loop: `rate = 2π * n / LOOP`, with `n` an integer from the hash (the template's `perLoop(n)`). A random real-valued rate never repeats. For a glint, raise a positive sine to a high power (24) so it flashes briefly.
- **A time-of-day cycle has to come back.** The usual choice is `0.5 - 0.5 * cos(2πt / LOOP)` (day, night, day), which plays the sunset backwards on the return. That's fine and nobody notices, provided the slow middle (the best moment, usually blue hour) gets most of the time: shape it with `smooth(0.1, 0.9, ...)`. The alternatives are night to morning (a sunrise, with different light) or a hard cut, which looks like a glitch.
- `check-piece.mjs` compares `frame(t)` with `frame(t + loop)` whenever `meta.loop` is set. Trust it, not your eye.

## 5. Building a scene from layers

As in `wasatch-dusk.js`:
- **Sky:** colour stops by height (`ramp(stops, v)`), one set per time of day, mixed by the time value. Add haze with low-frequency fbm.
- **Ridgelines:** for each layer, a height per column. Use pointed peaks (`exp(-|x - px| / reach)`, not Gaussians, which look like hills), plus `ridged()` noise for crags and a `wall` so ranges read as continuous.
- **Faces:** build a surface that falls away below the crest, cut with gullies, and shade it by its slope across x, so one side of each peak is lit and the other is in shade.
- **Atmosphere:** mix far layers toward the sky colour (aerial perspective), and run a band of drifting haze where the ground meets the range.
- **Ground in perspective:** pick a vanishing point and map row `y` to depth `1 / (y - vy)`. Lights cluster along street lines in that space, and the far rows get more lights per cell.
- **Overlay:** stars, lights, cars and birds claim a cell and its colour after the base pass, mixed toward the base colour by their brightness.

### Recipes for photo scenes

These were worked out on test photos (a fjord, a city at dusk, a rocky shore, a forest waterfall and a mountain lake). Put them in the `CUSTOM` block.

- **Water** (the built-in `water` effect does this): find the water as blue cells below the horizon, or inside a polygon. Then:
  - Ripples in perspective: depth is `log(rows below horizon + 1.5) * 20`. Sideways frequency is `x * 0.03 * min(1, 30 / d)`, so streaks stay long and horizontal. Plain ground-plane noise (`x / d`) gives radial streaks that converge on a point, which look wrong.
  - Crests lean toward the sky's colour, troughs toward deep blue.
  - Glitter on mid-bright water only. On white sky reflections a white glint is invisible.
  - Reflections shiver if each water cell samples `ctx.base` at a position wobbled by the ripple noise.
- **Falling water:** flood-fill a mask from a seed cell over the bright cells of the falls. Slide strands down with `noise(y * a - t * v, x * b, P)`, faster toward the bottom (about 6 cells/s at the lip, 26 at the pool). Add mist billowing up from the pool with rising fbm in an ellipse.
- **A creek or river:** a hand-placed polyline. Carry foam along it by distance along the line.
- **Fog:** a band (the built-in `fog`) or a patch over the far valley that drifts and breathes once a loop. Keep it thin enough that ridgelines still show through.
- **Boats:** enter from an edge, slow with distance (speed times depth), leave a V wake whose arms open behind the boat, and fade into the haze before the loop ends.
- **City from day to night:** rewrite `R/G/B` from `base`, mixing toward a blue, darker night version by a `dusk` value. Put windows only on cells that are bright in the photo (facades), each switching on at its own `dusk` threshold. Then the gaps between towers and the dark buildings stay dark and the skyline still reads. Add sodium orange for streets, blinking red beacons on the tallest points, and a plane with a strobe. Add the night colours with `palette.extra`.
- **Per-region tone:** `ctx.toneFor = (k, peak) => ...` lets water and sky keep the daylight curve while near rock gets a flatter one (`0.04 + 0.96 * peak`) that keeps its texture.

## 6. Lessons from earlier pieces

- **Gaussian peaks look like rounded hills.** Use pointed peaks with crag noise.
- **The night range disappeared into the sky.** Make the rock near-black, give the sky a glow at the horizon (light pollution), and drop the halftone floor for the range as night falls. A silhouette needs contrast.
- **A sky band hidden behind the range** (the Belt of Venus) wasn't seen at all. Place sky features where the sky is actually visible above the peaks.
- **When sky and peaks share a hue, the peaks vanish.** Warm the alpenglow toward orange and keep the sky cooler.
- **Daylight photos rendered dark.** Use the daylight tone curve and a lighter `ground`.
- **Heavy cloud shadows on the subject or foreground** got called out first. Keep near shadows light (about 0.2) and far ones stronger (about 0.45).
- **Unicode symbols broke a text grid** (☐ ✓). Stay inside box drawing, blocks and `·•●`.
- **The site's `pre` styles leaked onto the piece:** a code-block background, padding and line-height 1.6. Reset them for the piece's `pre`.
- **Eleventy's dev server doesn't reload config changes** (shortcodes, passthrough). Restart it.
- **Glints fire on anything bright and cool**, including bleached driftwood, pale rock and sky reflections. Limit them to where light would actually flash, such as water or snow.
- **`warmth` at 1 reads as an orange cast**, not evening. Keep it at 0.2–0.4 unless the scene is a sunset.
- **`sips --cropOffset` crops wrongly at the edges** (0 centres the crop, and the exact bottom edge skips it). The build script no longer uses it.
- **A forced cream palette entry pulled light greys toward cream.** Let the photo decide; add exact colours with `palette.extra`.
- **Small dots sat off-centre next to big ones.** The library's canvas player centres each glyph's em box, not its ink, and in most monospace fonts `•` sits about 12% of the font size above centre (`·` about 9%) while `●` is centred. Mixed sizes then look jumbled. Tate's blog serves a patched `mount.js` (`vendor/ascii-rest/mount.js`) that shifts dot glyphs by `(actualBoundingBoxAscent - actualBoundingBoxDescent) / 2` from `measureText`. On another site, either serve the same patch or use a ramp where every non-empty step is `●` or `█`. `render-frames.mjs` always draws dots centred, so it won't show this problem.
- **Uneven gaps that carve the picture into small squares.** The player rounds each cell to whole device pixels, so a 7.2 px cell comes out 7, 7, 7, 7, 8. A `●` is about one cell wide, so it touches its neighbours in the 7 px cells and leaves a 1 px gap in the 8 px ones: a line every fifth row and column. One-size dots show it worst. The fix is cells of a whole number of pixels: Tate's patched `mount.js` floors the cell size and draws the canvas slightly narrower than its box, centred (720 px becomes 700 px at 2×). Elsewhere, pick a figure width that is a multiple of `cols / devicePixelRatio`.
- **Formula-based dither noise (interleaved-gradient, R2) has a lattice** that shows as stripes and plaid when the ramp has only 3–4 steps. Use per-cell hash noise.
- **Night windows look weak at `--px 4`.** Single-cell lights are under a pixel at that size. Judge them at 6–7 px, and remember the reader sees about 4.

## 7. Embedding anywhere

```html
<script type="module" src="https://ascii.rest/ascii.js"></script>
<ascii-art piece="donut"></ascii-art>                       <!-- a library piece by name -->
<ascii-art src="/assets/ascii-pieces/my-piece.js"></ascii-art> <!-- your own module -->
```

Other attributes: `fps`, `options` (JSON), `label` (for screen readers; always set it), `mono` (draw a colour piece in one ink). To self-host, `npm install ascii.rest` and serve `node_modules/ascii.rest/dist/**/*.js`, then load `ascii.js` from there. Pieces are lazy-loaded from `./pieces/`. React: `import { Ascii } from "ascii.rest/react"`. CLI: `npx ascii.rest list`, `npx ascii.rest play file.js --watch`, `npx ascii.rest svg file.js --out file.svg`.

Newer library pieces may be on ascii.rest before they reach the npm release. Their modules are at `https://ascii.rest/pieces/<name>.js`. Read the file before vendoring it (it should be pure maths with no network or DOM access), then copy it in with a credit header.
