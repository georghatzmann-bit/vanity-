// Claude-Code-Freischaltung + KI-Analyse for the UI mock backend (tests/ui/mock-server.mjs): the gate table of core/AiGate.ps1 (what is locked
// without Claude Code), the check that ends a locked job with job.gate = { needsClaudeCode, state, feature }, the jobs ai-analyze and
// ai-analyze-apply and GET /api/ai/analysis (core/AiAnalyze.ps1). The rules are the backend's: only catalog tweaks get through, BIOS goals only with
// a way the PC offers, voltages / clocks / limits are never automatic, risky things are never preselected, a BIOS update needs its own tick +
// acknowledgement. --real uses the real backend; the real run logs in through the same simulation (cc-install / cc-login).
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const GATE_FEATURES = [
  { id: 'bios', label: 'BIOS-Automatik', why: 'Claude Code analysiert zuerst dein BIOS und deinen PC und legt dann die Methode fest, die zu deinem System passt. Ohne Claude Code gibt es den BIOS-Plan mit Menüpfaden.',
    jobs: ['bios-settings-apply', 'bios-update-apply', 'bios-usb-prepare', 'bios-tool-open', 'bios-file-fetch'], planSources: [], phases: [] },
  { id: 'analyze', label: 'KI-Analyse und KI-Vorschlag', why: 'Claude Code analysiert zuerst deinen PC und plant dann individuell – deshalb gibt es das nur mit Claude Code.',
    jobs: ['ai-analyze', 'ai-analyze-apply', 'ai', 'claude'], planSources: ['ai'], phases: [] },
  { id: 'games-ki', label: 'Spiele: KI optimieren', why: 'Claude Code recherchiert die besten Einstellungen für dein Spiel und deinen PC – deshalb gibt es das nur mit Claude Code.', jobs: ['game-auto'], planSources: [], phases: ['plan', 'run', 'auto'] },
  { id: 'tuner', label: 'KI-Spiel-Tuner', why: 'Claude Code recherchiert die Einstellungen deines Spiels und plant sie für deinen PC – deshalb gibt es das nur mit Claude Code.', jobs: ['tuner-research', 'tuner-apply'], planSources: [], phases: [] }
];
const NEVER_AUTO = ['power-limits', 'mem-timings', 'amd-pbo', 'x3d-locked', 'fan-curve'];
// VELOX 4.2 (data/bios/optional-goals.json, core/BiosPlan.ps1): the hard limits and the vendor-default goals that start ticked - mirrored from the backend's data file
const OPT = JSON.parse(fs.readFileSync(path.join(path.dirname(fileURLToPath(import.meta.url)), '..', '..', 'data', 'bios', 'optional-goals.json'), 'utf8'));
const MANUAL_RX = new RegExp(OPT.limits.manualPattern.replace(/^\(\?i\)/, ''), 'i');

export function createAiGate({ W, JOBS, MUTATING, advisorResult, planApply, biosFacts, iso }) {
  const G = { answer: null, fail: null, calls: 0, store: null, autoOff: false };
  MUTATING.add('ai-analyze-apply');
  const reset = () => { Object.assign(G, { answer: null, fail: null, calls: 0, store: null }); };

  const featureOf = (type, params) => {
    for (const f of GATE_FEATURES) {
      if (f.jobs.includes(type)) { if (type === 'game-auto' && !f.phases.includes(String((params && params.phase) || 'plan'))) continue; return f; }
      if (type === 'plan-apply' && f.planSources.includes(String(((params || {}).plan || {}).source || ''))) return f;
    }
    return null;
  };
  const state = () => { const s = W().claudeCode; return s === 'ready' ? 'ready' : s === 'logged-out' ? 'not-logged-in' : 'not-installed'; };
  const text = (st, f) => st === 'not-installed' ? '„' + f.label + '“ braucht Claude Code, und Claude Code ist auf diesem PC nicht installiert. Installier es in Einstellungen › KI – mit einem Klick – und melde dich an.'
    : '„' + f.label + '“ braucht Claude Code, und Claude Code ist nicht angemeldet. Melde dich in Einstellungen › KI an.';
  /** Throws (like Assert-VxClaudeCodeGate) an error that carries .gate. */
  const assertGate = (type, params) => {
    const f = featureOf(type, params);
    if (!f) return;
    const st = state();
    if (st === 'ready') return;
    throw Object.assign(new Error(text(st, f)), { gate: { needsClaudeCode: true, state: st, feature: f.id } });
  };
  const dto = (row) => ({ ready: state() === 'ready', state: state(), account: state() === 'ready' ? 'gamer@example.com' : null, features: GATE_FEATURES.map(f => ({ id: f.id, label: f.label, why: f.why, jobs: f.jobs.slice(), planSources: f.planSources.slice(), phases: f.phases.slice() })) });

  // ---------------------------------------------------------------- analysis
  const clip = (t, n = 400) => { t = String(t || '').replace(/[<>]/g, ' ').trim(); return t.length > n ? t.slice(0, n - 1) + '…' : t; };
  const fingerprint = (p, f) => crypto.createHash('sha1').update(JSON.stringify([p.goal, p.text, !!p.allowRisky, f.vendor, f.version, f.wmi.map(g => g.goal), f.menu.map(g => g.goal), f.update, f.applied ? 1 : 0, W().state.profile && W().state.profile.cpu && W().state.profile.cpu.name])).digest('hex').slice(0, 12);

  /** What a believable Claude Code answers for this fake PC (the mock's stand-in for the model). */
  function simAnswer(p, f) {
    const adv = advisorResult({ goal: p.goal, text: p.text, allowRisky: false }, 'claude-code');
    const tweaks = adv.plan.slice(0, 10).map(t => ({ id: t.id, reason: t.reason }));
    const steps = [];
    for (const g of f.wmi.slice(0, 3)) steps.push({ goal: g.goal, way: 'wmi', reason: g.title + ': ' + (g.why || 'Das passt zu deinem System.') });
    for (const g of f.menu.slice(0, 3)) steps.push({ goal: g.goal, way: 'menu', reason: g.title + ': ' + (g.why || 'Das passt zu deinem System.') });
    const upd = f.update ? { way: f.update.way, reason: 'Die Version ' + f.update.latest + ' ist neuer als deine ' + f.update.current + '.' } : { way: 'none', reason: 'Es gibt keine neuere BIOS-Version, die sich lohnt.' };
    const order = [];
    if (tweaks.length) order.push({ step: 'tweaks', why: 'Zuerst die Windows-Einstellungen: sie lassen sich jederzeit zurücknehmen.' });
    if (steps.some(s => s.way === 'wmi')) order.push({ step: 'bios-settings', why: 'Dann das BIOS: VELOX setzt es über die Herstellerschnittstelle.' });
    if (steps.some(s => s.way === 'menu')) order.push({ step: 'bios-menu', why: 'Was VELOX im BIOS nicht selbst setzen kann, bekommst du als Liste mit Menüpfaden.' });
    if (f.update) order.push({ step: 'bios-update', why: 'Das BIOS-Update zuletzt – es braucht Zeit und ein Netzteil.' });
    return { summary: 'Im Testmodus simuliert: VELOX hat deinen PC (' + f.vendorName + ') gelesen und schlägt ' + tweaks.length + ' Windows-Einstellungen und ' + steps.length + ' BIOS-Schritte vor.',
      findings: [{ severity: 'info', title: 'Mainboard: ' + f.vendorName, detail: 'BIOS-Version ' + f.version + '.' }], tweaks, games: [], bios: { steps, update: upd }, order };
  }

  /** The validation of core/AiAnalyze.ps1 ConvertTo-VxAnalysisResult. */
  function validate(parsed, p, f) {
    const dropped = []; const w = W();
    const tweaks = []; const seen = new Set();
    for (const x of parsed.tweaks || []) {
      const id = String(x.id || ''); const t = w.byId.get(id);
      if (!id || seen.has(id)) continue; seen.add(id);
      if (!t) { dropped.push({ kind: 'tweak', id, reason: id + ' (unbekannt)' }); continue; }
      if ((t.kind || 'toggle') !== 'toggle') { dropped.push({ kind: 'tweak', id, reason: id + ' (keine Umschalt-Option)' }); continue; }
      if (t.risk === 'risky' && !p.allowRisky) { dropped.push({ kind: 'tweak', id, reason: id + ' (riskant)' }); continue; }
      if (!t.applicable || w.state.statuses[id] === 'na') { dropped.push({ kind: 'tweak', id, reason: id + ' (passt nicht zu diesem PC)' }); continue; }
      const prio = t.impact >= 3 ? 1 : t.impact === 2 ? 2 : 3;
      tweaks.push({ id, reason: clip(x.reason), priority: prio });
    }
    const allowed = new Map();
    for (const g of f.wmi) allowed.set(g.goal, { ...g, ways: ['wmi', 'menu'] });
    for (const g of f.menu) if (!allowed.has(g.goal)) allowed.set(g.goal, { ...g, ways: ['menu'] });
    const steps = []; const seenB = new Set();
    for (const s of (parsed.bios && parsed.bios.steps) || []) {
      const goal = String(s.goal || ''); const way = String(s.way || '');
      if (seenB.has(goal)) continue;
      const lvl = String(s.level || '').toLowerCase();
      if (NEVER_AUTO.includes(goal)) { dropped.push({ kind: 'bios', id: goal, reason: 'Spannungen, Takte, Leistungsgrenzen, Lüfter und RAM-Timings fasst VELOX nie automatisch an.' }); continue; }
      if (MANUAL_RX.test(goal) || OPT.limits.manualLevels.includes(lvl)) { dropped.push({ kind: 'bios', id: goal, reason: 'Das fasst VELOX nie automatisch an. ' + OPT.limits.text }); continue; }
      if (OPT.limits.neverOffGoals.includes(goal) && OPT.limits.offLevels.includes(lvl)) { dropped.push({ kind: 'bios', id: goal, reason: 'Secure Boot und TPM schaltet VELOX nie ab – es stellt sie nur an.' }); continue; }
      if (lvl && !OPT.levels.includes(lvl)) { dropped.push({ kind: 'bios', id: goal, reason: 'Die Stufe „' + lvl + '“ setzt VELOX nicht automatisch – nur Auto, Standard oder an.' }); continue; }
      const g = allowed.get(goal);
      if (!g) { dropped.push({ kind: 'bios', id: goal, reason: 'Dieses BIOS-Ziel gibt es für deinen PC nicht (oder es ist schon erledigt).' }); continue; }
      if (!g.ways.includes(way)) { dropped.push({ kind: 'bios', id: goal, reason: 'Den Weg „' + way + '“ gibt es für dieses Ziel auf deinem PC nicht.' }); continue; }
      seenB.add(goal);
      steps.push({ goal, title: g.title, way, wayLabel: way === 'wmi' ? 'VELOX setzt es selbst (Herstellerschnittstelle)' : 'Liste mit Menüpfaden – den letzten Druck im BIOS machst du', reason: clip(s.reason), risk: g.risk || 'safe', preselected: !OPT.hintOnly.includes(goal) && ((g.risk || 'safe') === 'safe' || OPT.standardPreselect.includes(goal)), auto: way === 'wmi', neededBy: [] });
    }
    let update = null;
    const uo = parsed.bios && parsed.bios.update;
    if (uo && uo.way && uo.way !== 'none') {
      if (f.update && f.update.way === uo.way) update = { way: uo.way, wayLabel: uo.way === 'usb-stick' ? 'USB-Stick – geflasht wird im BIOS von dir' : 'Update über den Weg des Herstellers', reason: clip(uo.reason), current: f.update.current, latest: f.update.latest, preselected: false, auto: uo.way === 'vendor-update', needsAck: true };
      else dropped.push({ kind: 'update', id: String(uo.way), reason: 'Diesen Update-Weg gibt es für deinen PC nicht (oder es gibt keine neuere Version).' });
    }
    const have = { tweaks: tweaks.length > 0, games: false, 'bios-settings': steps.some(s => s.way === 'wmi'), 'bios-menu': steps.some(s => s.way === 'menu'), 'bios-update': !!update };
    const order = []; const used = new Set();
    for (const o of parsed.order || []) { const k = String(o.step || ''); if (have[k] && !used.has(k)) { used.add(k); order.push({ step: k, why: clip(o.why, 300) }); } }
    for (const k of ['tweaks', 'games', 'bios-settings', 'bios-menu', 'bios-update']) if (have[k] && !used.has(k)) order.push({ step: k, why: '' });
    const adv = advisorResult({ goal: p.goal, text: p.text, allowRisky: false }, 'claude-code');
    const findings = (parsed.findings || []).slice(0, 8).map((x, i) => ({ id: 'analyse-' + (i + 1), severity: ['good', 'info', 'warn', 'bad'].includes(x.severity) ? x.severity : 'info', title: clip(x.title, 120), detail: clip(x.detail), fix: null }));
    const preview = { will: tweaks.filter(t => w.state.statuses[t.id] !== 'applied').map(t => ({ id: t.id })), extras: [], done: [], na: [], rejected: [] };
    return { id: 'an-' + Date.now().toString(36) + crypto.randomBytes(2).toString('hex'), at: iso(new Date()), goal: p.goal, text: p.text, allowRisky: !!p.allowRisky,
      provider: 'claude-code', engine: 'claude-code', model: 'claude-' + (w.settings.ai.claudeCode.model || 'sonnet') + '-5-5', usage: { input_tokens: 21000, output_tokens: 1400 }, simulated: true,
      summary: clip(parsed.summary, 600) || 'Claude Code hat deinen PC analysiert.', findings, score: adv.score, scoreAfter: Math.max(adv.score, Math.min(98, adv.score + Math.round(tweaks.length * 1.5))),
      tweaks, games: [], bios: { vendor: f.vendor, vendorName: f.vendorName, model: f.model, version: f.version, wmi: f.wmi.length > 0, lastPress: !f.wmi.length && f.vendor !== 'dell' && f.vendor !== 'hp' && f.vendor !== 'lenovo', steps, update, passwordSet: f.passwordSet, bitlocker: 'off' },
      order, preview, dropped, counts: { tweaks: tweaks.length, games: 0, bios: steps.length, biosAuto: steps.filter(s => s.auto).length, update: update ? 1 : 0 },
      read: { hardware: true, tweakStatus: true, foreign: true, doctor: false, bios: true, update: !!f.update, games: 0, network: false, formFactor: 'desktop' } };
  }

  const JOBS_NEW = {
    async 'ai-analyze'(p, ctx) {
      const goal = ['gaming', 'competitive', 'balanced', 'privacy', 'laptop', 'streaming', 'fivem'].includes(p.goal) ? p.goal : (p.auto && (W().state.profile || {}).formFactor === 'laptop' ? 'laptop' : 'gaming');
      const q = { goal, text: String(p.text || '').slice(0, 600), allowRisky: p.allowRisky === true };
      ctx.step('Lese deinen PC – nur lesend …', 0.1); ctx.log('info', 'Hardware, BIOS, Spiele und Tweak-Status gelesen – nur lesend.'); await ctx.tick(1);
      const f = biosFacts();
      const fp = fingerprint(q, f);
      if (!p.force && G.store && G.store.fingerprint === fp) { ctx.log('ok', 'Die Analyse von eben passt noch zu deinem PC – VELOX benutzt sie weiter.'); return Object.assign({}, G.store.result, { cached: true }); }
      if (G.fail) { const e = G.fail; G.fail = null; await ctx.tick(1); throw new Error(e); }
      G.calls++;
      ctx.step('Claude Code (Sonnet) analysiert deinen PC – meist 30–90 Sekunden', 0.5); await ctx.tick(3);
      if (!G.answer && f.sampleAnalysis) {
        // the backend's own analysis of the fake PC (tests/ui/biosoneclick-sample.json): optional goals, hard limits and anti-cheat rules already applied
        const res0 = JSON.parse(JSON.stringify(f.sampleAnalysis));
        const arr = (x) => Array.isArray(x) ? x : (x === null || x === undefined ? [] : [x]);
        res0.id = 'an-' + Date.now().toString(36) + crypto.randomBytes(2).toString('hex'); res0.at = iso(new Date());
        res0.goal = goal; res0.text = q.text; res0.allowRisky = false;
        res0.bios.steps = arr(res0.bios.steps); res0.bios.update = res0.bios.update || null;
        for (const k of ['tweaks', 'games', 'findings', 'order', 'dropped']) res0[k] = arr(res0[k]);
        res0.tweaks = res0.tweaks.filter(t => W().byId.get(t.id));
        res0.fingerprint = fp; res0.cached = false; res0.auto = p.auto === true;
        G.store = { fingerprint: fp, at: iso(new Date()), result: res0 };
        ctx.log('ok', 'Claude Code hat deinen PC analysiert: ' + res0.counts.tweaks + ' Tweaks, ' + res0.bios.steps.length + ' BIOS-Schritte, 0 Spiel-Profile.');
        return res0;
      }
      const parsed = G.answer || simAnswer(q, f);
      ctx.step('Prüfe jeden Vorschlag …', 0.94);
      const res = validate(parsed, q, f);
      for (const d of res.dropped) ctx.log('warn', 'Vorschlag verworfen: ' + d.id + ' (' + d.reason + ')');
      res.fingerprint = fp; res.cached = false; res.auto = p.auto === true;
      G.store = { fingerprint: fp, at: iso(new Date()), result: res };
      ctx.log('ok', 'Claude Code hat deinen PC analysiert: ' + res.counts.tweaks + ' Tweaks, ' + res.counts.bios + ' BIOS-Schritte, 0 Spiel-Profile.');
      return res;
    },
    async 'bios-oneclick-plan'(p, ctx) {
      ctx.step('Lese deinen PC …', 0.5); await ctx.tick(0.3);
      const f = biosFacts();
      const ready = state() === 'ready';
      const base = f.sampleOneClick ? JSON.parse(JSON.stringify(f.sampleOneClick)) : null;
      if (!ready || !base || !G.store) return { ok: false, mode: base ? base.mode : 'none', claudeCode: { ready, state: state() }, goals: [], watch: [], unmeasurable: [], reason: ready ? 'Claude Code hat deinen PC noch nicht analysiert.' : 'Der Ein-Klick-Ablauf braucht Claude Code (installiert und angemeldet).' };
      base.analysis = Object.assign({}, base.analysis, { id: G.store.result.id });
      return base;
    },
    async 'ai-analyze-apply'(p, ctx, job) {
      const an = G.store && G.store.result;
      if (!an || an.id !== p.id) throw new Error('Diese Analyse gibt es nicht mehr. Starte die Analyse noch einmal.');
      const wantT = new Set(p.tweaks || []); const wantB = new Set(p.bios || []);
      const tweaks = an.tweaks.filter(t => wantT.has(t.id));
      const bios = an.bios.steps.filter(s => wantB.has(s.goal));
      const wmi = bios.filter(s => s.way === 'wmi'); const menu = bios.filter(s => s.way === 'menu');
      let upd = p.update && an.bios.update && p.updateAck === true && an.bios.update.way === 'vendor-update' ? an.bios.update : null;
      if (!tweaks.length && !bios.length && !upd) throw new Error('Es wurde nichts ausgewählt.');
      if (wmi.length && an.bios.passwordSet === true && !p.password) return { ok: false, needsPassword: true, message: 'Dein BIOS ist mit einem Passwort geschützt. VELOX fragt danach, speichert es aber nirgends.', analysisId: an.id };
      const report = { ok: true, analysisId: an.id, plan: null, bios: null, update: null, watching: [], next: [], steps: [], undo: { runId: null, biosBackupId: null } };
      for (const k of an.order.map(o => o.step)) {
        if (k === 'tweaks' && tweaks.length) {
          ctx.step('Windows-Teil: ' + tweaks.length + ' Anpassungen …', 0.2);
          const r = await planApply({ plan: { v: 1, source: 'ai', label: an.text ? 'Claude Code: „' + (an.text.length > 36 ? an.text.slice(0, 35) + '…' : an.text) + '“' : 'Claude Code: Analyse', ref: String(an.text || '').slice(0, 120), items: tweaks.map(t => ({ kind: 'tweak', id: t.id, op: 'on' })), options: { allowRisky: !!an.allowRisky, restorePoint: 'policy', confirmOptIn: false, measure: true, autopilot: false } } }, ctx, job);
          report.plan = r; report.undo.runId = r.runId;
          report.steps.push({ step: 'tweaks', ok: r.counts.failed === 0, text: r.counts.on + ' Anpassungen und 0 Spiel-Profile angewendet.' });
        } else if (k === 'bios-settings' && wmi.length) {
          ctx.step('BIOS: ' + wmi.length + ' Einstellung(en) über die Herstellerschnittstelle …', 0.6);
          const r = await JOBS['bios-settings-apply']({ goals: wmi.map(s => s.goal), confirm: true, password: p.password, suspendBitLocker: true }, ctx, job);
          report.bios = r; if (r.backupId) report.undo.biosBackupId = r.backupId;
          report.steps.push({ step: 'bios-settings', ok: !!r.ok, text: r.ok ? 'BIOS-Einstellungen gesetzt – wirksam nach dem Neustart.' : 'Das BIOS hat nichts übernommen.' });
        } else if (k === 'bios-menu' && menu.length) {
          report.watching = menu.map(s => s.goal);
          report.steps.push({ step: 'bios-menu', ok: true, text: menu.length + ' BIOS-Punkt(e) für deine Liste vorgemerkt – nach dem Neustart prüft VELOX, was jetzt gilt.' });
        } else if (k === 'bios-update' && upd) {
          const r = await JOBS['bios-update-apply']({ confirm: true, acknowledged: true, token: '4b12966f55' }, ctx, job);
          report.update = r; report.steps.push({ step: 'bios-update', ok: !!r.ok, text: r.message || '' });
        }
      }
      if (menu.length || (wmi.length && report.bios && !report.bios.ok)) report.next.push({ id: 'bios-plan', title: 'Neustart ins BIOS mit deiner Liste', text: 'Auf der BIOS-Seite steht deine Liste mit Menüpfaden. Ein Klick startet den Neustart ins BIOS – den letzten Druck dort machst du.', page: 'bios' });
      if (wmi.length && report.bios && report.bios.ok) report.next.push({ id: 'restart', title: 'PC neu starten', text: 'Die BIOS-Einstellungen wirken erst nach einem Neustart. VELOX prüft danach selbst, was jetzt gilt.', page: 'bios' });
      if (an.bios.update && !upd && an.bios.update.way === 'usb-stick') report.next.push({ id: 'usb-stick', title: 'USB-Stick für das BIOS-Update vorbereiten', text: 'Du wählst den Stick, VELOX lädt und prüft die Datei, legt sie darauf und startet den Neustart ins BIOS. Geflasht wird im BIOS von dir.', page: 'bios' });
      else if (an.bios.update && !upd && an.bios.update.way === 'vendor-update') report.next.push({ id: 'bios-update', title: 'BIOS-Update starten', text: 'Das BIOS-Update brauchte noch dein ausdrückliches Ja (Netzteil dran, nichts ausschalten). Du startest es unter BIOS › BIOS-Update.', page: 'bios-update' });
      report.ok = report.steps.every(s => s.ok);
      return report;
    }
  };
  Object.assign(JOBS, JOBS_NEW);
  // VELOX 4.2: the BIOS plan only carries the picks of Claude Code ("Von Claude Code ausgewählt") while Claude Code is ready AND an analysis is stored (core/BiosPlan.ps1 Add-VxBiosPlanAiGroup)
  const planOrig = JOBS['bios-plan'];
  JOBS['bios-plan'] = async (p, ctx, job) => {
    const r = await planOrig(p, ctx, job);
    if (r && r.plan && !(state() === 'ready' && G.store)) {
      r.plan.groups = (Array.isArray(r.plan.groups) ? r.plan.groups : [r.plan.groups]).filter(g => g.id !== 'ai');
      for (const g of r.plan.groups) for (const i of (Array.isArray(g.items) ? g.items : [g.items])) { if (i) { delete i.aiPick; delete i.aiReason; } }
    }
    return r;
  };

  return {
    featureOf, assertGate, dto, reset,
    /** GET /api/ai/analysis */
    route: () => G.store ? { stored: true, at: G.store.at, fingerprint: G.store.fingerprint, result: G.store.result } : { stored: false, result: null, at: null },
    /** POST /__mock/aigate { answer, fail, reset } - answer = what the "model" says next (to test the validation), fail = an error text for the next analysis */
    control(body) {
      if (body.reset) reset();
      if ('answer' in body) G.answer = body.answer || null;
      if ('fail' in body) G.fail = body.fail || null;
      return { calls: G.calls, stored: !!G.store, hasAnswer: !!G.answer };
    }
  };
}
