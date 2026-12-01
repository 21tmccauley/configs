# Tate's blog: where pieces go

The blog is Eleventy 3 at `~/Documents/tatemccauley-blog` (GitHub `21tmccauley/tatemccauley-blog`). It deploys to Fly from `main` through the Dockerfile, which runs `npm ci` and then Eleventy. The same repo builds an SSH/TUI edition (Go, in `tui/`) that embeds `posts/*.md` and the top-level pages.

## Working safely

- The main checkout often has an unrelated draft in progress. Work in a git worktree on a new branch from `main` (for example `git worktree add -b <branch> ../tatemccauley-blog-<topic> main`), then run `npm install` there. Don't commit or push unless asked.
- Preview: the desktop app's preview reads `~/Documents/.claude/launch.json`. Add an entry like `{"name": "blog-<topic>", "runtimeExecutable": "sh", "runtimeArgs": ["-c", "cd <worktree> && npx @11ty/eleventy --serve --port=8091"], "port": 8091}`. Restart the server after changing `.eleventy.js`, because Eleventy doesn't pick up shortcode or passthrough changes live.
- Before finishing, run `npx @11ty/eleventy` (a clean build) and `go test -count=1 ./tui` (the TUI reads the same markdown).

## The setup, if it's already merged

Check for these first. If they're missing, the branch with them hasn't merged yet, so add them the same way:

- **Library:** `ascii.rest` pinned exactly in `package.json`. `.eleventy.js` passes `node_modules/ascii.rest/dist/**/*.js` through to `/assets/ascii-rest/` (leaving out `cli.js`, `print.js` and `terminal.js`).
- **Patched player:** `.eleventy.js` leaves out `mount.js` from that passthrough and serves `vendor/ascii-rest/mount.js` instead: ascii.rest 0.4.0's player with two marked `[blog patch]` changes: dot glyphs are centred by their ink, and canvas cells are a whole number of device pixels (the canvas draws a little narrower than its box, centred), so dot spacing is even. When upgrading ascii.rest, re-apply the patch to the new `mount.js`, or drop it if upstream centres dots.
- **Own and vendored pieces:** `assets/ascii-pieces/<name>.js`, copied as-is by the `assets` passthrough.
- **Shortcode:** `{% ascii "lighthouse", "label for screen readers" %}` renders a library piece by name. A path ending in `.js` renders a module: `{% ascii "/assets/ascii-pieces/my-piece.js", "label" %}`. The output is `<figure class="ascii-figure"><ascii-art ...></ascii-art></figure>`.
- **Hero:** add `hero: /assets/ascii-pieces/<name>.js` (or a library piece name) and `heroLabel: "..."` to any page's or post's front matter. `_includes/base.njk` renders it above the content in `.post-hero`, at a larger size and in full text colour.
- **Script loading:** `base.njk` loads `/assets/ascii-rest/ascii.js` only when the page has a hero or its content contains `<ascii-art`, so other pages stay free of it.
- **CSS** (in `base.njk`): `.ascii-figure` sets `font-size: min(11px, calc((100vw - 40px) / 40))`, which fits about 64 columns on phones, and resets the site's dark code-block styling on the piece's `pre`. `.post-hero .ascii-figure` goes up to 15px and full ink.
- **TUI:** `tui/posts.go` strips `{% ascii ... %}` lines (`asciiRe`) from posts and pages so the terminal edition doesn't show them. Front matter (`hero:`) is already ignored there.

## Current pieces

| File | Kind | Used on |
|---|---|---|
| `wasatch-dusk.js` | custom colour scene, 40 s dusk-to-night cycle | homepage |
| `wasatch-summit.js` | from Tate's summit photo (person removed) | About page |
| `grc-alive.js` | text piece, 16 s story | "GRC Is Not Boring" hero |
| `cloud-sea.js` | vendored from ascii.rest (newer than npm 0.4.0) | spare |

Suggested heroes for the other posts, from an earlier pass: Two Sides of the Coin → `moon-phases`/`eclipse`; Pipelines to Policies → `train`; Auditing a Merger → `wave-interference`; The Human Element (phishing) → `aquarium`; Auditing Firewalls → `doom-fire`; SOC Day in the Life → `owl`/`radar`; The Art of Triage → `heartbeat`; Real-Time Chat App → `morse`; FedRAMP 20x → `starfield`.

## Checking it on the page

Check dark mode, light mode (toggle with `document.getElementById('theme-toggle').click()`, then clear `localStorage` afterwards), and a 375 px phone width (`document.documentElement.scrollWidth` must equal `innerWidth`). Also make sure the console shows no errors. Zoom screenshots on the piece a few seconds apart to see that it moves.
