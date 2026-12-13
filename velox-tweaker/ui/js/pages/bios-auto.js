// BIOS-Automatik (VELOX 4, step D): the three blocks of the BIOS-Check page that DO something - a component of
// the page "bios" (data/register.json ui.components), never a page of its own.
//   1. the pending line  "2 Änderungen warten auf den Neustart" + the result of the automatic re-check afterwards
//   2. the settings card "VELOX kann das für dich einstellen" - only for Dell / HP / Lenovo (official vendor interface);
//      every other board gets the honest "das stellst du im BIOS selbst ein" text (readOnlyText of the backend)
//   3. the update card   "BIOS-Update" - version, official source, plain-language changelog, the safety checks, and
//      "Jetzt aktualisieren" ONLY when every check passes, behind a warning dialog with a required tick; boards without
//      an official interface get the shortest safe guided path instead
// 4. (VELOX 4.1) ASUS / MSI / Gigabyte / ASRock: the update card shows the stick way (bios-flash.js) and the BIOS plan card (bios-plan.js) sits under
//    the settings card - one list of all goals with the menu path of the vendor
// 4.2.3: the BIOS has its own area with two tabs. part 'check' (BIOS-Check): pending line, one-click card, settings, plan, and only ONE line about the
// update (updateLineEl, a link to the other tab). part 'update' (BIOS-Update): the pending line and the update card.
// Backend: jobs bios-settings / bios-settings-apply / bios-settings-revert / bios-recheck / bios-update-check /
// bios-update-apply, routes GET /api/bios/pending and /api/bios/capabilities (core/BiosVendor*.ps1, core/BiosUpdate*.ps1).
// Simple view: what and one button. "Erweitert" adds the names the BIOS uses, the checksum, the source address and the
// vendor's own (English) changelog. Nothing here ever stores a BIOS password - it lives in one input until the job starts.
import { icon } from '../icons.js';
import { request } from '../api.js';
import { h, clear, append, button, badge, riskBadge, toast, dialog, checkbox, spinner, skeleton, plural } from '../ui.js';
import { mountBiosPlan } from './bios-plan.js';
import { renderFlash, rebootIntoBios } from './bios-flash.js';
import { mountBiosOneClick } from './bios-oneclick.js';   // VELOX 4.2: "Alles vorbereiten" (one click, needs Claude Code + the analysis)
import { ccGuard } from './settings-ai.js';   // VELOX 4.1: everything automatic here needs Claude Code (core/AiGate.ps1); the plan / guide way stays free

const fmtDateDe = (iso) => { const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(iso || '')); return m ? m[3] + '.' + m[2] + '.' + m[1] : ''; };
const firstSentence = (text) => { const t = String(text || '').replace(/\s+/g, ' ').trim(); const m = t.match(/^.*?[.!?](?=\s|$)/); return (m ? m[0] : t).trim(); };
const STATE_ICON = { ok: 'checkCircle', info: 'info', warn: 'warn', fail: 'alert' };

export function mountBiosAuto(ctx, { getFacts, onFactsChanged, reboot, showQr, printList, part = 'check', onChange }) {
  const S = ctx.cache.biosAuto || (ctx.cache.biosAuto = { caps: null, pending: null, plan: null, recheck: null, applied: null, upd: null, updApplied: null, hideRecheck: false });
  let alive = true;
  let busy = false;

  const pendingEl = h('section', { class: 'card ba-pending', 'data-testid': 'bios-pending', 'aria-label': 'Wartet auf den Neustart', hidden: true });
  const settingsEl = h('section', { class: 'card ba-card', 'data-testid': 'bios-settings', 'aria-label': 'BIOS-Einstellungen von VELOX setzen lassen', hidden: true });
  const updateEl = h('section', { class: 'card ba-card', 'data-testid': 'bios-update', 'aria-label': 'BIOS-Update', hidden: true });
  // BIOS-Check: the update in one line (the card itself is on the tab "BIOS-Update")
  const updateLineEl = h('p', { class: 'ba-upd-line', 'data-testid': 'bios-update-line', hidden: true });
  const isUpdatePart = part === 'update';
  const el = pendingEl;   // "is the page still there?" is asked on the first block
  // ASUS / MSI / Gigabyte / ASRock (VELOX 4.1): the BIOS plan (one list with the menu paths) and the stick flow of the update card
  const plan = mountBiosPlan(ctx, { quiet: (t, p) => quiet(t, p), alive: () => alive && el.isConnected, exclude: () => (oneclick ? oneclick.goalIds() : null), onChange: () => onChange && onChange(),
    canUpdate: () => !!(S.caps && (S.caps.boardFlash || S.caps.settingsWritable)), openUpdate: () => ctx.navigate('bios-update') });

  // VELOX 4.2: the one-click card; created after quiet() / recheck() below exist (function declarations are hoisted)
  // set in two steps: while the card is built it already asks the plan to re-render, and the plan asks back which goals the card lists
  let oneclick = null;
  oneclick = isUpdatePart ? null : mountBiosOneClick(ctx, { quiet: (t, p) => quiet(t, p), alive: () => alive && el.isConnected, caps: () => S.caps, afterRestart: async () => { await recheck(true); }, onChange: () => { plan.render(); renderSettings(); if (onChange) onChange(); } });
  // what the card reported while it was being built reached a plan that could not ask it yet (oneclick was still null): once more, now it can
  if (oneclick && plan.state.plan) plan.render();

  // ---------------------------------------------------------------- jobs that run quietly behind the page
  /** Waits until VELOX is idle, then runs the job without the overlay. null = it did not run. */
  function quiet(type, params, onUpdate) {
    // several quiet callers wait for the same idle moment (the analysis card, the plan, the one-click card ...): the first one starts its job, the others are told "busy"
    // (null) - they wait for the next idle moment instead of giving up, so no block of the page stays empty
    const once = () => new Promise((resolve) => {
      ctx.whenIdle(async () => {
        if (!alive || !el.isConnected) { resolve(null); return; }
        resolve(await ctx.runJob(type, params || {}, { overlay: false, quiet: true, quietBusy: true, onUpdate }));
      });
    });
    return (async () => {
      for (let i = 0; i < 12; i++) {
        const j = await once();
        if (j || !alive || !el.isConnected) return j;
        await new Promise((r) => setTimeout(r, 150 + i * 100));
      }
      return null;
    })();
  }
  const done = (job) => !!job && job.status === 'done' && !!job.result;
  /** A list from the backend: one entry may arrive as the entry itself, none as null. */
  const arr = (x) => Array.isArray(x) ? x : (x === null || x === undefined ? [] : [x]);

  // ---------------------------------------------------------------- 1. pending line + re-check
  function renderPending() {
    clear(pendingEl);
    const p = S.pending || { count: 0, items: [] };
    const rc = S.recheck;
    const lines = [];
    if (rc && !S.hideRecheck) {
      for (const it of arr(rc.items)) lines.push({ state: it.state, text: it.text, goal: it.goal });
      if (rc.update && rc.update.text) lines.push({ state: rc.update.state === 'verified' ? 'done' : rc.update.state, text: rc.update.text, goal: 'bios-update' });
    }
    const waiting = lines.filter(l => l.state === 'waiting').length || (!rc ? (p.count || 0) : 0);
    pendingEl.hidden = !(lines.length || p.count);
    if (pendingEl.hidden) return;
    const doneN = lines.filter(l => l.state === 'done').length;
    const failN = lines.filter(l => l.state === 'failed').length;
    const tone = failN ? 'is-fail' : waiting ? 'is-wait' : 'is-done';
    pendingEl.className = 'card ba-pending ' + tone;
    const stickOnly = !lines.length && !arr(p.items).length && !!p.update && p.update.method === 'usb-stick';
    const title = stickOnly ? 'Der Stick ist fertig – jetzt im BIOS flashen' : waiting ? plural(waiting, 'Änderung wartet', 'Änderungen warten') + ' auf den Neustart' : failN ? 'Nach dem Neustart: nicht alles hat geklappt' : 'Nach dem Neustart: ' + (doneN === 1 ? 'das gilt jetzt' : 'das gilt jetzt');
    const sub = stickOnly ? 'Starte neu ins BIOS und flashe dort mit dem Werkzeug deines Herstellers (der Stick bleibt stecken). Danach liest VELOX die Version selbst noch einmal.' : waiting ? 'Starte den PC neu – Neustart, nicht Herunterfahren. Danach liest VELOX das BIOS selbst noch einmal und sagt dir, was jetzt gilt.' : '';
    const head = h('div', { class: 'ba-pend-head' },
      h('span', { class: 'ba-pend-icon' }, icon(waiting ? 'clock' : failN ? 'alert' : 'checkCircle', 20)),
      h('div', { class: 'ba-pend-text' }, h('strong', { 'data-testid': 'bios-pending-title', text: title }), sub ? h('p', { text: sub }) : null),
      h('div', { class: 'ba-pend-actions' },
        stickOnly ? button({ label: 'Neustart ins BIOS', icon: 'restart', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'bios-pending-bios-reboot' }, onClick: () => (reboot ? reboot() : null) }) : null,
        waiting && !stickOnly ? button({ label: 'Jetzt neu starten', icon: 'restart', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'bios-restart' }, onClick: () => restartNow() }) : null,
        !waiting ? button({ label: 'Ausblenden', variant: 'ghost', size: 'sm', attrs: { 'data-testid': 'bios-pending-hide' }, onClick: () => { S.hideRecheck = true; renderPending(); } }) : null));
    pendingEl.appendChild(head);
    if (lines.length) {
      pendingEl.appendChild(h('ul', { class: 'ba-lines', 'data-testid': 'bios-recheck-lines' }, lines.map(l =>
        h('li', { class: 'ba-line is-' + l.state, 'data-state': l.state, 'data-goal': l.goal },
          icon(l.state === 'done' ? 'checkCircle' : l.state === 'failed' ? 'alert' : 'clock', 16), h('span', { text: l.text })))));
    } else if (arr(p.items).length) {
      pendingEl.appendChild(h('ul', { class: 'ba-lines' }, arr(p.items).map(i => h('li', { class: 'ba-line is-waiting' }, icon('clock', 16), h('span', { text: i.title + ': ' + (i.from || '–') + ' → ' + (i.to || '–') })))));
      if (p.update) pendingEl.appendChild(h('ul', { class: 'ba-lines' }, h('li', { class: 'ba-line is-waiting' }, icon('clock', 16), h('span', { text: 'BIOS-Update von ' + (p.update.fromVersion || '–') + ' auf ' + (p.update.expectedVersion || 'die neue Version') + ' wartet auf den Neustart.' }))));
    } else if (p.update) {
      pendingEl.appendChild(h('ul', { class: 'ba-lines' }, h('li', { class: 'ba-line is-waiting' }, icon('clock', 16), h('span', { text: 'BIOS-Update von ' + (p.update.fromVersion || '–') + ' auf ' + (p.update.expectedVersion || 'die neue Version') + ' wartet auf den Neustart.' }))));
    }
  }

  /** Restart (asks first). In the Testmodus the restart is only logged, so the re-check is told "the PC was restarted". */
  async function restartNow() {
    if (!(await confirmRestart())) return;
    const job = await ctx.runJob('reboot', {}, {});
    if (job && job.status === 'done' && ctx.mode.simulate && alive) { S.updApplied = null; await recheck(true); }
  }
  function confirmRestart() {
    let entry;
    const go = button({ label: 'Jetzt neu starten', variant: 'primary', attrs: { 'data-action': 'confirm' }, onClick: () => entry.close(true) });
    const no = button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-action': 'cancel' }, onClick: () => entry.close(false) });
    entry = dialog({ title: 'PC jetzt neu starten?', icon: 'restart', text: 'Speichere vorher alles, was offen ist. Windows startet 10 Sekunden nach dem Bestätigen neu – ein normaler Neustart, kein Herunterfahren.' + (ctx.mode.simulate ? ' Im Testmodus wird der Neustart nur protokolliert.' : ''), footer: [no, go] });
    return entry.done.then(Boolean);
  }

  async function loadPending() {
    try { S.pending = await request('GET', '/api/bios/pending', undefined, { quietNetwork: true, timeout: 6000 }); } catch { S.pending = S.pending || { count: 0, items: [] }; }
    try { S.caps = await request('GET', '/api/bios/capabilities', undefined, { quietNetwork: true, timeout: 8000 }); } catch { S.caps = S.caps || null; }
    renderPending();
  }

  async function recheck(simulateReboot) {
    const job = await quiet('bios-recheck', simulateReboot ? { simulateReboot: true } : {});
    if (done(job) && job.result.checked) { S.recheck = job.result; S.hideRecheck = false; ctx.emit && ctx.emit('bios-recheck'); await loadPending(); renderSettings(); renderUpdate(); ctx.refreshState && ctx.refreshState(); if (onFactsChanged) onFactsChanged(); if (S.caps && S.caps.boardFlash) { S.upd = null; if (S.flash) { S.flash.prepared = null; S.flash.fetched = null; S.flash.download = ''; S.flash.handoff = null; } if (!isUpdatePart) { plan.reset(); plan.start(); } checkUpdate(false); } }
    renderPending();
  }

  // ---------------------------------------------------------------- 2. settings
  const goalSel = new Set();
  function renderSettings() {
    clear(settingsEl);
    const caps = S.caps;
    // ASUS / MSI / Gigabyte / ASRock: the plan says it (honest text + menu paths) - no second card that says "you do it in the BIOS"
    if (!caps || isUpdatePart || (!caps.settingsWritable && caps.boardFlash)) { settingsEl.hidden = true; return; }
    const simple = ctx.isSimple();
    // "Alles vorbereiten" (Claude Code) already sets these goals in one pass - the simple view does not list them twice
    if (simple && caps.settingsWritable && oneclick && oneclick.active()) { settingsEl.hidden = true; return; }
    settingsEl.hidden = false;
    if (!caps.settingsWritable) {
      // honest: no official Windows interface for this board
      settingsEl.className = 'card ba-card is-readonly';
      append(settingsEl,
        h('div', { class: 'ba-head' }, h('span', { class: 'ba-head-icon' }, icon('lock', 18)), h('div', { class: 'ba-head-text' }, h('h3', { class: 'ba-title', text: 'Das stellst du im BIOS selbst ein' }), h('p', { class: 'ba-desc', 'data-testid': 'bios-readonly-text', text: caps.readOnlyText || '' }))));
      return;
    }
    settingsEl.className = 'card ba-card';
    const plan = S.plan && S.plan.plan;
    const head = h('div', { class: 'ba-head' },
      h('span', { class: 'ba-head-icon' }, icon('bolt', 18)),
      h('div', { class: 'ba-head-text' }, h('h3', { class: 'ba-title', text: 'VELOX kann das für dich einstellen' }),
        h('p', { class: 'ba-desc', text: 'Über die offizielle Schnittstelle von ' + (caps.vendorName || 'deinem Hersteller') + '. Nichts geschieht ohne dein Bestätigen, jede Änderung lässt sich zurücksetzen und wirkt erst nach dem Neustart.' })));
    settingsEl.appendChild(head);
    if (!plan) { settingsEl.appendChild(skeleton(3)); return; }
    if (!plan.writable) {
      settingsEl.appendChild(h('div', { class: 'ba-note is-info', 'data-testid': 'bios-settings-unavailable' }, icon('info', 16), h('div', {},
        h('p', { text: plan.unavailableReason || 'Die Herstellerschnittstelle ist auf diesem PC nicht verfügbar.' }),
        plan.installUrl ? h('a', { class: 'btn btn-secondary btn-sm', href: plan.installUrl, target: '_blank', rel: 'noopener noreferrer' }, icon('external', 15), h('span', { class: 'btn-label', text: 'Offizielle Seite des Herstellers' })) : null)));
      return;
    }
    const goals = arr(plan.goals);
    const apply = goals.filter(g => g.canApply);
    const manual = goals.filter(g => !g.canApply);
    if (!goals.length) {
      settingsEl.appendChild(h('div', { class: 'ba-note is-ok' }, icon('checkCircle', 16), h('p', { text: 'Hier ist nichts offen – die Einstellungen, die VELOX für dich setzen könnte, passen schon.' })));
    }
    if (S.applied && S.applied.ok) renderApplied();
    if (apply.length) {
      const buildApply = () => {
        const wrap = h('div', { class: 'ba-apply' });
      const list = h('div', { class: 'ba-goals', 'data-testid': 'bios-goals' });
      for (const g of apply) {
        if (!goalSel.has('init:' + g.id)) { goalSel.add('init:' + g.id); goalSel.add(g.id); }
        const cb = checkbox({ checked: goalSel.has(g.id), label: g.title, desc: firstSentence(g.why), cls: 'ba-goal-cb', onChange: (v) => { if (v) goalSel.add(g.id); else goalSel.delete(g.id); updateBtn(); } });
        cb.input.setAttribute('data-testid', 'bios-goal-' + g.id);
        const row = h('div', { class: 'ba-goal', 'data-goal': g.id, 'data-risk': g.risk }, cb, h('div', { class: 'ba-goal-meta' }, riskBadge(g.risk),
          !simple && g.attribute ? h('code', { class: 'ba-attr', title: 'So heißt die Einstellung in deinem BIOS', text: g.attribute.name + ': ' + g.attribute.current + ' → ' + g.attribute.target }) : null,
          !simple && !g.documented ? badge('modellabhängig', 'neutral', 'info') : null));
        list.appendChild(row);
      }
      wrap.appendChild(list);
      const btn = button({ label: 'Auswahl einstellen', icon: 'check', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'bios-apply' }, onClick: () => confirmApply(plan, apply) });
      const rb = !plan.passwordSet ? null : h('p', { class: 'ba-fine' }, icon('lock', 13), h('span', { text: 'Dein BIOS hat ein Passwort. VELOX fragt danach und speichert es nirgends.' }));
      wrap.appendChild(h('div', { class: 'ba-actions' }, btn, rb));
      settingsEl._btn = btn;
      updateBtn();
        return wrap;
      };
      // without Claude Code the goals are listed, not set: the BIOS-Plan below leads through them by hand
      const lockedList = () => h('details', { class: 'ba-manual', 'data-testid': 'bios-locked-goals' },
        h('summary', { text: apply.length === 1 ? '1 Punkt, den VELOX mit Claude Code für dich setzen kann' : apply.length + ' Punkte, die VELOX mit Claude Code für dich setzen kann' }),
        h('ul', {}, apply.map(g => h('li', { 'data-goal': g.id }, h('strong', { text: g.title }), h('span', { text: ' – ' + firstSentence(g.why) })))));
      settingsEl.appendChild(ccGuard(ctx, { feature: 'bios', compact: true, title: 'Mit Claude Code freischalten',
        why: 'Auf deinem PC kann VELOX BIOS-Einstellungen über die Herstellerschnittstelle selbst setzen. Dafür analysiert Claude Code zuerst dein BIOS und legt die passende Methode fest.',
        free: 'Frei: dein BIOS-Plan Schritt für Schritt (Menüpfade, Neustart ins BIOS, Drucken, aufs Handy, Prüfung nach dem Neustart).', unlocked: buildApply, locked: lockedList }));
    }
    if (manual.length) {
      settingsEl.appendChild(h('details', { class: 'ba-manual', 'data-testid': 'bios-manual' },
        h('summary', { text: manual.length === 1 ? '1 Punkt stellst du selbst im BIOS ein' : manual.length + ' Punkte stellst du selbst im BIOS ein' }),
        h('ul', {}, manual.map(g => h('li', { 'data-goal': g.id }, h('strong', { text: g.title }), h('span', { text: ' – ' + g.reason }))))));
    }
    if (!simple && plan.interface) settingsEl.appendChild(h('p', { class: 'ba-fine' }, icon('info', 13), h('span', { text: 'Schnittstelle: ' + plan.interface.name + (plan.interface.simulated ? ' (Testmodus)' : '') })));
  }
  function updateBtn() {
    const b = settingsEl._btn;
    if (!b) return;
    const n = (b.closest('.ba-apply') || settingsEl).querySelectorAll('.ba-goal input:checked').length;
    b.disabled = n === 0 || busy;
    const lab = b.querySelector('.btn-label');
    if (lab) lab.textContent = n === 1 ? '1 Einstellung setzen' : n + ' Einstellungen setzen';
  }

  function renderApplied() {
    const a = S.applied;
    const box = h('div', { class: 'ba-applied', 'data-testid': 'bios-applied' },
      h('div', { class: 'ba-applied-head' }, icon('checkCircle', 18), h('strong', { text: 'Eingestellt – wirkt nach dem Neustart' })),
      h('ul', { class: 'ba-lines' }, arr(a.results).map(r => h('li', { class: 'ba-line is-' + (r.ok ? 'done' : 'failed'), 'data-goal': r.goal }, icon(r.ok ? 'checkCircle' : 'alert', 16),
        h('span', { text: r.ok ? r.title + ': ' + (r.before || '–') + ' → ' + (r.after || '–') : r.title + ' ging nicht: ' + (r.message || 'das BIOS hat abgelehnt') })))),
      a.bitlockerPaused ? h('p', { class: 'ba-fine' }, icon('key', 13), h('span', { text: 'BitLocker ist für den nächsten Neustart pausiert und schaltet sich danach von selbst wieder ein.' })) : null,
      h('div', { class: 'ba-actions' },
        // undo is never locked (core/AiGate.ps1: bios-settings-revert is free) - no Claude Code needed to take a change back
        button({ label: 'Rückgängig', icon: 'undo', variant: 'secondary', attrs: { 'data-testid': 'bios-revert' }, onClick: () => revert() })));
    settingsEl.appendChild(box);
  }

  function pwInput() {
    return h('input', { class: 'input mono', type: 'password', autocomplete: 'off', spellcheck: 'false', 'aria-label': 'BIOS-Passwort', 'data-testid': 'bios-pw', placeholder: 'BIOS-Passwort' });
  }

  /** The one confirmation for all ticked settings: what changes, the risk notes, BitLocker, the password. */
  async function confirmApply(plan, apply, needPw) {
    const chosen = apply.filter(g => goalSel.has(g.id));
    if (!chosen.length) return;
    const facts = (getFacts && getFacts()) || {};
    const bl = (facts.bitlocker || {}).state;
    const needBl = chosen.some(g => g.bitlocker === 'suspend') && bl === 'on';
    let pause = true;
    const pw = pwInput();
    const askPw = plan.passwordSet === true || needPw;
    const body = h('div', { class: 'stack-12' },
      h('ul', { class: 'ba-dlg-list' }, chosen.map(g => h('li', { 'data-goal': g.id }, h('div', { class: 'ba-dlg-row' }, h('strong', { text: g.title }), riskBadge(g.risk)),
        h('span', { class: 'muted', text: g.attribute.current + ' → ' + g.attribute.target + (ctx.isSimple() ? '' : ' (' + g.attribute.name + ')') }),
        g.warn ? h('p', { class: 'ba-dlg-warn', text: g.warn }) : null))),
      needBl ? checkbox({ checked: true, label: 'BitLocker für den Neustart pausieren (empfohlen)', desc: 'Sonst fragt Windows vielleicht nach dem 48-stelligen Wiederherstellungsschlüssel (aka.ms/myrecoverykey). Danach schaltet es sich von selbst wieder ein.', onChange: (v) => { pause = v; }, cls: 'ba-dlg-pause' }) : null,
      askPw ? h('label', { class: 'ba-dlg-pw' }, h('span', { class: 'field-label', text: needPw ? 'Das BIOS-Passwort war falsch oder fehlt' : 'Dein BIOS hat ein Passwort' }), pw, h('span', { class: 'fine', text: 'Es wird nur für diesen einen Vorgang an das BIOS gegeben – VELOX speichert es nirgends.' })) : null,
      h('p', { class: 'muted', text: 'Die Änderung wirkt erst nach einem Neustart. Mit „Rückgängig“ setzt VELOX die alten Werte zurück.' }));
    let entry;
    const go = button({ label: 'Jetzt einstellen', variant: 'primary', attrs: { 'data-action': 'confirm', 'data-testid': 'bios-apply-confirm' }, onClick: () => entry.close(true) });
    const no = button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-action': 'cancel' }, onClick: () => entry.close(false) });
    entry = dialog({ title: chosen.length === 1 ? 'Diese BIOS-Einstellung setzen?' : chosen.length + ' BIOS-Einstellungen setzen?', icon: 'bolt', text: 'VELOX ändert das über die offizielle Schnittstelle von ' + (S.caps ? S.caps.vendorName : 'deinem Hersteller') + '.', body, footer: [no, go] });
    const ok = await entry.done.then(Boolean);
    if (!ok) { pw.value = ''; return; }
    busy = true; updateBtn();
    const params = { goals: chosen.map(g => g.id), confirm: true, suspendBitLocker: needBl ? pause : false };
    if (askPw && pw.value) params.password = pw.value;
    pw.value = '';
    let job = null;
    try { job = await ctx.runJob('bios-settings-apply', params, {}); } finally { busy = false; }
    params.password = undefined;
    if (!alive || !el.isConnected) return;
    if (done(job)) {
      const r = job.result;
      if (r.needsPassword) { toast({ type: 'warn', title: 'BIOS-Passwort nötig', text: r.message }); await confirmApply(plan, apply, true); return; }
      S.applied = r;
      if (r.ok) toast({ type: 'ok', title: 'Eingestellt', text: 'Starte den PC neu, dann prüft VELOX, was jetzt gilt.' });
      else toast({ type: 'warn', title: 'Nichts geändert', text: arr(r.results).map(x => x.message).filter(Boolean)[0] || 'Das BIOS hat die Änderung abgelehnt.' });
      chosen.forEach(g => goalSel.delete(g.id));
      await loadPending();
      await loadSettings(true);
    }
  }

  async function revert() {
    const a = S.applied;
    if (!a || !a.backupId) return;
    const plan = S.plan && S.plan.plan;
    let password = '';
    if (plan && plan.passwordSet === true) {
      const pw = pwInput();
      let entry;
      const go = button({ label: 'Zurücksetzen', variant: 'primary', attrs: { 'data-action': 'confirm' }, onClick: () => entry.close(true) });
      const no = button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-action': 'cancel' }, onClick: () => entry.close(false) });
      entry = dialog({ title: 'Einstellungen zurücksetzen?', icon: 'undo', text: 'Dein BIOS hat ein Passwort. VELOX gibt es nur für diesen Vorgang weiter und speichert es nirgends.', body: pw, footer: [no, go] });
      if (!(await entry.done.then(Boolean))) { pw.value = ''; return; }
      password = pw.value; pw.value = '';
    }
    const params = { backupId: a.backupId };
    if (password) params.password = password;
    const job = await ctx.runJob('bios-settings-revert', params, {});
    if (done(job) && job.result.ok) {
      S.applied = null; S.recheck = null;
      toast({ type: 'ok', title: 'Zurückgesetzt', text: 'Die alten Werte sind vorgemerkt und gelten nach dem nächsten Neustart.' });
      await loadPending();
      await loadSettings(true);
    } else if (done(job)) toast({ type: 'warn', title: 'Nicht alles ließ sich zurücksetzen', text: arr(job.result.results).map(x => x.message).filter(Boolean)[0] || '' });
  }

  async function loadSettings(refresh) {
    if (!S.caps || !S.caps.settingsWritable) { renderSettings(); return; }
    if (!refresh || !S.plan) { renderSettings(); }
    const job = await quiet('bios-settings', {});
    if (done(job)) { S.plan = job.result; if (job.result.pending) S.pending = job.result.pending; }
    renderPending(); renderSettings();
  }

  // ---------------------------------------------------------------- 3. update
  function checkRow(c) {
    return h('li', { class: 'ba-check is-' + c.state, 'data-check': c.id, 'data-state': c.state },
      h('span', { class: 'ba-check-icon' }, icon(STATE_ICON[c.state] || 'info', 16)),
      h('div', { class: 'ba-check-text' }, h('strong', { text: c.label }), h('p', { text: c.detail }), c.state === 'fail' && c.fix ? h('p', { class: 'ba-check-fix', text: c.fix }) : null));
  }

  function renderUpdateLine() {
    clear(updateLineEl);
    const u = S.upd;
    const caps = S.caps;
    if (!caps || !(caps.settingsWritable || caps.boardFlash) || (!u && !S.updChecking)) { updateLineEl.hidden = true; return; }
    updateLineEl.hidden = false;
    const go = h('a', { class: 'ba-link', href: '#/bios-update', 'data-testid': 'bios-update-link', onClick: (e) => { e.preventDefault(); ctx.navigate('bios-update'); } }, h('span', { text: 'BIOS-Update öffnen' }), icon('arrowRight', 14));
    let txt;
    if (S.updChecking || !u) txt = 'BIOS-Update: VELOX fragt die offizielle Quelle …';
    else if (u.status === 'up-to-date') txt = 'BIOS-Update: dein BIOS ist aktuell' + (u.current && u.current.version ? ' (' + u.current.version + ')' : '') + '.';
    else if (u.status === 'update-available') txt = 'BIOS-Update: ' + ((u.latest && u.latest.version) ? 'Version ' + u.latest.version + ' ist da' : 'eine neue Version ist da') + (oneclick && oneclick.active() && oneclick.state.plan && oneclick.state.plan.needsStick ? ' – „Alles vorbereiten“ holt sie mit.' : '.');
    else txt = 'BIOS-Update: ' + (u.flash && u.flash.enabled ? 'die neueste Datei holst du mit einem Klick auf der Seite des Herstellers – VELOX macht den Rest.' : 'so geht es am sichersten.');
    updateLineEl.dataset.status = u ? u.status : 'checking';
    append(updateLineEl, icon(u && u.status === 'up-to-date' ? 'checkCircle' : 'chip', 15), h('span', { text: ' ' + txt + ' ' }), go);
  }

  function renderUpdate() {
    clear(updateEl);
    const caps = S.caps;
    if (!isUpdatePart) { updateEl.hidden = true; renderUpdateLine(); return; }
    if (!caps) { updateEl.hidden = true; return; }
    updateEl.hidden = false;
    const simple = ctx.isSimple();
    const u = S.upd;
    const head = (title, desc, ...acts) => h('div', { class: 'ba-head' }, h('span', { class: 'ba-head-icon' }, icon('chip', 18)), h('div', { class: 'ba-head-text' }, h('h3', { class: 'ba-title', text: title }), desc ? h('p', { class: 'ba-desc', text: desc }) : null), h('div', { class: 'ba-head-actions' }, ...acts));
    if (S.updChecking) {
      append(updateEl, head('BIOS-Update', 'VELOX fragt die offizielle Quelle deines Herstellers …'), h('div', { class: 'ba-checking', 'data-testid': 'bios-update-checking' }, spinner(14), h('span', { text: S.updStep || 'Prüfe …' })));
      return;
    }
    if (S.updApplied) { renderUpdateApplied(head); return; }
    if (!u) {
      append(updateEl, head('BIOS-Update', 'Ein neues BIOS bringt oft Fehlerbehebungen und Sicherheits-Updates. VELOX sucht nur bei den offiziellen Quellen des Herstellers.', button({ label: 'Nach Update suchen', icon: 'search', variant: 'secondary', attrs: { 'data-testid': 'bios-update-check' }, onClick: () => checkUpdate(true) })));
      return;
    }
    const cur = u.current || {};
    const lat = u.latest || {};
    // the source is asked by itself when the page opens and after every restart; asking again by hand is a detail for "Erweitert"
    const recheckBtn = simple ? null : button({ label: 'Erneut prüfen', icon: 'refresh', variant: 'ghost', size: 'sm', attrs: { 'data-testid': 'bios-update-recheck' }, onClick: () => checkUpdate(true) });
    const status = u.status;
    if (status === 'up-to-date') {
      append(updateEl, head('BIOS-Update', null, recheckBtn), h('div', { class: 'ba-note is-ok', 'data-testid': 'bios-update-status', 'data-status': status }, icon('checkCircle', 16),
        h('p', {}, h('strong', { text: 'Dein BIOS ist aktuell.' }), ' Version ', h('span', { class: 'mono', text: cur.version || '–' }), cur.date ? ' vom ' + fmtDateDe(cur.date) : '', '. Quelle: ', u.source && u.source.name ? u.source.name : 'Hersteller', '.')));
      return;
    }
    if (status === 'update-available') {
      const critical = lat.critical;
      const box = h('div', { class: 'ba-versions', 'data-testid': 'bios-update-status', 'data-status': status },
        h('div', { class: 'ba-ver' }, h('span', { class: 'ba-ver-label', text: 'Jetzt' }), h('span', { class: 'ba-ver-num mono', text: cur.version || '–' }), h('span', { class: 'muted', text: cur.date ? fmtDateDe(cur.date) : '' })),
        h('span', { class: 'ba-ver-arrow', 'aria-hidden': 'true' }, icon('arrowRight', 18)),
        h('div', { class: 'ba-ver is-new' }, h('span', { class: 'ba-ver-label', text: 'Neu' }), h('span', { class: 'ba-ver-num mono', 'data-testid': 'bios-update-latest', text: lat.version || '–' }), h('span', { class: 'muted', text: lat.date ? fmtDateDe(lat.date) : '' })),
        critical ? badge('Hersteller: wichtig', 'warn', 'alert') : null);
      append(updateEl, head('Neues BIOS verfügbar', (u.source && u.source.name ? 'Quelle: ' + u.source.name : '') + ' – offizielle Herstellerquelle.', recheckBtn), box);
      // plain-language changelog
      const cl = u.changelog || {};
      const plain = arr(cl.plain);
      const lines = arr(cl.lines).filter(Boolean);
      if (plain.length || lines.length) {
        const ul = h('ul', { class: 'ba-plain', 'data-testid': 'bios-changelog' }, plain.map(t => h('li', { text: t })));
        const det = lines.length && !simple ? h('details', { class: 'ba-orig' }, h('summary', { text: 'Text des Herstellers (englisch)' }), h('pre', { class: 'ba-orig-text', text: lines.join('\n') })) : null;
        const link = cl.url ? h('a', { class: 'ba-link', href: cl.url, target: '_blank', rel: 'noopener noreferrer' }, icon('external', 14), h('span', { text: 'Versionshinweise beim Hersteller' })) : null;
        append(updateEl, h('div', { class: 'ba-block' }, h('h4', { class: 'ba-h4', text: 'Was ändert sich?' }), ul, det, link));
      }
      // ASUS / MSI / Gigabyte / ASRock: ways, the three big steps, the stick and ONE main button (ui/js/pages/bios-flash.js)
      if (u.flash && u.flash.enabled) {
        if (u.verify && u.verify.text) append(updateEl, h('p', { class: 'ba-fine' }, icon('lock', 13), h('span', { text: u.verify.text })));
        append(updateEl, flashGuard(u));
        return;
      }
      // the checks
      const checks = arr(u.checks);
      append(updateEl, h('div', { class: 'ba-block' }, h('h4', { class: 'ba-h4', text: 'Ist jetzt ein guter Zeitpunkt?' }), h('ul', { class: 'ba-checks', 'data-testid': 'bios-checks' }, checks.map(checkRow))));
      // how it runs
      const m = u.method || {};
      if (m.text) append(updateEl, h('p', { class: 'ba-method', 'data-testid': 'bios-method', 'data-kind': m.kind }, icon('shieldCheck', 15), h('span', {}, h('strong', { text: m.name + ': ' }), m.text)));
      if (u.verify && u.verify.text) append(updateEl, h('p', { class: 'ba-fine' }, icon('lock', 13), h('span', { text: u.verify.text })));
      if (!simple) {
        append(updateEl, h('div', { class: 'ba-tech', 'data-testid': 'bios-update-tech' },
          lat.url ? h('div', {}, h('span', { class: 'muted', text: 'Datei: ' }), h('code', { text: lat.url })) : null,
          u.verify && u.verify.expected ? h('div', {}, h('span', { class: 'muted', text: (u.verify.algo || '').toUpperCase() + ': ' }), h('code', { text: u.verify.expected })) : null));
      }
      if (m.automated) {
        // VELOX 4.1: starting the update is automatic -> Claude Code; without it the guide below (the vendor's own page and steps) is the way
        const can = !!u.canStart;
        const go = button({ label: 'Jetzt aktualisieren', icon: 'download', variant: 'primary', cls: 'btn-brand', disabled: !can, attrs: { 'data-testid': 'bios-update-go' }, onClick: () => confirmUpdate(u) });
        append(updateEl, ccGuard(ctx, { feature: 'bios', compact: true, title: 'Mit Claude Code freischalten',
          why: 'Claude Code prüft zuerst, ob das Update für dein System passt und ob jetzt ein guter Zeitpunkt ist – dann spielt VELOX es über den Weg deines Herstellers ein.',
          free: 'Frei: die Version, was sich ändert, und die Anleitung deines Herstellers – du siehst sie hier unter dem Knopf.',
          unlocked: () => h('div', { class: 'ba-actions' }, go,
            !can ? h('p', { class: 'ba-blockers', 'data-testid': 'bios-update-blockers' }, icon('alert', 14), h('span', { text: 'Noch nicht: ' + (arr(u.blockers).length ? arr(u.blockers).join(' ') : 'Eine Prüfung ist nicht bestanden.') })) : null),
          locked: () => guidedBox(u, true) }));
      } else renderGuided(u);
      return;
    }
    // manual / unknown: the shortest safe path, honest about the limit
    append(updateEl, head('BIOS-Update', status === 'manual' ? 'Dafür gibt es bei deinem Hersteller keine Schnittstelle, die VELOX fragen darf.' : (u.reason || 'VELOX konnte die neueste Version nicht sicher bestimmen.'), recheckBtn),
      h('div', { class: 'ba-versions is-single', 'data-testid': 'bios-update-status', 'data-status': status }, h('div', { class: 'ba-ver' }, h('span', { class: 'ba-ver-label', text: 'Dein BIOS' }), h('span', { class: 'ba-ver-num mono', text: cur.version || '–' }), h('span', { class: 'muted', text: cur.date ? fmtDateDe(cur.date) : '' }))));
    if (u.flash && u.flash.enabled) append(updateEl, flashGuard(u));
    else renderGuided(u);
  }

  /**
   * ASUS / MSI / Gigabyte / ASRock: preparing the stick and opening the vendor's tool are automatic -> Claude Code. Without it the update card shows the
   * guide by hand (official page, the BIOS' own flash tool, the key), and "Neustart ins BIOS" with the plan stays free.
   */
  function flashGuard(u) {
    const f = u.flash || {};
    const manual = () => {
      const bf = f.biosFlash || {};
      const steps = ['Lade die BIOS-Datei von der offiziellen Seite deines Herstellers' + (f.supportUrl ? '' : ' (Support-Seite zu deinem Mainboard)') + ' und entpacke sie.',
        'Kopiere sie auf einen USB-Stick (FAT32, leer, höchstens ' + (f.maxStickGB || 32) + ' GB).',
        'Starte neu ins BIOS' + (bf.biosKey ? ' (Taste ' + bf.biosKey + ')' : '') + ' – dafür gibt es oben „Neustart ins BIOS“.',
        'Starte dort ' + (bf.name ? '„' + bf.name + '“' : 'das Flash-Werkzeug des BIOS') + ', wähle die Datei vom Stick und bestätige. Den PC dabei nicht ausschalten.'];
      return h('div', { class: 'ba-guided', 'data-testid': 'bios-guided' }, h('h4', { class: 'ba-h4', text: 'Ohne Claude Code: so geht es am sichersten' }),
        h('ol', { class: 'ba-steps' }, steps.map(t => h('li', { text: t }))),
        h('div', { class: 'ba-actions' }, f.supportUrl ? h('a', { class: 'btn btn-secondary btn-sm', href: f.supportUrl, target: '_blank', rel: 'noopener noreferrer' }, icon('external', 15), h('span', { class: 'btn-label', text: 'Offizielle Download-Seite' })) : null,
          button({ label: 'Neustart ins BIOS', icon: 'restart', variant: 'secondary', size: 'sm', attrs: { 'data-testid': 'bios-guided-reboot' }, onClick: () => (reboot ? reboot() : null) })),
        f.rescue ? h('p', { class: 'ba-method' }, icon('shieldCheck', 15), h('span', {}, h('strong', { text: 'Falls etwas schiefgeht: ' }), f.rescue)) : null);
    };
    return ccGuard(ctx, { feature: 'bios', compact: true, title: 'Mit Claude Code freischalten',
      why: 'Claude Code prüft zuerst deine Version und die Datei und bereitet dann alles vor: den Stick, den Neustart ins BIOS und die Nachprüfung. Du machst nur den letzten Druck im BIOS.',
      free: 'Frei: die Anleitung unten, „Neustart ins BIOS“, der BIOS-Plan und die Prüfung nach dem Neustart.',
      unlocked: () => renderFlash(u, flashDeps()), locked: manual });
  }

  /** What the stick flow of the update card (bios-flash.js) needs from this page. */
  function flashDeps() {
    return { ctx, S, simple: ctx.isSimple(), checkRow, quiet: (t, p) => quiet(t, p), refresh: () => renderUpdate(), recheckUpdate: () => checkUpdate(true), loadPending: () => loadPending(), afterRestart: () => recheck(true), alive: () => alive && updateEl.isConnected };   // Testmodus: the restart is only logged, so the re-check is told "the PC was restarted"
  }

  function renderGuided(u) {
    const box = guidedBox(u, false);
    if (box) updateEl.appendChild(box);
  }

  /** The guide of the vendor (steps, official page). fallback: an update VELOX could start itself - the steps then come from the generic guide. */
  function guidedBox(u, fallback) {
    let g = u.guided;
    if (!g && fallback) g = { text: '', reason: '', supportUrl: (u.changelog && u.changelog.url) || '', installUrl: '', steps: ['Öffne die offizielle Support-Seite deines Herstellers und gib dein Modell oder deine Seriennummer ein.', 'Lade dort nur das BIOS-Update und folge der Anleitung des Herstellers.', 'Währenddessen den PC nicht ausschalten und das Netzteil dranlassen.'] };
    if (!g) return null;
    return h('div', { class: 'ba-guided', 'data-testid': 'bios-guided' },
      h('h4', { class: 'ba-h4', text: fallback ? 'Ohne Claude Code: so geht es am sichersten' : 'So geht es am sichersten' }),
      g.text ? h('p', { class: 'ba-desc', text: g.text }) : null,
      g.reason && g.reason !== g.text ? h('p', { class: 'ba-desc', text: g.reason }) : null,
      arr(g.steps).length ? h('ol', { class: 'ba-steps' }, arr(g.steps).map(s => h('li', { text: s }))) : null,
      h('div', { class: 'ba-actions' },
        g.supportUrl ? h('a', { class: 'btn btn-secondary btn-sm', href: g.supportUrl, target: '_blank', rel: 'noopener noreferrer' }, icon('external', 15), h('span', { class: 'btn-label', text: 'Offizielle Download-Seite' })) : null,
        g.installUrl ? h('a', { class: 'btn btn-secondary btn-sm', href: g.installUrl, target: '_blank', rel: 'noopener noreferrer' }, icon('external', 15), h('span', { class: 'btn-label', text: 'Offizielles Hersteller-Programm' })) : null),
      u.rescue && u.rescue.text ? h('p', { class: 'ba-method', 'data-testid': 'bios-rescue' }, icon('shieldCheck', 15), h('span', {}, h('strong', { text: 'Falls etwas schiefgeht: ' }), u.rescue.text)) : null);
  }

  function renderUpdateApplied(head) {
    const a = S.updApplied;
    append(updateEl, head('BIOS-Update vorbereitet', null),
      h('div', { class: 'ba-note is-ok', 'data-testid': 'bios-update-done' }, icon('checkCircle', 16), h('p', { text: a.message })),
      h('div', { class: 'ba-actions' }, button({ label: 'Jetzt neu starten', icon: 'restart', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'bios-update-restart' }, onClick: () => restartNow() })));
  }

  async function checkUpdate(manual) {
    if (S.updChecking) return;
    S.updChecking = true; S.updStep = 'Wird vorbereitet …'; renderUpdate();
    let job = null;
    try { job = await quiet('bios-update-check', {}, (j) => { if (j.step && j.step !== S.updStep) { S.updStep = j.step; const s = updateEl.querySelector('[data-testid="bios-update-checking"] span:last-child'); if (s) s.textContent = j.step; } }); }
    finally { S.updChecking = false; }
    if (done(job)) { S.upd = job.result; S.updApplied = null; }
    else if (job && job.status === 'error') toast({ type: 'error', title: 'Update-Prüfung fehlgeschlagen', text: job.error || '' });
    if (alive && el.isConnected) renderUpdate();
    if (onChange) onChange();
  }

  /** The warning dialog: the riskiest change VELOX ever offers. Needs a ticked box, never starts by itself. */
  async function confirmUpdate(u) {
    const w = u.warning || { title: 'BIOS-Update', lines: [] };
    const m = u.method || {};
    const pw = pwInput();
    let entry;
    const tick = checkbox({ label: 'Ich habe das gelesen und will das BIOS jetzt aktualisieren.', cls: 'ba-dlg-tick', onChange: (v) => { go.disabled = !v; } });
    tick.input.setAttribute('data-testid', 'bios-update-ack');
    const go = button({ label: 'BIOS jetzt aktualisieren', variant: 'primary', disabled: true, attrs: { 'data-action': 'confirm', 'data-testid': 'bios-update-confirm' }, onClick: () => entry.close(true) });
    const no = button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-action': 'cancel' }, onClick: () => entry.close(false) });
    const body = h('div', { class: 'stack-12' },
      h('ul', { class: 'ba-warn-list' }, arr(w.lines).map(t => h('li', {}, icon('alert', 14), h('span', { text: t })))),
      h('div', { class: 'ba-dlg-ver' }, h('span', { class: 'mono', text: (u.current || {}).version || '–' }), icon('arrowRight', 14), h('span', { class: 'mono', text: (u.latest || {}).version || '–' })),
      u.bitlocker && u.bitlocker.needed ? h('p', { class: 'ba-dlg-warn' }, icon('key', 14), h('span', { text: 'BitLocker wird für die nächsten ' + u.bitlocker.rebootCount + ' Neustarts pausiert (offizieller Windows-Befehl) und schaltet sich danach von selbst wieder ein. Halte den Wiederherstellungsschlüssel trotzdem bereit: aka.ms/myrecoverykey.' })) : null,
      u.rescue && u.rescue.text ? h('p', { class: 'muted' }, h('strong', { text: 'Falls etwas schiefgeht: ' }), u.rescue.text) : null,
      m.kind === 'dell-dup' ? h('label', { class: 'ba-dlg-pw' }, h('span', { class: 'field-label', text: 'BIOS-Passwort (nur falls dein BIOS eins hat)' }), pw) : null,
      tick);
    entry = dialog({ title: w.title || 'BIOS-Update', icon: 'alert', tone: 'error', text: 'Weg: ' + (m.name || 'offizieller Weg des Herstellers') + '.', body, footer: [no, go], wide: true });
    const ok = await entry.done.then(Boolean);
    if (!ok) { pw.value = ''; return; }
    const params = { confirm: true, acknowledged: true, token: u.token };
    if (pw.value) params.password = pw.value;
    pw.value = '';
    const job = await ctx.runJob('bios-update-apply', params, {});
    if (!alive || !el.isConnected) return;
    if (done(job)) {
      const r = job.result;
      if (r.blocked) {
        toast({ type: 'warn', title: 'Nicht gestartet', text: arr(r.blockers)[0] || r.message });
        await checkUpdate(false);
        return;
      }
      if (!r.ok) { toast({ type: 'error', title: 'BIOS-Update nicht eingespielt', text: r.message || '' }); return; }
      S.updApplied = r;
      await loadPending();
      renderUpdate();
    }
  }

  // ---------------------------------------------------------------- start
  async function start(opts) {
    alive = true;
    S.hideRecheck = !!(opts && opts.keepHidden);
    await loadPending();
    if (!alive || !el.isConnected) return;
    if (isUpdatePart) {
      renderUpdate();
      if (S.pending && S.pending.needsRecheck) await recheck();
      if (!alive || !el.isConnected) return;
      if (S.caps && !S.upd && !S.updApplied) await checkUpdate(false);
      return;
    }
    oneclick.reload();
    renderSettings(); renderUpdate();
    if (S.pending && S.pending.needsRecheck) await recheck();
    if (!alive || !el.isConnected) return;
    if (S.caps && S.caps.settingsWritable) { await loadSettings(false); if (!alive || !el.isConnected) return; }
    renderUpdate();
    // automatic search where VELOX can act on it: Dell / HP / Lenovo (vendor interface) and ASUS / MSI / Gigabyte / ASRock (the stick way)
    if (S.caps && S.caps.boardFlash) { await plan.start(); if (!alive || !el.isConnected) return; }
    if (S.caps && (S.caps.settingsWritable || S.caps.boardFlash) && !S.upd && !S.updApplied) await checkUpdate(false);
  }
  function stop() { alive = false; if (oneclick) oneclick.stop(); }
  renderSettings(); renderUpdate(); renderPending();
  return { pendingEl, settingsEl, updateEl, updateLineEl, planEl: plan.el, oneclickEl: oneclick ? oneclick.el : null, oneclick, plan, start, stop, state: S, loadPending: () => loadPending() };
}
