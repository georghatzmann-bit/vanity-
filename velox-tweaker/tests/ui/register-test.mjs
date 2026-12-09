#!/usr/bin/env node
// VELOX 4 - the UI half of the register guard (docs/V4-ARCHITECTURE.md section 6). Static: it reads data/register.json
// and the source of ui/js and fails when duplication comes back:
//   - a page of the register without a module, a module without a register entry, a title that is not the tab label
//   - a UI file that starts a job (or calls a route) of a capability it neither owns nor is listed for
//   - a "primitive" job (apply, revert, restore, lab-net, ...) started by any UI file
//   - catalog switches rendered by a page that is not the home of a catalog category
//   - a link to a page that does not exist, or a leftover of the removed Einfach/Profi mode
//
//   node tests/ui/register-test.mjs          (standalone, exit code 1 on failure)
//   imported by tests/ui/run-ui-tests.mjs     (runs first, in --mock and --real)
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const appRoot = path.resolve(here, '..', '..');

function walk(dir) {
  const out = [];
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) { if (e.name !== 'brand') out.push(...walk(p)); } else if (e.name.endsWith('.js')) out.push(p);
  }
  return out;
}
const rel = (p) => path.relative(appRoot, p).split(path.sep).join('/');
/** Source without comments (a comment may name a job or an old word). */
function code(text) {
  return text.replace(/\/\*[\s\S]*?\*\//g, '').split('\n').map(l => l.replace(/^\s*\/\/.*$/, '').replace(/([;{},)\s])\/\/ .*$/, '$1')).join('\n');
}

export function runRegisterTest() {
  const fails = [];
  const fail = (m) => fails.push(m);
  const reg = JSON.parse(fs.readFileSync(path.join(appRoot, 'data', 'register.json'), 'utf8'));
  const files = walk(path.join(appRoot, 'ui', 'js')).map(p => ({ file: rel(p), text: fs.readFileSync(p, 'utf8') })).map(f => Object.assign(f, { code: code(f.text) }));
  const byFile = new Map(files.map(f => [f.file, f]));

  // ---------------------------------------------------------------- pages
  const regPages = new Map();   // id -> { hub, label, advanced, deep }
  for (const hub of reg.hubs) for (const p of hub.pages) {
    if (regPages.has(p.id)) fail('Seite ' + p.id + ' steht zweimal im Register');
    regPages.set(p.id, Object.assign({ hub: hub.id }, p));
  }
  const modPages = new Map();   // id -> { file, title }
  const pagesOfFile = new Map();
  for (const f of files) {
    if (!f.file.startsWith('ui/js/pages/')) continue;
    for (const m of f.code.matchAll(/\bid: '([a-z-]+)', title: '([^']+)', icon: '[A-Za-z]+', desc: '/g)) {
      if (modPages.has(m[1])) fail('Seite ' + m[1] + ' hat zwei Module: ' + modPages.get(m[1]).file + ' und ' + f.file);
      modPages.set(m[1], { file: f.file, title: m[2] });
      pagesOfFile.set(f.file, (pagesOfFile.get(f.file) || []).concat([m[1]]));
    }
  }
  for (const [id, p] of regPages) {
    const mod = modPages.get(id);
    if (!mod) { fail('Seite ' + id + ' steht im Register, hat aber kein Modul in ui/js/pages'); continue; }
    if (mod.title !== p.label) fail('Seite ' + id + ': der Titel des Moduls („' + mod.title + '“) ist nicht der Reiter-Name des Registers („' + p.label + '“)');
  }
  for (const [id, mod] of modPages) if (!regPages.has(id)) fail('Modul ' + mod.file + ' definiert die Seite ' + id + ', die nicht im Register steht - eine Seite ohne Platz im Register ist nicht erreichbar');
  const app = byFile.get('ui/js/app.js');
  const pagesList = /const PAGES = \[([^\]]+)\]/.exec(app.code);
  if (!pagesList) fail('ui/js/app.js: die Liste PAGES wurde nicht gefunden');
  else if (pagesList[1].split(',').map(s => s.trim()).filter(Boolean).length !== regPages.size) fail('ui/js/app.js: PAGES hat ' + pagesList[1].split(',').length + ' Einträge, das Register ' + regPages.size + ' Seiten');
  for (const [id, p] of regPages) {
    const mod = modPages.get(id);
    if (!mod) continue;
    const src = byFile.get(mod.file).code;
    const comps = Object.entries(reg.ui.components).filter(([, page]) => page === id).map(([file]) => (byFile.get(file) || { code: '' }).code);
    const usesSimple = /\bisSimple\(\)/.test(src) || comps.some(c => /\bisSimple\(\)/.test(c));
    if (p.deep && !usesSimple) fail('Seite ' + id + ' ist im Register „deep“, fragt aber nie ctx.isSimple()');
    if (!p.deep && /\bisSimple\(\)/.test(src) && (pagesOfFile.get(mod.file) || []).length === 1) fail('Seite ' + id + ' hat einen Erweitert-Teil (ctx.isSimple()), im Register fehlt „deep“: true');
  }
  for (const [alias, to] of Object.entries(reg.aliases)) if (!regPages.has(to)) fail('Alias ' + alias + ' zeigt auf die unbekannte Seite ' + to);

  // ---------------------------------------------------------------- who a file is
  const overlays = new Map((reg.overlays || []).map(o => [o.file, o.id]));
  function identities(file) {
    const ids = new Set([path.basename(file)]);
    for (const p of pagesOfFile.get(file) || []) ids.add(p);
    if (reg.ui.components[file]) ids.add(reg.ui.components[file]);
    if (reg.ui.shell.includes(file)) ids.add('shell');
    if (reg.ui.services[file]) ids.add('service:' + file);
    if (overlays.has(file)) { ids.add('overlay:' + overlays.get(file)); ids.add(overlays.get(file)); }
    return ids;
  }
  for (const f of files) {
    if (!f.file.startsWith('ui/js/pages/')) continue;
    if (!(pagesOfFile.get(f.file) || []).length && !reg.ui.components[f.file] && !overlays.has(f.file)) fail(f.file + ' ist weder eine Seite noch als Baustein einer Seite im Register eingetragen (ui.components)');
  }
  for (const file of Object.keys(reg.ui.components).concat(Object.keys(reg.ui.services), reg.ui.shell)) if (!byFile.has(file)) fail('Register nennt die Datei ' + file + ', die es nicht gibt');

  // ---------------------------------------------------------------- jobs
  const capOfJob = new Map();
  for (const c of reg.capabilities) for (const j of c.jobs || []) { if (capOfJob.has(j)) fail('Job-Typ ' + j + ' gehört zwei Fähigkeiten'); capOfJob.set(j, c); }
  const allowed = (c, ids, withSummaries) => [c.page].concat(c.launchers || [], withSummaries ? (c.summaries || []) : []).some(x => ids.has(x));
  const usedJobs = new Set();
  for (const f of files) {
    const ids = identities(f.file);
    for (const m of f.code.matchAll(/(?:runJob|startJob)\(\s*'([a-z][a-z-]*)'/g)) {
      const job = m[1]; usedJobs.add(job);
      const c = capOfJob.get(job);
      if (!c) { fail(f.file + ' startet den Job „' + job + '“, der in keiner Fähigkeit des Registers steht'); continue; }
      if ((c.primitives || []).includes(job)) { fail(f.file + ' startet den Baustein-Job „' + job + '“ direkt - das geht nur über ' + (c.id === 'plan.engine' || c.id === 'undo.restore' ? 'ctx.plan (ui/js/plan.js)' : 'den Job der Fähigkeit ' + c.id)); continue; }
      if (!allowed(c, ids, false)) fail(f.file + ' startet den Job „' + job + '“ der Fähigkeit ' + c.id + ' (Besitzer: ' + c.page + '). Verlinke auf die Besitzer-Seite oder trag die Datei als launcher ein - dann aber über den gemeinsamen Baustein.');
    }
  }
  // every job the UI starts exists in the mock too (the --mock suite would otherwise test nothing)
  const mockText = fs.readdirSync(here).filter(n => /^mock-.*\.mjs$/.test(n)).map(n => fs.readFileSync(path.join(here, n), 'utf8')).join('\n');
  for (const job of usedJobs) if (!new RegExp("(?:async\\s+)?'?" + job.replace(/-/g, '\\-') + "'?\\s*\\(").test(mockText)) fail('Der Mock (tests/ui/mock-*.mjs) kennt den Job „' + job + '“ nicht');

  // ---------------------------------------------------------------- routes
  const routeOwners = [];
  for (const c of reg.capabilities) for (const r of c.routes || []) routeOwners.push({ prefix: r, cap: c });
  const infra = reg.infrastructure.routes || [];
  for (const f of files) {
    if (f.file === 'ui/js/api.js') continue;   // the HTTP layer itself
    const ids = identities(f.file);
    for (const m of f.code.matchAll(/'(\/api\/[A-Za-z0-9/_-]+)/g)) {
      const route = m[1];
      if (infra.some(p => route.startsWith(p))) continue;
      const own = routeOwners.filter(o => route.startsWith(o.prefix) || (o.prefix.startsWith(route) && route.endsWith('/'))).sort((a, b) => b.prefix.length - a.prefix.length);
      if (!own.length) { fail(f.file + ' ruft ' + route + ' auf - die Route hat keinen Besitzer im Register'); continue; }
      if (!own.some(o => allowed(o.cap, ids, true))) fail(f.file + ' ruft ' + route + ' auf (Fähigkeit ' + own[0].cap.id + ', Besitzer: ' + own[0].cap.page + ') und ist dort weder launcher noch summary');
    }
  }

  // ---------------------------------------------------------------- catalog switches: one home per category
  const homes = new Set([reg.catalog.default].concat(Object.values(reg.catalog.homes)));
  for (const f of files) {
    const imp = /import \{([^}]*)\} from '\.\.?\/tweakrow\.js'/.exec(f.code);
    if (!imp || !/\b(renderList|tweakRow)\b/.test(imp[1])) continue;
    const ids = identities(f.file);
    if (![...ids].some(x => homes.has(x))) fail(f.file + ' zeichnet Katalog-Schalter (renderList / tweakRow), ist aber keine Heimat einer Katalog-Kategorie. Zeig eine Zusammenfassung und verlinke: ctx.navigate(\'' + reg.catalog.default + '\', { category })');
  }
  const own = /export const OWN_PAGES = new Set\(\[([^\]]*)\]\)/.exec((byFile.get('ui/js/pages/tweaks.js') || { code: '' }).code);
  const ownSet = own ? own[1].split(',').map(s => s.trim().replace(/'/g, '')).filter(Boolean).sort().join(',') : null;
  if (ownSet !== Object.keys(reg.catalog.homes).sort().join(',')) fail('ui/js/pages/tweaks.js OWN_PAGES (' + ownSet + ') passt nicht zu catalog.homes des Registers (' + Object.keys(reg.catalog.homes).sort().join(',') + ')');

  // ---------------------------------------------------------------- links lead somewhere
  for (const f of files) {
    for (const m of f.code.matchAll(/\b(?:navigate|openAdvanced|moreControl|moreControlLink)\(\s*(?:ctx,\s*)?'([a-z][a-z-]*)'/g)) {
      if (!regPages.has(m[1]) && !reg.aliases[m[1]]) fail(f.file + ' verlinkt auf „' + m[1] + '“ - das ist weder eine Seite noch ein Alias');
    }
  }

  // ---------------------------------------------------------------- one interface: no leftovers of the global mode
  const OLD = /\buiMode\b|\buiHintSeen\b|\bisEinfach\b|\bEINFACH_[A-Z]+\b|data-uimode|dataset\.uimode|mode-switch|\bsetMode\(|\bprofiNote\b|settings-link/;
  const texts = files.map(f => ({ file: f.file, code: f.code })).concat(['ui/index.html'].map(file => ({ file, code: fs.readFileSync(path.join(appRoot, file), 'utf8').replace(/<!--[\s\S]*?-->/g, '') })),
    fs.readdirSync(path.join(appRoot, 'ui', 'css')).map(n => ({ file: 'ui/css/' + n, code: fs.readFileSync(path.join(appRoot, 'ui', 'css', n), 'utf8').replace(/\/\*[\s\S]*?\*\//g, '') })));
  for (const t of texts) { const m = OLD.exec(t.code); if (m) fail(t.file + ' enthält noch „' + m[0] + '“ - den globalen Modus Einfach/Profi gibt es nicht mehr (ctx.isSimple(), „Erweitert“ pro Bereich)'); }
  const WORDS = /['"`>][^'"`<\n]*(?:in Profi\b|auf Profi\b|zu Profi\b|Profi-Seite|Mehr Kontrolle|unter „Sicherungen“)[^'"`<\n]*['"`<]/;
  for (const t of texts) { const m = WORDS.exec(t.code); if (m) fail(t.file + ' sagt dem Nutzer noch „' + m[0].slice(1, 70) + '…“ - es heißt „Erweitert“ bzw. „Rückgängig“'); }

  return { fails, stats: { pages: regPages.size, capabilities: reg.capabilities.length, jobsStartedByUi: usedJobs.size, files: files.length } };
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const r = runRegisterTest();
  for (const f of r.fails) console.log('FAIL  ' + f);
  console.log((r.fails.length ? 'FAILED' : 'OK') + ': ' + r.stats.pages + ' Seiten, ' + r.stats.capabilities + ' Fähigkeiten, ' + r.stats.jobsStartedByUi + ' Job-Typen aus der Oberfläche, ' + r.stats.files + ' Dateien, ' + r.fails.length + ' Verstöße');
  process.exit(r.fails.length ? 1 : 0);
}
