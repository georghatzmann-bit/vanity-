// VELOX 4.1 - "Dein Plan" for the UI mock backend (tests/ui/mock-server.mjs): GET/POST /api/roadmap and the job roadmap-words.
// The shapes and the rules are the backend's (core/Roadmap.ps1, docs/V4-SPEED-HINTS.md, texts from data/roadmap/roadmap.json): a step exists
// while its finding exists, the finding is what a test changes with POST /__mock/roadmap { facts, fix, version, kind, ai, reset }. --real uses the
// real backend, where the same findings come from the simulated PC (the real suite does real things: boosts a game, runs a network test, ...).
import fs from 'node:fs';
import path from 'node:path';

const defaults = () => ({
  foreign: 7, tempMB: 3420, packageOpen: 24, preset: 'Gaming', games: ['FiveM', 'Fortnite'], boosted: [], bios: { ids: ['ram-profile', 'rebar'], games: ['FiveM'], high: 1 },
  doctor: null, netAt: '', packageRun: null, scanned: true
});

export function createRoadmap({ appRoot, now, version, W }) {
  const D = JSON.parse(fs.readFileSync(path.join(appRoot, 'data', 'roadmap', 'roadmap.json'), 'utf8'));
  const S = { version: '', kind: 'fresh', fromVersion: '', status: 'none', steps: [], already: [], neverShow: false, whatsNewDismissed: false, words: null, wordsTried: '', createdAt: '', completed: false, ai: 'ok', fx: defaults(), setupDone: false, ver: null, calls: { build: 0, words: 0, acts: [] }, slow: false };
  const cur = () => S.ver || version();
  const cmp = (a, b) => { const x = String(a).split('.').map(Number), y = String(b).split('.').map(Number); for (let i = 0; i < 3; i++) { if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) - (y[i] || 0); } return 0; };
  const fmt = (t, v) => Object.keys(v).reduce((s, k) => s.split('{' + k + '}').join(String(v[k])), String(t));
  const list = (a) => a.length <= 1 ? a.join('') : a.slice(0, -1).join(', ') + ' und ' + a[a.length - 1];
  const reset = () => { Object.assign(S, { version: '', kind: 'fresh', fromVersion: '', status: 'none', steps: [], already: [], neverShow: false, whatsNewDismissed: false, words: null, wordsTried: '', createdAt: '', completed: false, ai: 'ok', fx: defaults(), setupDone: false, ver: null, calls: { build: 0, words: 0, acts: [] } }); };

  function cycle() {
    const c = cur();
    if (S.version && cmp(S.version, c) >= 0) return;
    const had = S.version;
    S.kind = had ? 'update' : (S.setupDone ? 'update' : 'fresh');
    S.fromVersion = had || '';
    S.version = c; S.steps = []; S.already = []; S.words = null; S.wordsTried = ''; S.whatsNewDismissed = false; S.createdAt = ''; S.completed = false;
    S.status = S.neverShow ? 'hidden' : 'pending';
  }
  const boosted = () => new Set([...(S.fx.boosted || []), ...((W().settings.games || []).filter(g => g.boost && (g.boost.priority || g.boost.gpu || g.boost.fso)).map(g => g.name))].map(x => x.toLowerCase()));
  const label = (id) => ({ 'ram-profile': 'RAM-Profil (XMP/EXPO)', rebar: 'Resizable BAR' }[id] || (D.kinds.bios.labels.other.replace('{n}', '1')));
  function snapshot() {
    const f = S.fx; const out = [];
    const t = D.settings;
    if (f.foreign > 0) out.push({ id: 'detweak', kind: 'detweak', weight: D.kinds.detweak.weight, data: { n: f.foreign } });
    if (f.tempMB >= t.cleanupMinTempMB) out.push({ id: 'cleanup', kind: 'cleanup', weight: D.kinds.cleanup.weight, data: { tempMB: f.tempMB } });
    if (f.packageOpen >= t.recommendedMin) out.push({ id: 'package', kind: 'package', weight: D.kinds.package.weight, data: { n: f.packageOpen, preset: f.preset } });
    if (f.doctor) out.push({ id: 'doctor', kind: 'doctor', weight: D.kinds.doctor.weight, data: f.doctor });
    const open = f.games.filter(n => !boosted().has(n.toLowerCase()));
    if (open.length) out.push({ id: 'games', kind: 'games', weight: D.kinds.games.weight, data: { names: open } });
    if (f.bios.ids.length) out.push({ id: 'bios', kind: 'bios', weight: D.kinds.bios.weight, data: { ids: f.bios.ids.slice(), games: (f.bios.games || []).slice() } });
    if (!f.netAt) out.push({ id: 'network', kind: 'network', weight: D.kinds.network.weight, data: {} });
    return out.sort((a, b) => b.weight - a.weight).slice(0, t.maxSteps).map(s => Object.assign(s, { skipped: false, doneAt: '', createdAt: S.createdAt }));
  }
  function build(force) {
    cycle();
    if (force) { S.neverShow = false; S.status = 'pending'; S.steps = []; S.words = null; S.wordsTried = ''; S.completed = false; }
    if (S.status !== 'pending' || !S.fx.scanned) return;
    S.calls.build++;
    S.createdAt = now();
    S.steps = snapshot();
    S.already = [];
    if (!S.steps.some(s => s.kind === 'detweak') && S.fx.foreign === 0) S.already.push(D.already.detweak);
    if (!S.steps.some(s => s.kind === 'package') && S.fx.packageRun) S.already.push(fmt(D.already.package, { label: S.fx.packageRun }));
    S.status = S.steps.length === 0 && !whatsNew() ? 'done' : 'open';
  }
  function now_(s) {
    const f = S.fx; const kind = D.kinds[s.kind];
    let title = kind.title; let text = kind.text; let done = false; let sig = '';
    if (s.kind === 'detweak') { done = f.foreign === 0; text = fmt(text, { n: f.foreign || s.data.n }); sig = String(f.foreign); }
    if (s.kind === 'cleanup') { const mb = f.tempMB || s.data.tempMB; done = f.tempMB < D.settings.cleanupMinTempMB; text = fmt(text, { size: mb >= 1024 ? (Math.round(mb / 102.4) / 10).toString().replace('.', ',') + ' GB' : mb + ' MB' }); sig = String(mb); }
    if (s.kind === 'package') { done = f.packageOpen < D.settings.recommendedMin; text = fmt(text, { n: f.packageOpen, preset: f.preset }); sig = f.packageOpen + '|' + f.preset; }
    if (s.kind === 'doctor') { title = fmt(title, { area: s.data.title }); text = fmt(text, { summary: s.data.summary }); done = !f.doctor; sig = s.data.area; }
    if (s.kind === 'games') { const b = boosted(); const left = s.data.names.filter(n => !b.has(n.toLowerCase())); done = (s.data.names.length - left.length) >= Math.min(s.data.names.length, D.settings.gamesDoneAt); const names = left.length ? left : s.data.names; text = fmt(text, { names: names.length > D.settings.maxGameNames ? names.slice(0, D.settings.maxGameNames - 1).join(', ') + ' und ' + (names.length - D.settings.maxGameNames + 1) + ' weitere' : list(names) }); sig = names.join(','); }
    if (s.kind === 'bios') {
      const ids = f.bios.ids.length ? f.bios.ids : s.data.ids; done = f.bios.ids.length === 0;
      const labels = ids.map(label); const items = list(labels); const gm = (f.bios.games && f.bios.games.length) ? f.bios.games : (s.data.games || []);
      const tpl = gm.length ? kind.textGames : kind.text;
      title = fmt(title, { items }); text = fmt(tpl, { items, games: list(gm.slice(0, 2)) }); sig = ids.join(',');
    }
    if (s.kind === 'network') { done = !!f.netAt; sig = 'net'; }
    return { done, title, text, sig };
  }
  function whatsNew() {
    if (S.kind !== 'update' || S.whatsNewDismissed) return null;
    let best = null;
    for (const r of D.releases) { if (cmp(cur(), r.since) < 0) continue; if (S.fromVersion && cmp(S.fromVersion, r.since) >= 0) continue; if (!best || cmp(best.since, r.since) < 0) best = r; }
    if (!best) return null;
    const items = best.items.map(it => ({ id: it.id, title: it.title, text: it.text, page: it.page || '' }));   // the mock has every feature a release names
    return items.length ? { title: best.title, since: best.since, items } : null;
  }
  function dto() {
    cycle();
    const rows = [];
    if (['open', 'later', 'done'].includes(S.status) && S.steps.length) {
      for (const s of S.steps) { const n = now_(s); const state = s.skipped ? 'skipped' : n.done ? 'done' : 'todo'; if (n.done && !s.doneAt) s.doneAt = now(); rows.push({ s, n, state }); }
      if (['open', 'later'].includes(S.status) && !rows.some(r => r.state === 'todo')) { S.status = 'done'; S.completed = true; }
    }
    const todoSig = []; let aiAll = true, aiAny = false;
    const steps = rows.map(({ s, n, state }) => {
      let text = n.text; let ai = false;
      if (state === 'todo') { todoSig.push(s.id + '=' + n.sig); const w = S.words && S.words.steps[s.id]; if (w && S.words.sigs[s.id] === n.sig) { text = w; ai = true; aiAny = true; } else aiAll = false; }
      return { id: s.id, kind: s.kind, title: n.title, text, cta: D.kinds[s.kind].cta, page: D.kinds[s.kind].page, action: D.kinds[s.kind].action, state, weight: s.weight, ai, doneAt: s.doneAt, evidence: s.data };
    });
    const done = steps.filter(s => s.state === 'done').length; const skipped = steps.filter(s => s.state === 'skipped').length;
    let intro = steps.length ? D.intro[S.kind === 'update' ? 'update' : 'fresh'] : D.intro.empty; let introAi = false;
    const sigAll = todoSig.join('|');
    if (S.words && S.words.intro && S.words.introSig === sigAll && todoSig.length) { intro = S.words.intro; introAi = true; }
    const aiUsed = aiAny || introAi;
    const needs = todoSig.length > 0 && !(aiAll && introAi) && S.wordsTried !== sigAll && ['open', 'later'].includes(S.status);
    const closing = S.status === 'done' && S.completed && steps.length ? Object.assign({ doneCount: done }, D.closing[done > 0 ? 'done' : 'skipped']) : null;
    return {
      version: S.version,
      state: { status: S.status, offered: ['open', 'later'].includes(S.status) || !!closing, kind: S.kind, fromVersion: S.fromVersion, createdAt: S.createdAt, neverShow: S.neverShow, closing: !!closing },
      title: D.title, intro, steps, progress: { done, skipped, total: steps.length, left: steps.length - done - skipped }, already: S.already, whatsNew: whatsNew(), outro: D.outro, closing,
      ai: { used: aiUsed, provider: aiUsed ? S.words.provider : '', providerName: aiUsed ? ({ groq: 'Groq', 'claude-code': 'Claude Code', 'claude-api': 'Claude' }[S.words.provider] || 'KI') : '', model: aiUsed ? S.words.model : '', at: aiUsed ? S.words.at : '' },
      wording: { needed: needs, steps: todoSig.map(x => x.split('=')[0]) }
    };
  }
  function act(a, id) {
    S.calls.acts.push(a + (id ? ':' + id : ''));
    cycle();
    if (a === 'build') build(false);
    else if (a === 'restart') build(true);
    else if (a === 'later') { if (['open', 'later'].includes(S.status)) S.status = 'later'; }
    else if (a === 'open') { if (['open', 'later'].includes(S.status)) S.status = 'open'; }
    else if (a === 'hide') { S.status = 'hidden'; S.neverShow = true; S.completed = false; }
    else if (a === 'close') { if (['open', 'later', 'done'].includes(S.status)) S.status = 'done'; S.completed = false; }
    else if (a === 'dismiss-new') S.whatsNewDismissed = true;
    else if (a === 'skip-step') { for (const s of S.steps) if (s.id === id) s.skipped = true; }
    else if (a === 'unskip-step') { for (const s of S.steps) if (s.id === id) s.skipped = false; }
    else return null;
    return dto();
  }
  function route(req, p, url, body, send, res) {
    if (p !== '/api/roadmap') return false;
    if (req.method === 'GET') { send(res, 200, dto()); return true; }
    if (req.method !== 'POST') { send(res, 405, { error: 'Methode nicht erlaubt.' }); return true; }
    const r = act(String(body.action || ''), String(body.id || ''));
    if (!r) { send(res, 400, { error: 'Unbekannte Aktion.' }); return true; }
    send(res, 200, r);
    return true;
  }
  const jobs = {
    async 'roadmap-words'(p, ctx) {
      S.calls.words++;
      cycle();
      if (!['groq', 'claude-code', 'claude-api'].includes(p.provider)) throw new Error("Unbekannte KI '" + p.provider + "'.");
      ctx.step('Stelle deinen Plan zusammen …', 0.4); await ctx.tick(1);
      if (S.slow) { for (let i = 0; i < 600; i++) await ctx.tick(1); }   // a slow provider (Claude Code): the user's own job must not wait for this
      const d = dto();
      const todo = d.steps.filter(s => s.state === 'todo');
      const sigAll = todo.map(s => s.id + '=' + (D.kinds[s.kind] ? now_(S.steps.find(x => x.id === s.id)).sig : '')).join('|');
      if (S.ai === 'bad') { S.wordsTried = sigAll; return { ok: false, used: false, provider: p.provider, model: '', steps: [], reason: 'Die Antwort war nicht brauchbar.' }; }
      const w = { steps: {}, sigs: {}, intro: 'Schön, dass du da bist – hier ist, was bei deinem PC zuerst Sinn macht.', introSig: sigAll, provider: p.provider, model: 'mock-modell', at: now() };
      for (const s of todo) { w.steps[s.id] = 'Für deinen PC formuliert: ' + s.title + ' lohnt sich jetzt.'; w.sigs[s.id] = now_(S.steps.find(x => x.id === s.id)).sig; }
      S.words = w; S.wordsTried = sigAll;
      return { ok: true, used: true, provider: p.provider, model: 'mock-modell', steps: Object.keys(w.steps), reason: '' };
    }
  };
  /** Hint ids (patterns) an open or skipped step covers - only while the plan is on Start (open or folded). Like core/Roadmap.ps1 Get-VxRoadmapCoveredHintIds. */
  function covered() {
    if (!['open', 'later'].includes(S.status)) return [];
    const out = [];
    for (const s of S.steps) { if (s.doneAt) continue; for (const h of D.kinds[s.kind].hints || []) out.push(h); }
    return out;
  }
  /** POST /__mock/roadmap { reset, facts, fix, version, kind, setupDone, ai } */
  function control(b) {
    if (b.reset) reset();
    if (b.facts) Object.assign(S.fx, b.facts);
    if (b.fix === 'package') S.fx.packageOpen = 0;
    if (b.fix === 'detweak') S.fx.foreign = 0;
    if (b.fix === 'cleanup') S.fx.tempMB = 40;
    if (b.fix === 'games') S.fx.boosted = S.fx.games.slice();
    if (b.fix === 'bios') S.fx.bios = { ids: [], games: [], high: 0 };
    if (b.fix === 'doctor') S.fx.doctor = null;
    if (b.fix === 'network') S.fx.netAt = now();
    if ('version' in b) S.ver = b.version || null;
    if ('setupDone' in b) S.setupDone = !!b.setupDone;
    if (b.ai) S.ai = b.ai;
    if ('slow' in b) S.slow = !!b.slow;
    if (b.kind) S.kind = b.kind;
    return { status: S.status, steps: S.steps.length, calls: S.calls };
  }
  return { route, control, reset, jobs, covered, state: S };
}
