// VELOX 4 step E - Hinweise + Einweisung for the UI mock backend (tests/ui/mock-server.mjs): GET /api/hints, POST /api/hints/seen|dismiss|reset,
// GET/POST /api/tour. The shapes are the backend's (core/Hints.ps1, docs/V4-SPEED-HINTS.md); the hints themselves come from
// POST /__mock/hints { findings: [ { id, kind, severity, priority, area, page, title, text, cta, fingerprint, evidence } ] } -
// no findings by default, exactly like a healthy PC. --real uses the real backend.
import fs from 'node:fs';
import path from 'node:path';

export function createHints({ appRoot, hubs, now }) {
  const tour = JSON.parse(fs.readFileSync(path.join(appRoot, 'data', 'tour', 'tour.json'), 'utf8'));
  const S = { findings: [], dismissed: {}, seen: {}, tour: { done: false, skipped: false, step: 0, at: '' }, calls: { hints: 0, seen: [], dismiss: [] } };
  const reset = () => { S.findings = []; S.dismissed = {}; S.seen = {}; S.tour = { done: false, skipped: false, step: 0, at: '' }; S.calls = { hints: 0, seen: [], dismiss: [] }; };
  const tourState = () => ({ done: S.tour.done, skipped: S.tour.skipped, step: S.tour.step, at: S.tour.at, offered: !S.tour.done && !S.tour.skipped });
  const empty = () => ({ count: 0, unseen: 0, badge: 0, dot: false, level: null, ids: [] });
  const RANK = { critical: 3, important: 2, info: 1 };
  function dto() {
    S.calls.hints++;
    const all = S.findings.map(f => Object.assign({}, f, { seen: S.seen[f.id] === f.fingerprint, dismissed: S.dismissed[f.id] === f.fingerprint }))
      .sort((a, b) => (b.priority - a.priority) || (a.id < b.id ? -1 : 1));
    const visible = all.filter(f => !f.dismissed);
    const areas = {}; const pages = {};
    for (const hub of hubs) areas[hub.id] = empty();
    for (const f of visible) {
      for (const [map, key] of [[areas, f.area], [pages, f.page]]) {
        const e = map[key] || (map[key] = empty());
        e.count++; e.ids.push(f.id);
        if (!f.seen) { e.unseen++; e.badge = e.unseen; e.dot = true; }
        if (!e.level || RANK[f.severity] > RANK[e.level]) e.level = f.severity;
      }
    }
    return { generatedAt: now(), hints: visible, dismissed: all.filter(f => f.dismissed).map(f => f.id), first: visible[0] || null, areas, pages, tour: tourState() };
  }
  function route(req, p, url, body, send, res) {
    const post = req.method === 'POST';
    if (p === '/api/hints') { if (req.method !== 'GET') { send(res, 405, { error: 'Methode nicht erlaubt.' }); return true; } send(res, 200, dto()); return true; }
    if (p === '/api/hints/reset' && post) { S.dismissed = {}; S.seen = {}; send(res, 200, { ok: true, hints: dto() }); return true; }
    if ((p === '/api/hints/seen' || p === '/api/hints/dismiss') && post) {
      let ok = false;
      for (const f of S.findings) {
        const match = body.id ? f.id === body.id : (body.area && (f.area === body.area || f.page === body.area));
        if (!match) continue;
        if (p === '/api/hints/seen') S.seen[f.id] = f.fingerprint; else { S.dismissed[f.id] = f.fingerprint; S.seen[f.id] = f.fingerprint; }
        ok = true;
      }
      (p === '/api/hints/seen' ? S.calls.seen : S.calls.dismiss).push(body.id || body.area || '');
      send(res, 200, { ok, hints: dto() });
      return true;
    }
    if (p === '/api/tour') {
      if (req.method === 'GET') { send(res, 200, { skippable: true, steps: tour.steps.map(s => ({ id: s.id, area: s.area, title: s.title, text: s.text })), state: tourState() }); return true; }
      if (post) {
        const a = String(body.action || '');
        if (a === 'step') S.tour.step = Math.max(0, Number(body.step) || 0);
        else if (a === 'done') { S.tour.done = true; S.tour.skipped = false; S.tour.at = now(); S.tour.step = 0; }
        else if (a === 'skip') { S.tour.skipped = true; S.tour.at = now(); }
        else if (a === 'reset') { S.tour.done = false; S.tour.skipped = false; S.tour.step = 0; S.tour.at = ''; }
        else { send(res, 400, { error: 'Unbekannte Aktion.' }); return true; }
        send(res, 200, { skippable: true, steps: tour.steps.map(s => ({ id: s.id, area: s.area, title: s.title, text: s.text })), state: tourState() });
        return true;
      }
    }
    return false;
  }
  /** POST /__mock/hints */
  function control(body) {
    if (body.reset) reset();
    if (Array.isArray(body.findings)) S.findings = body.findings;
    return { findings: S.findings.length, calls: S.calls, tour: tourState() };
  }
  return { route, control, reset, state: S };
}
