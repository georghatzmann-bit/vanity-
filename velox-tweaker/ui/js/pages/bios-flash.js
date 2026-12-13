// BIOS-Update über den USB-Stick (VELOX 4.1) - a component of the page "bios" (data/register.json ui.components), the part of the
// "BIOS-Update" card for ASUS / MSI / Gigabyte / ASRock mainboards. Same pattern for every vendor:
//   Jetzt -> Neu (source) | Weg: USB-Stick (empfohlen) / Hersteller-Programm | three big steps 1-2-3 | ONE main button.
//   1 Stick vorbereiten (VELOX: lädt vom Hersteller, prüft, formatiert den gewählten Stick, kopiert)   2 Neustart ins BIOS (VELOX)
//   3 Im BIOS flashen (DU: EZ Flash / M-FLASH / Q-Flash / Instant Flash - der letzte Druck bleibt bewusst beim Nutzer)
// VELOX flasht nie selbst. Backend: jobs bios-usb-list / bios-usb-prepare / bios-tool-open / bios-reboot (core/BiosFlash.ps1, BiosBoard.ps1).
// Simple view: the three steps and one button. "Erweitert" adds the Flashback way, the file name, checksum and source address.
// 4.2.3 (tab "BIOS-Update"): the file - VELOX first downloads it itself, honestly (bios-file-fetch, checksum); only when the vendor says no, the exact
// BIOS page of the board opens in the normal browser and the card says the one thing left: "Klick auf der <Hersteller>-Seite einmal auf Download – den
// Rest macht VELOX." VELOX watches the download folder by itself (bios-download-poll) and the sticks (bios-usb-list) - no "neu lesen" buttons.
// The safety checks and the rescue hint fold away under "Details" in the simple view.
import { icon } from '../icons.js';
import { h, button, badge, toast, dialog, checkbox, segmented, fmtNumber, spinner } from '../ui.js';
import { openOfficialPage } from './bios-oneclick.js';

const arr = (x) => Array.isArray(x) ? x : (x === null || x === undefined ? [] : [x]);
const done = (job) => !!job && job.status === 'done' && !!job.result;

/** "Neustart ins BIOS" with the exact keys of the vendor in the dialog (the stick stays plugged in). */
export async function rebootIntoBios(ctx, { vendorName, flashName, keys, bitlocker }) {
  let entry;
  const go = button({ label: 'Neu starten ins BIOS', variant: 'primary', attrs: { 'data-action': 'confirm', 'data-testid': 'bios-flash-reboot-confirm' }, onClick: () => entry.close(true) });
  const no = button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-action': 'cancel' }, onClick: () => entry.close(false) });
  const body = h('div', { class: 'stack-12' },
    h('p', { class: 'muted', text: 'Der Stick bleibt stecken. Im BIOS geht es so weiter – jeweils ' + (flashName || 'das Werkzeug des Herstellers') + ':' }),
    h('ol', { class: 'bf-keys' }, arr(keys).map(k => h('li', { text: k }))),
    bitlocker ? h('p', { class: 'muted' }, 'BitLocker ist dafür schon pausiert und schaltet sich von selbst wieder ein.') : null);
  entry = dialog({ title: 'Jetzt ins BIOS neu starten?', icon: 'restart', text: 'Speichere vorher alles, was offen ist. Windows startet 10 Sekunden nach dem Bestätigen neu und öffnet direkt das BIOS.' + (ctx.mode.simulate ? ' Im Testmodus wird der Neustart nur protokolliert.' : ''), body, footer: [no, go] });
  if (!(await entry.done.then(Boolean))) return false;
  const job = await ctx.runJob('bios-reboot', { suspendBitLocker: false }, {});
  return done(job);
}

/**
 * The flash block of the update card.
 * deps: { ctx, S (shared state of bios-auto), simple, checkRow, quiet, refresh() (re-render the card), recheckUpdate() (run the check again),
 *         loadPending() }
 */
export function renderFlash(u, deps) {
  const { ctx, S, simple } = deps;
  const f = u.flash;
  const st = S.flash || (S.flash = { way: 'usb', letter: '', target: 'bios', download: '', prepared: null, busy: false, handoff: null, fetched: null, pollT: 0, stickT: 0 });
  const root = h('div', { class: 'bf', 'data-testid': 'bios-flash', 'data-vendor': f.vendor, 'data-found': String(!!f.found) });
  const toolsList = arr(f.tools);
  const drives = arr(f.drives);
  const eligible = drives.filter(d => d.eligible);
  if (!st.letter || !eligible.some(d => d.letter === st.letter)) st.letter = eligible.length === 1 ? eligible[0].letter : '';
  const downloads = arr(f.downloads);
  if (st.fetched && f.found && f.file && f.file.version && st.fetched.version && String(st.fetched.version) !== String(f.file.version)) { if (st.download === st.fetched.path) st.download = ''; st.fetched = null; }
  // the file VELOX fetched itself stays the choice even when the card is drawn from a fresh check
  if (st.fetched && st.fetched.path && !downloads.some(d => d.path === st.fetched.path)) downloads.unshift({ name: st.fetched.name, path: st.fetched.path, version: st.fetched.version, fits: true, newer: true, sizeText: '', origin: 'velox', hashChecked: !!st.fetched.hashChecked });
  const fitting = downloads.filter(d => d.fits && d.newer !== false);
  if (st.download && !downloads.some(d => d.path === st.download && d.fits)) st.download = '';
  // the candidates come best first (fitting, newest version): take the best one by itself - ask only when there are several
  // with an offer from the vendor only VELOX's own file or one of exactly that version - an older download never beats the honest fetch
  const latestV = (f.file && f.file.version) || '';
  const usable = f.found ? fitting.filter(d => d.origin === 'velox' || (latestV && String(d.version) === String(latestV))) : fitting;
  if (!st.download && usable.length) st.download = usable[0].path;
  const handoff = !st.download && (!f.found || st.handoff);
  const drive = () => drives.find(d => d.letter === st.letter) || null;
  const canGo = () => !!(f.canPrepare && drive() && (st.download || (f.found && u.token && !st.handoff)) && !st.busy);
  const pollMs = () => (ctx.mode && ctx.mode.simulate ? 900 : 3000);

  // ---------------------------------------------------------------- way (Weg A / Weg B)
  if (toolsList.length) {
    const seg = segmented({ options: [{ value: 'usb', label: 'USB-Stick (empfohlen)', icon: 'drive' }, { value: 'tool', label: 'Hersteller-Programm', icon: 'windows' }], value: st.way, label: 'Weg', onChange: (v) => { st.way = v; deps.refresh(); } });
    seg.setAttribute('data-testid', 'bios-ways');
    root.appendChild(h('div', { class: 'bf-ways' }, seg));
  }

  if (st.way === 'tool' && toolsList.length) {
    root.appendChild(renderTools(f, toolsList, deps));
    return root;
  }

  // ---------------------------------------------------------------- the three big steps
  const prepared = st.prepared;
  const stepsEl = h('ol', { class: 'bf-steps', 'data-testid': 'bios-flash-steps' }, arr(f.steps).map(s => {
    const isDone = (s.n === 1 && !!prepared);
    const cls = 'bf-step' + (isDone ? ' is-done' : '') + (s.who === 'you' ? ' is-you' : '');
    return h('li', { class: cls, 'data-n': String(s.n), 'data-who': s.who },
      h('span', { class: 'bf-num' }, isDone ? icon('check', 16) : h('span', { text: String(s.n) })),
      h('div', { class: 'bf-step-text' },
        h('div', { class: 'bf-step-head' }, h('strong', { text: s.title }), badge(s.who === 'you' ? 'Du' : 'VELOX', s.who === 'you' ? 'warn' : 'neutral')),
        h('p', { text: s.text })));
  }));
  root.appendChild(stepsEl);

  // ---------------------------------------------------------------- the file: VELOX's own honest download, else ONE click on the vendor's page
  const pageUrl = (st.handoff && st.handoff.url) || f.supportUrl;
  const handoffText = (st.handoff && st.handoff.text) || ('Klick auf der ' + (f.vendorName || 'Hersteller') + '-Seite einmal auf Download – den Rest macht VELOX.');
  const chosen = downloads.find(d => d.path === st.download);
  if (handoff || (!f.found && downloads.length) || (chosen && chosen.origin !== 'velox')) {
    root.appendChild(h('div', { class: 'bf-fallback', 'data-testid': 'bios-fallback' },
      handoff ? h('p', { class: 'bf-handoff', 'data-testid': 'bios-handoff' }, icon('download', 16), h('strong', { text: handoffText })) : null,
      handoff && !simple ? h('p', { class: 'ba-desc', text: f.folderHint }) : null,
      (handoff || !f.found) ? h('div', { class: 'ba-actions' },
        pageUrl ? h('a', { class: 'btn btn-secondary btn-sm', href: pageUrl, target: '_blank', rel: 'noopener noreferrer', 'data-testid': 'bios-support-link', onClick: (e) => { if (ctx.mode && ctx.mode.simulate) { e.preventDefault(); openOfficialPage(ctx, pageUrl); } } }, icon('external', 15), h('span', { class: 'btn-label', text: (f.vendorName || 'Hersteller') + '-Seite öffnen' })) : null,
        handoff ? h('span', { class: 'bf-wait muted', 'data-testid': 'bios-downloads-wait' }, spinner(12), h('span', { text: ' VELOX schaut alle paar Sekunden in deinen Download-Ordner und macht weiter, sobald die Datei da ist.' })) : null) : null,
      chosen && fitting.length === 1 && simple ? h('p', { class: 'ba-note is-ok', 'data-testid': 'bios-download-found' }, icon('checkCircle', 16), h('span', { text: 'Gefunden: ' + chosen.name + (chosen.version ? ' (Version ' + chosen.version + ')' : '') + ' – passt zu deinem Board.' })) : null,
      (fitting.length > 1 || (!simple && downloads.length)) ? h('p', { class: 'ba-desc', text: 'Aus deinem Download-Ordner – VELOX nimmt von selbst die neueste Datei, die zu deinem Board passt.' }) : null,
      (fitting.length > 1 || (!simple && downloads.length))
        ? h('div', { class: 'bf-list', 'data-testid': 'bios-downloads' }, downloads.map((d, i) => {
          const input = h('input', { type: 'radio', name: 'bf-download', value: d.path, checked: st.download === d.path, disabled: !d.fits, 'data-testid': 'bios-download-' + i });
          input.addEventListener('change', () => { st.download = d.path; deps.refresh(); });
          return h('label', { class: 'bf-item' + (d.fits ? '' : ' is-off'), 'data-fits': String(!!d.fits) }, input,
            h('span', { class: 'bf-item-text' }, h('strong', { text: d.name }), h('span', { class: 'muted', text: d.sizeText + (d.version ? ' · Version ' + d.version : '') + (d.fits ? (d.newer === false ? ' · nicht neuer als dein BIOS' : '') : ' · ' + d.reason) })));
        }))
        : null,
      handoff && !downloads.length ? h('p', { class: 'ba-fine', 'data-testid': 'bios-downloads-empty' }, icon('info', 13), h('span', { text: 'Im Download-Ordner liegt noch keine passende Datei.' })) : null));
    if (handoff) watchDownloads();
  }

  if (st.fetching) root.appendChild(h('p', { class: 'ba-note is-info', 'data-testid': 'bios-fetching' }, spinner(14), h('span', { text: 'VELOX lädt die BIOS-Datei beim Hersteller und prüft sie …' })));

  // ---------------------------------------------------------------- step 1: the stick
  if (!prepared) {
    const stickList = h('div', { class: 'bf-list', 'data-testid': 'bios-sticks' }, drives.length
      ? drives.map(d => {
        const input = h('input', { type: 'radio', name: 'bf-stick', value: d.letter, checked: st.letter === d.letter, disabled: !d.eligible, 'data-testid': 'bios-stick-' + d.letter.replace(':', '') });
        input.addEventListener('change', () => { st.letter = d.letter; deps.refresh(); });
        return h('label', { class: 'bf-item' + (d.eligible ? '' : ' is-off'), 'data-drive': d.letter, 'data-eligible': String(!!d.eligible) }, input,
          icon('drive', 18),
          h('span', { class: 'bf-item-text' }, h('strong', { text: d.letter + ' ' + (d.label || 'USB-Stick') }), h('span', { class: 'muted', text: d.sizeText + (d.fs ? ' · ' + d.fs : '') + (d.eligible ? '' : ' · ' + d.reason) })));
      })
      : [h('p', { class: 'ba-fine', 'data-testid': 'bios-sticks-empty' }, icon('info', 13), h('span', { text: 'Kein USB-Stick gefunden. Stecke einen Stick (bis ' + f.maxStickGB + ' GB) an – VELOX sieht ihn von selbst. Alles darauf wird später gelöscht – nimm keinen mit wichtigen Dateien.' }))]);
    // exactly one usable stick: no list to choose from in the simple view, just say which one
    const one = simple && eligible.length === 1;
    root.appendChild(h('div', { class: 'bf-block' },
      h('h4', { class: 'ba-h4', text: one ? 'Stick: ' + eligible[0].letter + ' ' + (eligible[0].label || 'USB-Stick') + ' (' + eligible[0].sizeText + ')' : 'Auf welchen Stick?' }),
      one ? h('div', { hidden: true }, stickList) : stickList));
    if (!eligible.length) watchSticks();
  }

  // ---------------------------------------------------------------- checks ("Ist jetzt ein guter Zeitpunkt?")
  const checks = arr(u.checks);
  const failing = checks.filter(c => c.state === 'fail');
  const detailBox = simple ? h('details', { class: 'ba-details', 'data-testid': 'bios-flash-details' }, h('summary', { text: 'Details: Sicherheitsprüfungen, Notfall-Hinweis' })) : root;
  if (checks.length && !prepared) {
    // a failing check is never folded away
    if (simple && failing.length) root.appendChild(h('ul', { class: 'ba-checks' }, failing.map(deps.checkRow)));
    detailBox.appendChild(h('div', { class: 'ba-block' }, h('h4', { class: 'ba-h4', text: 'Ist jetzt ein guter Zeitpunkt?' }), h('ul', { class: 'ba-checks', 'data-testid': 'bios-checks' }, checks.map(deps.checkRow))));
  }

  // ---------------------------------------------------------------- Erweitert: Flashback, file, checksum
  if (!simple && !prepared) {
    const fl = f.flashback;
    const adv = h('div', { class: 'bf-adv', 'data-testid': 'bios-flash-adv' });
    if (fl) {
      const cb = checkbox({ checked: st.target === 'flashback', label: 'Für den Flashback-Knopf vorbereiten', desc: fl.possible ? ('Die Datei heißt dann „' + fl.fileName + '“. ' + fl.available) : (fl.available + ' VELOX kennt den Dateinamen für dein Board nicht sicher – dann nimm „' + f.biosFlash.name + '“.'), disabled: !fl.possible, cls: 'bf-target-cb', onChange: (v) => { st.target = v ? 'flashback' : 'bios'; deps.refresh(); } });
      cb.input.setAttribute('data-testid', 'bios-target-flashback');
      adv.appendChild(cb);
    }
    if (f.file) {
      adv.appendChild(h('div', { class: 'ba-tech', 'data-testid': 'bios-flash-file' },
        h('div', {}, h('span', { class: 'muted', text: 'Datei: ' }), h('code', { text: f.file.name + (f.file.size ? ' (' + fmtNumber(f.file.size / 1048576, 1) + ' MB)' : '') })),
        h('div', {}, h('span', { class: 'muted', text: 'Prüfsumme: ' }), h('code', { text: f.file.hasChecksum ? (f.file.hashAlgo || '').toUpperCase() + ' – vom Hersteller, wird vor dem Stick geprüft' : 'der Hersteller nennt keine – VELOX prüft stattdessen, ob die Datei zu deinem Board gehört' })),
        h('div', {}, h('span', { class: 'muted', text: 'Quelle: ' }), h('span', { text: f.sourceConfirmed ? 'offizielle Support-Schnittstelle des Herstellers (von VELOX geprüft)' : 'öffentliche Support-Seite des Herstellers (Aufbau nicht bestätigt – im Zweifel greift der Download-Ordner-Weg)' }))));
    }
    if (adv.childNodes.length) root.appendChild(adv);
  } else if (st.target === 'flashback' && simple) st.target = 'bios';

  // ---------------------------------------------------------------- the one main button
  if (!prepared) {
    const blockers = [];
    if (!f.canPrepare) blockers.push(arr(u.blockers).length ? arr(u.blockers).join(' ') : 'Eine Prüfung ist nicht bestanden.');
    else if (!eligible.length) blockers.push('Erst einen USB-Stick anstecken.');
    else if (!drive()) blockers.push('Wähle den Stick.');
    else if (!st.download && (!f.found || st.handoff)) blockers.push('Erst die BIOS-Datei – ' + handoffText);
    const go = button({ label: 'Stick vorbereiten', icon: 'drive', variant: 'primary', cls: 'btn-brand', disabled: !canGo(), attrs: { 'data-testid': 'bios-flash-go' }, onClick: () => confirmPrepare() });
    root.appendChild(h('div', { class: 'ba-actions' }, go, !canGo() && blockers.length ? h('p', { class: 'ba-blockers', 'data-testid': 'bios-flash-blockers' }, icon('alert', 14), h('span', { text: 'Noch nicht: ' + blockers.join(' ') })) : null));
  } else root.appendChild(renderPrepared(prepared, f, deps));

  root.appendChild(h('p', { class: 'ba-method bf-honest', 'data-testid': 'bios-flash-honest' }, icon('shieldCheck', 15), h('span', { text: f.honest })));
  if (f.rescue) detailBox.appendChild(h('p', { class: 'ba-method', 'data-testid': 'bios-rescue' }, icon('shieldCheck', 15), h('span', {}, h('strong', { text: 'Falls etwas schiefgeht: ' }), f.rescue)));
  if (detailBox !== root) root.appendChild(detailBox);
  return root;

  // ---------------------------------------------------------------- watching (instead of "neu lesen" buttons)
  function watchDownloads() {
    if (st.pollT) return;
    st.pollT = setTimeout(async () => {
      const job = await deps.quiet('bios-download-poll', {});
      st.pollT = 0;
      if (!deps.alive || !deps.alive()) return;
      if (done(job) && job.result.found) { u.flash.downloads = job.result.candidates; st.download = job.result.best.path; st.handoff = null; toast({ type: 'ok', title: 'BIOS-Datei gefunden', text: job.result.best.name + ' – VELOX macht weiter.' }); deps.refresh(); return; }
      if (done(job)) u.flash.downloads = job.result.candidates;
      watchDownloads();
    }, pollMs());
  }
  function watchSticks() {
    if (st.stickT) return;
    st.stickT = setTimeout(async () => {
      const job = await deps.quiet('bios-usb-list', {});
      st.stickT = 0;
      if (!deps.alive || !deps.alive()) return;
      if (done(job)) { u.flash.drives = job.result.drives; if (arr(job.result.drives).some(d => d.eligible)) { deps.refresh(); return; } }
      watchSticks();
    }, pollMs());
  }

  /** VELOX's own download (honest, checksum). A "no" of the vendor turns the card into the hand-off. -> true = the file is there */
  async function fetchFirst() {
    if (st.download) return true;
    st.busy = true; st.fetching = true; deps.refresh();
    let job = null;
    // quietly, with a line in the card (no full-screen progress): it is only a download into VELOX's own folder, nothing on the stick yet
    try { job = await deps.quiet('bios-file-fetch', { token: u.token }); } finally { st.busy = false; st.fetching = false; }
    if (done(job) && job.result.ok) { st.download = job.result.path; st.fetched = job.result; deps.refresh(); return true; }
    if (done(job) && job.result.badChecksum) { toast({ type: 'error', title: 'Datei verworfen', text: job.result.message }); deps.refresh(); return false; }
    if (done(job)) { st.handoff = job.result.handoff || { url: f.supportUrl }; openOfficialPage(ctx, st.handoff.url); deps.refresh(); }
    else deps.refresh();
    return false;
  }

  /** The one confirmation: which stick (letter, name, size), that EVERYTHING on it is erased, a required tick. Nothing starts by itself. */
  async function confirmPrepare() {
    if (!drive()) return;
    if (!(await fetchFirst())) return;
    const d = drive();
    if (!d) return;
    let entry;
    const tick = checkbox({ label: 'Ich weiß: alles auf diesem Stick wird gelöscht.', cls: 'ba-dlg-tick', onChange: (v) => { go.disabled = !v; } });
    tick.input.setAttribute('data-testid', 'bios-stick-ack');
    const go = button({ label: 'Stick löschen und vorbereiten', variant: 'primary', disabled: true, attrs: { 'data-action': 'confirm', 'data-testid': 'bios-stick-confirm' }, onClick: () => entry.close(true) });
    const no = button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-action': 'cancel' }, onClick: () => entry.close(false) });
    const dl = arr(u.flash.downloads).find(x => x.path === st.download);
    const what = st.fetched ? ('BIOS ' + (st.fetched.version || '') + ' (' + st.fetched.name + (st.fetched.hashChecked ? ', Prüfsumme stimmt' : '') + ')') : dl ? ('„' + dl.name + '“' + (dl.origin === 'velox' ? '' : ' aus deinem Download-Ordner')) : 'die BIOS-Datei';
    const body = h('div', { class: 'stack-12' },
      h('div', { class: 'bf-stickbox', 'data-testid': 'bios-stick-summary' },
        icon('drive', 28),
        h('div', {}, h('strong', { class: 'bf-stickbox-name', text: d.letter + ' ' + (d.label || 'USB-Stick') }), h('span', { class: 'muted', text: d.sizeText + (d.fs ? ' · ' + d.fs : '') }))),
      h('p', { class: 'ba-dlg-warn' }, icon('alert', 14), h('span', { text: f.stickWarning })),
      h('p', { class: 'muted', text: 'Danach legt VELOX ' + what + ' auf den Stick' + (st.target === 'flashback' ? ' – umbenannt für den Flashback-Knopf („' + f.flashbackName + '“)' : '') + '. Geflasht wird noch nichts.' }),
      tick);
    entry = dialog({ title: 'Diesen Stick löschen?', icon: 'alert', tone: 'error', text: 'VELOX formatiert den Stick als FAT32. Das geht nicht rückgängig.', body, footer: [no, go], wide: true });
    if (!(await entry.done.then(Boolean))) return;
    st.busy = true; deps.refresh();
    // the file is already here (VELOX's own folder or the Download folder): the stick step only copies it, it does not download again
    const params = { confirm: true, acknowledged: true, drive: d.letter, serial: d.serial, source: 'downloads', target: st.target, downloadPath: st.download };
    let job = null;
    try { job = await ctx.runJob('bios-usb-prepare', params, {}); } finally { st.busy = false; }
    if (done(job)) {
      const r = job.result;
      if (r.blocked) { toast({ type: 'warn', title: 'Nicht vorbereitet', text: arr(r.blockers)[0] || r.message }); await deps.recheckUpdate(); return; }
      if (r.ok) { st.prepared = r; toast({ type: 'ok', title: 'Stick ist fertig', text: 'Als Nächstes: Neustart ins BIOS.' }); await deps.loadPending(); }
    }
    deps.refresh();
  }
}

function renderPrepared(p, f, deps) {
  return h('div', { class: 'bf-done', 'data-testid': 'bios-stick-done' },
    h('div', { class: 'ba-note is-ok' }, icon('checkCircle', 16), h('p', { text: p.message })),
    h('div', { class: 'bf-keys-box' },
      h('h4', { class: 'ba-h4', text: 'Im BIOS: ' + p.biosFlash.name }),
      p.target === 'flashback' && p.flashback
        ? h('ol', { class: 'bf-keys', 'data-testid': 'bios-flash-keys' }, arr(p.flashback.steps).map(s => h('li', { text: s })))
        : h('ol', { class: 'bf-keys', 'data-testid': 'bios-flash-keys' }, arr(p.biosFlash.steps).map(s => h('li', { text: s })))),
    h('div', { class: 'ba-actions' },
      p.target === 'flashback'
        ? h('p', { class: 'ba-fine' }, icon('info', 13), h('span', { text: 'Mit dem Flashback-Knopf startest du den PC nicht neu: ausschalten, Stick in den markierten Anschluss, Knopf drücken.' }))
        : button({ label: 'Neustart ins BIOS', icon: 'restart', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'bios-flash-reboot' }, onClick: async () => { const ok = await rebootIntoBios(deps.ctx, { vendorName: f.vendorName, flashName: p.biosFlash.name, keys: p.biosFlash.steps, bitlocker: p.bitlockerPaused }); if (ok && deps.ctx.mode.simulate && deps.afterRestart) await deps.afterRestart(); else if (ok) deps.refresh(); } }),
      button({ label: 'Anderen Stick wählen', variant: 'ghost', size: 'sm', attrs: { 'data-testid': 'bios-flash-again' }, onClick: () => { deps.S.flash.prepared = null; deps.refresh(); } })),
    p.fromVersion ? h('p', { class: 'ba-fine' }, icon('info', 13), h('span', { text: 'Danach prüft VELOX selbst, ob aus ' + p.fromVersion + ' die neue Version geworden ist' + (p.expectedVersion ? ' (' + p.expectedVersion + ')' : '') + '.' })) : null);
}

/** Weg A: the vendor's own Windows program. Opened, never remote-controlled. */
function renderTools(f, tools, deps) {
  const box = h('div', { class: 'bf-tools', 'data-testid': 'bios-tools' });
  box.appendChild(h('p', { class: 'ba-desc', text: f.ways.find(w => w.id === 'tool').text || '' }));
  for (const t of tools) {
    const open = button({ label: t.name + ' öffnen', icon: 'external', variant: t.installed ? 'primary' : 'secondary', disabled: !t.installed || !t.openable, attrs: { 'data-testid': 'bios-tool-open-' + t.id }, onClick: async () => {
      const job = await deps.ctx.runJob('bios-tool-open', { tool: t.id }, {});
      if (done(job)) toast({ type: 'ok', title: job.result.name + ' ist geöffnet', text: 'VELOX bedient es nicht – folge dort dem Hinweis.' });
    } });
    box.appendChild(h('div', { class: 'bf-tool', 'data-tool': t.id, 'data-installed': String(!!t.installed) },
      h('div', { class: 'bf-tool-head' }, h('strong', { text: t.name }), badge(t.installed ? 'installiert' : 'nicht installiert', t.installed ? 'ok' : 'neutral')),
      t.installed ? h('p', { class: 'ba-fine' }, icon('info', 13), h('span', { text: 'Wo klicken: ' + t.where })) : h('p', { class: 'ba-fine' }, icon('info', 13), h('span', { text: 'VELOX installiert so etwas nicht selbst. Der USB-Stick braucht kein Zusatzprogramm.' })),
      open));
  }
  box.appendChild(h('p', { class: 'ba-method bf-honest', 'data-testid': 'bios-flash-honest' }, icon('shieldCheck', 15), h('span', { text: f.honest })));
  return box;
}
