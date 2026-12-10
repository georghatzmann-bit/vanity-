// VELOX 2.1 wave 2 for the UI mock backend (tests/ui/mock-server.mjs): Einrichtungs-Assistent (GET /api/setup/info),
// PC-Score 2.0 (GET /api/score + job score-check + a history point after jobs that change the picture),
// Änderungs-Zeitleiste (GET /api/timeline) and Profil teilen (GET /api/profile/current + jobs profile-export /
// profile-preview / profile-apply). The rules are the backend's (core/Score.ps1, Timeline.ps1, Profile.ps1,
// Setup.ps1), ported compactly so the front end can be tested without PowerShell; the --real run uses the backend.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { doctorLastReport } from './mock-doctor.mjs';

const pad = (n) => String(n).padStart(2, '0');
const isoNow = () => { const d = new Date(); return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + 'T' + pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds()); };

const DEFS = [
  { id: 'coverage', label: 'Empfohlene Optimierungen', weight: 30, icon: 'sliders', desc: 'Wie viel von dem Paket, das zu deinem Ziel passt, ist bei dir schon eingeschaltet. Das ist kein Benchmark – es zeigt nur, wie weit du mit dem Empfohlenen bist.' },
  { id: 'doctor', label: 'PC-Gesundheit', weight: 30, icon: 'hz', desc: 'Die Noten des PC-Doktors für Abstürze, Treiber, Sicherheit, Akku und VELOX-Update. „Gut“ zählt voll, „Prüfen“ gut die Hälfte, „Kritisch“ kaum.' },
  { id: 'disks', label: 'Laufwerke', weight: 15, icon: 'drive', desc: 'Zustand deiner Datenträger (SMART, Verschleiß) und wie viel Platz auf dem Systemlaufwerk frei ist – laut dem letzten PC-Doktor-Befund.' },
  { id: 'startup', label: 'Autostart', weight: 15, icon: 'power', desc: 'Wie viele Programme mit Windows starten. Bis 5 ist ideal; jedes weitere kostet Startzeit und Arbeitsspeicher.' },
  { id: 'order', label: 'Ordnung', weight: 10, icon: 'undo', desc: 'Wie viele Einstellungen von anderen Tweak-Tools auf deinem PC stecken (laut dem letzten Scan nach Fremd-Tweaks). Fremd-Tweaks machen Ergebnisse schwer nachvollziehbar.' }
];
const REASON = { 'plan-apply': 'Nach einer Optimierung', 'plan-undo': 'Nach dem Rückgängigmachen', manual: 'Manuell geprüft', scan: 'Nach dem System-Scan', apply: 'Nach angewendeten Tweaks', revert: 'Nach zurückgesetzten Tweaks', restore: 'Nach einer Wiederherstellung', detweak: 'Nach dem Zurücksetzen von Fremd-Tweaks', 'run-action': 'Nach dem Aufräumen', 'startup-set': 'Nach einer Autostart-Änderung', 'doctor-scan': 'Nach dem PC-Doktor', 'profile-apply': 'Nach dem Profil-Import' };
const AUTO = new Set(['scan', 'apply', 'revert', 'restore', 'detweak', 'run-action', 'startup-set', 'tuner-apply', 'tuner-revert', 'doctor-scan', 'profile-apply', 'plan-apply', 'plan-undo']);
const AREA = { disks: 'Datenträger', space: 'Speicher', crashes: 'Abstürze', drivers: 'Treiber', startup: 'Startzeit', security: 'Sicherheit', battery: 'Akku', velox: 'VELOX-Update' };
const WORD = { good: 'gut', warn: 'prüfen', bad: 'kritisch' };
const THEMES = ['zitrus', 'tag', 'lagune', 'koralle', 'bernstein', 'eis', 'flieder', 'graphit', 'custom'];
const de1 = (n) => new Intl.NumberFormat('de-DE', { maximumFractionDigits: 1 }).format(n);

// canonical JSON like core/Profile.ps1 ConvertTo-VxCanonicalJson
function canon(v) {
  if (v === null || v === undefined) return 'null';
  if (typeof v === 'boolean' || typeof v === 'number') return JSON.stringify(v);
  if (typeof v === 'string') return JSON.stringify(v);
  if (Array.isArray(v)) return '[' + v.map(canon).join(',') + ']';
  return '{' + Object.keys(v).sort().map(k => JSON.stringify(k) + ':' + canon(v[k])).join(',') + '}';
}
const checksum = (o) => { const c = Object.assign({}, o); delete c.checksum; return 'sha256:' + crypto.createHash('sha256').update(canon(c), 'utf8').digest('hex'); };
const toCode = (json) => 'VXP1:' + Buffer.from(json, 'utf8').toString('base64url');
/** For the tests: the checksum of a profile object (the same algorithm as core/Profile.ps1 Get-VxProfileChecksum). */
export const profileChecksum = checksum;
export const shareCodeOf = toCode;

export function createWave2(env) {
  const W = () => env.W();
  const H = { points: [] };
  const goalsFile = () => { try { return JSON.parse(fs.readFileSync(path.join(env.appRoot, 'data', 'setup', 'goals.json'), 'utf8')).goals; } catch { return []; } };
  const presetEntry = (id) => (W().presets || []).find(p => p.id === id) || null;
  const type = (p) => p.type || 'base';

  // ---- presets (like core/Presets.ps1 Resolve-VxPreset)
  function resolve(key) {
    const tok = String(key || '').split('+').filter(Boolean);
    const base = presetEntry(tok[0]);
    if (!base || type(base) !== 'base') return null;
    const addons = W().presets.filter(p => type(p) === 'addon' && tok.slice(1).includes(p.id));
    const ids = []; const have = new Set();
    for (const id of [].concat(base.ids || [], ...addons.map(a => a.ids || []))) if (!have.has(id)) { have.add(id); ids.push(id); }
    const rm = new Set(); const removes = [];
    for (const a of addons) for (const r of a.removes || []) if (!rm.has(r.id)) { rm.add(r.id); removes.push(r); }
    const ids2 = ids.filter(id => !rm.has(id) && W().byId.get(id));
    return { key: [base.id].concat(addons.map(a => a.id)).join('+'), name: [base].concat(addons).map(x => x.name).join(' + '), base: base.id, addons: addons.map(a => a.id), ids: ids2, toggles: ids2.filter(id => (W().byId.get(id).kind || 'toggle') === 'toggle'), removes };
  }
  function goalKey() {
    const w = W(); const g = (w.settings.setup || {}).goal;
    const hit = goalsFile().find(x => x.id === g);
    if (hit) return { id: g, key: hit.preset };
    return { id: '', key: (w.state.profile && w.state.profile.formFactor === 'laptop') ? 'laptop' : 'safe' };
  }

  // ---- score
  const state = (s) => (s >= 80 ? 'good' : s >= 50 ? 'warn' : 'bad');
  const gv = (g) => ({ good: 100, warn: 55, bad: 15 })[g];
  function measure() {
    const w = W(); const st = w.state.statuses; const g = goalKey(); const r = resolve(g.key);
    let total = 0; let applied = 0;
    if (r) for (const id of r.toggles) { const s = st[id]; if (s === 'na' || !s) continue; total++; if (s === 'applied') applied++; }
    const cov = { id: 'coverage', measured: total > 0, score: total ? Math.round(100 * applied / total) : null, summary: total ? applied + ' von ' + total + ' Tweaks aus „' + (r ? r.name : g.key) + '“ sind aktiv' : 'Noch kein Paket bestimmt.', facts: { applied, total, preset: g.key, presetName: r ? r.name : g.key } };
    const rep = doctorLastReport();
    const doc = { id: 'doctor', measured: false, score: null, summary: 'Noch kein PC-Doktor-Befund – starte den PC-Doktor.', facts: { grades: {}, scanned: rep ? rep.scanned : null } };
    const dsk = { id: 'disks', measured: false, score: null, summary: 'Noch kein PC-Doktor-Befund – starte den PC-Doktor.', facts: { grades: {}, freePct: null } };
    if (rep) {
      const dv = []; let bad = 0; let warn = 0;
      for (const a of rep.areas) { if (['disks', 'space', 'startup'].includes(a.id)) continue; const v = gv(a.grade); if (v === undefined) continue; doc.facts.grades[a.id] = a.grade; dv.push(v); if (a.grade === 'bad') bad++; else if (a.grade === 'warn') warn++; }
      if (dv.length) { doc.measured = true; doc.score = Math.round(dv.reduce((x, y) => x + y, 0) / dv.length); doc.summary = dv.length + ' Bereiche geprüft: ' + ([bad && bad + ' kritisch', warn && warn + ' zum Prüfen'].filter(Boolean).join(', ') || 'alles in Ordnung'); }
      const kv = [];
      for (const a of rep.areas) {
        if (!['disks', 'space'].includes(a.id)) continue; const v = gv(a.grade); if (v === undefined) continue; dsk.facts.grades[a.id] = a.grade; kv.push(v);
        if (a.id === 'disks') for (const vol of (a.data && a.data.volumes) || []) if (vol.system) dsk.facts.freePct = vol.freePct;
      }
      if (kv.length) {
        dsk.measured = true; let sc = Math.round(kv.reduce((x, y) => x + y, 0) / kv.length); let note = ''; const f = dsk.facts.freePct;
        if (f !== null && f < 10 && sc > 35) { sc = 35; note = ', Systemlaufwerk fast voll'; } else if (f !== null && f < 20 && sc > 70) { sc = 70; note = ', Systemlaufwerk wird knapp'; }
        dsk.score = sc;
        const worst = Object.values(dsk.facts.grades).includes('bad') ? 'bad' : Object.values(dsk.facts.grades).includes('warn') ? 'warn' : 'good';
        dsk.summary = 'Laufwerke: ' + WORD[worst] + (f !== null ? ' · ' + Math.round(f) + ' % frei auf dem Systemlaufwerk' : '') + note;
      }
    }
    const en = (w.startup || []).filter(x => x.enabled).length;
    const su = { id: 'startup', measured: true, score: en <= 5 ? 100 : en <= 10 ? 85 : en <= 15 ? 65 : en <= 25 ? 40 : 20, summary: en + ' von ' + (w.startup || []).length + ' Autostart-Einträgen sind aktiv', facts: { enabled: en, total: (w.startup || []).length } };
    const fc = w.state.foreignCount;
    const od = { id: 'order', measured: typeof fc === 'number', score: null, summary: 'Noch kein Scan nach Fremd-Tweaks – starte die Suche.', facts: { foreign: typeof fc === 'number' ? fc : null } };
    if (od.measured) { od.score = fc <= 0 ? 100 : fc <= 3 ? 85 : fc <= 8 ? 65 : fc <= 15 ? 45 : 25; od.summary = fc === 0 ? 'Keine Fremd-Tweaks gefunden' : fc === 1 ? '1 Fremd-Tweak gefunden' : fc + ' Fremd-Tweaks gefunden'; }
    const raw = [cov, doc, dsk, su, od];
    const mw = raw.filter(c => c.measured).reduce((s, c) => s + DEFS.find(d => d.id === c.id).weight, 0);
    let sum = 0;
    const comps = raw.map(c => {
      const d = DEFS.find(x => x.id === c.id); const contrib = c.measured && mw ? c.score * d.weight / mw : 0; sum += contrib;
      return { id: c.id, label: d.label, weight: d.weight, measured: c.measured, score: c.score, state: c.measured ? state(c.score) : 'na', points: Math.round(contrib * 10) / 10, summary: c.summary, facts: c.facts };
    });
    const ft = (f) => JSON.stringify(f, (k, v) => (k === 'scanned' ? undefined : v));
    return { score: mw ? Math.round(sum) : null, measured: raw.filter(c => c.measured).length, measuredWeight: mw, confidence: mw < 55 ? 'low' : mw < 100 ? 'medium' : 'high', components: comps, fingerprint: comps.map(c => c.id + '=' + c.score + ':' + ft(c.facts)).join('|'), goal: g };
  }
  function componentChange(p, c) {
    const pf = p.facts; const cf = c.facts;
    if (c.id === 'coverage') {
      const d = cf.applied - pf.applied;
      if (d > 0) return d + ' empfohlene' + (d === 1 ? 'r Tweak' : ' Tweaks') + ' mehr aktiv (' + cf.applied + ' von ' + cf.total + ').';
      if (d < 0) return -d + ' empfohlene' + (d === -1 ? 'r Tweak' : ' Tweaks') + ' weniger aktiv (' + cf.applied + ' von ' + cf.total + ').';
      if (pf.preset !== cf.preset) return 'Das Ziel hat sich geändert: jetzt zählt „' + cf.presetName + '“.';
      return null;
    }
    if (c.id === 'startup') return pf.enabled === cf.enabled ? null : 'Autostart: ' + cf.enabled + ' statt ' + pf.enabled + ' aktive Einträge.';
    if (c.id === 'order') return pf.foreign === cf.foreign ? null : 'Fremd-Tweaks: ' + cf.foreign + ' statt ' + pf.foreign + '.';
    const ch = [];
    for (const [k, a] of Object.entries(cf.grades || {})) { const b = (pf.grades || {})[k]; if (a !== b) ch.push(AREA[k] + ': jetzt „' + WORD[a] + '“' + (b ? ' statt „' + WORD[b] + '“' : '')); }
    return ch.length ? ch.join('; ') + '.' : null;
  }
  function changes(prev, cur) {
    if (!prev) return [];
    const out = [];
    for (const c of cur.components) {
      const p = prev.components.find(x => x.id === c.id); if (!p) continue;
      if (!p.measured && !c.measured) continue;
      if (!p.measured && c.measured) { out.push({ id: c.id, label: c.label, delta: c.points, direction: 'new', text: 'Neu gemessen: ' + c.summary + ' (' + c.score + ' von 100).' }); continue; }
      if (p.measured && !c.measured) { out.push({ id: c.id, label: c.label, delta: -p.points, direction: 'lost', text: 'Wird gerade nicht mehr gemessen.' }); continue; }
      const ds = c.score - p.score; const dp = Math.round((c.points - p.points) * 10) / 10;
      let text = componentChange(p, c);
      if (text === null) { if (ds === 0) continue; text = 'Die Bewertung dieses Bereichs hat sich verschoben.'; }
      out.push({ id: c.id, label: c.label, delta: dp, direction: dp > 0.04 ? 'up' : dp < -0.04 ? 'down' : 'same', text });
    }
    return out.sort((a, b) => Math.abs(b.delta) - Math.abs(a.delta));
  }
  function addPoint(reason, force) {
    const cur = measure(); const last = H.points[H.points.length - 1] || null; let prev = last;
    if (last && !force && last.fingerprint === cur.fingerprint) return { point: last, added: false };
    if (last && force) {
      const age = (Date.now() - Date.parse(last.at)) / 1000;
      if (age < 60) { if (last.fingerprint === cur.fingerprint) return { point: last, added: false }; H.points.pop(); prev = H.points[H.points.length - 1] || null; }
    }
    const point = { at: isoNow(), score: cur.score, measured: cur.measured, measuredWeight: cur.measuredWeight, confidence: cur.confidence, reason, reasonLabel: REASON[reason] || 'Geprüft', components: cur.components, fingerprint: cur.fingerprint, goal: cur.goal.id, presetKey: cur.goal.key, simulated: true };
    point.changes = changes(prev, point);
    point.delta = prev && prev.score !== null && cur.score !== null ? cur.score - prev.score : null;
    H.points.push(point);
    while (H.points.length > 60) H.points.shift();
    return { point, added: true };
  }

  // ---- timeline (like core/Timeline.ps1)
  function classify(kind, label) {
    switch (kind) {
      case 'apply':
        if (/^Preset/.test(label)) return ['preset', 'presets', 'Presets', 'stack'];
        if (/^Profil/.test(label)) return ['profile', 'presets', 'Profil teilen', 'share'];
        if (/^Einrichtung/.test(label)) return ['setup', 'presets', 'Einrichtungs-Assistent', 'rocket'];
        if (/^(KI|Smart)/.test(label)) return ['plan', 'presets', 'KI-Optimierer', 'brain'];
        return ['tweak-on', 'tweaks', 'Tweaks', 'bolt'];
      case 'revert': return /^Preset/.test(label) ? ['preset', 'presets', 'Presets', 'stack'] : ['tweak-off', 'tweaks', 'Tweaks', 'undo'];
      case 'clean': return ['cleanup', 'cleanup', 'Reinigung', 'broom'];
      case 'tuner': return ['tuner', 'tuner', 'KI-Spiel-Tuner', 'gamepad'];
      case 'gamemode': return ['gamemode', 'gamemode', 'Spielmodus', 'bolt'];
      case 'maintenance': return ['maintenance-plan', 'maintenance', 'Wartung', 'calendar'];
      case 'detweak': return ['detweak', 'other', 'Detweak', 'undo'];
      case 'restore': return ['restore', 'other', 'Rückgängig', 'history'];
      case 'game': return ['game', 'other', 'Spiele', 'gamepad'];
      case 'startup': return ['startup', 'other', 'Apps · Autostart', 'power'];
      default: return ['other', 'other', 'VELOX', 'archive'];
    }
  }
  const TYPES = [{ id: 'tweaks', label: 'Tweaks', icon: 'sliders' }, { id: 'presets', label: 'Presets & Profile', icon: 'stack' }, { id: 'cleanup', label: 'Reinigung', icon: 'broom' }, { id: 'tuner', label: 'Spiel-Tuning', icon: 'gamepad' }, { id: 'gamemode', label: 'Spielmodus', icon: 'bolt' }, { id: 'checks', label: 'Prüfungen', icon: 'gauge' }, { id: 'maintenance', label: 'Wartung', icon: 'calendar' }, { id: 'other', label: 'Sonstiges', icon: 'archive' }];
  function timeline(limit) {
    const w = W(); const ev = [];
    // one event per Plan-Motor run (like core/Timeline.ps1): the run's journals are folded into the event of its main journal
    const runOf = new Map(); for (const r of w.planRuns || []) for (const j of r.journalIds || r.backupIds || []) if (!runOf.has(j)) runOf.set(j, r);
    const folded = new Map();
    for (const b of w.backups.slice(0, limit)) {
      const tids = [...new Set(b.entries.map(e => e.tweakId).filter(x => /^[a-z0-9]+(\.[a-z0-9-]+)+$/.test(String(x))))];
      const [tp, grp, src, ic] = classify(b.kind, b.label || '');
      let detail = '';
      if (['apply', 'revert'].includes(b.kind) && tids.length) { const n = tids.slice(0, 3).map(id => (w.byId.get(id) || { name: id }).name); detail = n.join(', ') + (tids.length > 3 ? ' und ' + (tids.length - 3) + ' weitere' : ''); }
      else if (b.entries.length) detail = b.entries.length === 1 ? '1 Wert geändert' : b.entries.length + ' Werte geändert';
      const evt = { id: 'bk:' + b.id, at: b.created, type: tp, group: grp, title: b.label || (b.kind === 'apply' ? 'Tweaks angewendet' : 'Änderung'), detail, source: src, count: b.entries.length, tweakCount: tids.length, tweakIds: tids.slice(0, 8), backupId: b.id, restorable: b.kind !== 'restore' && b.entries.some(e => e.op !== 'appx'), simulate: !!b.simulate, icon: ic };
      const run = runOf.get(b.id);
      if (run) { if (!folded.has(run.runId)) folded.set(run.runId, { run, parts: [] }); folded.get(run.runId).parts.push({ b, evt }); continue; }
      ev.push(evt);
    }
    for (const { run, parts } of folded.values()) {
      const main = parts.filter(x => ['apply', 'revert'].includes(x.b.kind)).sort((a, c) => a.b.id.localeCompare(c.b.id))[0] || parts.sort((a, c) => a.b.id.localeCompare(c.b.id))[0];
      const more = []; let count = 0;
      for (const x of parts) { count += x.evt.count; if (x === main) continue; const n = x.b.kind === 'clean' ? 'Aufräum-Aktionen' : x.evt.source; if (!more.includes(n)) more.push(n); }
      const e = Object.assign({}, main.evt, { id: 'run:' + run.runId, title: run.journalLabel || main.evt.title, detail: main.evt.detail ? (more.length ? main.evt.detail + ' · dazu ' + more.join(', ') : main.evt.detail) : (more.length ? 'dazu ' + more.join(', ') : ''), count, restorable: parts.some(x => x.evt.restorable), runId: run.runId, runSource: run.source, backupIds: (run.backupIds || []).slice(), journals: parts.length, undone: !!run.undone, autopilot: !!run.autopilot });
      ev.push(e);
    }
    const base = w.restorePointBaseline;
    if (base && base.created && ['created', 'adopted'].includes(base.status)) ev.push({ id: 'rp:baseline', at: base.created, type: 'restorepoint', group: 'checks', title: 'Wiederherstellungspunkt als Ausgangspunkt', detail: base.description || '', source: 'Windows', count: 0, tweakCount: 0, tweakIds: [], backupId: null, restorable: false, simulate: true, icon: 'shieldCheck' });
    const su = w.settings.setup;
    if (su && su.done && su.at) ev.push({ id: 'setup:done', at: su.at, type: 'setup-done', group: 'checks', title: su.skipped ? 'Einrichtung übersprungen' : 'Einrichtung abgeschlossen', detail: '', source: 'Einrichtungs-Assistent', count: 0, tweakCount: 0, tweakIds: [], backupId: null, restorable: false, simulate: true, icon: 'rocket' });
    const rep = doctorLastReport();
    if (rep) ev.push({ id: 'doctor:last', at: rep.scanned, type: 'doctor', group: 'checks', title: 'PC-Doktor-Untersuchung', detail: rep.counts.bad + ' kritisch · ' + rep.counts.warn + ' zum Prüfen · ' + rep.counts.good + ' gut', source: 'PC-Doktor', count: 0, tweakCount: 0, tweakIds: [], backupId: null, restorable: false, simulate: true, icon: 'hz' });
    for (const p of H.points) ev.push({ id: 'score:' + p.at, at: p.at, type: 'score', group: 'checks', title: p.score === null ? 'PC-Score: –' : 'PC-Score: ' + p.score + ' von 100' + (p.delta ? ' (' + (p.delta > 0 ? '+' : '−') + Math.abs(p.delta) + ')' : ''), detail: p.reasonLabel, source: 'PC-Score', count: 0, tweakCount: 0, tweakIds: [], backupId: null, restorable: false, simulate: true, icon: 'gauge' });
    if (env.extraEvents) ev.push(...env.extraEvents());
    return ev.sort((a, b) => (b.at + b.id).localeCompare(a.at + a.id));
  }

  // ---- profile (like core/Profile.ps1)
  function composition() {
    const w = W(); const st = w.state.statuses;
    const isT = (id) => { const t = w.byId.get(id); return !!t && (t.kind || 'toggle') === 'toggle'; };
    const applied = w.tweaks.filter(t => (t.kind || 'toggle') === 'toggle' && st[t.id] === 'applied').map(t => t.id);
    const bases = w.presets.filter(p => type(p) === 'base'); const addons = w.presets.filter(p => type(p) === 'addon');
    let best = null;
    for (const b of bases) for (let mask = 0; mask < (1 << addons.length); mask++) {
      const sel = addons.filter((_, i) => mask & (1 << i)).map(a => a.id);
      const r = resolve([b.id].concat(sel).join('+')); if (!r) continue;
      let matched = 0; let missing = 0;
      for (const id of r.toggles) { const s = st[id]; if (s === 'na' || !s) continue; if (s === 'applied') matched++; else missing++; }
      if (matched < 5 || matched / (matched + missing) < 0.6) continue;
      const value = matched - missing;
      if (!best || value > best.value || (value === best.value && sel.length < best.addons.length)) best = { value, base: b.id, addons: sel, ids: new Set(r.toggles) };
    }
    const inComp = best ? best.ids : new Set();
    return { base: best ? best.base : '', addons: best ? best.addons : [], extras: applied.filter(id => !inComp.has(id) && isT(id)).sort() };
  }
  function currentProfile(name) {
    const w = W(); const c = composition();
    const nm = String(name || '').replace(/[\x00-\x1F<>\\/:*?"|]/g, '').trim().slice(0, 40) || 'Mein VELOX-Profil';
    const th = { theme: w.settings.theme }; if (w.settings.theme === 'custom') th.themeColor = w.settings.themeColor;
    const d = new Date();
    const p = { format: 'veloxprofile', version: 1, app: 'VELOX', appVersion: env.version(), created: d.getFullYear() + pad(d.getMonth() + 1) + pad(d.getDate()), name: nm, setup: { base: c.base, addons: c.addons }, tweaks: { extraIds: c.extras }, theme: th, tuner: { games: [] } };
    p.checksum = checksum(p);
    return p;
  }
  const summary = (p) => ({ name: p.name, base: p.setup.base, addons: p.setup.addons, extras: p.tweaks.extraIds.length, theme: p.theme.theme, games: p.tuner.games.length, settings: 0 });
  function readProfile(text) {
    let t = String(text || '').trim();
    if (!t) return { ok: false, error: 'Es wurde nichts eingefügt.' };
    if (Buffer.byteLength(t) > 262144) return { ok: false, error: 'Die Datei ist zu groß für ein VELOX-Profil.' };
    try {
      if (t.startsWith('VXP1:')) { try { t = Buffer.from(t.slice(5), 'base64url').toString('utf8'); } catch { throw new Error('Der Profilcode ist beschädigt (Base64).'); } }
      else if (!t.startsWith('{')) throw new Error('Das ist weder eine VELOX-Profildatei noch ein Profilcode.');
      let o; try { o = JSON.parse(t); } catch { throw new Error('Die Datei ist kein gültiges JSON.'); }
      if (!o || typeof o !== 'object' || Array.isArray(o)) throw new Error('Die Datei hat nicht das Format eines VELOX-Profils.');
      if (o.format !== 'veloxprofile') throw new Error('Das ist kein VELOX-Profil (format fehlt oder ist falsch).');
      if (!Number.isInteger(o.version)) throw new Error('Die Profil-Version fehlt.');
      if (o.version !== 1) throw new Error('Dieses Profil hat die Version ' + o.version + '. Diese VELOX-Version kennt nur Version 1.');
      const chk = (obj, allowed, where) => { for (const k of Object.keys(obj || {})) if (!allowed.includes(k)) throw new Error('Unbekannter Schlüssel „' + k + '“' + where + '.'); };
      chk(o, ['format', 'version', 'app', 'appVersion', 'created', 'name', 'setup', 'tweaks', 'theme', 'tuner', 'checksum'], '');
      if (!/^sha256:[0-9a-f]{64}$/.test(String(o.checksum || ''))) throw new Error('Die Prüfsumme fehlt – die Datei wurde verändert oder ist unvollständig.');
      if (checksum(o) !== o.checksum) throw new Error('Die Prüfsumme stimmt nicht – die Datei wurde nach dem Speichern verändert.');
      chk(o.setup, ['base', 'addons'], ' in „setup“'); chk(o.tweaks, ['extraIds'], ' in „tweaks“'); chk(o.theme, ['theme', 'themeColor'], ' in „theme“'); chk(o.tuner, ['games'], ' in „tuner“');
      return { ok: true, profile: o };
    } catch (e) { return { ok: false, error: e.message }; }
  }
  function plan(p) {
    const w = W(); const st = w.state.statuses; const rejected = [];
    const row = (t, from) => ({ id: t.id, name: t.name, risk: t.risk, needs: t.needs || 'none', desc: t.desc || '', from });
    const baseId = (p.setup || {}).base || ''; let base = null;
    if (baseId) { base = presetEntry(baseId); if (!base || type(base) !== 'base') { rejected.push({ what: baseId, reason: 'Dieses Grundpaket gibt es nicht.' }); base = null; } }
    const okAddons = [];
    for (const a of (p.setup || {}).addons || []) { const e = presetEntry(a); if (!e || type(e) !== 'addon') { rejected.push({ what: a, reason: 'Dieses Modul gibt es nicht.' }); continue; } okAddons.push(a); }
    if (!base && okAddons.length) rejected.push({ what: 'Module ohne Grundpaket', reason: 'Module gehören immer zu einem Grundpaket – sie werden nicht einzeln übernommen.' });
    const comp = base ? resolve([baseId].concat(okAddons).join('+')) : null;
    const will = []; const done = []; const na = []; const revert = []; const seen = new Set(); let actionsSkipped = 0;
    if (comp) {
      for (const id of comp.ids) { const t = w.byId.get(id); if ((t.kind || 'toggle') !== 'toggle') { actionsSkipped++; continue; } seen.add(id); const s = st[id]; (s === 'na' ? na : s === 'applied' ? done : will).push(row(t, 'package')); }
      for (const r of comp.removes) { const t = w.byId.get(r.id); if (t && st[r.id] === 'applied') revert.push(Object.assign(row(t, 'package'), { why: r.why })); }
    }
    let extras = 0;
    for (const id of (p.tweaks || {}).extraIds || []) {
      if (!/^[a-z0-9]+(\.[a-z0-9-]+)+$/.test(String(id))) { rejected.push({ what: String(id), reason: 'Keine gültige Tweak-ID.' }); continue; }
      if (seen.has(id)) continue;
      const t = w.byId.get(id);
      if (!t) { rejected.push({ what: id, reason: 'Diesen Tweak kennt diese VELOX-Version nicht.' }); continue; }
      if ((t.kind || 'toggle') !== 'toggle') { rejected.push({ what: t.name, reason: 'Keine Umschalt-Option (einmalige Aktion oder App-Entfernung).' }); continue; }
      if (t.risk === 'risky') { rejected.push({ what: t.name, reason: 'Riskant – riskante Tweaks kommen nie automatisch aus einem Profil.' }); continue; }
      if (!t.applicable || st[id] === 'na') { rejected.push({ what: t.name, reason: 'Passt nicht zu diesem PC.' }); continue; }
      extras++; (st[id] === 'applied' ? done : will).push(row(t, 'extra'));
    }
    let theme = null;
    const th = p.theme || {};
    if (th.theme) {
      if (!THEMES.includes(th.theme)) rejected.push({ what: th.theme, reason: 'Dieses Farbthema gibt es nicht.' });
      else if (th.theme === 'custom' && !/^#[0-9a-fA-F]{6}$/.test(th.themeColor || '')) rejected.push({ what: 'Eigene Farbe', reason: 'Die Farbe ist kein gültiger Hex-Wert.' });
      else theme = { theme: th.theme, themeColor: th.theme === 'custom' ? th.themeColor.toLowerCase() : '', changed: th.theme !== w.settings.theme || (th.theme === 'custom' && th.themeColor.toLowerCase() !== String(w.settings.themeColor).toLowerCase()), current: { theme: w.settings.theme, themeColor: w.settings.themeColor } };
    }
    const tuner = (((p.tuner || {}).games) || []).map(g => ({ schemaId: g.schemaId, name: g.schemaId, goal: g.goal || 'balanced', found: false, changes: [], same: 0, rejected: [{ what: String(g.schemaId), reason: 'Dieses Spiel kennt der KI-Spiel-Tuner nicht.' }], wanted: [], ok: false }));
    const tr = tuner.reduce((s, g) => s + g.rejected.length, 0);
    return { name: p.name || '', created: p.created || '', appVersion: p.appVersion || '', base: base ? { id: base.id, name: base.name } : null, addons: okAddons.map(a => ({ id: a, name: presetEntry(a).name })), presetKey: comp ? comp.key : '', presetName: comp ? comp.name : '',
      tweaks: { will, done, na, revert, extras, actionsSkipped }, theme, tuner, rejected,
      counts: { will: will.length, done: done.length, na: na.length, revert: revert.length, tuner: 0, theme: theme && theme.changed ? 1 : 0, rejected: rejected.length + tr } };
  }

  const jobs = {
    async 'score-check'(p, ctx) {
      ctx.step('Lese deine Signale …', 0.2); await ctx.tick(0.5);
      const r = addPoint('manual', true);
      if (r.point.score !== null) ctx.log('ok', 'PC-Score: ' + r.point.score + ' von 100 (' + r.point.measured + ' von 5 Bereichen gemessen).');
      return { point: r.point, history: H.points.slice() };
    },
    async 'profile-export'(p, ctx) {
      ctx.step('Lese dein Setup …', 0.2); await ctx.tick(0.4);
      const prof = currentProfile(p.name); const json = JSON.stringify(prof);
      const stem = String(prof.name).replace(/[^A-Za-z0-9ÄÖÜäöüß_\- ]/g, '').trim().replace(/[\s-]+/g, '-') || 'VELOX-Profil';
      ctx.log('ok', 'Profil gespeichert: ' + stem + '.veloxprofile im Download-Ordner.');
      return { ok: true, path: 'C:\\Users\\Test\\Downloads\\' + stem + '.veloxprofile', fileName: stem + '.veloxprofile', folder: 'C:\\Users\\Test\\Downloads', bytes: Buffer.byteLength(json), asUser: true, code: toCode(json), summary: summary(prof) };
    },
    async 'profile-preview'(p, ctx) {
      ctx.step('Prüfe das Profil …', 0.3); await ctx.tick(0.4);
      const r = readProfile(p.text);
      if (!r.ok) return { ok: false, error: r.error, plan: null };
      return { ok: true, error: '', plan: plan(r.profile) };
    },
    async 'profile-apply'(p, ctx, job) {
      const r = readProfile(p.text);
      if (!r.ok) throw new Error(r.error);
      const pl = plan(r.profile); const parts = p.parts || {};
      const label = String(pl.name).slice(0, 52);
      // like core/Profile.ps1: the tweaks of the profile are ONE plan of the source "profile" (Plan-Motor: one journal, run record, verify)
      let report = null; let res = { results: [], needs: {} }; let backupIds = [];
      if (parts.tweaks !== false && (pl.tweaks.will.length || pl.tweaks.revert.length)) {
        const items = pl.tweaks.will.map(t => ({ kind: 'tweak', id: t.id, op: 'on' })).concat(pl.tweaks.revert.map(t => ({ kind: 'tweak', id: t.id, op: 'off' })));
        report = await env.planApply({ plan: { source: 'profile', label, ref: label, items } }, ctx, job);
        res = { results: report.results.filter(x => x.op === 'on'), needs: report.needs }; backupIds = report.journalIds.slice();
      }
      let theme = false;
      if (parts.theme !== false && pl.theme && pl.theme.changed) { W().settings.theme = pl.theme.theme; if (pl.theme.theme === 'custom') W().settings.themeColor = pl.theme.themeColor; theme = true; }
      return { applied: res.results.filter(x => x.ok).length, failed: res.results.filter(x => !x.ok).map(x => ({ id: x.id, error: x.error })), results: res.results, theme, tuner: [], backupIds, backupId: backupIds[0] || null, needs: res.needs, name: pl.name, runId: report ? report.runId : '', report };
    }
  };

  function route(req, p, url, body, send, res) {
    if (req.method === 'GET' && p === '/api/setup/info') { send(res, 200, { goals: goalsFile().map(g => ({ id: g.id, name: g.name, tagline: g.tagline, desc: g.desc, icon: g.icon, preset: g.preset, fivemAddon: !!g.fivemAddon })), setup: W().settings.setup }); return true; }
    if (req.method === 'GET' && p === '/api/score') { const g = goalKey(); const r = resolve(g.key); send(res, 200, { history: H.points.slice(), last: H.points[H.points.length - 1] || null, defs: DEFS, goal: { id: g.id, key: g.key, name: r ? r.name : g.key } }); return true; }
    if (req.method === 'GET' && p === '/api/timeline') { const lim = Math.max(10, Math.min(1000, Number(url.searchParams.get('limit')) || 250)); send(res, 200, { events: timeline(lim), types: TYPES, simulate: true }); return true; }
    if (req.method === 'GET' && p === '/api/profile/current') { const prof = currentProfile(url.searchParams.get('name') || ''); const json = JSON.stringify(prof); send(res, 200, { profile: prof, code: toCode(json), text: json, summary: summary(prof) }); return true; }
    return false;
  }
  /** Called when a job finished: a point for jobs that change the picture (like Invoke-VxJobBody). */
  function after(type) { if (AUTO.has(type)) addPoint(type, false); }
  function reset() { H.points = []; }
  return { jobs, route, after, reset, checksum, canon };
}
