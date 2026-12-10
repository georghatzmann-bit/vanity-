// Browser checks for the VELOX 3 kit (brand/intro.js, ticks.js, fonts, themes). Dev only; needs Playwright + Chromium.
//   PLAYWRIGHT=/opt/node22/lib/node_modules/playwright/index.mjs node brand/tools/verify.mjs
// Serves brand/ on a free local port and checks: the host page's own variables stay untouched, CSP is clean, the fonts load
// from the kit, no canvas / worker, the pieces animate and settle at 1800 ms, skip (Esc), mute (M, remembered), the keyboard
// is released after done(), still / reduced / short variants, status + progress, the installer slot and finale, the progress
// line, every theme's data (generator checks, copies identical), and real-time frame timing (no frame over 25 ms).
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';
const brand = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const pw = process.env.PLAYWRIGHT || (fs.existsSync('/opt/node22/lib/node_modules/playwright/index.mjs') ? '/opt/node22/lib/node_modules/playwright/index.mjs' : 'playwright');
const { chromium } = await import(pw.startsWith('/') ? pathToFileURL(pw).href : pw);
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.woff2': 'font/woff2', '.txt': 'text/plain' };
const HOST = `<!doctype html><html lang="de"><head><meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self'; style-src 'self'; font-src 'self'; img-src 'self' data:">
<link rel="stylesheet" href="host.css"></head><body><div id="stage"></div><script type="module" src="host.js"></script></body></html>`;
const HOST_CSS = ':root{--bg:#123456;--accent:#7C5CFF;--err:#FF4D6D;--shadow:0 0 1px red;--brand:#ABCDEF}html,body{margin:0;height:100%}#stage{width:880px;height:560px}';
const HOST_JS = `import { VeloxIntro } from './intro.js'; import { VeloxTicks } from './ticks.js';
const q = new URLSearchParams(location.search);
const cs = () => { const s = getComputedStyle(document.documentElement); return ['--bg','--accent','--err','--shadow','--brand'].map((n) => s.getPropertyValue(n).trim()).join('|'); };
window.__before = cs();
window.__VeloxTicks = VeloxTicks;
window.__intro = VeloxIntro.mount(document.getElementById('stage'), { variant: q.get('v') || 'long', sound: q.get('sound') !== '0', muted: q.get('muted') === '1' ? true : undefined, place: q.get('p') || 'hero', loader: q.get('loader') !== '0', reducedMotion: q.get('rm') === '1' ? true : 'auto', labels: 'Version 3.0.0', handedOver: q.get('h') === '1' });
window.__intro.ready.then(() => { window.__after = cs(); });`;
const server = http.createServer((req, res) => {
  const u = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  const virt = { '/host.html': [HOST, 'text/html'], '/host.css': [HOST_CSS, 'text/css'], '/host.js': [HOST_JS, 'text/javascript'] }[u];
  if (virt) { res.writeHead(200, { 'Content-Type': virt[1], 'Cache-Control': 'no-store' }); res.end(virt[0]); return; }
  const f = path.join(brand, path.normalize(u).replace(/^([/\\])+/, ''));
  if (!f.startsWith(brand) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { 'Content-Type': TYPES[path.extname(f)] || 'application/octet-stream', 'Cache-Control': 'no-store' });
  fs.createReadStream(f).pipe(res);
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const origin = `http://127.0.0.1:${server.address().port}`;
const results = [];
const ok = (name, cond, info = '') => results.push(`${cond ? 'PASS' : 'FAIL'}  ${name}${info ? '  (' + info + ')' : ''}`);

const browser = await chromium.launch({ args: ['--autoplay-policy=no-user-gesture-required'] });
async function open(q, o = {}) {
  const ctx = await browser.newContext({ viewport: { width: 880, height: 560 }, reducedMotion: o.reduced ? 'reduce' : 'no-preference' });
  const p = await ctx.newPage();
  p.errors = [];
  p.on('pageerror', (e) => p.errors.push(e.message));
  p.on('console', (m) => { if (m.type() === 'error') p.errors.push(m.text()); });
  await p.addInitScript(() => { window.__csp = []; document.addEventListener('securitypolicyviolation', (e) => window.__csp.push(e.violatedDirective)); window.__fr = []; const loop = (t) => { window.__fr.push(t); if (window.__fr.length < 400) requestAnimationFrame(loop); }; requestAnimationFrame(loop); });
  await p.goto(`${origin}/host.html?${q}`);
  await p.waitForFunction(() => window.__intro && window.__intro.startedAt !== null, null, { timeout: 8000 });
  p.ctx = ctx;
  return p;
}

// ---- 1. the long intro
{
  const p = await open('sound=0');
  const t = await p.evaluate(() => ({ tl: window.__intro.timeline(), thread: window.__intro.thread, canvases: document.querySelectorAll('canvas').length, anims: document.getAnimations().length, hostVars: window.__before === window.__after }));
  ok('long intro: 1800 ms timeline', t.tl.name === 'long' && t.tl.settled === 1800 && t.tl.calm === 1800);
  ok('no line anywhere in the intro; the light elements exist (glow, light edge)', await p.evaluate(() => !document.querySelector('.vx-dash, .vx-hair, .vx-track, .vx-seg') && !!document.querySelector('.vx-glow') && document.querySelectorAll('.vx-sheen-band').length === 2));
  ok('no canvas, no worker; Web Animations run', t.canvases === 0 && t.thread === 'compositor' && t.anims >= 9 && p.workers().length === 0, `${t.anims} animations`);
  ok('the host page keeps its own variables', t.hostVars);
  ok('fonts come from the kit', await p.evaluate(async () => { await document.fonts.ready; return document.fonts.check('600 13px "Hanken Grotesk"', 'VELOX') && document.fonts.check('700 20px "Bricolage Grotesque"', 'VELOX') && getComputedStyle(document.querySelector('.vx-label')).fontFamily.includes('Hanken Grotesk'); }));
  await p.waitForFunction(() => document.querySelector('.vx.vx--settled'), null, { timeout: 4000 });
  ok('settles', true);
  ok('CSP clean (default-src none; script/style/font self)', !(await p.evaluate(() => window.__csp)).length && !p.errors.length, p.errors.join(' | '));
  // frame times of the whole run
  const fr = await p.evaluate(() => window.__fr);
  const d = fr.slice(1).map((x, i) => x - fr[i]).slice(0, 110);
  ok('main-thread frames during the intro: none over 25 ms', Math.max(...d) <= 25, `max ${Math.max(...d).toFixed(1)} ms over ${d.length} frames`);
  await p.ctx.close();
}
// ---- 2. skip, mute, keys, done
{
  const p = await open('sound=1');
  ok('keys active while it runs', await p.evaluate(() => window.__intro.keysActive));
  await p.keyboard.press('m');
  ok('M mutes (remembered)', await p.evaluate(() => window.__intro.muted === true && localStorage.getItem('velox.sound') === 'off'));
  await p.keyboard.press('Escape');
  ok('Esc skips to the settled pose', await p.waitForFunction(() => document.querySelector('.vx.vx--settled'), null, { timeout: 1500 }).then(() => true, () => false));
  await p.evaluate(() => window.__intro.status('Dienst wird gestartet')); await p.evaluate(() => window.__intro.progress(0.4));
  ok('progress is text: the readout says 40 %, there is no line anywhere', await p.evaluate(() => document.querySelector('.vx-pct').textContent === '40 %' && !document.querySelector('.vx-seg, .vx-track, .vx-hair, .vx-dash')));
  await p.evaluate(() => window.__intro.done());
  ok('done(): the keyboard is released', await p.evaluate(() => !window.__intro.keysActive && document.querySelector('.vx.vx--done') !== null));
  await p.evaluate(() => window.__intro.destroy());
  ok('destroy() removes everything', await p.evaluate(() => !document.querySelector('.vx') && !document.getElementById('stage').classList.contains('vx-host')));
  await p.ctx.close();
}
// ---- 3. still, short, reduced, handed over
{
  let p = await open('v=still&sound=1');
  ok('still: end pose at once, no controls, no keys', await p.evaluate(() => document.querySelector('.vx.vx--settled') && document.getAnimations().filter((a) => !(a instanceof CSSAnimation)).length === 0 && document.querySelector('.vx-skip').hidden && !window.__intro.keysActive));
  await p.ctx.close();
  p = await open('v=short&sound=0');
  ok('short: settles at 700 ms', await p.evaluate(() => window.__intro.timeline().settled === 700));
  await p.ctx.close();
  p = await open('sound=0', { reduced: true });
  ok('reduced motion: the 240 ms fade', await p.evaluate(() => window.__intro.timeline().name === 'reduced' && window.__intro.timeline().settled === 240));
  await p.ctx.close();
  p = await open('v=still&h=1&sound=0');
  await p.waitForTimeout(300);
  ok('handed-over pose: done at once, loader and bar hidden', await p.evaluate(() => { const r = document.querySelector('.vx'); return r.classList.contains('vx--done') && getComputedStyle(document.querySelector('.vx-bar')).opacity === '0'; }));
  await p.ctx.close();
}
// ---- 4. the installer layout: header place, slot, finale, progress line
{
  const p = await open('p=header&loader=0&sound=0');
  await p.evaluate(() => { const s = window.__intro.slot; const d = document.createElement('div'); d.id = 'bar'; s.appendChild(d); window.__bar = window.__VeloxTicks.mount(d, { status: 'Dateien werden kopiert' }); window.__bar.set(0.5); });
  await p.waitForFunction(() => document.querySelector('.vx.vx--settled'), null, { timeout: 3000 });
  ok('slot arrives after the settle; the keyboard is released (installer)', await p.evaluate(async () => { await new Promise((r) => setTimeout(r, 500)); return getComputedStyle(document.querySelector('.vx-slot')).opacity === '1' && !window.__intro.keysActive; }));
  ok('progress readout: 50 %, aria-valuenow follows, no line, no canvas', await p.evaluate(() => document.querySelector('.vx-ticks-pct').textContent === '50 %' && document.querySelector('.vx-ticks').getAttribute('aria-valuenow') === '50' && !document.querySelector('.vx-ticks-line, .vx-ticks-fill, .vx-ticks canvas')));
  const fin = await p.evaluate(async () => { const t0 = performance.now(); await window.__intro.celebrate(); return performance.now() - t0; });
  ok('celebrate(): the finale takes ~0.9 s', fin > 500 && fin < 1300, Math.round(fin) + ' ms');
  await p.ctx.close();
}
// ---- 5. themes + copies
{
  let good = true, info = '';
  try { execFileSync(process.execPath, [path.join(brand, 'src/build-themes.mjs'), '--check'], { stdio: 'pipe' }); } catch (e) { good = false; info = String(e.stdout || e.message).slice(0, 200); }
  ok('themes.css is generated from the table and every theme passes its contrast checks', good, info);
  good = true;
  try { execFileSync(process.execPath, [path.join(brand, 'tools/check-copies.mjs')], { stdio: 'pipe' }); } catch (e) { good = false; info = String(e.stdout || e.message).slice(0, 200); }
  ok('every brand/ copy is identical to brand/', good, info);
}
await browser.close(); server.close();
console.log(results.join('\n'));
const failed = results.filter((r) => r.startsWith('FAIL')).length;
console.log(failed ? `\n${failed} FAILED` : `\nall ${results.length} checks passed`);
process.exit(failed ? 1 : 0);
