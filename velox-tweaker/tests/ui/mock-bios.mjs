// BIOS-Automatik for the UI mock backend (tests/ui/mock-server.mjs): the bios-settings*, bios-recheck and bios-update-* jobs and the
// /api/bios/pending + /api/bios/capabilities routes. The data is the backend's own output for its fake PCs (tests/ui/biosauto-sample.json,
// kept in step with core/BiosVendor*.ps1 / core/BiosUpdate*.ps1 by the 'biosauto' backend test); the --real run uses the real backend
// with VELOX_BIOSAUTO_FIXTURE. A BIOS password is checked here only to play the flow ("omen-test-pw") and is never kept.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
let SAMPLE = null;
const sample = () => { if (!SAMPLE) SAMPLE = JSON.parse(fs.readFileSync(path.join(here, 'biosauto-sample.json'), 'utf8')); return SAMPLE; };
// The sample was written through a serializer that unwraps one-element lists (PowerShell); the real backend sends arrays. Put them back.
const LISTS = new Set(['goals', 'results', 'items', 'checks', 'blockers', 'plain', 'lines', 'docs', 'attributes', 'lastResults', 'stability']);
function lists(o, parent) {
  if (Array.isArray(o)) return o.map(x => lists(x, parent));
  if (o && typeof o === 'object') {
    const r = {};
    for (const k of Object.keys(o)) {
      const v = o[k];
      // texts.items[].steps is a map per vendor (an object on purpose); guided.steps is a list
      const isList = (LISTS.has(k) || (k === 'steps' && parent === 'guided')) && v !== null && v !== undefined && !Array.isArray(v) && (typeof v === 'object' || typeof v === 'string') && !(k === 'stability' && typeof v === 'object' && 'title' in v);
      r[k] = isList ? [lists(v, k)] : lists(v, k);
    }
    return r;
  }
  return o;
}
const clone = (o) => lists(JSON.parse(JSON.stringify(o)));
const pad = (n) => String(n).padStart(2, '0');
const isoNow = () => { const d = new Date(); return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + 'T' + pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds()); };

// scenario: which fake PC the settings part reports (asus = read-only, the default); update: which fake PC the update part reports
const B = { scenario: 'asus', update: 'asus', pending: [], rebooted: false, applied: null, updPending: false, updDone: false, calls: [] };
export function resetBiosAuto() { Object.assign(B, { scenario: 'asus', update: 'asus', pending: [], rebooted: false, applied: null, updPending: false, updDone: false, calls: [] }); }
export function setBiosAuto(body) {
  if (body.reset) resetBiosAuto();
  if (body.scenario && (sample()[body.scenario])) B.scenario = body.scenario;
  if (body.update && (sample().update[body.update])) B.update = body.update;
  if (body.reboot) B.rebooted = true;
  return { scenario: B.scenario, update: B.update, calls: B.calls.slice() };
}
const S = () => sample()[B.scenario];
/** bios-scan of a BIOS-Automatik fake PC (null = the old fixtures decide). */
export function biosAutoScan() {
  if (B.scenario === 'asus') return null;
  const s = S();
  return clone(B.rebooted && s.scanAfter ? s.scanAfter : s.scan);
}

function pendingSummary() {
  const items = B.pending.map(p => ({ id: 'setting-' + p.goal, kind: 'setting', goal: p.goal, title: p.title, from: p.before, to: p.after, appliedAt: isoNow(), rebooted: B.rebooted }));
  let update = null;
  if (B.updPending) update = { kind: 'update', method: 'dell-dup', title: 'Dell Precision 3680 Tower', fromVersion: '1.21.0', expectedVersion: '1.26.1', startedAt: isoNow(), rebooted: B.rebooted };
  return { count: items.length + (update ? 1 : 0), items, update, needsRecheck: B.rebooted && (items.length > 0 || !!update), lastResults: [] };
}

export const biosAutoJobs = {
  async 'bios-settings'(p, ctx) {
    ctx.step('Frage die Herstellerschnittstelle …', 0.4); await ctx.tick(0.4);
    const s = S();
    return clone({ plan: (B.rebooted && s.settingsAfter ? s.settingsAfter : s.settings).plan, pending: pendingSummary(), scanned: isoNow() });
  },
  async 'bios-settings-apply'(p, ctx) {
    B.calls.push({ type: 'apply', goals: p.goals, password: !!p.password, confirm: !!p.confirm, suspendBitLocker: p.suspendBitLocker });
    if (!p.confirm) throw new Error('Bitte bestätige die Änderung ausdrücklich.');
    const s = S();
    ctx.step('Setze die Einstellungen …', 0.5); await ctx.tick(0.6);
    if (s.settings.plan.passwordSet === true) {
      if (!p.password) return clone(s.applyNeedsPassword);
      if (p.password !== 'omen-test-pw') return { ok: false, results: (p.goals || []).map(g => ({ goal: g, title: g, ok: false, message: 'Zugriff verweigert – das BIOS-Passwort fehlt oder ist falsch.' })), rebootNeeded: false, bitlockerPaused: false, nextStep: 'Nichts wurde geändert.' };
    }
    const r = clone(s.apply);
    r.results = r.results.filter(x => (p.goals || []).includes(x.goal));
    if (!r.results.length) throw new Error('Es wurde nichts ausgewählt.');
    B.pending = B.pending.filter(x => !r.results.some(y => y.goal === x.goal)).concat(r.results.filter(x => x.ok).map(x => ({ goal: x.goal, title: x.title, before: x.before, after: x.after })));
    B.applied = r.backupId || '20260101-000000-bios';
    r.backupId = B.applied;
    r.bitlockerPaused = !!p.suspendBitLocker && r.results.some(x => /secure|tpm/i.test(x.goal));
    return r;
  },
  async 'bios-settings-revert'(p, ctx) {
    B.calls.push({ type: 'revert', backupId: p.backupId, password: !!p.password });
    ctx.step('Setze die alten Werte zurück …', 0.5); await ctx.tick(0.5);
    const s = S();
    B.pending = []; B.applied = null;
    return clone(s.revert || { ok: true, results: [], rebootNeeded: true });
  },
  async 'bios-recheck'(p, ctx) {
    ctx.step('Lese das BIOS neu …', 0.4); await ctx.tick(0.5);
    if (p.simulateReboot) B.rebooted = true;
    if (!B.pending.length && !B.updPending) return { checked: false, message: 'Es wartet nichts auf einen Neustart.', items: [], update: null, summary: { done: 0, waiting: 0, failed: 0 } };
    const s = S();
    const out = { checked: true, items: [], update: null, summary: { done: 0, waiting: 0, failed: 0 }, rebooted: B.rebooted, checkedAt: isoNow() };
    if (B.pending.length) {
      const src = clone(B.rebooted ? s.recheckDone : s.recheckWaiting);
      out.items = src.items.filter(i => B.pending.some(x => x.goal === i.goal));
      for (const i of out.items) out.summary[i.state === 'done' ? 'done' : i.state === 'failed' ? 'failed' : 'waiting']++;
      if (B.rebooted) B.pending = [];
    }
    if (B.updPending) {
      const u = sample().update.dell;
      out.update = clone(B.rebooted ? u.recheckDone.update : u.recheckWaiting.update);
      out.summary[out.update.state === 'verified' ? 'done' : out.update.state === 'waiting' ? 'waiting' : 'failed']++;
      if (B.rebooted) { B.updPending = false; B.updDone = true; }
    }
    if (B.rebooted && !B.pending.length && !B.updPending) B.rebootedDone = true;
    return out;
  },
  async 'bios-update-check'(p, ctx) {
    ctx.step('Frage die offizielle Quelle …', 0.3); await ctx.tick(0.6);
    const u = sample().update[B.update];
    return clone(B.updDone && u.checkAfter ? u.checkAfter : u.check);
  },
  async 'bios-update-apply'(p, ctx) {
    B.calls.push({ type: 'update', confirm: !!p.confirm, acknowledged: !!p.acknowledged, token: p.token, password: !!p.password });
    if (!p.confirm || !p.acknowledged) throw new Error('Bitte bestätige das BIOS-Update ausdrücklich und bestätige, dass du die Warnung gelesen hast.');
    const u = sample().update[B.update];
    if (!u.check.token || p.token !== u.check.token) throw new Error('Die Bestätigung gehört nicht zu diesem Angebot. Prüfe noch einmal auf ein BIOS-Update.');
    ctx.step('Prüfe noch einmal alles …', 0.2); await ctx.tick(0.4);
    if (!u.check.canStart) return { ok: false, started: false, blocked: true, checks: u.check.checks, blockers: u.check.blockers, message: 'Das BIOS-Update wurde nicht gestartet, weil eine Sicherheitsprüfung nicht bestanden ist.' };
    ctx.step('Bereite das BIOS-Update vor …', 0.7); await ctx.tick(0.8);
    const r = clone((u.apply || sample().update.dell.apply));
    B.updPending = true; B.updDone = false;
    return r;
  }
};

export function biosAutoRoute(req, p, send, res) {
  if (p === '/api/bios/pending' && req.method === 'GET') { send(res, 200, pendingSummary()); return true; }
  if (p === '/api/bios/capabilities' && req.method === 'GET') { send(res, 200, clone(S().caps)); return true; }
  return false;
}
