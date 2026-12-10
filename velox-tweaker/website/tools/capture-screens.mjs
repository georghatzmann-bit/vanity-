// Captures the real VELOX 4 start screen for the website from the app's own UI (mock backend, Testmodus data:
// nothing on this PC is touched).
//
//   node velox-tweaker/website/tools/capture-screens.mjs            Start in every colour theme
//   node velox-tweaker/website/tools/capture-screens.mjs zitrus tag only the named themes
//
// It starts tests/ui/mock-server.mjs (the fake backend the UI tests use), opens the app at 1360x880 in Chromium
// (the global Playwright install; never run "playwright install"), applies each theme with the app's own
// theme.js and writes three WebP files per theme into website/assets/img/app/:
//   start-<theme>-1360.webp, -2040.webp (desktop) and -m.webp (phones, portrait crop).
// Zitrus is "Nacht", Tag is the light twin; the other six are the colour chips of the page. Toasts, the first-start
// "Dein Plan" card (and its folded bar) and the version label are hidden (the page must not show a number that changes with every release). A manifest goes to
// assets/data/screens.json. Needs ImageMagick ("convert") for the WebP encoding.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn, execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';

const here = path.dirname(fileURLToPath(import.meta.url));
const site = path.resolve(here, '..');
const app = path.resolve(site, '..');
const outDir = path.join(site, 'assets/img/app');
const W = 1360, H = 880, CROP_H = 720;   // the window is cut after the first row of game tiles
const NARROW_W = 620, NARROW_H = 1000, NARROW_CROP_H = 775;   // the phone picture: the app in a narrow window, 4:5

function loadPlaywright() {
  for (const t of [() => createRequire(import.meta.url)('playwright'), () => createRequire('/opt/node22/lib/node_modules/')('playwright')]) {
    try { return t(); } catch { /* next */ }
  }
  throw new Error('Playwright not found (expected the global install in /opt/node22/lib/node_modules).');
}

function startMock() {
  const child = spawn(process.execPath, [path.join(app, 'tests/ui/mock-server.mjs'), '--port', '0', '--speed', '20', '--quiet'], { stdio: ['ignore', 'pipe', 'pipe'] });
  let err = '';
  child.stderr.on('data', (d) => { err += d; });
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => { child.kill(); reject(new Error('mock server did not start\n' + err)); }, 30000);
    let buf = '';
    child.stdout.on('data', (d) => {
      buf += d;
      const m = buf.match(/VELOX_READY (http:\/\/127\.0\.0\.1:\d+\/\?t=[0-9a-f]+)/i);
      if (m) { clearTimeout(timer); resolve({ url: m[1], child }); }
    });
    child.on('exit', (c) => { clearTimeout(timer); reject(new Error('mock server exited ' + c + '\n' + err)); });
  });
}

// No toasts, tooltips, blinking carets or version label in a marketing shot.
const CLEAN_CSS = '#toasts{display:none!important} .plan,.plan-bar{display:none!important} .tip,[role="tooltip"]{display:none!important} *{caret-color:transparent!important} #brand-ver{visibility:hidden!important} .gt-art img{display:none!important} .gt-art .gc-fallback{opacity:1!important}';
// CSSOM, not a <style> tag: the app's CSP forbids inline styles.
const CLEAN_JS = (css) => { const sh = new CSSStyleSheet(); sh.replaceSync(css); document.adoptedStyleSheets = [...document.adoptedStyleSheets, sh]; };

// The page shows three crops of the same 2x screenshot (see index.html <picture>):
//   -1360 / -2040  the window cut after the first row of game tiles, for screens wider than 720 px (1x and 1.5x/2x)
//   -m             the same app in a narrow window (620 px wide: the real responsive layout), cropped to 4:5 - readable on a phone
function encode(png, pngNarrow, name) {
  const out = [];
  const run = (file, args) => { execFileSync('convert', [png, ...args, '-strip', '-quality', '72', '-define', 'webp:method=6', path.join(outDir, file)]); out.push('assets/img/app/' + file); };
  run(`${name}-1360.webp`, ['-crop', `${W * 2}x${CROP_H * 2}+0+0`, '+repage', '-resize', `${W}x`]);
  run(`${name}-2040.webp`, ['-crop', `${W * 2}x${CROP_H * 2}+0+0`, '+repage', '-resize', '2040x']);
  execFileSync('convert', [pngNarrow, '-crop', `${NARROW_W * 2}x${NARROW_CROP_H * 2}+0+0`, '+repage', '-strip', '-quality', '72', '-define', 'webp:method=6', path.join(outDir, `${name}-m.webp`)]);
  out.push(`assets/img/app/${name}-m.webp`);
  return out;
}

const only = process.argv.slice(2).filter((a) => !a.startsWith('--'));
fs.mkdirSync(outDir, { recursive: true });
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'velox-shots-'));
const { chromium } = loadPlaywright();
const mock = await startMock();
const browser = await chromium.launch();
const manifest = { shots: {} };
const done = [];
try {
  const ctx = await browser.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: 2, reducedMotion: 'reduce' });
  const page = await ctx.newPage();
  page.on('pageerror', (e) => console.warn('  page error:', e.message));
  await page.goto(mock.url);
  await page.waitForFunction(() => document.documentElement.classList.contains('ready'), null, { timeout: 60000 });
  await page.waitForFunction(() => { const s = document.getElementById('splash'); return !s || s.hidden; }, null, { timeout: 60000 });
  await page.waitForFunction(() => window.__velox && !window.__velox.busy && !window.__velox.settling, null, { timeout: 60000 }).catch(() => {});
  await page.waitForTimeout(1200);
  await page.evaluate(CLEAN_JS, CLEAN_CSS);
  // VELOX 4 has no Einfach/Profi switch: Start opens simple, "Erweitert" of the area stays off. Hide "Dein Plan" (the first-start roadmap card) for good.
  await page.evaluate(async () => { try { await (await import('/js/api.js')).api.roadmapSet('hide'); } catch { /* the CSS hides the card anyway */ } });
  await page.evaluate(() => { location.hash = '#/overview'; });
  await page.waitForSelector('.page[data-page="overview"]', { timeout: 15000 });
  await page.waitForTimeout(1500);
  const themes = await page.evaluate(async () => (await import('/js/theme.js')).THEMES.map((t) => ({ id: t.id, name: t.name })));
  for (const t of themes) {
    if (only.length && !only.includes(t.id)) continue;
    await page.evaluate(async (id) => { await (await import('/js/theme.js')).applyTheme(id); }, t.id);
    await page.waitForTimeout(900);
    await page.mouse.move(W - 4, H - 4);
    const png = path.join(tmp, t.id + '.png'), pngNarrow = path.join(tmp, t.id + '-narrow.png');
    await page.screenshot({ path: png });
    await page.setViewportSize({ width: NARROW_W, height: NARROW_H });
    await page.waitForTimeout(700);
    await page.mouse.move(NARROW_W - 4, NARROW_H - 4);
    await page.screenshot({ path: pngNarrow });
    await page.setViewportSize({ width: W, height: H });
    await page.waitForTimeout(500);
    const name = 'start-' + t.id;
    manifest.shots[name] = { page: 'overview', theme: t.id, alt: 'VELOX 4 – Startseite im Thema ' + t.name + ' (Testmodus, Beispieldaten)', files: encode(png, pngNarrow, name), width: W, height: CROP_H, captured: new Date().toISOString().slice(0, 10) };
    done.push(name);
  }
  await ctx.close();
} finally {
  await browser.close();
  mock.child.kill();
  fs.rmSync(tmp, { recursive: true, force: true });
}
const manifestFile = path.join(site, 'assets/data/screens.json');
let old = { shots: {} };
try { old = JSON.parse(fs.readFileSync(manifestFile, 'utf8')); } catch { /* new */ }
manifest.shots = only.length ? Object.assign(Object.fromEntries(Object.entries(old.shots).filter(([k]) => k.startsWith('start-'))), manifest.shots) : manifest.shots;
manifest.generated = new Date().toISOString();
manifest.app = fs.readFileSync(path.join(app, 'VERSION'), 'utf8').trim();
fs.mkdirSync(path.dirname(manifestFile), { recursive: true });
fs.writeFileSync(manifestFile, JSON.stringify(manifest, null, 2) + '\n');
console.log(`captured ${done.length}: ${done.join(', ')}`);
