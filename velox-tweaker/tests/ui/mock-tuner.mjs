// KI-Spiel-Tuner for the UI mock backend (tests/ui/mock-server.mjs): the /api/tuner/* routes and the
// tuner-* job types. Sessions, plans and logs are the backend's own output for its fake PC
// (tests/ui/tuner-sample.json, kept in step with core/Tuner.ps1 + core/TunerAi.ps1 by the 'tuner'
// backend test); apply / measure / revert / decision follow the backend's rules. The --real run uses
// the real backend.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
let SAMPLE = null;
const sample = () => { if (!SAMPLE) SAMPLE = JSON.parse(fs.readFileSync(path.join(here, 'tuner-sample.json'), 'utf8')); return SAMPLE; };
const clone = (o) => JSON.parse(JSON.stringify(o));
const T = { sessions: new Map(), profiles: {}, running: false, lowDrop: false, noEffect: false, aiFail: '', seq: 0, researchMs: 0 };
export function resetTuner() { Object.assign(T, { sessions: new Map(), profiles: {}, running: false, lowDrop: false, noEffect: false, aiFail: '', seq: 0, researchMs: 0 }); }

const pad = (n) => String(n).padStart(2, '0');
const isoNow = () => { const d = new Date(); return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + 'T' + pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds()); };
const newId = () => isoNow().replace(/[-:]/g, '').replace('T', '-') + '-' + (0x1000 + (++T.seq)).toString(16).slice(-4);
const hist = (s, text) => { s.history = (s.history || []).concat([{ t: isoNow(), text }]); };
const goalLabel = (g) => (sample().scan.state.goals.find(x => x.id === g) || {}).label || g;

function activeChanges(s) { return ((s.plan && s.plan.changes) || []).filter(c => s.applied && s.applied[c.id]); }
function updateProfile(s, event, text) {
  const k = s.key; const p = T.profiles[k] || { key: k, name: 'Mein ' + s.game.name + '-Profil', history: [] };
  Object.assign(p, { gameName: s.game.name, schemaId: s.schemaId, goal: s.goal, lastSession: s.id, lastTuned: isoNow(), active: activeChanges(s).length });
  p.history = [{ sessionId: s.id, at: isoNow(), event, text, goal: s.goal }].concat(p.history).slice(0, 30);
  T.profiles[k] = p;
}
function sessionDto(s) { return clone(s); }
function lastVerdict(s) {
  for (let i = (s.rounds || []).length - 1; i >= 0; i--) { const c = s.rounds[i].compare; if (c) return { verdict: c.verdict, text: c.text, avgPct: c.metrics[0].diffPct }; }
  return null;
}
function stateDto() {
  const st = clone(sample().scan.state);
  st.profiles = Object.values(T.profiles).sort((a, b) => String(b.lastTuned).localeCompare(String(a.lastTuned)));
  st.recent = [...T.sessions.values()].sort((a, b) => String(b.updated).localeCompare(String(a.updated))).slice(0, 12)
    .map(s => ({ id: s.id, key: s.key, name: s.game.name, gameId: s.game.id || '', goal: s.goal, status: s.status, created: s.created, updated: s.updated, rounds: (s.rounds || []).length, verdict: lastVerdict(s), provider: s.provider || '' }));
  return st;
}

function decisionFor(s, round) {
  const cmp = round.compare; const rounds = s.rounds.length; const canNext = rounds < 3;
  if (!cmp) return { action: 'none', text: 'Ohne VORHER-Messung kann VELOX diese Runde nicht beurteilen.', revertIds: [], canNextRound: canNext };
  const low = cmp.metrics.find(m => m.id === 'low1');
  const lowWorse = low && low.significant && low.better === false;
  const act = activeChanges(s).filter(c => round.changeIds.includes(c.id));
  const files = act.filter(c => c.kind === 'file').sort((a, b) => (b.suspect - a.suspect) || (b.impact - a.impact));
  if (cmp.verdict === 'worse' || (lowWorse && cmp.verdict !== 'better')) {
    const ids = files.slice(0, 2).map(c => c.id);
    if (rounds >= 3 || !ids.length) return { action: 'revert-all', text: 'Es ist nicht besser geworden. VELOX empfiehlt, alles zurückzusetzen und es beim Original zu lassen.', revertIds: act.map(c => c.id), canNextRound: false };
    return { action: 'revert-some', text: 'Schlechter als vorher. Am ehesten schuld: ' + files.slice(0, 2).map(c => c.label).join(' und ') + '. VELOX empfiehlt, das zurückzunehmen und in Runde ' + (rounds + 1) + ' noch einmal zu messen.', revertIds: ids, canNextRound: canNext };
  }
  if (cmp.verdict === 'better' && lowWorse && files.length) return { action: 'revert-some', text: 'Mehr FPS, aber die 1 % Lows sind schlechter – es ruckelt öfter. Am ehesten schuld: ' + files[0].label + '. VELOX empfiehlt, nur das zurückzunehmen.', revertIds: [files[0].id], canNextRound: canNext };
  if (cmp.verdict === 'better') return { action: 'keep', text: 'Behalten: ' + cmp.text, revertIds: [], canNextRound: false };
  const cuts = files.filter(c => c.lowersQuality && c.impact >= 1);
  if (cuts.length) return { action: 'revert-some', text: 'Kein messbarer Unterschied (innerhalb der Messschwankung). Die Grafik-Kürzungen bringen dir also nichts – VELOX empfiehlt, diese ' + cuts.length + ' zurückzunehmen und die schönere Optik zu behalten.', revertIds: cuts.map(c => c.id), canNextRound: canNext };
  return { action: 'keep', text: 'Kein messbarer Unterschied, aber die Änderungen kosten dich auch nichts. Du kannst sie behalten oder alles zurücksetzen.', revertIds: [], canNextRound: false };
}

function fpsFor(s) {
  if (T.noEffect) return 118;
  let f = 1;
  for (const c of activeChanges(s)) if (c.kind === 'file') f += c.lowersQuality ? 0.022 * c.impact : 0;
  return Math.round(118 * Math.min(1.35, f) * 10) / 10;
}
function runSummary(s, fps, low1Factor) {
  const rnd = ((T.seq * 7919) % 100) / 100;
  const avg = Math.round((fps + rnd * 0.4) * 10) / 10;
  return { id: newId(), created: isoNow(), seconds: 30, simulated: true, avgFps: avg, low1: Math.round(avg * low1Factor * 10) / 10, low01: Math.round(avg * 0.55 * 10) / 10, stutters: 2, frames: Math.round(avg * 30) };
}
function compare(a, b) {
  const metric = (id, label, va, vb, floor) => { const d = va > 0 ? 100 * (vb - va) / va : 0; const sig = Math.abs(d) > floor; return { id, label, before: va, after: vb, diffPct: Math.round(d * 10) / 10, noisePct: floor, significant: sig, better: sig ? d > 0 : null }; };
  const m = [metric('avgFps', 'Ø FPS', a.avgFps, b.avgFps, 2), metric('low1', '1 % Low', a.low1, b.low1, 4), metric('low01', '0,1 % Low', a.low01, b.low01, 8)];
  const x = m[0]; const de = (v) => Math.abs(v).toFixed(1).replace('.', ',');
  const verdict = !x.significant ? 'same' : x.better ? 'better' : 'worse';
  const text = verdict === 'same' ? 'Unterschied innerhalb der Messschwankung (± ' + de(x.noisePct) + ' %) – kein messbarer Effekt.' : 'Nachher im Schnitt ' + de(x.diffPct) + ' % ' + (verdict === 'better' ? 'mehr' : 'weniger') + ' FPS – ' + (verdict === 'better' ? 'deutlich mehr als' : 'mehr als') + ' die Messschwankung (± ' + de(x.noisePct) + ' %).';
  return { verdict, text, metrics: m, notes: ['Testmodus: Beispieldaten, keine echte Messung.'], stutters: { before: a.stutters, after: b.stutters }, before: a.id, after: b.id };
}
const sess = (p) => { const s = T.sessions.get(String(p.sessionId)); if (!s) throw new Error('Diese Tuning-Sitzung gibt es nicht (mehr). Starte die Analyse neu.'); return s; };
const lastRound = (s) => (s.rounds || [])[(s.rounds || []).length - 1] || null;

export const tunerJobs = {
  async 'tuner-scan'(p, ctx) {
    ctx.step('Suche deine Spiele …', 0.1); await ctx.tick(0.3);
    const sc = clone(sample().scan);
    for (const g of sc.games) { const pr = T.profiles[g.key]; g.profile = pr ? { name: pr.name, lastTuned: pr.lastTuned, lastSession: pr.lastSession, active: pr.active, goal: pr.goal } : null; }
    sc.state = stateDto();
    ctx.log('ok', sc.games.length + ' Spiele für den KI-Spiel-Tuner gefunden.');
    return sc;
  },
  async 'tuner-analyze'(p, ctx) {
    const smp = sample().sessions[String(p.key)];
    if (!smp) throw new Error('Dieses Spiel kennt der KI-Spiel-Tuner nicht.');
    ctx.step('Lese deine Hardware …', 0.1); await ctx.tick(0.4);
    ctx.step('Lese die Einstellungen von ' + smp.analyzed.game.name + ' …', 0.5); await ctx.tick(0.4);
    const s = clone(smp.analyzed);
    s.id = newId(); s.created = isoNow(); s.updated = s.created;
    let goal = ['fps', 'balanced', 'quality', 'esport'].includes(p.goal) ? p.goal : 'balanced';
    if (goal === 'esport' && !s.info.competitive) goal = 'fps';
    s.goal = goal; s.goalLabel = goalLabel(goal);
    if (Number(p.targetFps) >= 30) s.targetFps = Number(p.targetFps);
    s.applied = {}; s.rounds = []; s.plan = null; s.status = 'analyzed'; s.history = [{ t: s.created, text: 'Analyse: ' + s.game.name + ', Ziel ' + s.goalLabel }];
    ctx.log('ok', 'Analyse fertig: ' + s.analysis.configs.filter(c => c.found).length + ' von ' + s.analysis.configs.length + ' Einstellungsdateien gefunden.');
    T.sessions.set(s.id, s);
    return { session: sessionDto(s) };
  },
  async 'tuner-research'(p, ctx) {
    const s = sess(p);
    const smp = sample().sessions[s.key];
    let prov = ['claude-code', 'claude-api', 'groq', 'offline'].includes(p.provider) ? p.provider : 'offline';
    ctx.step('Bereite die Recherche vor …', 0.1); await ctx.tick(0.3);
    let fallback = null;
    let src = prov === 'offline' ? 'kb' : 'ai';
    if (src === 'ai' && T.aiFail) { ctx.log('warn', 'Claude Code: ' + T.aiFail); ctx.log('info', 'Nehme stattdessen die eingebaute Wissensbasis (ohne Websuche).'); fallback = { provider: prov, error: T.aiFail }; src = 'kb'; }
    const lines = src === 'ai' ? smp.aiLog : smp.kbLog;
    let i = 0;
    for (const l of lines) { i++; ctx.log(l.level, l.msg); ctx.step(l.msg, 0.2 + 0.7 * i / lines.length); await ctx.tick(2); }
    const plan = clone(smp[src].plan);
    plan.provider = src === 'kb' ? 'offline' : prov; plan.fallback = fallback;
    if (src === 'ai') plan.model = prov === 'claude-code' ? 'claude-sonnet-5-5' : prov === 'groq' ? 'openai/gpt-oss-120b' : 'claude-opus-5-5';
    plan.log = lines.concat([{ level: 'ok', msg: 'Plan fertig: ' + plan.changes.length + ' Änderungen, ' + plan.manual.length + ' manuelle Hinweise, ' + plan.sources.length + ' Quellen.' }]);
    s.plan = plan; s.provider = plan.provider; s.status = 'planned'; s.applied = {};
    hist(s, 'Plan von ' + (src === 'kb' ? 'der Wissensbasis' : prov) + ': ' + plan.changes.length + ' Änderungen, ' + plan.sources.length + ' Quellen');
    s.updated = isoNow();
    ctx.log('ok', 'Plan fertig: ' + plan.changes.length + ' Änderungen, ' + plan.manual.length + ' manuelle Hinweise, ' + plan.sources.length + ' Quellen.');
    return { session: sessionDto(s) };
  },
  async 'tuner-apply'(p, ctx) {
    const s = sess(p);
    const ids = [].concat(p.changeIds || []).map(String).filter(id => !s.applied[id]);
    const sel = (s.plan.changes || []).filter(c => ids.includes(c.id));
    if (!sel.length) throw new Error('Keine Änderung ausgewählt.');
    ctx.step('Prüfe, ob das Spiel geschlossen ist …', 0.05); await ctx.tick(0.3);
    if (T.running && sel.some(c => c.kind === 'file')) throw new Error('Schließ das Spiel zuerst: ' + s.game.name + ' läuft noch (' + (s.analysis.configs[0] ? 'GTA5.exe' : 'Spiel') + '). Danach auf „Erneut versuchen“ klicken.');
    ctx.step('Schreibe die Einstellungen …', 0.5); await ctx.tick(0.6);
    const jid = isoNow().replace(/[-:]/g, '').replace('T', '-') + '-tuner';
    for (const c of sel) s.applied[c.id] = { at: isoNow(), journalId: jid };
    let cur = lastRound(s);
    if (!cur || cur.after) { cur = { n: (s.rounds.length) + 1, changeIds: [], reverted: [], journalIds: [], before: cur ? cur.after : s.pendingBefore, beforeRun: cur ? cur.afterRun : s.pendingBeforeRun || null, after: null, afterRun: null, compare: null, decision: null, valuesCheck: null }; s.rounds.push(cur); }
    cur.changeIds = [...new Set(cur.changeIds.concat(sel.map(c => c.id)))]; cur.journalIds.push(jid);
    s.status = 'applied';
    const txt = sel.length + ' Änderungen angewendet';
    hist(s, 'Runde ' + cur.n + ': ' + txt); s.updated = isoNow(); updateProfile(s, 'apply', txt);
    ctx.log('ok', txt + '. Starte das Spiel neu, damit alles wirkt.');
    return { session: sessionDto(s), applied: sel.map(c => c.id), failed: [], backupId: jid };
  },
  async 'tuner-revert'(p, ctx) {
    const s = sess(p);
    const all = !!p.all; const next = !!p.nextRound; const ids = [].concat(p.changeIds || []).map(String);
    const act = activeChanges(s).filter(c => all || ids.includes(c.id));
    if (!act.length) throw new Error('Nichts zum Zurücknehmen – diese Änderungen sind nicht (mehr) aktiv.');
    ctx.step('Prüfe, ob das Spiel geschlossen ist …', 0.05); await ctx.tick(0.3);
    if (T.running && act.some(c => c.kind === 'file')) throw new Error('Schließ das Spiel zuerst: ' + s.game.name + ' läuft noch. Danach auf „Erneut versuchen“ klicken.');
    ctx.step(all ? 'Stelle die Originaldatei wieder her …' : 'Setze die Werte zurück …', 0.5); await ctx.tick(0.6);
    for (const c of act) delete s.applied[c.id];
    if (next && s.rounds.length) {
      if (s.rounds.length >= 3) throw new Error('Es gibt höchstens drei Runden.');
      const prev = lastRound(s);
      s.rounds.push({ n: s.rounds.length + 1, changeIds: [], reverted: act.map(c => c.id), journalIds: [], before: prev.after, beforeRun: prev.afterRun, after: null, afterRun: null, compare: null, decision: null, valuesCheck: null });
    }
    s.status = all || !activeChanges(s).length ? 'reverted' : 'applied';
    const txt = all ? 'Alles zurück auf den Stand vor dem Tuning' : act.length + ' Änderungen zurückgenommen';
    hist(s, txt); s.updated = isoNow(); updateProfile(s, 'revert', txt);
    ctx.log('ok', txt + '.');
    return { session: sessionDto(s), reverted: act.map(c => c.id), failed: [], backupId: isoNow().replace(/[-:]/g, '').replace('T', '-') + '-tuner' };
  },
  async 'tuner-bench'(p, ctx) {
    const s = sess(p);
    const phase = p.phase === 'after' ? 'after' : 'before';
    let cur = lastRound(s);
    if (phase === 'after' && !cur) throw new Error('Erst Änderungen anwenden, dann NACHHER messen.');
    const total = Math.max(5, Math.min(120, Number(p.seconds) || 30));
    ctx.log('info', phase === 'before' ? 'Starte die VORHER-Messung …' : 'Starte die NACHHER-Messung …');
    for (let i = 1; i <= 4; i++) { ctx.step('Messe … ' + Math.round(total * i / 4) + ' von ' + total + ' s', i / 5); await ctx.tick(0.4); }
    const run = runSummary(s, fpsFor(s), phase === 'after' && T.lowDrop ? 0.5 : 0.72);
    const res = { run, compare: null, decision: null, valuesCheck: null };
    if (phase === 'before') {
      if (cur && !cur.after) { cur.before = run.id; cur.beforeRun = run; } else { s.pendingBefore = run.id; s.pendingBeforeRun = run; }
      hist(s, 'VORHER gemessen: Ø ' + run.avgFps + ' FPS');
    } else {
      cur.after = run.id; cur.afterRun = run;
      if (cur.beforeRun) { cur.compare = compare(cur.beforeRun, run); res.compare = cur.compare; }
      cur.valuesCheck = { kept: activeChanges(s).filter(c => c.kind === 'file').length, reset: [] }; res.valuesCheck = cur.valuesCheck;
      cur.decision = decisionFor(s, cur); res.decision = cur.decision;
      s.status = 'measured';
      hist(s, 'Runde ' + cur.n + ' NACHHER gemessen: ' + (cur.compare ? cur.compare.text : 'ohne Vergleich')); updateProfile(s, 'measure', cur.compare ? cur.compare.text : 'gemessen');
    }
    s.updated = isoNow();
    ctx.log('ok', 'Messung fertig: Ø ' + run.avgFps + ' FPS.');
    res.session = sessionDto(s);
    return res;
  }
};

export function tunerRoute(req, p, url, body, send, res) {
  if (p === '/api/tuner/state' && req.method === 'GET') { send(res, 200, stateDto()); return true; }
  const m = /^\/api\/tuner\/session\/([0-9]{8}-[0-9]{6}-[0-9a-f]{4})$/.exec(p);
  if (m && req.method === 'GET') { const s = T.sessions.get(m[1]); if (!s) { send(res, 404, { error: 'Sitzung nicht gefunden.' }); return true; } send(res, 200, sessionDto(s)); return true; }
  if (p === '/api/tuner/profile' && req.method === 'POST') {
    const name = String(body.name || '').trim();
    if (name.length < 1 || name.length > 40) { send(res, 400, { error: 'Der Profilname muss 1 bis 40 Zeichen lang sein.' }); return true; }
    if (!T.profiles[body.key]) { send(res, 404, { error: 'Profil nicht gefunden.' }); return true; }
    T.profiles[body.key].name = name; send(res, 200, stateDto()); return true;
  }
  return false;
}
export function tunerControl(body) {
  for (const k of ['running', 'lowDrop', 'noEffect', 'aiFail']) if (k in body) T[k] = body[k];
  return { running: T.running, lowDrop: T.lowDrop, noEffect: T.noEffect, aiFail: T.aiFail };
}
