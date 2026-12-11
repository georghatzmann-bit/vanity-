// Every surface embeds brand/ unchanged. This checks that each copy is byte-identical.
//   node brand/tools/check-copies.mjs            -> exit 1 on any difference
// A "copy" is any folder named brand (or velox-brand) elsewhere in velox-tweaker/ (ui/brand, native/*/brand,
// website/brand) that holds
// one of the runtime files below. Missing files in a copy are fine (a surface may need only
// some); a file that exists must match the canonical one byte for byte.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';
const brand = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const root = path.resolve(brand, '..');
const RUNTIME = ['intro-long.webm', 'intro-short.webm', 'intro.js', 'sound.js', 'ticks.js', 'intro.css', 'kit.css', 'tokens.css', 'tokens-app.css', 'themes.css', 'fonts.css',
  'font-bricolage.woff2', 'font-hanken.woff2', 'OFL-Bricolage-Grotesque.txt', 'OFL-Hanken-Grotesk.txt',
  'mark.svg', 'mark-mono.svg', 'app-icon.svg', 'wordmark.svg', 'wordmark-light.svg', 'wordmark-mono.svg'];
RUNTIME.push(...fs.readdirSync(brand).filter((f) => /^intro-(long|short)-[a-z]+(-hd)?\.webm$/.test(f)));   // the per-theme clips and the 1080p ones
// files of the 2.x kit: a copy must not carry them any more (a stale file would be dead weight, or worse, the old look)
const STALE = ['glyphs.js', 'light-worker.js', 'lockup.svg', 'mark-16.svg', 'wordmark-small.svg', 'wordmark-small-light.svg'];
const hash = (f) => crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex');
const canon = Object.fromEntries(RUNTIME.map((f) => [f, hash(path.join(brand, f))]));
const copies = [];
(function walk(dir) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    if (!e.isDirectory() || e.name === 'node_modules' || e.name.startsWith('.') || e.name === 'bin' || e.name === 'obj') continue;
    const p = path.join(dir, e.name);
    if (p === brand) continue;
    if (e.name === 'brand' || e.name === 'velox-brand') copies.push(p);
    walk(p);
  }
})(root);
let bad = 0, checked = 0;
for (const c of copies) for (const f of RUNTIME) {
  const p = path.join(c, f);
  if (!fs.existsSync(p)) continue;
  checked++;
  if (hash(p) !== canon[f]) { bad++; console.log('DIFFERENT  ' + path.relative(root, p)); }
}
for (const c of copies) for (const f of STALE) if (fs.existsSync(path.join(c, f))) { bad++; console.log('STALE      ' + path.relative(root, path.join(c, f))); }
// VELOX 4.2.1: the native pages embed no clip (each clip is in the installer once, in ui/brand/: native/shared/EmbeddedSite.cs BrandClips)
for (const c of copies.filter((c) => /native[\\/]/.test(path.relative(root, c)))) for (const f of fs.readdirSync(c)) if (f.endsWith('.webm')) { bad++; console.log('STALE      ' + path.relative(root, path.join(c, f)) + '  (clips live in ui/brand only)'); }
console.log(`${copies.length} copies, ${checked} files checked, ${bad} different`);
process.exit(bad ? 1 : 0);
