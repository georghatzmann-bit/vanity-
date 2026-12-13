// "Alles vorbereiten" (VELOX 4.2) - the one-click flow of the BIOS-Check page, a component of the page "bios" (data/register.json ui.components).
// With Claude Code ready and the analysis of this PC there, ONE button prepares the whole BIOS trip, step by step with a visible progress:
//   Mainboard without a Windows interface (ASUS / MSI / Gigabyte / ASRock):
//     Analyse -> BIOS-Datei (official, or VELOX WATCHES the download folder and goes on by itself) -> USB-Stick (exactly one fitting stick is
//     chosen by itself, the ONE confirmation says that it is erased) -> Liste (all ticked goals incl. the optional ones of Claude Code, with
//     menu paths; print / phone) -> Neustart ins BIOS (countdown, cancellable) -> automatic re-check afterwards.
//     The last press in the BIOS stays with the user: the card says exactly which 2-3 keys.
//   Dell / HP / Lenovo (vendor interface):
//     Analyse -> ONE confirmation (all ticked goals, BIOS password if there is one, BitLocker paused by itself) -> everything set in one pass
//     -> Neustart (countdown, cancellable) -> automatic re-check.
// Claude Code picks the optional goals (only vendor levels "Auto / Standard / an", never manual values - the backend enforces it); every goal
// can be unticked here. Backend: bios-oneclick-plan, bios-download-poll, bios-update-check, bios-file-fetch, bios-usb-prepare, ai-analyze-apply, bios-reboot,
// bios-recheck.
// 4.2.3: ONE card - the analysis summary, the steps as a short progress row, the goals as a compact checklist (menu path folds open), the keys in one
// line. The main button sits in the head card of the page (actionEl), phone / print exist once there. The BIOS file: VELOX first downloads it itself,
// honestly (bios-file-fetch); only when the vendor says no, the exact BIOS page of the board opens in the normal browser - one click on Download there,
// VELOX notices the file by itself and goes on. Never a faked browser, never a hidden one.
import { icon } from '../icons.js';
import { h, clear, button, badge, toast, dialog, checkbox, spinner, plural } from '../ui.js';
import { ccReady, loadAiStatus } from '../ai.js';
import { loadAnalysis, applyAnalysisBios, runAnalysis } from './analysis.js';

/** Opens the vendor's page in the normal browser (the app host hands every new window to the default browser). In the Testmodus nothing opens - it is only noted. */
export function openOfficialPage(ctx, url) {
  if (!url) return false;
  if (ctx.mode && ctx.mode.simulate) { (window.__veloxOpened || (window.__veloxOpened = [])).push(url); return true; }
  try { return !!window.open(url, '_blank', 'noopener'); } catch { return false; }
}

const arr = (x) => Array.isArray(x) ? x : (x === null || x === undefined ? [] : [x]);
const done = (job) => !!job && job.status === 'done' && !!job.result;
const STEP_ICON = { todo: 'clock', doing: 'refresh', wait: 'clock', done: 'checkCircle', skip: 'check', fail: 'alert' };

/**
 * helpers: { quiet(type, params) -> job (waits for idle, no overlay), alive() -> bool, phone(), print(), afterRestart() -> Promise (the page re-reads: in the
 *            Testmodus the PC counts as restarted), caps() -> { settingsWritable, boardFlash, vendorName } }
 */
export function mountBiosOneClick(ctx, helpers) {
  const S = ctx.cache.biosOneClick || (ctx.cache.biosOneClick = { plan: null, loading: false, stage: 'idle', steps: {}, pick: null, autoRestart: true, error: '', watching: null, waitInfo: null, countdown: 0, cancelled: false, restarted: false });
  let alive = true;
  let timer = null;
  let on = false;   // the card exists only while Claude Code is ready (gate() below)
  const el = h('section', { class: 'card oc-card', 'data-testid': 'oc-card', 'aria-label': 'Alles vorbereiten', hidden: true });
  // the main button(s) of the flow - the page puts this into its head card, so there is ONE primary action on the page
  const actionEl = h('div', { class: 'oc-hero-actions', 'data-testid': 'oc-actions' });
  const poll = () => (ctx.mode && ctx.mode.simulate ? 900 : 3000);
  const isAlive = () => alive && el.isConnected;

  // ---------------------------------------------------------------- state helpers
  function setStep(id, state, text, extra) { S.steps[id] = Object.assign({ state, text: text || '' }, extra || {}); render(); }
  const stepOf = (id) => S.steps[id] || { state: 'todo', text: '' };
  function stepList() {
    const p = S.plan;
    if (!p) return [];
    if (p.mode === 'wmi') return [['analyse', 'Analyse von Claude Code'], ['set', 'Einstellungen setzen'], ['restart', 'Neustart'], ['check', 'Nachprüfung']];
    const l = [['analyse', 'Analyse von Claude Code']];
    if (p.needsStick) { l.push(['file', 'BIOS-Datei holen'], ['stick', 'USB-Stick vorbereiten']); }
    l.push(['list', 'Deine Liste'], ['restart', 'Neustart ins BIOS'], ['check', 'Nachprüfung']);
    return l;
  }
  const picked = () => { if (!S.pick) { S.pick = new Set(arr(S.plan && S.plan.goals).filter(g => g.preselected).map(g => g.goal)); } return S.pick; };
  const goalsOf = (way) => arr(S.plan && S.plan.goals).filter(g => g.way === way && picked().has(g.goal));
  const busy = () => S.stage === 'working' || S.stage === 'counting';
  function sleep(ms) { return new Promise((r) => setTimeout(r, ms)); }

  // ---------------------------------------------------------------- render
  const isActive = () => { const p = S.plan; const caps = helpers.caps ? helpers.caps() : null; return !!(on && p && p.ok && caps && (caps.settingsWritable || caps.boardFlash)); };
  let shownKey = '';
  function render() {
    clear(el); clear(actionEl);
    const p = S.plan;
    // the page and the plan below follow what this card lists: tell them whenever that changes (shown / hidden / other goals after a new analysis)
    const key = isActive() ? arr(p.goals).map(g => g.goal).join(',') + '|on' : '';
    const changed = key !== shownKey;
    shownKey = key;
    if (!isActive()) { el.hidden = true; if (changed && helpers.onChange) helpers.onChange(); return; }
    el.hidden = false;
    const caps = helpers.caps();
    if (changed && helpers.onChange) helpers.onChange();
    el.dataset.stage = S.stage;
    el.dataset.mode = p ? p.mode : '';
    const vendorName = (p && p.vendorName) || (caps && caps.vendorName) || 'deinem PC';
    const board = p && p.mode === 'board';
    const head = h('div', { class: 'oc-head' },
      h('span', { class: 'oc-icon' }, icon('bolt', 20)),
      h('div', { class: 'oc-titles' },
        h('span', { class: 'eyebrow', text: 'Mit Claude Code' }),
        h('h2', { class: 'section-title', 'data-testid': 'oc-title', text: S.stage === 'checked' ? 'Das gilt jetzt' : S.stage === 'counting' ? 'Gleich geht es ins BIOS' : 'Alles vorbereiten' }),
        h('p', { class: 'oc-sub', 'data-testid': 'oc-sub', text: S.stage === 'checked' ? 'VELOX hat nach dem Neustart nachgeprüft – so sieht dein BIOS jetzt aus.' : summaryLine(p, board) })));
    el.appendChild(head);
    const an = (p && p.analysis) || {};
    const nWin = Number((an.counts || {}).tweaks || 0);
    if (S.stage === 'idle') el.appendChild(h('div', { class: 'oc-more' },
      nWin ? button({ label: 'Dazu ' + plural(nWin, 'Windows-Anpassung', 'Windows-Anpassungen') + ' – ansehen', iconRight: 'arrowRight', variant: 'ghost', size: 'sm', attrs: { 'data-testid': 'oc-windows' }, onClick: () => ctx.navigate('advisor') }) : null,
      button({ label: 'Neu analysieren', icon: 'refresh', variant: 'ghost', size: 'sm', attrs: { 'data-testid': 'oc-rerun' }, onClick: async () => { await runAnalysis(ctx, { force: true }, { overlay: false, quietBusy: true, quietError: false }); } })));
    if (S.error) el.appendChild(h('div', { class: 'ba-note is-info oc-error', 'data-testid': 'oc-error' }, icon('alert', 16), h('p', { text: S.error })));

    // ---- the steps with their progress
    const steps = stepList();
    el.appendChild(h('ol', { class: 'oc-steps', 'data-testid': 'oc-steps' }, steps.map(([id, label], i) => {
      const s = stepOf(id);
      return h('li', { class: 'oc-step is-' + s.state, 'data-step': id, 'data-state': s.state, 'data-testid': 'oc-step-' + id },
        h('span', { class: 'oc-step-num' }, s.state === 'doing' ? spinner(14) : s.state === 'done' ? icon('check', 15) : h('span', { text: String(i + 1) })),
        h('div', { class: 'oc-step-text' }, h('strong', { text: label }), s.text ? h('span', { class: 'muted', text: s.text }) : null),
        s.state === 'wait' && s.support ? h('a', { class: 'btn btn-secondary btn-sm', href: s.support, target: '_blank', rel: 'noopener noreferrer', 'data-testid': 'oc-support-link', onClick: (e) => { if (ctx.mode && ctx.mode.simulate) { e.preventDefault(); openOfficialPage(ctx, s.support); } } }, icon('external', 15), h('span', { class: 'btn-label', text: (s.vendorName || 'Hersteller') + '-Seite öffnen' })) : null);
    })));

    // ---- the goals (all of them can be unticked)
    if (S.stage === 'idle' || S.stage === 'working') el.appendChild(renderGoals());

    // ---- the countdown
    if (S.stage === 'counting') el.appendChild(h('div', { class: 'oc-count', 'data-testid': 'oc-countdown' },
      h('div', { class: 'oc-count-num', 'data-testid': 'oc-count-num', text: String(S.countdown) }),
      h('div', { class: 'oc-count-text' }, h('strong', { text: 'Neustart ins BIOS in ' + S.countdown + ' Sekunden' }), h('p', { class: 'muted', text: 'Speichere vorher alles, was offen ist. Du kannst jetzt noch abbrechen.' })),
      h('div', { class: 'oc-count-actions' },
        button({ label: 'Jetzt neu starten', icon: 'restart', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'oc-now' }, onClick: () => restartNow() }),
        button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-testid': 'oc-cancel-count' }, onClick: () => cancelCount() }))));

    // ---- the main button (idle) / stop (waiting)
    if (S.stage === 'idle') {
      const n = picked().size;
      actionEl.appendChild(button({ label: n ? 'Alles vorbereiten (' + n + ')' : 'Nichts ausgewählt', icon: 'bolt', variant: 'primary', cls: 'btn-brand', disabled: n === 0 || !(p && p.ok), attrs: { 'data-testid': 'oc-go' }, onClick: () => start() }));
      el.appendChild(h('div', { class: 'oc-actions' }, checkbox({ checked: S.autoRestart, label: 'Danach automatisch neu starten (30 Sekunden, abbrechbar)', cls: 'oc-auto', onChange: (v) => { S.autoRestart = v; } })));
    } else if (S.stage === 'working') {
      actionEl.appendChild(button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-testid': 'oc-stop' }, onClick: () => { S.cancelled = true; } }));
    } else if (S.stage === 'ready') {
      // everything is prepared, the restart waits for the user (no automatic restart ticked, or the countdown was cancelled)
      actionEl.appendChild(button({ label: p.mode === 'wmi' ? 'Jetzt neu starten' : 'Neustart ins BIOS', icon: 'restart', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'oc-restart' }, onClick: () => doRestart() }));
    }

    // ---- the result of the re-check first, then what stays with the user (honest, exact keys) and what VELOX cannot measure
    if (S.stage === 'restarted' || S.stage === 'checked') el.appendChild(renderResult());
    if (S.stage === 'checked') actionEl.appendChild(h('div', { class: 'oc-actions' }, button({ label: 'Noch einmal vorbereiten', icon: 'refresh', variant: 'ghost', size: 'sm', attrs: { 'data-testid': 'oc-again' }, onClick: () => { S.stage = 'idle'; S.steps = { analyse: { state: 'done', text: 'Claude Code hat deinen PC analysiert' } }; S.pick = null; if (ctx.cache.biosAuto) ctx.cache.biosAuto.recheck = null; load(); render(); } })));
    if (p && p.mode === 'board' && p.lastPress) el.appendChild(renderKeys(p, vendorName));
    if (p && p.mode === 'wmi') el.appendChild(h('p', { class: 'fine oc-honest', 'data-testid': 'oc-honest' }, icon('shieldCheck', 14), h('span', { text: p.honest })));
  }

  function renderGoals() {
    const p = S.plan;
    const sel = picked();
    const wrap = h('div', { class: 'oc-goals', 'data-testid': 'oc-goals' });
    const rows = arr(p.goals);
    wrap.appendChild(h('p', { class: 'oc-goals-head' }, h('strong', { text: plural(rows.length, 'Punkt', 'Punkte') + ' von Claude Code für deinen PC' }), h('span', { class: 'muted', text: ' – du kannst jeden abwählen' })));
    if (!rows.length) wrap.appendChild(h('p', { class: 'fine', text: 'Claude Code schlägt im BIOS gerade nichts vor.' }));
    const list = h('ul', { class: 'oc-goal-list' });
    for (const g of rows) {
      const cb = checkbox({ checked: sel.has(g.goal), label: g.title, desc: g.reason, cls: 'oc-goal-cb', disabled: busy(), onChange: (v) => { if (v) sel.add(g.goal); else sel.delete(g.goal); render(); } });
      cb.input.setAttribute('data-testid', 'oc-goal-' + g.goal);
      const path = g.way === 'menu' && arr(g.menu).length;
      list.appendChild(h('li', { class: 'oc-goal' + (sel.has(g.goal) ? '' : ' is-off'), 'data-goal': g.goal, 'data-way': g.way, 'data-optional': String(!!g.optional) },
        h('div', { class: 'oc-goal-head' }, cb, h('div', { class: 'oc-goal-badges' },
          g.optional ? badge('Optional', 'neutral', 'sparkles') : null,
          // the goals VELOX cannot measure from Windows carry the mark here - the honest line below counts them instead of naming them a second time
          arr(p.unmeasurable).includes(g.goal) ? badge('nur im BIOS sichtbar', 'neutral', 'info') : null,
          // board mode: every goal is "you, in the BIOS" - said once in the keys line, not on every row
          g.way === 'wmi' ? badge('VELOX setzt es selbst', 'neutral', 'bolt') : null)),
        g.level ? h('p', { class: 'oc-level', 'data-testid': 'oc-level-' + g.goal }, icon('shieldCheck', 13), h('span', { text: 'Stufe: ' + g.level })) : null,
        path ? h('details', { class: 'oc-path-d' }, h('summary', { text: 'Menüpfad' }), h('ol', { class: 'oc-path', 'data-testid': 'oc-path-' + g.goal }, arr(g.menu).map(m => h('li', { text: m })))) : null));
    }
    wrap.appendChild(list);
    wrap.appendChild(h('p', { class: 'fine' }, icon('shieldCheck', 13), h('span', { text: 'Nie automatisch und nie vorausgewählt: eigene Spannungen, Takte und Multiplikatoren, Curve-Optimizer-Werte, RAM-Timings, Leistungsgrenzen über dem Hersteller-Wert, Secure Boot oder TPM abschalten.' })));
    return wrap;
  }

  function renderKeys(p, vendorName) {
    const lp = p.lastPress;
    const flash = lp.flash;
    return h('div', { class: 'oc-keys', 'data-testid': 'oc-keys' },
      h('p', { class: 'oc-keys-line' }, h('strong', { text: 'Im BIOS bleibt dir: ' }), ...arr(lp.pressList).flatMap((k, i) => [i ? h('span', { class: 'muted', text: ' · ' }) : null, h('kbd', { text: k.key, title: k.what }), h('span', { class: 'oc-key-what', text: ' ' + k.what.split(/\s[–-]\s/)[0] })]).filter(Boolean),
        flash ? h('span', { text: ' – und das Flashen mit ' + flash.name + '.' }) : null),
      h('p', { class: 'fine', text: 'Bei ' + vendorName + ' gibt es unter Windows keine Schnittstelle fürs BIOS – VELOX erledigt alles andere.' }),
      flash ? h('details', { class: 'oc-flash-d' }, h('summary', { text: 'So flashst du mit ' + flash.name }), h('ol', { class: 'oc-path' }, arr(flash.steps).map(x => h('li', { text: x })))) : null,
      arr(p.unmeasurable).length ? h('p', { class: 'fine oc-unmeasured', 'data-testid': 'oc-unmeasurable' }, icon('info', 13), h('span', { text: 'Ehrlich: ' + (arr(p.unmeasurable).length === 1 ? 'Einen Punkt (markiert mit „nur im BIOS sichtbar“)' : arr(p.unmeasurable).length + ' Punkte (markiert mit „nur im BIOS sichtbar“)') + ' kann VELOX von Windows aus nicht messen – das siehst nur du im BIOS.' })) : null);
  }

  function renderResult() {
    const rc = (ctx.cache.biosAuto || {}).recheck;
    const items = arr(rc && rc.items).map(i => ({ state: i.state, text: i.text, goal: i.goal }));
    if (rc && rc.update && rc.update.text) items.push({ state: rc.update.state === 'verified' ? 'done' : rc.update.state, text: rc.update.text, goal: 'bios-update' });
    const box = h('div', { class: 'oc-result', 'data-testid': 'oc-result', 'data-stage': S.stage });
    if (!items.length) {
      box.appendChild(h('p', { class: 'fine' }, spinner(12), h('span', { text: 'Der PC startet neu. Sobald du wieder in Windows bist, liest VELOX das BIOS neu und zeigt hier, was jetzt gilt.' })));
      return box;
    }
    box.appendChild(h('h4', { class: 'ba-h4', text: 'Nachprüfung' }));
    box.appendChild(h('ul', { class: 'ba-lines', 'data-testid': 'oc-result-lines' }, items.map(l => h('li', { class: 'ba-line is-' + l.state, 'data-state': l.state, 'data-goal': l.goal }, icon(l.state === 'done' ? 'checkCircle' : l.state === 'failed' ? 'alert' : 'clock', 16), h('span', { text: l.text })))));
    const unm = arr(S.plan && S.plan.unmeasurable).filter(id => arr(S.watching).includes(id) || S.watching === null);
    if (unm.length) box.appendChild(h('p', { class: 'fine', 'data-testid': 'oc-result-unmeasured' }, icon('info', 13), h('span', { text: 'Nicht messbar von Windows aus, nur im BIOS sichtbar: ' + unm.map(id => (arr(S.plan.goals).find(g => g.goal === id) || { title: id }).title).join(', ') + '.' })));
    return box;
  }

  /** One sentence: what Claude Code found and what VELOX does with it. */
  function summaryLine(p, board) {
    const n = arr(p.goals).length;
    const what = n ? 'Claude Code hat ' + plural(n, 'Punkt', 'Punkte') + ' fürs BIOS ausgewählt. ' : 'Claude Code hat deinen PC analysiert. ';
    return what + (board ? 'Ein Klick – VELOX ' + (p.needsStick ? 'holt die Datei, bereitet den Stick vor, ' : '') + 'schreibt deine Liste und startet ins BIOS; danach prüft es selbst nach.' : 'Ein Klick – VELOX setzt alles in einem Durchgang, startet neu und prüft danach selbst nach.');
  }

  // ---------------------------------------------------------------- the plan
  async function load() {
    if (S.loading) return;
    S.loading = true;
    try {
      const a = await loadAnalysis(ctx);
      if (!isAlive()) return;
      if (!a.result) { S.plan = null; render(); return; }
      const job = await helpers.quiet('bios-oneclick-plan', {});
      if (!isAlive()) return;
      if (done(job)) { S.plan = job.result; S.pick = null; if (S.plan.ok && stepOf('analyse').state !== 'done') S.steps.analyse = { state: 'done', text: 'Claude Code hat deinen PC analysiert' }; }
    } finally { S.loading = false; }
    render();
  }

  // ---------------------------------------------------------------- the flow
  async function start() {
    if (busy()) return;
    const p = S.plan;
    if (!p || !p.ok) return;
    S.stage = 'working'; S.error = ''; S.cancelled = false; S.restarted = false; S.opened = false; S.steps = { analyse: { state: 'done', text: 'Claude Code hat deinen PC analysiert' } };
    // the vendor is known to say no to programs and no file is there yet: open its exact BIOS page NOW, while the click is still the user's own
    // (a browser window that opens later, by itself, would be blocked or surprising)
    const u0 = (ctx.cache.biosAuto || {}).upd;
    const f0 = u0 && u0.flash;
    if (p.mode === 'board' && p.needsStick && f0 && f0.enabled && !f0.found && f0.supportUrl && !arr(f0.downloads).some(d => d.fits && d.newer !== false)) S.opened = openOfficialPage(ctx, f0.supportUrl);
    if ((ctx.cache.biosAuto || {}).recheck) ctx.cache.biosAuto.recheck = null;
    render();
    try {
      const ok = p.mode === 'wmi' ? await runWmi() : await runBoard();
      if (!isAlive()) return;
      if (!ok) { S.stage = 'idle'; render(); return; }
    } catch (e) {
      S.error = String((e && e.message) || e || 'Das hat nicht geklappt.');
      S.stage = 'idle';
    }
    if (isAlive()) render();
  }

  async function quietJob(type, params) { const j = await helpers.quiet(type, params || {}); return done(j) ? j.result : null; }

  async function waitFor(fn) {
    while (isAlive() && !S.cancelled) {
      const r = await fn();
      if (r) return r;
      await sleep(poll());
    }
    return null;
  }

  async function runBoard() {
    const p = S.plan;
    let prepared = null;
    if (p.needsStick) {
      setStep('file', 'doing', 'Suche die offizielle BIOS-Datei …');
      const u = await quietJob('bios-update-check', {});
      if (!u) throw new Error('VELOX konnte die BIOS-Datei gerade nicht prüfen.');
      const f = u.flash;
      let file = null;
      const vendorName = (f && f.vendorName) || p.vendorName || 'Hersteller';
      let handoff = null;
      // 1. a fitting file is already there (fetched earlier, or downloaded in the browser): take the newest
      // with an offer from the vendor: only VELOX's own file or exactly that version - an older download never beats the honest fetch
      const latestV = (f && f.found && f.file && f.file.version) || '';
      const have = arr(f && f.downloads).find(d => d.fits && d.newer !== false && (!(f && f.found) || d.origin === 'velox' || (latestV && String(d.version) === String(latestV))));
      if (have) file = { source: 'downloads', path: have.path, label: have.name };
      // 2. VELOX downloads it itself - honestly, straight from the vendor, checksum checked
      else if (f && f.found && u.token) {
        setStep('file', 'doing', 'Lade die BIOS-Datei von ' + vendorName + ' …');
        const r = await quietJob('bios-file-fetch', { token: u.token });
        if (r && r.ok) file = { source: 'downloads', path: r.path, label: r.name + (r.hashChecked ? ' (Prüfsumme stimmt)' : '') };
        else if (r && r.badChecksum) { setStep('file', 'fail', r.message); return false; }
        else handoff = (r && r.handoff) || { url: f.supportUrl, text: 'Klick auf der ' + vendorName + '-Seite einmal auf Download – den Rest macht VELOX.' };
      } else handoff = { url: f && f.supportUrl, text: 'Klick auf der ' + vendorName + '-Seite einmal auf Download – den Rest macht VELOX.' };
      // 3. the vendor says no to programs: its exact BIOS page in the normal browser, ONE click on Download there, VELOX notices the file by itself
      if (!file) {
        if (handoff.url && !S.opened) { S.opened = openOfficialPage(ctx, handoff.url); }
        setStep('file', 'wait', (S.opened ? 'Die BIOS-Seite von ' + vendorName + ' ist im Browser offen. ' : '') + handoff.text, { support: handoff.url, vendorName });
        const best = await waitFor(async () => { const r = await quietJob('bios-download-poll', {}); return r && r.found ? r.best : null; });
        if (!best) { setStep('file', 'todo', 'Abgebrochen.'); return false; }
        file = { source: 'downloads', path: best.path, label: best.name + (best.version ? ' (Version ' + best.version + ')' : '') };
      }
      setStep('file', 'done', file.label);
      // ---- the stick: exactly one fitting stick is chosen by itself
      setStep('stick', 'doing', 'Suche einen USB-Stick …');
      let drives = arr(f && f.drives);
      let eligible = drives.filter(d => d.eligible);
      if (!eligible.length) {
        setStep('stick', 'wait', 'Stecke einen USB-Stick an (bis ' + ((f && f.maxStickGB) || 32) + ' GB). VELOX sieht ihn von allein.');
        eligible = await waitFor(async () => { const r = await quietJob('bios-usb-list', {}); const e = arr(r && r.drives).filter(d => d.eligible); drives = arr(r && r.drives); return e.length ? e : null; });
        if (!eligible) { setStep('stick', 'todo', 'Abgebrochen.'); return false; }
      }
      const choice = await confirmStick(eligible, file, f);
      if (!choice) { setStep('stick', 'todo', 'Nichts wurde gelöscht.'); return false; }
      setStep('stick', 'doing', 'Lade, prüfe und kopiere die Datei …');
      const params = { confirm: true, acknowledged: true, drive: choice.letter, serial: choice.serial, source: file.source, target: 'bios' };
      if (file.source === 'official') params.token = file.token; else params.downloadPath = file.path;
      const job = await ctx.runJob('bios-usb-prepare', params, {});
      if (!isAlive()) return false;
      if (!done(job)) { setStep('stick', 'fail', (job && job.error) || 'Der Stick wurde nicht vorbereitet.'); return false; }
      const r = job.result;
      if (r.blocked) { setStep('stick', 'fail', arr(r.blockers)[0] || r.message); return false; }
      if (!r.ok) { setStep('stick', 'fail', r.message || 'Der Stick wurde nicht vorbereitet.'); return false; }
      prepared = r;
      setStep('stick', 'done', 'Stick ' + choice.letter + ' ist fertig' + (r.fileOnStick ? ' – ' + r.fileOnStick : ''));
    }
    const watch = goalsOf('menu').map(g => g.goal);
    setStep('list', 'done', plural(goalsOf('menu').length, 'Punkt', 'Punkte') + ' mit Menüpfad' + (S.plan.unmeasurable.length ? ' – ' + arr(S.plan.unmeasurable).length + ' davon kann nur das BIOS bestätigen' : ''));
    S.watching = watch;
    return await restartStep(watch, prepared);
  }

  async function runWmi() {
    const p = S.plan;
    const wmi = goalsOf('wmi'); const menu = goalsOf('menu');
    const choice = await confirmWmi(wmi, menu);
    if (!choice) { return false; }
    setStep('set', 'doing', 'Setze ' + plural(wmi.length + menu.length, 'Einstellung', 'Einstellungen') + ' …');
    let password = choice.password;
    const goals = wmi.concat(menu).map(g => g.goal);
    let job = await applyAnalysisBios(ctx, p.analysis.id, { goals, password });
    password = '';
    if (!isAlive()) return false;
    if (done(job) && job.result.needsPassword) {
      toast({ type: 'warn', title: 'BIOS-Passwort nötig', text: job.result.message || '' });
      const again = await confirmWmi(wmi, menu, true);
      if (!again) { setStep('set', 'todo', 'Nichts geändert.'); return false; }
      job = await applyAnalysisBios(ctx, p.analysis.id, { goals, password: again.password });
    }
    if (!done(job)) { setStep('set', 'fail', (job && job.error) || 'Das BIOS hat nichts übernommen.'); return false; }
    const rep = job.result;
    const okN = arr(rep.bios && rep.bios.results).filter(r => r.ok).length;
    if (wmi.length && !(rep.bios && rep.bios.ok)) { setStep('set', 'fail', arr(rep.bios && rep.bios.results).map(x => x.message).filter(Boolean)[0] || 'Das BIOS hat die Änderung nicht übernommen.'); return false; }
    setStep('set', 'done', plural(okN, 'Einstellung gesetzt', 'Einstellungen gesetzt') + (menu.length ? ' · ' + plural(menu.length, 'Punkt', 'Punkte') + ' bleiben als Liste' : '') + (rep.bios && rep.bios.bitlockerPaused ? ' · BitLocker pausiert' : ''));
    S.watching = menu.map(g => g.goal);
    ctx.emit && ctx.emit('backups');
    return await restartStep([], null);
  }

  // ---------------------------------------------------------------- restart (countdown, cancellable) + re-check
  async function restartStep(watch, prepared) {
    S.pendingWatch = watch;
    if (!S.autoRestart) {
      S.stage = 'idle';
      setStep('restart', 'wait', 'Bereit. Starte den Neustart, wenn du so weit bist.');
      S.stage = 'ready';
      renderReady();
      return true;
    }
    S.stage = 'counting'; S.countdown = 30;
    setStep('restart', 'wait', 'Neustart in 30 Sekunden – abbrechbar.');
    await new Promise((resolve) => {
      timer = setInterval(() => {
        if (!isAlive()) { clearInterval(timer); timer = null; resolve(); return; }
        if (S.stage !== 'counting') { clearInterval(timer); timer = null; resolve(); return; }
        S.countdown -= 1;
        if (S.countdown <= 0) { clearInterval(timer); timer = null; resolve(); return; }
        const num = el.querySelector('[data-testid="oc-count-num"]');
        if (num) num.textContent = String(S.countdown);
        const st = el.querySelector('[data-testid="oc-countdown"] strong');
        if (st) st.textContent = 'Neustart ins BIOS in ' + S.countdown + ' Sekunden';
      }, ctx.mode && ctx.mode.simulate ? 200 : 1000);
    });
    if (S.stage === 'counting' && S.countdown <= 0 && isAlive()) await doRestart();
    return true;
  }
  function renderReady() { render(); }
  function cancelCount() {
    if (timer) { clearInterval(timer); timer = null; }
    S.stage = 'ready';
    setStep('restart', 'wait', 'Abgebrochen. Starte den Neustart, wenn du so weit bist.');
    renderReady();
  }
  function restartNow() { S.countdown = 0; if (timer) { clearInterval(timer); timer = null; } doRestart(); }
  async function doRestart() {
    if (S.restarting) return;
    S.restarting = true;
    try {
      S.stage = 'working';
      setStep('restart', 'doing', 'Starte neu …');
      const p = S.plan;
      const params = { suspendBitLocker: p.bitlocker === 'on', watch: arr(S.pendingWatch) };
      const job = await ctx.runJob('bios-reboot', params, {});
      if (!isAlive()) return;
      if (!done(job)) { S.stage = 'ready'; setStep('restart', 'fail', (job && job.error) || 'Der Neustart ging nicht.'); renderReady(); return; }
      S.restarted = true; S.stage = 'restarted';
      setStep('restart', 'done', job.result.simulated ? 'Testmodus: der Neustart wurde nur protokolliert.' : 'Der PC startet in 10 Sekunden neu.');
      setStep('check', 'wait', 'Nach dem Neustart liest VELOX das BIOS neu und zeigt dir, was jetzt gilt.');
      if (ctx.mode && ctx.mode.simulate && helpers.afterRestart) { await helpers.afterRestart(); }
      showChecked();
    } finally { S.restarting = false; }
  }
  function showChecked() {
    const rc = (ctx.cache.biosAuto || {}).recheck;
    if (rc && rc.checked) {
      const failed = arr(rc.items).some(i => i.state === 'failed');
      S.stage = 'checked';
      setStep('check', failed ? 'fail' : 'done', failed ? 'Nicht alles ist angekommen – Details unten.' : 'Alles geprüft.');
    } else render();
  }

  // ---------------------------------------------------------------- the confirmations
  /** The ONE confirmation when a stick is involved: which stick, that EVERYTHING on it is erased. */
  function confirmStick(drives, file, f) {
    let chosen = drives[0];
    let entry;
    const tick = checkbox({ label: 'Ich weiß: alles auf diesem Stick wird gelöscht.', cls: 'ba-dlg-tick', onChange: (v) => { go.disabled = !v; } });
    tick.input.setAttribute('data-testid', 'oc-erase-ack');
    const go = button({ label: 'Stick löschen und vorbereiten', variant: 'primary', disabled: true, attrs: { 'data-action': 'confirm', 'data-testid': 'oc-confirm' }, onClick: () => entry.close(true) });
    const no = button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-action': 'cancel' }, onClick: () => entry.close(false) });
    const one = drives.length === 1;
    const sticks = h('div', { class: 'bf-list', 'data-testid': 'oc-sticks' }, drives.map((d, i) => {
      const input = h('input', { type: 'radio', name: 'oc-stick', value: d.letter, checked: i === 0, disabled: one });
      input.addEventListener('change', () => { chosen = d; });
      return h('label', { class: 'bf-item', 'data-drive': d.letter }, input, icon('drive', 18), h('span', { class: 'bf-item-text' }, h('strong', { text: d.letter + ' ' + (d.label || 'USB-Stick') }), h('span', { class: 'muted', text: d.sizeText + (d.fs ? ' · ' + d.fs : '') })));
    }));
    const body = h('div', { class: 'stack-12' },
      h('p', { class: 'muted', text: (one ? 'VELOX hat genau einen passenden Stick gefunden und schlägt ihn vor:' : 'Auf welchen Stick soll die Datei?') }),
      sticks,
      h('p', { class: 'ba-dlg-warn' }, icon('alert', 14), h('span', { text: (f && f.stickWarning) || 'Alles auf dem Stick wird gelöscht.' })),
      h('p', { class: 'muted', text: 'Danach legt VELOX „' + file.label + '“ auf den Stick. Geflasht wird noch nichts – das machst du im BIOS.' }),
      tick);
    entry = dialog({ title: 'Diesen Stick löschen?', icon: 'alert', tone: 'error', text: 'Das ist die einzige Bestätigung des ganzen Ablaufs. VELOX formatiert den Stick als FAT32 – das geht nicht rückgängig.', body, footer: [no, go], wide: true });
    return entry.done.then((ok) => (ok ? chosen : null));
  }

  /** The ONE confirmation for the vendor interface: what is set, BitLocker, the BIOS password. */
  function confirmWmi(wmi, menu, needPw) {
    const p = S.plan;
    let entry;
    const pw = h('input', { class: 'input mono', type: 'password', autocomplete: 'off', spellcheck: 'false', 'aria-label': 'BIOS-Passwort', 'data-testid': 'oc-pw', placeholder: 'BIOS-Passwort' });
    const askPw = p.passwordSet === true || needPw;
    const go = button({ label: 'Alles in einem Durchgang setzen', variant: 'primary', attrs: { 'data-action': 'confirm', 'data-testid': 'oc-confirm' }, onClick: () => entry.close(true) });
    const no = button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-action': 'cancel' }, onClick: () => entry.close(false) });
    const body = h('div', { class: 'stack-12' },
      h('ul', { class: 'ba-dlg-list', 'data-testid': 'oc-confirm-list' }, wmi.map(g => h('li', { 'data-goal': g.goal }, h('div', { class: 'ba-dlg-row' }, h('strong', { text: g.title }), g.optional ? badge('Optional', 'neutral', 'sparkles') : null), h('span', { class: 'muted', text: g.reason })))),
      menu.length ? h('p', { class: 'muted' }, plural(menu.length, 'weiterer Punkt', 'weitere Punkte') + ' kann dein BIOS nicht über die Schnittstelle setzen – VELOX schreibt dir dafür die Liste mit Menüpfaden.') : null,
      p.bitlocker === 'on' ? h('p', { class: 'ba-dlg-warn' }, icon('key', 14), h('span', { text: 'BitLocker wird von VELOX für den Neustart pausiert und schaltet sich danach von selbst wieder ein.' })) : null,
      askPw ? h('label', { class: 'ba-dlg-pw' }, h('span', { class: 'field-label', text: needPw ? 'Das BIOS-Passwort war falsch oder fehlt' : 'Dein BIOS hat ein Passwort' }), pw, h('span', { class: 'fine', text: 'Es wird nur für diesen einen Vorgang an das BIOS gegeben – VELOX speichert es nirgends.' })) : null,
      h('p', { class: 'muted', text: 'Mit „Rückgängig“ im Bericht setzt VELOX die alten Werte zurück.' }));
    entry = dialog({ title: 'Diese BIOS-Einstellungen setzen?', icon: 'bolt', text: 'Über die offizielle Schnittstelle von ' + (p.vendorName || 'deinem Hersteller') + ' – die einzige Bestätigung des ganzen Ablaufs.', body, footer: [no, go] });
    return entry.done.then((ok) => { const r = ok ? { password: pw.value } : null; pw.value = ''; return r; });
  }

  // ---------------------------------------------------------------- lifecycle
  function start0() {
    alive = true;
    S.cancelled = false;
    render();
    load();
  }
  function stop() {
    alive = false;
    if (timer) { clearInterval(timer); timer = null; }
    // leaving the page cancels a running countdown: VELOX never restarts the PC behind the user's back
    if (S.stage === 'counting') { S.stage = 'ready'; S.steps.restart = { state: 'wait', text: 'Abgebrochen, weil du die Seite verlassen hast.' }; }
    S.cancelled = true;
  }
  const offA = ctx.on && ctx.on('analysis', () => { if (el.isConnected && !busy()) load(); });
  const offR = ctx.on && ctx.on('bios-recheck', () => { if (el.isConnected) { if (S.stage === 'restarted') showChecked(); else if (S.restarted === false && (ctx.cache.biosAuto || {}).recheck && (ctx.cache.biosAuto.recheck.checked)) { S.stage = 'checked'; S.steps.check = { state: 'done', text: 'Nach dem Neustart geprüft.' }; render(); } } });

  // silent gate: the card exists only while Claude Code is ready (the card "Mit Claude Code freischalten" is shown by the analysis card above)
  const box = h('div', { class: 'oc-wrap' }, el);
  const gate = () => {
    const ready = ccReady(ctx);
    if (ready && !on) { on = true; start0(); } else if (!ready && on) { on = false; render(); }
    box.hidden = !ready;
  };
  const offG = ctx.on && ctx.on('ai-status', () => { if (box.isConnected || !on) gate(); });
  gate();
  loadAiStatus(ctx).then(gate).catch(() => {});
  /** The goals this card lists (the BIOS plan below does not repeat them). Empty while the card is not shown. */
  const goalIds = () => (isActive() ? new Set(arr(S.plan.goals).map(g => g.goal)) : new Set());
  return { el: box, inner: el, actionEl, start: start0, stop, state: S, reload: load, active: isActive, goalIds };
}
