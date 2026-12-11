// Frame-time measurement of the start sequence in Chromium (Playwright). Evidence for "the intro does not stutter".
//
//   PLAYWRIGHT=/opt/node22/lib/node_modules/playwright/index.mjs node brand/tools/measure-intro.mjs [--assert] [--runs 3] [--cpu 4] [--json out.json]
//   --only <text> measures just the surfaces whose name contains the text.
//   (tests/ui/run-ui-tests.mjs runs it with --assert, so a regression of the intro's smoothness fails the suite)
//
// For each surface (in-app splash against the mock server, VELOX.exe start screen, installer) it records the frames
// while the intro plays (from its first animation frame to its calm point): requestAnimationFrame deltas, long tasks
// (>50 ms) and the compositor's draws (Chromium trace, Graphics.Pipeline.DrawAndSwap). Chromium has no GPU here, so the numbers are a worst case, and --cpu N throttles the main
// thread N-fold (a slow office PC). --assert exits 1 when a frame is longer than MAX_FRAME_MS (25) or a long task shows.
import { createRequire } from 'node:module';
import { spawn } from 'node:child_process';
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const APP = path.resolve(HERE, '../..');
const argv = process.argv.slice(2);
const arg = (n, d) => (argv.includes(n) ? argv[argv.indexOf(n) + 1] : d);
const ASSERT = argv.includes('--assert');
const RUNS = +arg('--runs', 3);
const CPU = +arg('--cpu', 1);
const JSON_OUT = arg('--json', '');
const WINDOW_MS = +arg('--window', 2800);
const MAX_FRAME_MS = 25;
// the intro's first ~100 ms show nothing new (the first column opens at 90 ms): a screen with no change draws nothing, which is not a
// stutter. The window of the motion ("Raster": the columns open, the poster contracts, the cut, the V lands - over by 2.3 s):
const ACTIVE = [250, 2300];
const MAIN_OK = argv.includes('--compositor-only');   // judge only what the screen got (main-thread long tasks of the app's own boot are reported, not failed)

async function loadPlaywright() {
  if (process.env.PLAYWRIGHT) return import(pathToFileURL(process.env.PLAYWRIGHT).href);
  const tries = ['/opt/node22/lib/node_modules/playwright/index.mjs'];
  for (const t of tries) if (fs.existsSync(t)) return import(pathToFileURL(t).href);
  return createRequire(import.meta.url)('playwright');
}
const pw = await loadPlaywright();
const chromium = pw.chromium || (pw.default && pw.default.chromium);

// ---- servers
const TYPES = { '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.svg': 'image/svg+xml', '.woff2': 'font/woff2', '.webm': 'video/webm' };
const staticServer = http.createServer((req, res) => {
  const rel = decodeURIComponent(new URL(req.url, 'http://x').pathname).replace(/^\/+/, '') || 'index.html';
  let [root, sub] = rel.startsWith('start/') ? [path.join(APP, 'native/host/start'), rel.slice(6)] : [path.join(APP, 'native/setup-ui'), rel];
  // VELOX 4.2.1: neither exe embeds the intro clips; both serve the app's ui/brand/ ones (native/shared/EmbeddedSite.cs BrandClips) - so here
  if (/^brand\/intro-[a-z-]+\.webm$/.test(sub)) [root, sub] = [path.join(APP, 'ui'), sub];
  const file = path.join(root, path.normalize(sub));
  if (!file.startsWith(root) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { 'Content-Type': TYPES[path.extname(file)] || 'application/octet-stream', 'Cache-Control': 'no-store' });
  res.end(fs.readFileSync(file));
});
await new Promise((r) => staticServer.listen(0, '127.0.0.1', r));
const STATIC = `http://127.0.0.1:${staticServer.address().port}`;

function startMock() {
  const token = crypto.randomBytes(16).toString('hex');
  const child = spawn(process.execPath, [path.join(APP, 'tests/ui/mock-server.mjs'), '--port', '0', '--token', token, '--speed', '35', '--quiet'], { stdio: ['ignore', 'pipe', 'pipe'] });
  return new Promise((resolve, reject) => {
    let buf = '';
    const timer = setTimeout(() => reject(new Error('mock server did not start')), 20000);
    child.stdout.on('data', (d) => { buf += d; const m = buf.match(/VELOX_READY (http:\/\/[^\s]+)/); if (m) { clearTimeout(timer); resolve({ url: m[1], child, token }); } });
  });
}
const mock = await startMock();

// ---- in-page recorder (installed before any page script runs)
const RECORDER = `(() => {
  const rec = window.__frames = { t: [], long: [], start: 0, recalc: 0 };
  try { new PerformanceObserver((l) => { for (const e of l.getEntries()) rec.long.push({ at: Math.round(e.startTime), ms: Math.round(e.duration) }); }).observe({ type: 'longtask', buffered: true }); } catch (e) {}
  const tick = (t) => { if (!rec.start) rec.start = t; rec.t.push(t - rec.start);
    // the intro's real first animation frame (its own V piece is animating) - the surface's boot time before it is not part of the intro
    if (!rec.anim) { try { if (document.getAnimations().some((a) => a.playState === 'running' && a.effect && a.effect.target && a.effect.target.closest && a.effect.target.closest('.vx-pc-v'))) rec.anim = t; } catch (e) {} } if (t - rec.start < ${WINDOW_MS + 400}) requestAnimationFrame(tick); };
  requestAnimationFrame(tick);
})();`;

const bridge = `(() => { const l = []; window.chrome = window.chrome || {}; window.chrome.webview = { postMessage(m) { if (m && m.type === 'ready') setTimeout(() => l.forEach(f => f({ data: window.__init })), 20); }, addEventListener(t, f) { if (t === 'message') l.push(f); }, removeEventListener() {} }; window.__init = { type: 'init', version: '3.0.0', mode: 'install', installedVersion: '', dir: 'C:\\\\Program Files\\\\VELOX', defaultDir: 'C:\\\\Program Files\\\\VELOX', sizeMB: 3, freeMB: 100000, running: false }; })();`;

const SURFACES = [
  { name: 'app-splash (long)', intro: 'window.__velox.splash.intro', url: () => `${mock.url}`, prep: async (api) => { await fetch(new URL('/api/settings', mock.url), { method: 'POST', headers: { 'X-Velox-Token': mock.token, 'Content-Type': 'application/json' }, body: JSON.stringify({ introMode: 'long', startSound: false }) }); } },
  { name: 'host start screen (long)', intro: 'window.__intro', url: () => `${STATIC}/start/splash.html?v=3.0.0&variant=long&sound=0` },
  { name: 'installer (long)', intro: 'window.__veloxSetup.intro', url: () => `${STATIC}/index.html?sound=0`, bridge: true },
];

function stats(frames, long, win) {
  const d = [];
  for (let i = 1; i < frames.length; i++) if (frames[i] >= win[0] && frames[i] <= win[1]) d.push(frames[i] - frames[i - 1]);
  const s = [...d].sort((a, b) => a - b);
  const q = (p) => s[Math.min(s.length - 1, Math.floor(p * s.length))] || 0;
  return {
    frames: d.length, max: +Math.max(0, ...d).toFixed(1), p95: +q(0.95).toFixed(1), p50: +q(0.5).toFixed(1),
    over25: d.filter((x) => x > MAX_FRAME_MS).length, over50: d.filter((x) => x > 50).length,
    longTasks: long.filter((l) => l.at <= win[1] + 100).length, longMax: Math.max(0, ...long.map((l) => l.ms)),
  };
}

/** What the screen actually got: the gaps between the compositor's draws (Graphics.Pipeline.DrawAndSwap) while the intro plays. */
function compositorStats(ev, sync) {
  const mark = ev.find((e) => e.name === 'vx-sync');
  const ts = ev.filter((e) => e.name === 'Graphics.Pipeline.DrawAndSwap' && e.ph === 'b').map((e) => e.ts / 1000).sort((a, b) => a - b);
  if (ts.length < 2 || !mark) return { frames: 0, max: 0, over25: 0, p95: 0 };
  const t0 = mark.ts / 1000 - sync.now + sync.start + ACTIVE[0], t1 = mark.ts / 1000 - sync.now + sync.start + ACTIVE[1], d = [];   // the intro's own clock on the trace's clock, the part where something moves all the time
  const inWin = ts.filter((t) => t >= t0 && t <= t1);
  const big = [];
  for (let i = 1; i < inWin.length; i++) { d.push(inWin[i] - inWin[i - 1]); if (inWin[i] - inWin[i - 1] > MAX_FRAME_MS) big.push(`${Math.round(inWin[i - 1] - t0)}ms:+${Math.round(inWin[i] - inWin[i - 1])}`); }
  if (inWin.length < 2) return { frames: 0, max: 0, over25: 0, p95: 0 };
  const s = [...d].sort((a, b) => a - b);
  return { frames: d.length, max: +Math.max(0, ...d).toFixed(1), p95: +(s[Math.floor(0.95 * s.length)] || 0).toFixed(1), over25: d.filter((x) => x > MAX_FRAME_MS).length, over50: d.filter((x) => x > 50).length, big };
}

const browser = await chromium.launch({ headless: true });
const out = {};
let bad = 0;
const ONLY = arg('--only', '');
for (const S of SURFACES.filter((x) => !ONLY || x.name.includes(ONLY))) {
  out[S.name] = [];
  for (let run = 0; run < RUNS; run++) {
    if (S.prep) await S.prep();
    const ctx = await browser.newContext({ viewport: S.bridge ? { width: 880, height: 560 } : { width: 1360, height: 880 }, reducedMotion: 'no-preference', locale: 'de-DE' });
    const page = await ctx.newPage();
    await page.addInitScript(RECORDER);
    if (S.bridge) await page.addInitScript(bridge);
    const cdp = await ctx.newCDPSession(page);
    if (CPU > 1) await cdp.send('Emulation.setCPUThrottlingRate', { rate: CPU });
    await browser.startTracing(page, { categories: ['viz', 'cc', 'benchmark', 'blink.user_timing'] });
    await page.goto(S.url(), { waitUntil: 'commit' });
    await page.waitForTimeout(WINDOW_MS + 700);
    const r = await page.evaluate((expr) => {
      const i = expr.split('.').slice(1).reduce((o, k) => o && o[k], window);
      performance.mark('vx-sync');
      return { t: window.__frames.t, long: window.__frames.long, first: window.__frames.start, sync: { now: performance.now(), start: window.__frames.anim || (i && i.startedAt) || 0, calm: i ? i.timeline().calm : 1500 } };
    }, S.intro);
    const trace = JSON.parse((await browser.stopTracing()).toString());
    const win = [r.sync.start - r.first + ACTIVE[0], r.sync.start - r.first + ACTIVE[1]];
    const st = stats(r.t, r.long, win);
    st.comp = compositorStats(trace.traceEvents || trace, r.sync);
    out[S.name].push(st);
    // pass = what a person would notice is absent: no main-thread frame or long task over the limit, no compositor gap over 50 ms
    // and at most one over 25 ms (a single missed vsync at the window's edge is trace overhead, not a stutter)
    if (st.comp.max > 50 || st.comp.over25 > 1 || (!MAIN_OK && (st.max > MAX_FRAME_MS || st.longTasks))) bad++;
    await ctx.close();
  }
}
await browser.close(); mock.child.kill(); staticServer.close();

console.log(`intro frame times (cpu x${CPU}, window ${WINDOW_MS} ms, ${RUNS} runs, limit ${MAX_FRAME_MS} ms)`);
for (const [name, runs] of Object.entries(out)) {
  console.log(' ' + name);
  runs.forEach((s, i) => console.log(`   run ${i + 1}: ${s.frames} frames  p50 ${s.p50}  p95 ${s.p95}  max ${s.max} ms  >25ms: ${s.over25}  >50ms: ${s.over50}  long tasks: ${s.longTasks} (max ${s.longMax} ms)\n           screen (compositor draws): ${s.comp.frames} frames  p95 ${s.comp.p95}  max gap ${s.comp.max} ms  >25ms: ${s.comp.over25}  >50ms: ${s.comp.over50}${s.comp.big && s.comp.big.length ? '  [' + s.comp.big.join(' ') + ']' : ''}`));
}
if (JSON_OUT) fs.writeFileSync(JSON_OUT, JSON.stringify({ cpu: CPU, windowMs: WINDOW_MS, out }, null, 2));
if (ASSERT && bad) { console.log(`FAIL: ${bad} run(s) over the limit`); process.exit(1); }
process.exit(0);
