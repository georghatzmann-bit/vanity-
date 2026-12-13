// VELOX website tests (Playwright + Chromium, no install needed - uses the global module).
//   node website/tests/site-test.mjs            all checks + screenshots in website/tests/screenshots/
//   node website/tests/site-test.mjs --no-shots checks only
// Serves website/ like GitHub Pages does (under /vanity-/, 404.html for unknown paths).
//
// VELOX 4 site (same identity as 3: "Zitrus auf Tinte"): six scenes at most, a text diet, product demos that really work (mouse, touch,
// keyboard) and whose texts are the app's real ones (data/ is the truth: tweaks, boost effects, BIOS goals, the menu of register.json),
// mobile first, fallbacks (no JavaScript, reduced motion, no WebGL), no external requests, brand copies in sync with brand/.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import zlib from 'node:zlib';
import { execFileSync } from 'node:child_process';
import { loadPlaywright, startServer, site, app, here, SAMPLE_FRAGMENT } from './lib.mjs';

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
const walk = (d) => fs.readdirSync(d, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? walk(path.join(d, e.name)) : [path.join(d, e.name)]));
const words = (s) => (s.replace(/\s+/g, ' ').trim().match(/[^\s]+/g) || []).length;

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
  check(`${p}: lang="de", viewport-fit=cover, v3 brand files linked (no brand-v2)`, /<html lang="de"/.test(html) && /viewport-fit=cover/.test(html) && html.includes('brand/themes.css') && !html.includes('brand-v2'));
  check(`${p}: no emoji used as icons`, !/[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]/u.test(html.replace(/[✓–—„“”’·→←↓]/g, '')));
}

// brand: the website carries a byte-identical copy of the kit (tools/sync-brand.mjs); the frozen 2.x kit is gone
const sh = (script, args = []) => { try { execFileSync(process.execPath, [path.join(app, script), ...args], { stdio: 'pipe' }); return true; } catch (e) { return false; } };
check('tools/sync-brand.mjs --check: all brand copies (also website/brand/) identical to brand/', sh('tools/sync-brand.mjs', ['--check']));
check('brand/tools/check-copies.mjs: every brand/ copy byte-identical, no stale 2.x files', sh('brand/tools/check-copies.mjs'));
const BRAND_NEEDED = ['tokens.css', 'themes.css', 'fonts.css', 'tokens-app.css', 'font-bricolage.woff2', 'font-hanken.woff2', 'OFL-Bricolage-Grotesque.txt', 'OFL-Hanken-Grotesk.txt', 'mark.svg', 'wordmark.svg', 'app-icon.svg'];
check('website/brand/ holds the v3 kit incl. both fonts and their OFL licences', BRAND_NEEDED.every((f) => fs.existsSync(path.join(site, 'brand', f)) && sha(path.join(site, 'brand', f)) === sha(path.join(app, 'brand', f))), BRAND_NEEDED.filter((f) => !fs.existsSync(path.join(site, 'brand', f))).join(','));
check('the frozen 2.x kit (website/brand-v2) is removed and nothing references it', !fs.existsSync(path.join(site, 'brand-v2')) && !walk(site).filter((f) => !f.includes(`${path.sep}tests${path.sep}`) && !f.includes('vendor') && /\.(html|css|js|mjs|json|md)$/.test(f)).some((f) => /brand-v2/.test(read(f)) && !/README\.md$/.test(f)));
check('fonts are self-hosted: no @font-face or font URL outside brand/', !walk(path.join(site, 'assets/css')).some((f) => /@font-face|fonts\.g(oogleapis|static)/.test(read(f))));
const MARK_D = [...read(path.join(app, 'brand/mark.svg')).matchAll(/<path d="([^"]+)"/g)].map((m) => m[1]);
const WORD_D = [...read(path.join(app, 'brand/wordmark.svg')).matchAll(/<path[^>]* d="([^"]+)"/g)].map((m) => m[1]);
const indexHtml = read(path.join(site, 'index.html'));
check('hero mark and closing mark in index.html use the exact paths of brand/mark.svg', MARK_D.length === 2 && MARK_D.every((d) => indexHtml.split(`d="${d}"`).length - 1 >= 2));
check('the 3D logo (assets/js/logo3d.js) extrudes the exact paths of brand/mark.svg', (() => { const j = read(path.join(site, 'assets/js/logo3d.js')); return j.includes(`MARK_BODY = '${MARK_D[0]}'`) && j.includes(`MARK_TIP = '${MARK_D[1]}'`); })());
check('the inline wordmark in every page header is brand/wordmark.svg', PAGES.every((p) => WORD_D.every((d) => read(path.join(site, p)).includes(`d="${d}"`))));

// BIOS texts are a copy of data/bios/recommendations.json
const recSrc = path.join(app, 'data/bios/recommendations.json'), recDst = path.join(site, 'assets/data/bios/recommendations.json');
check('assets/data/bios/recommendations.json is a copy of data/bios/recommendations.json',
  fs.existsSync(recSrc) && fs.existsSync(recDst) && sha(recSrc) === sha(recDst), 'copy it again: cp data/bios/recommendations.json website/assets/data/bios/');
// VELOX 4.2: the optional BIOS goals Claude Code may preselect live in their own file (not in recommendations.json, which is mirrored for the phone page);
// the phone page keeps a byte-identical copy and knows their codes (ps, fp, pa) when a newer app sends them
const goalSrc = path.join(app, 'data/bios/optional-goals.json'), goalDst = path.join(site, 'assets/data/bios/optional-goals.json');
check('assets/data/bios/optional-goals.json is a byte-identical copy of data/bios/optional-goals.json', fs.existsSync(goalSrc) && fs.existsSync(goalDst) && sha(goalSrc) === sha(goalDst), 'copy it again: cp data/bios/optional-goals.json website/assets/data/bios/');
const optGoals = JSON.parse(read(goalSrc)), recData = JSON.parse(read(recSrc));
{
  const taken = new Set([...recData.items, ...recData.warnings, ...recData.games].map((x) => x.code));
  const codes = optGoals.optional.map((g) => g.code);
  check(`optional-goals.json: every optional goal has a code (${codes.join(', ')}), a title, a level text, a reason and steps - and no code clashes with recommendations.json`,
    optGoals.optional.length >= 3 && optGoals.optional.every((g) => g.code && g.title && g.levelText && g.why && g.steps && optGoals.levels.includes(g.level)) && new Set(codes).size === codes.length && codes.every((c) => !taken.has(c)));
}

// version, download link: config.js is the one place; the HTML fallbacks and VERSION agree
const cfgSrc = read(path.join(site, 'assets/js/config.js'));
const cfgVersion = (cfgSrc.match(/version:\s*'([^']+)'/) || [])[1];
const cfgDownload = (cfgSrc.match(/download:\s*'([^']+)'/) || [])[1];
const appVersion = read(path.join(app, 'VERSION')).trim();
check(`config.js version (${cfgVersion}) = velox-tweaker/VERSION (${appVersion})`, cfgVersion === appVersion);
const faq = read(path.join(site, 'faq.html'));
for (const [name, html] of [['index.html', indexHtml], ['faq.html', faq]]) {
  const versions = [...html.matchAll(/data-velox="version">([^<]+)</g)].map((m) => m[1]);
  check(`${name}: version fallbacks match config.js`, versions.length > 0 && versions.every((v) => v === cfgVersion), versions.join(','));
  const links = [...html.matchAll(/href="([^"]+)" data-velox="download"/g)].map((m) => m[1]);
  check(`${name}: download links match config.js (${links.length})`, links.length >= 2 && links.every((h) => h === cfgDownload));
}
check('download link points at dist/VeloxSetup.exe of this repo', /github\.com\/georghatzmann-bit\/vanity-\/raw\/.+\/velox-tweaker\/dist\/VeloxSetup\.exe$/.test(cfgDownload || ''));
const latest = (faq.match(/class="release latest[^"]*">\s*<div class="release-meta"><span class="ver">([^<]+)</) || [])[1];
check(`faq.html: the "latest" changelog entry (${latest}) = current version`, latest === cfgVersion);
{ // the changelog: the latest entry is the released version with a date; VELOX 4 may stand above it as ONE honest "Demnächst" entry
  const semver = (v) => v.split('.').map(Number).reduce((a, n) => a * 1000 + n, 0);
  const upcoming = [...faq.matchAll(/class="release upcoming">\s*<div class="release-meta"><span class="ver">([^<]+)<\/span><span class="tag-up">Demnächst<\/span>/g)].map((m) => m[1]);
  check('faq.html: the latest changelog entry is the released version and has a date', new RegExp(`class="release latest">\\s*<div class="release-meta"><span class="ver">${cfgVersion.replace(/\./g, '\\.')}</span><time datetime="\\d{4}-\\d{2}-\\d{2}">`).test(faq));
  check('faq.html: at most one "upcoming" entry; it is newer than the released version and says honestly that it is not released yet', (faq.match(/class="release upcoming"/g) || []).length === upcoming.length && upcoming.length <= 1 && upcoming.every((v) => semver(v) > semver(cfgVersion)) && (upcoming.length === 0 || /Noch nicht veröffentlicht/.test(faq)), upcoming.join(','));
  { // the changelog stays short to read: the newest versions are open, 3.x and older fold into one <details> (still on the page)
  const log = (faq.match(/<ol class="changelog">[\s\S]*?<\/ol>/) || [''])[0], older = (faq.match(/<details class="older">[\s\S]*?<\/details>/) || [''])[0];
  const open = [...log.matchAll(/<span class="ver">([^<]+)</g)].map((m) => m[1]), folded = [...older.matchAll(/<span class="ver">([^<]+)</g)].map((m) => m[1]);
  check(`faq.html: the changelog shows ${open.length} versions open (${open.join(', ')}); ${folded.length} older ones are folded into <details class="older"> and none is lost`, open.length >= 2 && open.length <= 4 && folded.length >= 8 && folded.at(-1) === '1.1.0' && /<summary>/.test(older) && [...open, ...folded].every((v, i, a) => i === 0 || semver(v) < semver(a[i - 1])), open.join(',') + ' | ' + folded.join(','));
}
check('faq.html: VELOX 4 is in the changelog - announced as the upcoming entry until it is released, then as a dated release entry', upcoming.includes('4.0.0') || (semver(cfgVersion) >= semver('4.0.0') && /<span class="ver">4\.0\.0<\/span><time datetime="\d{4}-\d{2}-\d{2}">/.test(faq)));
}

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
check(`"${cats} Kategorien" on faq.html = data/categories.json`, faq.includes(cats + ' Kategorien'));
check('stats.json is generated from data/ and brand/ (tools/build-stats.mjs --check)', sh('website/tools/build-stats.mjs', ['--check']));
const stats = JSON.parse(read(path.join(site, 'assets/data/stats.json')));
const gameCount = fs.readdirSync(path.join(app, 'data/tuner/games')).filter((f) => f.endsWith('.json')).length;
check('stats.json numbers = data/ (tweaks, games, 8 themes incl. Nacht and Tag)', stats.catalog.tweaks === truth.tweaks && stats.tuner.games === gameCount && stats.themes.length === 8 && stats.themes.some((t) => t.id === 'tag'));
for (const [key, val] of [['games', stats.tuner.games], ['families', stats.games.families], ['themes', stats.themes.length]]) {
  const shown = [...faq.matchAll(new RegExp(`data-count="${key}">(\\d+)<`, 'g'))].map((m) => +m[1]);
  check(`number "${key}" on faq.html = stats.json (${val})`, shown.length > 0 && shown.every((n) => n === val), shown.join(','));
}
const unesc = (t) => t.replace(/&quot;/g, '"').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');
const RISK_WORD = { safe: 'Sicher', moderate: 'Mittel' };
check('index.html: the Tweak count in the "Erweitert" list = data/', new RegExp(`data-count="tweaks">${truth.tweaks}<`).test(indexHtml));
{ // the six rows of the "Erweitert" list are real catalog entries, with their real risk
  const rows = [...indexHtml.matchAll(/<li class="trow" data-name="[^"]*"><div class="tr-main"><p class="tr-name">([^<]+)<\/p><span class="risk risk-(safe|mid)">/g)].map((m) => [unesc(m[1]), m[2] === 'safe' ? 'safe' : 'moderate']);
  const want = stats.profiDemo.map((t) => [t.name, t.risk]);
  check('index.html: the "Erweitert" list rows are real catalog tweaks with their real risk level', rows.length === 6 && JSON.stringify(rows) === JSON.stringify(want), JSON.stringify(rows));
}
{ // the plan demo (scene Wege): every row is a real tweak, the automatic way really is part of the package it names
  const pd = stats.planDemo;
  const lists = [...indexHtml.matchAll(/<ul class="prows" data-plan="([a-z]+)"[^>]*>([\s\S]*?)<\/ul>/g)].map((m) => [m[1], [...m[2].matchAll(/<li class="prow" data-name="[^"]*"><p class="tr-name">([^<]+)<\/p><span class="risk risk-(safe|mid)">/g)].map((r) => [unesc(r[1]), r[2] === 'safe' ? 'safe' : 'moderate'])]);
  const want = [['paket', pd.paket.rows], ...pd.wishes.map((w) => [w.key, w.rows]), ['ki', pd.ki.rows]].map(([k, rows]) => [k, rows.map((t) => [t.name, t.risk])]);
  check('index.html: the plan demo previews (Paket, three wishes, KI) list exactly the real catalog tweaks and risks of tools/build-stats.mjs', JSON.stringify(lists) === JSON.stringify(want) && lists.every(([, r]) => r.length === 3), JSON.stringify(lists.map((l) => l[0])));
  const preset = presetList.find((p) => p.id === pd.paket.preset);
  check(`index.html: the "automatisch passend" rows are all part of the package they name (${pd.paket.preset})`, preset && pd.paket.rows.every((t) => preset.ids.includes(t.id)));
  check('index.html: the wishes and the KI question of the demo are the texts of build-stats.mjs', pd.wishes.every((w) => indexHtml.includes(`data-wish="${w.key}">${w.label}<`)) && indexHtml.includes(`<p class="bubble bubble-q">${pd.ki.question}</p>`));
  check('index.html: the three ways are named Paket, Wunsch, KI fragen', ['Paket', 'Wunsch', 'KI fragen'].every((n) => new RegExp(`data-way-set="[a-z]+"[^>]*>${n}<`).test(indexHtml)));
}
{ // the game boost demo: the effect texts are word for word data/games/boost.json; the games and families are real
  const boost = JSON.parse(read(path.join(app, 'data/games/boost.json')));
  const fam = JSON.parse(read(path.join(app, 'data/games/families.json')));
  const esc = (t) => t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const effects = ['priority', 'gpu', 'fso'].map((id) => boost.effects.find((e) => e.id === id));
  const srcTitle = (e) => boost.sources.find((x) => x.id === e.sources[0]).title;
  check('index.html: "Warum, Preis, Risiko, Quelle" show the effects of data/games/boost.json word for word (label, why, tradeoff, risk, source)', effects.every((e) => indexHtml.includes(`<p class="bw-h">${esc(e.label)}</p>`) && indexHtml.includes(esc(e.why)) && indexHtml.includes(esc(e.tradeoff)) && indexHtml.includes(`Quelle: ${esc(srcTitle(e))}`) && new RegExp(`${RISK_WORD[e.risk]}</span><span class="bw-src">Quelle: ${srcTitle(e).replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}`).test(indexHtml)), effects.map((e) => e.id).join(','));
  const tiles = [...indexHtml.matchAll(/data-game="([^"]+)" data-family="([^"]+)"/g)].map((m) => [unesc(m[1]), unesc(m[2])]);
  check('index.html: the game tiles name real engine families of data/games/families.json (FiveM = RAGE, CS2 = Source, Retrac = Unreal)', JSON.stringify(tiles) === JSON.stringify([['FiveM', 'RAGE (Rockstar)'], ['Counter-Strike 2', 'Source Engine'], ['Fortnite – Retrac', 'Unreal Engine']]) && tiles.every(([, f]) => fam.families.some((x) => x.name === f)), JSON.stringify(tiles));
  check('index.html: the Retrac tile uses the season label the detection really produces ("Kapitel 2 · Season 2")', Object.values(fam.variants.seasons.fortnite).includes('Kapitel 2 · Season 2') && indexHtml.includes('Kapitel 2 · Season 2 · ohne Store erkannt'));
}
{ // the areas demo (scene Bereiche): the menu is data/register.json - same areas, same tabs, same order, same "Erweitert" tabs
  const reg = JSON.parse(read(path.join(app, 'data/register.json')));
  const hubs = reg.hubs.filter((h) => !h.foot);
  const nav = [...indexHtml.matchAll(/<button class="ar-item"[^>]*data-area-set="([a-z]+)"[^>]*><svg[^>]*><use[^>]*\/><\/svg><span>([^<]+)<\/span>/g)].map((m) => [m[1], m[2]]);
  check(`index.html: the demo menu lists the app's ${hubs.length} areas (register.json) in order`, JSON.stringify(nav) === JSON.stringify(hubs.map((h) => [h.id, h.label])), JSON.stringify(nav));
  const panels = [...indexHtml.matchAll(/<section class="ar-panel"[^>]*data-area="([a-z]+)"[\s\S]*?<div class="ar-tabs"[^>]*>([\s\S]*?)<\/div>/g)].map((m) => [m[1], [...m[2].matchAll(/<button class="ar-tab( ar-adv-tab)?"[^>]*data-tab="([a-z-]+)"[^>]*>([^<]+)<\/button>/g)].map((t) => [t[2], unesc(t[3]), !!t[1]])]);
  const wantPanels = hubs.map((h) => [h.id, h.pages.map((pg) => [pg.id, pg.label, !!pg.advanced])]);
  check('index.html: every demo area shows the app\'s tabs in order, and the ones behind "Erweitert" are marked so', JSON.stringify(panels) === JSON.stringify(wantPanels), JSON.stringify(panels.slice(0, 2)));
  check('index.html: the sidebar of the demo has at most 8 areas and each area at most 3 tabs without "Erweitert" (the app\'s own budget, core/Register.ps1)', nav.length <= 8 && panels.every(([, t]) => t.filter((x) => !x[2]).length <= 3));
  const biosGoals = JSON.parse(read(path.join(app, 'data/bios/vendor-settings.json')));
  const rows = [...indexHtml.matchAll(/<li class="bl-row" data-g="(ok|todo)"><p class="tr-name">([^<]+)<\/p>/g)].map((m) => unesc(m[2]));
  check('index.html: the BIOS card lists goals VELOX really can set (data/bios/vendor-settings.json), by their titles', rows.length === 5 && rows.every((t) => biosGoals.goals.some((g) => g.title === t)) && stats.biosDemo.map((g) => g.title).join('|') === rows.join('|'), rows.join(' | '));
  const writable = stats.bios.writableVendors.map((v) => v.split(/[ /]/)[0]), readOnly = stats.bios.readOnlyVendors.filter((v) => v !== 'dein PC');
  check('index.html: BIOS honesty - VELOX writes only on Dell, HP, Lenovo and only reads on ASUS, MSI, Gigabyte, ASRock (as in vendor-settings.json)', JSON.stringify(writable) === JSON.stringify(['Dell', 'HP', 'Lenovo']) && JSON.stringify(readOnly) === JSON.stringify(['ASUS', 'MSI', 'Gigabyte', 'ASRock']) && indexHtml.includes('Dell · HP · Lenovo') && indexHtml.includes('ASUS · MSI · Gigabyte · ASRock'));
}
const themeIds = stats.themes.map((t) => t.id);
check('index.html: seven colour chips = the app themes without Tag (Zitrus, Lagune, Koralle, Bernstein, Eis, Flieder, Graphit)', JSON.stringify([...indexHtml.matchAll(/data-theme-chip="([a-z]+)"/g)].map((m) => m[1])) === JSON.stringify(themeIds.filter((t) => t !== 'tag')));

// no made-up social proof, no FPS promises
for (const [name, html] of [['index.html', indexHtml], ['faq.html', faq]]) {
  check(`${name}: no testimonials, ratings, follower counts or prices`, !/(bewertung|sterne|★|follower|kunden sagen|testimonial|€\s*\d|\d+[,.]\d\d\s*€|trustpilot|paypal)/.test(html.toLowerCase()));
  check(`${name}: no FPS promises (no "+NN% FPS" or "NN FPS mehr")`, !/\+\s*\d+\s*%?\s*fps|\d+\s*fps\s*mehr/i.test(html));
  check(`${name}: none of the AI-sounding phrases (entfessle, revolutionier, nahtlos, next level, game-changer)`, !/entfessle|revolutionier|nahtlos|next level|game-?changer|in der heutigen/i.test(html));
}

// VELOX 4 words: the retired VELOX 3 words and claims are gone (the old changelog entries keep their history)
{
  const faqNow = faq.replace(/<section class="section" id="changelog"[\s\S]*?<\/section>/, '');
  const biosPage = read(path.join(site, 'bios.html'));
  const RETIRED = /Profi-Modus|Profi-Ansicht|Einfach\/Profi|Einfach oder Profi|Einfach\. Oder Profi|\bPreset|Gaming Lab|VELOX 3\b|Sicherungen|BIOS-Optimierer|KI-Optimierer|Mehr Kontrolle/;
  for (const [name, html] of [['index.html', indexHtml], ['faq.html (outside the changelog)', faqNow], ['bios.html', biosPage]]) check(`${name}: none of the retired words (Profi-Modus, Einfach/Profi, Preset, Gaming Lab, VELOX 3, Sicherungen, BIOS-Optimierer, KI-Optimierer)`, !RETIRED.test(html), (html.match(RETIRED) || [])[0]);
  check('index.html: no "Einfach und Profi" at all; faq.html names it once, in the question that says it is gone', !/Einfach und Profi/.test(indexHtml) && (faqNow.match(/Einfach und Profi/g) || []).length === 1 && /Gibt es noch Einfach und Profi\?[\s\S]{0,200}Nein/.test(faqNow));
  check('no page claims VELOX never touches the BIOS (it can, on Dell, HP and Lenovo, with one confirmation)', ![indexHtml, faq, biosPage].some((h) => /ändert nichts im BIOS|BIOS nie selbst|nie etwas im BIOS|Einstellen musst du es trotzdem selbst/.test(h)));
  // VELOX 4.1: the BIOS story is "almost automatic" on ASUS, MSI, Gigabyte, ASRock - and says exactly where the user still acts (data/bios/board-flash.json is the truth)
  const flash = JSON.parse(read(path.join(app, 'data/bios/board-flash.json')));
  check('faq.html: BIOS update on ASUS/MSI/Gigabyte/ASRock is told as it is - finds the version (ASUS itself, the others via the download folder), USB stick, BIOS-Plan with menu paths, 2-3 keys, check afterwards, and VELOX still never flashes itself',
    ['fast automatisch', 'BIOS-Plan', 'Menüpfad', 'USB-Stick', 'Download-Ordner', '2–3 Tasten', 'prüft VELOX die neue Version nach', 'VELOX flasht nie selbst'].every((t) => faqNow.includes(t)) && /bei ASUS findet es sie selbst/.test(faqNow));
  // VELOX 4.2 (data/bios/optional-goals.json + core/BiosPlan.ps1 Test-VxBiosManualGoal are the truth): what Claude Code may preselect and what never happens
  {
    const lim = optGoals.limits, biosPlanPs = read(path.join(app, 'core/BiosPlan.ps1')), aiPs = read(path.join(app, 'core/AiAnalyze.ps1'));
    const item = (faqNow.match(/<summary>Was wählt Claude Code im BIOS vor – und was nie\?[\s\S]*?<\/details>/) || [''])[0].replace(/<[^>]+>/g, ' ');
    const PICK = { 'ram-profile': 'RAM-Profil 1 (XMP/EXPO)', rebar: 'Resizable BAR mit Above 4G Decoding', 'pbo-standard': 'Precision Boost Overdrive auf „Auto“', 'power-auto': 'C-States auf „Auto“', 'gpu-pcie': 'PCIe-Geschwindigkeit der Grafikkarte auf „Auto“', 'fan-profile': 'Lüfterprofil „Standard“', 'intel-baseline': 'Baseline' };
    const NEVER = { 'power-limits': 'Leistungsgrenzen', 'mem-timings': 'RAM-Timings', 'amd-pbo': 'Curve-Optimizer', 'x3d-locked': 'Takte', 'fan-curve': 'Lüfterkurven' };
    const mapped = (map, ids) => ids.every((id) => map[id] !== undefined);
    check('faq.html: the answer "Was wählt Claude Code im BIOS vor" names every preselected goal of optional-goals.json (a new goal in the data makes this fail until the page says it)', item.length > 400 && mapped(PICK, lim ? optGoals.standardPreselect : []) && optGoals.standardPreselect.every((id) => item.replace(/\s+/g, ' ').includes(PICK[id].replace(/^RAM-Profil 1 \(XMP\/EXPO\)$/, 'RAM-Profil 1'))), optGoals.standardPreselect.filter((id) => !PICK[id] || !item.replace(/\s+/g, ' ').includes(PICK[id])).join(','));
    check('faq.html: Secure Boot and TPM only ON and only when an anti-cheat needs them (preselectWhenNeeded, neverOffGoals, antiCheatPattern of the data)',
      JSON.stringify(optGoals.preselectWhenNeeded) === JSON.stringify(['secure-boot', 'tpm']) && JSON.stringify(lim.neverOffGoals) === JSON.stringify(['secure-boot', 'tpm']) && /Secure Boot und TPM gibt es nur zum\s+Einschalten/.test(item.replace(/\s+/g, ' ')) && /Anti-Cheat/.test(item) && /valorant/i.test(lim.antiCheatPattern) && /faceit/i.test(lim.antiCheatPattern) && /Valorant oder FACEIT/.test(item));
    check('faq.html: the "never" list covers every hard limit of the data (manual ids, voltages and clocks, off levels of Secure Boot / TPM) - and only vendor levels (Auto, Standard, an) are preselected',
      mapped(NEVER, lim.manualIds) && lim.manualIds.every((id) => item.includes(NEVER[id])) && /Spannungen/.test(item) && /Multiplikatoren und BCLK/.test(item) && /Abschalten von Secure Boot oder TPM/.test(item) && JSON.stringify(optGoals.levels) === JSON.stringify(['on', 'auto', 'standard']) && faqNow.includes('„Auto“, „Standard“, „an“'));
    check('faq.html: "only a hint, never preselected" names goals the data marks hintOnly (and none of the preselected ones)',
      ['dual-channel', 'ftpm-stutter', 'fast-boot'].every((id) => optGoals.hintOnly.includes(id) && !optGoals.standardPreselect.includes(id)) && /Dual-Channel/.test(item) && /fTPM/.test(item) && /Schnellstart/.test(item));
    check('core/BiosPlan.ps1 and core/AiAnalyze.ps1 still enforce the limits the pages promise (Test-VxBiosManualGoal, Test-VxBiosSwitchOff, optional-goals.json)', /function Test-VxBiosManualGoal/.test(biosPlanPs) && /function Test-VxBiosSwitchOff/.test(biosPlanPs) && /optional-goals\.json/.test(biosPlanPs) && /Test-VxBiosManualGoal/.test(aiPs));
    check('faq.html Sicherheit + index.html: "Im BIOS nie eigene Werte" and the BIOS card line say the same limits (no voltages, clocks, timings, fan curves; vendor levels only)',
      /<h3>Im BIOS nie eigene Werte<\/h3><p>Spannungen, Takte, RAM-Timings, Leistungsgrenzen über dem Herstellerwert, eigene Lüfterkurven und das Abschalten von Secure Boot oder TPM fasst VELOX nie automatisch an/.test(faqNow) && /class="fine bl-opt">Claude Code wählt zusätzliche Ziele nur auf Herstellerstufen vor[^<]*Spannungen, Takte, Timings und Lüfterkurven fasst VELOX nie an/.test(indexHtml));
    check('"Alles vorbereiten" is told the way the app does it (file officially or from the download folder, one stick with one erase tick, list with menu paths, restart with a countdown you can cancel, check afterwards; Dell/HP/Lenovo in one pass with one confirmation) and the 2-3 keys stay',
      ['Alles vorbereiten', 'Download-Ordner', 'genau einen Haken', 'Countdown, den du abbrechen kannst', 'prüft VELOX von allein nach', '2–3 Tasten', 'in einem Durchgang'].every((t) => faqNow.includes(t)) && /Datei, Stick, Liste mit Menüpfaden, Neustart ins BIOS, Nachprüfung/.test(faqNow) && /Countdown zum Abbrechen/.test(indexHtml) && /alle passenden Punkte in einem Durchgang/.test(indexHtml));
    check('faq.html: the changelog entry 4.2.0 (released 11 Dec 2026, a dated entry, no "Demnächst") tells the BIOS story (Alles vorbereiten, one pass on Dell/HP/Lenovo, vendor levels, the never list)', /<span class="ver">4\.2\.0<\/span><time datetime="2026-12-11">11\. Dezember 2026<\/time>[\s\S]*?Alles vorbereiten[\s\S]*?Dell, HP und Lenovo: alle passenden Ziele in einem Durchgang[\s\S]*?Nie: manuelle Spannungen und Takte/.test(faq) && !/Noch nicht veröffentlicht/.test(faq));
  }
  // VELOX 4.2 PC-Doktor repariert (data/doctor/fixes.json + data/tweaks/repair.json are the truth): "Alles beheben", preselection, never-lists, the optional automatic run
  {
    const fx = JSON.parse(read(path.join(app, 'data/doctor/fixes.json'))).fixes, rep = JSON.parse(read(path.join(app, 'data/tweaks/repair.json'))), repList = Array.isArray(rep) ? rep : rep.tweaks;
    const ans = (faqNow.match(/<summary>Kann der PC-Doktor Probleme auch beheben\?[\s\S]*?<\/details>/) || [''])[0].replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ');
    const all = Object.entries(fx), pre = all.filter(([, f]) => f.preselect), auto = all.filter(([, f]) => f.auto);
    check('data/doctor/fixes.json: what is preselected is safe, short and needs no restart; what is automatic also deletes nothing - the promises of the FAQ hold', pre.length >= 5 && pre.every(([, f]) => f.risk === 'safe' && !f.long && !f.reboot) && auto.length >= 2 && auto.every(([, f]) => f.risk === 'safe' && !f.deletes && !f.reboot && !f.long && f.preselect), pre.filter(([, f]) => f.risk !== 'safe' || f.long || f.reboot).map(([k]) => k).join(','));
    const PRE = { 'free-space': 'Platz schaffen', 'defender-signatures': 'Virendefinitionen aktualisieren', 'firewall-on': 'Firewall', 'defender-realtime': 'Echtzeitschutz', trim: 'TRIM', 'time-sync': 'Uhrzeit' }, LONG = { 'system-files': 'Systemdateien prüfen', 'update-repair': 'Windows Update zurücksetzen', 'disk-check-boot': 'CHKDSK beim nächsten Neustart' };
    check('faq.html: "Kann der PC-Doktor Probleme auch beheben?" names ticked repairs that really are preselected in the data and the long or tricky ones that are not (DISM + SFC with its real duration, Windows Update reset, CHKDSK at restart)',
      Object.keys(PRE).every((id) => fx[id] && fx[id].preselect && ans.includes(PRE[id])) && Object.keys(LONG).every((id) => fx[id] && !fx[id].preselect && (fx[id].long || fx[id].reboot) && ans.includes(LONG[id])) && ans.includes(fx['system-files'].duration.replace(' Min.', ' Minuten')) && fx['system-files'].items.map((i) => i.id).join() === 'repair.dism-restorehealth,repair.sfc' && /DISM und SFC/.test(ans), ans.slice(0, 120));
    check('faq.html + index.html: the Doctor changed - "Untersuchen ändert nichts, Beheben nur nach deiner Bestätigung", a preview with reason, risk, duration and restart, Vorher/Nachher, undo - and the old "the Doktor only reads" is gone',
      /Untersuchen ändert nichts, Beheben nur nach deiner Bestätigung/.test(ans) && ['Grund', 'Risiko', 'Dauer', 'Neustart', 'Vorher und Nachher', 'nächste Aktion', 'Alles rückgängig', 'Nicht rückgängig'].every((t) => ans.includes(t)) && indexHtml.includes('„Alles beheben“ zeigt erst die Vorschau') && ![indexHtml, faq].some((h) => /Doktor (liest nur|ändert nichts)|PC-Doktor (liest nur|ändert nichts)/.test(h)));
    const revers = all.filter(([, f]) => f.reversible).map(([, f]) => f.label);
    check('faq.html: what the answer calls undoable (Schnellstart, Autostart entries) is reversible in the data, and "Nicht rückgängig" is true for the deleting repairs', fx['fast-startup-off'].reversible && fx['startup-updaters'].reversible && fx['startup-launchers'].reversible && /Schnellstart oder Autostart-Einträge/.test(ans) && all.filter(([, f]) => f.deletes).every(([, f]) => !f.reversible) && revers.length >= 3);
    const ids = all.flatMap(([, f]) => f.items.map((i) => i.id)), byId = Object.fromEntries(repList.map((t) => [t.id, t]));
    const scripts = JSON.stringify(repList.map((t) => t.actions));
    check('data: the Doctor never installs drivers, cleans the registry or touches the BIOS - no fix item names any of that, only documented Windows tools (DISM, SFC, CHKDSK, Defender) and catalog ids; every repair id used exists', !ids.some((id) => /driver|registry|bios|reg-?clean/i.test(id)) && ids.filter((id) => id.startsWith('repair.')).every((id) => byId[id]) && ['dism', 'sfc', 'chkdsk', 'defender'].every((w) => new RegExp(w, 'i').test(scripts)) && !/pnputil|Install-Package|Install-Driver|reg(edit)?\.exe (add|delete)/i.test(scripts) && /Treiber installieren/.test(ans) && /Registry-Cleaner/.test(ans) && /DISM, SFC, CHKDSK, Defender-Befehle/.test(ans));
    check('faq.html: the optional automatic run is told as the app has it - off by default, only small safe repairs, never deletes, restarts, installs drivers or changes the BIOS, what needs administrator rights waits (data: auto repairs are safe/no delete/no restart; maintenance default autofix false)',
      /standardmäßig aus/.test(ans) && /Doktor prüft regelmäßig und behebt Sicheres automatisch/.test(ans) && /nie Dateien, startet nie neu, installiert nie Treiber und ändert kein BIOS/.test(ans) && /Administratorrechte braucht, wartet/.test(ans) && /autofix\s*=\s*\$false/.test(read(path.join(app, 'core/Maintenance.ps1'))) && auto.every(([, f]) => !f.deletes && !f.reboot));
    check('faq.html: "Der Doktor" hardware problems and drivers have no repair in the data (manual text with next step) and the FAQ says so', ['disk-failing', 'gpu-driver-old', 'drivers-problem'].every((k) => JSON.parse(read(path.join(app, 'data/doctor/fixes.json'))).manual[k]) && /Hardware-Probleme wie eine kaputte SSD kann er nicht beheben/.test(ans) && /Link zum Hersteller/.test(ans));
    check('faq.html: the changelog entry 4.2.0 also tells the Doctor (Alles beheben, preview first, only on request for long ones, undo, optional automatic run)', /<span class="ver">4\.2\.0<\/span><time datetime="2026-12-11">11\. Dezember 2026<\/time>[\s\S]*?PC-Doktor repariert: „Alles beheben“[\s\S]*?standardmäßig aus/.test(faq));
    check('faq.html: the changelog entry 4.2.0 also tells its intro, the contrast and the bug fixes - honestly (a dated entry; since 4.2.1 no longer the latest)', /<li class="release">\s*<div class="release-meta"><span class="ver">4\.2\.0<\/span><time datetime="2026-12-11">[\s\S]*?Neues Startbild[\s\S]*?Kontrast AA[\s\S]*?kleine Fehler behoben/.test(faq) && (faq.match(/class="release latest"/g) || []).length === 1);
    check('faq.html: the changelog entry 4.2.3 is the latest, dated, short: BIOS page tidied, BIOS download more automatic, its own area BIOS, one click on the vendor page, VELOX never flashes', /<li class="release latest">\s*<div class="release-meta"><span class="ver">4\.2\.3<\/span><time datetime="2026-12-13">13\. Dezember 2026<\/time>[\s\S]*?BIOS-Seite aufgeräumt, BIOS-Download automatischer[\s\S]*?eigener Bereich[\s\S]*?einmal auf Download[\s\S]*?nur im BIOS, mit deiner Bestätigung/.test(faq));
    check('faq.html: the changelog entry 4.2.2 (a dated entry since 4.2.3) is short: the intro as in the first draft, its own short version, all colours in full sharpness', /<li class="release">\s*<div class="release-meta"><span class="ver">4\.2\.2<\/span><time datetime="2026-12-11">11\. Dezember 2026<\/time>[\s\S]*?Intro wie im ersten Entwurf, eigene Kurzfassung, alle Farben in voller Schärfe/.test(faq));
    check('faq.html: the changelog entry 4.2.1 (a dated entry since 4.2.2) is short: "Neues Intro" - the poster "Raster", the cut of the tip, no light, all eight themes, each clip once in the installer', /<li class="release">\s*<div class="release-meta"><span class="ver">4\.2\.1<\/span><time datetime="2026-12-11">11\. Dezember 2026<\/time>[\s\S]*?Neues Intro[\s\S]*?„Raster“[\s\S]*?Spitze des V[\s\S]*?ohne Licht[\s\S]*?acht Farbthemen[\s\S]*?nur noch einmal im Installer/.test(faq));
  }
  check('faq.html: the four flash tools VELOX names exist in data/bios/board-flash.json (EZ Flash, M-Flash, Q-Flash, Instant Flash) and the sources say ASUS is the one with a confirmed finder',
    ['EZ Flash', 'M-FLASH', 'Q-Flash', 'Instant Flash'].every((n) => JSON.stringify(flash.vendors).includes(n)) && flash.vendors.asus.feed.confirmed === true && ['msi', 'gigabyte', 'asrock'].every((v) => flash.vendors[v].feed.confirmed === false) && !/MSI, Gigabyte und ASRock (suchen|finden) die Version selbst/.test(faqNow));
  check('index.html: the BIOS card says honestly what the read-only boards get now (menu path, restart into the BIOS, check afterwards, USB stick) and still no flashing by VELOX',
    /Menüpfad/.test(indexHtml) && /USB-Stick/.test(indexHtml) && /Geflasht wird immer im BIOS, mit deiner Bestätigung/.test(indexHtml) && /Mit Claude Code macht VELOX das fast von allein/.test(indexHtml) && indexHtml.includes('Ein BIOS selbst flashen.'));
  // VELOX 4.1: the package "Maximum" and its risk row - a risky switch is never preselected in any package, and the pages say so without the old absolute "in no package"
  const presetsJson = JSON.parse(read(path.join(app, 'data/presets.json'))), maxPreset = presetsJson.presets.find((x) => x.id === 'maximum');
  check('faq.html + index.html: package "Maximum" is explained as it is in data/presets.json (builds on Esport, Desktop only, a separate switched-off risk row "Noch mehr, mit Risiko")',
    !!maxPreset && maxPreset.extends === 'competitive' && !!maxPreset.optional && faqNow.includes('Maximum – alles rausholen') && faqNow.includes('Noch mehr, mit Risiko') && faqNow.includes('nur für Desktop-PCs') && indexHtml.includes('Maximum'));
  check('faq.html: no page still says risky tweaks are "in keinem Paket" without the Maximum risk row (the claim is "nie vorgewählt")', !/in keinem Paket und/.test(faqNow) && faqNow.includes('in keinem Paket vorgewählt'));
  // "Dein Plan": the number of steps and the order come from data/roadmap/roadmap.json (maxSteps, kinds by weight)
  const rm = JSON.parse(read(path.join(app, 'data/roadmap/roadmap.json'))), rmOrder = Object.entries(rm.kinds).sort((a, b) => b[1].weight - a[1].weight).map((e) => e[0]);
  check('faq.html: "Dein Plan" is explained as it is in data/roadmap/roadmap.json (up to six steps, first Fremd-Tweaks zurücksetzen, then aufräumen, then optimieren; nothing without a click, skippable, the question mark brings it back)',
    rm.settings.maxSteps === 6 && rmOrder.slice(0, 3).join(',') === 'detweak,cleanup,package' && ['„Dein Plan“', 'bis zu sechs Schritte', 'erst Fremd-Tweaks zurücksetzen, dann den PC aufräumen, dann optimieren', 'Nichts davon passiert ohne deinen Klick', 'Fragezeichen'].every((t) => faqNow.includes(t)) && !/höchstens fünf Schritte/.test(faq), rmOrder.join(','));
  // VELOX 4.1 H5: what needs Claude Code is the table in core/AiGate.ps1 - the pages say exactly that and promise nothing else
  const gate = read(path.join(app, 'core/AiGate.ps1')), gateJobs = [...gate.matchAll(/jobs = @\(([^)]*)\)/g)].flatMap((m) => [...m[1].matchAll(/'([^']+)'/g)].map((x) => x[1]));
  check('core/AiGate.ps1: the locked jobs are the BIOS automation, the KI-Analyse, "KI optimiert" and the KI-Tuner - and never Rückgängig, Pakete, Aufräumen, Doktor, Netzwerk, Spiele-Boost, BIOS-Plan (what the FAQ lists as free)',
    ['bios-settings-apply', 'bios-update-apply', 'bios-usb-prepare', 'bios-tool-open', 'ai-analyze', 'ai-analyze-apply', 'ai', 'game-auto', 'tuner-research', 'tuner-apply'].every((j) => gateJobs.includes(j)) && !gateJobs.some((j) => /revert|undo|^apply$|plan-preview|^bios-plan$|game-boost|clean|doctor|net-|detweak|assistant/.test(j)), gateJobs.join(','));
  const ccFaq = (faq.match(/<details id="claude-code">[\s\S]*?<\/details>/) || [''])[0];
  check('faq.html: "Was braucht Claude Code – und was ist frei?" names the locked features (KI-Analyse, KI optimiert, KI-Spiel-Tuner, BIOS-Automatik) and the free ones (Schalter, Pakete, Maximum, Rückgängig, Aufräumen, PC-Doktor, Netzwerk, Spiele-Boost, BIOS-Plan, Frag VELOX) and says undo is never locked',
    ['KI-Analyse', '„KI optimiert“', 'KI-Spiel-Tuner', 'BIOS-Automatik', 'Schalter', 'Maximum', 'Rückgängig', 'Aufräumen', 'PC-Doktor', 'Netzwerk', 'Spiele-Boost', 'BIOS-Plan', 'Frag VELOX', 'nie gesperrt'].every((t) => ccFaq.includes(t)));
  check('faq.html + index.html: no page still promises the automatic KI features without Claude Code (BIOS automation, "KI optimiert", KI-Analyse) - the old "KI-Plan aus deinen Worten" and "Online-KI (Claude oder Groq)" wording is gone, the privacy answer names Claude Code on your PC',
    !/KI-Plan aus deinen Worten/.test(indexHtml) && !/Mit einer Online-KI \(Claude oder Groq\)/.test(faqNow) && faqNow.includes('Claude Code auf deinem PC') && /braucht <strong>Claude Code<\/strong>/.test(faqNow) && indexHtml.includes('Mit Claude Code zusätzlich KI-Analyse und BIOS-Automatik') && indexHtml.includes('braucht Claude Code auf deinem PC'));
  check('faq.html: the 4.1.0 changelog says BIOS almost automatic only WITH Claude Code, the Claude-Code unlock and the new start picture without "3D"', /BIOS fast automatisch – mit Claude Code/.test(faq) && /Claude-Code-Freischaltung/.test(faq) && /feine Lichtlinie/.test(faq) && !/3D/.test(faqNow));
  check('faq.html answers the BIOS questions honestly (only Dell, HP, Lenovo write; ASUS, MSI, Gigabyte, ASRock only read; official sources; pre-checks; one confirmation; VELOX never flashes itself)', ['Nur auf Dell, HP und Lenovo', 'ASUS, MSI, Gigabyte und ASRock', 'offiziellen Schnittstellen', 'offiziellen Quellen', 'Akku über 50 Prozent', 'VELOX flasht nie selbst', 'bestätigst einmal'].every((t) => faqNow.includes(t)));
  check('faq.html explains the 4.0 features without promises (three ways, Erweitert, Spiele-Boost, outside stores, KI optimiert, tempo without seconds, dots, tour)', ['Womit fange ich an?', 'Gibt es noch Einfach und Profi?', 'Was macht der Spiele-Boost genau?', 'außerhalb von Steam', 'Fortnite – Retrac (Kapitel 2 · Season 2)', 'nimmt automatisch zurück, wenn es schlechter wird', 'Sekundenzahlen nennen wir nicht', 'Was bedeuten die Punkte im Menü?', 'überspringen'].every((t) => faqNow.includes(t)) && !/\d+\s*(Sekunden|s)\b.*schneller|schneller als \d/i.test(faqNow));
  check('index.html names the product VELOX 4 (hero line, description) and the page keeps the download link of the one dist file', /VELOX 4, kostenlos für Windows 10 und 11/.test(indexHtml) && /name="description" content="VELOX 4 /.test(indexHtml));
  const shots = JSON.parse(read(path.join(site, 'assets/data/screens.json')));
  check('screens.json: every app screenshot is a VELOX 4 shot (alt text says VELOX 4, no VELOX 3)', Object.values(shots.shots).every((x) => /^VELOX 4 /.test(x.alt)));
}

// the visual rules of the identity are in the CSS: no gradients, no glow/shadows, no glass
const cssFiles = walk(path.join(site, 'assets/css')).filter((f) => f.endsWith('.css'));
const cssAll = cssFiles.map((f) => read(f).replace(/\/\*[\s\S]*?\*\//g, '')).join('\n');
check('CSS: no gradients, box-shadow, text-shadow, drop-shadow, backdrop-filter or filter: blur', !/gradient\(|box-shadow|text-shadow|drop-shadow|backdrop-filter|blur\(/.test(cssAll));
check('CSS: only the brand fonts (Bricolage Grotesque, Hanken Grotesk) through the brand variables, no Inter', !/\bInter\b/.test(cssAll));
check('CSS: svh units, safe-area insets and a reduced-motion path', /svh/.test(cssAll) && /safe-area-inset/.test(cssAll) && /prefers-reduced-motion/.test(cssAll));
check('CSS: no hard-coded hex colours in site.css, home.css, faq.css (colours come from the theme variables)', !/#[0-9a-fA-F]{3,8}\b/.test(['site.css', 'home.css', 'faq.css'].map((f) => read(path.join(site, 'assets/css', f)).replace(/\/\*[\s\S]*?\*\//g, '')).join('\n')));

// weight: images, own JavaScript, three.js lazy
const imgFiles = walk(path.join(site, 'assets/img'));
const bigImg = imgFiles.filter((f) => fs.statSync(f).size > 150 * 1024);
check('no single image over 150 KB', bigImg.length === 0, bigImg.map((f) => path.basename(f)).join(', '));
check(`images stay small (${Math.round(imgFiles.reduce((a, f) => a + fs.statSync(f).size, 0) / 1024)} KB in assets/img, budget 1500 KB)`, imgFiles.reduce((a, f) => a + fs.statSync(f).size, 0) < 1500 * 1024);
for (const t of themeIds) for (const v of ['1360', '2040', 'm']) check(`app screenshot start-${t}-${v}.webp exists, is webp, <= 150 KB`, (() => { const f = path.join(site, `assets/img/app/start-${t}-${v}.webp`); return fs.existsSync(f) && read(f).slice(0, 4) === 'RIFF' && fs.statSync(f).size <= 150 * 1024; })());
{
  const manifest = JSON.parse(read(path.join(site, 'assets/data/screens.json')));
  const files = Object.values(manifest.shots).flatMap((s) => s.files);
  check(`screens.json lists only files that exist (${files.length})`, files.length > 0 && files.every((f) => fs.existsSync(path.join(site, f))));
  check('screens.json app version is a real VELOX version', /^\d+\.\d+\.\d+$/.test(manifest.app));
}
const three = path.join(site, 'assets/vendor/three');
check('three.js r170 is vendored with its MIT license, no CDN', fs.existsSync(path.join(three, 'three.module.min.js')) && /MIT License/.test(read(path.join(three, 'LICENSE'))) && /Copyright 2010-2024 Three\.js Authors/.test(read(path.join(three, 'three.module.min.js')).slice(0, 300)) && /three\.js r170/.test(read(path.join(three, 'three.module.min.js')).slice(0, 600)));
// the vendored file is a tree-shaken build (only what logo3d.js uses): every THREE.<name> it uses must be exported
{
  const bundle = read(path.join(three, 'three.module.min.js')), exported = ((bundle.match(/export\s*\{([^}]*)\}\s*;?\s*$/) || [])[1] || '').split(',').map((x) => (x.split(' as ')[1] || x).trim());
  const used = [...new Set([...read(path.join(site, 'assets/js/logo3d.js')).matchAll(/THREE\.([A-Za-z0-9]+)/g)].map((m) => m[1]))];
  check(`three.js bundle exports everything logo3d.js uses (${used.length} names)`, used.length > 0 && used.every((n) => exported.includes(n)), used.filter((n) => !exported.includes(n)).join(','));
}
const ownJs = walk(path.join(site, 'assets/js')).filter((f) => f.endsWith('.js'));
const gz = ownJs.reduce((a, f) => a + zlib.gzipSync(fs.readFileSync(f)).length, 0);
check(`own JavaScript is small (${(gz / 1024).toFixed(1)} KB gzipped, budget 250 KB, three.js excluded)`, gz < 250 * 1024);
check('no import from a CDN or any http(s) URL', !ownJs.some((f) => /import\s[^;]*from\s*['"]https?:|import\(\s*['"]https?:/.test(read(f))));
const homeJs = read(path.join(site, 'assets/js/home.js'));
check('three.js is lazy: home.js has no static import; only logo3d.js (loaded after the first paint) imports three', !/^import /m.test(homeJs) && /import\('\.\/logo3d\.js'\)/.test(homeJs) && /^import \* as THREE from '\.\.\/vendor\/three\/three\.module\.min\.js'/m.test(read(path.join(site, 'assets/js/logo3d.js'))));
check('the film scripts of 2.x are gone (no assets/js/film, no film.css, accents.css)', !fs.existsSync(path.join(site, 'assets/js/film')) && !fs.existsSync(path.join(site, 'assets/css/film.css')) && !fs.existsSync(path.join(site, 'assets/css/accents.css')));

// ---- structure: at most six scenes, one headline + one line each (text diet)
const SCENES = ['hero', 'wege', 'boost', 'bereiche', 'ehrlich', 'laden'];
{
  const ids = [...indexHtml.matchAll(/<section class="scene[^"]*" id="([a-z]+)" data-scene/g)].map((m) => m[1]);
  check(`index.html has exactly the six scenes ${SCENES.join(', ')} (and no seventh)`, JSON.stringify(ids) === JSON.stringify(SCENES), ids.join(','));
  check('index.html: one <h1> (hero), one <h2> per other scene', (indexHtml.match(/<h1[\s>]/g) || []).length === 1 && (indexHtml.match(/<h2[\s>]/g) || []).length === 5);
  check('index.html carries no FAQ, table, changelog, price list or feature grid', !/<table|<details|id="faq"|id="changelog"|id="vergleich"|grid-3|card-icon/.test(indexHtml));
}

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
async function newPage({ width, height, theme = 'zitrus', reduced = false, dpr = 1, touch = false, js = true, noGL = false, config = null }) {
  const ctx = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: dpr, reducedMotion: reduced ? 'reduce' : 'no-preference', hasTouch: touch, isMobile: touch, javaScriptEnabled: js });
  await ctx.addInitScript(({ t, gl }) => {
    try { if (!sessionStorage.getItem('__t')) { localStorage.setItem('velox.site.theme', t); sessionStorage.setItem('__t', '1'); } } catch (e) { /* ignore */ }
    if (gl) { const o = HTMLCanvasElement.prototype.getContext; HTMLCanvasElement.prototype.getContext = function (type, ...a) { return /webgl/i.test(type) ? null : o.call(this, type, ...a); }; }
  }, { t: theme, gl: noGL });
  const requests = [], downloads = [];
  // the only request that may leave the site is the download itself - answered here as a file
  await ctx.route(/github\.com\/.*VeloxSetup\.exe/, (route) => { downloads.push(route.request().url()); route.fulfill({ status: 200, headers: { 'content-type': 'application/octet-stream', 'content-disposition': 'attachment; filename="VeloxSetup.exe"' }, body: 'MZ-test' }); });
  if (config) await ctx.route('**/assets/js/config.js', (route) => route.fulfill({ status: 200, contentType: 'text/javascript', body: config }));
  const page = await ctx.newPage();
  page.on('request', (r) => requests.push(r.url()));
  const errors = [];
  watch(page, errors);
  return { ctx, page, errors, requests, downloads };
}
const SAMPLE = 'bios.html#' + SAMPLE_FRAGMENT;
const logoReady = (page) => page.waitForFunction(() => window.__veloxLogo === true, null, { timeout: 25000 });
// scroll the hero track to p (0..1)
const heroAt = async (page, p, wait = 900) => {
  await page.evaluate((p) => { const t = document.querySelector('[data-track]'), s = document.querySelector('[data-stage]'); const top = t.getBoundingClientRect().top + scrollY; window.scrollTo({ top: top + p * (t.offsetHeight - s.offsetHeight), behavior: 'instant' }); }, p);
  await page.waitForTimeout(wait);
};
const toScene = async (page, id, wait = 1200) => {
  await page.evaluate((id) => { const el = document.getElementById(id); window.scrollTo({ top: el.getBoundingClientRect().top + scrollY - 40, behavior: 'instant' }); }, id);
  await page.waitForTimeout(wait);
};
const settle = async (page) => {
  await page.evaluate(async () => { for (let y = 0; y < document.documentElement.scrollHeight; y += 400) { window.scrollTo({ top: y, behavior: 'instant' }); await new Promise((r) => setTimeout(r, 25)); } window.scrollTo({ top: 0, behavior: 'instant' }); });
  await page.waitForTimeout(600);
};
const shot = async (page, name, opts = {}) => { if (SHOTS) await page.screenshot({ path: path.join(shotDir, name + '.png'), ...opts }); };

// ---- every page x 2 viewports x 2 themes: no console errors, no horizontal scroll, screenshots
console.log('\nPages (1440x900 and 390x844, Nacht and Tag)');
const VIEWS = [{ width: 1440, height: 900, tag: '1440' }, { width: 390, height: 844, tag: '390', touch: true }];
const PAGE_URLS = [
  ['index', 'index.html'], ['faq', 'faq.html'], ['bios', SAMPLE], ['bios-empty', 'bios.html'],
  ['impressum', 'impressum.html'], ['datenschutz', 'datenschutz.html'], ['404', 'does-not-exist'],
];
for (const [name, url] of PAGE_URLS) for (const v of VIEWS) for (const theme of ['zitrus', 'tag']) {
  const { ctx, page, errors } = await newPage({ ...v, theme });
  await page.goto(server.url + url, { waitUntil: 'load' });
  if (name === 'index') { await logoReady(page); await page.waitForTimeout(1500); }
  if (name.startsWith('bios')) await page.waitForSelector(name === 'bios' ? '#bios-app:not([hidden])' : '#bios-empty:not([hidden])');
  if (name !== 'index') await settle(page);
  const sw = await page.evaluate(() => document.documentElement.scrollWidth);
  const label = `${name} ${v.tag} ${theme}`;
  check(`${label}: no console errors`, errors.length === 0, errors.slice(0, 4).join(' | '));
  check(`${label}: no horizontal scroll (${sw} <= ${v.width})`, sw <= v.width);
  check(`${label}: theme applied`, (await page.getAttribute('html', 'data-theme')) === theme);
  if (SHOTS && name !== 'index') {
    await shot(page, `${name}-${v.tag}-${theme}`);
    await shot(page, `${name}-${v.tag}-${theme}-full`, { fullPage: true });
  }
  await ctx.close();
}
{ // 360 px, the smallest supported width: every page, and the home page at every scene
  const { ctx, page, errors } = await newPage({ width: 360, height: 740, touch: true });
  for (const url of ['index.html', 'faq.html', SAMPLE, 'impressum.html']) {
    await page.goto(server.url + url); await page.waitForTimeout(url === 'index.html' ? 1500 : 600);
    if (url === 'index.html') {
      let worst = 0;
      for (const id of ['hero', ...SCENES.slice(1)]) { if (id === 'hero') await heroAt(page, 0.5, 300); else await toScene(page, id, 500); worst = Math.max(worst, await page.evaluate(() => document.documentElement.scrollWidth)); }
      check(`index.html at 360 px: no horizontal scroll in any scene (max ${worst})`, worst <= 360);
    } else { await settle(page); const sw = await page.evaluate(() => document.documentElement.scrollWidth); check(`${url.split('#')[0]} at 360 px: no horizontal scroll (${sw})`, sw <= 360); }
  }
  check('360 px: no console errors', errors.length === 0, errors.join(' | '));
  await ctx.close();
}

// ---- links: every internal link, image and script resolves; every #anchor exists
console.log('\nLinks');
{
  const { ctx, page } = await newPage({ width: 1440, height: 900 });
  const seen = new Set(), external = new Set();
  const bad = [];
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

// ---- home, desktop: structure, text diet, requests, lazy three.js, the pinned hero
console.log('\nHome on the desktop (1440x900)');
{
  const { ctx, page, errors, requests } = await newPage({ width: 1440, height: 900 });
  await page.goto(server.url, { waitUntil: 'load' });
  await logoReady(page); await page.waitForTimeout(800);
  const scenes = await page.$$eval('[data-scene]', (els) => els.map((e) => e.id));
  check(`six scenes in order (${scenes.join(', ')})`, JSON.stringify(scenes) === JSON.stringify(SCENES));
  const diet = await page.evaluate(() => [...document.querySelectorAll('[data-scene]')].map((s) => {
    const clone = s.cloneNode(true);
    clone.querySelectorAll('.mini, [data-demo], svg, canvas').forEach((n) => n.remove());   // the demos are product UI, not copy
    const wc = (t) => (t.replace(/\s+/g, ' ').trim().match(/\S+/g) || []).length;
    const h = s.querySelector('h1, h2');
    return { id: s.id, head: wc(h.textContent), line: wc((s.querySelector('.line') || { textContent: '' }).textContent), total: wc(clone.textContent), h2s: s.querySelectorAll('h1, h2').length };
  }));
  console.log('        words per scene (headline / line / whole scene without the demo UI): ' + diet.map((r) => `${r.id} ${r.head}/${r.line}/${r.total}`).join(' · '));
  check('every scene has exactly one headline of 2 to 5 words', diet.every((r) => r.h2s === 1 && r.head >= 2 && r.head <= 5), JSON.stringify(diet));
  check('every scene has one short line (at most 12 words)', diet.every((r) => r.line >= 1 && r.line <= 12));
  check('text diet: at most 40 words per scene (hero at most 24)', diet.every((r) => r.total <= (r.id === 'hero' ? 24 : 40)), JSON.stringify(diet.map((r) => [r.id, r.total])));
  check('hero: headline "Ein Klick. Dein PC, optimiert." and the download button', /Ein Klick\.\s+Dein PC, optimiert\./.test(await page.textContent('h1')) && /VELOX laden/.test(await page.textContent('#hero .btn-primary')));
  const bodyWords = await page.evaluate(() => { const c = document.body.cloneNode(true); c.querySelectorAll('.mini, [data-demo], svg, script, footer, header').forEach((n) => n.remove()); return (c.textContent.replace(/\s+/g, ' ').trim().match(/\S+/g) || []).length; });
  check(`the whole page's copy (without the demo UI) stays small (${bodyWords} words, budget 190)`, bodyWords <= 190);
  // requests: nothing leaves the site; three.js comes after the first paint
  const foreign = requests.filter((u) => !u.startsWith(server.origin));
  check('no request leaves the site (no fonts, no CDN, no analytics)', foreign.length === 0, foreign.join(' | '));
  const timing = await page.evaluate(() => {
    const fcp = (performance.getEntriesByName('first-contentful-paint')[0] || {}).startTime;
    const t = performance.getEntriesByType('resource').find((e) => /three\.module\.min\.js/.test(e.name));
    const lg = performance.getEntriesByType('resource').find((e) => /logo3d\.js/.test(e.name));
    const nav = performance.getEntriesByType('navigation')[0];
    return { fcp, three: t && t.startTime, logo: lg && lg.startTime, load: nav && nav.loadEventEnd };
  });
  check(`three.js loads lazily after the first paint (FCP ${Math.round(timing.fcp)} ms, three at ${Math.round(timing.three)} ms)`, timing.fcp > 0 && timing.three > timing.fcp && timing.logo > timing.fcp);
  check('errors: none on the home page', errors.length === 0, errors.slice(0, 3).join(' | '));
  // the pinned hero: the stage sticks while the track scrolls, copy fades, the window arrives
  const geo = await page.evaluate(() => { const t = document.querySelector('[data-track]'), s = document.querySelector('[data-stage]'); return { track: t.offsetHeight, stage: s.offsetHeight, vh: innerHeight }; });
  check(`hero is a pinned scroll scene (track ${geo.track}px, stage ${geo.stage}px = viewport)`, geo.track > geo.stage * 2.5 && Math.abs(geo.stage - geo.vh) <= 1);
  const frames = [];
  for (const p of [0, 0.3, 0.6, 1]) {
    await heroAt(page, p, 700);
    frames.push(await page.evaluate(() => { const s = document.querySelector('[data-stage]'); const cs = getComputedStyle(s); return { top: Math.round(s.getBoundingClientRect().top), co: +cs.getPropertyValue('--co'), wt: +cs.getPropertyValue('--wt'), win: document.querySelector('[data-window]').getBoundingClientRect().top }; }));
  }
  check('stage stays pinned at the top of the screen through the whole track', frames.every((f) => f.top === 0), JSON.stringify(frames));
  check('copy fades out (--co 1 -> 0) while the app window rises in (--wt 0 -> 1)', frames[0].co === 1 && frames[3].co === 0 && frames[0].wt === 0 && frames[3].wt >= 0.99 && frames[3].win < frames[0].win - 200, JSON.stringify(frames));
  check('the 3D logo is on (canvas visible) and the 2D mark steps aside', await page.evaluate(() => document.querySelector('[data-gl]').classList.contains('is-on') && document.querySelector('[data-mark]').classList.contains('is-off')));
  // the logo reacts to the scroll: the canvas differs between two positions
  await heroAt(page, 0, 700); const a = (await page.locator('[data-gl]').screenshot()).toString('base64');
  await heroAt(page, 0.2, 900); const b = (await page.locator('[data-gl]').screenshot()).toString('base64');
  check('the 3D logo changes with the scroll position (the cut slides, the camera moves)', a !== b);
  // screenshots: hero at four moments
  await heroAt(page, 0, 900); await shot(page, 'home-1440-1-hero');
  await heroAt(page, 0.25, 900); await shot(page, 'home-1440-1b-hero-cut');
  await heroAt(page, 0.55, 900); await shot(page, 'home-1440-1c-hero-window-rising');
  await heroAt(page, 1, 900); await shot(page, 'home-1440-1d-hero-window');
  for (const [id, n] of [['wege', '2-wege'], ['boost', '3-boost'], ['bereiche', '4-bereiche'], ['ehrlich', '5-ehrlich'], ['laden', '6-laden']]) {
    await toScene(page, id, 1400);
    await page.evaluate((id) => { const s = document.getElementById(id); const m = s.querySelector('.mini') || s; const r = m.getBoundingClientRect(); window.scrollBy(0, r.top + r.height / 2 - innerHeight / 2); }, id);
    await page.waitForTimeout(1000);
    await shot(page, `home-1440-${n}`);
  }
  await ctx.close();
}

// ---- features: Nacht/Tag switch and colour chips (mouse, touch and keyboard)
console.log('\nFeatures: Nacht/Tag, colour chips');
for (const mode of ['mouse', 'touch']) {
  const touch = mode === 'touch';
  const { ctx, page, errors } = await newPage(touch ? { width: 390, height: 844, touch: true } : { width: 1440, height: 900 });
  await page.goto(server.url); await page.waitForTimeout(1200);
  const press = async (sel) => (touch ? page.tap(sel) : page.click(sel));
  const theme = () => page.getAttribute('html', 'data-theme');
  const acc = () => page.evaluate(() => getComputedStyle(document.documentElement).getPropertyValue('--accent').trim().toLowerCase());
  const bgOf = () => page.evaluate(() => getComputedStyle(document.body).backgroundColor);
  check(`${mode}: starts in Nacht (zitrus), citrus accent, ink background`, (await theme()) === 'zitrus' && (await acc()) === '#d6f23e' && (await bgOf()) === 'rgb(9, 18, 15)');
  await press('.site-header [data-theme-toggle]');
  check(`${mode}: the Nacht/Tag switch turns the page to Tag (light, bone background)`, (await theme()) === 'tag' && (await page.getAttribute('.site-header [data-theme-toggle]', 'aria-checked')) === 'true' && (await bgOf()) === 'rgb(243, 241, 232)');
  await page.reload(); await page.waitForTimeout(600);
  check(`${mode}: Tag is remembered after a reload (no flash: set before paint)`, (await theme()) === 'tag');
  await press('.site-header [data-theme-toggle]');
  check(`${mode}: switching back returns to Nacht`, (await theme()) === 'zitrus');
  await toScene(page, 'laden', 900);
  await press('[data-theme-chip="lagune"]');
  check(`${mode}: chip Lagune recolours the page (accent #46d6d0) and is marked checked`, (await theme()) === 'lagune' && (await acc()) === '#46d6d0' && (await page.getAttribute('[data-theme-chip="lagune"]', 'aria-checked')) === 'true' && (await page.textContent('[data-theme-name]')) === 'Lagune');
  check(`${mode}: the hero screenshot follows the colour (start-lagune)`, /start-lagune/.test(await page.getAttribute('[data-shot]', 'src')) && /start-lagune-m/.test(await page.getAttribute('[data-shot-m]', 'srcset')));
  await page.waitForTimeout(500);   // the colour transition (200 ms) has run out
  const btnBg = await page.evaluate(() => getComputedStyle(document.querySelector('#hero .btn-primary')).backgroundColor);
  check(`${mode}: primary buttons take the new accent`, btnBg === 'rgb(70, 214, 208)', btnBg);
  await press('.site-header [data-theme-toggle]');
  check(`${mode}: Tag from a colour theme, then back, restores the colour (Lagune)`, (await theme()) === 'tag');
  await press('.site-header [data-theme-toggle]');
  check(`${mode}: ... back to Lagune`, (await theme()) === 'lagune');
  for (const id of ['koralle', 'bernstein', 'eis', 'flieder', 'graphit', 'zitrus']) { await press(`[data-theme-chip="${id}"]`); if ((await theme()) !== id) check(`${mode}: chip ${id}`, false); }
  check(`${mode}: all seven chips work`, (await theme()) === 'zitrus');
  if (!touch) {
    // keyboard: the switch is a real switch (Space/Enter), the chips are a radio group (arrows)
    await page.focus('.site-header [data-theme-toggle]'); await page.keyboard.press('Space');
    check('keyboard: Space on the Nacht/Tag switch', (await theme()) === 'tag');
    await page.keyboard.press('Enter');
    check('keyboard: Enter on the Nacht/Tag switch', (await theme()) === 'zitrus');
    await page.focus('[data-theme-chip="zitrus"]'); await page.keyboard.press('ArrowRight');
    check('keyboard: arrow keys move through the colour chips and select', (await theme()) === 'lagune' && (await page.evaluate(() => document.activeElement.getAttribute('data-theme-chip'))) === 'lagune');
    check('chips are a radiogroup with names (aria-label) for every colour', await page.$$eval('[data-theme-chip]', (els) => els.length === 7 && els.every((e) => e.getAttribute('role') === 'radio' && e.getAttribute('aria-label'))));
  }
  check(`${mode}: no console errors`, errors.length === 0, errors.join(' | '));
  await ctx.close();
}

// ---- features: the three product demos (mouse, touch, keyboard)
console.log('\nFeatures: Drei Wege, Spiele-Boost, Bereiche und Erweitert');
for (const mode of ['mouse', 'touch', 'keyboard']) {
  const touch = mode === 'touch';
  const { ctx, page, errors } = await newPage(touch ? { width: 390, height: 844, touch: true } : { width: 1440, height: 900 });
  await page.goto(server.url); await page.waitForTimeout(1200);
  const press = async (sel) => { if (mode === 'keyboard') { await page.focus(sel); await page.keyboard.press(sel.includes('role="switch"') || sel.includes('.tile') ? 'Space' : 'Enter'); } else if (touch) await page.tap(sel); else await page.click(sel); };
  const state = (sel, attr) => page.getAttribute(sel, attr);
  const arrow = async (sel, key) => { await page.focus(sel); await page.keyboard.press(key); };
  const visibleRows = (sel) => page.$$eval(sel, (e) => e.filter((r) => r.getBoundingClientRect().height > 0 && getComputedStyle(r).visibility !== 'hidden').length);

  // --- Drei Wege, ein Plan
  const PLAN = '[data-demo="plan"]';
  await toScene(page, 'wege', 900);
  check(`${mode}: demo "Drei Wege" starts idle in "Paket": three real tweaks in the preview, the one big button "PC optimieren"`, (await state(PLAN, 'data-state')) === 'idle' && (await state(PLAN, 'data-way')) === 'paket' && (await page.isVisible('[data-start]')) && (await visibleRows('.prows:not([hidden]) .prow')) === 3 && /PC optimieren/.test(await page.textContent('[data-start-label]')) && /Nichts passiert, bevor du bestätigst/.test(await page.textContent('.phase-idle')));
  await press('[data-start]');
  check(`${mode}: clicking the big button runs the flow (progress line, step text)`, (await state(PLAN, 'data-state')) === 'run' && (await page.isVisible('.run-line')) && /Wiederherstellungspunkt/.test(await page.textContent('[data-step]')));
  await page.waitForTimeout(1500);
  const mid = await page.evaluate(() => ({ step: document.querySelector('[data-step]').textContent, f: +getComputedStyle(document.querySelector('[data-fill]')).getPropertyValue('--f') }));
  check(`${mode}: the step name ticks through and the line fills (${mid.step}, ${mid.f})`, /Anpassungen anwenden/.test(mid.step) && mid.f > 0.3);
  await page.waitForFunction(() => document.querySelector('[data-demo="plan"]').dataset.state === 'done', null, { timeout: 8000 });
  check(`${mode}: ends with "Fertig. Neustart empfohlen.", a report line and "Alles rückgängig"; the status line updates`, /Fertig\. Neustart empfohlen/.test(await page.textContent('.phase-done')) && /Bericht: 3 Anpassungen/.test(await page.textContent('.phase-done')) && (await page.isVisible('[data-undo]')) && /Alles rückgängig/.test(await page.textContent('[data-undo]')) && (await page.textContent('[data-last]')) === 'gerade eben');
  check(`${mode}: the demo says it is a demo and changes nothing`, /Demo/.test(await page.textContent('#wege .demo-note')) && /Nichts wird geändert/.test(await page.textContent('#wege .demo-note')));
  await press('[data-undo]');
  check(`${mode}: "Alles rückgängig" returns to the preview`, (await state(PLAN, 'data-state')) === 'idle' && (await page.textContent('[data-last]')) === 'nie');
  // the second way: a wish in words
  if (mode === 'keyboard') await arrow('[data-way-set="paket"]', 'ArrowRight'); else await press('[data-way-set="wunsch"]');
  await page.waitForTimeout(400);
  check(`${mode}: "Wunsch" shows the text field and the wish chips; the primary button now says "Plan anwenden"`, (await state(PLAN, 'data-way')) === 'wunsch' && (await state('[data-way-set="wunsch"]', 'aria-checked')) === 'true' && (await page.isVisible('[data-wish-input]')) && (await page.$$eval('[data-wish]', (e) => e.length)) === 3 && /Plan anwenden/.test(await page.textContent('[data-start-label]')) && !(await page.isVisible('.bubble-q')));
  const first = await page.$eval('.prows:not([hidden])', (e) => e.dataset.plan);
  await press('[data-wish="werbung"]');
  const wishState = await page.evaluate(() => ({ plan: document.querySelector('.prows:not([hidden])').dataset.plan, text: document.querySelector('[data-wish-input]').value, rows: [...document.querySelectorAll('.prows:not([hidden]) .tr-name')].map((e) => e.textContent) }));
  check(`${mode}: a wish chip fills the field and swaps the preview for that wish (${first} -> ${wishState.plan}: ${wishState.rows.length} rows)`, wishState.plan === 'werbung' && /Windows nervt mit Werbung/.test(wishState.text) && wishState.rows.length === 3 && wishState.rows.every((r) => /Werbung|Vorschläge/.test(r)), JSON.stringify(wishState));
  if (mode !== 'keyboard') { await page.fill('[data-wish-input]', 'ruckel'); } else { await page.focus('[data-wish-input]'); await page.keyboard.press('Control+A'); await page.keyboard.type('ruckel'); }
  await page.waitForTimeout(150);
  check(`${mode}: typing your own words picks the closest plan ("ruckel" -> ruckelt)`, (await page.$eval('.prows:not([hidden])', (e) => e.dataset.plan)) === 'ruckelt');
  await press('[data-start]');
  await page.waitForFunction(() => document.querySelector('[data-demo="plan"]').dataset.state === 'done', null, { timeout: 8000 });
  check(`${mode}: a wish plan runs through to the report as well`, /Alles rückgängig/.test(await page.textContent('[data-undo]')));
  // the third way: ask the KI - it explains, the plan still goes through the same preview
  if (mode === 'keyboard') await arrow('[data-way-set="wunsch"]', 'ArrowRight'); else await press('[data-way-set="ki"]');
  await page.waitForTimeout(400);
  check(`${mode}: "KI fragen" shows a question and an answer; changing the way resets the flow to the preview`, (await state(PLAN, 'data-way')) === 'ki' && (await page.isVisible('.bubble-q')) && (await page.isVisible('.bubble-a')) && (await state(PLAN, 'data-state')) === 'idle' && (await page.$eval('.prows:not([hidden])', (e) => e.dataset.plan)) === 'ki' && (await page.textContent('[data-last]')) === 'nie');
  check(`${mode}: the three ways are a radiogroup and move their checked state`, (await state('[data-way-set="ki"]', 'aria-checked')) === 'true' && (await state('[data-way-set="paket"]', 'aria-checked')) === 'false' && (await state('[data-way-set="wunsch"]', 'aria-checked')) === 'false');
  if (mode !== 'keyboard') await press('[data-way-set="paket"]'); else { await arrow('[data-way-set="ki"]', 'ArrowRight'); }
  check(`${mode}: back to "Paket"`, (await state(PLAN, 'data-way')) === 'paket' && /PC optimieren/.test(await page.textContent('[data-start-label]')));

  // --- Spiele-Boost
  await toScene(page, 'boost', 900);
  const tiles = await page.$$eval('.tile', (els) => els.map((e) => e.dataset.game));
  check(`${mode}: three example games, one of them a version found outside a store (${tiles.join(', ')})`, tiles.length === 3 && tiles.includes('FiveM') && tiles.includes('Fortnite – Retrac'));
  await press('.tile[data-game="Counter-Strike 2"]');
  let t = await page.evaluate(() => ({ p: document.querySelector('.tile[data-game="Counter-Strike 2"]').getAttribute('aria-pressed'), badge: document.querySelector('.tile[data-game="Counter-Strike 2"] [data-badge]').textContent, s: document.querySelector('.boost-panel').dataset.s, title: document.querySelector('[data-bp-title]').textContent, note: document.querySelector('[data-bp-note]').textContent, other: document.querySelector('.tile[data-game="FiveM"]').getAttribute('aria-pressed'), fam: document.querySelector('[data-bp-fam]').textContent }));
  check(`${mode}: tapping a game boosts it (badge, engine family, honest wording "Gilt ab dem nächsten Start des Spiels.")`, t.p === 'true' && t.badge === 'Geboostet' && t.s === 'on' && /Counter-Strike 2 ist geboostet/.test(t.title) && t.note === 'Gilt ab dem nächsten Start des Spiels.' && t.other === 'false' && t.fam === 'Erkannt als: Source Engine', JSON.stringify(t));
  const rows = await page.$$eval('.bp-row', (els) => els.map((e) => e.textContent.replace(/\s+/g, ' ').trim()));
  check(`${mode}: before/after shows settings, never performance (${rows.join(' | ')})`, rows.length === 3 && rows.every((r) => !/fps|%|\bms\b/i.test(r)) && /Normal.*Hoch/.test(rows[0]));
  check(`${mode}: labelled "Keine Messung"`, /Keine Messung/.test(await page.textContent('#boost .demo-note')));
  // Warum, Preis, Risiko, Quelle
  check(`${mode}: "Warum, Preis, Risiko, Quelle" starts closed`, (await state('[data-why]', 'aria-expanded')) === 'false' && !(await page.isVisible('.bp-why')));
  await press('[data-why]');
  const why = await page.evaluate(() => ({ open: document.querySelector('[data-why]').getAttribute('aria-expanded'), items: [...document.querySelectorAll('.bp-why li')].map((li) => li.textContent.replace(/\s+/g, ' ').trim()) }));
  check(`${mode}: it opens: three effects, each with Warum, Preis, a risk word and the source`, why.open === 'true' && (await page.isVisible('.bp-why')) && why.items.length === 3 && why.items.every((x) => /Warum/.test(x) && /Preis/.test(x) && /Sicher|Mittel/.test(x) && /Quelle: /.test(x)) && /Microsoft/.test(why.items[0]), JSON.stringify(why.items[0]));
  await press('[data-why]');
  check(`${mode}: and closes again`, (await state('[data-why]', 'aria-expanded')) === 'false' && !(await page.isVisible('.bp-why')));
  // KI optimiert: ONE confirmation, before / apply / after / roll back when worse
  check(`${mode}: "KI optimiert" is offered, its sheet is closed`, (await page.isVisible('[data-ki-open]')) && !(await page.isVisible('.ki-sheet')));
  await press('[data-ki-open]');
  const steps = await page.$$eval('.ki-steps li', (e) => e.map((x) => x.textContent.trim()));
  check(`${mode}: the sheet shows the whole procedure in four steps and ONE button "Bestätigen und starten"`, (await page.isVisible('.ki-sheet')) && steps.length === 4 && /Vorher messen/.test(steps[0]) && /anwenden/.test(steps[1]) && /Nachher messen/.test(steps[2]) && /nimmt VELOX alles zurück/.test(steps[3]) && /Bestätigen und starten/.test(await page.textContent('[data-ki-go]')) && (await page.$$eval('.ki-sheet button', (e) => e.length)) === 1);
  await press('[data-ki-go]');
  await page.waitForFunction(() => document.querySelectorAll('.ki-steps li.is-done').length === 4 && !document.querySelector('[data-ki-done]').hidden, null, { timeout: 8000 });
  check(`${mode}: the steps tick through and the demo ends by saying the real decision is made by your measurement`, /Ende der Demo/.test(await page.textContent('[data-ki-done]')) && /deine Messung/.test(await page.textContent('[data-ki-done]')));
  await press('.tile[data-game="Counter-Strike 2"]');
  t = await page.evaluate(() => ({ p: document.querySelector('.tile[data-game="Counter-Strike 2"]').getAttribute('aria-pressed'), note: document.querySelector('[data-bp-note]').textContent, title: document.querySelector('[data-bp-title]').textContent, done: document.querySelectorAll('.ki-steps li.is-done').length }));
  check(`${mode}: tapping again undoes it ("Zurück auf Windows-Standard.") and resets the KI demo`, t.p === 'false' && t.note === 'Zurück auf Windows-Standard.' && /wieder normal/.test(t.title) && t.done === 0);
  await press('.tile[data-game="FiveM"]'); await press('.tile[data-game="Fortnite – Retrac"]');
  const fam = await page.textContent('[data-bp-fam]');
  check(`${mode}: games boost independently; a version found outside a store is recognised as Unreal Engine (${fam})`, (await page.$$eval('.tile[aria-pressed="true"]', (e) => e.length)) === 2 && fam === 'Erkannt als: Unreal Engine' && /Fortnite – Retrac ist geboostet/.test(await page.textContent('[data-bp-title]')));

  // --- die Bereiche, "Erweitert", das BIOS
  const AREAS = '[data-demo="areas"]';
  const OPT = '.ar-panel[data-area="optimize"]';
  await toScene(page, 'bereiche', 900);
  const tabsOf = (panel) => page.$$eval(`${panel} .ar-tab`, (e) => e.filter((t) => t.getClientRects().length > 0).map((t) => t.textContent));
  const stackH = () => page.$eval('.ar-main', (e) => Math.round(e.getBoundingClientRect().height));
  check(`${mode}: starts in Optimieren, simple: the tabs Pakete, Anpassungen, KI-Vorschlag, no Profil, "Erweitert" is off`, (await state(AREAS, 'data-area')) === 'optimize' && JSON.stringify(await tabsOf(OPT)) === JSON.stringify(['Pakete', 'Anpassungen', 'KI-Vorschlag']) && (await state(`${OPT} .ar-adv`, 'aria-checked')) === 'false' && (await state(OPT, 'data-advanced')) === 'false');
  check(`${mode}: the eight areas are a tablist with names; BIOS carries a dot with an accessible name (a real finding is waiting)`, (await page.$$eval('.ar-item', (e) => e.length)) === 8 && (await page.$$eval('.ar-nav[role="tablist"] .ar-item[role="tab"]', (e) => e.length)) === 8 && (await page.$$eval('.ar-dot', (e) => e.length)) >= 1 && /ein Hinweis/.test(await state('.ar-item[data-area-set="bios"]', 'aria-label')) && !(await page.$('.ar-item:not([data-area-set="bios"]) .ar-dot')));
  check(`${mode}: Pakete shows the four base packages of the app with their taglines`, (await page.isVisible('.pk')) && (await page.$$eval('.pk-row', (e) => e.length)) === 4 && /Sicherer Boost/.test(await page.textContent('.pk')));
  await press(`${OPT} .ar-tab[data-tab="tweaks"]`);
  check(`${mode}: tab "Anpassungen": simple shows three recommended rows, no search, and says "Alle Einstellungen hinter „Erweitert“"`, (await visibleRows(`${OPT} .trow`)) === 3 && !(await page.isVisible('[data-search]')) && /hinter „Erweitert“/.test(await page.textContent(`${OPT} .ar-simple-only`)) && /Einzelne Einstellungen/.test(await page.textContent(`${OPT} [data-cap-out]`)));
  const h0 = await stackH();
  const barTop = () => page.$eval(`${OPT} .ar-bar`, (e) => Math.round(e.getBoundingClientRect().top + scrollY));
  const top0 = await barTop();
  await press(`${OPT} .ar-adv[role="switch"]`);
  await page.waitForTimeout(700);
  check(`${mode}: "Erweitert" adds in place: the tab Profil appears, all six real tweaks with switches and risk words, the search, the count in "Tweaks"`, (await state(OPT, 'data-advanced')) === 'true' && JSON.stringify(await tabsOf(OPT)) === JSON.stringify(['Pakete', 'Anpassungen', 'KI-Vorschlag', 'Profil']) && (await visibleRows(`${OPT} .trow`)) === 6 && (await page.isVisible(`${OPT} .sw-btn`)) && (await page.isVisible('[data-search]')) && /Tweaks, jeder mit Erklärung und Risiko/.test(await page.textContent(`${OPT} .tw`)) && /Sicher/.test(await page.textContent(`${OPT} .risk`)));
  check(`${mode}: "Erweitert" grows the view downwards, in place: the tab bar does not move (${top0}px) and nothing above it shifts (view height ${h0}px -> ${await stackH()}px)`, (await barTop()) === top0 && (await stackH()) > h0 && (await stackH()) - h0 < 450);
  const sw = `${OPT} .trow:nth-child(2) .sw-btn`;
  const was = await state(sw, 'aria-checked');
  await press(sw);
  check(`${mode}: a tweak switch flips`, (await state(sw, 'aria-checked')) !== was);
  if (mode !== 'keyboard') { await page.fill('[data-search]', 'maus'); await page.waitForTimeout(150); }
  else { await page.focus('[data-search]'); await page.keyboard.type('maus'); await page.waitForTimeout(150); }
  check(`${mode}: search filters the list ("maus" -> 1 of 6, count updates)`, (await visibleRows(`${OPT} .trow`)) === 1 && (await page.textContent('[data-count-shown]')) === '1');
  await page.fill('[data-search]', 'zzzz'); await page.waitForTimeout(100);
  check(`${mode}: nothing found says so`, await page.isVisible('[data-empty]'));
  await page.fill('[data-search]', '');
  // "Erweitert" belongs to the area: other areas stay simple
  await press('.ar-item[data-area-set="games"]');
  await page.waitForTimeout(300);
  check(`${mode}: "Erweitert" is per area - Spiele is still simple (tabs: ${(await tabsOf('.ar-panel[data-area="games"]')).join(', ')}) while Optimieren stays open`, (await state(AREAS, 'data-area')) === 'games' && JSON.stringify(await tabsOf('.ar-panel[data-area="games"]')) === JSON.stringify(['Spiele']) && (await state('.ar-panel[data-area="games"]', 'data-advanced')) === 'false' && (await state(OPT, 'data-advanced')) === 'true' && !(await page.isVisible(OPT)));
  await press('.ar-panel[data-area="games"] .ar-adv[role="switch"]');
  check(`${mode}: Spiele with "Erweitert": KI-Tuner, Spielmodus, Messen join`, JSON.stringify(await tabsOf('.ar-panel[data-area="games"]')) === JSON.stringify(['Spiele', 'KI-Tuner', 'Spielmodus', 'Messen']));
  await press('.ar-panel[data-area="games"] .ar-adv[role="switch"]');
  check(`${mode}: and back to simple`, JSON.stringify(await tabsOf('.ar-panel[data-area="games"]')) === JSON.stringify(['Spiele']));
  // Gesundheit no longer holds the BIOS (VELOX 4.2.3: own area "BIOS" between Netzwerk and Gesundheit)
  await press('.ar-item[data-area-set="health"]');
  await page.waitForTimeout(300);
  check(`${mode}: Gesundheit shows PC-Doktor and Aufräumen - no BIOS-Check tab any more`, !(await page.$('.ar-item[data-area-set="health"] .ar-dot')) && JSON.stringify(await tabsOf('.ar-panel[data-area="health"]')) === JSON.stringify(['PC-Doktor', 'Aufräumen']) && !(await page.$('.ar-panel[data-area="health"] .ar-tab[data-tab="bios"]')));
  // BIOS: the dot goes quiet when the area is opened; the BIOS card tells the truth about who may be written
  await press('.ar-item[data-area-set="bios"]');
  await page.waitForTimeout(300);
  check(`${mode}: opening BIOS makes its dot quiet (like in the app); tabs BIOS-Check, BIOS-Update; the update tab tells the download order (official first, else one click on the vendor page) and that VELOX never flashes`, !(await page.$('.ar-item[data-area-set="bios"] .ar-dot')) && (await state('.ar-item[data-area-set="bios"]', 'aria-label')) === 'BIOS' && JSON.stringify(await tabsOf('.ar-panel[data-area="bios"]')) === JSON.stringify(['BIOS-Check', 'BIOS-Update']) && /zuerst selbst beim Hersteller/.test(await page.textContent('.bl-upd')) && /einmal auf Download/.test(await page.textContent('.bl-upd')) && /VELOX flasht nie selbst/.test(await page.textContent('.bl-upd')));
  await press('.ar-panel[data-area="bios"] .ar-tab[data-tab="bios-update"]');
  check(`${mode}: tab BIOS-Update shows the update story and hides the check list`, (await page.isVisible('.bl-upd')) && !(await page.isVisible('.bl-row')));
  await press('.ar-panel[data-area="bios"] .ar-tab[data-tab="bios"]');
  check(`${mode}: BIOS-Check: five goals (Passt / Offen) and a finding line "3 BIOS-Punkte"; Dell, HP, Lenovo is the first choice and offers "Für mich einstellen"`, (await page.$$eval('.bl-row', (e) => e.length)) === 5 && /3 BIOS-Punkte/.test(await page.textContent('.ar-hint')) && (await state('.bios', 'data-vendor')) === 'write' && /Für mich einstellen/.test(await page.textContent('[data-bios-act]')) && /offizielle Schnittstelle des Herstellers/.test(await page.textContent('.bl-note')) && !(await page.isVisible('[data-vendor-only="read"]')));
  await press('[data-bios-act]');
  const bd = await page.evaluate(() => ({ done: document.querySelector('[data-bios-done]').textContent, st: [...document.querySelectorAll('.bl-row')].map((r) => r.querySelector('[data-st]').textContent), label: document.querySelector('[data-bios-label]').textContent }));
  check(`${mode}: one click sets the open goals "Wartet auf Neustart" and says it can be undone (${bd.st.join(', ')})`, bd.st.filter((x) => x === 'Wartet auf Neustart').length === 3 && bd.st.filter((x) => x === 'Passt').length === 2 && /Gilt nach dem Neustart/.test(bd.done) && /Rückgängig/.test(bd.done) && bd.label === 'Rückgängig');
  await press('[data-bios-act]');
  check(`${mode}: "Rückgängig" restores the open state`, (await page.$$eval('[data-st]', (e) => e.filter((x) => x.textContent === 'Offen').length)) === 3);
  if (mode === 'keyboard') await arrow('[data-vendor-set="write"]', 'ArrowRight'); else await press('[data-vendor-set="read"]');
  check(`${mode}: ASUS, MSI, Gigabyte, ASRock only get read: no button that sets anything, an honest note and the example checklist`, (await state('.bios', 'data-vendor')) === 'read' && !(await page.isVisible('[data-bios-act]')) && /keine offizielle Schnittstelle/.test(await page.textContent('.bl-note')) && (await page.isVisible('[data-vendor-only="read"]')) && /bios\.html#v=1/.test(await state('[data-vendor-only="read"]', 'href')) && (await page.$$eval('[data-st]', (e) => e.filter((x) => x.textContent === 'Offen').length)) === 3);
  if (mode === 'keyboard') {
    // arrow keys move through the areas and through the tabs
    await arrow('.ar-item[data-area-set="bios"]', 'ArrowDown');
    check('keyboard: Arrow Down in the menu opens the next area (Gesundheit)', (await state(AREAS, 'data-area')) === 'health' && (await page.evaluate(() => document.activeElement.dataset.areaSet)) === 'health');
    await press('.ar-panel[data-area="health"] .ar-tab[data-tab="cleanup"]');
    await arrow('.ar-panel[data-area="health"] .ar-tab[data-tab="cleanup"]', 'ArrowRight');
    check('keyboard: Arrow Right in the tab strip moves to the next visible tab (Autostart & Apps is hidden while simple, so it wraps to PC-Doktor)', (await state('.ar-panel[data-area="health"] .ar-tab[data-tab="doctor"]', 'aria-selected')) === 'true');
  }
  check(`${mode}: no console errors in the demos`, errors.length === 0, errors.join(' | '));
  await ctx.close();
}

// ---- features: hold to download (mouse, touch, keyboard) and the version from config.js
console.log('\nFeatures: hold to download, version from config.js');
for (const mode of ['mouse', 'touch', 'keyboard']) {
  const touch = mode === 'touch';
  const { ctx, page, downloads, errors } = await newPage(touch ? { width: 390, height: 844, touch: true } : { width: 1440, height: 900 });
  await page.goto(server.url); await page.waitForTimeout(1000);
  await toScene(page, 'laden', 900);
  const box = await page.locator('[data-hold]').boundingBox();
  const cx = box.x + box.width / 2, cy = box.y + box.height / 2;
  const hold = async (ms) => {
    if (mode === 'mouse') { await page.mouse.move(cx, cy); await page.mouse.down(); await page.waitForTimeout(ms); await page.mouse.up(); }
    else { const cdp = await ctx.newCDPSession(page); await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: cx, y: cy }] }); await page.waitForTimeout(ms); await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); }
  };
  if (mode !== 'keyboard') {
    await hold(150);
    await page.waitForTimeout(500);
    check(`${mode}: releasing early cancels the fill (no .is-done, label unchanged)`, !(await page.$eval('[data-hold]', (e) => e.classList.contains('is-done'))) && /VELOX laden/.test(await page.textContent('[data-hold-text]')));
    const before = downloads.length;
    await hold(900);
    await page.waitForTimeout(900);
    check(`${mode}: holding fills the button and starts the download exactly once`, downloads.length - before === 1, 'requests: ' + (downloads.length - before));
  }
  await page.waitForTimeout(3800);   // the "Download startet" state of the hold resets after 3.5 s
  const before = downloads.length;
  if (mode === 'keyboard') { await page.focus('[data-hold]'); await page.keyboard.press('Enter'); } else if (touch) { await page.tap('[data-hold]'); } else { await page.click('[data-hold]'); }
  await page.waitForTimeout(1200);
  check(`${mode}: a plain ${mode === 'keyboard' ? 'Enter' : touch ? 'tap' : 'click'} downloads as well (a hold is not required)`, downloads.length - before === 1, 'requests: ' + (downloads.length - before));
  check(`${mode}: every download link (header, hero, hold button) points at config.js's download`, await page.$$eval('[data-velox="download"]', (els, d) => els.length >= 3 && els.every((e) => e.getAttribute('href') === d), cfgDownload));
  check(`${mode}: no console errors`, errors.length === 0, errors.join(' | '));
  await ctx.close();
}
{ // the page reads the version from config.js: a new config shows everywhere without touching the HTML
  const cfg = cfgSrc.replace(/version:\s*'[^']+'/, "version: '7.7.7'").replace(/size:\s*'[^']+'/, "size: 'rund 9,9 MB'").replace(/\}\);\s*$/, "  sha256: 'abc123',\n});");
  const { ctx, page } = await newPage({ width: 1440, height: 900, config: cfg });
  await page.goto(server.url); await page.waitForTimeout(800);
  check('index.html shows the version, size and checksum from config.js (7.7.7 / rund 9,9 MB / SHA-256)', (await page.textContent('#laden [data-velox="version"]')) === '7.7.7' && (await page.textContent('#laden [data-velox="size"]')) === 'rund 9,9 MB' && /abc123/.test(await page.textContent('#laden [data-sha-wrap]')) && await page.isVisible('#laden [data-sha-wrap]'));
  await page.goto(server.url + 'faq.html'); await page.waitForTimeout(600);
  check('faq.html follows config.js too (footer-free: download card shows 7.7.7)', (await page.$$eval('[data-velox="version"]', (e) => e.map((x) => x.textContent))).every((v) => v === '7.7.7'));
  const { page: p2 } = await (async () => { const c = await newPage({ width: 1440, height: 900, config: cfgSrc.replace(/\s*sha256:\s*'[^']*',?/, '') }); await c.page.goto(server.url); await c.page.waitForTimeout(600); return { page: c.page, ctx: c.ctx }; })();
  check('without a checksum in config.js the SHA-256 line stays hidden', !(await p2.isVisible('#laden [data-sha-wrap]')));
  await p2.context().close();
  await ctx.close();
}

// ---- the phone: the main target. Pinned scene on touch, tap targets, no overflow, safe areas
console.log('\nHome on the phone (390x844 and 360x740, touch)');
for (const [W, H] of [[390, 844], [360, 740]]) {
  const { ctx, page, errors } = await newPage({ width: W, height: H, touch: true, dpr: 2 });
  await page.goto(server.url, { waitUntil: 'load' });
  await logoReady(page); await page.waitForTimeout(800);
  const tag = `${W}x${H}`;
  // a real touch scroll (CDP gesture) moves the pinned hero
  const cdp = await ctx.newCDPSession(page);
  const swipe = async (x, y1, y2, ms = 300) => {   // a real finger: touchStart, a dozen touchMoves, touchEnd
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y: y1 }] });
    for (let i = 1; i <= 12; i++) { await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x, y: y1 + (y2 - y1) * i / 12 }] }); await page.waitForTimeout(ms / 12); }
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  };
  const stage = () => page.evaluate(() => ({ y: Math.round(scrollY), top: Math.round(document.querySelector('[data-stage]').getBoundingClientRect().top), co: +getComputedStyle(document.querySelector('[data-stage]')).getPropertyValue('--co'), wt: +getComputedStyle(document.querySelector('[data-stage]')).getPropertyValue('--wt') }));
  await swipe(W / 2, H * 0.85, H * 0.15);
  await page.waitForTimeout(700);
  const s1 = await stage();
  check(`${tag}: a touch swipe scrolls the page and the hero stays pinned (scrollY ${s1.y}, stage top ${s1.top})`, s1.y > H * 0.5 && s1.top === 0);
  await swipe(W / 2, H * 0.85, H * 0.15); await swipe(W / 2, H * 0.85, H * 0.15);
  await page.waitForTimeout(700);
  const s2 = await stage();
  check(`${tag}: further swipes move the film on (copy fades, window arrives: --co ${s2.co}, --wt ${s2.wt})`, s2.y > s1.y && (s2.co < s1.co || s2.wt > s1.wt));
  await heroAt(page, 1, 700);
  const win = await page.$eval('[data-window]', (e) => { const r = e.getBoundingClientRect(); return { l: r.left, r: r.right, t: r.top, b: r.bottom }; });
  check(`${tag}: the app window sits fully on screen when the film ends (${Math.round(win.l)}..${Math.round(win.r)} x ${Math.round(win.t)}..${Math.round(win.b)})`, win.l >= 0 && win.r <= W && win.t >= 0 && win.b <= H);
  // tap targets: every visible interactive element has a hit area of at least 44 x 44 css px (also via ::after padding)
  const small = [];
  for (const id of ['hero', ...SCENES.slice(1)]) {
    if (id === 'hero') await heroAt(page, 0, 400); else await toScene(page, id, 500);
    const bad = await page.evaluate(() => {
      const out = [];
      const els = [...document.querySelectorAll('a, button, input, summary, [role="switch"], [role="radio"]')].filter((e) => !e.closest('p') || e.tagName === 'BUTTON');
      for (const e of els) {
        const r = e.getBoundingClientRect();
        if (r.width === 0 || r.height === 0 || r.bottom < 0 || r.top > innerHeight || getComputedStyle(e).visibility === 'hidden') continue;
        const cx = r.left + r.width / 2, cy = r.top + r.height / 2;
        const pts = [[cx, cy - 21], [cx, cy + 21], [cx - 21, cy], [cx + 21, cy]].filter(([x, y]) => x >= 0 && y >= 0 && x < innerWidth && y < innerHeight);
        const ok = pts.every(([x, y]) => { const t = document.elementFromPoint(x, y); return t && (t === e || e.contains(t) || t.contains(e) && t.closest('label,a,button') === e.closest('label,a,button')); });
        if (!ok && (r.width < 44 || r.height < 44)) out.push((e.className || e.tagName) + ' ' + Math.round(r.width) + 'x' + Math.round(r.height));
      }
      return out;
    });
    small.push(...bad);
  }
  check(`${tag}: all tap targets are at least 44 px (hit area)`, small.length === 0, [...new Set(small)].join(' | '));
  check(`${tag}: viewport-fit=cover and safe-area padding are in the CSS`, /viewport-fit=cover/.test(indexHtml) && /safe-area-inset-bottom/.test(read(path.join(site, 'assets/css/home.css'))));
  const ov = await page.evaluate(() => { const bad = []; document.querySelectorAll('body *').forEach((e) => { const r = e.getBoundingClientRect(); if (r.width > 0 && (r.right > innerWidth + 1 || r.left < -1) && !e.closest('.hero-mark, .laden-mark, [data-stage], .hero-window, .site-header, .chips, .win') && getComputedStyle(e).position !== 'fixed') bad.push((e.className || e.tagName) + ':' + Math.round(r.left) + '..' + Math.round(r.right)); }); return bad.slice(0, 5); });
  check(`${tag}: no element pokes out of the screen (outside the intentionally cropped hero art)`, ov.length === 0, ov.join(' | '));
  check(`${tag}: no console errors`, errors.length === 0, errors.join(' | '));
  if (W === 390) {
    // screenshots: the six scenes on the phone (+ the hero as a film strip, Tag and a colour theme)
    await heroAt(page, 0, 1000); await shot(page, 'home-390-1-hero');
    await heroAt(page, 0.26, 1000); await shot(page, 'home-390-1b-hero-cut');
    await heroAt(page, 0.6, 1000); await shot(page, 'home-390-1c-hero-window-rising');
    await heroAt(page, 1, 1000); await shot(page, 'home-390-1d-hero-window');
    for (const [id, n] of [['wege', '2-wege'], ['boost', '3-boost'], ['bereiche', '4-bereiche'], ['ehrlich', '5-ehrlich'], ['laden', '6-laden']]) {
      await toScene(page, id, 1400); await shot(page, `home-390-${n}`);
      await page.evaluate((id) => { const m = document.getElementById(id).querySelector('.mini, .nevers, .get'); const r = m.getBoundingClientRect(); window.scrollBy(0, r.top - 90); }, id);
      await page.waitForTimeout(900); await shot(page, `home-390-${n}-b`);
    }
    const toDemo = async (sel) => { await page.evaluate((sel) => { const r = document.querySelector(sel).getBoundingClientRect(); window.scrollBy(0, r.top - 80); }, sel); await page.waitForTimeout(900); };
    await toScene(page, 'wege', 900);
    await page.tap('[data-way-set="wunsch"]'); await page.waitForTimeout(500); await page.tap('[data-wish="werbung"]'); await toDemo('[data-demo="plan"]'); await shot(page, 'home-390-2-wege-wunsch');
    await toScene(page, 'boost', 900);
    await page.tap('.tile[data-game="Fortnite – Retrac"]'); await page.waitForTimeout(400); await page.tap('[data-why]'); await page.tap('[data-ki-open]'); await toDemo('.boost-panel'); await shot(page, 'home-390-3-boost-retrac-ki');
    await toScene(page, 'bereiche', 900);
    await page.tap('.ar-panel[data-area="optimize"] .ar-tab[data-tab="tweaks"]'); await page.tap('.ar-panel[data-area="optimize"] .ar-adv'); await page.waitForTimeout(900);
    await toDemo('[data-demo="areas"]');
    await shot(page, 'home-390-4-bereiche-erweitert');
    await page.tap('.site-header [data-theme-toggle]'); await page.waitForTimeout(500); await shot(page, 'home-390-4-bereiche-erweitert-tag');   // the rest of the phone shots stay in Tag until the hero shot below
    await page.tap('.ar-item[data-area-set="bios"]'); await page.tap('.ar-panel[data-area="bios"] .ar-tab[data-tab="bios"]'); await page.waitForTimeout(700);
    await toDemo('[data-demo="areas"]'); await shot(page, 'home-390-4-bereiche-bios');
    await page.tap('[data-bios-act]'); await page.waitForTimeout(500); await shot(page, 'home-390-4-bereiche-bios-gesetzt');
    await page.evaluate(() => scrollTo({ top: 0, behavior: 'instant' }));
    await heroAt(page, 1, 900); await shot(page, 'home-390-1d-hero-window-tag');
    await page.tap('.site-header [data-theme-toggle]');
    await toScene(page, 'laden', 900); await page.tap('[data-theme-chip="koralle"]'); await page.waitForTimeout(600); await shot(page, 'home-390-6-laden-koralle');
  }
  await ctx.close();
}

// ---- fallbacks: reduced motion, no JavaScript, no WebGL
console.log('\nFallbacks');
{
  const { ctx, page, errors, requests } = await newPage({ width: 390, height: 844, touch: true, reduced: true });
  await page.goto(server.url, { waitUntil: 'load' }); await page.waitForTimeout(2500);
  const st = await page.evaluate(() => ({ motion: document.documentElement.classList.contains('js-motion'), pos: getComputedStyle(document.querySelector('[data-stage]')).position, trackH: document.querySelector('[data-track]').offsetHeight, vh: innerHeight, gl: document.querySelector('[data-gl]').classList.contains('is-on'), vis: [...document.querySelectorAll('[data-reveal]')].every((e) => getComputedStyle(e).opacity === '1'), sw: document.documentElement.scrollWidth, winVisible: document.querySelector('[data-window]').getBoundingClientRect().height > 100 }));
  check('reduced motion: no pinned film (a plain page), no scroll effects, everything visible', !st.motion && st.pos !== 'sticky' && st.trackH < st.vh * 3 && st.vis && st.winVisible && st.sw <= 390, JSON.stringify(st));
  check('reduced motion: three.js is never even loaded, the 2D mark stays', !requests.some((u) => /three|logo3d/.test(u)) && !st.gl);
  check('reduced motion: the demos still work (without animation)', await (async () => { await page.tap('.tile[data-game="FiveM"]'); return (await page.getAttribute('.tile[data-game="FiveM"]', 'aria-pressed')) === 'true'; })());
  check('reduced motion: no console errors', errors.length === 0, errors.join(' | '));
  if (SHOTS) { await toScene(page, 'hero', 300); await page.screenshot({ path: path.join(shotDir, 'fallback-reduced-390-hero.png') }); await page.screenshot({ path: path.join(shotDir, 'fallback-reduced-390-full.png'), fullPage: true }); }
  await ctx.close();
}
{
  const { ctx, page, requests } = await newPage({ width: 390, height: 844, touch: true, js: false });
  await page.goto(server.url, { waitUntil: 'load' }); await page.waitForTimeout(800);
  const st = await page.evaluate(() => ({ h2: [...document.querySelectorAll('h1, h2')].map((h) => h.textContent.replace(/\s+/g, ' ').trim()), links: [...document.querySelectorAll('a[data-velox="download"]')].map((a) => a.href), vis: [...document.querySelectorAll('[data-reveal]')].every((e) => getComputedStyle(e).opacity === '1'), sw: document.documentElement.scrollWidth, motion: document.documentElement.classList.contains('js-motion'), pos: getComputedStyle(document.querySelector('[data-stage]')).position }));
  check('no JavaScript: the same six headlines are readable', st.h2.length === 6 && /Ein Klick/.test(st.h2[0]) && /laden/i.test(st.h2[5]), st.h2.join(' | '));
  check('no JavaScript: download links work from the HTML (config.js fallback), nothing hidden, no overflow, no pinned stage', st.links.length >= 3 && st.links.every((l) => l === cfgDownload) && st.vis && st.sw <= 390 && !st.motion && st.pos !== 'sticky');
  check('no JavaScript: the app screenshot and the 2D mark are in the page', await page.isVisible('[data-window] img') && await page.isVisible('[data-mark]'));
  check('no JavaScript: no script was requested that needed to run (three.js not loaded)', !requests.some((u) => /three|logo3d/.test(u)));
  if (SHOTS) await page.screenshot({ path: path.join(shotDir, 'fallback-nojs-390-full.png'), fullPage: true });
  await ctx.close();
}
{
  const { ctx, page, errors } = await newPage({ width: 390, height: 844, touch: true, noGL: true });
  await page.goto(server.url, { waitUntil: 'load' }); await page.waitForTimeout(2500);
  const st = await page.evaluate(() => ({ gl: document.querySelector('[data-gl]').classList.contains('is-on'), off: document.querySelector('[data-mark]').classList.contains('is-off'), motion: document.documentElement.classList.contains('js-motion'), lg: !!window.__veloxLogo }));
  check('no WebGL: the film still runs with the 2D mark (canvas stays off, mark stays on)', st.motion && !st.gl && !st.off && !st.lg, JSON.stringify(st));
  await heroAt(page, 0.15, 500);
  check('no WebGL: the 2D mark is visible while scrolling', await page.isVisible('[data-mark]'));
  await heroAt(page, 1, 700);
  const w = await page.$eval('[data-window]', (e) => e.getBoundingClientRect().top);
  check('no WebGL: the app window still arrives', w >= 0 && w < 700);
  check('no WebGL: no console errors', errors.length === 0, errors.join(' | '));
  if (SHOTS) { await heroAt(page, 0, 400); await page.screenshot({ path: path.join(shotDir, 'fallback-nogl-390-hero.png') }); }
  await ctx.close();
}

// ---- secondary pages: faq anchors and the quiet page layout
console.log('\nFAQ');
{
  const { ctx, page, errors } = await newPage({ width: 390, height: 844, touch: true });
  await page.goto(server.url + 'faq.html'); await page.waitForTimeout(800);
  const ids = await page.$$eval('.subnav a', (as) => as.map((a) => a.getAttribute('href').slice(1)));
  check(`faq: the page nav lists installieren, faq, vergleich, sicherheit, zahlen, changelog and all anchors exist`, JSON.stringify(ids) === JSON.stringify(['installieren', 'faq', 'vergleich', 'sicherheit', 'zahlen', 'changelog']) && (await page.evaluate((ids) => ids.every((i) => document.getElementById(i)), ids)));
  await page.tap('.faq summary'); await page.waitForTimeout(200);
  check('faq: an answer opens with a tap', await page.$eval('.faq details', (d) => d.open));
  const wide = await page.evaluate(() => [...document.querySelectorAll('table, .compare')].some((t) => t.getBoundingClientRect().right > innerWidth + 1));
  check('faq: the comparison table fits the phone (stacked rows)', !wide);
  check('faq: the system requirements, SmartScreen note and the tweak count are on the page', /Systemvoraussetzungen/.test(await page.textContent('body')) && /Trotzdem ausführen/.test(await page.textContent('body')) && new RegExp(String(truth.tweaks)).test(await page.textContent('#zahlen')));
  check('faq: no console errors', errors.length === 0, errors.join(' | '));
  await ctx.close();
}

// ---- BIOS checklist (the QR code page)
console.log('\nBIOS checklist');
{
  const { ctx, page, errors } = await newPage({ width: 390, height: 844, dpr: 2 });
  const sent = [];
  page.on('request', (r) => sent.push(r.url()));
  await page.goto(server.url + SAMPLE);
  await page.waitForSelector('#bios-app:not([hidden])');
  const t = (sel) => page.$eval(sel, (e) => e.textContent.trim().replace(/‑/g, '-'));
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
  check('v3 look: the checklist uses the brand fonts and the Nacht surface (Hanken Grotesk, ink background)', await page.evaluate(() => /Hanken Grotesk/.test(getComputedStyle(document.body).fontFamily) && getComputedStyle(document.body).backgroundColor === 'rgb(9, 18, 15)'));
  check('version banner stays hidden for a v=1 link (the [hidden] attribute wins over display:flex)', !(await page.isVisible('#version-banner')));
  await page.click('.item[data-code="rp"] .tick');
  check('ticking moves the progress (3 / 6)', (await t('#tick-count')) === '3 / 6 erledigt');
  await page.reload(); await page.waitForSelector('#bios-app:not([hidden])');
  check('tick is remembered after reload (localStorage)', await page.isChecked('.item[data-code="rp"] .tick-input'));
  await page.click('#reset-btn');
  check('"Häkchen zurücksetzen" clears it', !(await page.isChecked('.item[data-code="rp"] .tick-input')));
  const small = await page.$$eval('.tick, .steps-toggle, #reset-btn, .mode-switch', (els) => els.filter((e) => { const r = e.getBoundingClientRect(); return r.width > 0 && r.height < 44; }).length);
  check('touch targets are at least 44 px high', small === 0, small + ' too small');
  const leaked = sent.filter((u) => /STRIX|rpt|s=|b=ROG/.test(u) || !u.startsWith(server.origin));
  check(`no request carries the fragment or leaves the site (${sent.length} requests)`, leaked.length === 0, leaked.join(' | '));
  check('server never saw the PC data', !server.requests.some((u) => /STRIX|rpt\./.test(u)));
  const wake = await page.evaluate(() => ({ supported: 'wakeLock' in navigator, btn: !document.getElementById('wake-btn').hidden, hint: document.getElementById('wake-hint').textContent }));
  check('screen wake lock: button when supported, tip otherwise', wake.supported ? wake.btn : wake.hint.length > 0, JSON.stringify(wake));
  if (SHOTS) {
    await page.screenshot({ path: path.join(shotDir, 'bios-390-dark-checklist.png') });
    await page.locator('#warnings').scrollIntoViewIfNeeded();
    await page.screenshot({ path: path.join(shotDir, 'bios-390-dark-warnings.png') });
  }
  check('bios page: no console errors', errors.length === 0, errors.join(' | '));

  // VELOX 4.2: a newer app sends the codes of the optional goals (ps, fp, pa) - the page knows them from its copy of optional-goals.json
  {
    const pick = optGoals.optional.map((g) => g.code), want = ['rpt', ...pick.map((c) => c + 'u'), 'zzt'];
    const reqs = [];
    page.on('request', (r) => reqs.push(r.url()));
    await page.goto(server.url + 'bios.html#v=1&p=asus&c=amd&s=' + want.join('.') + '&b=TEST%20BOARD');
    await page.reload();   // a new load of the page (a hash change alone would not fetch the texts again)
    await page.waitForSelector('#bios-app:not([hidden])');
    const codes = await page.$$eval('#core-list > .item', (els) => els.map((e) => e.dataset.code + e.dataset.status).join('.'));
    check(`4.2 goals: the codes ${pick.join(', ')} appear in the checklist in link order, an unknown code is skipped (${codes})`, codes === ['rpt', ...pick.map((c) => c + 'u')].join('.'));
    const first = optGoals.optional.find((g) => g.code === 'ps');
    check('4.2 goals: title, reason and the vendor level come from the data ("Einstellung: …" - never a value of your own)', (await page.$eval('.item[data-code="ps"] .item-title', (e) => e.textContent)) === first.title && (await page.$eval('.item[data-code="ps"] .why', (e) => e.textContent)) === first.why && (await page.$eval('.item[data-code="ps"] .level', (e) => e.textContent)) === 'Einstellung: ' + first.levelText);
    const asusSteps = await page.$$eval('.item[data-code="ps"] .steps-list li', (els) => els.map((e) => e.textContent));
    check('4.2 goals: ASUS steps for PBO come from the data, "unbekannt - im BIOS pruefen" is the status (Windows cannot measure it)', JSON.stringify(asusSteps) === JSON.stringify(first.steps.asus) && /unbekannt/.test(await page.$eval('.item[data-code="ps"] .status', (e) => e.textContent)));
    const pa = optGoals.optional.find((g) => g.code === 'pa');
    check('4.2 goals: steps that depend on the CPU maker (C-States: AMD vs Intel) use the AMD list for c=amd', JSON.stringify(await page.$$eval('.item[data-code="pa"] .steps-list li', (els) => els.map((e) => e.textContent))) === JSON.stringify(pa.steps.generic.amd));
    check('4.2 goals: the progress counts them (4 steps) and they can be ticked', /0 \/ 4 erledigt/.test(await t('#tick-count')) && (await page.click('.item[data-code="fp"] .tick'), /1 \/ 4 erledigt/.test(await t('#tick-count'))));
    check('4.2 goals: texts are text (no HTML from the data is interpreted) and the goals file is a plain same-site request without the fragment', !(await page.$('.item[data-code="ps"] .level *:not(strong)')) && reqs.filter((u) => /optional-goals\.json/.test(u)).every((u) => u.startsWith(server.origin) && !/rpt|TEST/.test(u)) && reqs.some((u) => /optional-goals\.json/.test(u)));
    const bare = await browser.newContext({ viewport: { width: 390, height: 844 }, serviceWorkers: 'block' });   // no offline cache that could still answer for the missing file
    const p2 = await bare.newPage();
    await p2.route('**/optional-goals.json', (r) => r.abort());
    await p2.goto(server.url + 'bios.html#v=1&p=msi&c=intel&s=rpt.psu');
    await p2.waitForSelector('#bios-app:not([hidden])');
    check('4.2 goals: without the goals file the page still works and just skips their codes', (await p2.$$eval('#core-list > .item', (els) => els.map((e) => e.dataset.code).join('.'))) === 'rp');
    await bare.close();
  }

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

  // offline once loaded (service worker; its file list is the v3 brand files)
  const swSrc = read(path.join(site, 'sw.js'));
  const swFiles = [...swSrc.matchAll(/^\s+'([^']+)',$/gm)].map((m) => m[1]);
  check('sw.js caches only files that exist (bios page, brand v3 fonts and tokens, css, js, data)', swFiles.length >= 12 && swFiles.every((f) => fs.existsSync(path.join(site, f))) && swFiles.includes('brand/font-hanken.woff2') && !swSrc.includes('brand-v2'), swFiles.filter((f) => !fs.existsSync(path.join(site, f))).join(','));
  await page.goto(server.url + SAMPLE);
  await page.waitForSelector('#bios-app:not([hidden])');
  await page.evaluate(() => navigator.serviceWorker.ready.then(() => true));
  await page.waitForTimeout(800);
  await ctx.setOffline(true);
  await page.reload({ waitUntil: 'load' }).catch(() => null);
  let offlineOk = false;
  try { await page.waitForSelector('#bios-app:not([hidden])', { timeout: 4000 }); offlineOk = (await t('#pc-board')) === 'ROG STRIX B550-F GAMING' && /Hanken Grotesk/.test(await page.evaluate(() => getComputedStyle(document.body).fontFamily)); } catch { /* stays false */ }
  check('works offline once loaded (service worker)', offlineOk);
  await ctx.setOffline(false);
  await ctx.close();
}

// ---- polish (4.2): the hero fits every screen, text keeps AA contrast in all eight colour themes, nothing tiny, tiles line up
console.log('\nPolish: hero fit, contrast in all themes, type size, tile alignment');
{
  const SIZES = [[320, 568], [360, 640], [360, 740], [390, 844], [412, 915], [768, 1024], [820, 1180], [1024, 768], [1280, 600], [844, 390], [1440, 900], [1920, 1080]];
  for (const [width, height] of SIZES) {
    const { ctx, page, errors } = await newPage({ width, height, touch: width < 800 });
    await page.goto(server.url);
    await page.waitForTimeout(1200);
    const at0 = await page.evaluate(() => {
      const r = (el) => { const b = el.getBoundingClientRect(); return { l: b.left, t: b.top, r: b.right, b: b.bottom }; };
      const head = r(document.querySelector('.site-header')), h1 = r(document.querySelector('.hero-copy .ttl')), cta = r(document.querySelector('.hero-copy .btn'));
      const cueEl = document.querySelector('[data-cue]'), cue = cueEl && getComputedStyle(cueEl).display !== 'none' ? r(cueEl.querySelector('span')) : null;
      const mark = r(document.querySelector('[data-mark]'));
      return { head, h1, cta, cue, mark, vw: innerWidth, vh: innerHeight };
    });
    const tag = `${width}x${height}`;
    check(`hero ${tag}: title starts below the header and the button ends inside the screen`, at0.h1.t >= at0.head.b - 1 && at0.cta.b <= at0.vh - 4, JSON.stringify({ h1: at0.h1.t, head: at0.head.b, cta: at0.cta.b, vh: at0.vh }));
    check(`hero ${tag}: "Scrollen" never touches the button`, !at0.cue || at0.cue.r < at0.cta.l - 8 || at0.cue.l > at0.cta.r + 8 || at0.cue.t > at0.cta.b + 4 || at0.cue.b < at0.cta.t - 4, JSON.stringify({ cue: at0.cue, cta: at0.cta }));
    if (width < 900 && height > width) check(`hero ${tag}: the mark ends above the title (portrait)`, at0.mark.b <= at0.h1.t + 24, `mark bottom ${at0.mark.b}, title top ${at0.h1.t}`);
    await heroAt(page, 1, 700);
    const win = await page.evaluate(() => { const b = document.querySelector('[data-window] .win').getBoundingClientRect(); return { t: b.top, b: b.bottom, h: innerHeight, hd: document.querySelector('.site-header').getBoundingClientRect().bottom }; });
    check(`hero ${tag}: the app window lies completely on the screen when it has arrived`, win.t >= win.hd - 2 && win.b <= win.h + 1, JSON.stringify(win));
    check(`hero ${tag}: no console errors`, errors.length === 0, errors.join(' | '));
    await ctx.close();
  }

  // AA contrast of all text in every colour theme (index and faq; motion off so nothing is mid-fade)
  const contrastOf = () => {
    const parse = (c) => { const cs = c.match(/^color\(srgb ([\d.]+) ([\d.]+) ([\d.]+)(?: \/ ([\d.]+))?\)$/); if (cs) return { r: cs[1] * 255, g: cs[2] * 255, b: cs[3] * 255, a: cs[4] === undefined ? 1 : +cs[4] }; const m = c.match(/rgba?\(([^)]+)\)/); if (!m) return null; const a = m[1].split(/[ ,/]+/).map(Number); return { r: a[0], g: a[1], b: a[2], a: a.length > 3 ? a[3] : 1 }; };
    const lum = ({ r, g, b }) => { const f = (x) => { x /= 255; return x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4); }; return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b); };
    const over = (t, bt) => ({ r: t.r * t.a + bt.r * (1 - t.a), g: t.g * t.a + bt.g * (1 - t.a), b: t.b * t.a + bt.b * (1 - t.a), a: 1 });
    const bgOf = (e) => { const layers = []; while (e) { const c = parse(getComputedStyle(e).backgroundColor); if (c && c.a > 0) layers.push(c); if (c && c.a >= 1) break; e = e.parentElement; } let base = parse(getComputedStyle(document.body).backgroundColor) || { r: 255, g: 255, b: 255, a: 1 }; for (let i = layers.length - 1; i >= 0; i--) base = over(layers[i], base); return base; };
    const bad = [], seen = new Set(), w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    let n;
    while ((n = w.nextNode())) {
      if (!n.textContent.trim()) continue;
      const e = n.parentElement;
      if (!e || e.closest('svg, script, style, .visually-hidden, [hidden]')) continue;
      const cs = getComputedStyle(e), r = e.getBoundingClientRect();
      if (cs.visibility === 'hidden' || cs.display === 'none' || !r.width || !r.height) continue;
      let op = 1, x = e; while (x) { op *= parseFloat(getComputedStyle(x).opacity); x = x.parentElement; }
      const fg = parse(cs.color); if (!fg) continue;
      let bg = bgOf(e);
      const deco = document.querySelector('.laden-mark path');   // the big faint mark behind the download scene: text laid over it is measured against its fill
      if (deco && e.closest('#laden')) { const m = document.querySelector('.laden-mark').getBoundingClientRect(); if (r.left < m.right && r.right > m.left && r.top < m.bottom && r.bottom > m.top) bg = over(parse(getComputedStyle(deco).fill), bg); }
      const f = over({ ...fg, a: fg.a * op }, bg), L1 = lum(f), L2 = lum(bg), ratio = (Math.max(L1, L2) + 0.05) / (Math.min(L1, L2) + 0.05);
      const size = parseFloat(cs.fontSize), large = size >= 24 || (size >= 18.66 && parseInt(cs.fontWeight, 10) >= 700);
      if (ratio < (large ? 3 : 4.5)) { const k = e.tagName + e.className + n.textContent.trim().slice(0, 16); if (!seen.has(k)) { seen.add(k); bad.push(`${ratio.toFixed(2)} ${e.tagName.toLowerCase()}.${String(e.className).slice(0, 24)} "${n.textContent.trim().slice(0, 24)}"`); } }
    }
    return bad;
  };
  for (const theme of themeIds) for (const [pg, cw] of [['index.html', 1000], ['index.html', 1440], ['index.html', 390], ['faq.html', 1000]]) {
    const { ctx, page } = await newPage({ width: cw, height: 900, theme, reduced: true, touch: cw < 800 });
    await page.goto(server.url + pg);
    await page.waitForTimeout(400);
    const bad = await page.evaluate(contrastOf);
    check(`contrast ${theme} ${pg} ${cw}: all text reaches WCAG AA (4.5, large text 3)`, bad.length === 0, bad.slice(0, 4).join(' | '));
    await ctx.close();
  }
  for (const theme of themeIds) {   // the BIOS checklist (what the QR code opens) with a sample PC, in every colour theme
    const { ctx, page } = await newPage({ width: 390, height: 844, theme, reduced: true, touch: true });
    await page.goto(server.url + SAMPLE);
    await page.waitForSelector('#bios-app:not([hidden])');
    const bad = await page.evaluate(contrastOf);
    check(`contrast ${theme} BIOS checklist 390: all text reaches WCAG AA`, bad.length === 0, bad.slice(0, 4).join(' | '));
    await ctx.close();
  }

  // no word, heading or button is cut off at the right edge (the page clips sideways overflow, so a long word like "Datenschutzerklärung" would just vanish)
  for (const [width, pg] of [...[320, 360, 390].flatMap((w) => ['index.html', 'faq.html', 'impressum.html', 'datenschutz.html', 'bios.html', 'does-not-exist'].map((p) => [w, p])), ...[720, 820, 900, 960, 1024, 1100, 1280, 1440].map((w) => [w, 'index.html'])]) {
    const { ctx, page } = await newPage({ width, height: 800, reduced: true, touch: width < 800 });
    await page.goto(server.url + pg);
    await page.waitForTimeout(300);
    const cut = await page.evaluate(() => [...document.querySelectorAll('h1, h2, h3, h4, p, li, dd, dt, summary, a.btn, button, .seg-btn, .tile, .chipbtn')].filter((e) => { if (e.closest('.visually-hidden, thead, [hidden]')) return false; const cs = getComputedStyle(e); return cs.display !== 'none' && e.clientWidth > 0 && e.scrollWidth > e.clientWidth + 1 && !['auto', 'scroll'].includes(cs.overflowX); }).map((e) => e.tagName.toLowerCase() + '.' + String(e.className).slice(0, 20) + ' "' + e.textContent.trim().slice(0, 24) + '" ' + e.scrollWidth + '>' + e.clientWidth).slice(0, 4));
    check(`nothing is cut off sideways: ${pg} at ${width} px`, cut.length === 0, cut.join(' | '));
    await ctx.close();
  }

  // nothing below 12 px, on a phone and on a desktop
  for (const [width, height, pg] of [[390, 844, 'index.html'], [1440, 900, 'index.html'], [390, 844, 'faq.html']]) {
    const { ctx, page } = await newPage({ width, height, reduced: true, touch: width < 800 });
    await page.goto(server.url + pg);
    await page.waitForTimeout(300);
    const tiny = await page.evaluate(() => { const out = []; const w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT); let n; while ((n = w.nextNode())) { const e = n.parentElement; if (!n.textContent.trim() || !e || e.closest('svg, script, style, .visually-hidden, [hidden]')) continue; const cs = getComputedStyle(e); if (cs.display === 'none' || cs.visibility === 'hidden' || !e.getBoundingClientRect().width) continue; if (parseFloat(cs.fontSize) < 11.99) out.push(e.tagName + '.' + e.className + ' ' + cs.fontSize); } return [...new Set(out)]; });
    check(`type size ${pg} ${width}: no visible text below 12 px`, tiny.length === 0, tiny.slice(0, 4).join(' | '));
    await ctx.close();
  }

  // Spiele-Boost: the three "Boosten" buttons sit on one line even when a store name wraps
  {
    const { ctx, page } = await newPage({ width: 1440, height: 900 });
    await page.goto(server.url);
    await toScene(page, 'boost', 900);
    const tops = await page.$$eval('.tiles .t-act', (els) => els.map((e) => Math.round(e.getBoundingClientRect().top)));
    check('Spiele-Boost: the buttons of all game tiles line up', tops.length === 3 && Math.max(...tops) - Math.min(...tops) <= 1, tops.join(','));
    await ctx.close();
  }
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
