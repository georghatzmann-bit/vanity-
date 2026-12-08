// VELOX website tests (Playwright + Chromium, no install needed - uses the global module).
//   node website/tests/site-test.mjs            all checks + screenshots in website/tests/screenshots/
//   node website/tests/site-test.mjs --no-shots checks only
// Serves website/ like GitHub Pages does (under /vanity-/, 404.html for unknown paths).
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import zlib from 'node:zlib';
import { execFileSync } from 'node:child_process';
import { loadPlaywright, startServer, site, app, here, BASE, SAMPLE_FRAGMENT } from './lib.mjs';

const SHOTS = !process.argv.includes('--no-shots');
const shotDir = path.join(here, 'screenshots');
if (SHOTS) { fs.rmSync(shotDir, { recursive: true, force: true }); fs.mkdirSync(shotDir, { recursive: true }); }

let pass = 0, fail = 0;
const failures = [];
function check(name, ok, info = '') {
  if (ok) { pass++; console.log('  ok    ' + name); }
  else { fail++; failures.push(name + (info ? ' - ' + info : '')); console.log('  FAIL  ' + name + (info ? ' - ' + info : '')); }
}
const read = (p) => fs.readFileSync(p, 'utf8');
const sha = (p) => crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex');

// ------------------------------------------------------------------ static checks (no browser)
console.log('\nStatic checks');
const PAGES = ['index.html', 'bios.html', 'impressum.html', 'datenschutz.html', '404.html'];
for (const p of PAGES) {
  const html = read(path.join(site, p));
  check(`${p}: CSP meta present`, /http-equiv="Content-Security-Policy"/.test(html));
  check(`${p}: no inline <script> code`, !/<script(?![^>]*\bsrc=)[^>]*>\s*\S/.test(html));
  check(`${p}: no style attributes or <style> blocks`, !/\sstyle="/.test(html) && !/<style[\s>]/.test(html));
  check(`${p}: no inline event handlers`, !/\son[a-z]+="/.test(html));
  check(`${p}: no external stylesheet/script/font hosts`, !/<(link(?![^>]*rel="canonical")|script)[^>]+(href|src)="https?:\/\//.test(html));
  check(`${p}: lang="de" and viewport`, /<html lang="de"/.test(html) && /name="viewport"/.test(html));
}

// brand copies are byte-identical to velox-tweaker/brand
const brandFiles = fs.readdirSync(path.join(site, 'brand'));
const brandDiff = brandFiles.filter((f) => sha(path.join(site, 'brand', f)) !== sha(path.join(app, 'brand', f)));
check(`brand/ copies identical to velox-tweaker/brand (${brandFiles.length} files)`, brandDiff.length === 0, brandDiff.join(', '));
for (const f of ['intro.js', 'light-worker.js', 'sound.js', 'glyphs.js', 'intro.css', 'tokens.css']) check(`brand runtime file present: ${f}`, brandFiles.includes(f));

// BIOS texts are a copy of data/bios/recommendations.json
const recSrc = path.join(app, 'data/bios/recommendations.json'), recDst = path.join(site, 'assets/data/bios/recommendations.json');
check('assets/data/bios/recommendations.json is a copy of data/bios/recommendations.json',
  fs.existsSync(recSrc) && fs.existsSync(recDst) && sha(recSrc) === sha(recDst), 'copy it again: cp data/bios/recommendations.json website/assets/data/bios/');

// version, download link: config.js = VERSION file = HTML fallbacks
const cfgSrc = read(path.join(site, 'assets/js/config.js'));
const cfgVersion = (cfgSrc.match(/version:\s*'([^']+)'/) || [])[1];
const cfgDownload = (cfgSrc.match(/download:\s*'([^']+)'/) || [])[1];
const appVersion = read(path.join(app, 'VERSION')).trim();
check(`config.js version (${cfgVersion}) = velox-tweaker/VERSION (${appVersion})`, cfgVersion === appVersion);
const index = read(path.join(site, 'index.html'));
const fallbackVersions = [...index.matchAll(/data-velox="version">([^<]+)</g)].map((m) => m[1]);
check('index.html version fallbacks match config.js', fallbackVersions.length > 0 && fallbackVersions.every((v) => v === cfgVersion), fallbackVersions.join(','));
const fallbackLinks = [...index.matchAll(/href="([^"]+)" data-velox="download"/g)].map((m) => m[1]);
check('index.html download links match config.js', fallbackLinks.length >= 3 && fallbackLinks.every((h) => h === cfgDownload), fallbackLinks.length + ' links');
check('download link points at dist/VeloxSetup.exe of this repo', /github\.com\/georghatzmann-bit\/vanity-\/raw\/.+\/velox-tweaker\/dist\/VeloxSetup\.exe$/.test(cfgDownload || ''));
const changelogTop = (index.match(/class="release latest[^"]*">\s*<div class="release-meta"><span class="ver">([^<]+)</) || [])[1];
check(`changelog's newest entry (${changelogTop}) = current version`, changelogTop === cfgVersion);

// the numbers on the page come from data/
const tweaks = []; for (const f of fs.readdirSync(path.join(app, 'data/tweaks'))) { const j = JSON.parse(read(path.join(app, 'data/tweaks', f))); tweaks.push(...(Array.isArray(j) ? j : j.tweaks || [])); }
const risk = (r) => tweaks.filter((t) => t.risk === r).length;
const presets = JSON.parse(read(path.join(app, 'data/presets.json'))); const presetList = Array.isArray(presets) ? presets : presets.presets;
const dt = JSON.parse(read(path.join(app, 'data/detweak.json'))); const detweak = Object.values(dt).filter(Array.isArray).reduce((a, b) => a + b.length, 0);
const cats = JSON.parse(read(path.join(app, 'data/categories.json'))).categories.length;
const catalogFile = (f) => { const j = JSON.parse(read(path.join(app, 'data/tweaks', f))); return (Array.isArray(j) ? j : j.tweaks).length; };
const truth = { tweaks: tweaks.length, presets: presetList.length, detweak, safe: risk('safe'), moderate: risk('moderate'), risky: risk('risky'), cleanup: catalogFile('cleanup.json'), repair: catalogFile('repair.json') };
for (const [key, val] of Object.entries(truth)) {
  const shown = [...index.matchAll(new RegExp(`data-count="${key}">(\\d+)<`, 'g'))].map((m) => +m[1]);
  check(`number "${key}" on the page = data/ (${val})`, shown.length > 0 && shown.every((n) => n === val), 'page shows ' + shown.join(','));
}
check(`"16 Kategorien" = data/categories.json (${cats})`, index.includes(cats + ' Kategorien'));
const css = read(path.join(site, 'assets/css/site.css'));
check('risk bar shares in site.css = data/', css.includes(`.s { flex: ${truth.safe} `) && css.includes(`.m { flex: ${truth.moderate} `) && css.includes(`.r { flex: ${truth.risky} `));
check('every preset name appears on the page', presetList.every((p) => index.includes(p.name.replace(/&/g, '&amp;'))), presetList.map((p) => p.name).join(', '));

// no made-up social proof
const lower = index.toLowerCase();
check('no testimonials, ratings, follower counts or prices', !/(bewertung|sterne|★|follower|kunden sagen|testimonial|€\s*\d|\d+[,.]\d\d\s*€|trustpilot|paypal)/.test(lower));
check('no FPS promises (no "+NN% FPS" or "NN FPS mehr")', !/\+\s*\d+\s*%?\s*fps|\d+\s*fps\s*mehr/i.test(index));

// image weight (the film uses ~40 real app screenshots, all lazy-loaded; only the hero poster is on the critical path)
const walk = (d) => fs.readdirSync(d, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? walk(path.join(d, e.name)) : [path.join(d, e.name)]));
const imgFiles = walk(path.join(site, 'assets/img'));
const imgBytes = imgFiles.reduce((a, f) => a + fs.statSync(f).size, 0);
check(`images stay small (${Math.round(imgBytes / 1024)} KB in assets/img, budget 2200 KB)`, imgBytes < 2200 * 1024);
const bigImg = imgFiles.filter((f) => fs.statSync(f).size > 150 * 1024);
check('no single image over 150 KB', bigImg.length === 0, bigImg.map((f) => path.basename(f)).join(', '));
for (const f of ['hero-1440.webp', 'hero-720.webp']) check(`LCP poster ${f} is webp and under 60 KB`, fs.existsSync(path.join(site, 'assets/img', f)) && fs.statSync(path.join(site, 'assets/img', f)).size < 60 * 1024);

// ---- the film: stats, accents, vendored three.js, script budget
check('stats.json and accents.css are generated from data/ and brand/themes.css (tools/build-stats.mjs --check)', (() => { try { execFileSync(process.execPath, [path.join(site, 'tools/build-stats.mjs'), '--check'], { stdio: 'pipe' }); return true; } catch (e) { return false; } })());
const stats = JSON.parse(read(path.join(site, 'assets/data/stats.json')));
check('stats.json numbers = data/ (tweaks, games, themes)', stats.catalog.tweaks === truth.tweaks && stats.tuner.games === fs.readdirSync(path.join(app, 'data/tuner/games')).length && stats.themes.length === 7);
for (const [key, val] of [['games', stats.tuner.games], ['themes', stats.themes.length]]) {
  const shown = [...index.matchAll(new RegExp(`data-count="${key}">(\\d+)<`, 'g'))].map((m) => +m[1]);
  check(`number "${key}" on the page = stats.json (${val})`, shown.length > 0 && shown.every((n) => n === val), shown.join(','));
}
check('every colour theme of the app has an accent block in accents.css', stats.themes.every((t) => read(path.join(site, 'assets/css/accents.css')).includes(`html[data-accent="${t.id}"]`)));
const three = path.join(site, 'assets/vendor/three');
check('three.js is vendored with its MIT license, pinned version, no CDN', fs.existsSync(path.join(three, 'three.module.min.js')) && /MIT License/.test(read(path.join(three, 'LICENSE'))) && /\/\/ *three\.js r170|Copyright 2010-2024 Three\.js Authors/.test(read(path.join(three, 'three.module.min.js')).slice(0, 300)));
const ownJs = walk(path.join(site, 'assets/js')).filter((f) => f.endsWith('.js'));
const gz = ownJs.reduce((a, f) => a + zlib.gzipSync(fs.readFileSync(f)).length, 0);
check(`own JavaScript is small (${Math.round(gz / 1024)} KB gzipped, budget 250 KB, three.js excluded)`, gz < 250 * 1024);
check('no <script> or import from a CDN or any http(s) URL', !ownJs.some((f) => /import\s[^;]*from\s*['"]https?:|import\(\s*['"]https?:/.test(read(f))) && !/<script[^>]+src="https?:/.test(index));
check('film.css has a reduced-motion path and every chapter has a no-JS fallback (sections have real text)', /prefers-reduced-motion/.test(read(path.join(site, 'assets/css/film.css'))) && (index.match(/data-film/g) || []).length >= 11);
check('film headings use real <h2> text (no image text)', (index.match(/<h2 class="cut"/g) || []).length === 9);

// ------------------------------------------------------------------ browser checks
const { chromium } = loadPlaywright();
const server = await startServer();
const browser = await chromium.launch();

function watch(page, bucket) {
  page.on('console', (m) => {
    if (m.type() !== 'error' && m.type() !== 'warning') return;
    if (/GPU stall|GL_CLOSE_PATH_NV/.test(m.text())) return;   // software-GL driver chatter, not a page problem
    if (/status of 404/.test(m.text()) && /does-not-exist|gibt\/es\/nicht/.test((m.location() || {}).url || '')) return;   // the 404 page itself
    bucket.push(`${m.type()}: ${m.text()}`);
  });
  page.on('pageerror', (e) => bucket.push('pageerror: ' + e.message));
  page.on('requestfailed', (r) => { if (!/favicon/.test(r.url())) bucket.push('requestfailed: ' + r.url() + ' ' + (r.failure() || {}).errorText); });
  page.on('response', (r) => { if (r.status() >= 400 && !r.url().endsWith('/does-not-exist')) bucket.push('HTTP ' + r.status() + ' ' + r.url()); });
}
async function newPage({ width, height, theme = 'dark', reduced = false, dpr = 1 }) {
  const ctx = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: dpr, reducedMotion: reduced ? 'reduce' : 'no-preference' });
  await ctx.addInitScript((t) => { try { if (!sessionStorage.getItem('__t')) { localStorage.setItem('velox.site.theme', t); sessionStorage.setItem('__t', '1'); } } catch (e) { /* ignore */ } }, theme);
  const page = await ctx.newPage();
  const errors = [];
  watch(page, errors);
  return { ctx, page, errors };
}
async function settle(page) {
  // scroll through once (instant) so lazy images load and reveals fire, then back to top
  await page.evaluate(async () => {
    for (let y = 0; y < document.documentElement.scrollHeight; y += 500) { window.scrollTo({ top: y, behavior: 'instant' }); await new Promise((r) => setTimeout(r, 30)); }
    window.scrollTo({ top: 0, behavior: 'instant' });
  });
  await page.waitForTimeout(800);
}

// ---- every page x 2 viewports x 2 themes: no console errors, no horizontal scroll, screenshots
console.log('\nPages (1440x900 and 390x844, dark and light)');
const VIEWS = [{ width: 1440, height: 900, tag: '1440' }, { width: 390, height: 844, tag: '390' }];
const PAGE_URLS = [
  ['index', 'index.html'], ['bios', 'bios.html#' + SAMPLE_FRAGMENT], ['bios-empty', 'bios.html'],
  ['impressum', 'impressum.html'], ['datenschutz', 'datenschutz.html'], ['404', 'does-not-exist'],
];
for (const [name, url] of PAGE_URLS) for (const v of VIEWS) for (const theme of ['dark', 'light']) {
  const { ctx, page, errors } = await newPage({ ...v, theme });
  await page.goto(server.url + url, { waitUntil: 'load' });
  if (name === 'index') await page.waitForTimeout(3600);     // the long intro settles at 3.0 s
  if (name.startsWith('bios')) await page.waitForSelector(name === 'bios' ? '#bios-app:not([hidden])' : '#bios-empty:not([hidden])');
  await settle(page);
  const sw = await page.evaluate(() => document.documentElement.scrollWidth);
  const label = `${name} ${v.tag} ${theme}`;
  check(`${label}: no console errors`, errors.length === 0, errors.slice(0, 4).join(' | '));
  check(`${label}: no horizontal scroll (${sw} <= ${v.width})`, sw <= v.width);
  check(`${label}: theme applied`, (await page.getAttribute('html', 'data-theme')) === theme);
  if (SHOTS) {
    await page.screenshot({ path: path.join(shotDir, `${name}-${v.tag}-${theme}.png`) });
    if (name !== 'index') await page.screenshot({ path: path.join(shotDir, `${name}-${v.tag}-${theme}-full.png`), fullPage: true });
  }
  await ctx.close();
}
{ // 360 px, the smallest supported width
  const { ctx, page, errors } = await newPage({ width: 360, height: 740 });
  for (const url of ['index.html', 'bios.html#' + SAMPLE_FRAGMENT]) {
    await page.goto(server.url + url); await page.waitForTimeout(url === 'index.html' ? 3600 : 600); await settle(page);
    const sw = await page.evaluate(() => document.documentElement.scrollWidth);
    check(`${url.split('#')[0]} at 360 px: no horizontal scroll (${sw})`, sw <= 360);
  }
  check('360 px: no console errors', errors.length === 0, errors.join(' | '));
  if (SHOTS) await page.screenshot({ path: path.join(shotDir, 'bios-360-dark.png') });
  await ctx.close();
}

// ---- links: every internal link, image and script resolves; every #anchor exists
console.log('\nLinks');
{
  const { ctx, page } = await newPage({ width: 1440, height: 900 });
  const seen = new Set(), external = new Set();
  let bad = [];
  for (const p of ['index.html', 'bios.html', 'impressum.html', 'datenschutz.html', 'does-not-exist']) {
    await page.goto(server.url + p);
    const refs = await page.evaluate(() => {
      const out = [];
      document.querySelectorAll('a[href]').forEach((a) => out.push(['a', a.getAttribute('href'), a.href]));
      document.querySelectorAll('link[href]').forEach((l) => out.push(['link', l.getAttribute('href'), l.href]));
      document.querySelectorAll('img[src], script[src]').forEach((e) => out.push(['src', e.getAttribute('src'), e.src]));
      document.querySelectorAll('img[srcset]').forEach((e) => e.getAttribute('srcset').split(',').forEach((s) => { const u = s.trim().split(/\s+/)[0]; out.push(['srcset', u, new URL(u, document.baseURI).href]); }));
      document.querySelectorAll('[data-full]').forEach((e) => out.push(['full', e.dataset.full, new URL(e.dataset.full, document.baseURI).href]));
      return out;
    });
    for (const [kind, raw, abs] of refs) {
      if (/^https?:/.test(raw) && !abs.startsWith(server.origin)) { external.add(abs); continue; }
      if (raw.startsWith('data:') || raw.startsWith('mailto:')) continue;
      const u = new URL(abs); const key = u.origin + u.pathname + '#' + (kind === 'a' ? u.hash : '');
      if (seen.has(key)) continue; seen.add(key);
      const res = await page.request.get(u.origin + u.pathname);
      if (res.status() !== 200) { bad.push(`${p}: ${raw} -> ${res.status()}`); continue; }
      if (kind === 'a' && u.hash && u.hash.length > 1 && !u.hash.includes('=')) {
        const html = await res.text();
        if (!new RegExp(`id="${u.hash.slice(1)}"`).test(html)) bad.push(`${p}: ${raw} -> anchor missing`);
      }
    }
  }
  check(`all internal links, images, scripts and anchors resolve (${seen.size} checked)`, bad.length === 0, bad.join(' | '));
  const ext = [...external];
  check('external links only go to GitHub (download, source, canonical site URL)', ext.every((u) => /^https:\/\/(github\.com\/georghatzmann-bit\/vanity-\/|georghatzmann-bit\.github\.io\/vanity-\/)/.test(u)), ext.join(', '));
  console.log('        external (not fetched): ' + ext.join(', '));
  await ctx.close();
}

// ---- home page behaviour
console.log('\nHome page');
{
  const { ctx, page, errors } = await newPage({ width: 1440, height: 900 });
  const requests = []; page.on('request', (r) => requests.push(r.url()));
  await page.goto(server.url);
  await page.waitForFunction(() => document.documentElement.classList.contains('gl-ready'), null, { timeout: 15000 });
  check('WebGL scene starts (html.gl-ready) and the film is on', await page.evaluate(() => document.documentElement.classList.contains('film') && document.documentElement.classList.contains('pinned') && !!document.getElementById('film-canvas')));
  await page.waitForTimeout(2600);
  const shot = (await page.screenshot({ clip: { x: 300, y: 80, width: 840, height: 360 } })).toString('base64');
  const px = await page.evaluate(async (b64) => { const im = new Image(); im.src = 'data:image/png;base64,' + b64; await im.decode(); const c = document.createElement('canvas'); c.width = 210; c.height = 90; const g = c.getContext('2d'); g.drawImage(im, 0, 0, 210, 90); const d = g.getImageData(0, 0, 210, 90).data; let lit = 0; for (let i = 0; i < d.length; i += 4) if (d[i] + d[i + 1] + d[i + 2] > 300) lit++; return lit; }, shot);
  check(`the 3D wordmark is drawn (${px} bright samples in the hero)`, px > 150);
  check('H1 and the primary CTA are visible at once (1440x900)', await page.evaluate(() => { const h = document.querySelector('.film-hero h1').getBoundingClientRect(), c = document.querySelector('.film-hero .btn-primary').getBoundingClientRect(); return h.top > 0 && c.bottom <= innerHeight && getComputedStyle(document.querySelector('.hero-copy')).opacity === '1'; }));
  check('sound is off by default (no AudioContext before a click)', (await page.evaluate(() => document.getElementById('film-sound').dataset.on)) === 'false');
  await page.click('#film-sound'); check('sound toggle switches on', (await page.getAttribute('#film-sound', 'aria-pressed')) === 'true'); await page.click('#film-sound');
  await page.click('#film-replay'); await page.waitForTimeout(300);
  check('"Zündung wiederholen" restarts the ignition without errors', errors.length === 0, errors.join(' | '));
  // scroll film: chapters pin, steps follow the scroll
  const tops = await page.evaluate(() => Object.fromEntries([...document.querySelectorAll('[data-film]')].map((e) => [e.id || 'hero', [e.getBoundingClientRect().top + scrollY, e.offsetHeight]])));
  await page.evaluate((y) => window.scrollTo({ top: y, behavior: 'instant' }), tops.tuner[0] + 0.5 * (tops.tuner[1] - 900)); await page.waitForTimeout(1200);
  const st = await page.evaluate(() => ({ on: [...document.querySelectorAll('#tuner .step')].findIndex((e) => e.classList.contains('is-on')), layer: [...document.querySelectorAll('#tuner .shot-layer')].findIndex((e) => e.classList.contains('is-on')), pinned: getComputedStyle(document.querySelector('#tuner .chapter-pin')).position, top: document.querySelector('#tuner .chapter-pin').getBoundingClientRect().top, hud: document.querySelector('.hud-name').textContent }));
  check(`tuner chapter pins and shows step ${st.on + 1} with its screenshot (${st.hud})`, st.pinned === 'sticky' && Math.abs(st.top) < 2 && st.on >= 1 && st.layer >= 1, JSON.stringify(st));
  await page.evaluate((y) => window.scrollTo({ top: y, behavior: 'instant' }), tops.tuner[0] + 0.97 * (tops.tuner[1] - 900)); await page.waitForTimeout(900);
  check('the last step is reached at the end of the chapter', (await page.evaluate(() => [...document.querySelectorAll('#tuner .step')].findIndex((e) => e.classList.contains('is-on')))) === 4);
  // colour themes: the page recolours itself
  await page.evaluate((y) => window.scrollTo({ top: y, behavior: 'instant' }), tops.farben[0] + 0.5 * (tops.farben[1] - 900)); await page.waitForTimeout(900);
  const before = await page.evaluate(() => getComputedStyle(document.documentElement).getPropertyValue('--vx-signal').trim());
  await page.click('.swatch[data-id="cyber"]'); await page.waitForTimeout(500);
  const after = await page.evaluate(() => ({ sig: getComputedStyle(document.documentElement).getPropertyValue('--vx-signal').trim(), btn: getComputedStyle(document.querySelector('.site-header .btn-primary')).backgroundColor, attr: document.documentElement.dataset.accent, name: document.querySelector('[data-theme-name]').textContent }));
  check(`colour theme demo: swatch "Cyber" recolours the page (${before} -> ${after.sig})`, after.sig.toLowerCase() === '#00e5ff' && after.attr === 'cyber' && after.btn === 'rgb(0, 229, 255)' && after.name === 'Cyber', JSON.stringify(after));
  await page.reload(); await page.waitForTimeout(500);
  check('the chosen colour theme is remembered', (await page.evaluate(() => document.documentElement.dataset.accent)) === 'cyber');
  await page.evaluate(() => localStorage.removeItem('velox.site.accent'));
  // package builder
  await page.reload(); await page.waitForTimeout(500);
  await page.evaluate((y) => window.scrollTo({ top: y, behavior: 'instant' }), tops.pakete[0] + 0.7 * (tops.pakete[1] - 900)); await page.waitForTimeout(800);
  await page.click('.chip[data-base="gaming"]'); if ((await page.getAttribute('.chip[data-mod="privacy"]', 'aria-pressed')) !== 'true') await page.click('.chip[data-mod="privacy"]');
  check('package builder explains the inheritance live', /Gaming Max enthält alles aus „Sicherer Boost“\. Dazu: .*Datenschutz/.test(await page.textContent('.b-out')), await page.textContent('.b-out'));
  // keyboard: Enter on a link follows it
  await page.evaluate(() => window.scrollTo({ top: 0, behavior: 'instant' })); await page.waitForTimeout(400);
  await page.focus('.cta-row a[href="#funktionen"]'); await page.keyboard.press('Enter'); await page.waitForTimeout(600);
  check('Enter on "Was VELOX kann" follows the link', page.url().endsWith('#funktionen'));
  // theme toggle is remembered
  await page.evaluate(() => window.scrollTo({ top: 0, behavior: 'instant' }));
  await page.click('.theme-btn');
  check('theme toggle switches to light', (await page.getAttribute('html', 'data-theme')) === 'light');
  await page.reload(); await page.waitForTimeout(300);
  check('theme is remembered after reload', (await page.getAttribute('html', 'data-theme')) === 'light');
  await page.click('.theme-btn');
  // lightbox
  await page.locator('#tweaks .shot-frame').scrollIntoViewIfNeeded();
  await page.locator('#tweaks .shot-frame').click();
  check('screenshot opens in the lightbox', await page.evaluate(() => document.getElementById('lightbox').open));
  await page.keyboard.press('Escape');
  check('Esc closes the lightbox', !(await page.evaluate(() => document.getElementById('lightbox').open)));
  // FAQ by keyboard
  await page.locator('#faq summary').first().focus();
  await page.keyboard.press('Enter');
  check('FAQ opens with the keyboard', await page.evaluate(() => document.querySelector('#faq details').open));
  // skip link first in tab order
  await page.goto(server.url); await page.keyboard.press('Tab');
  check('first Tab lands on "Zum Inhalt springen"', (await page.evaluate(() => document.activeElement.className)) === 'skip-link');
  const ext = requests.filter((u) => !u.startsWith(server.origin));
  check(`no request leaves the site (${requests.length} requests)`, ext.length === 0, ext.join(', '));
  check('home page interactions: no console errors', errors.length === 0, errors.join(' | '));
  await ctx.close();
}
{ // no WebGL: static hero poster, kinetic DOM still works, everything readable
  const { ctx, page, errors } = await newPage({ width: 1440, height: 900 });
  await page.addInitScript(() => { const o = HTMLCanvasElement.prototype.getContext; HTMLCanvasElement.prototype.getContext = function (t, ...a) { if (/webgl/.test(t)) return null; return o.call(this, t, ...a); }; });
  await page.goto(server.url); await page.waitForTimeout(1500);
  check('no WebGL: html.no-gl, no scene, poster stays', await page.evaluate(() => document.documentElement.classList.contains('no-gl') && !document.documentElement.classList.contains('gl-ready') && getComputedStyle(document.querySelector('.hero-poster')).opacity === '1'));
  check('no WebGL: poster image loaded', await page.evaluate(() => { const i = document.querySelector('.hero-poster img'); return i.complete && i.naturalWidth > 0; }));
  check('no WebGL: no console errors', errors.length === 0, errors.join(' | '));
  if (SHOTS) await page.screenshot({ path: path.join(shotDir, 'index-nogl-1440.jpg'), type: 'jpeg', quality: 70 });
  await ctx.close();
}
{ // no JavaScript at all
  const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 }, javaScriptEnabled: false });
  const page = await ctx.newPage(); await page.goto(server.url);
  const o = await page.evaluate(() => 0).catch(() => 0);
  const vis = await page.$$eval('.chapter .step p, .chapter h2, .facts-row, .film-hero h1', (els) => els.every((e) => getComputedStyle(e).display !== 'none' && getComputedStyle(e).visibility !== 'hidden' && getComputedStyle(e).opacity === '1'));
  check('without JavaScript every chapter text, the facts and the headline are visible', vis);
  check('without JavaScript the hero poster is shown and the page is plain flow (no sticky pin)', (await page.$eval('.hero-poster', (e) => getComputedStyle(e).opacity)) === '1' && (await page.$eval('#tuner .chapter-pin', (e) => getComputedStyle(e).position)) === 'static');
  await ctx.close();
}
{ // mobile menu
  const { ctx, page } = await newPage({ width: 390, height: 844 });
  await page.goto(server.url);
  await page.click('.menu-btn');
  check('mobile menu opens (aria-expanded=true, nav visible)', (await page.getAttribute('.menu-btn', 'aria-expanded')) === 'true' && await page.isVisible('#site-nav'));
  if (SHOTS) await page.screenshot({ path: path.join(shotDir, 'index-390-dark-menu.png') });
  await page.keyboard.press('Escape');
  check('Esc closes the mobile menu', (await page.getAttribute('.menu-btn', 'aria-expanded')) === 'false' && !(await page.isVisible('#site-nav')));
  await ctx.close();
}
{ // reduced motion: no film, no camera, no pinning; poster + plain flow
  const { ctx, page, errors } = await newPage({ width: 1440, height: 900, reduced: true });
  const reqs = []; page.on('request', (r) => reqs.push(r.url()));
  await page.goto(server.url); await page.waitForTimeout(1500);
  const r = await page.evaluate(() => ({ film: document.documentElement.classList.contains('film'), pinned: document.documentElement.classList.contains('pinned'), canvas: !!document.getElementById('film-canvas'), op: getComputedStyle(document.querySelector('#tuner .ch-copy')).opacity, pos: getComputedStyle(document.querySelector('#tuner .chapter-pin')).position, poster: getComputedStyle(document.querySelector('.hero-poster')).opacity, hud: !!document.querySelector('.hud') }));
  check('reduced motion: no scroll film, no pinning, no canvas, no HUD', !r.film && !r.pinned && !r.canvas && !r.hud && r.pos === 'static', JSON.stringify(r));
  check('reduced motion: content is not hidden, hero poster shown', r.op === '1' && r.poster === '1');
  check('reduced motion: three.js is never even downloaded', !reqs.some((u) => /three\.module/.test(u)));
  check('reduced motion: counters still show the real numbers', (await page.$eval('[data-count="tweaks"]', (e) => e.textContent)) === String(truth.tweaks));
  check('reduced motion: no console errors', errors.length === 0, errors.join(' | '));
  if (SHOTS) await page.screenshot({ path: path.join(shotDir, 'index-reduced-1440.jpg'), type: 'jpeg', quality: 70 });
  await ctx.close();
}

// ---- the film, chapter by chapter: screenshots at several scroll positions (desktop and phone) - LOOK at them
console.log('\nFilm chapters');
for (const v of [{ w: 1440, h: 900, tag: 'd', fr: [0.12, 0.62, 0.95] }, { w: 390, h: 844, tag: 'm', fr: [0.15, 0.6] }, { w: 360, h: 740, tag: 's', fr: [0.5] }]) {
  const { ctx, page, errors } = await newPage({ width: v.w, height: v.h });
  await page.goto(server.url); await page.waitForFunction(() => document.documentElement.classList.contains('gl-ready'), null, { timeout: 20000 });
  await page.waitForTimeout(3200);
  const tops = await page.evaluate(() => Object.fromEntries([...document.querySelectorAll('[data-film]')].map((e) => [e.id || 'hero', [e.getBoundingClientRect().top + scrollY, e.offsetHeight]])));
  let n = 0;
  for (const [id, [top, h]] of Object.entries(tops)) for (const f of v.fr) {
    await page.evaluate((y) => window.scrollTo({ top: y, behavior: 'instant' }), top + f * Math.max(0, h - v.h)); await page.waitForTimeout(700);
    if (SHOTS) await page.screenshot({ path: path.join(shotDir, `film-${v.tag}-${id}-${Math.round(f * 100)}.jpg`), type: 'jpeg', quality: 66 });
    n++;
  }
  const sw = await page.evaluate(() => document.documentElement.scrollWidth);
  check(`film ${v.w}px: ${n} scroll positions rendered, no horizontal scroll (${sw}), no console errors`, sw <= v.w && errors.length === 0, errors.slice(0, 3).join(' | '));
  const small = await page.evaluate(() => [...document.querySelectorAll('.swatch, .chip, .mini-btn')].filter((e) => { const r = e.getBoundingClientRect(); return r.width > 0 && (r.height < 36 || r.width < 36); }).length);
  check(`film ${v.w}px: controls are at least 36 px`, small === 0, small + ' small');
  if (v.tag !== 'd') check(`film ${v.w}px: compact layout (no pin on the detail beat)`, await page.evaluate(() => !document.documentElement.classList.contains('pinned')));
  await ctx.close();
}
{ // performance: frame pacing of the scene while scrolling (software GL here, so only a sanity bound)
  const { ctx, page } = await newPage({ width: 1440, height: 900 });
  await page.goto(server.url); await page.waitForFunction(() => document.documentElement.classList.contains('gl-ready'), null, { timeout: 20000 });
  const m = await page.evaluate(async () => { let frames = 0; const t0 = performance.now(); await new Promise((res) => { const f = () => { frames++; if (performance.now() - t0 < 1500) requestAnimationFrame(f); else res(); }; requestAnimationFrame(f); }); return { frames, dpr: window.__velox3d ? window.__velox3d.renderer.getPixelRatio() : 0, quality: window.__velox3d ? window.__velox3d.quality : 0 }; });
  check(`scene runs (${m.frames} frames in 1.5 s with software WebGL), pixel ratio capped (${m.dpr})`, m.frames > 3 && m.dpr <= 1.6);
  // paused when hidden / off-screen: after the film the canvas is not drawn
  const total = await page.evaluate(() => document.documentElement.scrollHeight);
  await page.evaluate((y) => window.scrollTo({ top: y, behavior: 'instant' }), total - 1200); await page.waitForTimeout(600);
  check('after the film the canvas is hidden (rendering paused)', await page.evaluate(() => getComputedStyle(document.getElementById('film-canvas')).display === 'none'));
  await ctx.close();
}

// ---- BIOS checklist (the QR code page)
console.log('\nBIOS checklist');
{
  const { ctx, page, errors } = await newPage({ width: 390, height: 844, dpr: 2 });
  const sent = [];
  page.on('request', (r) => sent.push(r.url()));
  await page.goto(server.url + 'bios.html#' + SAMPLE_FRAGMENT);
  await page.waitForSelector('#bios-app:not([hidden])');
  const t = (sel) => page.$eval(sel, (e) => e.textContent.trim().replace(/\u2011/g, '-'));
  check('board name from the fragment', (await t('#pc-board')) === 'ROG STRIX B550-F GAMING');
  check('BIOS version and date', (await t('#pc-bios')) === '2803 · 12.03.2022');
  check('vendor and CPU', (await t('#pc-vendor')) === 'ASUS' && (await t('#pc-cpu')) === 'AMD');
  check('"2 von 6 passen schon" (core items, o counts)', (await t('#ok-count')) === '2 von 6');
  const core = await page.$$eval('#core-list > .item', (els) => els.map((e) => e.dataset.code + e.dataset.status).join('.'));
  check(`core list in link order (${core})`, core === 'rpt.dcu.rbo.csu.sbt.tpo');
  const opt = await page.$$eval('#optional-list > .item', (els) => els.map((e) => e.dataset.code).join('.'));
  check(`optional list (${opt})`, opt === 'xl.vt.fc');
  check('warnings in link order', (await page.$$eval('#warning-list h3', (els) => els.length)) === 3);
  check('PC card points to the warnings first', /3 Hinweise/.test(await t('#warn-jump')) && await page.isVisible('#warn-jump'));
  check('games line names Valorant and FACEIT', /Valorant und FACEIT/.test(await t('#games-line')));
  check('Secure Boot item says it matters for the games', /Wichtig für Valorant und FACEIT/.test(await t('.item[data-code="sb"]')));
  const steps = await page.$$eval('.item[data-code="rp"] .steps-list li', (els) => els.map((e) => e.textContent));
  check('ASUS + AMD steps for the RAM profile', steps.length === 3 && /EXPO I/.test(steps[1]), steps.join(' / '));
  check('path note shown where the vendor path is not verified', await page.isVisible('.item[data-code="rp"] .path-note'));
  check('no path note where the vendor path is verified (TPM on ASUS)', !(await page.$('.item[data-code="tp"] .path-note')));
  check('"passt schon" items start collapsed', (await page.getAttribute('.item[data-code="rb"] .steps-toggle', 'aria-expanded')) === 'false');
  // tick one off: progress moves and survives a reload
  await page.click('.item[data-code="rp"] .tick');
  check('ticking moves the progress (3 / 6)', (await t('#tick-count')) === '3 / 6 erledigt');
  await page.reload(); await page.waitForSelector('#bios-app:not([hidden])');
  check('tick is remembered after reload (localStorage)', await page.isChecked('.item[data-code="rp"] .tick-input'));
  await page.click('#reset-btn');
  check('"Häkchen zurücksetzen" clears it', !(await page.isChecked('.item[data-code="rp"] .tick-input')));
  // touch targets
  const small = await page.$$eval('.tick, .steps-toggle, #reset-btn, .theme-btn', (els) => els.filter((e) => { const r = e.getBoundingClientRect(); return r.width > 0 && r.height < 44; }).length);
  check('touch targets are at least 44 px high', small === 0, small + ' too small');
  // privacy: the fragment never leaves the phone
  const leaked = sent.filter((u) => /STRIX|rpt|s=|b=ROG/.test(u) || !u.startsWith(server.origin));
  check(`no request carries the fragment or leaves the site (${sent.length} requests)`, leaked.length === 0, leaked.join(' | '));
  check('server never saw the PC data', !server.requests.some((u) => /STRIX|rpt\./.test(u)));
  // wake lock UI is there or explains itself
  const wake = await page.evaluate(() => ({ supported: 'wakeLock' in navigator, btn: !document.getElementById('wake-btn').hidden, hint: document.getElementById('wake-hint').textContent }));
  check('screen wake lock: button when supported, tip otherwise', wake.supported ? wake.btn : wake.hint.length > 0, JSON.stringify(wake));
  if (SHOTS) {
    await page.screenshot({ path: path.join(shotDir, 'bios-390-dark-checklist.png') });
    await page.locator('#warnings').scrollIntoViewIfNeeded();
    await page.screenshot({ path: path.join(shotDir, 'bios-390-dark-warnings.png') });
  }
  check('bios page: no console errors', errors.length === 0, errors.join(' | '));

  // hostile / odd links
  await page.goto(server.url + 'bios.html#v=1&p=evil&c=zzz&s=rpt.zzt.sbx.tpo&b=%3Cimg%20src%3Dx%20onerror%3Dalert(1)%3E&w=xx');
  await page.waitForSelector('#bios-app:not([hidden])');
  check('board text is rendered as text, never as HTML', (await t('#pc-board')) === '<img src=x onerror=alert(1)>' && !(await page.$('#pc-board img')));
  check('unknown vendor falls back to the generic texts', /allgemeine Anleitung/.test(await t('#pc-vendor')));
  check('unknown codes and statuses are skipped', (await page.$$eval('#core-list > .item', (els) => els.map((e) => e.dataset.code).join('.'))) === 'rp.tp');
  await page.goto(server.url + 'bios.html#v=2&p=msi&c=intel&s=rpt');
  await page.waitForSelector('#bios-app:not([hidden])');
  check('newer link version shows the banner and still works', await page.isVisible('#version-banner') && (await page.$$('#core-list > .item')).length === 1);
  check('MSI + Intel steps', /XMP/.test(await t('.item[data-code="rp"] .steps-list')));
  await page.goto(server.url + 'bios.html');
  await page.waitForSelector('#bios-empty:not([hidden])');
  check('without a fragment the page explains itself and offers the example', await page.isVisible('#demo-link'));
  await page.click('#demo-link');
  await page.waitForSelector('#bios-app:not([hidden])');
  check('the example link opens the sample checklist', (await t('#pc-board')) === 'ROG STRIX B550-F GAMING');

  // offline once loaded (service worker)
  await page.goto(server.url + 'bios.html#' + SAMPLE_FRAGMENT);
  await page.waitForSelector('#bios-app:not([hidden])');
  await page.evaluate(() => navigator.serviceWorker.ready.then(() => true));
  await page.waitForTimeout(800);
  await ctx.setOffline(true);
  await page.reload({ waitUntil: 'load' }).catch(() => null);
  let offlineOk = false;
  try { await page.waitForSelector('#bios-app:not([hidden])', { timeout: 4000 }); offlineOk = (await t('#pc-board')) === 'ROG STRIX B550-F GAMING'; } catch { /* stays false */ }
  check('works offline once loaded (service worker)', offlineOk);
  await ctx.setOffline(false);
  await ctx.close();
}

// ---- 404 like GitHub Pages
{
  const { ctx, page } = await newPage({ width: 1440, height: 900 });
  const res = await page.goto(server.url + 'gibt/es/nicht');
  check('unknown address answers 404 with the 404 page', res.status() === 404 && /Diese Seite gibt es nicht/.test(await page.textContent('h1')));
  const href = await page.$eval('.notfound .btn-primary', (a) => a.href);
  check('404 page links back to the site root', href === server.url);
  await ctx.close();
}

await browser.close();
await server.close();
console.log(`\n${pass} passed, ${fail} failed` + (SHOTS ? `\nScreenshots: ${path.relative(process.cwd(), shotDir) || shotDir}` : ''));
if (fail) { console.log('Failures:\n  - ' + failures.join('\n  - ')); process.exit(1); }
