// Captures real VELOX screenshots for the website from the app's own UI (mock backend, Testmodus data).
//
//   node velox-tweaker/website/tools/capture-screens.mjs            all shots
//   node velox-tweaker/website/tools/capture-screens.mjs lab doctor only the named shots
//   node velox-tweaker/website/tools/capture-screens.mjs --list     list the shots and exit
//
// It starts tests/ui/mock-server.mjs (the same fake backend the UI tests use: never touches the
// system), opens every page at 1360x880 in Chromium (the global Playwright install; never run
// "playwright install"), and writes two WebP files per shot into website/assets/img/app/:
//   <name>-1360.webp (the full window) and <name>-760.webp (phones, small frames).
// The theme shots (Farben-Kombis) are smaller: theme-<id>-760.webp only.
//
// Re-runnable: the app grows while VELOX 2.0 is built. A page that does not exist yet (no nav entry)
// is skipped with a note and the page keeps its previous image. A manifest with what was captured
// (and when) goes to assets/data/screens.json; the site test checks every <img> it points to exists.
// Needs ImageMagick ("convert") for the WebP encoding.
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
const W = 1360, H = 880;

function loadPlaywright() {
  for (const t of [() => createRequire(import.meta.url)('playwright'), () => createRequire('/opt/node22/lib/node_modules/')('playwright')]) {
    try { return t(); } catch { /* next */ }
  }
  throw new Error('Playwright not found (expected the global install in /opt/node22/lib/node_modules).');
}

// ---------------------------------------------------------------- the shots
// page: the app page id (#/<page>); prep(page): clicks inside the page before the shot.
const clickIf = async (page, sel) => { const el = await page.$(sel); if (el) { await el.click(); await page.waitForTimeout(700); return true; } return false; };
const SHOTS = [
  { name: 'overview', page: 'overview', alt: 'VELOX-Übersicht' },
  { name: 'tuner', page: 'tuner', alt: 'KI-Spiel-Tuner',
    prep: async (p) => { await clickIf(p, '[data-game], .tuner-game, .game-card'); } },
  { name: 'lab-bench', page: 'lab', alt: 'Gaming Lab: FPS-Benchmark', prep: async (p) => { await clickIf(p, '.lab-tab[data-tab="bench"]'); } },
  { name: 'lab-live', page: 'lab', alt: 'Gaming Lab: Live-Monitor', prep: async (p) => { await clickIf(p, '.lab-tab[data-tab="live"]'); await p.waitForTimeout(2500); } },
  { name: 'doctor', page: 'doctor', alt: 'PC-Doktor' },
  { name: 'presets', page: 'presets', alt: 'Pakete: Basis und Add-ons' },
  { name: 'cleanup', page: 'cleanup', alt: 'Reinigung' },
  { name: 'bios', page: 'bios', alt: 'BIOS-Optimierer' },
  { name: 'backups', page: 'backups', alt: 'Sicherungen' },
  { name: 'tweaks', page: 'tweaks', alt: 'Tweaks' },
  { name: 'games', page: 'games', alt: 'Spiele' },
  { name: 'advisor', page: 'advisor', alt: 'KI-Optimierer' },
  { name: 'assistant', page: 'assistant', alt: 'Frag VELOX' },
  { name: 'detweak', page: 'detweak', alt: 'Detweak' },
  { name: 'look', page: 'settings', alt: 'Einstellungen: Aussehen',
    prep: async (p) => { await p.evaluate(() => { const s = document.getElementById('set-look') || document.querySelector('[id^="set-look"], .set-section'); if (s) s.scrollIntoView({ block: 'start' }); }); await p.waitForTimeout(500); } },
];

// Multi-step flows (the page is driven like a player would, with the mock backend running fast).
// Each flow lists the shots it produces; a flow whose page is missing is skipped like a shot.
const idle = (page, ms = 90000) => page.waitForFunction(() => window.__velox && !window.__velox.busy, null, { timeout: ms }).catch(() => {});
const FLOWS = [
  { page: 'tuner', shots: { 'tuner-research': 'KI-Spiel-Tuner: die KI recherchiert', 'tuner-plan': 'KI-Spiel-Tuner: geprüfter Plan mit Quellen' },
    run: async (page, shoot, want) => {
      await page.waitForSelector('[data-testid="tuner-game-gta5"]', { timeout: 60000 });
      await page.click('[data-testid="tuner-game-gta5"]');
      await page.click('[data-testid="tuner-goal-fps"]');
      await page.click('[data-testid="tuner-start"]');
      await page.waitForSelector('[data-testid="tuner-research"]', { timeout: 60000 });
      await page.click('.tn-provider .seg-btn[data-value="claude-code"]').catch(() => {});
      await page.click('[data-testid="tuner-research"]');
      await page.waitForSelector('[data-testid="tuner-live"]', { timeout: 10000 });
      await page.waitForTimeout(1100);
      if (want('tuner-research')) await shoot('tuner-research');
      await page.waitForSelector('[data-testid="tuner-plan"]', { timeout: 90000 });
      await page.waitForTimeout(600);
      if (want('tuner-plan')) await shoot('tuner-plan');
      // The result page ("Vorher/Nachher") is deliberately not captured: its headline is an example
      // percentage from the test mode, and the website makes no performance promises.
    } },
  { page: 'lab', shots: { 'lab-result': 'Gaming Lab: FPS-Messung mit Frame-Zeit-Diagramm' },
    run: async (page, shoot) => {
      await page.waitForSelector('.page-lab .lab-tool');
      if (await page.$('[data-testid="lab-tool-install"]')) { await page.click('[data-testid="lab-tool-install"]'); await page.waitForTimeout(200); await idle(page); }
      await page.waitForFunction(() => /PresentMon 2\.6\.1/.test(document.querySelector('.lab-tool').textContent) && !document.querySelector('[data-testid="lab-tool-install"]'), null, { timeout: 30000 });
      await page.waitForTimeout(1200);   // the page re-renders once after the tool is ready
      await page.fill('.lab-bench-setup input.mono', 'GTA5.exe');
      await page.click('.lab-bench-setup .seg-btn[data-value="0"]');
      await page.click('.lab-bench-setup .seg-btn[data-value="30"]');
      for (const label of ['Vorher', 'Nachher']) {
        await page.waitForTimeout(1800);
        await page.fill('.lab-bench-setup input[maxlength="40"]', label);
        await page.click('[data-testid="lab-bench-start"]'); await page.waitForTimeout(200); await idle(page);
        await page.waitForFunction((l) => { const e = document.querySelector('.lab-result-title'); return !!e && e.textContent.startsWith(l); }, label, { timeout: 40000 }).catch(async (e) => { if (process.env.DBG_SHOT) await page.screenshot({ path: process.env.DBG_SHOT }); throw new Error('lab title "' + label + '" never showed; titles: ' + JSON.stringify(await page.$$eval('.lab-result-title', (els) => els.map((x) => x.textContent))) + ' state=' + JSON.stringify(await page.evaluate(() => ({ v: typeof window.__velox, url: location.href, hash: location.hash, pages: [...document.querySelectorAll('.page')].map((x) => x.dataset.page), txt: document.body.innerText.slice(0, 200) })))); });
      }
      await page.evaluate(() => { const r = document.querySelector('.lab-result'); if (r) r.scrollIntoView({ block: 'start' }); });
      await page.waitForTimeout(1800);
      await shoot('lab-result');
    } },
];
// The colour themes shown in the "Farben-Kombis" chapter (ids of brand/themes.css).
const THEME_PAGE = 'overview';

// ---------------------------------------------------------------- mock backend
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

async function ready(page) {
  await page.waitForFunction(() => document.documentElement.classList.contains('ready'), null, { timeout: 60000 });
  await page.waitForFunction(() => { const s = document.getElementById('splash'); return !s || s.hidden; }, null, { timeout: 60000 });
  await page.waitForFunction(() => window.__velox && !window.__velox.busy && !window.__velox.settling, null, { timeout: 60000 }).catch(() => {});
  await page.waitForTimeout(400);
}
// No toasts, tooltips or blinking carets in a marketing shot.
const CLEAN_CSS = '#toasts{display:none!important} .tip,[role="tooltip"]{display:none!important} *{caret-color:transparent!important}';

// CSSOM, not a <style> tag: the app's CSP forbids inline styles.
const CLEAN_JS = (css) => { const sh = new CSSStyleSheet(); sh.replaceSync(css); document.adoptedStyleSheets = [...document.adoptedStyleSheets, sh]; };

function encode(png, name, widths) {
  const out = [];
  for (const w of widths) {
    const file = path.join(outDir, `${name}-${w}.webp`);
    const args = [png, '-strip'];
    if (w !== W) args.push('-resize', `${w}x`);
    args.push('-quality', w === W ? '74' : '72', '-define', 'webp:method=6', file);
    execFileSync('convert', args);
    out.push(path.relative(site, file).split(path.sep).join('/'));
  }
  return out;
}

// ---------------------------------------------------------------- main
const argv = process.argv.slice(2);
if (argv.includes('--list')) { for (const s of SHOTS) console.log(s.name.padEnd(12), '#/' + s.page);
  for (const f of FLOWS) for (const n of Object.keys(f.shots)) console.log(n.padEnd(12), '#/' + f.page + ' (flow)'); console.log('theme-<id>    #/' + THEME_PAGE + ' in every colour theme'); process.exit(0); }
const only = argv.filter((a) => !a.startsWith('--'));
const want = (n) => !only.length || only.includes(n) || (n.startsWith('theme-') && only.includes('themes'));

fs.mkdirSync(outDir, { recursive: true });
const manifestFile = path.join(site, 'assets/data/screens.json');
const manifest = fs.existsSync(manifestFile) ? JSON.parse(fs.readFileSync(manifestFile, 'utf8')) : { shots: {} };
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'velox-shots-'));
const { chromium } = loadPlaywright();
const mock = await startMock();
const browser = await chromium.launch();
const done = [], skipped = [];
try {
  const ctx = await browser.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: 1, reducedMotion: 'reduce' });
  const page = await ctx.newPage();
  page.on('pageerror', (e) => console.warn('  page error:', e.message));
  await page.goto(mock.url);
  await ready(page);
  await page.evaluate(CLEAN_JS, CLEAN_CSS);
  const has = async (id) => !!(await page.$(`#nav .nav-item[data-page="${id}"]`));
  async function go(id) {
    await page.evaluate((i) => { location.hash = '#/' + i; }, id);
    await page.waitForSelector(`.page[data-page="${id}"]`, { timeout: 15000 });
    await page.waitForTimeout(900);
    await page.waitForFunction(() => window.__velox && !window.__velox.busy && !window.__velox.settling, null, { timeout: 30000 }).catch(() => {});
    await page.waitForTimeout(400);
  }

  for (const s of SHOTS) {
    if (!want(s.name)) continue;
    if (!(await has(s.page))) { skipped.push(`${s.name} (page "${s.page}" not in the app yet)`); continue; }
    try {
      await go(s.page);
      if (s.prep) await s.prep(page);
      await page.mouse.move(W - 4, H - 4);
      const png = path.join(tmp, s.name + '.png');
      await page.screenshot({ path: png });
      const files = encode(png, s.name, [W, 760]);
      manifest.shots[s.name] = { page: s.page, alt: s.alt, files, width: W, height: H, captured: new Date().toISOString().slice(0, 10) };
      done.push(s.name);
    } catch (e) {
      skipped.push(`${s.name} (${e.message.split('\n')[0]})`);
    }
  }


  // flows (own page load each, so a failed flow cannot poison the next one)
  for (const f of FLOWS) {
    const names = Object.keys(f.shots).filter(want);
    if (!names.length) continue;
    if (!(await has(f.page))) { skipped.push(`${names.join(', ')} (page "${f.page}" not in the app yet)`); continue; }
    try {
      await page.goto(mock.url); await ready(page);
      await page.evaluate(CLEAN_JS, CLEAN_CSS);
      await go(f.page);
      const shoot = async (name) => {
        await page.mouse.move(W - 4, H - 4);
        const png = path.join(tmp, name + '.png');
        await page.screenshot({ path: png });
        const files = encode(png, name, [W, 760]);
        manifest.shots[name] = { page: f.page, alt: f.shots[name], files, width: W, height: H, captured: new Date().toISOString().slice(0, 10) };
        done.push(name);
      };
      await f.run(page, shoot, want);
    } catch (e) { skipped.push(`${names.join(', ')} (${e.message.split('\n').slice(0, 4).join(' ')})`); }
  }
  await page.goto(mock.url); await ready(page);
  await page.evaluate(CLEAN_JS, CLEAN_CSS);

  // colour themes: the same page in every curated theme (only if the app has themes)
  const themeIds = await page.evaluate(async () => {
    try { const m = await import('/js/theme.js'); return (m.THEMES || []).map((t) => ({ id: t.id, name: t.name, desc: t.desc })); } catch { return []; }
  });
  if (themeIds.length && only.every((o) => o === 'themes' || o.startsWith('theme-')) ) {
    await go(THEME_PAGE);
    for (const t of themeIds) {
      const name = 'theme-' + t.id;
      if (!want(name)) continue;
      await page.evaluate(async (id) => { const m = await import('/js/theme.js'); await m.applyTheme(id); }, t.id);
      await page.waitForTimeout(700);
      const png = path.join(tmp, name + '.png');
      await page.screenshot({ path: png });
      const files = encode(png, name, [760]);
      manifest.shots[name] = { page: THEME_PAGE, theme: t.id, alt: `VELOX im Farbthema ${t.name}`, name: t.name, desc: t.desc, files, width: 760, height: Math.round(H * 760 / W), captured: new Date().toISOString().slice(0, 10) };
      done.push(name);
    }
    await page.evaluate(async () => { const m = await import('/js/theme.js'); await m.applyTheme('signal'); });
  } else if (!themeIds.length) skipped.push('theme-* (the app has no colour themes yet)');
  await ctx.close();
} finally {
  await browser.close();
  mock.child.kill();
  fs.rmSync(tmp, { recursive: true, force: true });
}
manifest.generated = new Date().toISOString();
manifest.app = fs.readFileSync(path.join(app, 'VERSION'), 'utf8').trim();
fs.mkdirSync(path.dirname(manifestFile), { recursive: true });
fs.writeFileSync(manifestFile, JSON.stringify(manifest, null, 2) + '\n');
console.log(`captured ${done.length}: ${done.join(', ')}`);
if (skipped.length) console.log(`skipped ${skipped.length}:\n  - ${skipped.join('\n  - ')}`);
console.log('manifest: ' + path.relative(process.cwd(), manifestFile));
