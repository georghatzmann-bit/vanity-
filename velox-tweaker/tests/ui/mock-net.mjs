// Netzwerk-Optimierer for the UI mock backend (tests/ui/mock-server.mjs): /api/net/* and the net-* job types with the same
// shapes core/Network.ps1 produces in the Testmodus (the --real UI run checks the real backend with the same assertions).
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const app = path.resolve(here, '..', '..');
const DATA = JSON.parse(fs.readFileSync(path.join(app, 'data', 'network', 'network.json'), 'utf8'));
const SIM = JSON.parse(fs.readFileSync(path.join(app, 'data', 'network', 'sim.json'), 'utf8'));
const isoNow = () => { const d = new Date(); const p = (n) => String(n).padStart(2, '0'); return d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate()) + 'T' + p(d.getHours()) + ':' + p(d.getMinutes()) + ':' + p(d.getSeconds()); };
const r1 = (v) => Math.round(v * 10) / 10;
const de = (v, d = 0) => Number(v).toFixed(d).replace('.', ',');

export function createNet(host) {
  const S = { dns: {}, mtu: {}, qos: {}, hosts: null, autotuning: SIM.tcp.autoTuning, history: [], seq: 0 };
  const reset = () => { Object.assign(S, { dns: {}, mtu: {}, qos: {}, hosts: null, autotuning: SIM.tcp.autoTuning, history: [], seq: 0 }); };
  const adapters = () => SIM.adapters.map(a => {
    const st = S.dns[a.guid]; const dnsStatic = st ? st.slice() : [];
    return { guid: a.guid, name: a.name, description: a.description, kind: a.kind, status: a.status, virtual: a.virtual, ipv4: a.ipv4, gateway: a.gateway, dns: dnsStatic.length ? dnsStatic : a.dns.slice(), dnsStatic, mtu: S.mtu[a.guid] || a.mtu, linkMbit: a.linkMbit, mac: a.mac, driver: Object.assign({}, a.driver), powerSaving: a.powerSaving };
  });
  const hostsText = () => (S.hosts === null ? SIM.hosts : S.hosts);
  const statusOf = (id) => host.W().state.statuses[id] || 'unknown';
  const tw = (id) => host.W().byId.get(id);

  function stateDto() {
    const ad = adapters(); const dns = [];
    for (const a of ad) if (a.status === 'up' && !a.virtual) for (const x of a.dns) if (!dns.includes(x)) dns.push(x);
    return { simulate: true, windows: false, admin: false, adapters: ad, tcp: { autoTuning: S.autotuning }, dns: { current: dns },
      qos: { policies: Object.keys(S.qos).sort().map(n => ({ name: n, exe: S.qos[n].exe, dscp: S.qos[n].dscp })), prefix: DATA.qos.prefix, values: DATA.qos.values, caveat: DATA.qos.caveat },
      hosts: { customLines: hostsText().split(/\r?\n/).filter(l => l.trim() && !l.trim().startsWith('#')).length, error: null },
      mtu: { note: DATA.mtu.note, min: DATA.mtu.min, max: DATA.mtu.max }, cannot: DATA.cannot, resetItems: DATA.resetItems, tcpTweaks: DATA.tcpTweaks, history: S.history.length };
  }

  // ---- the guided test (same logic as Get-VxNetSummary / Findings / Verdict / Plan)
  function resolvers() {
    const sims = { cloudflare: 10.5, google: 15.8, quad9: 18.6, adguard: 26.4 };
    const appliedId = DATA ? Object.keys(sims).find(id => statusOf('network.dns-' + id) === 'applied') : null;
    const rows = [['cloudflare', 'Cloudflare', '1.1.1.1', 17.8], ['google', 'Google', '8.8.8.8', 25.8], ['quad9', 'Quad9', '9.9.9.9', 30.1], ['adguard', 'AdGuard', '94.140.14.14', 41]].map(([id, label, ip, med]) => ({ id, label, ip, ip2: null, tweak: 'network.dns-' + id, current: id === appliedId, medianMs: med, coldMs: r1(med * 1.9), queries: 32, misses: 0, unreachable: false, fastest: false }));
    if (!appliedId) rows.push({ id: 'current', label: 'Dein aktueller DNS', ip: '192.168.178.1', tweak: null, current: true, medianMs: 30.5, coldMs: 58, queries: 32, misses: 1, unreachable: false, fastest: false });
    const ok = rows.slice().sort((a, b) => a.medianMs - b.medianMs); ok[0].fastest = true;
    return { rows: rows.sort((a, b) => a.medianMs - b.medianMs), fastest: ok[0].id };
  }
  function build(p, label, beforeId) {
    const st = (avg, loss, jit) => ({ sent: 10, received: 10 - loss, lossPct: loss * 10, avgMs: avg, minMs: avg - 1, maxMs: avg + 5, medianMs: avg, jitterMs: jit });
    const targets = [['cloudflare', 'Cloudflare', '1.1.1.1', 9.4], ['google', 'Google', '8.8.8.8', 12.9], ['quad9', 'Quad9', '9.9.9.9', 13.1]].map(([id, l, host_, avg]) => ({ id, label: l, host: host_, port: 0, method: 'icmp', stats: st(avg, 0, 1.1), tone: 'good', verdict: 'Stabil: niedriger Ping, kaum Schwankung, kein Paketverlust.', server: null }));
    if (p.server) targets.push({ id: 'custom', label: p.server, host: p.server.split(':')[0], port: 30120, method: 'tcp', stats: st(31.7, 0, 2.2), tone: 'good', verdict: 'Stabil.', server: { name: 'Beispiel-RP | Testmodus', players: 187, maxPlayers: 2048 } });
    const ping = (m) => ({ sent: 20, received: 20, lossPct: 0, avgMs: m, minMs: m - 2, maxMs: m + 8, medianMs: m, jitterMs: 2 });
    const bloat = { simulated: true, grade: 'B', text: 'Gut: Lädt jemand etwas herunter, merkst du es im Spiel leicht.', addedMs: 37, idle: ping(12), download: { ping: ping(49), addedMs: 37, mbit: 247.3 }, upload: { ping: ping(21), addedMs: 9, mbit: 48.1 }, usedMB: 0, source: 'speed.cloudflare.com' };
    const rs = resolvers();
    const dns = { simulated: true, domains: 16, resolvers: rs.rows, fastest: rs.fastest, gainMs: null, current: [] };
    const res = { id: isoNow().replace(/[-:T]/g, '').replace(/^(\d{8})(\d{6})$/, '$1-$2') + '-' + (100 + (++S.seq)), at: isoNow(), label, simulated: true, ping: { targets, count: 10 }, bloat, dns, ipv6: { available: false, v4Ms: null, v6Ms: null },
      system: { autoTuning: S.autotuning, adapters: adapters().map(a => ({ guid: a.guid, name: a.name, kind: a.kind, status: a.status, virtual: a.virtual })) } };
    const pub = targets.filter(t => t.id !== 'custom');
    const cur = rs.rows.find(r => r.current);
    res.summary = { pingMs: r1(pub.reduce((a, t) => a + t.stats.avgMs, 0) / pub.length), jitterMs: 1.1, lossPct: 0, grade: 'B', addedMs: 37, dnsMs: cur.medianMs, dnsLabel: cur.label, servers: pub.length };
    res.verdict = Object.assign({ key: 'good' }, DATA.verdicts.good);
    const f = [];
    f.push({ id: 'bloat-minor', tone: 'info', text: DATA.findings.bloatMinor.replace('{n}', '37').replace('{g}', 'B') });
    const fast = rs.rows.find(r => r.fastest && !r.current);
    let gain = null;
    if (fast && cur && cur.medianMs - fast.medianMs >= DATA.thresholds.dnsMinGainMs && (cur.medianMs - fast.medianMs) / cur.medianMs >= DATA.thresholds.dnsMinGainFactor) gain = fast;
    if (gain) f.push({ id: 'dns', tone: 'info', text: DATA.findings.dns.replace('{cur}', de(cur.medianMs)).replace('{best}', gain.label).replace('{fast}', de(gain.medianMs)) });
    else f.push({ id: 'dns-ok', tone: 'good', text: DATA.findings.dnsOk.replace('{cur}', de(cur.medianMs)) });
    if (S.autotuning !== 'normal') f.push({ id: 'autotuning', tone: 'info', text: DATA.findings.autotuning.replace('{level}', S.autotuning) });
    res.findings = f;
    // plan
    const items = []; const skipped = []; const seen = new Set();
    const add = (id, reason, optional, revert) => {
      if (seen.has(id)) return; seen.add(id); const t = tw(id); if (!t) return;
      const s = statusOf(id);
      if (s === 'na') { skipped.push({ id, name: t.name, why: 'Passt nicht zu diesem PC.' }); return; }
      if (s === 'applied') { skipped.push({ id, name: t.name, why: 'Ist schon eingestellt.' }); return; }
      items.push({ id, kind: 'tweak', tweak: id, label: t.name, reason, optional: !!optional, risk: t.risk, warning: t.warning || '', needs: t.needs, revert: revert || [] });
    };
    if (gain) add(gain.tweak, 'Der Test zeigt ' + de(gain.medianMs) + ' ms statt ' + de(cur.medianMs) + ' ms beim Nachschlagen von Adressen. Das macht Seiten und Server-Listen schneller, nicht den Ping im Spiel.', false, resolvers().rows.filter(r => r.tweak && r.tweak !== gain.tweak && statusOf(r.tweak) === 'applied').map(r => r.tweak));
    for (const x of DATA.plan.always) add(x.tweak, x.reason, false);
    for (const x of DATA.plan.ethernet) add(x.tweak, x.reason, false);
    if (S.autotuning !== 'normal') items.push({ id: 'autotuning', kind: 'autotuning', tweak: null, label: 'TCP-Empfangspuffer auf „normal“', reason: 'Windows begrenzt den Empfangspuffer (steht auf „' + S.autotuning + '“). „Normal“ ist der Windows-Standard und lässt Downloads wieder voll laufen.', optional: false, risk: 'safe', warning: '', needs: 'none', revert: [] });
    items.push({ id: 'flushdns', kind: 'flushdns', tweak: null, label: 'DNS-Zwischenspeicher leeren', reason: 'Windows vergisst gemerkte Adressen und fragt frisch nach. Einmalig, nichts bleibt zurück.', optional: false, risk: 'safe', warning: '', needs: 'none', revert: [] });
    res.plan = { items, skipped };
    if (beforeId) {
      const b = S.history.find(x => x.id === beforeId);
      if (b) res.compare = compare(b.summary, res.summary);
    }
    return res;
  }
  function compare(b, a) {
    const nz = DATA.thresholds.noise; const rows = [];
    const cmp = (key, label, unit, vb, va, ms, factor) => { if (vb === null || va === null) return; const d = va - vb; const tol = Math.max(ms, factor ? factor * Math.abs(vb) : 0); const v = d <= -tol ? 'better' : d >= tol ? 'worse' : 'same'; rows.push({ key, label, unit, before: vb, after: va, delta: r1(d), verdict: v }); };
    cmp('ping', 'Ping', 'ms', b.pingMs, a.pingMs, nz.pingMs, nz.pingFactor); cmp('jitter', 'Schwankung', 'ms', b.jitterMs, a.jitterMs, nz.jitterMs); cmp('loss', 'Paketverlust', '%', b.lossPct, a.lossPct, nz.lossPct);
    cmp('bloat', 'Verzögerung unter Last', 'ms', b.addedMs, a.addedMs, nz.bloatMs); cmp('dns', 'DNS-Abfrage', 'ms', b.dnsMs, a.dnsMs, nz.dnsMs, nz.pingFactor);
    const better = rows.filter(r => r.verdict === 'better'); const worse = rows.filter(r => r.verdict === 'worse'); const same = rows.filter(r => r.verdict === 'same');
    let headline;
    if (!better.length && !worse.length) headline = 'Unterschied innerhalb der Messschwankung – gemessen hat sich nichts spürbar verändert.';
    else if (worse.length && !better.length) headline = 'Etwas schlechter gemessen. Das kann auch Schwankung sein – miss in ein paar Minuten noch einmal.';
    else { headline = 'Messbar besser: ' + better.map(r => r.label).join(', ') + '.'; if (worse.length) headline += ' Etwas schlechter: ' + worse.map(r => r.label).join(', ') + ' – das kann Schwankung sein.'; }
    const note = same.length && (better.length || worse.length) ? same.map(r => r.label).join(', ') + ': Unterschied innerhalb der Messschwankung.' : '';
    return { rows, headline, note, better: better.length, worse: worse.length, same: same.length };
  }

  const jobs = {
    async 'net-test'(p, ctx) {
      for (const [x, t] of [[0.2, 'Ping zu drei Zielen …'], [0.5, 'Bufferbloat-Test (Testmodus) …'], [0.85, 'DNS-Abfragen …']]) { ctx.step(t, x); await ctx.tick(1); }
      const res = build(p, String(p.label || 'Netzwerk-Test'), p.beforeId);
      S.history.unshift({ id: res.id, at: res.at, label: res.label, simulated: true, verdict: { key: res.verdict.key, tone: res.verdict.tone, title: res.verdict.title }, summary: res.summary, server: p.server || '' });
      S.history = S.history.slice(0, 20);
      ctx.log('ok', 'Netzwerk-Test: ' + res.verdict.title);
      return res;
    },
    async 'net-apply'(p, ctx) {
      const W = host.W(); const entries = []; const results = []; const changes = [];
      let backupId = null;
      const ids = (p.tweaks || []); const rev = (p.revertTweaks || []);
      if (rev.length) { const r = await host.applyRevert({ ids: rev, label: p.label }, ctx, 'revert'); entries.push(...W.backups.find(b => b.id === r.backupId).entries); W.backups = W.backups.filter(b => b.id !== r.backupId); }
      if (ids.length) {
        const r = await host.applyRevert({ ids, label: p.label || 'Netzwerk optimieren' }, ctx, 'apply');
        backupId = r.backupId; results.push(...r.results); for (const x of r.results) if (x.ok) changes.push((tw(x.id) || { name: x.id }).name);
        if (rev.length) W.backups.find(b => b.id === backupId).entries.unshift(...entries);
      }
      const extra = [];
      if (p.autotuning && S.autotuning !== 'normal') { extra.push({ op: 'netcfg', kind: 'autotuning', before: S.autotuning, after: 'normal' }); S.autotuning = 'normal'; changes.push('TCP-Empfangspuffer auf „normal“'); results.push({ id: 'autotuning', ok: true, status: 'applied', error: null }); }
      if (p.dns) {
        const guids = (p.dns.adapters && p.dns.adapters.length && !p.dns.adapters.includes('all')) ? p.dns.adapters : adapters().filter(a => a.status === 'up' && !a.virtual).map(a => a.guid);
        for (const g of guids) { const a = adapters().find(x => x.guid === g); if (!a) { results.push({ id: 'dns:' + g, ok: false, status: null, error: 'Der Netzwerkadapter wurde nicht gefunden.' }); continue; } extra.push({ op: 'netcfg', kind: 'dns', adapter: { guid: g, name: a.name }, before: { servers: a.dnsStatic.slice() }, after: { servers: p.dns.servers } }); S.dns[g] = p.dns.servers.slice(); changes.push('DNS von ' + a.name); results.push({ id: 'dns:' + g, ok: true, status: 'applied', error: null }); }
      }
      if (p.mtu) {
        const a = adapters().find(x => x.guid === p.mtu.guid);
        if (!a || p.mtu.mtu < DATA.mtu.min || p.mtu.mtu > DATA.mtu.max) results.push({ id: 'mtu', ok: false, status: null, error: a ? 'Die MTU muss zwischen ' + DATA.mtu.min + ' und ' + DATA.mtu.max + ' liegen.' : 'Der Netzwerkadapter wurde nicht gefunden.' });
        else { extra.push({ op: 'netcfg', kind: 'mtu', adapter: { guid: a.guid, name: a.name }, before: a.mtu, after: p.mtu.mtu }); S.mtu[a.guid] = p.mtu.mtu; changes.push('MTU auf ' + p.mtu.mtu); results.push({ id: 'mtu', ok: true, status: 'applied', error: null }); }
      }
      if (p.qos) {
        if (!/^[A-Za-z0-9_. -]{1,64}\.exe$/.test(p.qos.exe || '')) results.push({ id: 'qos', ok: false, status: null, error: 'Der Programmname muss auf .exe enden (z. B. GTA5.exe).' });
        else { const name = 'VELOX-' + p.qos.exe.replace(/\.exe$/i, '').replace(/[^A-Za-z0-9._-]/g, '-'); extra.push({ op: 'netcfg', kind: 'qos', name, before: { exists: false, exe: null, dscp: null }, after: { exists: true, exe: p.qos.exe, dscp: p.qos.dscp } }); S.qos[name] = { exe: p.qos.exe, dscp: p.qos.dscp }; changes.push('Prioritäts-Regel für ' + p.qos.exe); results.push({ id: 'qos', ok: true, status: 'applied', error: null }); }
      }
      if (p.qosRemove) { const q = S.qos[p.qosRemove]; if (q) { extra.push({ op: 'netcfg', kind: 'qos', name: p.qosRemove, before: { exists: true, exe: q.exe, dscp: q.dscp }, after: { exists: false, exe: null, dscp: null } }); delete S.qos[p.qosRemove]; changes.push('Prioritäts-Regel ' + p.qosRemove + ' entfernt'); } results.push({ id: 'qos-remove', ok: true, status: 'default', error: null }); }
      if (p.flushDns) changes.push('DNS-Zwischenspeicher geleert');
      if (extra.length) {
        if (backupId) W.backups.find(b => b.id === backupId).entries.push(...extra);
        else backupId = host.saveBackup('apply', p.label || 'Netzwerk', extra);
      }
      ctx.step('Fertig', 1);
      return { results, changes, backupId, needs: W.state.needs, failed: results.filter(r => !r.ok).length };
    },
    async 'net-mtu'(p, ctx) {
      for (const x of [0.2, 0.5, 0.8]) { ctx.step('MTU-Test (Testmodus) …', x); await ctx.tick(0.6); }
      const main = adapters().find(a => a.status === 'up' && !a.virtual && a.gateway); const mtu = SIM.mtu.payload + 28;
      const lower = mtu < main.mtu;
      return { simulated: true, target: '1.1.1.1', payload: SIM.mtu.payload, mtu, adapterMtu: main.mtu, adapterGuid: main.guid, adapterName: main.name, recommendation: lower ? 'lower' : 'keep',
        text: lower ? 'Dein Weg nimmt nur Pakete bis ' + mtu + ' Byte, der Adapter steht auf ' + main.mtu + '. Zu große Pakete werden zerstückelt oder gehen verloren – das kann Aussetzer verursachen. Du kannst die MTU auf ' + mtu + ' stellen.' : 'Dein Weg nimmt volle Pakete (' + mtu + ' Byte). Hier gibt es nichts zu ändern.', at: isoNow() };
    },
    async 'net-reset'(p, ctx) {
      if (!p.confirmed) throw new Error('Das Zurücksetzen muss ausdrücklich bestätigt werden.');
      const known = DATA.resetItems.map(i => i.id); for (const i of p.items || []) if (!known.includes(i)) throw new Error("Unbekannter Punkt '" + i + "'.");
      if (!(p.items || []).length) throw new Error('Bitte mindestens einen Punkt wählen.');
      const entries = []; const done = []; let needsReboot = false;
      for (const i of p.items) {
        ctx.step('Setze zurück: ' + i, 0.5); await ctx.tick(0.5);
        if (i === 'dns') done.push('DNS-Zwischenspeicher geleert');
        if (i === 'winsock') { entries.push({ op: 'cmd', id: 'winsock-reset', restorable: false }); needsReboot = true; done.push('Winsock zurückgesetzt'); }
        if (i === 'ip') { entries.push({ op: 'cmd', id: 'ip-reset', restorable: false }); needsReboot = true; done.push('TCP/IP zurückgesetzt'); }
        if (i === 'hosts') { entries.push({ op: 'netcfg', kind: 'hosts', before: hostsText(), after: DATA.hostsDefault }); S.hosts = DATA.hostsDefault; done.push('hosts-Datei auf Windows-Standard (alte Datei über „Rückgängig“ zurückholbar)'); }
      }
      const backupId = entries.length ? host.saveBackup('apply', 'Netzwerk zurücksetzen', entries) : null;
      return { done, errors: [], needsReboot, backupId };
    }
  };

  function restore(e) {
    if (e.kind === 'dns') { if (e.before.servers.length) S.dns[e.adapter.guid] = e.before.servers.slice(); else delete S.dns[e.adapter.guid]; }
    else if (e.kind === 'mtu') { S.mtu[e.adapter.guid] = e.before; }
    else if (e.kind === 'autotuning') S.autotuning = e.before;
    else if (e.kind === 'qos') { if (e.before.exists) S.qos[e.name] = { exe: e.before.exe, dscp: e.before.dscp }; else delete S.qos[e.name]; }
    else if (e.kind === 'hosts') S.hosts = e.before;
  }

  function route(req, p, url, body, send, res) {
    const m = req.method;
    if (m === 'GET' && p === '/api/net/state') { send(res, 200, stateDto()); return true; }
    if (m === 'GET' && p === '/api/net/probe') {
      const t = url.searchParams.get('target') || '';
      if (!t.trim() || /\s/.test(t.trim())) { send(res, 400, { error: 'Bitte eine Server-Adresse eingeben (z. B. 123.45.67.89:30120).' }); return true; }
      const ms = 14 + 3 * Math.sin(Date.now() / 3000) + Math.random() * 2;
      send(res, 200, { ok: Math.random() > 0.03, ms: r1(ms), method: /:\d+$/.test(t) ? 'tcp' : 'icmp', host: t.split(':')[0], port: 0, simulated: true }); return true;
    }
    if (m === 'GET' && p === '/api/net/history') { send(res, 200, { items: S.history }); return true; }
    if (m === 'DELETE' && p === '/api/net/history') { S.history = []; send(res, 200, { ok: true }); return true; }
    return false;
  }
  return { jobs, route, reset, restore };
}
