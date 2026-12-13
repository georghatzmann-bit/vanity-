// KI-Analyse (VELOX 4.1, core/AiAnalyze.ps1, docs/ARCHITECTURE.md section 9b) - a component of the page "advisor" (KI-Vorschlag), also mounted
// as a card on BIOS > BIOS-Check. With Claude Code VELOX reads the facts of the PC (read-only), Claude Code decides what fits THIS
// system (tweaks, BIOS goals with their way, game profiles, order, reasons) and VELOX checks every entry. This file shows the result:
//   loadAnalysis / runAnalysis   the stored analysis (GET /api/ai/analysis) and the job ai-analyze
//   analysisSummary(an)          the short picture: counts, the first reasons, what stays with the user
//   openAnalysisPlan(ctx, an)    the ONE preview (a tick per step, the reason of each) -> ONE confirmation -> job ai-analyze-apply -> report
//   analysisCard(ctx)            the card of the BIOS-Check: unlocked = "VELOX hat deinen PC analysiert ..." + one click; locked = the
//                                free way (the BIOS-Plan) and the card "Mit Claude Code freischalten"
// Claude Code decides, VELOX only runs checked steps. On ASUS / MSI / Gigabyte / ASRock the last press in the BIOS stays with the user.
import { icon } from '../icons.js';
import { request } from '../api.js';
import { h, clear, button, checkbox, drawer, dialog, badge, riskBadge, toast, plural, spinner } from '../ui.js';
import { ccGuard } from './settings-ai.js';

const STEP_TITLE = { tweaks: 'Windows-Anpassungen', games: 'Spiel-Profile', 'bios-settings': 'BIOS – VELOX setzt es selbst', 'bios-menu': 'BIOS – mit deiner Liste, den letzten Druck machst du', 'bios-update': 'BIOS-Update' };
const STEP_ICON = { tweaks: 'sliders', games: 'gamepad', 'bios-settings': 'board', 'bios-menu': 'layers', 'bios-update': 'download' };

/** The stored analysis (never starts Claude Code). Resolves { stored, result } and keeps it in ctx.cache.analysis. */
export async function loadAnalysis(ctx, { force = false } = {}) {
  const c = ctx.cache;
  if (!force && c.analysis && c.analysis.loaded) return c.analysis;
  let r = null;
  try { r = await request('GET', '/api/ai/analysis', undefined, { quietNetwork: true }); } catch { r = null; }
  c.analysis = Object.assign({}, c.analysis || {}, { loaded: true, stored: !!(r && r.stored), result: r && r.result ? r.result : null, at: r && r.at ? r.at : null });
  return c.analysis;
}

/**
 * Runs the analysis (job ai-analyze). params: { goal, text, allowRisky, force, auto }. jobOpts go to ctx.runJob. Resolves the job.
 * A finished analysis is kept in ctx.cache.analysis and announced with the event "analysis".
 */
export async function runAnalysis(ctx, params, jobOpts = {}) {
  const c = ctx.cache;
  c.analysisRunning = true; ctx.emit('analysis');
  let job = null;
  try { job = await ctx.runJob('ai-analyze', params || {}, Object.assign({ quiet: true }, jobOpts)); }
  finally { c.analysisRunning = false; }
  if (job && job.status === 'done' && job.result) {
    c.analysis = { loaded: true, stored: true, result: job.result, at: job.result.at || new Date().toISOString() };
  }
  ctx.emit('analysis');
  return job;
}

const tName = (ctx, id) => (ctx.byId.get(id) || {}).name || id;
const openTweaks = (ctx, an) => (an.tweaks || []).filter(t => ctx.byId.get(t.id) && !ctx.isApplied(t.id));

/** counts + the honest line about who does the last press */
export function analysisSummary(ctx, an, { compact = false } = {}) {
  const bios = an.bios || {};
  const steps = bios.steps || [];
  const wmi = steps.filter(s => s.way === 'wmi').length;
  const menu = steps.length - wmi;
  const chips = [];
  const nt = openTweaks(ctx, an).length;
  if (nt) chips.push(['sliders', plural(nt, 'Windows-Anpassung', 'Windows-Anpassungen')]);
  if ((an.games || []).length) chips.push(['gamepad', plural(an.games.length, 'Spiel-Profil', 'Spiel-Profile')]);
  if (wmi) chips.push(['board', plural(wmi, 'BIOS-Einstellung', 'BIOS-Einstellungen') + ' – VELOX setzt sie selbst']);
  if (menu) chips.push(['layers', plural(menu, 'BIOS-Punkt', 'BIOS-Punkte') + ' mit Menüpfad – du machst den letzten Druck']);
  // compact (BIOS-Check page): the update has its own line in the page head and the BIOS steps are the plan right below - each item once
  if (bios.update && !compact) chips.push(['download', bios.update.latest ? 'BIOS-Update ' + bios.update.latest + ' gefunden' : 'Dein BIOS ist alt – Update über den Stick möglich']);
  const reasons = [];
  for (const t of openTweaks(ctx, an).slice(0, 2)) reasons.push(tName(ctx, t.id) + ': ' + t.reason);
  // the reason never repeats the title (4.2.3: "Titel: Titel: …") - an older stored analysis may still start with it
  if (!compact) for (const s of steps.slice(0, 2)) reasons.push(s.title + ': ' + stripTitle(s.reason, s.title));
  const total = nt + (an.games || []).length + steps.length + (bios.update ? 1 : 0);
  const lastPress = bios.lastPress && (menu || bios.update);
  return { chips, reasons, total, lastPress, vendor: bios.vendorName || '' };
}

/** "RAM-Profil: RAM-Profil: …" -> the reason without its title in front. */
export function stripTitle(reason, title) {
  let r = String(reason || '').trim(); const t = String(title || '').trim();
  for (let i = 0; i < 2 && t && r.length > t.length && r.toLowerCase().startsWith(t.toLowerCase()); i++) {
    const m = /^\s*[:\u2013\u2014-]\s*/.exec(r.slice(t.length));
    if (!m) break;
    r = r.slice(t.length + m[0].length).trim();
  }
  return r ? r[0].toUpperCase() + r.slice(1) : r;
}

/** The honest line under every analysis. */
export function honestLine(an) {
  const bios = (an && an.bios) || {};
  return 'Claude Code entscheidet, was zu deinem System passt – VELOX prüft jeden Schritt und führt nur Geprüftes aus' + (bios.lastPress ? '. Bei ' + (bios.vendorName || 'deinem Mainboard') + ' gibt es keine offizielle Schnittstelle fürs BIOS: VELOX bereitet alles vor, den letzten Druck im BIOS machst du.' : '.');
}

/**
 * VELOX 4.2: ONE pass for the BIOS-Check card "Alles vorbereiten" (bios-oneclick.js): the ticked BIOS goals of the stored analysis through the same job as the preview
 * (ai-analyze-apply, no Windows tweaks, no games). Everything that starts this job lives in this file (register: capability plan.analyze, owner advisor).
 * Resolves the job (null = did not run).
 */
export function applyAnalysisBios(ctx, analysisId, { goals, password } = {}) {
  return ctx.runJob('ai-analyze-apply', { id: analysisId, tweaks: [], games: [], bios: goals || [], password: password || undefined },
    { title: 'BIOS-Einstellungen werden gesetzt', subtitle: 'Alles in einem Durchgang – BitLocker wird für den Neustart pausiert.', quiet: true, autoClose: true });
}

// ------------------------------------------------------------------ the ONE preview + confirmation + report

/**
 * The preview of an analysis: every step with its reason and a tick; ONE confirmation runs everything that is ticked
 * (job ai-analyze-apply). Resolves the report ({ ok, report }) or null when the user cancelled.
 */
export function openAnalysisPlan(ctx, an, { onDone } = {}) {
  const bios = an.bios || {};
  const sel = { tweaks: new Set(openTweaks(ctx, an).map(t => t.id)), games: new Set((an.games || []).map(g => g.id)), bios: new Set((bios.steps || []).filter(s => s.preselected).map(s => s.goal)), update: false, ack: false };
  const listeners = [];
  const bump = () => listeners.forEach(f => f());
  const row = ({ title, reason, tick, badges, testid, id }) => {
    const cb = tick ? checkbox({ checked: tick.checked, onChange: (v) => { tick.set(v); bump(); }, cls: 'pvw-cb' }) : null;
    if (cb) cb.input.setAttribute('aria-label', title);
    return h('li', { class: 'pv-item an-row', 'data-testid': testid, 'data-id': id }, cb,
      h('div', { class: 'pv-text' }, h('div', { class: 'pv-name', text: title }), reason ? h('div', { class: 'pv-desc', text: reason }) : null),
      h('div', { class: 'pv-badges' }, badges));
  };
  const order = (an.order || []).map(o => o.step);
  const why = new Map((an.order || []).map(o => [o.step, o.why]));
  const sections = [];
  const sect = (key, rows, note) => {
    if (!rows.length) return;
    sections.push(h('section', { class: 'an-sect', 'data-testid': 'an-sect-' + key },
      h('div', { class: 'an-sect-head' }, icon(STEP_ICON[key] || 'sliders', 16), h('strong', { text: (sections.length + 1) + '. ' + STEP_TITLE[key] })),
      why.get(key) ? h('p', { class: 'fine an-why', text: why.get(key) }) : null,
      note ? h('p', { class: 'fine an-note', text: note }) : null,
      h('ul', { class: 'pv-list' }, rows)));
  };
  const rowsFor = {
    tweaks: () => (an.tweaks || []).filter(t => ctx.byId.get(t.id)).map(t => {
      const tw = ctx.byId.get(t.id); const done = ctx.isApplied(t.id);
      return row({ title: tw.name, reason: t.reason, id: t.id, testid: 'an-tweak', tick: done ? null : { checked: sel.tweaks.has(t.id), set: (v) => { if (v) sel.tweaks.add(t.id); else sel.tweaks.delete(t.id); } }, badges: [done ? badge('Schon aktiv', 'ok', 'check') : riskBadge(tw.risk)] });
    }),
    games: () => (an.games || []).map(g => row({ title: 'Spiel-Profil: ' + g.name, reason: g.reason, id: g.id, testid: 'an-game', tick: { checked: sel.games.has(g.id), set: (v) => { if (v) sel.games.add(g.id); else sel.games.delete(g.id); } }, badges: [badge('Lässt sich zurücknehmen', 'neutral', 'undo')] })),
    'bios-settings': () => (bios.steps || []).filter(s => s.way === 'wmi').map(s => biosRow(s)),
    'bios-menu': () => (bios.steps || []).filter(s => s.way === 'menu').map(s => biosRow(s)),
    'bios-update': () => bios.update ? [row({ title: bios.update.latest ? 'BIOS-Update ' + (bios.update.current || '') + ' → ' + bios.update.latest : 'BIOS ' + (bios.update.current || '') + ' aktualisieren (Datei aus dem Download-Ordner)', reason: bios.update.reason, id: 'update', testid: 'an-update',
      tick: bios.update.auto ? { checked: sel.update, set: (v) => { sel.update = v; if (!v) sel.ack = false; } } : null, badges: [badge(bios.update.wayLabel, 'neutral', 'download'), riskBadge('risky')] })] : []
  };
  function biosRow(s) {
    return row({ title: s.title, reason: s.reason, id: s.goal, testid: 'an-bios', tick: { checked: sel.bios.has(s.goal), set: (v) => { if (v) sel.bios.add(s.goal); else sel.bios.delete(s.goal); } },
      badges: [s.optional ? badge('Optional – von Claude Code ausgewählt', 'neutral', 'sparkles') : null, s.levelText ? badge('Stufe: ' + (s.level || ''), 'neutral', 'shieldCheck') : null, badge(s.way === 'wmi' ? 'VELOX setzt es selbst' : 'Du machst den letzten Druck', 'neutral', s.way === 'wmi' ? 'bolt' : 'user'), riskBadge(s.risk)].filter(Boolean) });
  }
  for (const key of order) if (rowsFor[key]) sect(key, rowsFor[key](), key === 'bios-menu' ? 'VELOX schreibt dir die Liste mit den Menüpfaden deines Boards, startet auf Wunsch den Neustart ins BIOS und prüft danach selbst, was jetzt gilt.' : key === 'bios-update' && !bios.update.auto ? 'Dieses Update bereitet VELOX vor (Stick, Neustart ins BIOS) – geflasht wird im BIOS von dir. Das startest du danach unter BIOS › BIOS-Update.' : null);
  const dropped = (an.dropped || []);
  const drop = dropped.length ? h('details', { class: 'pv-sect an-dropped', 'data-testid': 'an-dropped' }, h('summary', {}, icon('chevronRight', 14), h('span', { text: 'Nicht übernommen' }), h('span', { class: 'pv-count', text: String(dropped.length) })),
    h('ul', { class: 'pv-list' }, dropped.map(d => h('li', { class: 'pv-item pv-na' }, h('div', { class: 'pv-text' }, h('div', { class: 'pv-name', text: d.kind === 'tweak' ? tName(ctx, d.id) : d.id }), h('div', { class: 'pv-desc', text: d.reason })))))) : null;

  const pass = h('input', { class: 'input', type: 'password', placeholder: 'BIOS-Passwort (wird nirgends gespeichert)', autocomplete: 'off', spellcheck: 'false', 'aria-label': 'BIOS-Passwort', 'data-testid': 'an-password' });
  const passBox = h('div', { class: 'an-pass', hidden: true }, icon('lock', 15), h('span', { text: 'Dein BIOS hat ein Passwort. VELOX braucht es nur für diesen einen Aufruf.' }), pass);
  const ackBox = checkbox({ checked: false, label: 'Ich habe die Warnung gelesen: Netzteil bleibt dran, während des BIOS-Updates schalte ich nichts aus.', onChange: (v) => { sel.ack = v; bump(); }, cls: 'an-ack' });
  ackBox.hidden = true; ackBox.input.dataset.testid = 'an-ack';
  const confirm = button({ label: 'Alles anwenden', icon: 'bolt', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'an-confirm' } });
  const cancel = button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-testid': 'an-cancel' } });
  const count = () => sel.tweaks.size + sel.games.size + sel.bios.size + (sel.update ? 1 : 0);
  const paint = () => {
    const n = count();
    const wmiTicked = (bios.steps || []).some(s => s.way === 'wmi' && sel.bios.has(s.goal));
    passBox.hidden = !(wmiTicked && bios.passwordSet === true);
    ackBox.hidden = !sel.update;
    confirm.disabled = n === 0 || (sel.update && !sel.ack);
    confirm.querySelector('.btn-label').textContent = n ? 'Alles anwenden (' + n + ')' : 'Nichts ausgewählt';
  };
  listeners.push(paint);
  const note = h('p', { class: 'fine an-honest', text: honestLine(an) });
  const body = h('div', { class: 'an-plan', 'data-testid': 'an-plan' },
    h('p', { class: 'an-lead', text: an.summary || '' }),
    ...(sections.length ? sections : [h('p', { class: 'fine', text: 'Claude Code schlägt für deinen PC gerade nichts vor – er ist schon gut eingestellt.' })]),
    drop, passBox, ackBox, note);
  let entry;
  return new Promise((resolve) => {
    entry = drawer({ title: 'Dein Plan von Claude Code', subtitle: 'Noch ist nichts passiert. Du kannst jeden Schritt abwählen.', icon: 'brain', body, footer: [cancel, confirm], label: 'Plan der KI-Analyse' });
    paint();
    cancel.addEventListener('click', () => { entry.close(false); resolve(null); });
    entry.done.then(() => resolve(null));
    confirm.addEventListener('click', async () => {
      confirm.disabled = true;
      const params = { id: an.id, tweaks: [...sel.tweaks], games: [...sel.games], bios: [...sel.bios], update: sel.update, updateAck: sel.ack, password: pass.value || undefined };
      entry.close(true);
      pass.value = '';
      const job = await ctx.runJob('ai-analyze-apply', params, { title: 'Dein PC wird nach der Analyse eingestellt', subtitle: 'Sicherung, Anwenden, Prüfen – Schritt für Schritt in der Reihenfolge von Claude Code.', quiet: true, autoClose: true });
      if (!job || job.status !== 'done') { resolve(null); return; }
      const rep = job.result || {};
      if (rep.needsPassword) { toast({ type: 'warn', title: 'BIOS-Passwort nötig', text: rep.message || '' }); resolve(null); return; }
      ctx.emit('backups');
      showAnalysisReport(ctx, an, rep, onDone);
      resolve({ ok: true, report: rep });
    });
  });
}

/** The report: what ran, the Plan-Motor's report for the Windows part (with "Alles rückgängig"), what is left for the user. */
function showAnalysisReport(ctx, an, rep, onDone) {
  let entry;
  const lines = h('ul', { class: 'rp-lines an-lines', 'data-testid': 'an-report-lines' }, (rep.steps || []).map(s => h('li', { class: 'rp-line' + (s.ok ? '' : ' is-warn'), 'data-step': s.step }, icon(s.ok ? 'checkCircle' : 'alert', 16), h('span', { text: s.text }))));
  const next = (rep.next || []).length ? h('div', { class: 'an-next', 'data-testid': 'an-next' }, h('h3', { class: 'an-next-title', text: 'Das bleibt für dich' }),
    h('ul', { class: 'pv-list' }, rep.next.map(n => h('li', { class: 'pv-item', 'data-id': n.id }, h('div', { class: 'pv-text' }, h('div', { class: 'pv-name', text: n.title }), h('div', { class: 'pv-desc', text: n.text })),
      h('div', { class: 'pv-badges' }, button({ label: 'Öffnen', size: 'sm', variant: 'secondary', icon: 'arrowRight', attrs: { 'data-testid': 'an-next-open' }, onClick: () => { entry.close(true); ctx.navigate(n.page || 'bios'); } })))))) : null;
  const biosUndo = rep.undo && rep.undo.biosBackupId ? button({ label: 'BIOS-Einstellungen zurücksetzen', icon: 'undo', variant: 'secondary', attrs: { 'data-testid': 'an-bios-undo' }, onClick: async () => {
    biosUndo.disabled = true;
    const j = await ctx.runJob('bios-settings-revert', { backupId: rep.undo.biosBackupId }, { quiet: true });
    if (j && j.status === 'done' && j.result && j.result.ok) { toast({ type: 'ok', title: 'BIOS-Einstellungen zurückgesetzt', text: 'Wirksam nach dem nächsten Neustart.' }); biosUndo.remove(); } else biosUndo.disabled = false;
  } }) : null;
  const planRep = rep.plan ? ctx.plan.report(rep.plan, { embedded: true, onClose: () => entry.close(true) }) : null;
  const head = h('div', { class: 'an-report-head' }, h('span', { class: 'an-report-ring' }, icon(rep.ok ? 'checkCircle' : 'alert', 24)), h('div', {}, h('strong', { class: 'an-report-title', text: rep.ok ? 'Dein PC ist nach der Analyse eingestellt.' : 'Nicht alles ging durch.' }), h('p', { class: 'fine', text: honestLine(an) })));
  const close = button({ label: 'Fertig', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'an-report-close' }, onClick: () => entry.close(true) });
  const body = h('div', { class: 'an-report', 'data-testid': 'an-report', 'data-ok': String(!!rep.ok) }, head, lines, planRep ? planRep.el : null, next, h('div', { class: 'rp-actions' }, biosUndo, close));
  entry = dialog({ title: 'Bericht der KI-Analyse', body, wide: true, icon: 'brain', dismissible: true });
  entry.done.then(() => onDone && onDone(rep));
  return entry;
}

// ------------------------------------------------------------------ the card of the BIOS-Check

/**
 * The card on BIOS > BIOS-Check. Unlocked (Claude Code ready): "VELOX hat deinen PC analysiert - das passt zu deinem System: ..." and
 * ONE click for the preview; the analysis runs by itself when hardware or BIOS changed (stored per fingerprint, at most once per visit
 * of the app per 30 minutes, switch in Einstellungen). Locked: the free way (BIOS-Plan) and the card "Mit Claude Code freischalten".
 */
export function analysisCard(ctx, { onApplied, compact = false } = {}) {
  const box = h('div', { class: 'an-card-wrap' });
  const unlocked = () => {
    const el = h('section', { class: 'card an-card', 'data-testid': 'an-card', 'aria-label': 'KI-Analyse deines PCs' });
    const paint = () => {
      clear(el);
      const c = ctx.cache;
      const an = c.analysis && c.analysis.result;
      el.dataset.state = c.analysisRunning ? 'running' : an ? 'ready' : 'none';
      el.appendChild(h('div', { class: 'an-card-head' }, h('span', { class: 'an-card-icon' }, icon('brain', 18)),
        h('div', { class: 'an-card-titles' }, h('span', { class: 'eyebrow', text: 'Claude Code' }), h('h2', { class: 'section-title', text: c.analysisRunning ? 'Claude Code analysiert deinen PC …' : an ? 'VELOX hat deinen PC analysiert – das passt zu deinem System' : 'Claude Code kennt deinen PC noch nicht' }))));
      if (c.analysisRunning) { el.appendChild(h('p', { class: 'fine an-wait' }, spinner(12), h('span', { text: 'VELOX hat die Fakten gelesen (nur lesend), Claude Code überlegt, was zu deinem System passt – meist 30 bis 90 Sekunden.' }))); return; }
      if (!an) {
        el.appendChild(h('p', { class: 'an-text', text: 'Claude Code liest dein BIOS und deinen PC und legt fest, was dazu passt – VELOX macht danach fast alles automatisch.' }));
        if (c.analysisError) el.appendChild(h('p', { class: 'fine an-error', 'data-testid': 'an-error', text: 'Die automatische Analyse hat nicht geklappt: ' + c.analysisError }));
        el.appendChild(h('div', { class: 'an-actions' }, button({ label: 'PC jetzt analysieren', icon: 'sparkles', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'an-run' }, onClick: () => start(true) })));
        return;
      }
      const sm = analysisSummary(ctx, an, { compact });
      el.appendChild(h('p', { class: 'an-text', 'data-testid': 'an-summary', text: an.summary || '' }));
      if (sm.chips.length) el.appendChild(h('ul', { class: 'an-chips', 'data-testid': 'an-chips' }, sm.chips.map(([ic, t]) => h('li', { class: 'an-chip' }, icon(ic, 14), h('span', { text: t })))));
      if (sm.reasons.length) el.appendChild(h('ul', { class: 'an-reasons' }, sm.reasons.map(t => h('li', { text: t }))));
      el.appendChild(h('p', { class: 'fine an-honest', text: honestLine(an) }));
      const go = button({ label: sm.total ? 'Ein Klick: Plan ansehen und anwenden' : 'Alles passt schon', icon: 'bolt', variant: 'primary', cls: 'btn-brand', disabled: !sm.total, attrs: { 'data-testid': 'an-open' }, onClick: async () => { await openAnalysisPlan(ctx, an, { onDone: () => { paint(); onApplied && onApplied(); } }); } });
      el.appendChild(h('div', { class: 'an-actions' }, go,
        button({ label: 'Neu analysieren', icon: 'refresh', variant: 'ghost', size: 'sm', attrs: { 'data-testid': 'an-rerun' }, onClick: () => start(true) }),
        button({ label: 'Alles ansehen', variant: 'ghost', size: 'sm', icon: 'arrowRight', attrs: { 'data-testid': 'an-more' }, onClick: () => ctx.navigate('advisor') })));
    };
    async function start(force) { await runAnalysis(ctx, { auto: !force, force: !!force }, { overlay: false, quietBusy: true, quietError: false }); }
    const off1 = ctx.on('analysis', () => { if (el.isConnected) paint(); else off1(); });
    const off2 = ctx.on('statuses', () => { if (el.isConnected) paint(); });
    paint();
    // by itself: read what is stored, then let the backend decide whether it still fits (same fingerprint -> instant, else a new analysis)
    (async () => {
      await loadAnalysis(ctx);
      if (el.isConnected) paint();
      const auto = (ctx.settings.ai || {}).autoAnalyze !== false;
      const last = ctx.cache.analysisAutoAt || 0;
      if (auto && !ctx.cache.analysisRunning && Date.now() - last > 30 * 60 * 1000) {
        ctx.cache.analysisAutoAt = Date.now();
        // a click of the user goes first (the job gives way, see runJob): then the next visit tries again
        ctx.whenIdle(() => { if (el.isConnected) runAnalysis(ctx, { auto: true }, { overlay: false, quietBusy: true, quietCancel: true, quietError: true, background: true }).then((j) => { if (!j || j.status !== 'done') ctx.cache.analysisAutoAt = 0; ctx.cache.analysisError = j && j.status === 'error' ? String(j.error || '') : ''; ctx.emit('analysis'); }); });
      }
    })();
    return el;
  };
  const locked = () => h('section', { class: 'card an-free', 'data-testid': 'an-free' },
    h('div', { class: 'an-card-head' }, h('span', { class: 'an-card-icon' }, icon('layers', 18)), h('div', { class: 'an-card-titles' }, h('span', { class: 'eyebrow', text: 'Ohne Claude Code' }), h('h2', { class: 'section-title', text: 'Dein BIOS-Plan Schritt für Schritt' }))),
    h('p', { class: 'an-text', text: 'Eine Liste mit allem, was für deinen PC im BIOS fehlt – mit den Menüpfaden deines Mainboards. VELOX startet auf Wunsch den Neustart ins BIOS, du kannst die Liste drucken oder aufs Handy holen, und nach dem Neustart prüft VELOX selbst, was jetzt gilt. Alles weiter unten auf dieser Seite.' }));
  // compact (the BIOS-Check page, 4.2.3): locked = only the small unlock card - the free BIOS-Plan is the page itself, no second card that says so
  box.appendChild(ccGuard(ctx, { feature: 'bios', compact, title: 'Mit Claude Code freischalten', why: 'Claude Code analysiert zuerst dein BIOS und deinen PC, legt dann die Methode und die Einstellungen fest, die zu deinem System passen – und VELOX macht fast alles automatisch, mit einer einzigen Bestätigung.',
    free: 'Frei: der BIOS-Plan mit Menüpfaden, Neustart ins BIOS, Drucken, aufs Handy und die Prüfung nach dem Neustart – dazu das Lesen der Update-Version.',
    unlocked, locked: compact ? null : locked }));
  return box;
}
