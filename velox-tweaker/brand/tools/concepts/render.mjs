// VELOX intro concepts, phase 1 (look development; not shipped, not committed).
//
//   node brand/tools/concepts/render.mjs --concept a [--out <dir>]            film -> konzept-a.mp4 (+ sound), kontakt-a.png, VP9 size estimate,
//                                                                              last frame checked against the static wordmark (SVG)
//   node brand/tools/concepts/render.mjs --concept a --stills 300,900,1500     PNG stills at those times (ms) for look development
//   node brand/tools/concepts/render.mjs --concept a --sound-only               only the sound (WAV) - remuxed into an existing film
//
// Each concept is a module concept-<x>.js that sets window.__scene = { dur, title, keys: [[ms, caption], ...], renderAt(ms) -> dataURL,
// sound() -> { wav (base64), peak } }. Pure functions of time: fixed steps, seeded randomness, 1280 x 720, 60 fps.
import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const BRAND = path.resolve(HERE, '../..');
const APP = path.resolve(BRAND, '..');
const argv = process.argv.slice(2);
const arg = (n, d) => (argv.includes(n) ? argv[argv.indexOf(n) + 1] : d);
const CONCEPTS = arg('--concept', 'a').split(',');
const FPS = +arg('--fps', 60);
const OUT = path.resolve(arg('--out', '/tmp/claude-0/-home-user-vanity-/9a17bf82-7ef2-54ca-af21-b145f7b7b178/scratchpad/intro5'));
const STILLS = arg('--stills', '').split(',').filter(Boolean).map(Number);
const SOUND_ONLY = argv.includes('--sound-only');
const KEEP = argv.includes('--keep-frames');

const pw = process.env.PLAYWRIGHT || '/opt/node22/lib/node_modules/playwright/index.mjs';
const { chromium } = await import(pathToFileURL(pw).href);

const page0 = (c) => `<!doctype html><meta charset="utf-8"><style>html,body{margin:0;background:#000}canvas{display:block}</style>
<script type="importmap">{"imports":{"three":"/vendor/three.module.min.js"}}</script><canvas id="c" width="1280" height="720"></canvas>
<script type="module" src="/concepts/concept-${c}.js"></script>`;
const TYPES = { '.js': 'text/javascript', '.mjs': 'text/javascript', '.svg': 'image/svg+xml', '.png': 'image/png', '.woff2': 'font/woff2', '.css': 'text/css' };
// the vendored website build of three.js is tree-shaken (ten exports); the full r170 module comes from the repo's history
const THREE_FULL = path.join(os.tmpdir(), 'three-r170-full.module.min.js');
if (!fs.existsSync(THREE_FULL)) {
  const r = spawnSync('git', ['show', '54f754e:velox-tweaker/website/assets/vendor/three/three.module.min.js'], { cwd: APP, maxBuffer: 1 << 26 });
  if (r.status !== 0) throw new Error('could not read the full three.js build from git');
  fs.writeFileSync(THREE_FULL, r.stdout);
}
let current = 'a';
const server = http.createServer((req, res) => {
  const u = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  let file = null;
  if (u === '/') { res.writeHead(200, { 'Content-Type': 'text/html' }); res.end(page0(current)); return; }
  if (u === '/blank') { res.writeHead(200, { 'Content-Type': 'text/html' }); res.end('<!doctype html><meta charset="utf-8">'); return; }
  if (u === '/vendor/three.module.min.js') file = THREE_FULL;
  else if (u.startsWith('/concepts/')) file = path.join(HERE, path.normalize(u.slice(10)));
  else if (u.startsWith('/brand/')) file = path.join(BRAND, path.normalize(u.slice(7)));
  else if (u.startsWith('/out/')) file = path.join(OUT, path.normalize(u.slice(5)));
  if (!file || !fs.existsSync(file)) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { 'Content-Type': TYPES[path.extname(file)] || 'application/octet-stream' });
  fs.createReadStream(file).pipe(res);
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${server.address().port}`;
const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--enable-webgl', '--autoplay-policy=no-user-gesture-required'] });
const ff = (args) => { const r = spawnSync('ffmpeg', ['-y', '-loglevel', 'error', ...args], { stdio: 'inherit' }); if (r.status !== 0) throw new Error('ffmpeg failed: ' + args.join(' ')); };
fs.mkdirSync(OUT, { recursive: true });

for (const c of CONCEPTS) {
  current = c;
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  page.on('pageerror', (e) => { console.error('page error:', e.message); process.exit(1); });
  page.on('console', (m) => { if (m.type() === 'error' || m.text().startsWith('[scene]')) console.log('console:', m.text()); });
  await page.goto(base + '/');
  await page.waitForFunction(() => window.__scene && window.__scene.ready === true, null, { timeout: 180000 });
  const meta = await page.evaluate(() => ({ dur: window.__scene.dur, title: window.__scene.title, keys: window.__scene.keys }));
  const grab = async (ms) => Buffer.from((await page.evaluate((t) => window.__scene.renderAt(t), ms)).split(',')[1], 'base64');

  if (STILLS.length) {
    for (const ms of STILLS) { const f = path.join(OUT, `still-${c}-${String(ms).padStart(4, '0')}.png`); fs.writeFileSync(f, await grab(ms)); console.log('wrote', f); }
    await page.close(); continue;
  }
  const wavFile = path.join(OUT, `sound-${c}.wav`);
  const snd = await page.evaluate(() => window.__scene.sound());
  fs.writeFileSync(wavFile, Buffer.from(snd.wav, 'base64'));
  console.log(`${c}: sound ${wavFile} (peak ${snd.peak.toFixed(3)})`);
  const frames = path.join(OUT, `frames-${c}`);
  const mp4 = path.join(OUT, `konzept-${c}.mp4`);
  if (SOUND_ONLY) {
    const tmp = mp4.replace('.mp4', '.tmp.mp4');
    ff(['-i', mp4, '-i', wavFile, '-map', '0:v', '-map', '1:a', '-c:v', 'copy', '-c:a', 'aac', '-b:a', '192k', '-shortest', '-movflags', '+faststart', tmp]);
    fs.renameSync(tmp, mp4); await page.close(); continue;
  }
  fs.rmSync(frames, { recursive: true, force: true }); fs.mkdirSync(frames, { recursive: true });
  const n = Math.round(meta.dur * FPS / 1000), t0 = Date.now();
  for (let i = 0; i < n; i++) {
    fs.writeFileSync(path.join(frames, `f${String(i).padStart(4, '0')}.png`), await grab(i * 1000 / FPS));
    if (i % 30 === 0) console.log(`${c}: frame ${i + 1}/${n} (${Math.round((Date.now() - t0) / 1000)} s)`);
  }
  // preview film: H.264 + AAC (plays everywhere). The last frame is held 0.7 s so the sound's tail rings out over the settled wordmark
  // (as it does in the app). Loudness evened out across the concepts (about -22 LUFS, peaks at most -1 dBFS) so they compare fairly.
  const lu = spawnSync('ffmpeg', ['-hide_banner', '-i', wavFile, '-af', 'ebur128=peak=sample', '-f', 'null', '-'], { encoding: 'utf8' }).stderr;
  const I = +(lu.match(/I:\s+(-?[\d.]+) LUFS/g) || ['I: -23 LUFS']).pop().match(/-?[\d.]+/)[0];
  const pk = +((lu.match(/Peak:\s+(-?[\d.]+) dBFS/g) || ['Peak: -6 dBFS']).pop().match(/-?[\d.]+/)[0]);
  const gain = Math.min(-22 - I, -1 - pk);
  ff(['-framerate', String(FPS), '-i', path.join(frames, 'f%04d.png'), '-i', wavFile, '-map', '0:v', '-map', '1:a',
    '-c:v', 'libx264', '-preset', 'slow', '-crf', '12', '-tune', 'animation', '-pix_fmt', 'yuv420p', '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-color_range', 'tv',
    '-vf', 'tpad=stop_mode=clone:stop_duration=0.7,scale=in_range=full:out_range=tv:out_color_matrix=bt709:flags=accurate_rnd+full_chroma_int,format=yuv420p',
    '-af', `volume=${gain.toFixed(2)}dB,apad`, '-t', String(meta.dur / 1000 + 0.7),
    '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', mp4]);
  console.log(`${c}: sound ${I} LUFS, peak ${pk} dBFS, gain ${gain.toFixed(2)} dB`);
  // what it would weigh as shipped: VP9 exactly like brand/tools/render-intro.mjs (crf 26, two passes, BT.601, no audio)
  const webm = path.join(os.tmpdir(), `concept-${c}.webm`), log = path.join(os.tmpdir(), `concept-${c}-pass`);
  const vp9 = ['-framerate', String(FPS), '-i', path.join(frames, 'f%04d.png'), '-an', '-c:v', 'libvpx-vp9', '-pix_fmt', 'yuv420p', '-b:v', '0', '-crf', '26', '-g', String(FPS), '-row-mt', '1',
    '-deadline', 'good', '-cpu-used', '1', '-auto-alt-ref', '0', '-colorspace', 'smpte170m', '-color_primaries', 'smpte170m', '-color_trc', 'smpte170m', '-color_range', 'tv', '-aq-mode', '0',
    '-vf', 'scale=in_range=full:out_range=tv:out_color_matrix=smpte170m:flags=accurate_rnd+full_chroma_int,format=yuv420p'];
  ff([...vp9, '-pass', '1', '-passlogfile', log, '-f', 'null', '/dev/null']); ff([...vp9, '-pass', '2', '-passlogfile', log, webm]);
  const vp9Bytes = fs.statSync(webm).size;
  // the sound as it might ship (Opus 48 kb/s) for the size note
  const opus = path.join(os.tmpdir(), `concept-${c}.opus`); ff(['-i', wavFile, '-c:a', 'libopus', '-b:a', '48k', opus]);
  const opusBytes = fs.statSync(opus).size;

  // contact sheet: the key moments, rendered in the browser with the brand's fonts
  const keyFrames = meta.keys.map(([ms, cap]) => { const i = Math.min(n - 1, Math.round(ms * FPS / 1000)); return { i, ms: Math.round(i * 1000 / FPS), cap }; });
  const sheet = await browser.newPage({ viewport: { width: 1600, height: 900 } });
  await sheet.goto(base + '/blank');   // same origin as the fonts
  const cells = keyFrames.map((k) => `<figure><img src="/out/frames-${c}/f${String(k.i).padStart(4, '0')}.png"><figcaption><b>${(k.ms / 1000).toFixed(2)} s</b> ${k.cap}</figcaption></figure>`).join('');
  await sheet.setContent(`<!doctype html><meta charset="utf-8"><base href="${base}/"><link rel="stylesheet" href="/brand/fonts.css">
<style>body{margin:0;background:#050a08;color:#A3B8AE;font:500 13px "Hanken Grotesk",sans-serif;padding:28px 32px}
h1{font:700 26px "Bricolage Grotesque",sans-serif;color:#EAF2ED;margin:0 0 4px;letter-spacing:-.02em}p{margin:0 0 18px}
main{display:grid;grid-template-columns:repeat(${keyFrames.length > 8 ? 5 : 4},1fr);gap:14px}figure{margin:0}img{width:100%;display:block;border:1px solid #223730}
figcaption{margin-top:6px;line-height:1.35}b{color:#D6F23E;font-weight:600;margin-right:4px}</style>
<h1>${meta.title}</h1><p>Kontaktbogen · ${keyFrames.length} Bilder · 1280 × 720 · ${FPS} fps · ${(meta.dur / 1000).toFixed(2)} s</p><main>${cells}</main>`, { waitUntil: 'networkidle' });
  await sheet.evaluate(async () => { await document.fonts.load('700 26px "Bricolage Grotesque"'); await document.fonts.load('500 13px "Hanken Grotesk"'); await document.fonts.ready; });
  const h = await sheet.evaluate(() => document.body.scrollHeight);
  await sheet.setViewportSize({ width: 1600, height: h });
  await sheet.screenshot({ path: path.join(OUT, `kontakt-${c}.png`) });
  await sheet.close();

  // last frame against the static wordmark (the SVG, drawn by the browser at the page's size: 1.75 x narrower than the frame, centred)
  const lastName = `f${String(n - 1).padStart(4, '0')}.png`;
  const cmp = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  await cmp.goto(base + '/blank');
  const res = await cmp.evaluate(async ([fr]) => {
    const load = (src) => new Promise((ok, no) => { const i = new Image(); i.onload = () => ok(i); i.onerror = no; i.src = src; });
    const [a, svg] = await Promise.all([load(fr), load('/brand/wordmark.svg')]);
    const ca = new OffscreenCanvas(1280, 720), xa = ca.getContext('2d'); xa.drawImage(a, 0, 0);
    const cb = new OffscreenCanvas(1280, 720), xb = cb.getContext('2d'); xb.fillStyle = '#09120F'; xb.fillRect(0, 0, 1280, 720);
    const w = 1280 / 1.75, hh = w * 60 / 228.52; xb.drawImage(svg, (1280 - w) / 2, (720 - hh) / 2, w, hh);
    const A = xa.getImageData(0, 0, 1280, 720).data, B = xb.getImageData(0, 0, 1280, 720).data;
    let sum = 0, big = 0, maxd = 0;
    for (let i = 0; i < A.length; i += 4) { const d = Math.max(Math.abs(A[i] - B[i]), Math.abs(A[i + 1] - B[i + 1]), Math.abs(A[i + 2] - B[i + 2])); sum += d; if (d > 8) big++; if (d > maxd) maxd = d; }
    // the shapes' area, for a fair percentage: pixels that are not ground in the reference
    let shape = 0; for (let i = 0; i < B.length; i += 4) if (B[i] > 40) shape++;
    return { mean: sum / (A.length / 4), over8: big, overPctOfShape: 100 * big / shape, maxd };
  }, [`/out/frames-${c}/${lastName}`]);
  await cmp.close();
  const report = { concept: c, title: meta.title, durMs: meta.dur, frames: n, mp4Bytes: fs.statSync(mp4).size, vp9Bytes, opusBytes, lastFrame: res };
  fs.writeFileSync(path.join(OUT, `report-${c}.json`), JSON.stringify(report, null, 2));
  console.log(JSON.stringify(report));
  fs.copyFileSync(path.join(frames, lastName), path.join(OUT, `last-${c}.png`));
  if (!KEEP) fs.rmSync(frames, { recursive: true, force: true });
  await page.close();
}
await browser.close(); server.close();
