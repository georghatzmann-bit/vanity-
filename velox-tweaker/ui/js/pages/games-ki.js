// Spiele › KI-Optimierung (Teil der Seite "games", register: ui.components): the fully automatic pipeline of
// core/GamesAuto.ps1 as seen by the player - ONE confirmation sheet (what will be changed, why, with sources),
// then VELOX backs up, measures, applies, measures again and keeps or takes back by itself.
// This file only draws and starts jobs (game-auto); every decision is made by the backend.
// Also: the "waiting" banner of the page (GET /api/games/state -> pending[]) and the helpers shared with the profile drawer.
import { icon } from '../icons.js';
import { h, clear, button, badge, dialog, toast, plural } from '../ui.js';
import { request } from '../api.js';
import { EFFECT_RISK, displayName } from '../gamekit.js';
import { ccGuard, ccRequire } from './settings-ai.js';   // VELOX 4.1: the KI optimisation needs Claude Code (core/AiGate.ps1)

/** What the unlock card says for the KI optimisation of a game (one place for the tile and the drawer). */
export const KI_GATE = { feature: 'games-ki', why: 'Claude Code recherchiert die besten Einstellungen für dein Spiel und deinen PC. VELOX prüft jeden Vorschlag, sichert vorher, wendet an, misst und nimmt zurück, was nichts bringt.', free: 'Frei: Spiele-Boost mit „Auto“ und „Angepasst“ und das Messen.' };
export const requireClaudeCode = (ctx) => ccRequire(ctx, Object.assign({ dialogTitle: 'KI-Optimierung braucht Claude Code' }, KI_GATE));

// ------------------------------------------------------------------ state of the pipeline (GET /api/games/state, GET /api/games/auto/<id>)
export async function loadGamesState(ctx) {
  try { ctx.cache.gamesState = await request('GET', '/api/games/state', undefined, { quietNetwork: true, timeout: 8000 }); }
  catch { ctx.cache.gamesState = ctx.cache.gamesState || null; }
  return ctx.cache.gamesState;
}
export async function loadRun(runId) {
  try { return await request('GET', '/api/games/auto/' + encodeURIComponent(runId), undefined, { quietNetwork: true, timeout: 8000 }); } catch { return null; }
}
/** The newest run of one game from the state answer (a short row, not the whole run). */
export function lastRunOf(ctx, gameId) {
  const st = ctx.cache.gamesState;
  return ((st && st.runs) || []).find(r => r.gameId === gameId) || null;
}
export function pendingOf(ctx, gameId) {
  const st = ctx.cache.gamesState;
  return ((st && st.pending) || []).find(p => p.gameId === gameId) || null;
}

// ------------------------------------------------------------------ small pieces
export const riskChip = (risk) => { const r = EFFECT_RISK[risk] || EFFECT_RISK.safe; return h('span', { class: 'badge badge-' + r.tone, 'data-risk': risk, title: 'Risiko: ' + r.label }, h('span', { text: r.label })); };
const safeUrl = (u) => /^https?:\/\//i.test(String(u || '')) ? String(u) : '';

/** List of sources as links (opens in the browser); "geprüft" = VELOX read the page and found the claim. */
export function sourceLinks(list) {
  const items = (list || []).filter(s => s && safeUrl(s.url));
  if (!items.length) return null;
  return h('ul', { class: 'gk-sources', 'aria-label': 'Quellen' }, items.map(s => h('li', {},
    h('a', { href: safeUrl(s.url), target: '_blank', rel: 'noopener noreferrer' }, icon('external', 13), h('span', { text: s.title || s.url })),
    s.kind === 'official' ? h('span', { class: 'gk-tag', text: 'offiziell' }) : null,
    s.verified === true ? h('span', { class: 'gk-tag gk-tag-ok', text: 'geprüft', title: 'VELOX hat die Seite aufgerufen und die Aussage dort gefunden.' }) : null,
    s.verified === false ? h('span', { class: 'gk-tag', text: 'nicht geprüft', title: 'VELOX konnte die Seite nicht lesen – nimm die Quelle als Hinweis, nicht als Beleg.' }) : null)));
}

const STEP_WORD = { done: 'erledigt', waiting: 'wartet', pending: 'noch offen', skipped: 'übersprungen', error: 'fehlgeschlagen', failed: 'fehlgeschlagen', running: 'läuft' };
const STEP_ICON = { done: 'check', waiting: 'clock', skipped: 'minus', error: 'x', failed: 'x', running: 'refresh' };
/** The steps of a run as a timeline (backup, measure, apply, ...). */
export function timeline(run) {
  const ol = h('ol', { class: 'gk-steps', 'data-testid': 'game-timeline' });
  for (const s of (run && run.steps) || []) {
    ol.appendChild(h('li', { class: 'gk-step', 'data-status': s.status, 'data-step': s.id },
      h('span', { class: 'gk-step-dot', 'aria-hidden': 'true' }, STEP_ICON[s.status] ? icon(STEP_ICON[s.status], 12) : null),
      h('div', { class: 'gk-step-text' }, h('span', { class: 'gk-step-label', text: s.label }), s.note ? h('span', { class: 'gk-step-note', text: s.note }) : null),
      h('span', { class: 'sr-only', text: STEP_WORD[s.status] || '' })));
  }
  return ol;
}

const fromTo = (c) => (c.fromLabel || c.toLabel) ? h('span', { class: 'gk-fromto' }, h('span', { class: 'gk-from', text: c.fromLabel || '–' }), icon('arrowRight', 13), h('span', { class: 'gk-to', text: c.toLabel || '–' })) : null;

function changeRow(c) {
  return h('li', { class: 'gk-change', 'data-kind': c.kind || '' },
    h('div', { class: 'gk-change-head' }, h('span', { class: 'gk-change-label', text: c.label }), riskChip(c.risk), c.lowersQuality ? h('span', { class: 'gk-tag', text: 'weniger Grafik' }) : null),
    fromTo(c),
    c.why ? h('p', { class: 'gk-why', text: c.why }) : null,
    c.tradeoff ? h('p', { class: 'gk-trade' }, h('strong', { text: 'Preis: ' }), c.tradeoff) : null,
    sourceLinks(c.sources));
}
function extraRow(x) {
  return h('li', { class: 'gk-change' },
    h('div', { class: 'gk-change-head' }, h('span', { class: 'gk-change-label', text: x.label }), riskChip(x.risk)),
    x.why ? h('p', { class: 'gk-why', text: x.why }) : null,
    x.tradeoff ? h('p', { class: 'gk-trade' }, h('strong', { text: 'Preis: ' }), x.tradeoff) : null);
}
const section = (title, ...kids) => h('section', { class: 'gk-section' }, h('h3', { class: 'gk-h', text: title }), ...kids);
const fold = (title, ...kids) => h('details', { class: 'gk-fold' }, h('summary', {}, h('span', { text: title }), icon('chevronDown', 14)), h('div', { class: 'gk-fold-body' }, ...kids));

// ------------------------------------------------------------------ the one confirmation sheet
/** Shows the finished plan and resolves true when the player confirms. Nothing has been changed at this point. */
export function planSheet(g, run) {
  const plan = run.plan || {};
  const changes = plan.changes || [], extras = plan.extras || [], rejected = plan.rejected || [], manual = plan.manual || [];
  const body = h('div', { class: 'gk-sheet', 'data-testid': 'game-ki-sheet' },
    plan.fallback ? h('div', { class: 'gk-note gk-note-warn' }, icon('info', 16), h('p', { text: 'Die Web-Recherche der KI war nicht erreichbar' + (plan.fallback.reason ? ' (' + plan.fallback.reason + ')' : '') + '. VELOX nutzt stattdessen sein geprüftes Wissen zu diesem Spiel.' })) : null,
    plan.summary ? h('p', { class: 'gk-summary', text: plan.summary }) : null,
    section('Das macht VELOX', h('ul', { class: 'gk-list' }, (run.willDo || []).map(t => h('li', { text: t })))),
    changes.length ? section(plural(changes.length, 'Änderung', 'Änderungen') + ' an Spiel und Windows', h('ul', { class: 'gk-changes' }, changes.map(changeRow))) : null,
    extras.length ? section(plural(extras.length, 'Wirkung', 'Wirkungen') + ' aus dem Spiele-Profil', h('ul', { class: 'gk-changes' }, extras.map(extraRow))) : null,
    !changes.length && !extras.length ? h('p', { class: 'gk-empty', text: 'Die KI hat nichts gefunden, was sich für dieses Spiel und deinen PC lohnt. Es würde nichts geändert.' }) : null,
    plan.sourcesVerified !== undefined && (plan.sources || []).length ? h('p', { class: 'gk-trust', text: plan.sourcesVerified + ' von ' + (plan.sources || []).length + ' Quellen hat VELOX selbst aufgerufen und geprüft.' }) : null,
    manual.length ? fold(plural(manual.length, 'Hinweis', 'Hinweise') + ' für dich im Spiel (VELOX ändert dort nichts)', h('ul', { class: 'gk-list' }, manual.map(m => h('li', { text: m.text })))) : null,
    rejected.length ? fold(plural(rejected.length, 'Vorschlag', 'Vorschläge') + ' nicht übernommen', h('ul', { class: 'gk-list' }, rejected.map(r => h('li', {}, h('strong', { text: r.what + ': ' }), r.reason)))) : null,
    plan.sent ? fold('Was an die KI geht', h('p', { class: 'gk-trade', text: 'Nur Hardware, Spielname, Ziel, erlaubte Werte und die Version des Spiels – nie Pfade, Ordnernamen oder persönliche Daten.' }), h('pre', { class: 'gk-pre mono', text: String(plan.sent) })) : null,
    section('So läuft es ab', timeline(run)));
  let entry;
  const cancel = button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-action': 'cancel', 'data-testid': 'game-ki-cancel' }, onClick: () => entry.close(false) });
  const ok = button({ label: changes.length || extras.length ? 'Bestätigen und starten' : 'Schließen', icon: changes.length || extras.length ? 'brain' : undefined, variant: 'primary', attrs: { 'data-action': 'confirm', 'data-testid': 'game-ki-confirm' }, onClick: () => entry.close(!!(changes.length || extras.length)) });
  entry = dialog({ title: 'KI-Optimierung: ' + displayName(g), text: 'Prüfe, was passieren soll. Mit einem Klick bestätigst du den ganzen Ablauf – danach läuft er von allein.', icon: 'brain', wide: true, body, footer: [cancel, ok], label: 'KI-Optimierung bestätigen' });
  entry.panel.classList.add('dialog-sheet');   // long plan: the text scrolls, the buttons stay in view
  return entry.done.then(Boolean);
}

// ------------------------------------------------------------------ run it
/** Plan -> one sheet -> run. Resolves with the run (or null when nothing happened). */
export async function startKi(ctx, g, opts = {}) {
  const name = displayName(g);
  const pj = await ctx.runJob('game-auto', { id: g.id, phase: 'plan', goal: opts.goal || undefined }, { title: 'KI recherchiert für ' + name, subtitle: 'Es wird noch nichts an deinem PC geändert.', icon: 'brain', quiet: true });
  if (!pj || pj.status !== 'done') return null;
  const planned = pj.result && pj.result.run;
  if (!planned) return null;
  const yes = await planSheet(g, planned);
  if (!yes) {
    ctx.runJob('game-auto', { id: g.id, runId: planned.id, phase: 'cancel' }, { overlay: false, quiet: true, quietBusy: true, quietCancel: true }).then(() => { if (opts.onChange) opts.onChange(null); });
    toast({ type: 'info', title: 'Nichts geändert', text: 'Der Plan wurde verworfen.' });
    return null;
  }
  const rj = await ctx.runJob('game-auto', { id: g.id, runId: planned.id, phase: 'run', confirmed: true }, { title: 'Dein Spiel wird optimiert', subtitle: name + ' – Sicherung, Messung, Anwendung', icon: 'brain', quiet: true });
  if (!rj || rj.status !== 'done') return null;
  const run = rj.result && rj.result.run;
  if (run) runToast(run, name);
  if (opts.onChange) opts.onChange(run);
  return run;
}
function runToast(run, name) {
  if (run.status === 'failed') toast({ type: 'error', title: name + ': nicht abgeschlossen', text: run.error || run.statusText });
  else if (run.status === 'done') toast({ type: 'ok', title: name + ': fertig', text: (run.report && run.report.headline) || run.statusText });
  else toast({ type: 'info', title: name + ': angewendet', text: run.statusText });
}

/** Continues a run that waited for the game (start or close). */
export async function resumeRun(ctx, run, opts = {}) {
  const gameId = run.gameId;
  const j = await ctx.runJob('game-auto', { id: gameId, runId: run.runId || run.id, phase: 'resume' }, { title: 'KI-Optimierung wird abgeschlossen', subtitle: 'VELOX misst und entscheidet.', icon: 'brain', quiet: true, quietBusy: !!opts.quiet, overlay: opts.overlay !== false });
  if (!j || j.status !== 'done') return null;
  await loadGamesState(ctx);
  const full = await loadRun(run.runId || run.id);
  if (full && !opts.quiet) runToast(full, run.name || '');
  else if (full && (full.status === 'done' || full.status === 'failed')) runToast(full, run.name || '');
  return full;
}
export async function undoRun(ctx, gameId, runId) {
  const j = await ctx.runJob('game-auto', { id: gameId, runId, phase: 'undo' }, { overlay: false, quiet: true });
  if (!j || j.status !== 'done') return null;
  toast({ type: 'ok', title: 'Zurückgenommen', text: 'Alles, was die KI-Optimierung geändert hat, ist wieder wie vorher.' });
  await loadGamesState(ctx);
  return j.result && j.result.run;
}
export async function cancelRun(ctx, gameId, runId) {
  const j = await ctx.runJob('game-auto', { id: gameId, runId, phase: 'cancel' }, { overlay: false, quiet: true, quietCancel: true });
  await loadGamesState(ctx);
  return j && j.status === 'done' ? (j.result && j.result.run) : null;
}

// ------------------------------------------------------------------ the panel of level "KI" in the profile drawer
const OUTCOME = { 'kept-better': 'Behalten – messbar besser', 'kept-same': 'Behalten – kein messbarer Unterschied', 'partly-reverted': 'Teilweise zurückgenommen', reverted: 'Zurückgenommen – es wurde schlechter', 'kept-unverified': 'Behalten – ohne Vorher-Messung', unmeasured: 'Behalten – nicht gemessen' };

export function kiPanel(ctx, g, { goal, onChange } = {}) {   // the description of the level is drawn by the drawer above it
  const wrap = h('div', { class: 'gp-ki', 'data-testid': 'game-ki-panel' });
  const runBox = h('div', { class: 'gp-ki-run' });
  let run = null;
  const startBtn = button({ label: 'KI-Optimierung starten', icon: 'brain', variant: 'primary', attrs: { 'data-testid': 'game-ki-btn' }, onClick: async () => {
    startBtn.disabled = true; startBtn.setAttribute('aria-busy', 'true');
    try { const r = await startKi(ctx, g, { goal, onChange: () => { if (onChange) onChange(); } }); if (r) { run = r; } } finally { startBtn.disabled = false; startBtn.removeAttribute('aria-busy'); }
    await refresh();
  } });
  wrap.append(
    h('ul', { class: 'gp-ki-facts' },
      h('li', {}, icon('shieldCheck', 15), h('span', { text: 'Nur geprüfte Einstellungen – alles andere wird verworfen.' })),
      h('li', {}, icon('undo', 15), h('span', { text: 'Vorher gesichert, alles lässt sich zurücknehmen.' })),
      h('li', {}, icon('gauge', 15), h('span', { text: 'Vorher und nachher gemessen. Keine FPS-Versprechen.' }))),
    h('div', { class: 'gp-ki-actions' }, ccGuard(ctx, Object.assign({ compact: true, unlocked: () => startBtn }, KI_GATE))),
    runBox);

  function paintRun() {
    clear(runBox);
    if (!run) return;
    const open = !!run.open;
    const rep = run.report;
    const head = h('div', { class: 'gp-ki-head' },
      h('span', { class: 'gp-ki-status', 'data-status': run.status, 'data-testid': 'game-ki-status', text: run.statusText || run.status }),
      run.outcome ? badge(OUTCOME[run.outcome] || run.outcome, run.outcome === 'reverted' ? 'warn' : 'ok') : null);
    const acts = h('div', { class: 'gp-ki-run-actions' });
    const pend = pendingOf(ctx, run.gameId);
    if (open && pend && pend.ready) acts.appendChild(button({ label: 'Jetzt fortsetzen', icon: 'play', variant: 'secondary', size: 'sm', attrs: { 'data-testid': 'game-ki-resume' }, onClick: async () => { const r = await resumeRun(ctx, { gameId: run.gameId, runId: run.id, name: displayName(g) }); if (r) run = r; paintRun(); if (onChange) onChange(); } }));
    if (open) acts.appendChild(button({ label: 'Abbrechen', variant: 'ghost', size: 'sm', attrs: { 'data-testid': 'game-ki-abort' }, onClick: async () => { const r = await cancelRun(ctx, run.gameId, run.id); if (r) run = r; paintRun(); if (onChange) onChange(); } }));
    if (run.canUndo) acts.appendChild(button({ label: 'Alles rückgängig', icon: 'undo', variant: 'secondary', size: 'sm', attrs: { 'data-testid': 'game-ki-undo' }, onClick: async () => { const r = await undoRun(ctx, run.gameId, run.id); if (r) run = r; paintRun(); if (onChange) onChange(); } }));
    runBox.append(...[head,
      rep ? h('div', { class: 'gp-ki-report', 'data-testid': 'game-ki-report' }, h('strong', { text: rep.headline }), rep.text ? h('p', { text: rep.text }) : null, rep.honesty ? h('p', { class: 'gp-fine', text: rep.honesty }) : null) : null,
      timeline(run), acts.children.length ? acts : null].filter(Boolean));
  }
  async function refresh() {
    await loadGamesState(ctx);
    const row = lastRunOf(ctx, g.id);
    run = row ? await loadRun(row.id) : null;
    paintRun();
  }
  refresh();
  return wrap;
}

// ------------------------------------------------------------------ the waiting banner of the page
/**
 * One row per run that waits for its game (start or close): what it waits for, and "Jetzt fortsetzen" once the game did it.
 * The page polls GET /api/games/state; when a run is `ready` the page resumes it by itself (the pipeline is automatic).
 */
export function pendingBanner(ctx, { onResume } = {}) {
  const box = h('section', { class: 'card gp-pending', hidden: true, 'data-testid': 'games-pending', 'aria-live': 'polite' });
  function paint() {
    const list = ((ctx.cache.gamesState && ctx.cache.gamesState.pending) || []);
    box.hidden = !list.length;
    clear(box);
    for (const p of list) {
      box.appendChild(h('div', { class: 'gp-pending-row', 'data-run': p.runId, 'data-ready': String(!!p.ready) },
        h('span', { class: 'gp-pending-ic' }, icon(p.ready ? 'play' : 'clock', 18)),
        h('div', { class: 'gp-pending-text' }, h('strong', { text: p.name + ': KI-Optimierung wartet' }), h('span', { text: p.text })),
        button({ label: p.ready ? 'Jetzt fortsetzen' : 'Wartet', icon: p.ready ? 'play' : undefined, variant: p.ready ? 'primary' : 'ghost', size: 'sm', disabled: !p.ready, attrs: { 'data-testid': 'game-resume' }, onClick: () => onResume && onResume(p) })));
    }
  }
  paint();
  return { el: box, paint };
}
