// Renders the VELOX start sequence "Raster" as video: brand/intro-long.webm (2.6 s) and brand/intro-short.webm (0.9 s), one pair per
// colour theme, and the 1080p pair of the default theme.
//
//   node brand/tools/render-intro.mjs                         both clips of the default theme -> brand/ (then: node tools/sync-brand.mjs)
//   node brand/tools/render-intro.mjs --theme all             every built-in theme (intro-<variant>-<theme>.webm; zitrus is the default pair)
//   node brand/tools/render-intro.mjs --hd                    the 1920 x 1080 pair intro-<long|short>-hd.webm of the default theme (devicePixelRatio >= 1.75)
//   node brand/tools/render-intro.mjs --variant long [--crf 30] [--fps 60] [--out <dir>] [--name intro] [--theme zitrus|tag|...|all]
//   node brand/tools/render-intro.mjs --stills 300,900,1500 [--variant long] [--out <dir>]     PNG stills at those times (ms)
//   node brand/tools/render-intro.mjs --preview <dir> [--variant long|short|both] [--theme zitrus]
//        a preview for people: <dir>/intro-<variant>.mp4 (H.264 + the product's own sound from brand/sound.js, mixed louder, the last
//        frame held 0.7 s so the sound rings out), <dir>/kontakt-<variant>.png (contact sheet at the beats), and the last frame checked
//        against brand/wordmark.svg drawn by the browser
//
// Needs Chromium (Playwright; Canvas 2D, no GPU required) and ffmpeg with libvpx-vp9 (and libx264 for --preview). The scene is
// brand/tools/intro-scene.js; the beats are brand/sound.js BEATS, the same numbers the player (intro.js) and the sound read.
// Everything is deterministic (pure function of time, seeded dither).
//
// SOURCE PARAMETERS (also in brand/V3-IDENTITY.md, section "Gerendertes Intro")
//   frame 1280 x 720 (other themes encoded at 960 x 540), 60 fps, the theme's ink baked in as ground (opaque clip), VP9 yuv420p, BT.601 matrix
//   and tags (smpte170m: decodes exactly in Chromium's software path), limited range, constrained quality, two passes, alt-ref frames, ONE
//   keyframe (the clip always plays from its start; a keyframe per second cost 15 % for nothing), no audio track.
//   The wordmark's box (viewBox 228.52 x 60) is 1280 / 1.75 = 731 px wide and centred in the final frame: the page sizes the video at
//   1.75 x the wordmark and centres it on it, so the last frame lies exactly on the static wordmark.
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
const PREVIEW = arg('--preview', '');
const VARIANTS = arg('--variant', 'both') === 'both' ? ['long', 'short'] : [arg('--variant', 'long')];
const FPS = +arg('--fps', 60);
// shipped (VELOX 4.2.1, see V3-IDENTITY "Gerendertes Intro"): the default theme 1280 x 720, long crf 32 / short 34; its 1080p pair 34 / 36;
// the seven other themes 960 x 540 (THEME_W), long 38 / short 40 - every clip is in the installer once, and the budget is VeloxSetup.exe < 3 MiB
const HD = argv.includes('--hd');   // 1.5 x the frame (1920 x 1080), same picture: one unit = 4.8 px; named intro-<variant>-hd.webm, default theme only
const THEME_W = +arg('--theme-width', 960);   // the non-default themes are encoded at this width (rendered at 1280, scaled with Lanczos)
const crfFor = (v, themeId) => (themeId !== 'zitrus' && !HD
  ? { long: +arg('--crf-theme', 38), short: +arg('--crf-theme-short', 40) }[v]
  : { long: +arg('--crf', HD ? 34 : 32), short: +arg('--crf-short', HD ? 36 : 34) }[v]);
const OUT = path.resolve(arg('--out', PREVIEW || BRAND));
const NAME = arg('--name', 'intro');
const STILLS = arg('--stills', '').split(',').filter(Boolean).map(Number);
const SCALE = HD ? 1.5 : +arg('--scale', 1);
const THEME_ARG = arg('--theme', 'zitrus');
// theme colours straight from brand/themes.css: ground (--vx-ink), the columns (--vx-ink-2), the V (--vx-mark) and the letters (--vx-bone)
const CSS = fs.readFileSync(path.join(BRAND, 'themes.css'), 'utf8');
const THEMES = {};
for (const m of CSS.matchAll(/(?:^|\n)(?::root, )?\[data-theme="([a-z]+)"\]\s*\{([^}]*)\}/g)) {
  const get = (n) => (m[2].match(new RegExp('--vx-' + n + ':\\s*#([0-9A-Fa-f]{6})')) || [])[1];
  if (get('ink') && get('mark') && get('bone') && get('ink-2')) THEMES[m[1]] = { ground: get('ink'), panel: get('ink-2'), mark: get('mark'), text: get('bone') };
}
const THEME_IDS = THEME_ARG === 'all' ? Object.keys(THEMES) : THEME_ARG.split(',');
if (HD && (THEME_IDS.length !== 1 || THEME_IDS[0] !== 'zitrus')) { console.error('--hd renders the default theme (zitrus) only'); process.exit(1); }
// the matrix: Chromium's software video path (and so possibly WebView2's) reads a BT.709 clip with a visible shift on saturated colours
// (citrus came out 7 levels off in R and B); BT.601 matrix + tags decode exactly
const MATRIX = arg('--matrix', 'smpte170m');

const { BEATS } = await import(pathToFileURL(path.join(BRAND, 'sound.js')).href);
const pw = process.env.PLAYWRIGHT || '/opt/node22/lib/node_modules/playwright/index.mjs';
const { chromium } = await import(pw.startsWith('/') ? pathToFileURL(pw).href : pw);

const PAGE = `<!doctype html><meta charset="utf-8"><style>html,body{margin:0;background:#000}canvas{display:block}</style>
<canvas id="c"></canvas><script type="module" src="/brand/tools/intro-scene.js"></script>`;
const TYPES = { '.js': 'text/javascript', '.mjs': 'text/javascript', '.svg': 'image/svg+xml', '.css': 'text/css', '.woff2': 'font/woff2', '.png': 'image/png' };
const server = http.createServer((req, res) => {
  const u = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  let file = null;
  if (u === '/') { res.writeHead(200, { 'Content-Type': 'text/html' }); res.end(PAGE); return; }
  if (u === '/blank') { res.writeHead(200, { 'Content-Type': 'text/html' }); res.end('<!doctype html><meta charset="utf-8">'); return; }
  if (u.startsWith('/brand/')) file = path.join(BRAND, path.normalize(u.slice(7)));
  if (u.startsWith('/out/')) file = path.join(OUT, path.normalize(u.slice(5)));
  if (!file || !(file.startsWith(APP) || file.startsWith(OUT)) || !fs.existsSync(file)) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { 'Content-Type': TYPES[path.extname(file)] || 'application/octet-stream' });
  fs.createReadStream(file).pipe(res);
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const ORIGIN = `http://127.0.0.1:${server.address().port}`;
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: Math.round(1280 * SCALE), height: Math.round(720 * SCALE) } });
page.on('pageerror', (e) => { console.error('page error:', e.message); process.exit(1); });
page.on('console', (m) => { if (m.type() === 'error') console.error('console:', m.text()); });
const grab = async (ms, v) => Buffer.from((await page.evaluate(([a, b]) => window.__renderAtMs(a, b), [ms, v])).split(',')[1], 'base64');
const ff = (args) => { const r = spawnSync('ffmpeg', ['-y', '-loglevel', 'error', ...args], { stdio: 'inherit' }); if (r.status !== 0) { console.error('ffmpeg failed'); process.exit(1); } };
const frameTime = (i, n, dur) => (i === n - 1 ? dur : i * 1000 / FPS);   // the last frame is the end of the clock: exactly the settled picture

fs.mkdirSync(OUT, { recursive: true });
for (const themeId of THEME_IDS) {
  const th = THEMES[themeId];
  if (!th) { console.error('unknown theme', themeId); process.exit(1); }
  const q = new URLSearchParams({ scale: String(SCALE), ground: th.ground, panel: th.panel, mark: th.mark, text: th.text, dither: arg('--dither', '1'), slide: arg('--slide', '150') });
  await page.goto(`${ORIGIN}/?${q}`);
  await page.waitForFunction(() => window.__ready === true, null, { timeout: 120000 });
  const suffix = themeId === 'zitrus' ? '' : '-' + themeId;
  if (STILLS.length) {
    for (const ms of STILLS) { const f = path.join(OUT, `still-${VARIANTS[0]}${suffix}-${String(ms).padStart(4, '0')}.png`); fs.writeFileSync(f, await grab(ms, VARIANTS[0])); console.log('wrote', f); }
    continue;
  }
  for (const v of VARIANTS) {
    const dur = BEATS[v].dur, n = Math.round(dur * FPS / 1000) + 1;
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'velox-intro-'));
    const t0 = Date.now();
    for (let i = 0; i < n; i++) {
      fs.writeFileSync(path.join(tmp, `f${String(i).padStart(4, '0')}.png`), await grab(frameTime(i, n, dur), v));
      if (i % 40 === 0) console.log(`${themeId} ${v}: frame ${i + 1}/${n} (${Math.round((Date.now() - t0) / 1000)} s)`);
    }
    if (PREVIEW) { await preview(v, tmp, n, dur); fs.rmSync(tmp, { recursive: true, force: true }); continue; }
    const file = path.join(OUT, `${NAME}-${v}${suffix}${HD ? '-hd' : ''}.webm`);
    const small = themeId !== 'zitrus' && !HD && THEME_W < 1280 ? `scale=${THEME_W}:${Math.round(THEME_W * 9 / 16)}:flags=lanczos+accurate_rnd+full_chroma_int:` : 'scale=';
    const common = ['-framerate', String(FPS), '-i', path.join(tmp, 'f%04d.png'), '-an', '-c:v', 'libvpx-vp9', '-pix_fmt', 'yuv420p', '-b:v', '0', '-crf', String(crfFor(v, themeId)),
      '-g', '999', '-row-mt', '1', '-deadline', 'good', '-cpu-used', '0', '-auto-alt-ref', '1', '-lag-in-frames', '25', '-colorspace', MATRIX, '-color_primaries', MATRIX, '-color_trc', MATRIX, '-color_range', 'tv',
      '-aq-mode', arg('--aq', '0'), '-sharpness', '0', '-tile-columns', '0',
      '-vf', `${small}in_range=full:out_range=tv:out_color_matrix=${MATRIX}${small === 'scale=' ? ':flags=accurate_rnd+full_chroma_int' : ''},format=yuv420p`];
    const log = path.join(tmp, 'pass');
    ff([...common, '-pass', '1', '-passlogfile', log, '-f', 'null', '/dev/null']);
    ff([...common, '-pass', '2', '-passlogfile', log, file]);
    console.log(`${themeId} ${v}: ${n} frames at ${FPS} fps -> ${file} (${fs.statSync(file).size} bytes)`);
    if (arg('--keep-frames', '')) fs.cpSync(tmp, path.join(OUT, `frames-${v}${suffix}`), { recursive: true });
    fs.rmSync(tmp, { recursive: true, force: true });
  }
}

// ---- preview for people: film with the product's sound, contact sheet, last frame against the wordmark
async function preview(v, frames, n, dur) {
  const B = BEATS[v];
  // the sound: brand/sound.js's own plan for the rendered intro, rendered offline (the player schedules the very same cue)
  const snd = await page.evaluate(async ([plan, ms]) => {
    const Sound = await import('/brand/sound.js');
    const sr = 48000, ctx = new OfflineAudioContext(2, Math.ceil(sr * ms / 1000), sr);
    Sound.scheduleCue(ctx, ctx.destination, 0, Sound.PLANS[plan], 0);
    const buf = await ctx.startRendering(), L = buf.getChannelData(0), R = buf.getChannelData(1);
    const out = new Int16Array(L.length * 2); let peak = 0;
    for (let i = 0; i < L.length; i++) { peak = Math.max(peak, Math.abs(L[i]), Math.abs(R[i])); out[2 * i] = Math.max(-32768, Math.min(32767, Math.round(L[i] * 32767))); out[2 * i + 1] = Math.max(-32768, Math.min(32767, Math.round(R[i] * 32767))); }
    let bin = ''; const u8 = new Uint8Array(out.buffer); for (let i = 0; i < u8.length; i += 0x8000) bin += String.fromCharCode.apply(null, u8.subarray(i, i + 0x8000));
    return { pcm: btoa(bin), peak };
  }, ['v' + v, dur + 900]);
  const raw = path.join(frames, 'sound.s16'); fs.writeFileSync(raw, Buffer.from(snd.pcm, 'base64'));
  const wav = path.join(OUT, `intro-${v}.wav`);
  ff(['-f', 's16le', '-ar', '48000', '-ac', '2', '-i', raw, wav]);
  // louder for listening (the product plays it quietly on purpose): -18 LUFS, peaks limited to -1 dBFS
  const mp4 = path.join(OUT, `intro-${v}.mp4`);
  ff(['-framerate', String(FPS), '-i', path.join(frames, 'f%04d.png'), '-i', wav, '-map', '0:v', '-map', '1:a',
    '-c:v', 'libx264', '-preset', 'slow', '-crf', '12', '-tune', 'animation', '-pix_fmt', 'yuv420p', '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-color_range', 'tv',
    '-vf', 'tpad=stop_mode=clone:stop_duration=0.7,scale=in_range=full:out_range=tv:out_color_matrix=bt709:flags=accurate_rnd+full_chroma_int,format=yuv420p',
    '-af', 'loudnorm=I=-18:TP=-1:LRA=11:linear=true,apad', '-t', String((n / FPS) + 0.7), '-ar', '48000', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', mp4]);
  // contact sheet at the beats
  const o = B.open, c = B.contract;
  const keys = (v === 'long'
    ? [[60, 'Tinte'], [o.t + 2 * o.gap + 120, 'Spalten öffnen sich'], [o.t + 4 * o.gap + o.dur - 60, 'das Plakat baut sich auf'], [c.t - 40, 'Plakat steht still: VELOX'],
      [c.t + 70, 'Raster zieht sich zusammen'], [c.t + 200, 'Details werden Buchstaben'], [B.cut - 20, 'E L O X stehen, das V ist noch riesig'], [B.cut + B.cutDur, 'der Schnitt'],
      [B.vland.t + 160, 'das V kommt an seinen Platz'], [dur, 'Ende: statisches Wortzeichen']]
    : [[40, 'Spalten schnappen auf'], [c.t - 10, 'Plakat steht'], [c.t + 90, 'Raster zieht sich zusammen'], [B.cut - 20, 'E L O X stehen'],
      [B.cut + B.cutDur, 'der Schnitt'], [B.vland.t + 110, 'das V kommt'], [B.vland.t + 230, 'landet'], [dur, 'Ende: statisches Wortzeichen']]).sort((a, b) => a[0] - b[0]);
  const kf = keys.map(([ms, cap]) => { const i = Math.min(n - 1, Math.round(ms * FPS / 1000)); return { i, ms: Math.round(frameTime(i, n, dur)), cap }; });
  const keep = path.join(OUT, `frames-${v}`); fs.rmSync(keep, { recursive: true, force: true }); fs.mkdirSync(keep);
  for (const k of kf) fs.copyFileSync(path.join(frames, `f${String(k.i).padStart(4, '0')}.png`), path.join(keep, `f${String(k.i).padStart(4, '0')}.png`));
  fs.copyFileSync(path.join(frames, `f${String(n - 1).padStart(4, '0')}.png`), path.join(OUT, `last-${v}.png`));
  const sheet = await browser.newPage({ viewport: { width: 1600, height: 900 } });
  await sheet.goto(ORIGIN + '/blank');
  const cells = kf.map((k) => `<figure><img src="/out/frames-${v}/f${String(k.i).padStart(4, '0')}.png"><figcaption><b>${(k.ms / 1000).toFixed(2)} s</b> ${k.cap}</figcaption></figure>`).join('');
  await sheet.setContent(`<!doctype html><meta charset="utf-8"><link rel="stylesheet" href="${ORIGIN}/brand/fonts.css">
<style>body{margin:0;background:#050a08;color:#A3B8AE;font:500 13px "Hanken Grotesk",sans-serif;padding:28px 32px}h1{font:700 26px "Bricolage Grotesque",sans-serif;color:#EAF2ED;margin:0 0 4px;letter-spacing:-.02em}
p{margin:0 0 18px}main{display:grid;grid-template-columns:repeat(${kf.length > 8 ? 5 : 4},1fr);gap:14px}figure{margin:0}img{width:100%;display:block;border:1px solid #223730}figcaption{margin-top:6px;line-height:1.35}b{color:#D6F23E;font-weight:600;margin-right:4px}</style>
<h1>VELOX Intro "Raster" · ${v === 'long' ? 'lang' : 'kurz'}</h1><p>Kontaktbogen · ${kf.length} Bilder · 1280 × 720 · ${FPS} fps · ${(dur / 1000).toFixed(2)} s</p><main>${cells}</main>`, { waitUntil: 'networkidle' });
  await sheet.evaluate(async () => { await document.fonts.load('700 26px "Bricolage Grotesque"'); await document.fonts.load('500 13px "Hanken Grotesk"'); });
  await sheet.setViewportSize({ width: 1600, height: await sheet.evaluate(() => document.body.scrollHeight) });
  await sheet.screenshot({ path: path.join(OUT, `kontakt-${v}.png`) });
  await sheet.close();
  // the last frame against brand/wordmark.svg drawn by the browser at the page's size (the full check: brand/tools/verify-handover.mjs)
  const cmp = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  await cmp.goto(ORIGIN + '/blank');
  const res = await cmp.evaluate(async (fr) => {
    const load = (src) => new Promise((ok, no) => { const i = new Image(); i.onload = () => ok(i); i.onerror = no; i.src = src; });
    const [a, svg] = await Promise.all([load(fr), load('/brand/wordmark.svg')]);
    const xa = new OffscreenCanvas(1280, 720).getContext('2d'); xa.drawImage(a, 0, 0);
    const xb = new OffscreenCanvas(1280, 720).getContext('2d'); xb.fillStyle = '#09120F'; xb.fillRect(0, 0, 1280, 720);
    const w = 1280 / 1.75, h = w * 60 / 228.52; xb.drawImage(svg, (1280 - w) / 2, (720 - h) / 2, w, h);
    const A = xa.getImageData(0, 0, 1280, 720).data, Bd = xb.getImageData(0, 0, 1280, 720).data;
    let sum = 0, big = 0, shape = 0;
    for (let i = 0; i < A.length; i += 4) { const d = Math.max(Math.abs(A[i] - Bd[i]), Math.abs(A[i + 1] - Bd[i + 1]), Math.abs(A[i + 2] - Bd[i + 2])); sum += d; if (d > 8) big++; if (Bd[i] > 40) shape++; }
    return { mean: +(sum / (A.length / 4)).toFixed(4), over8PctOfShape: +(100 * big / shape).toFixed(2) };
  }, `/out/last-${v}.png`);
  await cmp.close();
  console.log(`preview ${v}: ${mp4} (${fs.statSync(mp4).size} bytes), sound peak ${snd.peak.toFixed(3)} (product level), last frame vs wordmark.svg: ${JSON.stringify(res)}`);
}
await browser.close(); server.close();
