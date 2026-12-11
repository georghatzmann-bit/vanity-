// Netzwerk (VELOX 3): the Netzwerk-Optimierer.
// Einfach: one big "Netzwerk testen" (ping/jitter/loss to three targets, bufferbloat, DNS speed) -> a plain verdict ->
// ONE "Netzwerk optimieren" (only safe, journalled changes picked from the findings, previewed, then re-tested with an honest
// before/after). Profi: per adapter, DNS (own list, benchmark, per adapter), TCP/IP switches, MTU path test, live latency,
// DSCP policy for a game, Verlauf of the tests, and the explicit opt-in "Netzwerk zurücksetzen".
// Backend: core/Network.ps1 (jobs net-test, net-apply, net-mtu, net-reset; GET /api/net/state | probe | history).
import { icon } from '../icons.js';
import { h, clear, button, badge, emptyState, toast, append, plural, confirmDialog, dialog, checkbox, fmtNumber, spinner, stagger, parseDate, riskBadge } from '../ui.js';
import { request } from '../api.js';
import { loadGames } from '../gamekit.js';

const nf = (n, d = 0) => (n === null || n === undefined || isNaN(n) ? '–' : fmtNumber(Number(n), d));
const TONE_ICON = { good: 'checkCircle', warn: 'alert', bad: 'alert', info: 'info' };
const GRADE_TONE = { 'A+': 'good', A: 'good', B: 'good', C: 'warn', D: 'bad', F: 'bad' };
const IPV4 = /^(25[0-5]|2[0-4]\d|1?\d?\d)(\.(25[0-5]|2[0-4]\d|1?\d?\d)){3}$/;
const IPV6 = /^[0-9a-fA-F:]+$/;
const isIp = (s) => IPV4.test(s) || (s.includes(':') && IPV6.test(s));

export const netApi = {
  state: () => request('GET', '/api/net/state'),
  history: () => request('GET', '/api/net/history'),
  clearHistory: () => request('DELETE', '/api/net/history'),
  probe: (target, mode) => request('GET', '/api/net/probe?target=' + encodeURIComponent(target) + (mode ? '&mode=' + mode : ''), undefined, { timeout: 4000, quietNetwork: true })
};

function whenOf(iso) {
  const d = parseDate(iso);
  if (!d) return '';
  const t = new Date(); const same = (a, b) => a.toDateString() === b.toDateString();
  const y = new Date(); y.setDate(t.getDate() - 1);
  const hm = d.toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit' });
  return same(d, t) ? 'heute, ' + hm : same(d, y) ? 'gestern, ' + hm : d.toLocaleDateString('de-DE') + ', ' + hm;
}

/** "Dein Netz ist gut." + four numbers. Shared by Einfach and Profi. */
function verdictCard(res) {
  const v = res.verdict; const s = res.summary;
  const tile = (key, label, value, unit, tone, sub) => h('div', { class: 'nw-tile', 'data-tile': key, 'data-tone': tone || '' },
    h('span', { class: 'nw-tile-l', text: label }), h('span', { class: 'nw-tile-v' }, h('b', { class: 'mono', text: value }), unit ? h('small', { text: unit }) : null), sub ? h('span', { class: 'nw-tile-s', text: sub }) : null);
  const jt = s.jitterMs === null ? null : s.jitterMs >= 10 ? 'warn' : 'good';
  const lt = s.lossPct === null ? null : s.lossPct >= 2 ? 'bad' : s.lossPct > 0 ? 'warn' : 'good';
  return h('section', { class: 'card nw-verdict', 'data-testid': 'net-verdict', 'data-tone': v.tone, 'data-key': v.key },
    h('div', { class: 'nw-verdict-head' },
      h('span', { class: 'nw-verdict-ic', 'data-tone': v.tone }, icon(TONE_ICON[v.tone] || 'info', 22)),
      h('div', { class: 'nw-verdict-t' }, h('h2', { class: 'nw-verdict-title', text: v.title }), h('p', { text: v.text }))),
    h('div', { class: 'nw-tiles' },
      tile('ping', 'Ping', nf(s.pingMs, 0), 'ms', s.pingMs === null ? null : s.pingMs >= 80 ? 'warn' : 'good', 'Ø zu ' + plural(s.servers, 'Ziel', 'Zielen')),
      tile('jitter', 'Schwankung', nf(s.jitterMs, 1), 'ms', jt, 'Jitter'),
      tile('loss', 'Paketverlust', nf(s.lossPct, 1), '%', lt, null),
      tile('bloat', 'Unter Last', res.bloat.grade, '', GRADE_TONE[res.bloat.grade], '+' + nf(s.addedMs, 0) + ' ms'),
      tile('dns', 'DNS', nf(s.dnsMs, 0), 'ms', null, s.dnsLabel || 'deine Abfragen')));
}

function findingsList(res) {
  const fs = (res.findings || []).filter(f => f.id !== 'dns-ok' || true);
  if (!fs.length) return null;
  return h('ul', { class: 'nw-findings', 'data-testid': 'net-findings' }, fs.map(f => h('li', { 'data-id': f.id, 'data-tone': f.tone }, icon(TONE_ICON[f.tone] || 'info', 16), h('span', { text: f.text }))));
}

/** The honest before/after. */
function compareCard(cmp, { onUndo, undone } = {}) {
  const chip = (v) => ({ better: ['besser', 'good'], worse: ['schlechter', 'warn'], same: ['gleich', 'muted'] })[v] || ['', 'muted'];
  const fmtv = (r, v) => (r.key === 'loss' || r.key === 'jitter' ? nf(v, 1) : nf(v, 0)) + ' ' + r.unit;
  return h('section', { class: 'card nw-compare', 'data-testid': 'net-compare' },
    h('div', { class: 'nw-compare-head' }, h('h3', { text: 'Vorher und nachher' }), h('p', { class: 'nw-compare-line', 'data-testid': 'net-compare-headline', text: cmp.headline })),
    h('div', { class: 'nw-cmp-rows', role: 'table', 'aria-label': 'Vorher und nachher' }, cmp.rows.map(r => {
      const [word, tone] = chip(r.verdict);
      return h('div', { class: 'nw-cmp-row', role: 'row', 'data-key': r.key, 'data-verdict': r.verdict },
        h('span', { class: 'nw-cmp-l', role: 'rowheader', text: r.label }),
        h('span', { class: 'nw-cmp-v mono', role: 'cell' }, h('span', { text: fmtv(r, r.before) }), icon('arrowRight', 13), h('b', { text: fmtv(r, r.after) })),
        h('span', { class: 'nw-chip', 'data-tone': tone, role: 'cell', text: r.verdict === 'same' ? 'gleich (Messschwankung)' : word }));
    })),
    cmp.note ? h('p', { class: 'nw-compare-note', 'data-testid': 'net-compare-note', text: cmp.note }) : null,
    h('p', { class: 'nw-fine', text: 'Messwerte schwanken von Minute zu Minute. VELOX nennt einen Unterschied nur dann „besser“, wenn er klar über dieser Schwankung liegt.' }),
    onUndo ? h('div', { class: 'nw-compare-actions' }, undone ? h('span', { class: 'muted', text: 'Zurückgenommen.' }) : button({ label: 'Alles rückgängig', icon: 'undo', variant: 'secondary', attrs: { 'data-testid': 'net-undo' }, onClick: onUndo })) : null);
}

export default {
  id: 'network', title: 'Netzwerk', icon: 'wifi', desc: 'Eine stabile Verbindung fürs Spielen', keywords: 'netzwerk internet ping dns lag verbindung wlan router mtu jitter bufferbloat qos latenz adapter tcp',
  mount(el, ctx, navOpts) {
    const einfach = ctx.isSimple();
    const C = ctx.cache.net || (ctx.cache.net = { state: null, last: null, before: null, applied: null });
    let serverText = '';
    const cleanups = [];
    el.classList.add('nw');

    async function loadState(force) {
      if (C.state && !force) return C.state;
      try { C.state = await netApi.state(); } catch (e) { if (e.status !== 0) toast({ type: 'error', title: 'Netzwerk nicht lesbar', text: e.message }); }
      return C.state;
    }
    const tweakName = (id) => (ctx.byId.get(id) || { name: id }).name;

    // ============================================================ the test (shared)
    async function runTest({ label, beforeId } = {}) {
      const job = await ctx.runJob('net-test', { server: serverText.trim(), label: label || 'Netzwerk-Test', beforeId: beforeId || '' }, { title: label ? 'Netzwerk wird noch einmal getestet' : 'Netzwerk wird getestet', quiet: true, keepOpen: false });
      if (!job || job.status !== 'done' || !job.result) return null;
      return job.result;
    }

    // ---- optimise: preview -> apply -> re-test
    function planPreview(plan) {
      return new Promise((resolve) => {
        const picks = new Map();
        const list = h('ul', { class: 'nw-plan', 'data-testid': 'net-plan' });
        for (const it of plan.items) {
          if (it.kind === 'flushdns') continue;
          const on = !it.optional;
          picks.set(it.id, on);
          const cb = checkbox({ checked: on, label: it.label, desc: it.reason + (it.warning ? ' Achtung: ' + it.warning : ''), onChange: (v) => picks.set(it.id, v), cls: 'nw-plan-cb' });
          cb.dataset.id = it.id;
          list.appendChild(h('li', { class: 'nw-plan-item', 'data-id': it.id, 'data-risk': it.risk }, cb,
            h('span', { class: 'nw-plan-meta' }, it.risk === 'moderate' ? riskBadge('moderate') : null, it.needs === 'reboot' ? badge('Neustart nötig', 'neutral', 'restart') : null, it.optional ? badge('optional', 'neutral') : null)));
        }
        const flush = plan.items.find(i => i.kind === 'flushdns');
        const skipped = (plan.skipped || []);
        let entry;
        const go = button({ label: 'Optimieren', icon: 'bolt', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'net-confirm' }, onClick: () => entry.close({ picks: Object.fromEntries(picks), flush: !!flush }) });
        const cancel = button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-testid': 'net-cancel' }, onClick: () => entry.close(null) });
        const nBox = h('strong', { class: 'mono', 'data-testid': 'net-plan-count', text: String(plan.items.filter(i => i.kind !== 'flushdns' && !i.optional).length) });
        const body = h('div', { class: 'nw-pv', 'data-testid': 'net-preview' },
          h('div', { class: 'nw-pv-big' }, nBox, h('span', { text: 'Anpassungen aus deinem Test' })),
          list,
          flush ? h('p', { class: 'nw-pv-note' }, icon('check', 14), h('span', { text: 'Dazu leert VELOX einmal den DNS-Zwischenspeicher.' })) : null,
          skipped.length ? h('p', { class: 'nw-pv-note muted' }, icon('info', 14), h('span', { text: plural(skipped.length, 'Anpassung ist', 'Anpassungen sind') + ' schon eingestellt oder passt nicht zu deinem PC.' })) : null,
          h('p', { class: 'nw-pv-note' }, icon('undo', 14), h('span', { text: 'Alles wird gesichert. Mit „Alles rückgängig“ ist es wieder wie vorher. Danach misst VELOX noch einmal.' })));
        entry = dialog({ title: 'Das macht VELOX bei dir', text: 'Noch ist nichts passiert. Du kannst einzelne Punkte abwählen.', icon: 'wifi', body, footer: [cancel, go], wide: true, label: 'Netzwerk optimieren' });
        entry.done.then((r) => resolve(r && typeof r === 'object' ? r : null));
      });
    }

    async function optimize(res, after) {
      if (ctx.busy) { toast({ type: 'warn', title: 'Bitte kurz warten', text: 'Gerade läuft noch etwas.' }); return; }
      const choice = await planPreview(res.plan);
      if (!choice) return;
      const items = res.plan.items.filter(i => i.kind === 'flushdns' || choice.picks[i.id]);
      const tweaks = items.filter(i => i.kind === 'tweak').map(i => i.tweak);
      const revertTweaks = [].concat(...items.filter(i => i.kind === 'tweak').map(i => i.revert || []));
      if (!items.length) return;
      const job = await ctx.runJob('net-apply', { label: 'Netzwerk optimieren', tweaks, revertTweaks, autotuning: items.some(i => i.kind === 'autotuning'), flushDns: items.some(i => i.kind === 'flushdns') }, { title: 'Dein Netzwerk wird eingestellt', quiet: true });
      if (!job || job.status !== 'done') return;
      const r = job.result || {};
      C.applied = { backupId: r.backupId, needs: r.needs || {}, changes: r.changes || [], failed: r.failed || 0 };
      ctx.cache.backups = null;
      const next = await runTest({ label: 'Nach der Optimierung', beforeId: res.id });
      if (next) { C.before = res; C.last = next; }
      after && after();
    }
    async function undo(after) {
      if (!C.applied || !C.applied.backupId) return;
      await ctx.undoBackups([C.applied.backupId]);
      C.applied = Object.assign({}, C.applied, { undone: true });
      after && after();
    }

    // ============================================================ EINFACH
    function mountEinfach() {
      const out = h('div', { class: 'nw-out' });
      const hero = h('section', { class: 'card nw-hero', 'data-testid': 'net-hero' });
      const metaLine = h('p', { class: 'nw-meta', 'data-testid': 'net-meta' });
      const serverBox = h('details', { class: 'nw-server' });
      const serverIn = h('input', { class: 'input mono', type: 'text', placeholder: 'z. B. 123.45.67.89:30120', 'aria-label': 'Dein Spieleserver (IP:Port)', spellcheck: 'false', autocomplete: 'off', value: serverText, 'data-testid': 'net-server' });
      serverIn.addEventListener('input', () => { serverText = serverIn.value; });
      append(serverBox, h('summary', {}, icon('chevronRight', 14), h('span', { text: 'Meinen Spieleserver mittesten (optional)' })),
        h('div', { class: 'nw-server-body' }, h('p', { class: 'muted', text: 'Trag die Adresse deines Servers ein (bei FiveM: IP:Port). VELOX misst dann auch dorthin – das ist die ehrlichste Zahl für dein Spiel.' }), serverIn));
      const go = button({ label: 'Netzwerk testen', icon: 'wifi', variant: 'primary', cls: 'btn-brand nw-go', attrs: { 'data-testid': 'net-test' }, onClick: () => test() });

      function paintHero() {
        clear(hero);
        append(hero,
          h('div', { class: 'nw-mark', 'aria-hidden': 'true' }, icon('wifi', 26)),
          h('h2', { class: 'nw-title', text: C.last ? 'Noch einmal testen?' : 'Wie gut ist deine Verbindung?' }),
          h('p', { class: 'nw-lead', text: 'VELOX misst Ping, Schwankung, Paketverlust, die Verzögerung unter Last und die Geschwindigkeit deines DNS – das dauert etwa eine Minute. Dabei wird kurz etwas geladen und hochgeladen.' }),
          go, metaLine, serverBox);
      }
      async function paintMeta() {
        try { const hh = await netApi.history(); const l = (hh.items || [])[0]; metaLine.textContent = l ? 'Letzter Test: ' + whenOf(l.at) + ' · ' + (l.verdict ? l.verdict.title : '') : 'Der Test ändert nichts an deinem PC.'; } catch { metaLine.textContent = 'Der Test ändert nichts an deinem PC.'; }
      }
      async function test() {
        if (go.disabled) return;
        go.disabled = true;
        const res = await runTest();
        go.disabled = false;
        if (!res) return;
        C.last = res; C.before = null; C.applied = null;
        paintOut(); paintHero(); paintMeta();
        out.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
      }
      function paintOut() {
        clear(out);
        const res = C.last;
        if (!res) return;
        const fl = findingsList(res);
        if (C.before && C.last && C.last.compare) {
          out.appendChild(compareCard(C.last.compare, { onUndo: C.applied && C.applied.backupId ? () => undo(() => { paintOut(); }) : null, undone: C.applied && C.applied.undone }));
          if (C.applied && C.applied.needs && C.applied.needs.reboot && !C.applied.undone) out.appendChild(h('p', { class: 'nw-reboot' }, icon('restart', 15), h('span', { text: 'Ein paar Anpassungen wirken erst nach einem Neustart.' })));
        }
        out.appendChild(verdictCard(res));
        if (fl) out.appendChild(h('section', { class: 'card nw-card' }, h('h3', { class: 'nw-h3', text: 'Was dein Test zeigt' }), fl));
        const actionable = (res.plan.items || []).filter(i => i.kind !== 'flushdns');
        const box = h('section', { class: 'card nw-act', 'data-testid': 'net-act' });
        if (C.before && !(C.applied && C.applied.undone)) {
          box.append(h('p', { class: 'nw-act-t', text: 'Optimiert.' }), h('p', { class: 'muted', text: 'Möchtest du noch etwas anderes versuchen? Unter „Erweitert“ gibt es mehr Einstellungen.' }), ctx.moreControlLink('network', 'Erweitert: alle Netzwerk-Einstellungen'));
        } else if (actionable.length) {
          box.append(
            h('p', { class: 'nw-act-t', text: plural(actionable.length, 'sichere Anpassung', 'sichere Anpassungen') + ' für dein Netz' }),
            h('p', { class: 'muted', text: 'VELOX zeigt dir vorher jede einzelne – und misst danach noch einmal.' }),
            button({ label: 'Netzwerk optimieren', icon: 'bolt', variant: 'primary', cls: 'btn-brand nw-go', attrs: { 'data-testid': 'net-optimize' }, onClick: () => optimize(res, () => { paintOut(); }) }));
        } else {
          box.append(h('p', { class: 'nw-act-t', text: 'Hier gibt es nichts zu optimieren.' }), h('p', { class: 'muted', text: 'Alles Sinnvolle ist schon eingestellt oder passt nicht zu deinem PC.' }));
        }
        out.appendChild(box);
        out.appendChild(h('p', { class: 'nw-fine' }, h('span', { text: 'Das kann VELOX nicht: den Weg zum Spieleserver wählen oder den Router einstellen. ' }), ctx.moreControlLink('network', 'Mehr dazu', { tab: 'game' })));
      }
      append(el, hero, out);
      paintHero(); paintOut(); paintMeta();
      stagger(el, ':scope > *');
    }

    // ============================================================ PROFI
    const TABS = [
      { id: 'test', label: 'Test', icon: 'gauge' }, { id: 'adapters', label: 'Adapter', icon: 'chip' }, { id: 'dns', label: 'DNS', icon: 'radar' },
      { id: 'tcp', label: 'TCP/IP', icon: 'sliders' }, { id: 'mtu', label: 'MTU', icon: 'scale' }, { id: 'game', label: 'Spiel', icon: 'gamepad' },
      { id: 'history', label: 'Verlauf', icon: 'history' }, { id: 'reset', label: 'Zurücksetzen', icon: 'undo' }
    ];
    function mountProfi() {
      let tab = 'test';
      try { const s = sessionStorage.getItem('velox.net.tab'); if (TABS.some(t => t.id === s)) tab = s; } catch { /* ignore */ }
      if (navOpts && TABS.some(t => t.id === navOpts.tab)) tab = navOpts.tab;
      const tabBar = h('div', { class: 'lab-tabs nw-tabs', role: 'tablist', 'aria-label': 'Bereiche des Netzwerks' });
      const btns = new Map();
      const panel = h('div', { class: 'nw-panel', role: 'tabpanel', 'data-testid': 'net-panel' });
      let panelCleanup = null;
      for (const t of TABS) {
        const b = h('button', { class: 'lab-tab', type: 'button', role: 'tab', 'aria-selected': String(t.id === tab), tabindex: t.id === tab ? '0' : '-1', 'data-tab': t.id, title: t.label, 'aria-label': t.label }, icon(t.icon, 17), h('span', { text: t.label }));
        b.addEventListener('click', () => select(t.id));
        b.addEventListener('keydown', (e) => {
          const i = TABS.findIndex(x => x.id === t.id); let n = null;
          if (e.key === 'ArrowRight') n = TABS[(i + 1) % TABS.length]; else if (e.key === 'ArrowLeft') n = TABS[(i + TABS.length - 1) % TABS.length];
          if (n) { e.preventDefault(); select(n.id); btns.get(n.id).focus(); }
        });
        btns.set(t.id, b); tabBar.appendChild(b);
      }
      append(el,
        h('section', { class: 'card nw-phead' }, h('div', {}, h('span', { class: 'eyebrow', text: 'Netzwerk' }), h('h2', { class: 'nw-ptitle', text: 'Alles für ein ruhiges Netz' }), h('p', { class: 'muted', text: 'Messen, Adapter und DNS einstellen, MTU prüfen, Latenz live ansehen – alles mit Rückgängig.' }))),
        tabBar, panel);
      function select(id) {
        tab = id;
        try { sessionStorage.setItem('velox.net.tab', id); } catch { /* ignore */ }
        for (const [k, b] of btns) { b.setAttribute('aria-selected', String(k === id)); b.tabIndex = k === id ? 0 : -1; }
        render();
      }
      async function render() {
        if (panelCleanup) { try { panelCleanup(); } catch { /* ignore */ } panelCleanup = null; }
        clear(panel);
        panel.classList.remove('lab-enter'); void panel.offsetWidth; panel.classList.add('lab-enter');
        const st = await loadState();
        if (!el.isConnected) return;
        const fn = { test: pTest, adapters: pAdapters, dns: pDns, tcp: pTcp, mtu: pMtu, game: pGame, history: pHistory, reset: pReset }[tab];
        panelCleanup = fn(panel, st) || null;
      }
      cleanups.push(() => { if (panelCleanup) { try { panelCleanup(); } catch { /* ignore */ } } });

      const card = (testid, title, desc, ...kids) => h('section', { class: 'card nw-card', 'data-testid': testid }, h('div', { class: 'nw-card-head' }, h('div', {}, h('h3', { class: 'nw-h3', text: title }), desc ? h('p', { class: 'muted', text: desc }) : null)), ...kids);

      // ---------------- Test
      function pTest(root) {
        const out = h('div', { class: 'nw-out' });
        const serverIn = h('input', { class: 'input mono', type: 'text', placeholder: 'Dein Server, z. B. 123.45.67.89:30120', 'aria-label': 'Eigener Server (IP:Port)', spellcheck: 'false', autocomplete: 'off', value: serverText, 'data-testid': 'net-server' });
        serverIn.addEventListener('input', () => { serverText = serverIn.value; });
        const go = button({ label: 'Netzwerk testen', icon: 'wifi', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'net-test' }, onClick: async () => {
          go.disabled = true; const r = await runTest(); go.disabled = false;
          if (r) { C.last = r; C.before = null; C.applied = null; paintOut(); }
        } });
        root.append(card('net-test-card', 'Netzwerk testen', 'Ping, Jitter und Verlust zu drei Zielen (und deinem Server), Bufferbloat und DNS-Geschwindigkeit. Der Test ändert nichts.', h('div', { class: 'nw-row' }, serverIn, go)), out);
        function paintOut() {
          clear(out);
          const res = C.last; if (!res) return;
          out.appendChild(verdictCard(res));
          const targets = res.ping.targets || [];
          out.appendChild(card('net-targets', 'Ping je Ziel', null, h('div', { class: 'nw-table', role: 'table', 'aria-label': 'Ping-Ergebnis' },
            h('div', { class: 'nw-trow is-head', role: 'row' }, ...['Ziel', 'Ø', 'Min / Max', 'Jitter', 'Verlust'].map(x => h('span', { role: 'columnheader', text: x }))),
            ...targets.map(t => h('div', { class: 'nw-trow', role: 'row', 'data-target': t.id }, h('span', { role: 'rowheader' }, h('b', { text: t.label }), t.method === 'tcp' ? badge('TCP', 'info') : null, t.server && t.server.name ? h('small', { class: 'muted', text: ' ' + t.server.name + ' · ' + t.server.players + ' Spieler' }) : null),
              h('span', { class: 'mono', role: 'cell', text: nf(t.stats.avgMs, 1) + ' ms' }), h('span', { class: 'mono', role: 'cell', text: nf(t.stats.minMs, 0) + ' / ' + nf(t.stats.maxMs, 0) }), h('span', { class: 'mono', role: 'cell', text: nf(t.stats.jitterMs, 1) + ' ms' }), h('span', { class: 'mono', role: 'cell', text: nf(t.stats.lossPct, 1) + ' %' }))))));
          const bl = res.bloat;
          out.appendChild(card('net-bloat', 'Bufferbloat: Note ' + bl.grade, bl.text, h('div', { class: 'nw-kv' },
            h('span', { text: 'Ruhe-Ping' }), h('b', { class: 'mono', text: nf(bl.idle.medianMs, 0) + ' ms' }),
            h('span', { text: 'Im Download' }), h('b', { class: 'mono', text: '+' + nf(bl.download.addedMs, 0) + ' ms bei ' + nf(bl.download.mbit, 0) + ' Mbit/s' }),
            h('span', { text: 'Im Upload' }), h('b', { class: 'mono', text: '+' + nf(bl.upload.addedMs, 0) + ' ms bei ' + nf(bl.upload.mbit, 0) + ' Mbit/s' }))));
          const fl = findingsList(res);
          if (fl) out.appendChild(card('net-find', 'Was der Test zeigt', null, fl));
          if (C.before && res.compare) out.appendChild(compareCard(res.compare, { onUndo: C.applied && C.applied.backupId ? () => undo(paintOut) : null, undone: C.applied && C.applied.undone }));
          const actionable = (res.plan.items || []).filter(i => i.kind !== 'flushdns');
          out.appendChild(card('net-opt', 'Empfehlung aus dem Test', actionable.length ? 'Sichere Änderungen, die zu den Messwerten passen – du wählst vorher jede einzeln.' : 'Hier gibt es nichts zu optimieren.',
            actionable.length ? button({ label: 'Netzwerk optimieren …', icon: 'bolt', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'net-optimize' }, onClick: () => optimize(res, paintOut) }) : null));
        }
        paintOut();
      }

      // ---------------- Adapter
      function pAdapters(root, st) {
        const list = h('div', { class: 'nw-adapters', 'data-testid': 'net-adapters' });
        const showVirtual = h('div', {}, checkbox({ checked: false, label: 'Virtuelle Adapter zeigen', desc: 'VPN, Hyper-V, WSL', onChange: (v) => { virt = v; paint(); } }));
        let virt = false;
        function paint() {
          clear(list);
          for (const a of (st.adapters || []).filter(x => virt || !x.virtual)) {
            const dnsText = (a.dnsStatic && a.dnsStatic.length ? 'fest: ' : 'automatisch: ') + (a.dns.length ? a.dns.join(', ') : '–');
            const row = (k, v) => h('div', { class: 'nw-kvr' }, h('span', { text: k }), h('b', { class: 'mono', text: v || '–' }));
            list.appendChild(h('article', { class: 'card nw-adapter', 'data-guid': a.guid, 'data-kind': a.kind, 'data-status': a.status },
              h('div', { class: 'nw-adapter-head' }, h('span', { class: 'nw-adapter-ic' }, icon(a.kind === 'wifi' ? 'wifi' : 'chip', 20)), h('div', { class: 'nw-adapter-t' }, h('strong', { text: a.name }), h('span', { class: 'muted', text: a.description })),
                h('span', { class: 'nw-chip', 'data-tone': a.status === 'up' ? 'good' : 'muted', text: a.status === 'up' ? 'verbunden' : 'getrennt' })),
              h('div', { class: 'nw-kvgrid' }, row('IPv4', a.ipv4), row('Gateway', a.gateway), row('DNS', dnsText), row('MTU', a.mtu ? String(a.mtu) : ''), row('Tempo', a.linkMbit ? nf(a.linkMbit) + ' Mbit/s' : ''), row('Treiber', [a.driver.provider, a.driver.version].filter(Boolean).join(' ')),
                row('Energiesparen', a.powerSaving === 'on' ? 'Windows darf die Karte ausschalten' : a.powerSaving === 'off' ? 'aus – Karte bleibt an' : a.powerSaving === 'unsupported' ? 'nicht möglich' : 'nicht lesbar')),
              a.status === 'up' && !a.virtual ? h('div', { class: 'nw-adapter-actions' },
                button({ label: 'DNS ändern', size: 'sm', variant: 'secondary', onClick: () => { C.dnsPick = a.guid; select('dns'); } }),
                button({ label: 'MTU prüfen', size: 'sm', variant: 'secondary', onClick: () => select('mtu') })) : null));
          }
          if (!list.firstChild) list.appendChild(emptyState({ icon: 'wifi', title: 'Kein Adapter gefunden', text: 'VELOX sieht keine Netzwerkkarte.' }));
        }
        paint();
        // The switch itself is a catalog tweak and lives once, on Optimieren > Anpassungen. Here: its state and the way there.
        const t = ctx.byId.get('network.nic-powersave-off');
        const pwState = h('span', { 'data-testid': 'net-power-state' });
        const paintPw = () => { pwState.textContent = t && ctx.isApplied(t.id) ? 'Ist abgeschaltet – die Karte bleibt an.' : 'Windows darf die Karte ausschalten. Der Schalter dagegen steht bei den Anpassungen.'; };
        paintPw();
        ctx.on('statuses', paintPw);
        const pw = t ? h('div', { class: 'owner-link', 'data-testid': 'net-power-link' },
          h('div', { class: 'owner-link-t' }, h('strong', { text: t.title || 'Energiesparen abschalten' }), pwState),
          button({ label: 'In „Anpassungen“ öffnen', variant: 'secondary', size: 'sm', iconRight: 'arrowRight', attrs: { 'data-testid': 'net-power-go' }, onClick: () => ctx.navigate('tweaks', { category: 'network', query: t.title || '' }) })) : h('p', { class: 'muted', text: 'Auf diesem PC nicht verfügbar.' });
        root.append(h('div', { class: 'nw-adapters-head' }, showVirtual), list, card('net-adapter-power', 'Energiesparen der Netzwerkkarte', 'Gilt für alle echten Netzwerkkarten. Du merkst es als Verbindungsabbrüche nach Standby.', pw));
      }

      // ---------------- DNS
      function pDns(root, st) {
        const adapters = (st.adapters || []).filter(a => a.status === 'up' && !a.virtual);
        const picked = new Set(C.dnsPick ? [C.dnsPick] : adapters.map(a => a.guid));
        const extraIn = h('input', { class: 'input mono', type: 'text', placeholder: 'Eigene DNS-Server, z. B. 9.9.9.9 149.112.112.112', 'aria-label': 'Eigene DNS-Server', spellcheck: 'false', autocomplete: 'off', value: C.dnsExtra || '', 'data-testid': 'net-dns-extra' });
        const out = h('div', { class: 'nw-out', 'data-testid': 'net-dns-out' });
        const bench = button({ label: 'DNS vergleichen', icon: 'radar', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'net-dns-bench' }, onClick: async () => {
          const extra = extraIn.value.split(/[\s,;]+/).filter(Boolean);
          const bad = extra.find(x => !isIp(x));
          if (bad) { toast({ type: 'warn', title: 'Das ist keine IP-Adresse', text: '„' + bad + '“ – DNS-Server werden als Zahlen angegeben, z. B. 9.9.9.9.' }); return; }
          C.dnsExtra = extraIn.value;
          const job = await ctx.runJob('lab-dns-bench', { extra: extra.slice(0, 6).map((ip, i) => ({ label: 'Eigener DNS ' + (i + 1), ip })) }, { title: 'DNS-Server werden verglichen', quiet: true });
          if (job && job.status === 'done') { C.dnsBench = job.result; paint(); }
        } });
        const chooser = h('div', { class: 'nw-adapter-pick', role: 'group', 'aria-label': 'Für welche Adapter?' }, adapters.map(a => { const c = checkbox({ checked: picked.has(a.guid), label: a.name, desc: a.description, onChange: (v) => { if (v) picked.add(a.guid); else picked.delete(a.guid); }, cls: 'nw-ad-cb' }); c.dataset.guid = a.guid; return c; }));
        async function setDns(servers, label, tweak) {
          if (ctx.busy) return;
          if (tweak) {
            const t = ctx.byId.get(tweak);
            if (!(await confirmDialog({ title: label + ' als DNS einstellen?', text: (t && t.warning ? t.warning + ' ' : '') + 'Mit „Rückgängig“ ist es wieder wie vorher.', icon: 'radar', confirmLabel: 'Einstellen' }))) return;
            const revertTweaks = (C.dnsBench ? C.dnsBench.resolvers : []).filter(r => r.tweak && r.tweak !== tweak && ctx.isApplied(r.tweak)).map(r => r.tweak);
            const job = await ctx.runJob('net-apply', { label: 'DNS: ' + label, tweaks: [tweak], revertTweaks, flushDns: true }, { title: 'DNS wird eingestellt', quiet: true });
            if (job && job.status === 'done') toast({ type: 'ok', title: 'DNS ist ' + label, text: 'Gesichert – mit „Rückgängig“ zurück.', action: job.result.backupId ? { label: 'Rückgängig', onClick: () => ctx.undoBackups([job.result.backupId]).then(() => { C.state = null; render(); }) } : null });
          } else {
            const guids = [...picked];
            if (!guids.length) { toast({ type: 'warn', title: 'Kein Adapter gewählt' }); return; }
            const job = await ctx.runJob('net-apply', { label: servers.length ? 'DNS: ' + servers.join(', ') : 'DNS wieder automatisch', dns: { servers, adapters: guids }, flushDns: true }, { title: 'DNS wird eingestellt', quiet: true });
            if (job && job.status === 'done') toast({ type: job.result.failed ? 'warn' : 'ok', title: servers.length ? 'DNS gesetzt: ' + servers.join(', ') : 'DNS ist wieder automatisch', text: job.result.failed ? 'Bei einem Adapter hat es nicht geklappt.' : 'Gesichert – mit „Rückgängig“ zurück.', action: job.result.backupId ? { label: 'Rückgängig', onClick: () => ctx.undoBackups([job.result.backupId]).then(() => { C.state = null; render(); }) } : null });
          }
          C.state = null; C.dnsPick = null; render();
        }
        function paint() {
          clear(out);
          const b = C.dnsBench; if (!b) return;
          out.appendChild(h('div', { class: 'nw-table', role: 'table', 'aria-label': 'DNS-Vergleich', 'data-testid': 'net-dns-table' },
            h('div', { class: 'nw-trow is-head dns', role: 'row' }, ...['DNS-Server', 'Median', 'Erste Abfrage', ''].map(x => h('span', { role: 'columnheader', text: x }))),
            ...b.resolvers.map(r => h('div', { class: 'nw-trow dns' + (r.fastest ? ' is-fast' : ''), role: 'row', 'data-id': r.id },
              h('span', { role: 'rowheader' }, h('b', { text: r.label }), h('small', { class: 'mono muted', text: ' ' + r.ip }), r.current ? badge('aktuell', 'info') : null, r.fastest ? badge('am schnellsten', 'ok') : null),
              h('span', { class: 'mono', role: 'cell', text: r.medianMs === null ? 'keine Antwort' : nf(r.medianMs, 1) + ' ms' }), h('span', { class: 'mono', role: 'cell', text: r.coldMs === null ? '–' : nf(r.coldMs, 1) + ' ms' }),
              h('span', { role: 'cell' }, r.current ? null : button({ label: 'Nehmen', size: 'sm', variant: 'secondary', attrs: { 'data-testid': 'net-dns-set', 'data-id': r.id }, onClick: () => setDns([r.ip].concat(r.ip2 ? [r.ip2] : []), r.label, r.tweak || null) }))))));
        }
        const cur = h('p', { class: 'muted', 'data-testid': 'net-dns-cur', text: 'Aktuell: ' + ((st.dns.current || []).join(', ') || '–') });
        root.append(
          card('net-dns-card', 'DNS vergleichen und einstellen', 'Der DNS übersetzt Namen wie „fivem.net“ in Adressen. Er macht Seiten und Server-Listen schneller – nicht den Ping im Spiel.', cur,
            h('div', { class: 'nw-row' }, extraIn, bench), out),
          card('net-dns-own', 'Eigene DNS-Server einstellen', 'Für die gewählten Adapter. „Automatisch“ nimmt wieder den DNS deines Routers.', chooser,
            h('div', { class: 'nw-row' },
              button({ label: 'Eigene Liste setzen', icon: 'check', variant: 'secondary', attrs: { 'data-testid': 'net-dns-own-set' }, onClick: () => {
                const list = extraIn.value.split(/[\s,;]+/).filter(Boolean);
                if (!list.length || list.length > 4 || list.some(x => !isIp(x))) { toast({ type: 'warn', title: 'Bitte ein bis vier IP-Adressen eintragen', text: 'Oben im Feld, getrennt durch Leerzeichen.' }); return; }
                setDns(list, list.join(', '), null);
              } }),
              button({ label: 'Wieder automatisch', icon: 'undo', variant: 'ghost', attrs: { 'data-testid': 'net-dns-auto' }, onClick: () => setDns([], 'automatisch', null) }))));
        paint();
      }

      // ---------------- TCP/IP
      function pTcp(root, st) {
        const tw = (st.tcpTweaks || []).map(id => ctx.byId.get(id)).filter(Boolean);
        const at = st.tcp.autoTuning;
        const atRow = h('div', { class: 'nw-at', 'data-testid': 'net-autotuning', 'data-level': at },
          h('div', {}, h('strong', { text: 'Empfangspuffer (Auto-Tuning)' }), h('p', { class: 'muted', text: 'Steht auf „' + at + '“. „normal“ ist der Windows-Standard; andere Stufen bremsen Downloads auf schnellen Leitungen. Die Anzeige liest Windows direkt aus.' })),
          at === 'normal' || at === 'unknown' ? h('span', { class: 'nw-chip', 'data-tone': 'good', text: at === 'normal' ? 'Standard' : 'nicht lesbar' }) : button({ label: 'Auf „normal“ stellen', size: 'sm', variant: 'secondary', attrs: { 'data-testid': 'net-at-fix' }, onClick: async () => {
            const job = await ctx.runJob('net-apply', { label: 'TCP-Empfangspuffer auf normal', autotuning: true }, { title: 'Wird eingestellt', quiet: true });
            if (job && job.status === 'done') { toast({ type: 'ok', title: 'Auf „normal“ gestellt', text: 'Gesichert – mit „Rückgängig“ zurück.', action: job.result.backupId ? { label: 'Rückgängig', onClick: () => ctx.undoBackups([job.result.backupId]).then(() => { C.state = null; render(); }) } : null }); C.state = null; render(); }
          } }));
        // The TCP/IP switches are catalog tweaks: they exist once, on Optimieren > Anpassungen (register: catalog homes).
        // Here: what is on, and the link to them. The auto-tuning level is not a catalog tweak and is fixed right here.
        const sum = h('span', { 'data-testid': 'net-tcp-count' });
        const paint = () => { const on = tw.filter(t => ctx.isApplied(t.id)).length; sum.textContent = on + ' von ' + tw.length + ' TCP/IP-Schaltern sind an (Nagle, Drosselung, ECN, RSS …). Jeder erklärt dort, was er tut und was er kostet.'; };
        paint();
        root.append(card('net-tcp-card', 'TCP/IP', 'Der Empfangspuffer wird hier geprüft. Die einzelnen TCP/IP-Schalter stehen bei allen anderen Anpassungen.', atRow,
          h('div', { class: 'owner-link', 'data-testid': 'net-tcp-link' },
            h('div', { class: 'owner-link-t' }, h('strong', { text: 'TCP/IP-Schalter' }), sum),
            button({ label: 'In „Anpassungen“ öffnen', variant: 'secondary', size: 'sm', iconRight: 'arrowRight', attrs: { 'data-testid': 'net-tcp-go' }, onClick: () => ctx.navigate('tweaks', { category: 'network' }) }))));
        ctx.on('statuses', paint);
        return null;
      }

      // ---------------- MTU
      function pMtu(root, st) {
        const out = h('div', { class: 'nw-out', 'data-testid': 'net-mtu-out' });
        const main = (st.adapters || []).find(a => a.status === 'up' && !a.virtual && a.gateway);
        const probe = button({ label: 'MTU prüfen', icon: 'scale', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'net-mtu-test' }, onClick: async () => {
          const job = await ctx.runJob('net-mtu', {}, { title: 'Der Weg wird gemessen', quiet: true });
          if (job && job.status === 'done') { C.mtu = job.result; paint(); }
        } });
        const manual = h('input', { class: 'input mono', type: 'number', min: String(st.mtu.min), max: String(st.mtu.max), value: main ? String(main.mtu) : '1500', 'aria-label': 'MTU von Hand', 'data-testid': 'net-mtu-manual' });
        async function setMtu(guid, mtu) {
          if (ctx.busy) return;
          const job = await ctx.runJob('net-apply', { label: 'MTU ' + mtu, mtu: { guid, mtu } }, { title: 'MTU wird eingestellt', quiet: true });
          if (job && job.status === 'done') {
            const fail = (job.result.results || []).find(x => !x.ok);
            toast({ type: fail ? 'error' : 'ok', title: fail ? 'MTU nicht gesetzt' : 'MTU ist ' + mtu, text: fail ? fail.error : 'Gesichert – mit „Rückgängig“ zurück.', action: !fail && job.result.backupId ? { label: 'Rückgängig', onClick: () => ctx.undoBackups([job.result.backupId]).then(() => { C.state = null; C.mtu = null; render(); }) } : null });
            C.state = null; C.mtu = null; render();
          }
        }
        function paint() {
          clear(out); const m = C.mtu; if (!m) return;
          out.appendChild(h('div', { class: 'nw-mtu', 'data-testid': 'net-mtu-result', 'data-rec': m.recommendation },
            h('div', { class: 'nw-mtu-n' }, h('b', { class: 'mono', text: String(m.mtu) }), h('span', { text: 'Byte passen ohne Zerstückelung durch' })),
            h('p', { text: m.text }),
            m.recommendation === 'lower' ? button({ label: 'Auf ' + m.mtu + ' stellen', icon: 'check', variant: 'secondary', attrs: { 'data-testid': 'net-mtu-apply' }, onClick: () => setMtu(m.adapterGuid, m.mtu) }) : null));
        }
        root.append(
          card('net-mtu-card', 'MTU-Pfadtest', st.mtu.note + ' VELOX schickt Pakete mit „nicht zerstückeln“ und findet die größte Größe, die ankommt.', main ? h('p', { class: 'muted', text: 'Adapter: ' + main.name + ' · aktuell ' + main.mtu }) : h('p', { class: 'muted', text: 'Kein verbundener Adapter.' }), probe, out),
          card('net-mtu-manual-card', 'MTU von Hand', 'Nur ändern, wenn du weißt, warum. Ein zu kleiner Wert bremst, ein falscher kann die Verbindung kappen – „Rückgängig“ holt ihn zurück.',
            h('div', { class: 'nw-row' }, manual, button({ label: 'Setzen', variant: 'secondary', disabled: !main, attrs: { 'data-testid': 'net-mtu-set' }, onClick: () => { const v = Number(manual.value); if (!main || !Number.isInteger(v) || v < st.mtu.min || v > st.mtu.max) { toast({ type: 'warn', title: 'Ungültige MTU', text: 'Erlaubt sind ' + st.mtu.min + ' bis ' + st.mtu.max + '.' }); return; } setMtu(main.guid, v); } }))));
        paint();
      }

      // ---------------- Spiel: live latency, QoS, what VELOX cannot do
      function pGame(root, st) {
        // live graph
        const canvas = h('canvas', { class: 'nw-graph', width: 640, height: 160, role: 'img', 'aria-label': 'Ping der letzten Sekunden', 'data-testid': 'net-graph' });
        const targetIn = h('input', { class: 'input mono', type: 'text', value: C.liveTarget || serverText || '1.1.1.1', 'aria-label': 'Ziel (IP oder IP:Port)', spellcheck: 'false', autocomplete: 'off', 'data-testid': 'net-live-target' });
        const stats = h('div', { class: 'nw-live-stats', 'data-testid': 'net-live-stats' });
        let timer = null; let samples = []; let running = false;
        const toggleBtn = button({ label: 'Starten', icon: 'play', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'net-live-toggle' }, onClick: () => (running ? stop() : start()) });
        function cssVar(n, f) { return getComputedStyle(document.documentElement).getPropertyValue(n).trim() || f; }
        function draw() {
          const cw = canvas.clientWidth || 640;
          if (canvas.width !== cw * 2) { canvas.width = cw * 2; canvas.height = 320; }
          const c = canvas.getContext('2d'); const W = canvas.width; const H = canvas.height;
          c.clearRect(0, 0, W, H);
          const vals = samples.filter(v => v !== null);
          const max = Math.max(20, ...vals) * 1.15;
          c.strokeStyle = cssVar('--line', '#334'); c.lineWidth = 1; c.beginPath();
          for (let i = 1; i < 4; i++) { const y = H - (H * i / 4); c.moveTo(0, y); c.lineTo(W, y); } c.stroke();
          const step = W / 59; c.strokeStyle = cssVar('--accent', '#cf0'); c.lineWidth = 4; c.beginPath(); let pen = false;
          samples.forEach((v, i) => { const x = W - (samples.length - 1 - i) * step; if (v === null) { pen = false; return; } const y = H - (v / max) * (H - 8) - 4; if (!pen) { c.moveTo(x, y); pen = true; } else c.lineTo(x, y); });
          c.stroke();
          c.fillStyle = cssVar('--err', '#f55'); samples.forEach((v, i) => { if (v === null) { const x = W - (samples.length - 1 - i) * step; c.fillRect(x - 2, H - 16, 5, 16); } });
          c.fillStyle = cssVar('--text-3', '#999'); c.font = '22px ' + cssVar('--font-mono', 'monospace'); c.fillText(nf(max, 0) + ' ms', 10, 26);
        }
        function paintStats() {
          const v = samples.filter(x => x !== null); const lost = samples.length - v.length;
          const avg = v.length ? v.reduce((a, b) => a + b, 0) / v.length : null;
          let j = null; if (v.length > 1) { let s = 0; for (let i = 1; i < v.length; i++) s += Math.abs(v[i] - v[i - 1]); j = s / (v.length - 1); }
          clear(stats);
          const cell = (l, x, u) => h('div', { class: 'nw-live-c' }, h('span', { text: l }), h('b', { class: 'mono', text: x + (u || '') }));
          stats.append(cell('Jetzt', v.length ? nf(samples[samples.length - 1], 0) : '–', ' ms'), cell('Ø', nf(avg, 1), ' ms'), cell('Min / Max', v.length ? nf(Math.min(...v), 0) + ' / ' + nf(Math.max(...v), 0) : '–'), cell('Jitter', nf(j, 1), ' ms'), cell('Verloren', lost + ' von ' + samples.length));
        }
        async function tick() {
          if (!running) return;
          try { const r = await netApi.probe(targetIn.value.trim()); samples.push(r.ok ? r.ms : null); } catch (e) { samples.push(null); if (e.status === 400) { stop(); toast({ type: 'warn', title: 'Ungültiges Ziel', text: e.message }); return; } }
          if (samples.length > 60) samples.shift();
          draw(); paintStats();
          if (running) timer = setTimeout(tick, 1000);
        }
        function start() { running = true; samples = []; C.liveTarget = targetIn.value; clear(toggleBtn).append(icon('x', 15), h('span', { class: 'btn-label', text: 'Stoppen' })); tick(); }
        function stop() { running = false; clearTimeout(timer); clear(toggleBtn).append(icon('play', 15), h('span', { class: 'btn-label', text: 'Starten' })); }
        // QoS
        const exeIn = h('input', { class: 'input mono', type: 'text', placeholder: 'Programm, z. B. GTA5.exe', 'aria-label': 'Programmname des Spiels', spellcheck: 'false', autocomplete: 'off', 'data-testid': 'net-qos-exe' });
        const dscp = h('select', { class: 'input', 'aria-label': 'Priorität (DSCP)', 'data-testid': 'net-qos-dscp' }, (st.qos.values || []).map(v => h('option', { value: String(v.dscp), text: v.label })));
        const gameList = h('div', { class: 'nw-game-pick', 'data-testid': 'net-qos-games' });
        const rules = h('div', { class: 'nw-rules', 'data-testid': 'net-qos-rules' });
        function paintRules() {
          clear(rules);
          const pol = (C.state && C.state.qos.policies) || [];
          if (!pol.length) { rules.appendChild(h('p', { class: 'muted', text: 'Keine VELOX-Regel angelegt.' })); return; }
          for (const p of pol) rules.appendChild(h('div', { class: 'nw-rule', 'data-name': p.name }, h('span', {}, h('b', { class: 'mono', text: p.exe }), h('small', { class: 'muted', text: ' DSCP ' + p.dscp })),
            button({ label: 'Entfernen', size: 'sm', variant: 'ghost', attrs: { 'data-testid': 'net-qos-remove' }, onClick: async () => {
              const job = await ctx.runJob('net-apply', { label: 'Prioritäts-Regel entfernen', qosRemove: p.name }, { title: 'Regel wird entfernt', quiet: true });
              if (job && job.status === 'done') { C.state = null; await loadState(true); paintRules(); toast({ type: 'ok', title: 'Regel entfernt' }); }
            } })));
        }
        loadGames(ctx).then((games) => { if (!gameList.isConnected) return; for (const g of (games || []).filter(x => x.exe).slice(0, 6)) gameList.appendChild(h('button', { class: 'nw-game-chip', type: 'button', onClick: () => { exeIn.value = g.exe; } }, h('span', { text: g.name }))); }).catch(() => {});
        const qosBtn = button({ label: 'Regel anlegen', icon: 'check', variant: 'secondary', attrs: { 'data-testid': 'net-qos-add' }, onClick: async () => {
          const exe = exeIn.value.trim();
          if (!/^[A-Za-z0-9_. -]{1,64}\.exe$/.test(exe)) { toast({ type: 'warn', title: 'Programmname fehlt', text: 'Er muss auf .exe enden, z. B. GTA5.exe.' }); return; }
          const job = await ctx.runJob('net-apply', { label: 'Prioritäts-Regel für ' + exe, qos: { exe, dscp: Number(dscp.value) } }, { title: 'Regel wird angelegt', quiet: true });
          if (job && job.status === 'done') {
            const fail = (job.result.results || []).find(x => !x.ok);
            toast({ type: fail ? 'error' : 'ok', title: fail ? 'Regel nicht angelegt' : 'Regel für ' + exe + ' angelegt', text: fail ? fail.error : 'Gesichert – mit „Rückgängig“ oder „Entfernen“ weg.' });
            C.state = null; await loadState(true); paintRules();
          }
        } });
        paintRules();
        root.append(
          card('net-live', 'Latenz live', 'Ein Ping pro Sekunde zu einem Ziel – auch zu deinem Spieleserver (IP:Port misst den TCP-Handschlag).',
            h('div', { class: 'nw-row' }, targetIn, toggleBtn), canvas, stats),
          card('net-qos', 'Priorität für ein Spiel (DSCP)', st.qos.caveat, gameList, h('div', { class: 'nw-row' }, exeIn, dscp, qosBtn), rules),
          card('net-cannot', 'Was VELOX nicht kann', 'Damit du nicht auf Versprechen hereinfällst:', h('ul', { class: 'nw-cannot', 'data-testid': 'net-cannot' }, (st.cannot || []).map(c => h('li', {}, h('strong', { text: c.title }), h('span', { text: c.text }))))));
        draw(); paintStats();
        return () => { running = false; clearTimeout(timer); };
      }

      // ---------------- Verlauf
      async function pHistory(root) {
        const box = h('div', { class: 'nw-hist', 'data-testid': 'net-history' });
        const clr = button({ label: 'Verlauf löschen', icon: 'trash', variant: 'ghost', size: 'sm', attrs: { 'data-testid': 'net-history-clear' }, onClick: async () => {
          if (!(await confirmDialog({ title: 'Verlauf der Tests löschen?', text: 'Nur die Liste der Messungen wird gelöscht. An deinem PC ändert sich nichts.', confirmLabel: 'Löschen', danger: true }))) return;
          await netApi.clearHistory(); C.state = null; render();
        } });
        root.append(card('net-history-card', 'Letzte Tests', 'Die letzten 20 Messungen, nur auf diesem PC gespeichert.', box), h('div', { class: 'nw-row' }, clr));
        let items = [];
        try { items = (await netApi.history()).items || []; } catch { items = []; }
        clear(box);
        if (!items.length) { box.appendChild(emptyState({ icon: 'history', title: 'Noch keine Tests', text: 'Mach einen Test – er erscheint hier.', action: button({ label: 'Zum Test', icon: 'gauge', size: 'sm', variant: 'secondary', onClick: () => { const b = document.querySelector('.nw-tabs [data-tab="test"]'); if (b) b.click(); } }) })); clr.disabled = true; return; }
        box.appendChild(h('div', { class: 'nw-table', role: 'table', 'aria-label': 'Verlauf' },
          h('div', { class: 'nw-trow hist is-head', role: 'row' }, ...['Wann', 'Ergebnis', 'Ping', 'Jitter', 'Verlust', 'Last', 'DNS'].map(x => h('span', { role: 'columnheader', text: x }))),
          ...items.map(it => h('div', { class: 'nw-trow hist', role: 'row', 'data-id': it.id },
            h('span', { role: 'rowheader' }, h('b', { text: whenOf(it.at) }), h('small', { class: 'muted', text: ' ' + it.label })),
            h('span', { role: 'cell' }, h('span', { class: 'nw-chip', 'data-tone': it.verdict ? it.verdict.tone : 'muted', text: it.verdict ? it.verdict.title.replace(/\.$/, '') : '–' })),
            h('span', { class: 'mono', role: 'cell', text: nf(it.summary.pingMs, 0) + ' ms' }), h('span', { class: 'mono', role: 'cell', text: nf(it.summary.jitterMs, 1) + ' ms' }), h('span', { class: 'mono', role: 'cell', text: nf(it.summary.lossPct, 1) + ' %' }),
            h('span', { class: 'mono', role: 'cell', text: it.summary.grade + ' (+' + nf(it.summary.addedMs, 0) + ')' }), h('span', { class: 'mono', role: 'cell', text: nf(it.summary.dnsMs, 0) + ' ms' })))));
      }

      // ---------------- Zurücksetzen
      function pReset(root, st) {
        const picks = new Map();
        const list = h('div', { class: 'nw-reset-list', 'data-testid': 'net-reset-list' });
        for (const it of st.resetItems || []) {
          picks.set(it.id, it.id === 'dns');
          const cb = checkbox({ checked: it.id === 'dns', label: it.label, desc: it.text, onChange: (v) => { picks.set(it.id, v); go.disabled = ![...picks.values()].some(Boolean); }, cls: 'nw-reset-cb' });
          cb.dataset.id = it.id;
          list.appendChild(h('div', { class: 'nw-reset-item', 'data-id': it.id }, cb, it.risky ? riskBadge('moderate') : null, it.needsReboot ? badge('Neustart nötig', 'neutral', 'restart') : null));
        }
        const out = h('div', { class: 'nw-out', 'data-testid': 'net-reset-out' });
        const go = button({ label: 'Netzwerk zurücksetzen …', icon: 'alert', variant: 'danger', attrs: { 'data-testid': 'net-reset-go' }, onClick: async () => {
          const items = [...picks].filter(([, v]) => v).map(([k]) => k);
          if (!items.length) return;
          const risky = (st.resetItems || []).filter(i => items.includes(i.id) && i.risky);
          const ok = await confirmDialog({
            title: 'Netzwerk wirklich zurücksetzen?', icon: 'alert', danger: true, confirmLabel: 'Zurücksetzen',
            text: risky.length ? 'Winsock- und TCP/IP-Reset lassen sich nicht einzeln zurücknehmen. VELOX legt vorher einen Windows-Wiederherstellungspunkt an (wenn aktiv). Nur die hosts-Datei holst du über „Rückgängig“ zurück.' : 'Das ist harmlos und bleibt nirgends zurück.',
            body: h('ul', { class: 'nw-reset-sum' }, items.map(i => h('li', { text: (st.resetItems.find(x => x.id === i) || {}).label }))),
            checkbox: risky.length ? 'Ich habe verstanden, dass nicht alles zurückholbar ist.' : null
          });
          if (!ok) return;
          const job = await ctx.runJob('net-reset', { items, confirmed: true }, { title: 'Netzwerk wird zurückgesetzt', quiet: true });
          if (job && job.status === 'done') {
            const r = job.result;
            clear(out); out.appendChild(h('div', { class: 'nw-reset-done', 'data-testid': 'net-reset-done' }, h('strong', { text: r.errors.length ? 'Mit Fehlern erledigt.' : 'Erledigt.' }), h('ul', {}, r.done.map(d => h('li', { text: d })), r.errors.map(e => h('li', { class: 'is-err', text: e }))),
              r.needsReboot ? h('p', { text: 'Bitte starte den PC neu, damit alles wirkt.' }) : null,
              r.backupId ? button({ label: 'Rückgängig (hosts-Datei)', icon: 'undo', variant: 'secondary', attrs: { 'data-testid': 'net-reset-undo' }, onClick: () => ctx.undoBackups([r.backupId]).then(() => { C.state = null; render(); }) }) : null));
            C.state = null;
          }
        } });
        root.append(card('net-reset-card', 'Netzwerk zurücksetzen', 'Nur wenn nichts mehr geht: etwa wenn Programme keine Verbindung bekommen, obwohl das Internet läuft. Die Punkte gehen von harmlos bis „mit Vorsicht“.', h('p', { class: 'nw-warn' }, icon('alert', 16), h('span', { text: 'Nichts davon ist nötig, wenn dein Netz funktioniert. Wähle nur, was du brauchst.' })), list, h('div', { class: 'nw-row' }, go), out),
          h('p', { class: 'nw-fine', text: 'Hosts: ' + (st.hosts.customLines === null ? 'nicht lesbar' : st.hosts.customLines === 0 ? 'keine eigenen Einträge' : plural(st.hosts.customLines, 'eigener Eintrag', 'eigene Einträge')) + ' in der hosts-Datei.' }));
      }

      render();
      stagger(el, ':scope > *');
    }

    if (einfach) mountEinfach(); else mountProfi();
    return { destroy() { for (const c of cleanups) { try { c(); } catch { /* ignore */ } } } };
  }
};
