// Wartung (VELOX 2.2): safe maintenance on a schedule - Reinigung (schnell), PC-Doktor, PC-Score, Update-Check.
// Every item is off until the user turns it on; turning it on creates one Windows scheduled task that runs as the
// user (never elevated) and reports into the Verlauf and as a Windows notification. Everything can be removed here.
// Also: the Taskleisten-Symbol switch (VELOX.exe keeps running in the tray when the window is closed).
// Backend: core/Maintenance.ps1 (GET /api/maintenance, POST /api/maintenance/schedule | notify | remove-all, job maintenance-run).
import { icon } from '../icons.js';
import { h, clear, button, toggle, segmented, badge, confirmDialog, plural, toast, append, parseDate, fmtRelative, skeleton, emptyState } from '../ui.js';
import { request } from '../api.js';
import { staggerIn } from '../motion.js';

const DAYS = [['1', 'Mo'], ['2', 'Di'], ['3', 'Mi'], ['4', 'Do'], ['5', 'Fr'], ['6', 'Sa'], ['7', 'So']];
const DAY_LONG = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];
const STATUS = { ok: ['Erledigt', 'ok'], warn: ['Mit Hinweis', 'warn'], admin: ['Nur in VELOX', 'muted'], failed: ['Fehlgeschlagen', 'err'] };
const SOURCE = { scheduled: 'Geplant', manual: 'Von Hand', tray: 'Taskleiste' };

function whenOf(iso) {
  const d = parseDate(iso);
  if (!d) return '';
  return d.toLocaleDateString('de-DE', { weekday: 'short', day: '2-digit', month: '2-digit' }) + ' um ' + d.toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit' }) + ' Uhr';
}

export default {
  id: 'maintenance', title: 'Wartung', icon: 'calendar', desc: 'Reinigung, PC-Doktor und Score auf Wunsch von allein – ohne Admin, mit Hinweis', keywords: 'wartung geplant zeitplan aufgabenplanung automatisch wöchentlich monatlich benachrichtigung hinweis taskleiste tray symbol',
  mount(el, ctx) {
    let dto = null; let failed = null; const saving = new Set(); const timers = {};

    const head = h('section', { class: 'card pad-24 mt-head', 'data-testid': 'mt-head' });
    const banner = h('div', { class: 'mt-banner', 'data-testid': 'mt-banner', hidden: true });
    const grid = h('div', { class: 'mt-grid', 'data-testid': 'mt-grid' });
    const optsCard = h('section', { class: 'card pad-24 mt-opts', 'data-testid': 'mt-opts' });
    const runsCard = h('section', { class: 'card pad-24 mt-runs', 'data-testid': 'mt-runs' });
    append(el, head, banner, grid, optsCard, runsCard);

    const post = (path, body) => request('POST', '/api/maintenance/' + path, body, { timeout: 40000 });
    const itemOf = (id) => dto.items.find(i => i.id === id);

    function renderHead() {
      clear(head);
      const active = dto ? dto.items.filter(i => i.schedule.enabled).length : 0;
      const removeBtn = button({ label: 'Alles entfernen', icon: 'trash', size: 'sm', variant: 'ghost', disabled: !dto || !active, attrs: { 'data-testid': 'mt-removeall', title: 'Löscht alle geplanten VELOX-Aufgaben aus Windows' }, onClick: removeAll });
      append(head,
        h('div', { class: 'mt-head-icon' }, icon('calendar', 24)),
        h('div', { class: 'mt-head-text' },
          h('h2', { class: 'section-title', text: 'Wartung, die von allein läuft' }),
          h('p', { class: 'section-desc', text: 'Du entscheidest, was wann passiert – alles ist aus, bis du es einschaltest. Die Aufgaben laufen in deinem Konto ohne Administratorrechte, ändern nichts an Windows-Einstellungen und melden sich danach bei dir.' })),
        h('div', { class: 'mt-head-actions' },
          h('span', { class: 'mt-count mono', 'data-testid': 'mt-count', text: dto ? (active ? plural(active, 'Aufgabe aktiv', 'Aufgaben aktiv') : 'Nichts geplant') : '' }),
          removeBtn));
    }

    function renderBanner() {
      banner.hidden = true; clear(banner);
      if (!dto) return;
      const notes = [];
      if (!dto.canSchedule) notes.push(['alert', dto.reason]);
      else if (dto.via === 'powershell') notes.push(['info', 'Dieses VELOX läuft ohne die installierte VELOX.exe (z. B. aus dem ZIP). Die Aufgaben laufen trotzdem und tauchen im Verlauf auf – einen Windows-Hinweis gibt es nur mit der installierten Version.']);
      if (dto.simulate) notes.push(['flask', 'Testmodus: Die Aufgaben werden nur simuliert, Windows bekommt nichts angelegt.']);
      if (!notes.length) return;
      banner.hidden = false;
      for (const [ic, t] of notes) banner.appendChild(h('div', { class: ['mt-note', ic === 'alert' && 'is-warn'] }, icon(ic, 16), h('span', { text: t })));
    }

    function statusLine(it) {
      const l = it.last;
      if (!l) return h('div', { class: 'mt-last is-none' }, h('span', { class: 'mt-dot' }), h('span', { text: 'Noch nie gelaufen.' }));
      const [word, tone] = STATUS[l.status] || ['', 'muted'];
      return h('div', { class: ['mt-last', 'is-' + tone], 'data-status': l.status },
        h('span', { class: 'mt-dot' }),
        h('div', { class: 'mt-last-text' },
          h('div', { class: 'mt-last-top' }, h('strong', { text: word }), h('span', { class: 'mt-last-when', text: SOURCE[l.source] + ' · ' + fmtRelative(l.at) })),
          h('div', { class: 'mt-last-sum', text: l.summary }),
          ...(l.detail || []).map(d => h('div', { class: 'mt-last-detail', text: d }))));
    }

    function editor(it) {
      const s = it.schedule;
      const box = h('div', { class: 'mt-edit', 'data-testid': 'mt-edit' });
      const freq = segmented({ label: 'Wie oft', value: s.freq, cls: 'mt-freq', options: [{ value: 'weekly', label: 'Wöchentlich' }, { value: 'monthly', label: 'Monatlich' }, { value: 'startup', label: 'Beim Start', title: 'Ein paar Minuten nach jeder Anmeldung bei Windows' }], onChange: (v) => save(it.id, { freq: v }) });
      freq.dataset.testid = 'mt-freq';
      box.appendChild(freq);
      const row = h('div', { class: 'mt-when' });
      if (s.freq === 'weekly') {
        const days = segmented({ label: 'Wochentag', value: String(s.day), cls: 'mt-days', options: DAYS.map(([v, l], i) => ({ value: v, label: l, title: DAY_LONG[i] })), onChange: (v) => save(it.id, { day: Number(v) }) });
        days.dataset.testid = 'mt-day';
        row.appendChild(h('div', { class: 'mt-field' }, h('span', { class: 'mt-label', text: 'Tag' }), days));
      } else if (s.freq === 'monthly') {
        const sel = h('select', { class: 'mt-input', 'aria-label': 'Tag im Monat', 'data-testid': 'mt-dom' });
        for (let d = 1; d <= 28; d++) sel.appendChild(h('option', { value: String(d), text: d + '.', selected: d === s.dom }));
        sel.value = String(s.dom);
        sel.addEventListener('change', () => save(it.id, { dom: Number(sel.value) }));
        row.appendChild(h('div', { class: 'mt-field' }, h('span', { class: 'mt-label', text: 'Tag im Monat' }), sel));
      }
      if (s.freq !== 'startup') {
        const time = h('input', { class: 'mt-input mono', type: 'time', value: s.time, 'aria-label': 'Uhrzeit', 'data-testid': 'mt-time', step: '60' });
        time.addEventListener('change', () => { if (/^\d{2}:\d{2}$/.test(time.value)) { clearTimeout(timers[it.id]); timers[it.id] = setTimeout(() => save(it.id, { time: time.value }), 250); } });
        row.appendChild(h('div', { class: 'mt-field' }, h('span', { class: 'mt-label', text: 'Uhrzeit' }), time));
      }
      if (row.children.length) box.appendChild(row);
      const next = it.task.nextRun;
      box.appendChild(h('p', { class: 'mt-next', 'data-testid': 'mt-next' }, icon('clock', 14),
        h('span', { text: it.task.onLogon ? 'Läuft ' + it.whenText + '.' : (next ? 'Nächster Lauf: ' + whenOf(next) + '. Verpasst VELOX ihn (PC aus), holt Windows ihn beim nächsten Start nach.' : it.whenText) })));
      if (it.task.missing) box.appendChild(h('p', { class: 'mt-warn' }, icon('alert', 14), h('span', { text: 'Die Windows-Aufgabe fehlt (jemand hat sie gelöscht?). Schalte den Punkt aus und wieder ein, dann legt VELOX sie neu an.' })));
      return box;
    }

    function card(it) {
      const on = it.schedule.enabled;
      const busy = saving.has(it.id);
      const sw = toggle({ checked: on, disabled: !dto.canSchedule || busy, label: it.name + ' planen', cls: 'mt-switch', onChange: (v) => save(it.id, { enabled: v }, true) });
      sw.dataset.testid = 'mt-toggle';
      const run = button({ label: 'Jetzt ausführen', icon: 'play', size: 'sm', variant: 'secondary', attrs: { 'data-testid': 'mt-run', title: 'Führt diesen Punkt sofort aus, hier in VELOX mit allen Rechten, die VELOX gerade hat' }, onClick: () => runNow([it.id]) });
      const c = h('article', { class: ['card', 'pad-24', 'mt-card', on && 'is-on'], 'data-item': it.id, 'data-testid': 'mt-card', 'data-enabled': String(on) },
        h('div', { class: 'mt-card-head' },
          h('span', { class: 'mt-card-icon' }, icon(it.icon, 20)),
          h('div', { class: 'mt-card-title' }, h('h3', { text: it.name }), on ? h('span', { class: 'mt-when-chip mono', text: it.task.onLogon ? 'beim Start' : it.schedule.freq === 'weekly' ? DAY_LONG[it.schedule.day - 1].slice(0, 2) + ' ' + it.schedule.time : it.schedule.dom + '. ' + it.schedule.time }) : null),
          sw),
        h('p', { class: 'mt-card-desc', text: it.desc }),
        on ? editor(it) : null,
        statusLine(it),
        it.adminNote ? h('p', { class: 'mt-admin' }, icon('shield', 13), h('span', { text: it.adminNote })) : null,
        h('div', { class: 'mt-card-foot' }, run));
      return c;
    }

    function renderCards(animate) {
      clear(grid);
      if (!dto) { for (let i = 0; i < 4; i++) grid.appendChild(h('div', { class: 'card pad-24' }, skeleton(4))); return; }
      for (const it of dto.items) grid.appendChild(card(it));
      if (animate) staggerIn(grid, '.mt-card');
    }

    function renderOpts() {
      clear(optsCard);
      if (!dto) return;
      const notify = toggle({ checked: dto.notify, label: 'Windows-Hinweis nach geplanten Läufen', cls: 'mt-notify-sw', onChange: async (v) => { try { dto = await post('notify', { notify: v }); render(false); return true; } catch (e) { toast({ type: 'error', title: 'Konnte nicht speichern', text: e.message }); return false; } } });
      notify.dataset.testid = 'mt-notify';
      const tray = toggle({ checked: dto.minimizeToTray === true, label: 'Im Infobereich bleiben', cls: 'mt-tray-sw', onChange: async (v) => { const ok = await ctx.saveSettings({ minimizeToTray: v }, { silent: true }); if (ok) { dto.minimizeToTray = v; toast({ type: 'ok', title: v ? 'VELOX bleibt beim Schließen im Infobereich' : 'VELOX beendet sich beim Schließen' }); } return ok; } });
      tray.dataset.testid = 'mt-tray';
      const row = (ic, title, desc, ctl) => h('div', { class: 'opt-row mt-opt' }, h('div', { class: 'opt-icon' }, icon(ic, 18)), h('div', { class: 'opt-text' }, h('div', { class: 'opt-title', text: title }), h('div', { class: 'opt-desc', text: desc })), h('div', { class: 'opt-control' }, ctl));
      append(optsCard,
        h('h2', { class: 'section-title', text: 'Hinweise und Taskleiste' }),
        row('bell', 'Windows-Hinweis nach geplanten Läufen', 'Eine kleine Meldung unten rechts, wenn eine geplante Wartung fertig ist – mit dem Ergebnis in einem Satz. Läufe, die du selbst startest, melden sich hier in VELOX.', notify),
        row('tray', 'Im Infobereich bleiben', 'Fenster schließen oder minimieren lässt VELOX unten rechts neben der Uhr weiterlaufen – mit Schnellzugriff auf Spielmodus, PC-Score und Reinigung. „Beenden“ im Symbolmenü schließt VELOX ganz. Aus, bis du es einschaltest.', tray));
    }

    function runRow(r) {
      const bad = r.items.some(i => i.status === 'failed'); const warn = r.items.some(i => i.status === 'warn' || i.status === 'admin');
      const tone = bad ? 'err' : warn ? 'warn' : 'ok';
      const d = parseDate(r.at);
      const det = h('div', { class: 'mt-run-items', hidden: true }, ...r.items.map(i => h('div', { class: 'mt-run-item', 'data-status': i.status },
        h('span', { class: 'mt-dot is-' + (STATUS[i.status] || ['', 'muted'])[1] }), h('div', {}, h('strong', { text: i.name }), h('span', { text: ' – ' + i.summary }), ...(i.detail || []).map(t => h('div', { class: 'mt-last-detail', text: t }))))));
      const more = h('button', { class: 'tl-more mt-run-more', type: 'button', 'aria-expanded': 'false' }, icon('chevronDown', 14), h('span', { text: 'Details' }));
      more.addEventListener('click', () => { const open = det.hidden; det.hidden = !open; more.setAttribute('aria-expanded', String(open)); });
      return h('article', { class: ['mt-run', 'is-' + tone], 'data-testid': 'mt-run-row', 'data-source': r.source },
        h('span', { class: 'mt-dot is-' + tone }),
        h('div', { class: 'mt-run-main' },
          h('div', { class: 'mt-run-top' }, h('strong', { text: SOURCE[r.source] || r.source }), h('span', { class: 'mt-last-when', text: (d ? d.toLocaleDateString('de-DE', { day: '2-digit', month: '2-digit' }) + ' ' + d.toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit' }) + ' · ' : '') + fmtRelative(r.at) }), r.simulate && !(ctx.mode && ctx.mode.simulate) ? badge('Testmodus', 'neutral', 'flask') : null),
          h('div', { class: 'mt-run-sum', text: r.items.map(i => i.name + ': ' + i.summary).join(' · ') }), det),
        more);
    }

    function renderRuns() {
      clear(runsCard);
      if (!dto) return;
      append(runsCard, h('h2', { class: 'section-title', text: 'Letzte Läufe' }));
      if (!dto.runs.length) { runsCard.appendChild(emptyState({ icon: 'calendar', title: 'Noch nichts gelaufen', text: 'Sobald eine geplante Wartung läuft – oder du „Jetzt ausführen“ klickst – steht das Ergebnis hier und im Verlauf.' })); return; }
      const list = h('div', { class: 'mt-run-list' }, ...dto.runs.map(runRow));
      runsCard.appendChild(list);
      runsCard.appendChild(h('p', { class: 'fine mt-run-foot' }, h('span', { text: 'Alles steht auch im ' }), h('a', { href: '#/timeline', text: 'Verlauf' }), h('span', { text: '.' })));
    }

    function render(animate) {
      renderHead(); renderBanner(); renderCards(animate); renderOpts(); renderRuns();
      if (failed) { clear(grid); grid.appendChild(h('div', { class: 'card pad-24', style: { gridColumn: '1 / -1' } }, emptyState({ icon: 'alert', title: 'Wartung nicht lesbar', text: failed, action: button({ label: 'Erneut versuchen', size: 'sm', variant: 'secondary', onClick: () => load(true) }) }))); }
    }

    async function save(id, patch, isToggle) {
      if (!dto || saving.has(id)) return false;
      const it = itemOf(id);
      const body = Object.assign({ item: id }, it.schedule, patch);
      saving.add(id);
      try {
        dto = await post('schedule', body);
        saving.delete(id);
        render(false);
        ctx.emit('backups');
        if (isToggle) toast({ type: 'ok', title: patch.enabled ? it.name + ' ist eingeplant' : it.name + ' ist aus', text: patch.enabled ? itemOf(id).whenText.replace(/^./, c => c.toUpperCase()) + '.' : 'Die Windows-Aufgabe wurde entfernt.' });
        return true;
      } catch (e) {
        saving.delete(id);
        toast({ type: 'error', title: 'Konnte die Wartung nicht ändern', text: e.message });
        await load(false);
        return false;
      }
    }

    async function runNow(items) {
      const job = await ctx.runJob('maintenance-run', { items, source: 'manual' }, { quiet: true });
      if (!job || job.status !== 'done') return;
      const r = job.result;
      toast({ type: r.items.some(i => i.status === 'failed') ? 'error' : r.items.some(i => i.status === 'warn' || i.status === 'admin') ? 'warn' : 'ok', title: r.items.length === 1 ? r.items[0].name + ': fertig' : 'Wartung fertig', text: r.items.map(i => i.summary).join(' · ') });
      ctx.emit('backups');
      await load(false);
    }

    async function removeAll() {
      const ok = await confirmDialog({ title: 'Alle geplanten Aufgaben entfernen?', icon: 'trash', text: 'VELOX löscht seine Aufgaben aus der Windows-Aufgabenplanung. Deine Einstellungen bleiben gespeichert – du kannst alles wieder einschalten. Das steht auch im Verlauf und lässt sich zurücknehmen.', confirmLabel: 'Entfernen', danger: true });
      if (!ok) return;
      try { dto = await post('remove-all', {}); render(false); ctx.emit('backups'); toast({ type: 'ok', title: 'Alle Wartungsaufgaben entfernt' }); } catch (e) { toast({ type: 'error', title: 'Entfernen hat nicht geklappt', text: e.message }); await load(false); }
    }

    async function load(animate) {
      failed = null;
      try { dto = await request('GET', '/api/maintenance', undefined, { timeout: 20000 }); } catch (e) { failed = e.message; }
      if (el.isConnected) render(animate !== false);
    }

    ctx.on('backups', () => { if (el.isConnected && !saving.size) load(false); });
    render(false);
    load(true);
    return { destroy() { for (const k of Object.keys(timers)) clearTimeout(timers[k]); } };
  }
};
