// VELOX 4 step E - Hinweise for the UI mock backend (tests/ui/mock-server.mjs): GET /api/hints, POST /api/hints/seen|dismiss|reset
// (the introduction "Dein Plan" is tests/ui/mock-roadmap.mjs). The shapes are the backend's (core/Hints.ps1, docs/V4-SPEED-HINTS.md); the hints themselves come from
// POST /__mock/hints { findings: [ { id, kind, severity, priority, area, page, title, text, cta, fingerprint, evidence } ] } -
// no findings by default, exactly like a healthy PC. --real uses the real backend.

export function createHints({ appRoot, hubs, now, covered = () => [] }) {
  const S = { findings: [], dismissed: {}, seen: {}, calls: { hints: 0, seen: [], dismiss: [] } };
  const reset = () => { S.findings = []; S.dismissed = {}; S.seen = {}; S.calls = { hints: 0, seen: [], dismiss: [] }; };
  const empty = () => ({ count: 0, unseen: 0, badge: 0, dot: false, level: null, ids: [] });
  const RANK = { critical: 3, important: 2, info: 1 };
  function dto() {
    S.calls.hints++;
    const all = S.findings.map(f => Object.assign({}, f, { seen: S.seen[f.id] === f.fingerprint, dismissed: S.dismissed[f.id] === f.fingerprint }))
      .sort((a, b) => (b.priority - a.priority) || (a.id < b.id ? -1 : 1));
    const pats = covered();   // what an open step of "Dein Plan" already says (the backend marks it the same way)
    const visible = all.filter(f => !f.dismissed);
    for (const f of visible) f.covered = pats.some(p => p.endsWith('*') ? f.id.startsWith(p.slice(0, -1)) : f.id === p);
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
    return { generatedAt: now(), hints: visible, dismissed: all.filter(f => f.dismissed).map(f => f.id), first: visible.find(f => !f.covered) || null, areas, pages };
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
    return false;
  }
  /** POST /__mock/hints */
  function control(body) {
    if (body.reset) reset();
    if (Array.isArray(body.findings)) S.findings = body.findings;
    return { findings: S.findings.length, calls: S.calls };
  }
  return { route, control, reset, state: S };
}
