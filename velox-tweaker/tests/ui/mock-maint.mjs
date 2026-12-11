// VELOX 2.2 geplante Wartung for the UI mock backend (tests/ui/mock-server.mjs): GET /api/maintenance, /api/maintenance/last,
// POST /api/maintenance/schedule | notify | remove-all and the job "maintenance-run". The rules are the backend's
// (core/Maintenance.ps1), ported compactly; the --real run uses the real backend in simulate mode.
const pad = (n) => String(n).padStart(2, '0');
const isoOf = (d) => d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + 'T' + pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds());
const DAYS = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];
const ITEMS = [
  { id: 'clean', name: 'Reinigung (schnell)', icon: 'broom', admin: true, desc: 'Räumt Zwischenspeicher und temporäre Dateien auf – Browser, Discord, Launcher, Absturzberichte. Nur Dateien, die Programme von selbst neu anlegen.', adminNote: 'Die Windows-Ordner (Windows\\Temp, Absturzdumps, Fehlerberichte) räumt VELOX nur auf, wenn du es selbst öffnest und „Jetzt ausführen“ klickst.', defaults: { freq: 'weekly', day: 7, dom: 1, time: '19:00' } },
  { id: 'doctor', name: 'PC-Doktor-Untersuchung', icon: 'hz', admin: false, desc: 'Untersucht deinen PC wie der PC-Doktor und merkt sich den Befund. Standardmäßig wird nur gelesen, nichts verändert – „Sicheres automatisch beheben“ schaltest du auf der Seite PC-Doktor ein.', adminNote: 'Ohne Administratorrechte kann der PC-Doktor ein paar Bereiche nicht lesen – die zeigt er dann als „nicht gemessen“ statt zu raten.', defaults: { freq: 'monthly', day: 7, dom: 1, time: '19:15', autofix: false } },
  { id: 'score', name: 'PC-Score prüfen', icon: 'gauge', admin: false, desc: 'Berechnet deinen PC-Score neu und legt einen Punkt in deinem Verlauf an – so siehst du, ob dein PC mit der Zeit besser oder schlechter wird.', adminNote: '', defaults: { freq: 'weekly', day: 7, dom: 1, time: '19:30' } },
  { id: 'update', name: 'VELOX-Update prüfen', icon: 'download', admin: false, desc: 'Fragt bei GitHub nach der neuesten VELOX-Version und sagt dir Bescheid. Installiert wird nie etwas von selbst.', adminNote: '', defaults: { freq: 'startup', day: 7, dom: 1, time: '19:00' } }
];
const SUMMARY = {
  clean: (el) => ({ status: el ? 'warn' : 'warn', summary: el ? 'Testmodus: wären 1,4 GB frei geworden' : 'Testmodus: wären 612 MB frei geworden', detail: el ? [] : ['6 Bereiche (Windows-Ordner) gibt es nur beim Öffnen von VELOX – dafür braucht es Administratorrechte.'] }),
  doctor: () => ({ status: 'ok', summary: '0 kritisch · 2 zum Prüfen · 5 gut', detail: [] }),   // (with the autofix switch on the real backend says "x von y Problemen behoben …")
  score: () => ({ status: 'ok', summary: 'PC-Score: 78 von 100', detail: [] }),
  update: () => ({ status: 'ok', summary: 'VELOX ist aktuell.', detail: [] })
};

export function createMaint(env) {
  const S = { notify: true, items: {}, runs: [], tasks: {} };
  const reset = () => { S.notify = true; S.runs = []; S.tasks = {}; for (const it of ITEMS) S.items[it.id] = Object.assign({ enabled: false }, it.defaults); };
  reset();
  const norm = (b, d) => {
    const freq = ['weekly', 'monthly', 'startup'].includes(b.freq) ? b.freq : d.freq;
    const day = Number.isInteger(b.day) && b.day >= 1 && b.day <= 7 ? b.day : d.day;
    const dom = Number.isInteger(b.dom) && b.dom >= 1 && b.dom <= 28 ? b.dom : d.dom;
    const time = /^([01]\d|2[0-3]):[0-5]\d$/.test(String(b.time || '')) ? b.time : d.time;
    const out = { enabled: b.enabled === true, freq, day, dom, time };
    if ('autofix' in d) out.autofix = b.autofix === true;   // VELOX 4.2: only the Doktor item - "Doktor behebt Sicheres automatisch"
    return out;
  };
  const when = (s) => s.freq === 'weekly' ? 'jeden ' + DAYS[s.day - 1] + ' um ' + s.time + ' Uhr' : s.freq === 'monthly' ? 'am ' + s.dom + '. jedes Monats um ' + s.time + ' Uhr' : 'bei jeder Anmeldung (ca. 3 Minuten danach)';
  function next(s) {
    if (!s.enabled || s.freq === 'startup') return null;
    const now = new Date(); const [h, m] = s.time.split(':').map(Number);
    if (s.freq === 'weekly') { for (let i = 0; i <= 7; i++) { const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() + i, h, m); const iso = d.getDay() === 0 ? 7 : d.getDay(); if (iso === s.day && d > now) return isoOf(d); } return null; }
    for (let k = 0; k <= 2; k++) { const d = new Date(now.getFullYear(), now.getMonth() + k, s.dom, h, m); if (d > now) return isoOf(d); }
    return null;
  }
  const runDto = (r) => r;
  function dto() {
    const items = ITEMS.map(it => {
      const s = S.items[it.id]; let last = null;
      for (let i = S.runs.length - 1; i >= 0 && !last; i--) { const x = S.runs[i].items.find(y => y.id === it.id); if (x) last = { at: S.runs[i].at, source: S.runs[i].source, status: x.status, summary: x.summary, detail: x.detail }; }
      const state = S.tasks[it.id] ? 'active' : 'none';
      return { id: it.id, name: it.name, icon: it.icon, desc: it.desc, adminNote: it.adminNote, needsAdmin: it.admin, schedule: s, whenText: s.enabled ? when(s) : '', task: { state, path: '\\VELOX\\Wartung-' + it.id, nextRun: next(s), onLogon: s.enabled && s.freq === 'startup', missing: s.enabled && state !== 'active' }, last };
    });
    return { items, notify: S.notify, canSchedule: true, reason: '', via: 'host', runs: S.runs.slice(-12).reverse().map(runDto), simulate: true, admin: true, minimizeToTray: env.W().settings.minimizeToTray === true };
  }
  function journal(label, item, before, after) {
    const w = env.W(); const id = new Date().toISOString().replace(/\D/g, '').slice(0, 14) + '-maintenance-' + (w.backups.length + 1);
    w.backups.unshift({ id, label, kind: 'maintenance', created: isoOf(new Date()), simulate: true, entries: [{ op: 'maintask', item, before, after, restorable: true }] });
  }
  function runItems(ids, source) {
    const elevated = source !== 'scheduled';
    const items = ids.map(id => { const it = ITEMS.find(x => x.id === id); const r = SUMMARY[id](elevated); return { id, name: it.name, icon: it.icon, status: r.status, summary: r.summary, detail: r.detail }; });
    const warn = items.some(i => i.status === 'warn' || i.status === 'admin');
    const run = { id: new Date().toISOString().replace(/\D/g, '').slice(0, 14) + '-' + ids[0], at: isoOf(new Date()), source, elevated, simulate: true, ok: true, title: warn ? 'VELOX-Wartung: bitte mal ansehen' : 'VELOX-Wartung erledigt', text: items.map(i => i.name + ': ' + i.summary).join('\n'), items, notify: S.notify && source !== 'manual' };
    S.runs.push(run); if (S.runs.length > 40) S.runs.shift();
    return run;
  }
  const jobs = {
    async 'maintenance-run'(p, ctx) {
      const ids = (p.items || []).filter(i => ITEMS.some(x => x.id === i));
      if (!ids.length) throw new Error('Keine Wartungsaufgabe ausgewählt.');
      ctx.step('Wartung läuft …', 0.3); await ctx.tick(1);
      return runItems(ids, p.source === 'tray' ? 'tray' : 'manual');
    }
  };
  function route(req, p, url, body, send, res) {
    const post = req.method === 'POST';
    if (p === '/api/maintenance' && req.method === 'GET') { send(res, 200, dto()); return true; }
    if (p === '/api/maintenance/last' && req.method === 'GET') { send(res, 200, { last: S.runs.length ? S.runs[S.runs.length - 1] : null }); return true; }
    if (p === '/api/maintenance/schedule' && post) {
      const it = ITEMS.find(x => x.id === body.item); if (!it) { send(res, 400, { error: 'Diese Wartungsaufgabe gibt es nicht.' }); return true; }
      const before = S.items[it.id]; const after = norm(body, it.defaults);
      S.items[it.id] = after; if (after.enabled) S.tasks[it.id] = true; else delete S.tasks[it.id];
      journal('Wartung: ' + it.name + ' – ' + (after.enabled ? when(after) : 'aus'), it.id, before, after);
      send(res, 200, dto()); return true;
    }
    if (p === '/api/maintenance/notify' && post) { if (typeof body.notify !== 'boolean') { send(res, 400, { error: 'notify muss true oder false sein.' }); return true; } S.notify = body.notify; send(res, 200, dto()); return true; }
    if (p === '/api/maintenance/remove-all' && post) {
      for (const it of ITEMS) { if (S.items[it.id].enabled || S.tasks[it.id]) { const b = S.items[it.id]; S.items[it.id] = Object.assign({}, b, { enabled: false }); delete S.tasks[it.id]; journal('Wartung: alle geplanten Aufgaben entfernt', it.id, b, S.items[it.id]); } }
      send(res, 200, dto()); return true;
    }
    return false;
  }
  function events() {
    const W = { scheduled: 'Geplant', manual: 'Von Hand', tray: 'Taskleiste' };
    return S.runs.map(r => ({ id: 'maint:' + r.id, at: r.at, type: 'maintenance', group: 'maintenance', title: 'Wartung · ' + W[r.source], detail: r.items.map(i => i.name + ': ' + i.summary).join(' · '), source: 'Wartung', count: 0, tweakCount: 0, tweakIds: [], backupId: null, restorable: false, simulate: true, icon: 'calendar' }));
  }
  return { jobs, route, events, reset };
}
