// Copies the runtime files of the canonical brand kit (brand/) into every surface that embeds it.
// The copies are never edited in place: change brand/, then run this again.
//   node tools/sync-brand.mjs           copy (only files that differ are written)
//   node tools/sync-brand.mjs --check   exit 1 if a copy is missing or differs (no writes)
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const brand = path.join(root, 'brand');
const FONTS = ['font-bricolage.woff2', 'font-hanken.woff2', 'OFL-Bricolage-Grotesque.txt', 'OFL-Hanken-Grotesk.txt'];   // self-hosted, SIL OFL 1.1: the licence texts travel with the fonts
const VIDEO = ['intro-long.webm', 'intro-short.webm'];   // VELOX 4.2: the rendered intro (brand/tools/render-intro.mjs)
// VELOX 4.2.1: every clip is in the installer ONCE, in the app's ui/brand/. VeloxSetup.exe serves the default pair from its payload,
// VELOX.exe reads the default and the 1080p pair from the installed ui/brand/ (native/shared/EmbeddedSite.cs BrandClips): neither
// embeds a copy, so their brand/ folders carry no .webm (a leftover is removed by a sync and reported by --check)
const HD_VIDEO = ['intro-long-hd.webm', 'intro-short-hd.webm'];   // VELOX 4.2: the 1080p pair of the default theme (devicePixelRatio >= 1.75): the web UI and VELOX.exe (from ui/brand); the installer's word never gets big enough to need it
const THEMES = ['tag', 'lagune', 'koralle', 'bernstein', 'eis', 'flieder', 'graphit'];
const THEME_VIDEO = THEMES.flatMap((t) => ['long', 'short'].map((v) => `intro-${v}-${t}.webm`));   // one pair per colour theme: the web UI only (the host and the installer always show the default colours)
const THEME_HD = THEMES.flatMap((t) => ['long', 'short'].map((v) => `intro-${v}-${t}-hd.webm`));   // VELOX 4.2.2: their 1080p pairs too (devicePixelRatio >= 1.75; owner-approved 2026-12-11)
const CORE = ['intro.js', 'sound.js', 'intro.css', 'tokens.css', 'themes.css', 'fonts.css', ...FONTS];
const SVG = ['mark.svg', 'mark-mono.svg', 'app-icon.svg', 'wordmark.svg', 'wordmark-light.svg', 'wordmark-mono.svg'];
const SURFACES = {
  'ui/brand': [...CORE, ...VIDEO, ...HD_VIDEO, ...THEME_VIDEO, ...THEME_HD, 'tokens-app.css', ...SVG],   // web UI: in-app splash, sidebar, favicon, colour themes, Lizenzen; THE clips
  'native/host/start/brand': [...CORE],                                    // VELOX.exe start screen (its clips: the installed ui/brand/)
  'native/setup-ui/brand': [...CORE, 'ticks.js', 'kit.css'],  // VeloxSetup.exe intro + screens (its clips: ui/brand/ in its payload)
  'website/brand': ['tokens.css', 'themes.css', 'fonts.css', 'tokens-app.css', ...FONTS, ...SVG],   // the website: colour themes, fonts, logo files (no intro, no sound)
};
// files that an older kit shipped and a surface must no longer carry (removed on sync, reported by --check)
const STALE = ['glyphs.js', 'light-worker.js', 'lockup.svg', 'mark-16.svg', 'wordmark-small.svg', 'wordmark-small-light.svg'];
// per surface: clips the native pages no longer embed (4.2.1)
const STALE_AT = { 'native/host/start/brand': [...VIDEO, ...HD_VIDEO, ...THEME_VIDEO, ...THEME_HD], 'native/setup-ui/brand': [...VIDEO, ...HD_VIDEO, ...THEME_VIDEO, ...THEME_HD] };

const check = process.argv.includes('--check');
let bad = 0, written = 0;
for (const [dir, files] of Object.entries(SURFACES)) {
  const dst = path.join(root, dir);
  if (!check) fs.mkdirSync(dst, { recursive: true });
  for (const f of files) {
    const src = fs.readFileSync(path.join(brand, f));
    const p = path.join(dst, f);
    const same = fs.existsSync(p) && Buffer.compare(fs.readFileSync(p), src) === 0;
    if (same) continue;
    if (check) { bad++; console.log((fs.existsSync(p) ? 'DIFFERENT  ' : 'MISSING    ') + path.join(dir, f)); continue; }
    fs.writeFileSync(p, src);
    written++;
  }
  for (const f of [...STALE, ...(STALE_AT[dir] || [])]) {
    const p = path.join(dst, f);
    if (!fs.existsSync(p)) continue;
    if (check) { bad++; console.log('STALE      ' + path.join(dir, f)); continue; }
    fs.rmSync(p); written++;
  }
}
if (check) {
  console.log(bad ? `brand copies: ${bad} problem(s) - run: node tools/sync-brand.mjs` : 'brand copies: all identical');
  process.exit(bad ? 1 : 0);
}
console.log(`brand copies: ${written} file(s) written`);
