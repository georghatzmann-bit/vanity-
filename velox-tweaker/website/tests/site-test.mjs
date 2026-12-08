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
const PAGES = ['index.html', 'faq.html', 'bios.html', 'impressum.html', 'datenschutz.html', '404.html'];
for (const p of PAGES) {
  const html = read(path.join(site, p));
  check(`${p}: CSP meta present`, /http-equiv="Content-Security-Policy"/.test(html));
  check(`${p}: no inline <script> code`, !/<script(?![^>]*\bsrc=)[^>]*>\s*\S/.test(html));
  check(`${p}: no style attributes or <style> blocks`, !/\sstyle="/.test(html) && !/<style[\s>]/.test(html));
  check(`${p}: no inline event handlers`, !/\son[a-z]+="/.test(html));
  check(`${p}: no external stylesheet/script/font hosts`, !/<(link(?![^>]*rel="canonical")|script)[^>]+(href|src)="https?:\/\//.test(html));
  check(`${p}: lang="de" and viewport`, /<html lang="de"/.test(html) && /name="viewport"/.test(html));
}

// the website keeps the frozen VELOX 2.x kit in brand-v2/ until its redesign (step E); the app's kit is brand/ (VELOX 3)
const frozen = read(path.join(site, 'brand-v2/SHA256SUMS')).trim().split('\n').map((l) => l.trim().split(/\s+/));
const brandDiff = frozen.filter(([h, f]) => !fs.existsSync(path.join(site, 'brand-v2', f)) || sha(path.join(site, 'brand-v2', f)) !== h).map(([, f]) => f);
check(`brand-v2/ (frozen 2.x kit) unchanged (${frozen.length} files)`, brandDiff.length === 0, brandDiff.join(', '));
const brandFiles = frozen.map(([, f]) => f);
for (const f of ['intro.js', 'light-worker.js', 'sound.js', 'glyphs.js', 'intro.css', 'tokens.css', 'themes.css']) check(`brand-v2 runtime file present: ${f}`, brandFiles.includes(f));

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
const faq = read(path.join(site, 'faq.html'));
for (const [name, html] of [['index.html', index], ['faq.html', faq]]) {
  const versions = [...html.matchAll(/data-velox="version">([^<]+)</g)].map((m) => m[1]);
  check(`${name}: version fallbacks match config.js`, versions.length > 0 && versions.every((v) => v === cfgVersion), versions.join(','));
  const links = [...html.matchAll(/href="([^"]+)" data-velox="download"/g)].map((m) => m[1]);
  check(`${name}: download links match config.js (${links.length})`, links.length >= 2 && links.every((h) => h === cfgDownload));
}
check('download link points at dist/VeloxSetup.exe of this repo', /github\.com\/georghatzmann-bit\/vanity-\/raw\/.+\/velox-tweaker\/dist\/VeloxSetup\.exe$/.test(cfgDownload || ''));
const changelogTop = (faq.match(/class="release latest[^"]*">\s*<div class="release-meta"><span class="ver">([^<]+)</) || [])[1];
check(`faq.html: changelog's newest entry (${changelogTop}) = current version`, changelogTop === cfgVersion);

// the numbers on the faq page come from data/
const tweaks = []; for (const f of fs.readdirSync(path.join(app, 'data/tweaks'))) { const j = JSON.parse(read(path.join(app, 'data/tweaks', f))); tweaks.push(...(Array.isArray(j) ? j : j.tweaks || [])); }
const risk = (r) => tweaks.filter((t) => t.risk === r).length;
const presets = JSON.parse(read(path.join(app, 'data/presets.json'))); const presetList = Array.isArray(presets) ? presets : presets.presets;
const dt = JSON.parse(read(path.join(app, 'data/detweak.json'))); const detweak = Object.values(dt).filter(Array.isArray).reduce((a, b) => a + b.length, 0);
const cats = JSON.parse(read(path.join(app, 'data/categories.json'))).categories.length;
const catalogFile = (f) => { const j = JSON.parse(read(path.join(app, 'data/tweaks', f))); return (Array.isArray(j) ? j : j.tweaks).length; };
const truth = { tweaks: tweaks.length, presets: presetList.length, detweak, safe: risk('safe'), moderate: risk('moderate'), risky: risk('risky'), cleanup: catalogFile('cleanup.json'), repair: catalogFile('repair.json') };
for (const [key, val] of Object.entries(truth)) {
  const shown = [...faq.matchAll(new RegExp(`data-count="${key}">(\\d+)<`, 'g'))].map((m) => +m[1]);
  check(`number "${key}" on faq.html = data/ (${val})`, shown.length > 0 && shown.every((n) => n === val), 'page shows ' + shown.join(','));
}
check(`"16 Kategorien" = data/categories.json (${cats})`, faq.includes(cats + ' Kategorien'));
const css = read(path.join(site, 'assets/css/site.css'));
check('risk bar shares in site.css = data/', css.includes(`.s { flex: ${truth.safe} `) && css.includes(`.m { flex: ${truth.moderate} `) && css.includes(`.r { flex: ${truth.risky} `));
check('the film names the base (Gaming Max) and every module preset of the app', ['Gaming Max', ...presetList.filter((p) => p.id !== 'safe' && ['privacy', 'streaming', 'fivem', 'polish', 'clean'].includes(p.id)).map((p) => p.name)].every((n) => index.includes(n.replace(/&/g, '&amp;'))), presetList.map((p) => p.name).join(', '));

// no made-up social proof, no FPS promises (film and faq)
for (const [name, html] of [['index.html', index], ['faq.html', faq]]) {
  check(`${name}: no testimonials, ratings, follower counts or prices`, !/(bewertung|sterne|★|follower|kunden sagen|testimonial|€\s*\d|\d+[,.]\d\d\s*€|trustpilot|paypal)/.test(html.toLowerCase()));
  check(`${name}: no FPS promises (no "+NN% FPS" or "NN FPS mehr")`, !/\+\s*\d+\s*%?\s*fps|\d+\s*fps\s*mehr/i.test(html));
}

// image weight
const walk = (d) => fs.readdirSync(d, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? walk(path.join(d, e.name)) : [path.join(d, e.name)]));
const imgFiles = walk(path.join(site, 'assets/img'));
const imgBytes = imgFiles.reduce((a, f) => a + fs.statSync(f).size, 0);
check(`images stay small (${Math.round(imgBytes / 1024)} KB in assets/img, budget 2200 KB)`, imgBytes < 2200 * 1024);
const bigImg = imgFiles.filter((f) => fs.statSync(f).size > 150 * 1024);
check('no single image over 150 KB', bigImg.length === 0, bigImg.map((f) => path.basename(f)).join(', '));
for (const f of ['hero-1440.webp', 'hero-720.webp']) check(`LCP poster ${f} is webp and under 60 KB`, fs.existsSync(path.join(site, 'assets/img', f)) && fs.statSync(path.join(site, 'assets/img', f)).size < 60 * 1024);

// ---- stats, accents, vendored three.js, script budget
check('stats.json and accents.css are generated from data/ and brand/themes.css (tools/build-stats.mjs --check)', (() => { try { execFileSync(process.execPath, [path.join(site, 'tools/build-stats.mjs'), '--check'], { stdio: 'pipe' }); return true; } catch (e) { return false; } })());
const stats = JSON.parse(read(path.join(site, 'assets/data/stats.json')));
check('stats.json numbers = data/ (tweaks, games, themes)', stats.catalog.tweaks === truth.tweaks && stats.tuner.games === fs.readdirSync(path.join(app, 'data/tuner/games')).length && stats.themes.length === 7);
for (const [key, val] of [['games', stats.tuner.games], ['themes', stats.themes.length]]) {
  const shown = [...faq.matchAll(new RegExp(`data-count="${key}">(\\d+)<`, 'g'))].map((m) => +m[1]);
  check(`number "${key}" on faq.html = stats.json (${val})`, shown.length > 0 && shown.every((n) => n === val), shown.join(','));
}
{ // the numbers the film shows (filled from stats.json by film.js) have a correct no-JS fallback too
  const film = { games: stats.tuner.games, themes: stats.themes.length, addons: stats.catalog.addons };
  for (const [key, val] of Object.entries(film)) { const shown = [...index.matchAll(new RegExp(`data-count="${key}">(\\d+)<`, 'g'))].map((m) => +m[1]); check(`index.html: number "${key}" fallback = stats.json (${val})`, shown.length > 0 && shown.every((n) => n === val), shown.join(',')); }
}
check('every colour theme of the app has an accent block in accents.css', stats.themes.every((t) => read(path.join(site, 'assets/css/accents.css')).includes(`html[data-accent="${t.id}"]`)));
const three = path.join(site, 'assets/vendor/three');
check('three.js is vendored with its MIT license, pinned version, no CDN', fs.existsSync(path.join(three, 'three.module.min.js')) && /MIT License/.test(read(path.join(three, 'LICENSE'))) && /\/\/ *three\.js r170|Copyright 2010-2024 Three\.js Authors/.test(read(path.join(three, 'three.module.min.js')).slice(0, 300)));
const ownJs = walk(path.join(site, 'assets/js')).filter((f) => f.endsWith('.js'));
const gz = ownJs.reduce((a, f) => a + zlib.gzipSync(fs.readFileSync(f)).length, 0);
check(`own JavaScript is small (${Math.round(gz / 1024)} KB gzipped, budget 250 KB, three.js excluded)`, gz < 250 * 1024);
check('no <script> or import from a CDN or any http(s) URL', !ownJs.some((f) => /import\s[^;]*from\s*['"]https?:|import\(\s*['"]https?:/.test(read(f))) && !/<script[^>]+src="https?:/.test(index));
check('three.js is only loaded by the lazy scene module (film.js imports scene.js dynamically)', !/^import .*three/m.test(read(path.join(site, 'assets/js/film/film.js'))) && /import\('\.\/scene\.js'\)/.test(read(path.join(site, 'assets/js/film/film.js'))));
check('removed film content is gone from index.html (no tables, FAQ, changelog, lists)', !/<table|<details|<ul[\s>]|id="faq"|id="changelog"|id="vergleich"/.test(index));
check('film.css has a reduced-motion path', /prefers-reduced-motion/.test(read(path.join(site, 'assets/css/film.css'))));

// ---- the new structure: 8 chapters, one headline + one line each (text diet), real <h1>/<h2> text
const IDS = ['zuendung', 'tuner', 'lab', 'doktor', 'pakete', 'farben', 'zurueck', 'download'];
const sceneHtml = [...index.matchAll(/<section class="scene[^"]*" id="([a-z]+)"[^>]*data-scene[\s\S]*?<\/section>/g)].map((m) => ({ id: m[1], html: m[0] }));
check(`index.html has exactly the 8 chapters in order (${sceneHtml.map((s) => s.id).join(' > ')})`, JSON.stringify(sceneHtml.map((s) => s.id)) === JSON.stringify(IDS));
const strip = (h) => h.replace(/<svg[\s\S]*?<\/svg>/g, ' ').replace(/<[^>]+>/g, ' ').replace(/&amp;/g, '&').replace(/\s+/g, ' ').trim();
const words = (t) => (t ? t.split(/\s+/).filter(Boolean).length : 0);
const dietRows = [];
for (const s of sceneHtml) {
  const head = (s.html.match(/<h[12] class="ttl"[^>]*>([^<]+)</) || [])[1] || '';
  const line = strip((s.html.match(/<p class="line">([\s\S]*?)<\/p>/) || [])[1] || '');
  const copy = strip((s.html.match(/<div class="copy">([\s\S]*?)<\/div>/) || [])[1] || '');
  const cue = strip((s.html.match(/<p class="cue[^>]*>([\s\S]*?)<\/p>/) || [])[1] || '');
  const widget = strip(s.html.replace(/<span class="num[\s\S]*?<\/span>/, '').replace(/<div class="copy">[\s\S]*?<\/div>/, ''));
  const row = { id: s.id, head: words(head), line: words(line), copy: words(copy), cue: words(cue), widget: words(widget), total: words(strip(s.html.replace(/<span class="num[\s\S]*?<\/span>/, ''))) };
  dietRows.push(row);
  check(`text diet "${s.id}": headline ${row.head} words (2-5), one line ${row.line} words (max 12), headline + line + cue = ${row.copy + row.cue} words`, row.head >= 2 && row.head <= 5 && row.line >= 1 && row.line <= 12 && (s.html.match(/<p class="line">/g) || []).length === 1 && (s.html.match(/<h[12] class="ttl"/g) || []).length === 1 && row.copy + row.cue <= 17);
  check(`text diet "${s.id}": whole scene incl. its toy ${row.total} words (max 40)`, row.total <= 40, strip(s.html).slice(0, 200));
}
console.log('        words per scene (headline / line / whole scene): ' + dietRows.map((r) => `${r.id} ${r.head}/${r.line}/${r.total}`).join(' · '));
check('index.html: only the film plus a tiny footer (no other sections)', (index.match(/<section/g) || []).length === 8 && /<footer class="mini-foot"/.test(index) && !/<footer class="site-footer"/.test(index));
check('tiny footer links: Fragen & Neues (faq.html), Impressum, Datenschutz, BIOS', ['faq.html', 'impressum.html', 'datenschutz.html', 'bios.html'].every((h) => new RegExp(`class="mini-foot"[\\s\\S]*href="${h}"`).test(index)));
check('the 4 tuner demo games exist in the app\'s game list; the 5 module chips are the app\'s add-on presets', ['VALORANT', 'GTA V', 'FiveM', 'Counter-Strike 2'].every((g) => stats.tuner.names.includes(g)) && stats.presets.filter((p) => p.type === 'addon').every((p) => index.includes(`>${p.name.replace(/&/g, '&amp;')}<`)) && stats.presets.filter((p) => p.type === 'addon').length === 5);
check('demos are labelled honestly (Demo – keine Messung, Beispielkurve, Beispieldaten)', /Demo – keine Messung/.test(index) && /Beispielkurve/.test(index) && /Beispieldaten/.test(index));
check('the screenshots the film flips through exist in screens.json', (() => { const sj = JSON.parse(read(path.join(site, 'assets/data/screens.json'))).shots; return ['doctor', 'overview', 'cleanup', 'backups'].every((k) => sj[k] && fs.existsSync(path.join(site, sj[k].files[1]))) && stats.themes.every((t) => fs.existsSync(path.join(site, `assets/img/app/theme-${t.id}-760.webp`))); })());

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
  page.on('requestfailed', (r) => { if (!/favicon/.test(r.url()) && !/VeloxSetup/.test(r.url())) bucket.push('requestfailed: ' + r.url() + ' ' + (r.failure() || {}).errorText); });
  page.on('response', (r) => { if (r.status() >= 400 && !r.url().endsWith('/does-not-exist')) bucket.push('HTTP ' + r.status() + ' ' + r.url()); });
}
async function newPage({ width, height, theme = 'dark', reduced = false, dpr = 1, touch = false, accent = null }) {
  const ctx = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: dpr, reducedMotion: reduced ? 'reduce' : 'no-preference', hasTouch: touch, isMobile: touch });
  await ctx.addInitScript(({ t, a }) => { try { if (!sessionStorage.getItem('__t')) { localStorage.setItem('velox.site.theme', t); if (a) localStorage.setItem('velox.site.accent', a); sessionStorage.setItem('__t', '1'); } } catch (e) { /* ignore */ } }, { t: theme, a: accent });
  // the only request that may leave the site is the download itself - answered here as a file
  await ctx.route(/github\.com\/.*VeloxSetup\.exe/, (route) => route.fulfill({ status: 200, headers: { 'content-type': 'application/octet-stream', 'content-disposition': 'attachment; filename="VeloxSetup.exe"' }, body: 'MZ-test' }));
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
const glReady = (page) => page.waitForFunction(() => document.documentElement.classList.contains('gl-ready'), null, { timeout: 25000 });
// the film position: chapter i at rest, or part-way through the cut after chapter i (frac 0..1)
async function film(page, i, frac = 0, wait = 1100) {
  await page.evaluate(([i, frac]) => { const g = window.__veloxFilm.geo(); const y = frac === 0 ? (i === 0 ? 0 : g.rest[i]) : g.bounds[i + 1] - g.cut / 2 + frac * g.cut; window.scrollTo({ top: y, behavior: 'instant' }); }, [i, frac]);
  await page.waitForTimeout(wait);
}
const sceneState = (page) => page.evaluate(() => ({ f: window.__veloxFilm.state.f, idx: window.__veloxFilm.index }));

// ---- every page x 2 viewports x 2 themes: no console errors, no horizontal scroll, screenshots
console.log('\nPages (1440x900 and 390x844, dark and light)');
const VIEWS = [{ width: 1440, height: 900, tag: '1440' }, { width: 390, height: 844, tag: '390', touch: true }];
const PAGE_URLS = [
  ['index', 'index.html'], ['faq', 'faq.html'], ['bios', 'bios.html#' + SAMPLE_FRAGMENT], ['bios-empty', 'bios.html'],
  ['impressum', 'impressum.html'], ['datenschutz', 'datenschutz.html'], ['404', 'does-not-exist'],
];
for (const [name, url] of PAGE_URLS) for (const v of VIEWS) for (const theme of ['dark', 'light']) {
  const { ctx, page, errors } = await newPage({ ...v, theme });
  await page.goto(server.url + url, { waitUntil: 'load' });
  if (name === 'index') { await glReady(page); await page.waitForTimeout(3400); }     // the ignition settles at 3.0 s
  if (name.startsWith('bios')) await page.waitForSelector(name === 'bios' ? '#bios-app:not([hidden])' : '#bios-empty:not([hidden])');
  if (name !== 'index') await settle(page);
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
  const { ctx, page, errors } = await newPage({ width: 360, height: 740, touch: true });
  for (const url of ['index.html', 'faq.html', 'bios.html#' + SAMPLE_FRAGMENT]) {
    await page.goto(server.url + url); if (url === 'index.html') { await glReady(page); await page.waitForTimeout(3400); } else await page.waitForTimeout(600); if (url !== 'index.html') await settle(page);
    const sw = await page.evaluate(() => document.documentElement.scrollWidth);
    check(`${url.split('#')[0]} at 360 px: no horizontal scroll (${sw})`, sw <= 360);
  }
  check('360 px: no console errors', errors.length === 0, errors.join(' | '));
  await ctx.close();
}

// ---- links: every internal link, image and script resolves; every #anchor exists
console.log('\nLinks');
{
  const { ctx, page } = await newPage({ width: 1440, height: 900 });
  const seen = new Set(), external = new Set();
  let bad = [];
  for (const p of ['index.html', 'faq.html', 'bios.html', 'impressum.html', 'datenschutz.html', 'does-not-exist']) {
    await page.goto(server.url + p);
    const refs = await page.evaluate(() => {
      const out = [];
      document.querySelectorAll('a[href]').forEach((a) => out.push(['a', a.getAttribute('href'), a.href]));
      document.querySelectorAll('link[href]').forEach((l) => out.push(['link', l.getAttribute('href'), l.href]));
      document.querySelectorAll('img[src], script[src]').forEach((e) => out.push(['src', e.getAttribute('src'), e.src]));
      document.querySelectorAll('img[srcset], source[srcset]').forEach((e) => e.getAttribute('srcset').split(',').forEach((s) => { const u = s.trim().split(/\s+/)[0]; out.push(['srcset', u, new URL(u, document.baseURI).href]); }));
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

// ---- the film on the desktop: structure, the 3D world, every click feature
console.log('\nFilm on the desktop (1440x900)');
{
  const { ctx, page, errors } = await newPage({ width: 1440, height: 900 });
  const requests = []; page.on('request', (r) => requests.push(r.url()));
  const downloads = []; page.on('download', (d) => downloads.push(d.suggestedFilename()));
  await page.goto(server.url);
  await glReady(page);
  check('WebGL world starts (html.gl-ready), the film is on, one canvas, 8 chapters', await page.evaluate(() => document.documentElement.classList.contains('film') && !!document.getElementById('film-canvas') && document.querySelectorAll('#stage [data-scene]').length === 8 && document.querySelectorAll('canvas#film-canvas').length === 1));
  await page.waitForTimeout(2600);
  const shot = (await page.screenshot({ clip: { x: 300, y: 80, width: 840, height: 360 } })).toString('base64');
  const px = await page.evaluate(async (b64) => { const im = new Image(); im.src = 'data:image/png;base64,' + b64; await im.decode(); const c = document.createElement('canvas'); c.width = 210; c.height = 90; const g = c.getContext('2d'); g.drawImage(im, 0, 0, 210, 90); const d = g.getImageData(0, 0, 210, 90).data; let lit = 0; for (let i = 0; i < d.length; i += 4) if (d[i] + d[i + 1] + d[i + 2] > 300) lit++; return lit; }, shot);
  check(`the 3D wordmark is drawn (${px} bright samples in the hero)`, px > 150);
  check('persistent HUD: timecode + 8 chapter dots + chapter name', await page.evaluate(() => /^\d\d:\d\d:\d\d$/.test(document.querySelector('.hud-tc').textContent) && document.querySelectorAll('.hud-seg').length === 8 && /01 \/ 08/.test(document.querySelector('.hud-name').textContent)));
  check('sound is off by default', (await page.evaluate(() => document.getElementById('film-sound').dataset.on)) === 'false');
  await page.click('#film-sound'); check('sound toggle switches on (aria-pressed)', (await page.getAttribute('#film-sound', 'aria-pressed')) === 'true'); await page.click('#film-sound');
  check('headline words are split for the cut animation but keep their text for screen readers', await page.evaluate(() => { const h = document.querySelector('#tuner .ttl'); return h.getAttribute('aria-label') === 'Die KI tunt dein Spiel.' && h.querySelectorAll('.w').length === 5; }));

  // (a) hero: tap = sparks + shockwave, hold = charge, drag = tilt
  const s0 = await page.evaluate(() => ({ ...window.__velox3d.stats }));
  await page.mouse.click(1100, 300);
  await page.waitForTimeout(150);
  const s1 = await page.evaluate(() => ({ ...window.__velox3d.stats }));
  check(`hero: a click on the background fires sparks and a shock ring (bursts ${s0.bursts} -> ${s1.bursts}, shocks ${s0.shocks} -> ${s1.shocks})`, s1.bursts > s0.bursts && s1.shocks > s0.shocks);
  await page.mouse.move(300, 600); await page.mouse.down();
  await page.waitForTimeout(900);
  const charge = await page.evaluate(() => window.__veloxFilm.heroCharge);
  await page.mouse.up(); await page.waitForTimeout(200);
  const s2 = await page.evaluate(() => ({ ...window.__velox3d.stats }));
  check(`hero: holding charges the logo (charge ${charge.toFixed(2)}) and the release fires a big pulse (${s1.charges} -> ${s2.charges})`, charge > 0.3 && s2.charges > s1.charges && s2.shocks > s1.shocks);
  await page.mouse.move(400, 650); await page.mouse.down(); await page.mouse.move(800, 640, { steps: 8 });
  await page.waitForTimeout(400);
  const tilt = await page.evaluate(() => ({ on: window.__veloxFilm.drag.on, t: window.__velox3d.stats.tilt }));
  await page.mouse.up(); await page.waitForTimeout(1500);
  const tilt2 = await page.evaluate(() => window.__velox3d.stats.tilt);
  check(`hero: dragging tilts the 3D logo (${tilt.t.toFixed(2)}) and it springs back (${tilt2.toFixed(2)})`, tilt.on && Math.abs(tilt.t) > 0.1 && Math.abs(tilt2) < Math.abs(tilt.t) * 0.4);

  // (h) keyboard: arrow keys jump chapters; HUD dots jump too
  await page.keyboard.press('ArrowRight'); await page.waitForTimeout(1900);
  check('ArrowRight jumps to chapter 2 (KI-Tuner) and rests on it', (await sceneState(page)).idx === 1 && Math.abs((await sceneState(page)).f - 1) < 0.02);
  await page.keyboard.press('ArrowRight'); await page.waitForTimeout(1900); await page.keyboard.press('ArrowLeft'); await page.waitForTimeout(1900);
  check('ArrowRight / ArrowLeft move one chapter at a time', (await sceneState(page)).idx === 1);
  await page.click('.hud-seg:nth-child(6)'); await page.waitForTimeout(2600);
  check('a click on a chapter dot jumps there (Farben)', (await sceneState(page)).idx === 5 && (await page.getAttribute('.hud-seg:nth-child(6)', 'aria-current')) === 'step');
  await page.goto(server.url + '#download'); await page.waitForTimeout(1500);
  check('a link to #download opens the last chapter', (await sceneState(page)).idx === 7);
  await page.goto(server.url); await glReady(page); await page.waitForTimeout(500);

  // scroll drives the film: scenes live only near their chapter, colours of the HUD follow
  await film(page, 3);
  check('only the current chapter is live and focusable (others are inert)', await page.evaluate(() => [...document.querySelectorAll('[data-scene]')].every((s, i) => (i === 3) === (s.classList.contains('is-live') && !s.hasAttribute('inert')))));
  await film(page, 2, 0.5);
  const mid = await page.evaluate(() => ({ live: [...document.querySelectorAll('[data-scene].is-live')].map((s) => s.id), fx: document.querySelector('.fx canvas').toDataURL().length, pair: window.__velox3d.stats.pair }));
  check(`mid-cut: two chapters overlap, the cut effect is drawn and the world morphs between chapter ${mid.pair[0] + 1} and ${mid.pair[1] + 1}`, mid.live.length === 2 && mid.fx > 3000 && mid.pair[0] === 2 && mid.pair[1] === 3, JSON.stringify(mid));

  // (c) KI tuner: tap a game -> research -> plan -> before/after bars (demo)
  await film(page, 1);
  await page.click('#tuner [data-game="VALORANT"]');
  await page.waitForTimeout(500);
  check('KI-Tuner demo: tapping a game starts the research step', await page.evaluate(() => document.querySelector('#tuner [data-step="0"]').classList.contains('is-run') && document.querySelector('#tuner [data-game="VALORANT"]').getAttribute('aria-pressed') === 'true'));
  await page.waitForFunction(() => document.querySelector('#tuner [data-bar="1"]').style.getPropertyValue('--bw') !== '' && +document.querySelector('#tuner [data-bar="1"]').style.getPropertyValue('--bw') > 0, null, { timeout: 8000 });
  const tun = await page.evaluate(() => ({ steps: [...document.querySelectorAll('#tuner [data-step]')].map((s) => s.classList.contains('is-done')), b0: document.querySelector('#tuner [data-bar="0"]').style.getPropertyValue('--bw'), b1: document.querySelector('#tuner [data-bar="1"]').style.getPropertyValue('--bw'), note: document.querySelector('#tuner .w-note').textContent }));
  check(`KI-Tuner demo: research -> plan -> measure all done, bars before/after drawn, labelled "${tun.note}"`, tun.steps.every(Boolean) && +tun.b0 === 1 && +tun.b1 > 0 && +tun.b1 < 1 && /Demo – keine Messung/.test(tun.note), JSON.stringify(tun));
  await page.click('#tuner [data-game="FiveM"]'); await page.waitForTimeout(300);
  check('KI-Tuner demo: another game restarts the demo', await page.evaluate(() => !document.querySelector('#tuner [data-step="2"]').classList.contains('is-done') && document.querySelector('#tuner [data-game="FiveM"]').getAttribute('aria-pressed') === 'true'));

  // (d) Gaming Lab: drag across the frame-time example curve
  await film(page, 2);
  const lab = await page.locator('#lab .lab-canvas').boundingBox();
  const v0 = await page.evaluate(() => ({ now: document.querySelector('#lab .lab-canvas').getAttribute('aria-valuenow'), scrub: window.__veloxFilm.extra.scrub }));
  await page.mouse.move(lab.x + lab.width * 0.1, lab.y + lab.height / 2); await page.mouse.down(); await page.mouse.move(lab.x + lab.width * 0.9, lab.y + lab.height / 2, { steps: 12 }); await page.mouse.up();
  const v1 = await page.evaluate(() => ({ now: document.querySelector('#lab .lab-canvas').getAttribute('aria-valuenow'), scrub: window.__veloxFilm.extra.scrub, read: document.querySelector('#lab [data-lab-read]').textContent, cap: document.querySelector('#lab .w-row').textContent }));
  check(`Gaming Lab: dragging scrubs the curve (${v0.now} -> ${v1.now} %), moves the 3D ridge (${v0.scrub.toFixed(2)} -> ${v1.scrub.toFixed(2)}), labelled "Beispielkurve"`, +v1.now > 80 && +v0.now === 50 && v1.scrub > 0.8 && /Beispielkurve/.test(v1.cap));
  await page.focus('#lab .lab-canvas'); await page.keyboard.press('Home');
  check('Gaming Lab: the curve can be scrubbed with the keyboard (Home)', +(await page.getAttribute('#lab .lab-canvas', 'aria-valuenow')) === 0);
  const labPix = await page.evaluate(() => { const c = document.querySelector('#lab .lab-canvas'), d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0; for (let i = 3; i < d.length; i += 4) if (d[i] > 0) n++; return n; });
  check('Gaming Lab: the graph is actually drawn on the canvas', labPix > 500);

  // (b) the app window: tap = next real screenshot with a fly-through
  await film(page, 3);
  const d0 = await page.evaluate(() => ({ n: document.querySelector('#doktor [data-dev-n]').textContent, src: document.querySelector('#doktor .dev-img.is-on').getAttribute('src'), name: document.querySelector('#doktor [data-dev-name]').textContent }));
  await page.click('#doktor .device'); await page.waitForTimeout(150);
  const dMid = await page.evaluate(() => ({ out: document.querySelectorAll('#doktor .dev-img.is-out').length, on: document.querySelectorAll('#doktor .dev-img.is-on').length }));
  await page.waitForTimeout(900);
  const d1 = await page.evaluate(() => ({ n: document.querySelector('#doktor [data-dev-n]').textContent, src: document.querySelector('#doktor .dev-img.is-on').getAttribute('src'), name: document.querySelector('#doktor [data-dev-name]').textContent, loaded: document.querySelector('#doktor .dev-img.is-on').naturalWidth }));
  check(`app window: a tap flies through to the next real screenshot (${d0.name} -> ${d1.name}, ${d0.n} -> ${d1.n}), old one flies out while the new one flies in`, d1.n === '2' && d1.src !== d0.src && d1.loaded > 0 && dMid.out === 1 && dMid.on === 1);
  for (let i = 0; i < 3; i++) { await page.click('#doktor .device'); await page.waitForTimeout(250); }
  check('app window: it cycles through all 4 pages and wraps around', (await page.textContent('#doktor [data-dev-n]')) === '1');
  await page.focus('#doktor .device'); await page.keyboard.press('Enter'); await page.waitForTimeout(300);
  check('app window: works with the keyboard (Enter)', (await page.textContent('#doktor [data-dev-n]')) === '2');

  // (f) Pakete: modules stack up as 3D blocks, live count
  await film(page, 4);
  await page.click('#pakete [data-mod="privacy"]'); await page.click('#pakete [data-mod="fivem"]'); await page.waitForTimeout(1200);
  const st1 = await page.evaluate(() => ({ count: document.querySelector('#pakete [data-stack-count]').textContent, blocks: window.__velox3d.blockCount, pressed: document.querySelectorAll('#pakete [aria-pressed="true"]').length, bursts: window.__velox3d.stats.bursts }));
  check(`Pakete: two taps stack two 3D blocks (live count ${st1.count}, scene blocks ${st1.blocks})`, st1.count === '2' && st1.blocks === 2 && st1.pressed === 2);
  const b0 = st1.bursts; await page.click('#pakete [data-mod="polish"]'); await page.waitForTimeout(1300);
  check('Pakete: a block landing throws sparks', (await page.evaluate(() => window.__velox3d.stats.bursts)) > b0);
  await page.click('#pakete [data-mod="privacy"]'); await page.waitForTimeout(300);
  check('Pakete: tapping again takes the block off (count 2)', (await page.textContent('#pakete [data-stack-count]')) === '2' && (await page.evaluate(() => window.__velox3d.blockCount)) === 2);

  // (e) Farben: a tap recolours the whole page and the 3D world, with a ripple, remembered
  await film(page, 5);
  const before = await page.evaluate(() => ({ sig: getComputedStyle(document.documentElement).getPropertyValue('--vx-signal').trim(), acc: window.__velox3d.accent, btn: getComputedStyle(document.querySelector('.tb-cta')).backgroundColor }));
  await page.click('#farben .swatch[data-id="cyber"]'); await page.waitForTimeout(120);
  const rip = await page.evaluate(() => document.querySelectorAll('.ripple').length);
  await page.waitForTimeout(1400);
  const after = await page.evaluate(() => ({ sig: getComputedStyle(document.documentElement).getPropertyValue('--vx-signal').trim(), acc: window.__velox3d.accent, attr: document.documentElement.dataset.accent, btn: getComputedStyle(document.querySelector('.tb-cta')).backgroundColor, name: document.querySelector('#farben [data-dev-name]').textContent, src: document.querySelector('#farben .dev-img.is-on').getAttribute('src'), hud: getComputedStyle(document.querySelector('.hud-seg.is-reached i')).backgroundColor }));
  check(`Farben: the "Cyber" swatch recolours UI (${before.sig} -> ${after.sig}), 3D world (${before.acc} -> ${after.acc}) and the app window (${after.name})`, after.sig.toLowerCase() === '#00e5ff' && after.attr === 'cyber' && after.btn === 'rgb(0, 229, 255)' && after.acc.toLowerCase() === '#00e5ff' && /theme-cyber/.test(after.src) && after.name === 'Cyber', JSON.stringify(after));
  check('Farben: a ripple runs from the tap', rip >= 1);
  await page.reload(); await glReady(page); await page.waitForTimeout(600);
  check('Farben: the chosen colour is remembered (reload)', (await page.evaluate(() => document.documentElement.dataset.accent)) === 'cyber' && (await page.evaluate(() => window.__velox3d.accent)).toLowerCase() === '#00e5ff');
  await film(page, 5); await page.click('#farben .device'); await page.waitForTimeout(500);
  check('Farben: tapping the app window itself goes on to the next colour', (await page.evaluate(() => document.documentElement.dataset.accent)) === 'toxic');
  await page.evaluate(() => localStorage.removeItem('velox.site.accent')); await page.click('#farben .swatch[data-id="signal"]');

  // rewind
  await film(page, 6);
  await page.click('#zurueck [data-rewind]'); await page.waitForTimeout(700);
  const rw = await page.evaluate(() => ({ r: window.__veloxFilm.extra.rewind, note: document.querySelector('#zurueck [data-rw-note]').textContent }));
  await page.waitForTimeout(3500);
  check(`Alles rückgängig: the rewind button winds the dial back (rewind ${rw.r.toFixed(2)}) and says "${rw.note}"`, rw.r > 0.15 && /Spult zurück/.test(rw.note) && (await page.evaluate(() => window.__veloxFilm.extra.rewind)) < 0.05);

  // (g) download: hold 0.6 s to charge, a plain click works too, so does the keyboard
  await film(page, 7);
  const cb = await page.locator('#download [data-charge]').boundingBox();
  await page.mouse.move(cb.x + cb.width / 2, cb.y + cb.height / 2); await page.mouse.down();
  await page.waitForTimeout(250);
  const half = await page.evaluate(() => ({ c: +document.querySelector('[data-charge]').style.getPropertyValue('--c'), hold: document.querySelector('[data-charge]').classList.contains('is-holding'), x: window.__veloxFilm.extra.charge }));
  await page.waitForTimeout(700);
  await page.mouse.up(); await page.waitForTimeout(700);
  check(`Download: holding charges the button (${half.c.toFixed(2)} after 0.25 s) and the full hold starts the download exactly once (${downloads.length} download)`, half.hold && half.c > 0.2 && half.c < 0.9 && half.x > 0.1 && downloads.length === 1 && downloads[0] === 'VeloxSetup.exe', JSON.stringify({ half, downloads }));
  check('Download: after the hold the button says it started', /gestartet/.test(await page.textContent('[data-charge-sub]')));
  await page.waitForTimeout(4800);
  await page.mouse.click(cb.x + cb.width / 2, cb.y + cb.height / 2); await page.waitForTimeout(700);
  check(`Download: a plain click also downloads (fallback, ${downloads.length} downloads)`, downloads.length === 2);
  await page.waitForTimeout(4800);
  await page.focus('#download [data-charge]'); await page.keyboard.press('Enter'); await page.waitForTimeout(700);
  check(`Download: Enter on the button downloads too (${downloads.length} downloads)`, downloads.length === 3);
  const short = await page.evaluate(() => 0); await page.waitForTimeout(4800);
  await page.mouse.move(cb.x + 40, cb.y + 40); await page.mouse.down(); await page.waitForTimeout(200); await page.mouse.move(cb.x - 120, cb.y - 120); await page.mouse.up(); await page.waitForTimeout(500);
  check('Download: letting go early (moving off the button) cancels the charge without a download', downloads.length === 3 && (await page.evaluate(() => +document.querySelector('[data-charge]').style.getPropertyValue('--c'))) < 0.05);

  // the film ends: the tiny footer, the canvas stops drawing
  await page.evaluate(() => window.scrollTo({ top: document.documentElement.scrollHeight, behavior: 'instant' })); await page.waitForTimeout(700);
  check('after the film: the tiny footer with its 5 links is on screen', await page.evaluate(() => { const f = document.querySelector('.mini-foot'), r = f.getBoundingClientRect(); return f.querySelectorAll('a').length === 5 && r.top < innerHeight - 40 && r.bottom <= innerHeight + 1; }));
  // theme toggle is remembered, the film follows
  await page.evaluate(() => window.scrollTo({ top: 0, behavior: 'instant' })); await page.waitForTimeout(500);
  await page.click('.theme-btn');
  check('theme toggle switches to light', (await page.getAttribute('html', 'data-theme')) === 'light');
  await page.waitForTimeout(900);
  await page.reload(); await glReady(page); await page.waitForTimeout(400);
  check('theme is remembered after reload', (await page.getAttribute('html', 'data-theme')) === 'light');
  await page.click('.theme-btn');
  await page.goto(server.url); await page.keyboard.press('Tab');
  check('first Tab lands on "Zum Inhalt springen"', (await page.evaluate(() => document.activeElement.className)) === 'skip-link');
  const ext = requests.filter((u) => !u.startsWith(server.origin));
  check(`no request leaves the site except the download (${requests.length} requests, ${ext.length} external)`, ext.every((u) => /github\.com\/.*VeloxSetup\.exe$/.test(u)), ext.join(', '));
  check('film on the desktop: no console errors', errors.length === 0, errors.join(' | '));
  await ctx.close();
}

// ---- the film on the phone (the main target): touch, swipe, 3D at reduced pixel ratio, tap targets, no overflow
console.log('\nFilm on the phone (390x844 and 360x740)');
for (const v of [{ w: 390, h: 844, tag: 'm' }, { w: 360, h: 740, tag: 's' }]) {
  const { ctx, page, errors } = await newPage({ width: v.w, height: v.h, touch: true, dpr: 2 });
  const downloads = []; page.on('download', (d) => downloads.push(d.suggestedFilename()));
  await page.goto(server.url); await glReady(page); await page.waitForTimeout(3300);
  const info = await page.evaluate(() => ({ film: document.documentElement.classList.contains('film'), dpr: window.__velox3d.renderer.getPixelRatio(), q: window.__velox3d.stats.quality, total: document.documentElement.scrollHeight, sw: document.documentElement.scrollWidth, mobile: window.__velox3d.renderer.capabilities.maxVertexUniforms > 0 }));
  check(`phone ${v.w}: the film runs (not a degraded fallback), 3D pixel ratio capped at ${info.dpr.toFixed(2)} (device ratio 2)`, info.film && info.dpr <= 1.26 && info.sw <= v.w);
  // every chapter: no horizontal scroll, tap targets >= 44 px, nothing of the content outside the screen; screenshots
  const spots = v.tag === 'm' ? [[0, 0], [1, 0], [1, 0.5], [2, 0], [3, 0], [3, 0.5], [4, 0], [5, 0], [6, 0], [7, 0]] : [[0, 0], [2, 0], [5, 0], [7, 0]];
  const smallAll = [], outside = [];
  for (const [i, fr] of spots) {
    await film(page, i, fr, 1000);
    if (SHOTS) await page.screenshot({ path: path.join(shotDir, `film-${v.tag}-${IDS[i]}${fr ? '-cut' : ''}.jpg`), type: 'jpeg', quality: 66 });
    if (fr === 0) {
      const r = await page.evaluate(() => {
        const live = document.querySelector('[data-scene].is-live'), W = innerWidth, H = document.getElementById('stage').clientHeight;
        const els = [...live.querySelectorAll('button, a, [role="slider"]'), ...document.querySelectorAll('.topbar button, .topbar a, .hud-seg')].filter((e) => { const b = e.getBoundingClientRect(); return b.width > 0 && b.height > 0 && getComputedStyle(e).visibility !== 'hidden'; });
        const small = els.filter((e) => { const b = e.getBoundingClientRect(); return b.height < 43.5 || b.width < 43.5; }).map((e) => (e.className || e.tagName) + ' ' + Math.round(e.getBoundingClientRect().width) + 'x' + Math.round(e.getBoundingClientRect().height));
        const out = [...live.querySelectorAll('.ttl, .line, .widget, .widget *')].filter((e) => { const b = e.getBoundingClientRect(); return b.width > 0 && (b.left < -1 || b.right > W + 1 || b.bottom > H + 1 || b.top < -1); }).map((e) => e.className || e.tagName);
        return { small, out };
      });
      if (r.small.length) smallAll.push(IDS[i] + ': ' + r.small.join(', '));
      if (r.out.length) outside.push(IDS[i] + ': ' + [...new Set(r.out)].join(', '));
    }
  }
  check(`phone ${v.w}: every control is at least 44 x 44 px (tap targets)`, smallAll.length === 0, smallAll.join(' | '));
  check(`phone ${v.w}: headline, line and toy stay on the screen in every chapter`, outside.length === 0, outside.join(' | '));
  const sw = await page.evaluate(() => document.documentElement.scrollWidth);
  check(`phone ${v.w}: no horizontal scroll (${sw})`, sw <= v.w);
  check(`phone ${v.w}: safe-area insets and svh are used (viewport-fit=cover, env(safe-area-inset-*), 100svh)`, /viewport-fit=cover/.test(index) && /safe-area-inset-bottom/.test(read(path.join(site, 'assets/css/film.css'))) && /100svh/.test(read(path.join(site, 'assets/css/film.css'))));
  if (v.tag === 'm') {
    // swipe left / right with a real touch gesture (CDP): next / previous chapter
    const cdp = await ctx.newCDPSession(page);
    const swipe = async (x0, y0, x1, y1) => { await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: x0, y: y0 }] }); for (let i = 1; i <= 6; i++) { await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: x0 + ((x1 - x0) * i) / 6, y: y0 + ((y1 - y0) * i) / 6 }] }); await page.waitForTimeout(16); } await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); };
    await film(page, 2, 0, 700);
    await swipe(330, 300, 60, 310); await page.waitForTimeout(2000);
    check('phone: swiping left jumps to the next chapter (Doktor)', (await sceneState(page)).idx === 3, JSON.stringify(await sceneState(page)));
    await swipe(60, 300, 330, 310); await page.waitForTimeout(2000);
    check('phone: swiping right jumps back (Gaming Lab)', (await sceneState(page)).idx === 2);
    const y0 = await page.evaluate(() => scrollY); await swipe(200, 500, 205, 250); await page.waitForTimeout(900);
    check('phone: a vertical swipe still scrolls the page normally', (await page.evaluate(() => scrollY)) > y0 + 100);
    // scrub the curve with a finger: horizontal drag on the graph must not change the chapter
    await film(page, 2, 0, 700);
    const lb = await page.locator('#lab .lab-canvas').boundingBox();
    await swipe(lb.x + 20, lb.y + lb.height / 2, lb.x + lb.width - 20, lb.y + lb.height / 2); await page.waitForTimeout(600);
    check('phone: dragging a finger over the graph scrubs it and does NOT swipe away', (await sceneState(page)).idx === 2 && +(await page.getAttribute('#lab .lab-canvas', 'aria-valuenow')) > 80);
    // tap on the background throws sparks
    await film(page, 0, 0, 700);
    const b0 = await page.evaluate(() => window.__velox3d.stats.bursts);
    await page.touchscreen.tap(200, 250); await page.waitForTimeout(200);
    check('phone: a tap anywhere in the hero ignites sparks at the finger', (await page.evaluate(() => window.__velox3d.stats.bursts)) > b0);
    // touch: tapping a swatch / a module / a game works
    await film(page, 5, 0, 800); await page.locator('#farben .swatch[data-id="blutmond"]').tap(); await page.waitForTimeout(900);
    check('phone: tapping a colour dot recolours the whole page', (await page.evaluate(() => document.documentElement.dataset.accent)) === 'blutmond');
    await page.evaluate(() => localStorage.removeItem('velox.site.accent')); await page.locator('#farben .swatch[data-id="signal"]').tap();
    await film(page, 4, 0, 800); await page.locator('#pakete [data-mod="clean"]').tap(); await page.waitForTimeout(500);
    check('phone: tapping a module stacks a block', (await page.textContent('#pakete [data-stack-count]')) === '1' && (await page.evaluate(() => window.__velox3d.blockCount)) === 1);
    // the charge button with a finger: hold 0.75 s
    await film(page, 7, 0, 900);
    const cb = await page.locator('#download [data-charge]').boundingBox(), cx = cb.x + cb.width / 2, cy = cb.y + cb.height / 2;
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: cx, y: cy }] }); await page.waitForTimeout(800);
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); await page.waitForTimeout(800);
    check(`phone: holding the big button with a finger for 0.6 s starts the download (${downloads.length})`, downloads.length === 1);
    await page.waitForTimeout(4800);
    await page.touchscreen.tap(cx, cy); await page.waitForTimeout(800);
    check(`phone: a plain tap on the button downloads as well (${downloads.length})`, downloads.length === 2);
  }
  check(`phone ${v.w}: no console errors`, errors.length === 0, errors.slice(0, 3).join(' | '));
  await ctx.close();
}

// ---- desktop: a screenshot at several scroll positions (LOOK at them)
console.log('\nFilm screenshots (desktop)');
{
  const { ctx, page, errors } = await newPage({ width: 1440, height: 900 });
  await page.goto(server.url); await glReady(page); await page.waitForTimeout(3300);
  let n = 0;
  for (let i = 0; i < 8; i++) for (const fr of (i === 7 ? [0] : [0, 0.5])) { await film(page, i, fr, 900); if (SHOTS) await page.screenshot({ path: path.join(shotDir, `film-d-${IDS[i]}${fr ? '-cut' : ''}.jpg`), type: 'jpeg', quality: 66 }); n++; }
  check(`desktop: ${n} scroll positions rendered (chapters at rest and mid-cut), no console errors`, errors.length === 0, errors.slice(0, 3).join(' | '));
  // light design: the film follows the theme
  await page.evaluate(() => document.querySelector('.theme-btn').click()); await film(page, 1, 0, 1500);
  if (SHOTS) await page.screenshot({ path: path.join(shotDir, 'film-d-light-tuner.jpg'), type: 'jpeg', quality: 66 });
  await film(page, 4, 0, 1200); if (SHOTS) await page.screenshot({ path: path.join(shotDir, 'film-d-light-pakete.jpg'), type: 'jpeg', quality: 66 });
  await film(page, 0, 0, 1200); if (SHOTS) await page.screenshot({ path: path.join(shotDir, 'film-d-light-hero.jpg'), type: 'jpeg', quality: 66 });
  const lightShot = (await page.screenshot({ clip: { x: 640, y: 700, width: 80, height: 80 } })).toString('base64');
  const lightOk = await page.evaluate(async (b64) => { const im = new Image(); im.src = 'data:image/png;base64,' + b64; await im.decode(); const t = document.createElement('canvas'); t.width = 40; t.height = 40; const g = t.getContext('2d'); g.drawImage(im, 0, 0, 40, 40); const d = g.getImageData(0, 0, 40, 40).data; let s = 0; for (let i = 0; i < d.length; i += 4) s += d[i] + d[i + 1] + d[i + 2]; return s / (d.length / 4) / 3; }, lightShot);
  check(`light design: the 3D ground turns light (mean brightness ${Math.round(lightOk)} of 255)`, lightOk > 150);
  check('light design: no console errors', errors.length === 0, errors.slice(0, 3).join(' | '));
  await ctx.close();
}
{ // performance: frame pacing of the scene while scrolling (software GL here, so only a sanity bound)
  const { ctx, page } = await newPage({ width: 1440, height: 900 });
  await page.goto(server.url); await glReady(page);
  const m = await page.evaluate(async () => { let frames = 0; const t0 = performance.now(); await new Promise((res) => { const f = () => { frames++; if (performance.now() - t0 < 1500) requestAnimationFrame(f); else res(); }; requestAnimationFrame(f); }); const r = window.__velox3d.renderer; return { frames, dpr: r.getPixelRatio(), calls: r.info.render.calls, points: r.info.render.points, tris: r.info.render.triangles }; });
  check(`scene runs (${m.frames} frames in 1.5 s with software WebGL), pixel ratio capped (${m.dpr}), few draw calls (${m.calls})`, m.frames > 3 && m.dpr <= 1.6 && m.calls < 30);
  await ctx.close();
}

// ---- fallbacks: no WebGL, no JavaScript, reduced motion
console.log('\nFallbacks');
{ // no WebGL: the film still runs (DOM kinetics, HUD, toys), the poster stays
  const { ctx, page, errors } = await newPage({ width: 1440, height: 900 });
  await page.addInitScript(() => { const o = HTMLCanvasElement.prototype.getContext; HTMLCanvasElement.prototype.getContext = function (t, ...a) { if (/webgl/.test(t)) return null; return o.call(this, t, ...a); }; });
  await page.goto(server.url); await page.waitForTimeout(1500);
  check('no WebGL: html.no-gl, no 3D scene, the poster image stays and is loaded', await page.evaluate(() => { const i = document.querySelector('.poster img'); return document.documentElement.classList.contains('no-gl') && !document.documentElement.classList.contains('gl-ready') && getComputedStyle(document.querySelector('.poster')).display === 'block' && i.complete && i.naturalWidth > 0; }));
  check('no WebGL: the scroll film, HUD and toys still work', await page.evaluate(async () => { const f = window.__veloxFilm; const g = f.geo(); window.scrollTo({ top: g.rest[4], behavior: 'instant' }); await new Promise((r) => setTimeout(r, 900)); document.querySelector('#pakete [data-mod="clean"]').click(); return f.index === 4 && document.querySelector('#pakete [data-stack-count]').textContent === '1' && document.querySelector('.hud-name').textContent.includes('Pakete'); }));
  check('no WebGL: no console errors', errors.length === 0, errors.join(' | '));
  if (SHOTS) { await page.evaluate(() => window.scrollTo({ top: 0, behavior: 'instant' })); await page.waitForTimeout(900); await page.screenshot({ path: path.join(shotDir, 'index-nogl-1440.jpg'), type: 'jpeg', quality: 70 }); }
  await ctx.close();
}
{ // no JavaScript at all
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, javaScriptEnabled: false });
  const page = await ctx.newPage(); await page.goto(server.url);
  const vis = await page.$$eval('.scene .ttl, .scene .line', (els) => els.length === 16 && els.every((e) => getComputedStyle(e).display !== 'none' && getComputedStyle(e).visibility !== 'hidden' && getComputedStyle(e).opacity === '1'));
  check('without JavaScript every chapter shows its headline and line (16 texts)', vis);
  check('without JavaScript: poster shown, plain flow (no sticky stage), toys hidden, the download link is there', await page.evaluate(() => getComputedStyle(document.querySelector('.poster')).opacity === '1' && getComputedStyle(document.getElementById('stage')).position !== 'sticky' && ['.tuner', '.lab', '.pakete', '.rewind'].every((s) => getComputedStyle(document.querySelector(s)).display === 'none') && /VeloxSetup\.exe$/.test(document.querySelector('[data-charge]').href)));
  if (SHOTS) await page.screenshot({ path: path.join(shotDir, 'index-nojs-390-full.png'), fullPage: true });
  await ctx.close();
}
{ // reduced motion: a simple readable page with the same copy; toys still work (instantly)
  const { ctx, page, errors } = await newPage({ width: 390, height: 844, reduced: true, touch: true });
  const reqs = []; page.on('request', (r) => reqs.push(r.url()));
  await page.goto(server.url); await page.waitForTimeout(1500);
  const r = await page.evaluate(() => ({ film: document.documentElement.classList.contains('film'), canvas: !!document.getElementById('film-canvas'), hud: !!document.querySelector('.hud'), pos: getComputedStyle(document.getElementById('stage')).position, poster: getComputedStyle(document.querySelector('.poster')).opacity, op: getComputedStyle(document.querySelector('#tuner .line')).opacity, sound: document.getElementById('film-sound').hidden, h: document.documentElement.scrollHeight }));
  check('reduced motion: no scroll film, no sticky stage, no canvas, no HUD; poster shown; plain readable page', !r.film && !r.canvas && !r.hud && r.pos !== 'sticky' && r.poster === '1' && r.op === '1' && r.sound, JSON.stringify(r));
  check('reduced motion: three.js is never even downloaded', !reqs.some((u) => /three\.module|scene\.js/.test(u)));
  await page.click('#tuner [data-game="GTA V"]'); await page.waitForTimeout(300);
  check('reduced motion: the KI-Tuner demo still works, without animation', await page.evaluate(() => document.querySelector('#tuner [data-step="2"]').classList.contains('is-done') && +document.querySelector('#tuner [data-bar="1"]').style.getPropertyValue('--bw') > 0));
  await page.click('#farben .swatch[data-id="eis"]'); await page.waitForTimeout(200);
  check('reduced motion: a colour tap recolours the page', (await page.evaluate(() => document.documentElement.dataset.accent)) === 'eis');
  await page.evaluate(() => localStorage.removeItem('velox.site.accent'));
  check('reduced motion: no console errors', errors.length === 0, errors.join(' | '));
  if (SHOTS) { await page.screenshot({ path: path.join(shotDir, 'index-reduced-390.jpg'), type: 'jpeg', quality: 70 }); await page.screenshot({ path: path.join(shotDir, 'index-reduced-390-full.jpg'), type: 'jpeg', quality: 60, fullPage: true }); }
  await ctx.close();
}
{ // the film at 390 px with the pointer settings of a desktop (narrow window): still no overflow
  const { ctx, page, errors } = await newPage({ width: 700, height: 600 });
  await page.goto(server.url); await glReady(page); await page.waitForTimeout(1500);
  const sw = await page.evaluate(() => document.documentElement.scrollWidth);
  check(`narrow desktop window (700x600): no horizontal scroll (${sw}), no errors`, sw <= 700 && errors.length === 0);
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
