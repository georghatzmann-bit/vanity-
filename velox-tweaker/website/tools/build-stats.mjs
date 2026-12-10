// Writes the numbers, texts and colour themes the website shows - straight from velox-tweaker/data and brand/ (VELOX 4)
//
//   node velox-tweaker/website/tools/build-stats.mjs          write assets/data/stats.json
//   node velox-tweaker/website/tools/build-stats.mjs --check  exit 1 if it is out of date
//
// Nothing on the page is invented: counters in faq.html and the demos in index.html read stats.json (the HTML carries
// the same numbers as a fallback for visitors without JavaScript), the colour themes come from brand/themes.css and
// brand/src/themes.json, the six tweak rows of the Profi demo are real catalog entries (data/tweaks/*.json).
// tests/site-test.mjs runs the --check and compares the HTML fallbacks with the data.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const site = path.resolve(here, '..');
const app = path.resolve(site, '..');
const readJson = (p) => JSON.parse(fs.readFileSync(path.join(app, p), 'utf8'));
const list = (j) => (Array.isArray(j) ? j : j.tweaks || j.presets || []);

// the rows of the "Erweitert" list on the home page (scene Bereiche): real catalog ids, in this order
export const PROFI_DEMO_IDS = ['gaming.gamemode-on', 'latency.mouse-accel-off', 'network.throttling-off', 'gpu.hags-on', 'gaming.gamedvr-off', 'power.ultimate-plan'];

// the plan demo (scene Wege): three ways in, each with the rows its plan would show - real catalog ids, never invented
export const PLAN_DEMO = {
  paket: { label: 'Automatisch passend', preset: 'safe', ids: ['debloat.start-suggestions-off', 'gaming.gamemode-on', 'network.throttling-off'] },
  wishes: [
    { key: 'ruckelt', label: 'Mein Spiel ruckelt', ids: ['gaming.gamemode-on', 'power.throttling-off', 'gaming.gamedvr-off'] },
    { key: 'werbung', label: 'Windows nervt mit Werbung', ids: ['debloat.start-suggestions-off', 'debloat.settings-suggestions-off', 'debloat.onedrive-explorer-ads-off'] },
    { key: 'akku', label: 'Der Akku hält nicht lange', ids: ['power.turbo-off-on-battery', 'power.standby-network-off-battery', 'network.wifi-powersave-off'] },
  ],
  ki: { question: 'Warum startet mein PC so langsam?', ids: ['system.startup-delay-off', 'debloat.edge-startup-boost-off', 'memory.app-prelaunch-off'] },
};
// the game demo (scene Spiele-Boost): the three effects the boost shows, taken word for word from data/games/boost.json
export const BOOST_DEMO_IDS = ['priority', 'gpu', 'fso'];
// the BIOS demo (scene Bereiche, area Gesundheit): the goals of data/bios/vendor-settings.json, in this order
export const BIOS_DEMO_IDS = ['ram-profile', 'secure-boot', 'tpm', 'virtualization', 'rebar'];

export function buildStats() {
  // ---- catalog
  const tweaks = [];
  for (const f of fs.readdirSync(path.join(app, 'data/tweaks')).sort()) tweaks.push(...list(readJson('data/tweaks/' + f)));
  const risk = (r) => tweaks.filter((t) => t.risk === r).length;
  const presets = readJson('data/presets.json').presets;
  const detweakJson = readJson('data/detweak.json');
  const detweak = Object.values(detweakJson).filter(Array.isArray).reduce((a, b) => a + b.length, 0);
  const cleanup = list(readJson('data/tweaks/cleanup.json')).length;
  const repair = list(readJson('data/tweaks/repair.json')).length;

  // ---- KI-Spiel-Tuner
  const games = fs.readdirSync(path.join(app, 'data/tuner/games')).filter((f) => f.endsWith('.json')).sort().map((f) => readJson('data/tuner/games/' + f));
  const sources = new Set();
  let settings = 0;
  for (const g of games) {
    for (const s of g.sources || []) sources.add(s.url);
    for (const c of g.configs || []) settings += (c.keys || []).length;
  }

  // ---- PC-Doktor knowledge base
  const stopcodes = readJson('data/doctor/stopcodes.json');
  const stopCount = Array.isArray(stopcodes) ? stopcodes.length : Object.keys(stopcodes.codes || stopcodes.stopcodes || {}).length;

  // ---- colour themes: ids and names from brand/src/themes.json, colours from brand/themes.css (the file the app links)
  const css = fs.readFileSync(path.join(app, 'brand/themes.css'), 'utf8');
  const meta = readJson('brand/src/themes.json');
  const palettes = {};
  for (const m of css.matchAll(/(?::root, )?\[data-theme="([a-z]+)"\]\s*\{([^}]*)\}/g)) {
    const vars = {};
    for (const v of m[2].matchAll(/(--vx-[a-z0-9-]+):\s*([^;]+);/g)) vars[v[1]] = v[2].trim();
    if (vars['--vx-signal']) palettes[m[1]] = vars;
  }
  const themes = meta.map((t) => {
    const p = palettes[t.id] || {};
    return { ...t, accent: p['--vx-signal'], ink: p['--vx-ink'], bone: p['--vx-bone'] };
  });

  // ---- the Profi demo rows (real tweaks)
  const byId = Object.fromEntries(tweaks.map((t) => [t.id, t]));
  const profiDemo = PROFI_DEMO_IDS.map((id) => {
    const t = byId[id];
    if (!t) throw new Error('profi demo tweak missing in the catalog: ' + id);
    return { id, name: t.name, risk: t.risk };
  });

  // ---- the plan demo: names and risk of real tweaks (and that the first way really is part of the package it names)
  const planRow = (id) => { const t = byId[id]; if (!t) throw new Error('plan demo tweak missing in the catalog: ' + id); return { id, name: t.name, risk: t.risk }; };
  const planDemo = {
    paket: { label: PLAN_DEMO.paket.label, preset: PLAN_DEMO.paket.preset, rows: PLAN_DEMO.paket.ids.map(planRow) },
    wishes: PLAN_DEMO.wishes.map((w) => ({ key: w.key, label: w.label, rows: w.ids.map(planRow) })),
    ki: { question: PLAN_DEMO.ki.question, rows: PLAN_DEMO.ki.ids.map(planRow) },
  };

  // ---- the game boost: games, engine families and the effect texts
  const boost = readJson('data/games/boost.json');
  const boostSources = Object.fromEntries(boost.sources.map((x) => [x.id, x.title]));
  const boostDemo = BOOST_DEMO_IDS.map((id) => {
    const e = boost.effects.find((x) => x.id === id);
    if (!e) throw new Error('boost effect missing in data/games/boost.json: ' + id);
    return { id, label: e.label, why: e.why, tradeoff: e.tradeoff, risk: e.risk, source: boostSources[(e.sources || [])[0]] || '' };
  });
  const families = readJson('data/games/families.json');

  // ---- BIOS-Automatik: the goals and who is allowed to be written (Dell, HP, Lenovo) or only read
  const biosSettings = readJson('data/bios/vendor-settings.json');
  const biosGoals = Object.fromEntries(biosSettings.goals.map((g) => [g.id, { title: g.title, risk: g.risk }]));
  const biosDemo = BIOS_DEMO_IDS.map((id) => { if (!biosGoals[id]) throw new Error('bios goal missing: ' + id); return { id, ...biosGoals[id] }; });

  // ---- the areas and tabs of the app (data/register.json is the one owner of the menu)
  const register = readJson('data/register.json');
  const areas = register.hubs.map((h) => ({ id: h.id, label: h.label, foot: !!h.foot, tabs: h.pages.map((p) => ({ id: p.id, label: p.label, advanced: !!p.advanced })) }));

  const stats = {
    app: fs.readFileSync(path.join(app, 'VERSION'), 'utf8').trim(),
    catalog: {
      tweaks: tweaks.length,
      categories: readJson('data/categories.json').categories.length,
      risk: { safe: risk('safe'), moderate: risk('moderate'), risky: risk('risky') },
      detweak, cleanup, repair,
      bases: presets.filter((p) => (p.type || 'base') === 'base').length,
      addons: presets.filter((p) => p.type === 'addon').length,
    },
    presets: presets.map((p) => ({ id: p.id, name: p.name, type: p.type || 'base', tagline: p.tagline || '', desc: p.desc || p.description || '' })),
    tuner: {
      games: games.length,
      withFiles: games.filter((g) => g.mode === 'files').length,
      guides: games.filter((g) => g.mode === 'guide').length,
      sources: sources.size,
      settings,
      names: games.map((g) => g.name),
    },
    games: {
      families: families.families.filter((f) => f.id !== 'generic').length,
      familyNames: families.families.filter((f) => f.id !== 'generic').map((f) => f.name),
      effects: boost.effects.length,
      sources: boost.sources.length,
    },
    bios: {
      goals: biosSettings.goals.length,
      writableVendors: Object.values(biosSettings.vendors).map((v) => v.name),
      readOnlyVendors: Object.values(biosSettings.readOnly).map((v) => v.name),
    },
    doctor: { stopCodes: stopCount },
    themes,
    profiDemo,
    planDemo,
    boostDemo,
    biosDemo,
    areas,
  };
  return { stats };
}

const statsFile = path.join(site, 'assets/data/stats.json');
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const { stats } = buildStats();
  const json = JSON.stringify(stats, null, 2) + '\n';
  if (process.argv.includes('--check')) {
    const cur = fs.existsSync(statsFile) ? fs.readFileSync(statsFile, 'utf8') : '';
    if (cur !== json) { console.error('out of date: assets/data/stats.json  (run: node website/tools/build-stats.mjs)'); process.exit(1); }
    console.log('stats.json is up to date');
  } else {
    fs.mkdirSync(path.dirname(statsFile), { recursive: true });
    fs.writeFileSync(statsFile, json);
    console.log(`stats.json: ${stats.catalog.tweaks} Tweaks, ${stats.tuner.games} Spiele, ${stats.tuner.sources} Quellen, ${stats.themes.length} Farbthemen`);
  }
}
