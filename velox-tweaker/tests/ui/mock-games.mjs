// VELOX 4 step C (Spiele) for the UI mock backend (tests/ui/mock-server.mjs): the jobs game-edit, game-profile,
// game-profile-apply, game-bench and game-auto, GET /api/games/state and /api/games/auto/<id>, and the new fields of
// games-detect (family, variant, own name/logo, profile, hidden games, hints). Texts, effects and sources are the backend's own
// output for its fake PC (tests/ui/games-sample.json, captured from core/GamesBoost.ps1 / core/GamesAuto.ps1);
// what is applied follows the backend's rules (levels, "waiting" while the game runs, undo through the same list).
// The --real run uses the real backend.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
let SAMPLE = null;
const sample = () => { if (!SAMPLE) SAMPLE = JSON.parse(fs.readFileSync(path.join(here, 'games-sample.json'), 'utf8')); return SAMPLE; };
const clone = (o) => JSON.parse(JSON.stringify(o));
const pad = (n) => String(n).padStart(2, '0');
const isoNow = () => { const d = new Date(); return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + 'T' + pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds()); };

const G = { fixture: 'pc', states: new Map(), overrides: new Map(), manual: [], runs: new Map(), seq: 0, ready: new Set(), presentMon: true, fallback: false, noEffect: false, hidden: new Map() };
export function resetGames() { Object.assign(G, { fixture: 'pc', states: new Map(), overrides: new Map(), manual: [], runs: new Map(), seq: 0, ready: new Set(), presentMon: true, fallback: false, noEffect: false, hidden: new Map() }); }

// ------------------------------------------------------------------ the games
// pc4 = the fixture PC of the Retrac case (tests/fixtures/games/pc4): an official Fortnite next to a community client with an old build,
// a Counter-Strike copy outside Steam, an Unreal game without schema and a Unity game found by its files.
const FAMILY = { cs2: 'source', gta5: 'rage', fivem: 'rage', fortnite: 'unreal', valorant: 'unreal', ironharbor: 'unreal', skycourier: 'unity', lanternkeep: 'generic' };
const PC4_EXTRA = [
  { id: 'retrac', name: 'Fortnite – Retrac (Kapitel 2 · Season 2, Version 12.41)', exe: 'FortniteClient-Win64-Shipping.exe', path: 'D:\\Retrac\\Builds\\Fortnite-12.41\\FortniteGame\\Binaries\\Win64\\FortniteClient-Win64-Shipping.exe', source: 'other',
    family: 'unreal', familyGame: 'fortnite', variant: { of: 'fortnite', baseName: 'Fortnite', label: 'Retrac', version: '12.41', season: 'Kapitel 2 · Season 2', engine: '4.23', origin: 'outside-store' }, tunerKey: 'fortnite' },
  { id: 'lumenisles', name: 'Lumen Isles', exe: 'LumenIsles-Win64-Shipping.exe', path: 'D:\\Games\\Lumen Isles\\LumenIsles\\Binaries\\Win64\\LumenIsles-Win64-Shipping.exe', source: 'other', family: 'unreal', familyGame: '', variant: null, tunerKey: 'f-unreal-78b1fd265c' },
  { id: 'cratetycoon', name: 'Crate Tycoon', exe: 'CrateTycoon.exe', path: 'D:\\Games\\Crate Tycoon\\CrateTycoon.exe', source: 'other', family: 'unity', familyGame: '', variant: null, tunerKey: 'g-8753194cea' },
  { id: 'cs2old', name: 'Counter-Strike 2 – Old Build', exe: 'cs2.exe', path: 'D:\\Games\\CS2 Old\\game\\bin\\win64\\cs2.exe', source: 'other', family: 'source', familyGame: 'cs2', variant: { of: 'cs2', baseName: 'Counter-Strike 2', label: 'Old Build', version: '', season: '', engine: '', origin: 'outside-store' }, tunerKey: 'cs2', baseId: 'cs2' }
];
const familyName = (id) => ((sample().families.find(f => f.id === id) || {}).name) || (id === 'generic' ? 'Allgemein' : id);
const ONLINE = new Set(['fortnite', 'valorant', 'cs2', 'gta5', 'fivem', 'retrac', 'cs2old']);

const boostOf = (sg, p) => { const r = (sg || []).find(x => String(x.path).toLowerCase() === String(p).toLowerCase()); return Object.assign({ priority: false, gpu: false, fso: false }, r && r.boost); };
/** The new fields of games-detect on top of the mock's list. */
export function decorateGames(list, settingsGames) {
  let out = list.map(g => Object.assign({}, g));
  if (G.fixture === 'pc4') {
    // the extras are detected games, not manual ones: a boost record of the world's settings.games must not list them a second time
    const extraPaths = new Set(PC4_EXTRA.map(x => x.path.toLowerCase()));
    out = out.filter(g => !(g.source === 'manual' && extraPaths.has(String(g.path).toLowerCase())));
    for (const x of PC4_EXTRA) out.push({ id: x.id, name: x.name, exe: x.exe, path: x.path, source: x.source, boost: boostOf(settingsGames, x.path), art: x.baseId ? { cover: true, icon: false, shape: 'wide', v: 'm1', source: 'base', baseId: x.baseId } : { cover: false, icon: false, shape: null, v: '', source: 'none' }, _x: x });
  }
  for (const m of G.manual) if (!out.some(g => g.id === m.id)) out.push(Object.assign({}, m));
  const res = [];
  for (const g of out) {
    const x = g._x; delete g._x;
    const ov = G.overrides.get(g.id) || {};
    const autoFam = x ? x.family : (FAMILY[g.id] || g.family || 'generic');
    const e = Object.assign(g, {
      autoName: g.autoName || g.name, family: ov.family || autoFam, autoFamily: autoFam, familyGame: x ? x.familyGame : (g.id === 'fortnite' ? 'fortnite' : g.id === 'cs2' ? 'cs2' : ''),
      variant: x ? x.variant : null, detectedBy: x ? ['dir-scan', 'exe', 'folder'] : g.source === 'manual' ? ['manual'] : ['store:' + g.source],
      config: { project: '', projects: [], found: false, path: '' }, own: { name: !!ov.name, logo: !!ov.logo, family: !!ov.family }, hidden: false, tunerKey: x ? x.tunerKey : g.id,
      profile: briefOf(g.id)
    });
    if (ov.name) e.name = ov.name;
    e.familyName = familyName(e.family);
    if (ov.logo) e.art = Object.assign({}, e.art, { icon: true, cover: false, shape: null, v: 'own' + ov.logo.length, source: 'own' });
    else e.art = Object.assign({ source: e.art && (e.art.cover || e.art.icon) ? 'store' : 'none' }, e.art);
    if (G.hidden.has(g.id)) continue;
    res.push(e);
  }
  return res;
}
export function detectMeta() {
  const hidden = [];
  for (const [id, x] of G.hidden) hidden.push({ id, name: x.name, path: x.path, source: x.source });
  return { hiddenGames: hidden, suggestions: G.fixture === 'pc4' ? clone(sample().suggestions) : [], families: clone(sample().families), stats: { ms: 120, dirsScanned: 48, truncated: false } };
}
/** A variant without art of its own shows the cover of its base game (art.source 'base'). */
export function artBase(id) { const x = PC4_EXTRA.find(e => e.id === id && e.baseId); return x ? x.baseId : null; }
/** Own logos are served like the real backend does: icon request of a game with a logo. */
export function ownLogo(id) {
  const ov = G.overrides.get(id);
  if (!ov || !ov.logo) return null;
  const m = /^data:(image\/[a-z.+-]+);base64,(.+)$/i.exec(ov.logo);
  return m ? { type: m[1], buf: Buffer.from(m[2], 'base64') } : null;
}

// ------------------------------------------------------------------ state per game
function stOf(id) {
  let s = G.states.get(id);
  if (!s) { s = { level: 'auto', goal: 'balanced', applied: {}, toggles: {}, history: [], bench: null, ki: null }; G.states.set(id, s); }
  return s;
}
function briefOf(id) {
  const s = G.states.get(id);
  const n = s ? Object.keys(s.applied).length : 0;
  return { level: n ? s.level : 'off', applied: n, ki: !!(s && s.ki) };
}
const hist = (s, text) => { s.history = [{ t: isoNow(), text }].concat(s.history).slice(0, 40); };

// ------------------------------------------------------------------ the profile
function effectsFor(g, s, level, toggles, goal) {
  const family = g.family || 'generic';
  const online = ONLINE.has(g.id);
  const out = [];
  for (const t of sample().effects) {
    const e = clone(t);
    let na = e.na || '';
    if (e.id === 'config' && !['unreal', 'source'].includes(family)) na = 'Für dieses Spiel gibt es noch kein Schema – die Grafik-Einstellungen kann VELOX nicht sicher ändern.';
    if (e.id === 'dscp' && !online) na = 'Dieses Spiel ist nicht online – nichts zu markieren.';
    if (e.id === 'launch' && !na && family !== 'source') na = 'Für dieses Spiel gibt es keine geprüften Startoptionen.';
    const auto = !na && !!e.autoDefault && e.kind !== 'advise';
    delete e.autoDefault;
    const applied = !!s.applied[e.id];
    const waiting = !na && e.kind === 'config' && g.running ? 'Das Spiel läuft – die Grafik-Einstellungen warten, bis es geschlossen ist.' : '';
    let selected;
    if (na || e.kind === 'advise') selected = false;
    else if (level === 'custom') selected = e.id in toggles ? !!toggles[e.id] : (applied || auto);
    else if (level === 'ki') selected = applied;
    else selected = auto;
    e.na = na; e.auto = auto; e.applied = applied; e.byVelox = applied; e.selected = selected; e.waiting = waiting;
    if (e.kind === 'config' && e.preview) e.preview.goal = goal;
    e.state = na ? 'na' : e.kind === 'advise' ? 'advice' : selected && applied ? 'on' : selected && waiting ? 'waiting' : selected ? 'will-apply' : applied ? 'will-revert' : 'off';
    out.push(e);
  }
  return out;
}
function profileOf(g, level, toggles, goal) {
  const s = stOf(g.id);
  level = level || s.level;
  if (!['auto', 'custom', 'ki', 'off'].includes(level)) level = 'auto';
  goal = goal || s.goal;
  const tg = toggles || s.toggles;
  const eff = effectsFor(g, s, level === 'off' ? 'auto' : level, tg, goal);
  const sel = eff.filter(e => e.selected), appl = eff.filter(e => e.applied && e.kind !== 'advise');
  return {
    game: { id: g.id, name: g.name, exe: g.exe, path: g.path, source: g.source, family: g.family, familyName: g.familyName, familyGame: g.familyGame, variant: g.variant || null, tunerKey: g.tunerKey, online: ONLINE.has(g.id), competitive: ['fortnite', 'valorant', 'cs2'].includes(g.id), running: !!g.running },
    level, goal, goals: clone(sample().goals), levels: clone(sample().levels), groups: clone(sample().groups), effects: eff,
    summary: { selected: sel.length, applied: appl.length, advice: eff.filter(e => e.kind === 'advise').length, na: eff.filter(e => e.na).length, needsGameClosed: sel.some(e => e.kind === 'config' && !e.applied), running: !!g.running, measurable: sel.filter(e => e.measurable).length },
    bench: s.bench ? clone(s.bench) : null, history: clone(s.history), ki: s.ki ? clone(s.ki) : null, family: { id: g.family, name: g.familyName }, hardware: clone(sample().hardware), honesty: sample().honesty
  };
}

export function createGames({ W, saveBackup }) {
  /** the game as games-detect shows it (decorated); the mock list lives in W().__gameList after a detect, else the settings' manual games */
  const findGame = (id) => {
    const list = (W().__gameList || []);
    let g = list.find(x => x.id === id);
    if (g) return g;
    const s = (W().settings.games || []).find(x => x.id === id);
    if (s) return decorateGames([Object.assign({ source: 'manual' }, s)], W().settings.games).find(x => x.id === id);
    const hid = G.hidden.get(id);
    if (hid) { const saved = G.hidden; G.hidden = new Map(); try { g = decorateGames([], W().settings.games).find(x => x.id === id); } finally { G.hidden = saved; } if (g) return g; }
    throw new Error('Spiel nicht gefunden.');
  };
  const setSwitches = (g, applied) => {
    // the three Windows switches live in settings.games like the old game-boost job writes them
    const b = { priority: !!applied.priority, gpu: !!applied.gpu, fso: !!applied.fso };
    let rec = (W().settings.games || []).find(x => x.path.toLowerCase() === g.path.toLowerCase());
    if (!rec) { rec = { id: g.id, name: g.name, exe: g.exe, path: g.path, boost: {} }; W().settings.games.push(rec); }
    rec.boost = b;
    g.boost = Object.assign({}, g.boost, b);
    return b;
  };
  function applyEffects(g, s, want, ctx) {
    const applied = [], reverted = [], failed = [], waiting = [];
    const prof = profileOf(g, s.level, want, s.goal);
    for (const e of prof.effects) {
      if (e.na || e.kind === 'advise') continue;
      const on = e.id in want ? !!want[e.id] : e.selected;
      if (on && !e.applied) {
        if (e.waiting) { waiting.push({ id: e.id, why: 'Das Spiel muss dafür geschlossen sein.' }); continue; }
        s.applied[e.id] = { at: isoNow() }; applied.push(e.id);
      } else if (!on && e.applied) { delete s.applied[e.id]; reverted.push(e.id); }
    }
    setSwitches(g, { priority: !!s.applied.priority, gpu: !!s.applied.gpu, fso: !!s.applied.fso });
    return { applied, reverted, failed, waiting };
  }
  const jobs = {
    async 'game-edit'(p, ctx) {
      await ctx.tick(0.3);
      const op = String(p.op || '');
      if (op === 'add') {
        const path0 = String(p.path || '');
        if (!/^[A-Za-z]:\\.+\.exe$/i.test(path0)) throw new Error('Bitte wähle eine .exe-Datei.');
        const exe = path0.split(/[\\/]/).pop();
        const id = exe.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/-exe$/, '') || 'spiel';
        const name = String(p.name || '').trim() || exe.replace(/\.exe$/i, '');
        const base = { id, name, exe, path: path0, source: 'manual', boost: { priority: false, gpu: false, fso: false }, art: { cover: false, icon: false, shape: null, v: '', source: 'none' } };
        if (p.family && p.family !== 'auto') G.overrides.set(id, Object.assign(G.overrides.get(id) || {}, { family: p.family }));
        G.manual = G.manual.filter(x => x.id !== id); G.manual.push(base);
        if (!(W().settings.games || []).some(x => x.path.toLowerCase() === path0.toLowerCase())) W().settings.games.push({ id, name, exe, path: path0, boost: {} });
        const game = decorateGames([base])[0];
        W().__gameList = (W().__gameList || []).filter(x => x.id !== id).concat([game]);
        return { ok: true, message: name + ' wurde hinzugefügt.', game };
      }
      const id = String(p.id || '');
      const g = findGame(id);
      const ov = G.overrides.get(id) || {};
      if (op === 'rename') { const n = String(p.name || '').replace(/[<>"\\/|*?:]/g, '').trim().slice(0, 60); if (n) ov.name = n; else delete ov.name; }
      else if (op === 'logo') {
        const d = String(p.data || '');
        if (!/^data:image\/(png|jpeg|gif|webp|bmp|x-icon);base64,/i.test(d)) throw new Error('Das ist kein Bild, das VELOX nehmen kann (SVG nicht erlaubt).');
        if (d.length > 2.8 * 1024 * 1024) throw new Error('Das Bild ist größer als 2 MB.');
        ov.logo = d;
      }
      else if (op === 'logo-clear') delete ov.logo;
      else if (op === 'family') { if (!p.family || p.family === 'auto') delete ov.family; else if (sample().families.some(f => f.id === p.family)) ov.family = p.family; else throw new Error('Unbekannte Familie.'); }
      else if (op === 'forget') { if (g.source === 'manual') { G.manual = G.manual.filter(x => x.id !== id); W().settings.games = (W().settings.games || []).filter(x => x.id !== id); } else G.hidden.set(id, { name: g.autoName || g.name, path: g.path, source: g.source }); G.overrides.delete(id); W().__gameList = (W().__gameList || []).filter(x => x.id !== id); return { ok: true, message: 'Das Spiel ist nicht mehr in der Liste.', game: null }; }
      else if (op === 'reset') { for (const k of Object.keys(ov)) delete ov[k]; G.hidden.delete(id); }
      else throw new Error('Unbekannte Aktion.');
      if (Object.keys(ov).length) G.overrides.set(id, ov); else G.overrides.delete(id);
      const fresh = decorateGames([Object.assign({}, g, { name: g.autoName || g.name, art: g.art })].map(x => { delete x.profile; return x; }))[0];
      // keep what decorateGames cannot know (running, launcher art)
      const game = Object.assign({}, g, fresh, { art: fresh.art.source === 'own' ? fresh.art : Object.assign({}, g.art, { source: g.art && (g.art.cover || g.art.icon) ? 'store' : 'none' }), running: g.running });
      if (game.art.source !== 'own' && g.art && g.art.source === 'own') game.art = { cover: false, icon: false, shape: null, v: '', source: 'none' };
      W().__gameList = (W().__gameList || []).map(x => x.id === id ? game : x);
      return { ok: true, message: 'Gespeichert.', game };
    },
    async 'game-profile'(p, ctx) {
      ctx.step('Profil wird gelesen …', 0.5); await ctx.tick(0.4);
      const g = findGame(String(p.id || ''));
      const s = stOf(g.id);
      if (p.goal) s.goal = String(p.goal);
      return { profile: profileOf(g, p.level ? String(p.level) : '', p.effects || null, s.goal) };
    },
    async 'game-profile-apply'(p, ctx) {
      ctx.step('Wirkungen werden angewendet …', 0.4); await ctx.tick(0.8);
      const g = findGame(String(p.id || ''));
      const s = stOf(g.id);
      const level = String(p.level || 'auto');
      if (p.goal) s.goal = String(p.goal);
      let r;
      if (level === 'off') {
        const reverted = Object.keys(s.applied); s.applied = {}; setSwitches(g, {}); s.level = 'auto'; s.ki = null;
        r = { applied: [], reverted, failed: [], waiting: [] };
        hist(s, 'Alles zurückgenommen: ' + reverted.length + ' Wirkungen');
      } else {
        s.level = level;
        const want = {};
        const prof = profileOf(g, level, level === 'custom' ? (p.effects || {}) : {}, s.goal);
        for (const e of prof.effects) if (!e.na && e.kind !== 'advise') want[e.id] = level === 'custom' ? !!(p.effects || {})[e.id] : e.auto;
        if (level === 'custom') s.toggles = Object.assign({}, p.effects || {});
        r = applyEffects(g, s, want, ctx);
        hist(s, (level === 'auto' ? 'Auto: ' : 'Angepasst: ') + r.applied.length + ' Wirkungen angewendet, ' + r.reverted.length + ' zurückgenommen');
      }
      const backupId = saveBackup('game', 'Spiele-Profil: ' + g.name, [{ op: 'game', path: g.path, after: g.boost }]);
      G.states.set(g.id, s);
      return { ok: true, applied: r.applied, reverted: r.reverted, failed: r.failed, waiting: r.waiting, notes: [], backupId: backupId || '', profile: profileOf(g, level === 'off' ? 'auto' : level, null, s.goal) };
    },
    async 'game-bench'(p, ctx) {
      if (!G.presentMon) throw new Error('PresentMon fehlt – installiere es unter Messen.');
      const g = findGame(String(p.id || ''));
      const s = stOf(g.id);
      const phase = String(p.phase || 'before');
      ctx.step('Messung läuft …', 0.5); await ctx.tick(1.2);
      const n = Object.keys(s.applied).filter(k => !k.startsWith('session-')).length;
      const avg = Math.round((118 + (G.noEffect ? 0 : 1.4 * n)) * 10) / 10;
      const run = { id: '20261209-12' + pad(10 + (++G.seq)) + '00-' + (0x1000 + G.seq).toString(16).slice(-4), created: isoNow(), seconds: Number(p.seconds) || 30, simulated: true, avgFps: avg, low1: Math.round(avg * 0.78 * 10) / 10, low01: Math.round(avg * 0.66 * 10) / 10, stutters: G.noEffect ? 4 : Math.max(0, 4 - n), frames: 3500 };
      if (phase === 'after' && !(s.bench && s.bench.before)) throw new Error('Erst VORHER messen, dann Wirkungen anwenden, dann NACHHER messen.');
      let compare = null;
      if (phase === 'before') { s.bench = { before: run, at: isoNow() }; hist(s, 'VORHER gemessen: Ø ' + String(avg).replace('.', ',') + ' FPS'); }
      else {
        const b = s.bench.before; const d = Math.round(((avg - b.avgFps) / b.avgFps) * 1000) / 10;
        compare = { verdict: Math.abs(d) < 2 ? 'same' : d > 0 ? 'better' : 'worse', text: Math.abs(d) < 2 ? 'Innerhalb der Messschwankung – kein belegbarer Unterschied.' : 'Ø FPS ' + (d > 0 ? '+' : '') + String(d).replace('.', ',') + ' % gegenüber vorher (Messschwankung beachten).', metrics: [{ id: 'avgFps', diffPct: d }], notes: [] };
        s.bench = Object.assign({}, s.bench, { after: run, compare: { verdict: compare.verdict, text: compare.text, metrics: compare.metrics, notes: [] } });
        hist(s, 'NACHHER gemessen: ' + compare.text);
      }
      return { run, compare, phase };
    },
    async 'game-auto'(p, ctx) {
      const phase = String(p.phase || 'plan');
      const id = String(p.id || '');
      if (phase === 'resume') {
        ctx.step('Wird abgeschlossen …', 0.5); await ctx.tick(1);
        for (const run of G.runs.values()) {
          if (!run.open || (p.runId && run.id !== p.runId)) continue;
          finishRun(run);
        }
        return { runs: runList(), pending: pendingList() };
      }
      if (phase === 'plan' || phase === 'auto') {
        const g = findGame(id);
        ctx.step('KI recherchiert …', 0.3); await ctx.tick(1.5);
        const run = planRun(g, String(p.goal || stOf(g.id).goal));
        G.runs.set(run.id, run);
        if (phase === 'plan') return { run: dto(run) };
        await ctx.tick(0.8); startRun(run, g);
        return { run: dto(run) };
      }
      const run = G.runs.get(String(p.runId || ''));
      if (!run) throw new Error('Lauf nicht gefunden.');
      if (phase === 'run') {
        if (!p.confirmed) throw new Error('Bitte bestätige den Plan zuerst.');
        ctx.step('Sicherung, Messung, Anwendung …', 0.4); await ctx.tick(1.5);
        startRun(run, findGame(run.gameId));
        return { run: dto(run) };
      }
      if (phase === 'cancel') { run.status = 'cancelled'; run.open = false; run.statusText = 'Abgebrochen – nichts wurde geändert.'; return { run: dto(run) }; }
      if (phase === 'undo') {
        const g = findGame(run.gameId); const s = stOf(g.id);
        for (const k of run.appliedIds) delete s.applied[k];
        setSwitches(g, { priority: !!s.applied.priority, gpu: !!s.applied.gpu, fso: !!s.applied.fso });
        s.ki = null; run.status = 'undone'; run.open = false; run.canUndo = false; run.statusText = 'Zurückgenommen.'; run.outcome = '';
        hist(s, 'KI-Optimierung zurückgenommen');
        return { run: dto(run) };
      }
      throw new Error('Unbekannte Phase.');
    }
  };
  const nextRunId = () => { const d = new Date(); return d.getFullYear() + pad(d.getMonth() + 1) + pad(d.getDate()) + '-' + pad(d.getHours()) + pad(d.getMinutes()) + pad(d.getSeconds()) + '-' + (0x1000 + (++G.seq)).toString(16).slice(-4); };
  function planRun(g, goal) {
    const sm = sample();
    const plan = clone(sm.plan);
    if (G.fallback) plan.fallback = { reason: 'Die KI hat nicht geantwortet.' };
    const run = { id: nextRunId(), gameId: g.id, game: { name: g.name, exe: g.exe, family: g.family, familyName: g.familyName, tunerKey: g.tunerKey }, goal, provider: 'claude-code', status: 'planned', created: isoNow(), updated: isoNow(),
      measure: true, seconds: 30, before: null, after: null, compare: null, decision: null, outcome: '', report: null, error: '', canUndo: false, needsConfirm: true, open: false, plan, willDo: clone(sm.willDo), log: [], appliedIds: [],
      steps: sm.steps.map((s) => ({ id: s.id, label: s.label, status: 'pending', note: '' })) };
    const set = (id, status, note) => { const s = run.steps.find(x => x.id === id); if (s) { s.status = status; s.note = note || ''; } };
    set('research', 'done', plan.summary); set('validate', 'done', plan.changes.length + ' Änderungen, ' + plan.rejected.length + ' verworfen'); set('confirm', 'waiting', 'wartet auf dich');
    run.statusText = 'Plan fertig – wartet auf deine Bestätigung.';
    return run;
  }
  const stepOf = (run, id, status, note) => { const s = run.steps.find(x => x.id === id); if (s) { s.status = status; s.note = note || ''; } };
  function startRun(run, g) {
    const s = stOf(g.id);
    stepOf(run, 'confirm', 'done', 'bestätigt'); stepOf(run, 'backup', 'done', 'Journal und Dateisicherung vor jeder Änderung'); stepOf(run, 'before', 'skipped', 'keine frühere Messung');
    // what the KI run applies: the plan's profile extras (never the game's config while it runs)
    const ids = ['priority', 'gpu', 'dscp'].filter(k => !s.applied[k]);
    for (const k of ids) s.applied[k] = { at: isoNow() };
    run.appliedIds = ids;
    s.level = 'ki'; s.ki = { runId: run.id };
    setSwitches(g, { priority: !!s.applied.priority, gpu: !!s.applied.gpu, fso: !!s.applied.fso });
    stepOf(run, 'apply', 'done', run.plan.changes.length + ' Änderungen, ' + ids.length + ' Wirkungen');
    stepOf(run, 'after', 'waiting', 'beim nächsten Spielstart');
    run.status = 'waiting-start'; run.open = true; run.needsConfirm = false; run.canUndo = true;
    run.statusText = 'Angewendet. Beim nächsten Spielstart misst VELOX „Nachher“ und entscheidet.';
    hist(s, 'KI-Optimierung angewendet (' + ids.length + ' Wirkungen)');
  }
  function finishRun(run) {
    stepOf(run, 'after', 'done', 'Ø 124,3 FPS'); stepOf(run, 'decide', 'done', 'behalten'); stepOf(run, 'report', 'done', '');
    run.status = 'done'; run.open = false; run.outcome = G.noEffect ? 'kept-same' : 'kept-better';
    run.statusText = 'Fertig – die Änderungen bleiben.';
    run.report = { headline: G.noEffect ? 'Kein messbarer Unterschied – die Änderungen bleiben, du kannst sie zurücknehmen.' : 'Messbar besser: Ø FPS +5,3 % gegenüber vorher.', text: 'VELOX hat vorher und nachher je 30 Sekunden gemessen. Ein Unterschied unter 2 % gilt als Messschwankung.', verdict: run.outcome, measured: true, kept: run.appliedIds, reverted: [], sources: run.plan.sources.length, honesty: 'VELOX verspricht keine FPS – die Zahlen oben sind die Messung auf deinem PC.' };
    G.ready.delete(run.id);
  }
  const dto = (run) => { const r = clone(run); delete r.appliedIds; return r; };
  const runList = () => [...G.runs.values()].sort((a, b) => b.id.localeCompare(a.id)).slice(0, 10).map(r => ({ id: r.id, gameId: r.gameId, name: r.game.name, status: r.status, outcome: r.outcome, created: r.created, headline: (r.report && r.report.headline) || '', statusText: r.statusText }));
  const pendingList = () => [...G.runs.values()].filter(r => r.open).map(r => ({ runId: r.id, gameId: r.gameId, name: r.game.name, status: r.status, waiting: r.status === 'waiting-close' ? 'game-close' : 'game-start', ready: G.ready.has(r.id), running: G.ready.has(r.id), text: G.ready.has(r.id) ? 'Das Spiel läuft – VELOX misst jetzt.' : r.statusText }));
  function route(req, p, url, body, send, res) {
    if (req.method === 'GET' && p === '/api/games/state') {
      send(res, 200, { families: clone(sample().families), levels: clone(sample().levels), groups: clone(sample().groups), goals: clone(sample().goals), pending: pendingList(), runs: runList(), presentMon: { ready: G.presentMon, installed: G.presentMon }, logo: clone(sample().logo), simulate: true });
      return true;
    }
    const m = /^\/api\/games\/auto\/([0-9]{8}-[0-9]{6}-[0-9a-f]{4})$/.exec(p);
    if (m && req.method === 'GET') { const r = G.runs.get(m[1]); if (!r) { send(res, 404, { error: 'Lauf nicht gefunden.' }); return true; } send(res, 200, dto(r)); return true; }
    return false;
  }
  /** test control: POST /__mock/games */
  function control(body) {
    if (body.reset) resetGames();
    if (body.fixture) G.fixture = body.fixture === 'pc4' ? 'pc4' : 'pc';
    if ('presentMon' in body) G.presentMon = !!body.presentMon;
    if ('fallback' in body) G.fallback = !!body.fallback;
    if ('noEffect' in body) G.noEffect = !!body.noEffect;
    if (body.ready) for (const r of G.runs.values()) if (r.open) G.ready.add(r.id);
    if (body.running) { const l = W().__gameList || []; const g = l.find(x => x.id === body.running); if (g) g.running = true; }
    return { ok: true, fixture: G.fixture, runs: runList(), pending: pendingList() };
  }
  return { jobs, route, control };
}
