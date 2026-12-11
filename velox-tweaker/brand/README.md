# VELOX brand – "Zitrus auf Tinte" (VELOX 3)

This folder is the **single source of truth** for the VELOX identity: the logo ("Schnitt"), the colour tokens and
themes, the two self-hosted fonts, the start sequence "Einrasten" with its sound, and the installer's progress and
readout pieces. The design decisions are in [`V3-IDENTITY.md`](V3-IDENTITY.md) (palette, type, logo, motion, UX
principles); this file is the technical side.

Three surfaces embed it **unchanged**:

1. **VeloxSetup.exe**: the installer intro (WebView2, 880×560 borderless); the welcome screen arrives under the settled
   wordmark, the install progress and the finale (`celebrate()`) use the same surface.
2. **VELOX.exe**: the start screen shown while the PowerShell backend starts (the host starts the backend only after the
   screen reports `intro-started`), then the hand-over to `http://127.0.0.1:<port>/`.
3. **The web UI (`ui/`)**: the in-app splash, the sidebar brand, the theme engine, Einstellungen -> Lizenzen.

**Rule: copies stay byte-identical.** A surface copies the files it needs into a folder named `brand/`
(`ui/brand/`, `native/setup-ui/brand/`, `native/host/start/brand/`, `website/brand/`) and never edits them there. Change things here, then
`node tools/sync-brand.mjs` (`--check` to verify). `node brand/tools/check-copies.mjs` compares every `brand/` copy
(SHA-256) and also fails on stale files of the 2.x kit. The website (VELOX 3 redesign) carries the same kit in
`website/brand/` (tokens, themes, fonts, logo files; no intro, no sound).

## Files

| File | What it is |
|---|---|
| `tokens.css` | Fonts stacks, spacing, radii (8 / 12 / 20), motion curves and durations. Imports `fonts.css` and `themes.css`. Only `--vx-*` names, so loading it never changes a host page's own variables. |
| `themes.css` | **Generated** by `src/build-themes.mjs`: the eight themes Zitrus (Nacht, default, also on `:root`), Tag (light), Lagune, Koralle, Bernstein, Eis, Flieder, Graphit. Edit the table in the generator, not the file. |
| `tokens-app.css` | The mapping onto the names the app uses (`--bg --s1 --text --accent --accent-text --btn-bg ...`). **Only `ui/` links it.** |
| `fonts.css` + `font-*.woff2` | `@font-face` for Bricolage Grotesque (titles, numbers) and Hanken Grotesk (text). Latin subset, `font-display: swap`. |
| `OFL-*.txt` | SIL Open Font License 1.1 texts. They ship with the fonts: in `ui/brand/` (listed in Einstellungen -> Lizenzen), in the installer payload and embedded in both exes. |
| `intro-long.webm` / `intro-short.webm` (+ `intro-<long\|short>-<theme>.webm`) | VELOX 4.2.2: the rendered intro "Raster" (flat 2D scene, VP9). Long 2.6 s, the first concept as the owner chose it: a poster of five columns - giant details of V E L O X - contracts into the wordmark, then the V's tip is cut off. Short 0.86 s, its own choreography: the letters slide into their windows at their final size, then the quick cut. One pair per colour theme (ground, columns, V and letters in the theme's colours), every theme at 1280 x 720 plus a 1920 x 1080 pair `intro-<long\|short>[-<theme>]-hd.webm` that plays from `devicePixelRatio` 1.75 on (`VIDEO.hdFrom`). Made by `node brand/tools/render-intro.mjs [--theme all] [--hd]` (scene: `brand/tools/intro-scene.js`; `--preview <dir>` makes an MP4 with the product's sound and a contact sheet for people). Sizes (4.2.2): long 76-80 KB, short 16 KB per theme, their 1080p pairs about 97-100 KB / 21 KB - 1.71 MB for all 32 files, VeloxSetup.exe 3.79 MiB (budget 3.94 MiB, owner-approved 2026-12-11). **Every clip is in the installer once**, in the app's `ui/brand/`: VeloxSetup.exe serves the default pair from its payload, VELOX.exe the default and the 1080p pair from the installed `ui/brand/` (`native/shared/EmbeddedSite.cs` `BrandClips`, both from memory); their own `brand/` copies carry no `.webm`. `intro.js` plays the clip of the active theme, every other case ("Eigene Farbe", no codec, a late file, an error) runs the CSS intro. `node brand/tools/verify-handover.mjs` compares each clip's last frame with the page's wordmark pixel by pixel. |
| `intro.js` / `intro.css` | The start sequence (ES module): `VeloxIntro.mount(...)`. Plays the rendered video where it can; the CSS intro ("Raster" on the compositor: each piece in its own column; long: giant letters come down to their place, then the cut, 1.5 s; short: the short film's own choreography, 0.8 s; Web Animations on transform and opacity only; for "Eigene Farbe" and as the fallback); `intro.landOn(rect)` flies the wordmark to its place in the sidebar (in-app hand-over). |
| `sound.js` | The start sound, synthesised with Web Audio (about 40 nodes, no samples, one small seeded room), and the clocks: `BEATS` (the rendered intro: scene, player and sound read them) and `CSS_SEQ` (the CSS intro). |
| `ticks.js` / `kit.css` | The installer's progress readout (a dot, the status, the percentage - no line) and the readout list. |
| `mark.svg` `mark-mono.svg` `wordmark*.svg` `app-icon.svg` | Logo files. The wordmark is drawn, not typeset. |
| `export/app-icon-<n>.png` | PNGs rendered from `app-icon.svg` (also `native/assets/velox.ico`, the website favicons): `node native/assets/make-icon.mjs`. |
| `src/build-themes.mjs` | Theme generator and contrast checks. `node brand/src/build-themes.mjs [--check]`. |
| `tools/` | `check-copies.mjs`, `verify.mjs` (browser checks of the kit), `measure-intro.mjs` (frame times). |
| `design-archive/` | Style tile and logo candidates from the design step. Not shipped. |
| `V3-IDENTITY.md` | The identity document. |

## The intro and why it does not stutter

`intro.js` animates `transform` and `opacity` with the Web Animations API on elements that have their own compositor
layer: after the first frame the browser's compositor runs the intro, so the page's main thread (app boot, JSON parsing,
the host's work) cannot delay a frame. There is no canvas, no worker and no per-frame JavaScript. It starts after the
fonts are loaded and two animation frames have been painted. VELOX.exe starts the PowerShell backend only after
`intro-started` (and at BelowNormal priority for 2.6 s). `node brand/tools/measure-intro.mjs --assert [--only <surface>]` measures the
frame gaps (main thread and compositor draws) on all three surfaces and fails above 25 ms; the numbers of the 2.1 intro
for comparison are in the release notes of VELOX 3.

```js
import { VeloxIntro } from './brand/intro.js';
const intro = VeloxIntro.mount(container, {
  variant: 'long',      // 'long' (video 2.6 s, CSS 1.5 s) | 'short' (0.86 s / 0.8 s) | 'still' (end pose, no motion, no sound)
  sound: true, muted: undefined, reducedMotion: 'auto',
  place: 'hero',        // 'hero' = start screen, 'header' = word at the top left, slot below (installer)
  loader: true, statusText: 'Dienst wird gestartet', labels: 'Version 3.0.0',
  handedOver: false,    // 'still' only: the end pose VELOX.exe leaves behind
  onMuteChange(muted) {},
});
intro.status(text); intro.progress(0..1 | null); await intro.done(); await intro.landOn(rect); intro.celebrate(); intro.destroy();
```

`intro.ready` resolves when the animations run, `intro.settled` when everything is at rest, `intro.slot` is the area
under the word (installer content), `intro.timeline()` returns `{ name, calm, settled, handover }`. Keys: M (sound),
Esc / Enter / Space (skip). `prefers-reduced-motion` plays a 240 ms fade instead.
