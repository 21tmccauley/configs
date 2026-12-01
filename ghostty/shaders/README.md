# standby shaders

Four Shadertoy-style GLSL shaders for Ghostty, ported from the `Standby`
artifact. Each is self-contained — Ghostty has no `#include`, so the noise
and palette core is repeated in the three field-based shaders.

| file | what it draws | cost |
|---|---|---|
| `lattice.glsl`  | Truchet's 1704 diagonal tile, shaded by a drifting noise field | low |
| `dither.glsl`   | the field forced through an ordered Bayer matrix | low |
| `contours.glsl` | iso-lines, every 5th weighted like a survey map's index contour | medium |
| `moire.glsl`    | ring systems beating against each other; no noise, pure interference | medium |
| `crt-glow.glsl` | curvature, scanlines, RGB split and phosphor bloom — a merge of two shaders from [0xhckr/ghostty-shaders](https://github.com/0xhckr/ghostty-shaders) | high |

`crt-glow.glsl` is the odd one out: it is an effect *on* your terminal rather
than a pattern behind it, it carries CC BY-NC-SA 3.0 from its upstream, and it
is much the most expensive here (up to 24 Oklab-converted taps per dim pixel).
Do not stack it with the others — it already does in one pass what chaining
would do badly.

## Use

    custom-shader = shaders/lattice.glsl

**This needs `~/.config/ghostty/shaders` to be a symlink to this directory.**
Ghostty resolves a relative `custom-shader` path against the directory of the
config file *as given*, without following the symlink — and `~/.config/ghostty/config`
is a symlink into this repo. Without the directory link, Ghostty looks in
`~/.config/ghostty/shaders/`, finds nothing, and fails with `error.FileNotFound`
(silently, unless you check the log). Link it the way install.sh links the other
multi-file config dirs:

    ln -sfn "$CONFIGS_DIR/ghostty/shaders" "$HOME/.config/ghostty/shaders"

An absolute path in the config works too, but hardcodes `$HOME` into the repo.

Try one without committing to it (opens a separate instance, leaves your
config alone):

    open -na Ghostty.app --args --custom-shader=$HOME/configs/ghostty/shaders/moire.glsl

Reload after an edit: `cmd+shift+,`.

## How they sit behind your text

Ghostty custom shaders are a post-process over the whole window, so the
terminal's own output arrives in `iChannel0` — text included. Each shader
keys on the background colour and keeps every pixel the terminal actually
drew, filling only the empty ground:

    float ink = smoothstep(0.012, 0.055, distance(term.rgb, BG));
    fragColor = vec4(mix(pattern, term.rgb, ink), 1.0);

`BG` is Catppuccin Mocha's base, `#1e1e2e`. **Change `BG` in every shader if
you change themes**, or the pattern will paint over your text.

The palette is Mocha's own surface ramp (crust → overlay0), so the patterns
read as texture in the theme rather than as a picture behind it. `DIM` at the
top of each file controls strength — drop it to `0.3` if the pattern competes
with your text, raise it to `1.0` to see the pattern properly.

## Cost

These run every frame while the terminal is focused. If your fans notice:

    custom-shader-animation = false    # only redraw when the terminal updates

`contours.glsl` is the most expensive (two octaves of Perlin per pixel, plus
`fwidth`); `lattice.glsl` is the cheapest.

Verified against Ghostty 1.3.1 (Metal renderer) — all four compile through
glslang to SPIR-V and load without error.
