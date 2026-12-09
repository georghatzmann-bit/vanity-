// Gaming Lab for the UI mock backend (tests/ui/mock-server.mjs): the /api/lab/* routes and the lab-*
// job types with the same shapes core/Lab.ps1, core/LabMon.ps1 and core/LabNet.ps1 produce in the
// Testmodus (the --real UI run checks the real backend with the same assertions).

const L = { runs: [], frames: new Map(), installed: false, rules: [], sim: new Set(), session: null, lastEnded: null, log: [], seq: 0, samples: [] };
export function resetLab() { Object.assign(L, { runs: [], frames: new Map(), installed: false, rules: [], sim: new Set(), session: null, lastEnded: null, log: [], seq: 0, samples: [] }); }

const isoNow = () => { const d = new Date(); const p = (n) => String(n).padStart(2, '0'); return d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate()) + 'T' + p(d.getHours()) + ':' + p(d.getMinutes()) + ':' + p(d.getSeconds()); };
function rnd(seed) { let s = seed >>> 0; return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; }; }
const runId = () => { const d = isoNow().replace(/[-:]/g, '').replace('T', '-'); return d + '-' + Math.floor(Math.random() * 65536).toString(16).padStart(4, '0'); };

function frames(seconds, fps, seed) {
  const r = rnd(seed); const out = []; let t = 0; const base = 1000 / fps;
  while (t < seconds * 1000) {
    let ft = base * (1 + 0.06 * Math.sin(t / 4100)) * (0.94 + 0.12 * r());
    if (r() < 0.0016) ft = base * (2.6 + 2.5 * r());
    out.push(Math.round(ft * 100) / 100); t += ft;
  }
  return out;
}
function stats(ft) {
  const n = ft.length; const sum = ft.reduce((a, b) => a + b, 0); const s = ft.slice().sort((a, b) => a - b);
  const pct = (p) => s[Math.min(n, Math.max(1, Math.ceil(p / 100 * n))) - 1];
  const low = (share) => { const k = Math.max(1, Math.floor(n * share)); let x = 0; for (let i = n - k; i < n; i++) x += s[i]; return 1000 / (x / k); };
  const med = pct(50); const lim = Math.max(2 * med, med + 10); const st = ft.filter(x => x >= lim);
  const r1 = (v, d = 1) => Math.round(v * 10 ** d) / 10 ** d;
  const seg = []; const per = Math.ceil(n / 6); for (let i = 0; i < 6; i++) { const a = ft.slice(i * per, (i + 1) * per); if (a.length) seg.push(r1(1000 * a.length / a.reduce((x, y) => x + y, 0), 2)); }
  return { frames: n, durationSec: r1(sum / 1000, 2), avgFps: r1(1000 * n / sum), low1: r1(low(0.01)), low01: r1(low(0.001)), p50: r1(med, 2), p90: r1(pct(90), 2), p95: r1(pct(95), 2), p99: r1(pct(99), 2), p999: r1(pct(99.9), 2),
    minFt: s[0], maxFt: s[n - 1], stutters: st.length, stutterLimit: r1(lim, 2), stutterPct: r1(100 * st.reduce((a, b) => a + b, 0) / sum, 2), segFps: seg, segLow1: seg.map(x => r1(x * 0.72, 2)) };
}
function noise(v) { if (v.length < 2) return 0; const m = v.reduce((a, b) => a + b, 0) / v.length; const sd = Math.sqrt(v.reduce((a, b) => a + (b - m) ** 2, 0) / (v.length - 1)); return 100 * (sd / Math.sqrt(v.length)) / m; }
function compare(a, b) {
  const de = (v) => Math.abs(v).toFixed(1).replace('.', ',');
  const metric = (id, label, va, vb, sa, sb, floor) => {
    const diff = 100 * (vb - va) / va; const nz = Math.max(floor, 2 * Math.sqrt(noise(sa) ** 2 + noise(sb) ** 2));
    const sig = Math.abs(diff) > nz; return { id, label, before: va, after: vb, diffPct: Math.round(diff * 10) / 10, noisePct: Math.round(nz * 10) / 10, significant: sig, better: sig ? diff > 0 : null };
  };
  const m = [metric('avgFps', 'Ø FPS', a.stats.avgFps, b.stats.avgFps, a.stats.segFps, b.stats.segFps, 2), metric('low1', '1 % Low', a.stats.low1, b.stats.low1, a.stats.segLow1, b.stats.segLow1, 4), metric('low01', '0,1 % Low', a.stats.low01, b.stats.low01, a.stats.segLow1, b.stats.segLow1, 8)];
  const x = m[0];
  const verdict = !x.significant ? 'same' : x.better ? 'better' : 'worse';
  const text = verdict === 'same' ? 'Unterschied innerhalb der Messschwankung (± ' + de(x.noisePct) + ' %) – kein messbarer Effekt.' : 'Nachher im Schnitt ' + de(x.diffPct) + ' % ' + (verdict === 'better' ? 'mehr' : 'weniger') + ' FPS – ' + (verdict === 'better' ? 'deutlich mehr als' : 'mehr als') + ' die Messschwankung (± ' + de(x.noisePct) + ' %).';
  return { verdict, text, metrics: m, notes: ['Testmodus: Beispieldaten, keine echte Messung.'], stutters: { before: a.stats.stutters, after: b.stats.stutters }, before: a.id, after: b.id };
}

const NET = {
  targets: [{ id: 'cloudflare', label: 'Cloudflare', host: '1.1.1.1', desc: 'Weltweites Anycast-Netz.' }, { id: 'google', label: 'Google', host: '8.8.8.8', desc: 'Googles öffentlicher DNS.' }, { id: 'quad9', label: 'Quad9', host: '9.9.9.9', desc: 'Gemeinnütziger DNS-Dienst.' }],
  regionNote: 'Offizielle Ping-Adressen für Spiele-Regionen veröffentlichen die großen Hersteller nicht – deshalb misst VELOX nur deinen eigenen Server (z. B. FiveM-IP:Port) und die öffentlichen Anycast-Ziele.',
  resolvers: [{ id: 'cloudflare', label: 'Cloudflare', ip: '1.1.1.1', ip2: '1.0.0.1', tweak: 'network.dns-cloudflare' }, { id: 'google', label: 'Google', ip: '8.8.8.8', ip2: '8.8.4.4', tweak: 'network.dns-google' }, { id: 'quad9', label: 'Quad9', ip: '9.9.9.9', ip2: '149.112.112.112', tweak: 'network.dns-quad9' }, { id: 'adguard', label: 'AdGuard', ip: '94.140.14.14', ip2: '94.140.15.15', tweak: 'network.dns-adguard' }],
  loadSource: 'speed.cloudflare.com'
};
const CPU = { name: 'AMD Ryzen 7 5800X3D 8-Core Processor', x3d: 'single', dual: false, ccds: [{ index: 0, l3MB: 96, group: 0, firstThread: 0, lastThread: 15, threads: 16, mask: '0x000000000000FFFF', vcache: true }], vcacheMask: null, note: 'Dein Ryzen X3D hat nur einen Chiplet – alle Kerne sitzen schon am großen 3D-V-Cache. Eine Zuweisung ist nicht nötig.', source: 'sim' };

function gmLog(level, msg) { L.log.push({ t: isoNow().slice(11), level, msg }); if (L.log.length > 80) L.log.shift(); }
function watch() {
  if (L.session && !L.sim.has(L.session.exe.toLowerCase())) {
    L.lastEnded = { game: L.session.game, started: L.session.since, ended: isoNow(), durationSec: Math.round((Date.now() - L.session._t) / 1000), reason: L.session._stop ? 'Von dir beendet' : 'Spiel beendet', purges: 0, simulated: true, actions: L.session.actions, problems: [] };
    gmLog('info', L.session.game + ': Spielmodus aus (' + L.lastEnded.reason + '), alles zurückgesetzt.');
    L.session = null;
  }
  if (!L.session) {
    const r = L.rules.find(x => x.enabled && L.sim.has(x.exe.toLowerCase()));
    if (r && L.suppress !== r.exe.toLowerCase()) {
      const actions = [];
      if (r.power) actions.push({ id: 'power', label: 'Energieplan „Höchstleistung“', status: 'sim', note: 'für diese Spielsitzung' });
      if (r.quiet) actions.push({ id: 'quiet', label: 'Benachrichtigungen stumm', status: 'sim', note: 'Windows zeigt keine Banner, bis das Spiel endet' });
      if (r.priority !== 'none') actions.push({ id: 'priority', label: r.priority === 'high' ? 'Priorität „Hoch“' : 'Priorität „Höher als normal“', status: 'sim', note: '' });
      for (const a of r.apps) actions.push({ id: 'app:' + a.exe.toLowerCase(), label: a.name + (a.mode === 'close' ? ' geschlossen' : ' pausiert'), status: 'sim', note: a.mode === 'close' ? 'VELOX startet es danach nicht von selbst neu' : 'läuft weiter, sobald das Spiel endet' });
      if (r.timer) actions.push({ id: 'timer', label: 'Timer-Auflösung 0,5 ms angefordert', status: 'sim', note: '' });
      L.session = { game: r.name, exe: r.exe, since: isoNow(), simulated: true, purges: 0, actions, _t: Date.now() };
      gmLog('info', 'Testmodus: ' + r.name + ' gestartet – Spielmodus an.');
      for (const a of actions) gmLog('ok', a.label + (a.note ? ' – ' + a.note : ''));
    }
  }
  if (L.suppress && !L.sim.has(L.suppress)) L.suppress = null;
}
function gmDto() {
  watch();
  const enabled = L.rules.filter(r => r.enabled).length;
  return { active: !!L.session, session: L.session ? { game: L.session.game, exe: L.session.exe, since: L.session.since, simulated: true, purges: 0, actions: L.session.actions } : null, watching: enabled > 0, rulesEnabled: enabled, lastEnded: L.lastEnded, log: L.log.slice(), running: true, simGames: Array.from(L.sim) };
}
function sample() {
  L.seq++; const k = L.seq; const r = rnd(k);
  const cores = Array.from({ length: 16 }, (_, c) => Math.round(Math.max(1, Math.min(100, 28 + 22 * Math.sin((k + c * 3) / 7) + (c < 2 ? 30 : 0) + 12 * r())) * 10) / 10);
  const s = { seq: k, t: Date.now(), cpu: { total: Math.round(cores.reduce((a, b) => a + b, 0) / 16 * 10) / 10, cores, dpc: 0.12, isr: 0.05 }, ram: { totalGB: 32, usedGB: 14.3 }, gpu: { load: 95, vramUsedMB: 8120, vramTotalMB: 12282, tempC: 65, clockMHz: 2790, powerW: 176.4 },
    disk: { readMBs: 12.4, writeMBs: 1.2 }, net: { downMbit: 1.8, upMbit: 0.5 }, procs: [{ name: 'GTA5.exe', cpu: 33.1, ramMB: 5210 }, { name: 'Discord.exe', cpu: 2.1, ramMB: 412 }, { name: 'chrome.exe', cpu: 1.4, ramMB: 1840 }] };
  L.samples.push(s); if (L.samples.length > 90) L.samples.shift();
}

export const labJobs = {
  async 'lab-tool-install'(p, ctx) { for (const x of [0.3, 0.6, 0.9]) { ctx.step('PresentMon 2.6.1 wird geladen (Testmodus) …', x); await ctx.tick(1); } L.installed = true; ctx.log('ok', 'Testmodus: PresentMon gilt als geladen – es wurde nichts heruntergeladen.'); return { ok: true, simulated: true, tool: toolDto() }; },
  async 'lab-bench'(p, ctx) {
    const exe = String(p.exe || '');
    if (!/^[A-Za-z0-9 ._()+-]{1,80}\.exe$/.test(exe)) throw new Error('Kein gültiges Spiel gewählt (Name der .exe).');
    const sec = Math.max(5, Math.min(300, Number(p.seconds) || 60));
    for (let i = 1; i <= 8; i++) { ctx.step('Aufnahme läuft (Testmodus) – ' + Math.round(sec * i / 8) + ' von ' + sec + ' s', 0.1 + 0.8 * i / 8); await ctx.tick(1); }
    const ft = frames(Math.min(sec, 60), 141, L.runs.length * 7 + 3);
    const st = stats(ft);
    const run = { id: runId(), created: isoNow(), label: String(p.label || '').slice(0, 40), tag: /^[A-Za-z0-9:_.-]{1,80}$/.test(p.tag || '') ? p.tag : '', source: /^[a-z0-9-]{1,24}$/.test(p.source || '') ? p.source : 'lab', simulated: true,
      game: { name: p.name || exe.replace(/\.exe$/i, ''), exe, process: exe, id: p.gameId || '' }, seconds: sec, stats: st,
      insights: { presentMode: 'Hardware: Independent Flip', presentModeShare: 1, api: 'DXGI', syncInterval: '0', tearing: true, gpuBusyShare: 0.935, displayMs: 2.3, inputToPhotonMs: 18.4, droppedPct: 0.3 },
      notes: [{ id: 'mode', tone: 'good', text: 'Ausgabe: „Hardware: Independent Flip“ – das Spiel umgeht den Desktop-Compositor, so wenig Verzögerung wie möglich.' }, { id: 'limit', tone: 'info', text: 'Grafikkarte zu 94 % der Frame-Zeit beschäftigt: GPU-Limit. Mehr FPS bringen hier vor allem niedrigere Grafikeinstellungen oder Auflösung – Windows-Tweaks kaum.' }, { id: 'stutter', tone: 'info', text: st.stutters + ' Ruckler (Frames ab ' + String(st.stutterLimit).replace('.', ',') + ' ms).' }],
      tool: { name: 'PresentMon', version: '2.6.1' } };
    L.runs.unshift(run); L.frames.set(run.id, ft);
    ctx.log('ok', run.game.name + ': Ø ' + st.avgFps + ' FPS');
    return { run };
  },
  async 'lab-latency'(p, ctx) {
    ctx.step('DPC- und Interrupt-Zeit wird gemessen …', 0.4); await ctx.tick(2);
    return { simulated: true, timer: { coarsestMs: 15.625, finestMs: 0.5, currentMs: 1, simulated: true }, timerNote: 'Ab Windows 10 2004 gilt die Timer-Auflösung pro Programm.', globalTimerRequests: null, win11: true,
      bcd: [{ name: 'useplatformclock', label: 'HPET als Zeitgeber erzwungen', value: 'Yes', state: 'set', tweak: 'latency.hpet-not-forced', hint: 'HPET ist als einzige Uhr erzwungen – das kostet auf heutigen PCs meist Leistung und bringt Ruckler.' }, { name: 'useplatformtick', label: 'Plattform-Takt erzwungen', value: null, state: 'default', tweak: 'latency.platform-tick-on', hint: null }, { name: 'disabledynamictick', label: 'Dynamischer Takt abgeschaltet', value: null, state: 'default', tweak: 'latency.dynamic-tick-off', hint: null }],
      hpet: { present: true, enabled: true, simulated: true }, dpc: { cores: Array.from({ length: 16 }, (_, i) => ({ i, dpc: i === 0 ? 0.62 : 0.1, isr: i === 0 ? 0.31 : 0.04 })), avgDpc: 0.12, avgIsr: 0.05, maxCore: 0.93, maxCoreIndex: 0, seconds: 3, simulated: true },
      dpcVerdict: 'good', dpcText: 'Treiber-Last (DPC/ISR) ist unauffällig.', dpcNote: 'Gemessen über 3 Sekunden – ohne Kernel-Aufzeichnung.' };
  },
  async 'lab-net'(p, ctx) {
    for (let i = 1; i <= 5; i++) { ctx.step('Ping ' + i * 4 + ' von 20 …', i / 5); await ctx.tick(0.5); }
    const st = (avg, loss) => ({ sent: 20, received: 20 - loss, lossPct: loss * 5, avgMs: avg, minMs: avg - 1, maxMs: avg + 6, medianMs: avg, jitterMs: 0.8 });
    const targets = (p.targets || []).map(id => NET.targets.find(t => t.id === id)).filter(Boolean).map((t, i) => ({ id: t.id, label: t.label, host: t.host, port: 0, method: 'icmp', stats: st(9 + 3 * i, 0), tone: 'good', verdict: 'Stabil: niedriger Ping, kaum Schwankung, kein Paketverlust.', server: null }));
    if (p.custom) targets.push({ id: 'custom', label: p.custom, host: p.custom.split(':')[0], port: 30120, method: 'tcp', stats: st(31.7, 1), tone: 'bad', verdict: '5,0 % Paketverlust – das merkst du im Spiel als Lags oder „Rubberbanding“.', server: { name: 'Beispiel-RP | Testmodus', players: 187, maxPlayers: 2048 } });
    return { simulated: true, count: 20, targets };
  },
  async 'lab-bufferbloat'(p, ctx) {
    for (const x of [0.2, 0.5, 0.8]) { ctx.step('Bufferbloat-Test (Testmodus) …', x); await ctx.tick(1); }
    const ping = (m) => ({ sent: 20, received: 20, lossPct: 0, avgMs: m, minMs: m - 2, maxMs: m + 8, medianMs: m, jitterMs: 2 });
    return { simulated: true, grade: 'B', text: 'Gut: Lädt jemand etwas herunter, merkst du es im Spiel leicht.', addedMs: 37, idle: ping(12), download: { ping: ping(49), addedMs: 37, mbit: 247.3 }, upload: { ping: ping(21), addedMs: 9, mbit: 48.1 }, usedMB: 0, source: NET.loadSource };
  },
  async 'lab-dns-bench'(p, ctx) {
    for (const x of [0.25, 0.5, 0.75]) { ctx.step('DNS-Abfragen …', x); await ctx.tick(1); }
    const row = (id, label, ip, tweak, med, cur, miss) => ({ id, label, ip, tweak, current: cur, medianMs: med, coldMs: med * 1.9, queries: 32, misses: miss, unreachable: false, fastest: false });
    const rows = [row('cloudflare', 'Cloudflare', '1.1.1.1', 'network.dns-cloudflare', 17.8, false, 0), row('google', 'Google', '8.8.8.8', 'network.dns-google', 25.8, false, 0), row('quad9', 'Quad9', '9.9.9.9', 'network.dns-quad9', 30.1, false, 0), row('current', 'Dein aktueller DNS', '192.168.178.1', null, 30.5, true, 1), row('adguard', 'AdGuard', '94.140.14.14', 'network.dns-adguard', 41, false, 0)];
    (p.extra || []).slice(0, 6).forEach((x, i) => rows.push(row('extra' + (i + 1), String(x.label || 'Eigener DNS ' + (i + 1)), x.ip, null, 14 + 4 * (i + 1), false, 0)));
    rows.sort((a, b) => a.medianMs - b.medianMs);
    rows[0].fastest = true;
    return { simulated: true, domains: 16, resolvers: rows, fastest: 'cloudflare', gainMs: 12.7, current: ['192.168.178.1'] };
  }
};
function toolDto() { return { installed: L.installed, verified: L.installed, simulated: true, name: 'Intel PresentMon', vendor: 'Intel Corporation (GameTechDev)', version: '2.6.1', license: 'MIT', licenseUrl: 'https://github.com/GameTechDev/PresentMon/blob/v2.6.1/LICENSE.txt', copyright: 'Copyright (C) 2017-2024 Intel Corporation', home: 'https://github.com/GameTechDev/PresentMon', url: 'https://github.com/GameTechDev/PresentMon/releases/download/v2.6.1/PresentMon-2.6.1-x64.exe', size: 980320 }; }

const BLOCKED = /^(steam|steamwebhelper|explorer|lsass|csrss|svchost|easyanticheat|vgc|msmpeng|msedgewebview2|dwm)\.exe$/i;
/** Handles /api/lab/*; returns true when it answered. */
export function labRoute(req, p, url, body, send, res) {
  if (!p.startsWith('/api/lab/')) return false;
  const m = req.method;
  if (m === 'GET' && p === '/api/lab/state') { send(res, 200, { simulate: true, windows: false, admin: true, presentmon: toolDto(), runs: L.runs, rules: L.rules, gamemode: gmDto(), cpu: CPU, net: NET, service: { running: true, error: null } }); return true; }
  if (m === 'GET' && p === '/api/lab/gamemode') { const g = gmDto(); send(res, 200, { active: g.active, game: g.session ? g.session.game : null, since: g.session ? g.session.since : null, watching: g.watching }); return true; }
  if (m === 'GET' && p === '/api/lab/monitor') { sample(); const since = Number(url.searchParams.get('since')) || 0; send(res, 200, { seq: L.seq, samples: L.samples.filter(s => s.seq > since), simulated: true, cpu: { name: CPU.name, threads: 16 }, gpu: { name: 'NVIDIA GeForce RTX 4070', source: 'nvidia-smi', note: '' }, running: true }); return true; }
  if (m === 'GET' && p === '/api/lab/processes') { send(res, 200, { processes: [{ exe: 'Discord.exe', name: 'Discord', count: 4, ramMB: 412 }, { exe: 'chrome.exe', name: 'Google Chrome', count: 17, ramMB: 1840 }, { exe: 'Spotify.exe', name: 'Spotify', count: 5, ramMB: 386 }] }); return true; }
  if (m === 'POST' && p === '/api/lab/rules') {
    const out = []; const seen = new Set();
    for (const r of body.rules || []) {
      if (!/^[A-Za-z0-9 ._()+-]{1,80}\.exe$/.test(r.exe || '')) { send(res, 400, { error: 'Ungültiger Programmname: ' + r.exe }); return true; }
      if (seen.has(r.exe.toLowerCase())) { send(res, 400, { error: 'Für ' + r.exe + ' gibt es schon eine Regel.' }); return true; }
      seen.add(r.exe.toLowerCase());
      for (const a of r.apps || []) if (BLOCKED.test(a.exe)) { send(res, 400, { error: a.exe + ' darf nicht pausiert oder geschlossen werden.' }); return true; }
      out.push({ id: r.id || Math.random().toString(16).slice(2, 10), exe: r.exe, name: r.name || r.exe.replace(/\.exe$/i, ''), enabled: r.enabled !== false, power: r.power !== false, priority: ['high', 'abovenormal', 'none'].includes(r.priority) ? r.priority : 'none', quiet: !!r.quiet, apps: (r.apps || []).map(a => ({ exe: a.exe, name: a.name || a.exe, mode: a.mode === 'close' ? 'close' : 'suspend' })), timer: !!r.timer, purge: !!r.purge, purgeMB: Math.max(256, Math.min(16384, Number(r.purgeMB) || 1024)), x3d: !!r.x3d });
    }
    L.rules = out; send(res, 200, { rules: out, gamemode: gmDto() }); return true;
  }
  if (m === 'POST' && p === '/api/lab/gamemode/stop') { const ok = !!L.session; if (ok) { L.session._stop = true; const ex = L.session.exe.toLowerCase(); L.sim.delete(ex); L.suppress = ex; watch(); L.sim.add(ex); L.suppress = ex; } send(res, 200, { ok }); return true; }
  if (m === 'POST' && p === '/api/lab/sim/game') { const e = String(body.exe || '').toLowerCase(); if (body.running === false) L.sim.delete(e); else L.sim.add(e); send(res, 200, { ok: true, running: Array.from(L.sim) }); return true; }
  let mm = p.match(/^\/api\/lab\/runs\/(\d{8}-\d{6}-[0-9a-f]{4})$/);
  if (mm) {
    const r = L.runs.find(x => x.id === mm[1]);
    if (!r) { send(res, 404, { error: 'Messung nicht gefunden.' }); return true; }
    if (m === 'GET') { send(res, 200, Object.assign({}, r, { ft: L.frames.get(r.id) || [] })); return true; }
    if (m === 'DELETE') { L.runs = L.runs.filter(x => x !== r); send(res, 200, { ok: true }); return true; }
    if (m === 'POST') { r.label = String(body.label || '').slice(0, 40); send(res, 200, r); return true; }
  }
  mm = p.match(/^\/api\/lab\/compare\/(\d{8}-\d{6}-[0-9a-f]{4})\/(\d{8}-\d{6}-[0-9a-f]{4})$/);
  if (mm && m === 'GET') {
    const a = L.runs.find(x => x.id === mm[1]); const b = L.runs.find(x => x.id === mm[2]);
    if (!a || !b) { send(res, 404, { error: 'Messung nicht gefunden.' }); return true; }
    send(res, 200, compare(a, b)); return true;
  }
  send(res, 404, { error: 'Unbekannter API-Pfad.' });
  return true;
}
