// Renders the VELOX start sequence as video: brand/intro-long.webm (2.8 s) and brand/intro-short.webm (0.85 s).
//
//   node brand/tools/render-intro.mjs                         both clips -> brand/ (then: node tools/sync-brand.mjs)
//   node brand/tools/render-intro.mjs --variant long --crf 30 [--fps 60] [--out <dir>] [--name intro] [--theme zitrus|tag|...|all]
//   node brand/tools/render-intro.mjs --stills 0.1,0.3,0.45,0.6 [--out <dir>]     PNG stills at those progress values (full size)
//   node brand/tools/render-intro.mjs --preview               quarter-size, 20 fps draft (look development)
//   node brand/tools/render-intro.mjs --hd                    the 1920 x 1080 pair intro-<long|short>-hd.webm of the default theme (played at devicePixelRatio >= 1.75)
//
// Needs Chromium (Playwright; Canvas 2D, no GPU required) and ffmpeg with libvpx-vp9. The scene is brand/tools/intro-scene.js
// (flat 2D: the wordmark's own shapes, one hairline, one glow; --style a is shipped, --style b is the alternative "Lichtkante");
// the beats are brand/sound.js BEATS, the same numbers the player (intro.js) and the sound read. Everything is deterministic.
//
// SOURCE PARAMETERS (also in brand/V3-IDENTITY.md, section "Gerendertes Intro")
//   frame 1280 x 720, 60 fps, ground = the default theme's ink #09120F baked in (the clip is opaque; the page plays it only for
//   that theme), VP9 yuv420p (BT.709, limited range), constrained quality (-crf 30, two passes), keyframe every 60 frames, no audio track.
//   The wordmark's box (viewBox 228.52 x 60) is 400 px wide and centred in the final frame: the page sizes the video at
//   3.2 x the wordmark and centres it on it, so the last frame lies exactly on the static wordmark.
import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const BRAND = path.resolve(HERE, '..');
const APP = path.resolve(BRAND, '..');
const argv = process.argv.slice(2);
const arg = (n, d) => (argv.includes(n) ? argv[argv.indexOf(n) + 1] : d);
const PREVIEW = argv.includes('--preview');
const VARIANTS = arg('--variant', 'both') === 'both' ? ['long', 'short'] : [arg('--variant', 'long')];
const FPS = +arg('--fps', PREVIEW ? 20 : 60);
const CRF = { long: +arg('--crf', 30), short: +arg('--crf-short', arg('--crf', 30)) };   // (shipped: long 26, short 28 - see V3-IDENTITY)
const OUT = path.resolve(arg('--out', BRAND));
const NAME = arg('--name', 'intro');
const STILLS = arg('--stills', '').split(',').filter(Boolean).map(Number);
const HD = argv.includes('--hd');   // 1.5 x the frame (1920 x 1080), same picture: one unit = 4.8 px; named intro-<variant>-hd.webm, default theme only
const SCALE = PREVIEW ? 0.5 : HD ? 1.5 : 1;
const THEME_ARG = arg('--theme', 'zitrus');
// theme colours straight from brand/themes.css: ground (--vx-ink), the V (--vx-mark) and the letters (--vx-bone)
const CSS = fs.readFileSync(path.join(BRAND, 'themes.css'), 'utf8');
const THEMES = {};
for (const m of CSS.matchAll(/(?:^|\n)(?::root, )?\[data-theme="([a-z]+)"\]\s*\{([^}]*)\}/g)) {
  const get = (n) => (m[2].match(new RegExp('--vx-' + n + ':\\s*#([0-9A-Fa-f]{6})')) || [])[1];
  if (get('ink') && get('mark') && get('bone')) THEMES[m[1]] = { ground: get('ink'), mark: get('mark'), text: get('bone'), light: m[1] === 'tag' ? 1 : 0 };
}
const THEME_IDS = THEME_ARG === 'all' ? Object.keys(THEMES) : THEME_ARG.split(',');
if (HD && (THEME_IDS.length !== 1 || THEME_IDS[0] !== 'zitrus')) { console.error('--hd renders the default theme (zitrus) only'); process.exit(1); }
const DITHER = arg('--dither', '1');
// the matrix: Chromium's software video path (and so possibly WebView2's) reads a BT.709 clip with a visible shift on saturated colours
// (citrus came out 7 levels off in R and B); BT.601 matrix + tags decode exactly, measured with brand/tools/verify-intro-color
const MATRIX = arg('--matrix', 'smpte170m');

const { BEATS } = await import(pathToFileURL(path.join(BRAND, 'sound.js')).href);
const pw = process.env.PLAYWRIGHT || '/opt/node22/lib/node_modules/playwright/index.mjs';
const { chromium } = await import(pw.startsWith('/') ? pathToFileURL(pw).href : pw);

const PAGE = `<!doctype html><meta charset="utf-8"><style>html,body{margin:0;background:#000}canvas{display:block}</style>
<canvas id="c"></canvas><script type="module" src="/brand/tools/intro-scene.js"></script>`;
const TYPES = { '.js': 'text/javascript', '.mjs': 'text/javascript' };
const server = http.createServer((req, res) => {
  const u = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  let file = null;
  if (u === '/') { res.writeHead(200, { 'Content-Type': 'text/html' }); res.end(PAGE); return; }
  if (u.startsWith('/brand/')) file = path.join(BRAND, path.normalize(u.slice(7)));
  if (!file || !file.startsWith(APP) || !fs.existsSync(file)) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { 'Content-Type': TYPES[path.extname(file)] || 'application/octet-stream' });
  fs.createReadStream(file).pipe(res);
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: Math.round(1280 * SCALE), height: Math.round(720 * SCALE) } });
page.on('pageerror', (e) => console.error('page error:', e.message));
page.on('console', (m) => { if (m.type() === 'error') console.error('console:', m.text()); });
const grab = async (p, v) => Buffer.from((await page.evaluate(([a, b]) => window.__renderAt(a, b), [p, v])).split(',')[1], 'base64');

fs.mkdirSync(OUT, { recursive: true });
for (const themeId of THEME_IDS) {
  const th = THEMES[themeId];
  if (!th) { console.error('unknown theme', themeId); process.exit(1); }
  const q = new URLSearchParams({ scale: String(SCALE), ground: th.ground, mark: th.mark, text: th.text, light: String(th.light), dither: DITHER });
  await page.goto(`http://127.0.0.1:${server.address().port}/?${q}`);
  await page.waitForFunction(() => window.__ready === true, null, { timeout: 120000 });
  const suffix = themeId === 'zitrus' ? '' : '-' + themeId;
  if (STILLS.length) {
    for (const p of STILLS) { const f = path.join(OUT, `still${suffix}-${String(Math.round(p * 1000)).padStart(4, '0')}.png`); fs.writeFileSync(f, await grab(p, VARIANTS[0])); console.log('wrote', f); }
    continue;
  }
  for (const v of VARIANTS) {
    const dur = BEATS[v].dur, n = Math.round(dur * FPS / 1000);
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'velox-intro-'));
    const t0 = Date.now();
    for (let i = 0; i < n; i++) {
      fs.writeFileSync(path.join(tmp, `f${String(i).padStart(4, '0')}.png`), await grab(i / (n - 1), v));
      if (i % 40 === 0) console.log(`${themeId} ${v}: frame ${i + 1}/${n} (${Math.round((Date.now() - t0) / 1000)} s)`);
    }
    const file = path.join(OUT, `${NAME}-${v}${suffix}${HD ? '-hd' : ''}.webm`);
    const lightGround = th.light ? [] : [];
    const common = ['-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', path.join(tmp, 'f%04d.png'), '-an', '-c:v', 'libvpx-vp9', '-pix_fmt', 'yuv420p', '-b:v', '0', '-crf', String(CRF[v]),
      '-g', String(FPS), '-row-mt', '1', '-deadline', 'good', '-cpu-used', '1', '-auto-alt-ref', '0', '-colorspace', MATRIX, '-color_primaries', MATRIX, '-color_trc', MATRIX, '-color_range', 'tv',
      '-aq-mode', arg('--aq', '0'), '-sharpness', '0', ...lightGround,
      '-vf', `scale=in_range=full:out_range=tv:out_color_matrix=${MATRIX}:flags=accurate_rnd+full_chroma_int,format=yuv420p`];
    const log = path.join(tmp, 'pass');
    let r = spawnSync('ffmpeg', [...common, '-pass', '1', '-passlogfile', log, '-f', 'null', '/dev/null'], { stdio: 'inherit' });
    if (r.status === 0) r = spawnSync('ffmpeg', [...common, '-pass', '2', '-passlogfile', log, file], { stdio: 'inherit' });
    if (r.status !== 0) { console.error('ffmpeg failed'); process.exit(1); }
    console.log(`${themeId} ${v}: ${n} frames at ${FPS} fps -> ${file} (${fs.statSync(file).size} bytes)`);
    if (arg('--keep-frames', '')) fs.cpSync(tmp, path.join(OUT, `frames-${v}${suffix}`), { recursive: true });
    fs.rmSync(tmp, { recursive: true, force: true });
  }
}
await browser.close(); server.close();
