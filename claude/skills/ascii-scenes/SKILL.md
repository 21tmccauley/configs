---
name: ascii-scenes
description: Make animated ASCII art pieces for the web, in the ascii.rest format: turn a photo into a living scene (clouds, cloud shadows, shifting light, birds, glints, people or objects painted out), write a custom colour scene from scratch (landscapes, skies, cities, day-night cycles), or build a story-telling text animation for a post. Then put it on a page, such as a hero on Tate's Eleventy blog. Use this whenever someone wants ASCII or text-art animation, a "hero" or header animation for a post or page, to turn an image or photo into ASCII art, to make or edit an ascii.rest piece, or asks how those animated ASCII scenes are made, even if they never say "ascii.rest".
---

# ASCII scenes

Animated ASCII pieces are small JavaScript modules that return the picture for any moment `t` as text: one character per cell, plus a palette colour per cell for colour pieces. The ascii.rest library (MIT, by @bas3line) plays them in a `<pre>` or on a canvas. This skill covers making new ones and putting them on a site.

Pick the route by what the person brings and wants:

| They want… | Route | Start from |
|---|---|---|
| Their photo, alive | **Photo piece** | `scripts/build-photo-piece.js` |
| A scene that doesn't exist yet (a place, a mood, a time of day) | **Scene from scratch** | `assets/examples/wasatch-dusk.js` |
| A post's idea told as an animation (UI, diagrams, words) | **Text piece** | `assets/examples/grc-alive.js` |
| Something ready-made | **Library piece** | `npx ascii.rest list`, or ascii.rest/<name>/ |

All three custom routes follow the same contract. Read `references/piece-craft.md` before writing or heavily editing one. It covers the contract, the halftone and palette technique colour scenes use, how to make motion loop, and what went wrong before (daylight too dark, night silhouettes vanishing, flat mountains).

## The loop that works

Art needs looking at. Plan on 3 to 6 rounds of render, look, adjust. Don't write a whole scene and call it done.

1. **Concept first.** Say in two or three sentences what the piece shows and what moves, and tie it to the page's story (a post about triage gets a heartbeat; GRC gets a spreadsheet that wakes up). When the person hasn't decided, offer 2 to 4 concepts with tiny ASCII previews, using AskUserQuestion's preview field.
2. **Build.** Use the route's starting point (below).
3. **Check the contract.** `node scripts/check-piece.mjs <piece.js>` verifies every frame's shape, the colour range, the time per frame, the 72-character note, and, when `meta.loop` is set, that `frame(t)` equals `frame(t + loop)`. A loop seam means something moves a non-whole number of cycles per loop. Add `--print 0,5,10` to see text frames.
4. **Look at fixed moments.** `node scripts/render-frames.mjs <piece.js> out.png --t 0,12,24 --px 4` draws frames to a PNG without a browser, close to how the player looks; open it with Read. With a browser, copy `assets/scene-lab.html` into the site root and open `/scene-lab/?piece=/assets/ascii-pieces/<name>.js&t=0,10,20&px=4`. Comparing dusk with night side by side catches problems the live loop hides.
5. **Look in the real player** on the real page when a browser is available. The library's canvas renderer and the page's width are the final word: zoom a screenshot on the piece, wait, and zoom again to see the motion. Without a browser, render with `--px 4`, which is roughly what a reader sees in a 720–800 px column. Use `--px 8 --region x0,y0,x1,y1` to inspect details.
6. **Adjust** the look in named constants (colours, stops, strengths) rather than scattered numbers, so the next round is quick.
7. **Clean up.** Delete the lab page and its `_site` output, and leave nothing temporary in the repo.

## Route: photo piece

`scripts/build-photo-piece.js` takes a JSON config and a photo and writes a self-contained piece of about 90 KB: the photo at 200×100 cells, the horizon per column, a palette fitted to it, built-in effects driven by `EFFECTS`, and a `CUSTOM` block for your own motion. It uses macOS `sips` only to shrink the photo; cropping and averaging happen in the script.

```bash
node ~/.claude/skills/ascii-scenes/scripts/build-photo-piece.js config.json site/assets/ascii-pieces/<name>.js --preview /tmp/<name>-preview
```

Start with only `image`, `title` and `note`, run with `--preview`, and look at `original.png` and `cleaned.png`. Both are 4 px per cell, with a grid line every 10 cells and a brighter one every 50. Read cell coordinates straight off the grid. The horizon is drawn in red and the removal boxes in yellow. Then add what the photo needs:

```json
{
  "image": "photo.jpg",
  "title": "wasatch summit",
  "note": "one lowercase line, at most 72 characters, saying what you see",
  "description": "a sentence or two for the file's header comment",
  "loop": 48, "still": 13, "ground": "#2a2d36",
  "crop": { "y": 250 },
  "remove": [{ "rects": [[98, 38, 111, 47]], "line": [[94, 50], [118, 57]],
               "above": { "dx": 24 }, "below": { "left": { "dx": -26, "dy": 2 }, "right": { "dx": 25, "dy": 2 }, "blend": [102, 110] } }],
  "horizon": { "min": 30, "max": 42 },
  "palette": { "extra": ["#ff3b30"] },
  "effects": {
    "clouds": { "cover": 0.56, "opacity": 1 },
    "shadows": { "far": 0.45, "near": 0.2, "nearFrom": 14, "nearTo": 40, "water": false },
    "warmth": 0.4, "contrast": 0.3, "saturation": 1,
    "tone": { "lift": 0.16, "gain": 0.95, "gamma": 0.72 }, "skyTone": { "gain": 0.82 },
    "glyphs": " ·•●█", "dither": "noise",
    "sparkle": true, "birds": [{ "cx": 152, "cy": 22, "rx": 14, "ry": 4 }],
    "water": { "strength": 0.25, "speed": 2, "density": 20, "glitter": 0.02, "blue": 0.06, "polygon": [[0, 40], [200, 40], [200, 100], [0, 100]] },
    "fog": { "top": 30, "bottom": 45, "strength": 0.5, "color": "#dde0e6" }
  }
}
```

The fields (anything left out takes the default shown above):
- **image**: a path, relative to the config file.
- **loop / still**: the loop length in seconds, and the moment shown to readers who prefer reduced motion. Pick the most characteristic frame for `still`.
- **ground**: the colour behind and between the dots. It sets the overall key: use a mid grey-blue for daylight (the default `#2a2d36`), a dark tone close to the photo's shadows for forests and night (for example `#0d1712`).
- **crop**: the frame is 2:1. The script takes the largest 2:1 band, centred, unless you give `y` (or `x`) in photo pixels. If it doesn't fit, it fails and says the largest `y` allowed. Frame to keep the subject and lose dead sky.
- **remove**: paints out people, boats, gear or anything else unwanted by cloning nearby texture. It's one pass or a list of passes; each pass works on the previous one's result. `rects` are grid cells (x1/y1 exclusive), drawn generously to include anything the subject holds or wears. `line` is the skyline behind the subject: cells above it get `above` and cells below get `below`. Each is a clone offset `{dx, dy}`, or `{left, right, blend: [x0, x1]}` to crossfade two offsets across those columns when the ground differs on each side. The script warns when a clone source falls inside the boxes (traces of the subject) or past the frame edge. A subject with gear on both sides (a paddler, a cyclist) is easiest in two passes: clear the gear with short offsets first, then the person. Iterate until `cleaned.png` shows no trace. Strangers small enough to read as texture (a crowd on a far summit) can stay. Recognisable people in the foreground should go unless the person wants them in.
- **horizon**: by default each column walks down from the top while the colour stays close to the sky above it, which handles blue, white and dusk skies. Clamp it with `min`/`max`, fix it with `{"row": 34}`, draw it with `{"line": [[x, y], ...]}`, or use `false` when there's no sky. Clouds draw only above it; shadows, water and glints only below.
- **palette**: by default 58 colours are fitted to the photo. `extra` adds exact colours the motion needs that the photo lacks (beacon red, sodium orange, window amber). Size plus extras plus 3 fixed colours must be at most 64.
- **effects**:
  - `shadows.near` is how dark cloud shadows get up close. They show on the subject first, so keep `near` around 0.2. Set `"water": false` inside `shadows` to keep them off water.
  - `warmth` (0–1) is how much the light warms toward evening mid-loop: 0.2–0.4 for neutral subjects, higher only for a sunset mood.
  - `contrast` (0–1) is an S-curve on the land; 0 turns it off.
  - `saturation` scales the land's colour (above 1 for flat, overcast photos).
  - `tone` sets dot size from brightness: `lift + gain * peak^gamma`. The default suits daylight. For dark scenes (forest, night), lower the lift (about 0.04) and set gamma to about 0.9. Bright neutral subjects (granite, snow, white buildings) turn into solid white dots on the daylight curve; a flatter curve keeps their texture.
  - `glyphs` is the ramp from empty to full; `skyGlyphs` optionally gives the sky its own. The default ends in a solid block `█`, so bright areas merge into fields instead of a lattice of identical dots. A ramp of only dots (`" ·•●"`) shows the monospace grid as a screen door wherever the picture is bright and flat, worst in skies. `skyTone` (fields default to `tone`) stops the sky a little short of full (`gain` 0.82), so it keeps a grain of `●` among the blocks and blends into the land. Raise it toward 0.95 for a cleaner, solid sky.
  - `dither`: `"noise"` (default, irregular), `"bayer"` (4×4 ordered; adds its own repeating pattern), or `"cluster"` (patchy, film-grain-like; usually too blotchy).
  - `water` adds ripples that roll toward the viewer, plus glitter. It finds water as blue cells below the horizon (`blue` is the threshold), or inside `polygon`. Set `"sparkle": false` for scenes with bright neutral land that shouldn't flash; when `water` is on, glints are limited to water anyway.
  - `fog` is a band between rows `top` and `bottom` that drifts and breathes.
  - `birds` circle in ellipses; only use them where birds would actually be, against sky dark or light enough to see them.
  - Set any effect to `false` to turn it off.

### Your own motion: the CUSTOM block

For motion the config doesn't cover (falling water, a boat and its wake, windows lighting up, a day-to-night cycle, traffic), write it in the `CUSTOM` block at the bottom of the generated file: `customInit(ctx)` once and `customFrame(t, ctx)` each frame. The build carries the block over on every rebuild, so you can keep changing the config. The block's comment lists what `ctx` provides: the colour buffers, the masks, the photo, `nearest()`, `perLoop()`, noise, and `toneFor` for a per-region tone curve. Recipes for water, falls, fog and city lights are in `references/piece-craft.md`, section 5.

When the scene changes completely (golden hour to night), do it in `customFrame` by rewriting `R/G/B` from `ctx.base`. Don't fight the built-ins: turn them off in the config.

If the photo shows the person and they want themselves out of it, take them out completely, including gear left next to where they stood.

## Route: scene from scratch

Copy `assets/examples/wasatch-dusk.js` as a skeleton: palette, value noise, fbm, halftone output, layers built once, and per-frame work kept cheap. Build the scene as layers from back to front (sky, far range, near range, ground, lights), each a function of position and a time-of-day value, then add point features (stars, lights, cars) on an overlay. Research the real place's features before drawing it. The alpenglow, the Belt of Venus and the inversion haze are what make the Wasatch piece read as the Wasatch.

## Route: text piece

Copy `assets/examples/grc-alive.js`. Text pieces have no palette: they draw in the page's text colour, so they follow light and dark themes automatically, which suits a blog. Write the story as acts on a timeline (constants such as `SHEET_END`, `FAIL_AT`), compose each act on a character grid with `put(grid, x, y, string)`, and move between acts with a wipe or dissolve. Use only box drawing, blocks, `·•●` and plain ASCII: other symbols (☐ ✓ ▶) have uneven widths or are missing from monospace fonts, which breaks the grid.

## Putting it on the site

For Tate's blog (Eleventy, `~/Documents/tatemccauley-blog`, which also has an SSH/TUI edition), read `references/tate-blog.md`: pieces live in `assets/ascii-pieces/`, `hero:` in front matter puts one on a page, and there's a `{% ascii %}` shortcode. For any other site, see "Embedding anywhere" in `references/piece-craft.md`.

Licensing: ascii.rest is MIT. When you copy a library piece's source into a site, keep a header line crediting `@bas3line` with the MIT licence and saying where the file came from. Pieces made with this skill are the person's own.
