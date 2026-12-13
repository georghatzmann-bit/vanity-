// VELOX front end entry: app state (ctx), router, sidebar, top bar, staged changes,
// job runner with progress overlay, needs banners, command palette, splash and "ended" screens.
import { api, request, initToken, hasToken, on as onApi, pollJob, startHeartbeat, waitForBackend } from './api.js';
import { icon } from './icons.js';
import {
  h, clear, $, $$, toast, jobOverlay, confirmDialog, installEffects, countUp, plural, burst,
  viewTransition, openLayer, reducedMotion, overlayOpen, spinner, button, startHint, radioKeys
} from './ui.js';
import { tweakScore, textScore } from './search.js';
import { splash } from './splash.js';
// ---- VELOX 4 step E (Tempo): hint dots + "Hier zuerst" (hints.js), idle / visibility helpers (perf.js); VELOX 4.1: "Dein Plan" (roadmap.js), the one introduction
import { installHints, hintDot } from './hints.js';
import { installRoadmap } from './roadmap.js';
import { installPerf, idle } from './perf.js';
// ---- Themes & Motion (VELOX 2.0): colour themes + the app-wide motion system
import { applyThemeSettings } from './theme.js';
import { applyMotion, installMotion, pageTransition, glide, enterPage } from './motion.js';

import overview from './pages/overview.js';
import tweaks from './pages/tweaks.js';
import presets from './pages/presets.js';
import advisor from './pages/advisor.js';
import detweak from './pages/detweak.js';
import games from './pages/games.js';
import bios from './pages/bios.js';
import biosUpdate from './pages/bios-update.js';
import cleanup from './pages/cleanup.js';
import apps from './pages/apps.js';
import restorepoints from './pages/restorepoints.js';
import settings from './pages/settings.js';
// ---- PC-Doktor (VELOX 2.0)
import doctor from './pages/doctor.js';
// ---- Gaming Lab (VELOX 2.0)
import lab, { gamemode, mountLabChip } from './pages/lab.js';
// ---- Presets & KI (VELOX 2.0): "Frag VELOX" + Problem-Doktor
import assistant from './pages/assistant.js';
// ---- KI-Spiel-Tuner (VELOX 2.0)
import tuner from './pages/tuner.js';
// ---- VELOX 2.1: Verlauf (Zeitleiste), Profil teilen, Einrichtungs-Assistent (PC-Score lives on the Übersicht)
import timeline from './pages/timeline.js';
import share from './pages/share.js';
import maintenance from './pages/maintenance.js';
import { openSetup, setupOpen } from './pages/setup.js';
// ---- VELOX 3: the Netzwerk page; VELOX 4: one interface with "Erweitert" per area (ui/js/mode.js), the Plan-Motor (ui/js/plan.js)
import network from './pages/network.js';
import { SIMPLE_DESC, words, plainError, moreControlLink } from './mode.js';
import { installPlan } from './plan.js';

// VELOX 4: the page modules (leaves). WHERE a page sits - its area in the sidebar, its tab, whether the tab only shows
// behind "Erweitert" - is decided by data/register.json alone (GET /api/bootstrap -> register); nothing here orders or
// groups pages. docs/V4-ARCHITECTURE.md section 3; tests/ui/register-test.mjs checks that every page of the register
// has a module here and the other way round.
const PAGES = [overview, tweaks, advisor, presets, share, games, tuner, gamemode, lab, network, doctor, cleanup, bios, biosUpdate, apps, maintenance, assistant, timeline, detweak, restorepoints, settings];
const PAGE_BY_ID = new Map(PAGES.map(p => [p.id, p]));
const REG = { hubs: [], hubById: new Map(), hubOfPage: new Map(), page: new Map(), aliases: {}, order: [] };
function ingestRegister(reg) {
  let hubs = reg && Array.isArray(reg.hubs) ? reg.hubs : null;
  // a backend without the register (should not happen): every page is its own area, nothing is lost
  if (!hubs || !hubs.length) hubs = PAGES.map(p => ({ id: p.id, label: p.title, icon: p.icon, foot: p.id === 'settings', pages: [{ id: p.id, label: p.title, advanced: false, deep: true }] }));
  REG.hubs = hubs.map(h => Object.assign({}, h, { pages: (h.pages || []).filter(p => PAGE_BY_ID.has(p.id)) })).filter(h => h.pages.length);
  REG.hubById = new Map(REG.hubs.map(h => [h.id, h]));
  REG.hubOfPage = new Map(); REG.page = new Map(); REG.order = [];
  for (const hub of REG.hubs) for (const p of hub.pages) { REG.hubOfPage.set(p.id, hub); REG.page.set(p.id, p); REG.order.push(p.id); }
  REG.aliases = (reg && reg.aliases) || {};
}
const hubOf = (pageId) => REG.hubOfPage.get(pageId) || REG.hubs[0] || { id: '', label: 'VELOX', pages: [] };
/** "Erweitert" is open in this area (settings.advanced). */
const isAdvanced = (hubId) => Array.isArray(ctx.settings.advanced) && ctx.settings.advanced.includes(hubId);
/** The area has something behind "Erweitert": more tabs, or a page with a deeper part of its own. */
const hubHasAdvanced = (hub) => (hub.pages || []).some(p => p.advanced || p.deep);
const simpleNow = () => !isAdvanced(hubOf(ctx.page || currentPageId()).id);
const root = document.documentElement;
const SCAN_FRESH_MS = 30 * 60 * 1000;

// Per job type: overlay title/icon, whether it can be cancelled, whether it changes the system.
// fail: toast title when the job fails (plain German, no "<title> – fehlgeschlagen" grammar).
const JOB_META = {
  scan: { title: 'System wird analysiert', fail: 'Systemanalyse fehlgeschlagen', icon: 'cpu', cancel: true },
  apply: { title: 'Tweaks werden angewendet', fail: 'Anwenden fehlgeschlagen', icon: 'bolt', cancel: true, mutating: true },
  revert: { title: 'Tweaks werden zurückgesetzt', fail: 'Zurücksetzen fehlgeschlagen', icon: 'undo', cancel: true, mutating: true },
  restorepoint: { title: 'Wiederherstellungspunkt wird erstellt', fail: 'Wiederherstellungspunkt fehlgeschlagen', icon: 'shieldCheck', mutating: true },
  restore: { title: 'Änderung wird zurückgenommen', fail: 'Wiederherstellen fehlgeschlagen', icon: 'history', cancel: true, mutating: true },
  'detweak-scan': { title: 'Suche nach Fremd-Tweaks', fail: 'Der Scan nach Fremd-Tweaks hat nicht geklappt', icon: 'search', cancel: true },
  detweak: { title: 'Fremd-Tweaks werden zurückgesetzt', fail: 'Zurücksetzen hat nicht geklappt', icon: 'undo', cancel: true, mutating: true },
  advisor: { title: 'Smart-Analyse', fail: 'Smart-Analyse fehlgeschlagen', icon: 'brain', cancel: true },
  claude: { title: 'Claude analysiert dein System', fail: 'Claude-Analyse fehlgeschlagen', icon: 'brain', cancel: true },
  ai: { title: 'KI analysiert dein System', fail: 'KI-Analyse fehlgeschlagen', icon: 'brain', cancel: true },
  'ai-status': { title: 'KI-Anbieter werden geprüft', fail: 'KI-Prüfung fehlgeschlagen', icon: 'sparkles', cancel: true },
  // VELOX 4.1: the KI-Analyse (core/AiAnalyze.ps1) - Claude Code reads the facts (read-only) and plans; the second job runs the checked plan
  'ai-analyze': { title: 'Claude Code analysiert deinen PC', fail: 'Die Analyse hat nicht geklappt', icon: 'brain', cancel: true },
  'ai-analyze-apply': { title: 'Dein PC wird nach der Analyse eingestellt', fail: 'Das Anwenden der Analyse hat nicht geklappt', icon: 'bolt', cancel: true, mutating: true },
  'clean-scan': { title: 'Speicherplatz wird gemessen', fail: 'Messen fehlgeschlagen', icon: 'broom', cancel: true },
  'run-action': { title: 'Wird ausgeführt', fail: 'Ausführen fehlgeschlagen', icon: 'broom', cancel: true, mutating: true },
  'startup-list': { title: 'Autostart wird gelesen', fail: 'Autostart nicht lesbar', icon: 'package' },
  'startup-set': { title: 'Autostart wird geändert', fail: 'Autostart nicht geändert', icon: 'package', mutating: true },
  'games-detect': { title: 'Spiele werden gesucht', fail: 'Spielesuche fehlgeschlagen', icon: 'gamepad', cancel: true },
  // >>> SPIELE (step C) >>>
  'game-edit': { title: 'Spiel wird angepasst', fail: 'Das Spiel konnte nicht angepasst werden', icon: 'gamepad' },
  'game-profile': { title: 'Spiele-Profil wird gelesen', fail: 'Das Profil konnte nicht gelesen werden', icon: 'sliders' },
  'game-profile-apply': { title: 'Spiele-Profil wird angewendet', fail: 'Das Profil wurde nicht angewendet', icon: 'bolt', mutating: true },
  'game-bench': { title: 'Messung läuft', fail: 'Die Messung hat nicht geklappt', icon: 'gauge', cancel: true },
  'game-auto': { title: 'KI optimiert dein Spiel', fail: 'Die KI-Optimierung hat nicht geklappt', icon: 'brain', cancel: true, mutating: true },
  // <<< SPIELE <<<
  'game-boost': { title: 'Spiel-Boost wird gesetzt', fail: 'Spiel-Boost nicht gesetzt', icon: 'gamepad', mutating: true },
  'pick-file': { title: 'Datei auswählen', fail: 'Dateiauswahl fehlgeschlagen', icon: 'file' },
  'explorer-restart': { title: 'Explorer wird neu gestartet', fail: 'Explorer-Neustart fehlgeschlagen', icon: 'refresh', mutating: true },
  reboot: { title: 'Neustart wird vorbereitet', fail: 'Neustart nicht geplant', icon: 'restart', mutating: true },
  'bios-scan': { title: 'BIOS wird ausgelesen', fail: 'BIOS-Check fehlgeschlagen', icon: 'chip', cancel: true },
  'bios-reboot': { title: 'Neustart ins BIOS wird vorbereitet', fail: 'Neustart ins BIOS nicht geplant', icon: 'restart', mutating: true },
  'restorepoint-list': { title: 'Wiederherstellungspunkte werden gelesen', fail: 'Wiederherstellungspunkte nicht lesbar', icon: 'shieldCheck', cancel: true },
  'restorepoint-clean': { title: 'Alte Wiederherstellungspunkte werden gelöscht', fail: 'Löschen fehlgeschlagen', icon: 'trash', cancel: true, mutating: true }
};
// ---- Presets & KI (VELOX 2.0)
Object.assign(JOB_META, {
  assistant: { title: 'VELOX denkt nach', fail: 'KI-Antwort fehlgeschlagen', icon: 'sparkles', cancel: true },
  'cc-install': { title: 'Claude Code wird installiert', fail: 'Installation fehlgeschlagen', icon: 'download', cancel: true },
  'cc-login': { title: 'Anmeldefenster wird geöffnet', fail: 'Anmeldefenster ließ sich nicht öffnen', icon: 'user' }
});
// ---- PC-Doktor (core/Doctor.ps1): read-only jobs
Object.assign(JOB_META, {
  'doctor-scan': { title: 'PC-Doktor untersucht deinen PC', fail: 'PC-Doktor-Untersuchung fehlgeschlagen', icon: 'hz', cancel: true },
  'doctor-space': { title: 'Speicher-Analyse läuft', fail: 'Speicher-Analyse fehlgeschlagen', icon: 'layers', cancel: true },
  'doctor-export': { title: 'Bericht wird gespeichert', fail: 'Bericht nicht gespeichert', icon: 'file' }
});
// ---- KI-Spiel-Tuner (core/Tuner.ps1, core/TunerAi.ps1): apply/revert change game files (journalled)
Object.assign(JOB_META, {
  'tuner-scan': { title: 'Spiele werden gesucht', fail: 'Spielesuche fehlgeschlagen', icon: 'gamepad', cancel: true },
  'tuner-analyze': { title: 'Spiel wird analysiert', fail: 'Analyse fehlgeschlagen', icon: 'search', cancel: true },
  'tuner-research': { title: 'KI recherchiert', fail: 'Recherche fehlgeschlagen', icon: 'sparkles', cancel: true },
  'tuner-apply': { title: 'Änderungen werden angewendet', fail: 'Anwenden fehlgeschlagen', icon: 'bolt', cancel: true, mutating: true },
  'tuner-revert': { title: 'Änderungen werden zurückgenommen', fail: 'Zurücknehmen fehlgeschlagen', icon: 'undo', cancel: true, mutating: true },
  'tuner-bench': { title: 'FPS-Messung läuft', fail: 'FPS-Messung fehlgeschlagen', icon: 'gauge', cancel: true }
});
// ---- Gaming Lab (core/Lab.ps1, core/LabNet.ps1): read-only measurements (the DNS change uses "apply")
Object.assign(JOB_META, {
  'lab-tool-install': { title: 'PresentMon wird geladen', fail: 'PresentMon konnte nicht geladen werden', icon: 'download', cancel: true },
  'lab-bench': { title: 'FPS-Messung läuft', fail: 'FPS-Messung fehlgeschlagen', icon: 'gauge', cancel: true },
  'lab-latency': { title: 'Latenz-Check', fail: 'Latenz-Check fehlgeschlagen', icon: 'hz', cancel: true },
  'lab-net': { title: 'Ping wird gemessen', fail: 'Ping-Messung fehlgeschlagen', icon: 'wifi', cancel: true },
  'lab-bufferbloat': { title: 'Bufferbloat-Test läuft', fail: 'Bufferbloat-Test fehlgeschlagen', icon: 'wifi', cancel: true },
  'lab-dns-bench': { title: 'DNS-Server werden verglichen', fail: 'DNS-Vergleich fehlgeschlagen', icon: 'radar', cancel: true }
});

// ---- VELOX 3: Netzwerk-Optimierer (core/Network.ps1): net-test only measures, the others change the system (journalled)
Object.assign(JOB_META, {
  'net-test': { title: 'Netzwerk wird getestet', fail: 'Der Netzwerk-Test hat nicht geklappt', icon: 'wifi', cancel: true },
  'net-apply': { title: 'Netzwerk wird eingestellt', fail: 'Die Netzwerk-Einstellung hat nicht geklappt', icon: 'wifi', cancel: true, mutating: true },
  'net-mtu': { title: 'MTU wird gemessen', fail: 'Die MTU-Messung hat nicht geklappt', icon: 'scale', cancel: true },
  'net-reset': { title: 'Netzwerk wird zurückgesetzt', fail: 'Das Zurücksetzen hat nicht geklappt', icon: 'undo', cancel: true, mutating: true }
});

// ---- VELOX 2.1: PC-Score check, Profil teilen (core/Score.ps1, core/Profile.ps1); profile-apply changes the system (journalled)
// ---- VELOX 4: Plan-Motor (core/Plan.ps1) - the one pipeline behind every "Anwenden" and every "Rückgängig"
Object.assign(JOB_META, {
  'plan-preview': { title: 'Der Plan wird geprüft', fail: 'Der Plan konnte nicht geprüft werden', icon: 'search' },
  'plan-apply': { title: 'Tweaks werden angewendet', fail: 'Anwenden fehlgeschlagen', icon: 'bolt', cancel: true, mutating: true },
  'plan-undo': { title: 'Wird rückgängig gemacht', fail: 'Rückgängig fehlgeschlagen', icon: 'undo', cancel: true, mutating: true }
});
Object.assign(JOB_META, {
  'maintenance-run': { title: 'Wartung läuft', fail: 'Wartung hat nicht geklappt', icon: 'calendar', cancel: true, mutating: true },
  'score-check': { title: 'PC-Score wird berechnet', fail: 'PC-Score konnte nicht berechnet werden', icon: 'gauge' },
  'profile-export': { title: 'Profil wird gespeichert', fail: 'Profil nicht gespeichert', icon: 'upload' },
  'profile-preview': { title: 'Profil wird geprüft', fail: 'Profil konnte nicht geprüft werden', icon: 'search' },
  'profile-apply': { title: 'Profil wird angewendet', fail: 'Profil anwenden fehlgeschlagen', icon: 'share', cancel: true, mutating: true }
});

/** "0,4 s", "2,4 s", "27 s", "1:05 min" - how long a job took (result.durationMs). */
function fmtDuration(ms) {
  const n = Number(ms);
  if (!isFinite(n) || n < 0) return '';
  const s = n / 1000;
  if (s < 10) return new Intl.NumberFormat('de-DE', { minimumFractionDigits: 1, maximumFractionDigits: 1 }).format(Math.max(0.1, s)) + ' s';
  if (s < 60) return Math.round(s) + ' s';
  const m = Math.floor(s / 60); const r = Math.round(s - m * 60);
  return m + ':' + String(r).padStart(2, '0') + ' min';
}
/** " in 2,4 s" for a toast or summary line, '' when the backend did not say. */
function inDuration(r) {
  const ms = r && typeof r.durationMs === 'number' ? r.durationMs : null;
  return ms === null ? '' : ' in ' + fmtDuration(ms);
}
// The same jobs in plain words while the open area is in its simple view (Erweitert keeps the technical titles above)
const SIMPLE_JOB = {
  scan: { title: 'Dein PC wird geprüft', fail: 'Die Prüfung hat nicht geklappt' },
  apply: { title: 'Anpassungen werden angewendet', fail: 'Das Anwenden hat nicht geklappt' },
  revert: { title: 'Anpassungen werden zurückgenommen', fail: 'Das Zurücknehmen hat nicht geklappt' },
  restore: { title: 'Es wird rückgängig gemacht', fail: 'Rückgängig hat nicht geklappt' },
  'plan-apply': { title: 'Anpassungen werden angewendet', fail: 'Das Anwenden hat nicht geklappt' },
  'plan-undo': { title: 'Es wird rückgängig gemacht', fail: 'Rückgängig hat nicht geklappt' },
  restorepoint: { title: 'Wiederherstellungspunkt wird angelegt', fail: 'Der Wiederherstellungspunkt hat nicht geklappt' },
  'run-action': { title: 'Es wird aufgeräumt', fail: 'Das Aufräumen hat nicht geklappt' },
  'games-detect': { title: 'Deine Spiele werden gesucht', fail: 'Die Suche hat nicht geklappt' },
  'game-boost': { title: 'Dein Spiel wird geboostet', fail: 'Der Boost hat nicht geklappt' },
  'game-profile-apply': { title: 'Dein Spiel wird angepasst', fail: 'Das hat nicht geklappt' },
  'game-auto': { title: 'Dein Spiel wird optimiert', fail: 'Die Optimierung hat nicht geklappt' },
  'doctor-scan': { title: 'Dein PC wird untersucht', fail: 'Die Untersuchung hat nicht geklappt' },
  'clean-scan': { title: 'Es wird gemessen, was weg kann', fail: 'Das Messen hat nicht geklappt' },
  reboot: { title: 'Neustart wird vorbereitet', fail: 'Der Neustart hat nicht geklappt' },
  'explorer-restart': { title: 'Die Taskleiste wird neu geladen', fail: 'Das hat nicht geklappt' }
};
const metaOf = (type) => Object.assign({}, JOB_META[type], simpleNow() ? SIMPLE_JOB[type] : null);
const failTitle = (type) => metaOf(type).fail || 'Aufgabe fehlgeschlagen';
// "Gerade läuft noch: <title>." - a job type without an entry (BIOS update, wording ...) must not print "undefined"
const busyTitle = (type) => metaOf(type).title || 'eine andere Aufgabe';

// ------------------------------------------------------------------ context
const bus = new Map();
const ctx = {
  app: { name: 'VELOX', version: '' }, mode: {}, categories: [], tweaks: [], byId: new Map(), catById: new Map(), presets: [],
  settings: {}, state: { statuses: {}, profile: null, lastScan: null, needs: {} },
  pending: new Map(),
  cache: { advisor: null, detweak: null, clean: null, startup: null, games: null, backups: null, goal: null, detweakCount: null, bios: null },
  busy: null,
  scanning: false,
  // > 0 while the UI re-reads state or catalog after a job (busy is already null then, but the
  // pages are about to re-render); the UI tests wait for 0 before they touch anything
  settling: 0,
  page: null,
  on(evt, fn) { if (!bus.has(evt)) bus.set(evt, new Set()); bus.get(evt).add(fn); return () => bus.get(evt).delete(fn); },
  emit(evt, data) { for (const fn of Array.from(bus.get(evt) || [])) { try { fn(data); } catch (e) { console.error(e); } } },
  navigate, runJob, stage, stageMany, unstage, clearPending, applyPending, refreshState, reloadCatalog, saveSettings, openPalette,
  undoBackups, detweakLine, successLine, needsSuffix, friendlyError, rescan: () => initialScan(false, true),
  openSetup: (o) => openSetup(ctx, o),   // ---- Einrichtungs-Assistent (also from Einstellungen)
  // ---- VELOX 4: one interface; "Erweitert" per area. isSimple() = the open area shows its simple view.
  isSimple: () => simpleNow(),
  isAdvanced: (hubId) => isAdvanced(hubId || hubOf(ctx.page || currentPageId()).id),
  hubOf: (pageId) => hubOf(pageId),
  setAdvanced, openAdvanced, moreControl: (page, nav) => openAdvanced(page, nav), moreControlLink: (page, label, opts) => moreControlLink(ctx, page, label, opts),
  words: () => words(simpleNow()),
  status(id) { return ctx.state.statuses[id] || (ctx.byId.get(id) && ctx.byId.get(id).applicable === false ? 'na' : 'unknown'); },
  applicable(t) { if (typeof t === 'string') t = ctx.byId.get(t); return !!t && t.applicable !== false && ctx.status(t.id) !== 'na'; },
  isApplied(id) { return ctx.status(id) === 'applied'; },
  effective(id) { return ctx.pending.has(id) ? ctx.pending.get(id) : ctx.isApplied(id); },
  catName(id) { const c = ctx.catById.get(id); return c ? c.name : id; },
  toggles() { return ctx.tweaks.filter(t => (t.kind || 'toggle') === 'toggle'); },
  /** The one definition of "how many tweaks" used on every page: toggles that fit this PC. */
  countable(filter) { return ctx.toggles().filter(t => ctx.applicable(t) && (!filter || filter(t))); },
  /** True when every result belongs to an app removal (cannot be undone). */
  onlyRemovals(ids) { return ids.length > 0 && ids.every(id => (ctx.byId.get(id) || {}).kind === 'remove'); },
  /** Runs fn now, or as soon as the running job has finished. */
  whenIdle(fn) {
    if (!ctx.busy) { fn(); return; }
    const off = ctx.on('busy', (b) => { if (!b) { off(); setTimeout(fn, 0); } });
  }
};
installPlan(ctx);   // ctx.plan: the Plan-Motor (ui/js/plan.js)
installHints(ctx);  // ctx.hints: findings as dots + "Hier zuerst" (ui/js/hints.js)
installRoadmap(ctx);  // ctx.roadmap: "Dein Plan", the introduction as a card on Start (ui/js/roadmap.js)
window.__velox = ctx; // handy for debugging in the Edge dev tools; holds no secrets
ctx.splash = splash;   // tests + dev tools: splash.info (variant, hosted, sound)

// ------------------------------------------------------------------ theme
const mqReduced = window.matchMedia('(prefers-reduced-motion: reduce)');
// ---- Themes & Motion (VELOX 2.0): settings.theme / settings.themeColor (ui/js/theme.js) and
// settings.motion / settings.bgAnim (ui/js/motion.js) -> <html> data-theme, data-motion, data-fx,
// data-bg. settings.accent of 1.x is kept in settings.json but not applied.
function applyTheme() {
  applyThemeSettings(ctx.settings);
  applyMotion(ctx.settings);
}
mqReduced.addEventListener('change', applyTheme);

// ------------------------------------------------------------------ boot
/** What the backend says about the start: a running job, a fresh scan, the very first run (no profile). Read once, early. */
function startupState(data) {
  // Backend: busy is a boolean plus activeJob { id, type }. Older shapes (busy as id/object) are accepted too.
  const active = data.activeJob || (data.busy && typeof data.busy === 'object' ? data.busy : null) || (typeof data.busy === 'string' ? { id: data.busy } : null);
  const busyId = active && (active.id || active.jobId);
  const last = Date.parse(ctx.state.lastScan || '');
  const fresh = !!(ctx.state.profile && last && (Date.now() - last) < SCAN_FRESH_MS);
  const firstRun = !busyId && !fresh && !ctx.state.profile;
  return { busy: active, busyId, fresh, firstRun, scanNow: !busyId && !fresh };
}
let appShownResolve = null;
const appShown = new Promise((r) => { appShownResolve = r; });   // resolved when the first page is on screen (the landing needs the sidebar's word)
async function boot() {
  installPerf();   // Tempo: pause endless animations while hidden / behind a dialog, long-task watch for the tests
  installEffects();
  installMotion();   // ---- Themes & Motion: stats hook for tests
  // the splash covers the app: keyboard focus must not wander into the controls behind it
  $('#app').setAttribute('inert', '');
  $('#app').setAttribute('data-splash', '');
  $('#app').hidden = true;   // VELOX 3: nothing of the app is laid out or painted while the intro's motion plays (see splash.whenCalm)
  if (!initToken() && !hasToken()) { showEnded('token'); return; }
  splash.early();
  onApi('lost', () => showEnded('lost'));
  onApi('unauthorized', () => showEnded('token'));
  buildShell();
  let data;
  try {
    data = await api.bootstrap();
  } catch (e) {
    if (e.status === 0) { showEnded('lost'); return; }
    // 401: the "Sitzung ungültig" screen is already up (unauthorized listener) - keep it.
    if (e.status === 401 || ended) return;
    showBootError(e.message);
    return;
  }
  ingest(data);
  applyTheme();   // ---- Themes & Motion: the theme is on screen before the intro mounts in its colours
  lastAdvanced = advancedKey();
  ctx.on('settings', onSettingsChanged);
  splash.configure(data, (partial) => saveSettings(partial, { silent: true }));
  // VELOX 4.2: the first scan (and the backend's work) runs WHILE the intro plays. The intro is a video now (hardware decoding, the page's
  // main thread is not on its critical path), so there is no reason to keep the backend waiting; the app behind it stays hidden and
  // unlaid-out until the motion is over, results may arrive meanwhile. "Dein Plan" and the setup wizard still wait for intro + scan
  // (hideSplash resolves after both, scheduleRoadmap / maybeOpenSetup look at data-splash and ctx.scanning).
  const early = startupState(data);
  if (early.scanNow) initialScan(early.firstRun);
  await splash.whenCalm();   // VELOX 3: the first page is rendered after the intro's motion, never during it (no layout work competes with it)
  $('#app').hidden = false;
  restorePending();
  applyTheme();
  renderNav();
  renderChips();
  renderBanners();
  $('#brand-ver').textContent = ctx.app.version || '';
  root.classList.add('ready');
  window.addEventListener('hashchange', route);
  route();
  appShownResolve();
  startHeartbeat((busy) => { ctx.backendBusy = busy || null; });
  // Hinweise + Dein Plan: after the first page is up, never in its way
  idle(() => { ctx.hints.refresh(); ctx.roadmap.refresh().then(() => scheduleRoadmap()); }, 800);
  // ---- Gaming Lab: "Spielmodus: <Spiel>" chip in the top bar while a game session runs
  mountLabChip(ctx);
  // VELOX 4.2.3: back from a restart into the BIOS? VELOX checks by itself what is on now - not only once the BIOS page is opened
  idle(() => { biosRecheckAtStart().catch(() => {}); }, 2500);

  const { busy, busyId, firstRun } = early;
  if (!firstRun) hideSplash();
  if (busyId) {
    const type = (busy && busy.type) || 'apply';
    toast({ type: 'info', title: 'Eine Aufgabe läuft noch', text: 'Ich zeige dir den Fortschritt.' });
    await follow(busyId, type, { overlay: type !== 'scan', onUpdate: type === 'scan' ? onScanUpdate : undefined });
  }
  maybeOpenSetup();   // (the scan, when one is due, was started before the intro's motion: see above)
}

async function biosRecheckAtStart() {
  if (ended || ctx.page === 'bios' || ctx.page === 'bios-update') return;   // those pages do it themselves
  const p = await request('GET', '/api/bios/pending', undefined, { quietNetwork: true, timeout: 6000 });
  if (!p || !p.needsRecheck) return;
  ctx.whenIdle(async () => {
    if (ctx.page === 'bios' || ctx.page === 'bios-update') return;
    const job = await runJob('bios-recheck', {}, { overlay: false, quiet: true, quietBusy: true, background: true });
    if (!job || job.status !== 'done' || !job.result || !job.result.checked) return;
    const r = job.result;
    (ctx.cache.biosAuto || (ctx.cache.biosAuto = {})).recheck = r;
    ctx.emit('bios-recheck');
    const s = r.summary || {};
    toast({ type: s.failed ? 'warn' : 'ok', title: 'BIOS nach dem Neustart geprüft', text: [s.done ? s.done + ' gilt jetzt' : null, s.waiting ? s.waiting + ' wartet noch' : null, s.failed ? s.failed + ' hat nicht geklappt' : null].filter(Boolean).join(' · ') + ' – Details unter BIOS.' });
  });
}

// ---- Einrichtungs-Assistent: the first start opens it once the intro and the first scan are over
// (settings.setup.done === false; an install of an older version has done = true and never sees it unasked)
let setupOpened = false;
function maybeOpenSetup() {
  const st = ctx.settings && ctx.settings.setup;
  if (setupOpened || ended || !st || st.done !== false) return;
  // initialScan / the running job call this again when done. A quiet background read (the Start page's game search, ...) never holds the
  // wizard back: with the scan running during the intro it is the page's first job right behind the scan, and nobody would ask again
  if (ctx.scanning || (ctx.busy && !ctx.busy.background)) return;
  if ($('#app').hasAttribute('data-splash')) { setTimeout(maybeOpenSetup, 250); return; }
  setupOpened = true;
  openSetup(ctx).then(() => { setupOpened = false; scheduleRoadmap(); });
}

function ingest(d) {
  ctx.app = d.app || ctx.app;
  ctx.mode = d.mode || {};
  ctx.categories = (d.categories || []).slice().sort((a, b) => (a.order || 0) - (b.order || 0));
  ctx.catById = new Map(ctx.categories.map(c => [c.id, c]));
  ctx.tweaks = (d.tweaks || []).map(t => Object.assign({ kind: 'toggle' }, t));
  ctx.byId = new Map(ctx.tweaks.map(t => [t.id, t]));
  ctx.presets = d.presets || [];
  if (d.register || !REG.hubs.length) ingestRegister(d.register);   // VELOX 4: areas, tabs and aliases (data/register.json)
  ctx.presetKit = d.presetKit || null; // Presets & KI: features, goals, legacy ids (pages/presets.js)
  ctx.settings = d.settings || {};
  ctx.settings.claude = ctx.settings.claude || { hasKey: false, model: 'claude-opus-5-5' };
  if (!Array.isArray(ctx.settings.advanced)) ctx.settings.advanced = [];
  ctx.settings.ai = Object.assign({ provider: '', claudeCode: { model: 'sonnet' }, groq: { hasKey: false, model: '' } }, ctx.settings.ai || {});
  ctx.state = normalizeState(d.state);
  for (const id of Array.from(ctx.pending.keys())) if (!ctx.byId.has(id)) ctx.pending.delete(id);
}
// ------------------------------------------------------------------ staged changes survive a reload
const PENDING_KEY = 'velox.pending';
function savePending() {
  try {
    if (ctx.pending.size) sessionStorage.setItem(PENDING_KEY, JSON.stringify(Array.from(ctx.pending)));
    else sessionStorage.removeItem(PENDING_KEY);
  } catch { /* storage blocked: staged changes live in memory only */ }
}
function restorePending() {
  let saved = null;
  try { saved = JSON.parse(sessionStorage.getItem(PENDING_KEY) || 'null'); } catch { saved = null; }
  if (!Array.isArray(saved) || !saved.length) return;
  let n = 0;
  for (const pair of saved) {
    if (!Array.isArray(pair)) continue;
    const [id, on] = pair;
    const t = ctx.byId.get(id);
    if (!t || (t.kind || 'toggle') !== 'toggle' || !ctx.applicable(t) || !!on === ctx.isApplied(id)) continue;
    ctx.pending.set(id, !!on); n++;
  }
  if (n) {
    ctx.emit('pending');
    toast({ type: 'info', title: 'Deine vorgemerkten Änderungen sind wieder da', text: plural(n, 'Änderung wartet', 'Änderungen warten') + ' unten auf „Anwenden“.' });
  } else savePending();
}

function normalizeState(s) {
  s = s || {};
  return Object.assign({}, s, { statuses: s.statuses || {}, profile: s.profile || null, lastScan: s.lastScan || null, needs: Object.assign({ explorer: false, reboot: false, logoff: false }, s.needs || {}) });
}

async function initialScan(firstRun, manual) {
  if (ctx.scanning) return;
  if (manual && ctx.busy) { toast({ type: 'warn', title: 'Bitte kurz warten', text: 'Gerade läuft noch: ' + busyTitle(ctx.busy.type) + '.' }); return; }
  ctx.scanning = true;
  ctx.emit('scanning', true);
  renderChips();
  if (firstRun) showSplash();
  if (manual) toast({ type: 'info', title: simpleNow() ? 'Dein PC wird neu geprüft …' : 'System wird neu gelesen …', text: simpleNow() ? 'Das dauert einen Moment. Es wird nichts verändert.' : 'Hardware und Status jedes Tweaks. Oben rechts siehst du, wann es fertig ist.' });
  scanSeq = 0; scanStatusesApplied = false; ctx.scanProgress = null;
  const job = await runJob('scan', {}, {
    overlay: false, quiet: true,
    onUpdate: onScanUpdate,
    afterIntro: () => splash.whenCalm()
  });
  ctx.scanning = false;
  ctx.scanProgress = null;
  ctx.emit('scanning', false);
  renderChips();
  hideSplash().then(() => { maybeOpenSetup(); scheduleRoadmap(); });
  // Tempo: the scan result already carries profile, statuses and the reasons for "nicht verfügbar" (applyResultLocally) -
  // no second 430 KB bootstrap just to learn the same thing
  if (job && job.status === 'done') {
    renderNav();
    renderBanners();
    if (firstRun) toast({ type: 'ok', title: 'System erkannt', text: 'Alles bereit. Klick auf „PC optimieren“.' });
    else if (manual) toast({ type: 'ok', title: 'System neu gelesen', text: 'Hardware und Status aller Tweaks sind aktuell.' });
  }
}

// ---- Tempo: what the running scan already knows (job.partial, core/Scan.ps1), shown while it runs
let scanSeq = 0;
let scanStatusesApplied = false;
/** "120 von 418 geprüft" / the step text of the backend while the hardware is read. */
function scanLine(job) {
  const p = job && job.partial;
  if (p && p.total && p.stage !== 'hardware') return p.done + ' von ' + p.total + ' Tweaks geprüft';
  return (job && job.step) || '';
}
function onScanUpdate(job) {
  const p = job && job.partial;
  updateSplash(p && p.total && p.stage !== 'hardware' ? Object.assign({}, job, { step: scanLine(job) }) : job);
  if (!p || p.seq === scanSeq) return;
  scanSeq = p.seq;
  ctx.scanProgress = { done: p.done, total: p.total, stage: p.stage, line: scanLine(job) };
  paintScanChip();
  // hardware and the details appear on Start as they are read; the statuses once, after the quick part (the rest comes with the result)
  if (p.profile && p.stage !== 'done') { ctx.state.profile = p.profile; ctx.emit('state'); }
  if (p.stage === 'statuses' && !scanStatusesApplied && p.statuses) { scanStatusesApplied = true; Object.assign(ctx.state.statuses, p.statuses); ctx.emit('statuses'); }
}
function paintScanChip() {
  const c = document.querySelector('#mode-chips .chip-scan');
  const sp = ctx.scanProgress;
  if (!c || !sp) return;
  const long = c.querySelector('.chip-long');
  if (long) long.textContent = sp.stage === 'hardware' ? 'Scan läuft …' : 'Scan: ' + sp.done + ' von ' + sp.total;
}

/** Re-reads bootstrap (applicability may change after a scan) without touching UI state. */
async function reloadCatalog() {
  ctx.settling++;
  try {
    const d = await api.bootstrap();
    ingest(d);
    ctx.emit('catalog');
    ctx.emit('state');
    ctx.emit('statuses');
    renderNav();
    renderChips();
    renderBanners();
  } catch { /* keep what we have */ } finally { ctx.settling--; }
}

// ------------------------------------------------------------------ shell
function buildShell() {
  const app = $('#app');
  const collapse = $('#sidebar-toggle');
  let pref = null;
  try { pref = localStorage.getItem('velox.sidebar'); } catch { /* ignore */ }
  if (pref) root.dataset.sidebar = pref;
  collapse.addEventListener('click', () => {
    const collapsed = $('#sidebar').getBoundingClientRect().width < 120;
    root.dataset.sidebar = collapsed ? 'expanded' : 'collapsed';
    try { localStorage.setItem('velox.sidebar', root.dataset.sidebar); } catch { /* ignore */ }
    collapse.setAttribute('aria-label', collapsed ? 'Seitenleiste einklappen' : 'Seitenleiste ausklappen');
    setTimeout(placePill, 220);
  });
  $('#palette-trigger').addEventListener('click', openPalette);
  $('#help-trigger').addEventListener('click', () => ctx.roadmap.show());
  ctx.on('hints', paintHintDots);
  $('#hub-advanced').addEventListener('click', () => { const hub = hubOf(currentPageId()); setAdvanced(hub.id, !isAdvanced(hub.id)); });
  document.addEventListener('keydown', (e) => {
    if ((e.ctrlKey || e.metaKey) && (e.key === 'k' || e.key === 'K')) { e.preventDefault(); openPalette(); }
  });
  new ResizeObserver(() => placePill()).observe($('#nav'));
  app.addEventListener('scroll', () => {}, { passive: true });
  $('#pending-discard').addEventListener('click', () => { const n = ctx.pending.size; clearPending(); toast({ type: 'info', title: plural(n, 'Änderung', 'Änderungen') + ' verworfen' }); });
  $('#pending-apply').addEventListener('click', () => applyPending());
  $('#pending-list-btn').addEventListener('click', togglePendingList);
  // The pending list behaves like a popover: Escape and a click outside close it.
  document.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape' || $('#pending-pop').hidden || overlayOpen()) return;
    e.preventDefault();
    closePendingList(true);
  });
  document.addEventListener('pointerdown', (e) => {
    if ($('#pending-pop').hidden || e.target.closest('#pending')) return;
    closePendingList(false);
  }, { passive: true });
  ctx.on('pending', renderPending);
  ctx.on('pending', savePending);
}

// ---- VELOX 4 sidebar: ONE short list for everyone - the areas (hubs) of data/register.json, Einstellungen at the foot.
// The pages of an area are its tabs (renderHubBar); a tab marked "advanced" shows once "Erweitert" of the area is open.
const navObserver = typeof ResizeObserver === 'function' ? new ResizeObserver(() => placePill()) : null;
function hubItem(hub, current) {
  const first = hub.pages[0];
  const on = hubOf(current).id === hub.id;
  const badgeVal = navBadge(hub);
  return h('a', { class: 'nav-item', href: '#/' + first.id, 'aria-current': on ? 'page' : null, 'data-hub': hub.id, 'data-page': first.id, 'data-tip': hub.label },
    h('span', { class: 'nav-icon' }, icon(hub.icon || (PAGE_BY_ID.get(first.id) || {}).icon, 19)),
    h('span', { class: 'nav-label', text: hub.label }),
    badgeVal ? h('span', { class: 'nav-badge', text: badgeVal.text, title: badgeVal.title }) : null,
    hintDot(ctx.hints.area(hub.id), hub.label));
}
function renderNav() {
  const nav = $('#nav');
  const current = currentPageId();
  const pill = $('#nav-pill') || h('span', { id: 'nav-pill', class: 'nav-pill', 'aria-hidden': 'true' });
  clear(nav);
  nav.appendChild(pill);
  if (navObserver) navObserver.disconnect();
  const flat = h('div', { class: 'nav-flat', role: 'group', 'aria-label': 'Bereiche' });
  const foot = h('div', { class: 'nav-flat nav-foot', role: 'group', 'aria-label': 'Einstellungen' });
  for (const hub of REG.hubs) (hub.foot ? foot : flat).appendChild(hubItem(hub, current));
  nav.appendChild(flat);
  if (foot.firstChild) nav.appendChild(foot);
  if (navObserver) { navObserver.observe(flat); navObserver.observe(foot); }
  renderHubBar(current);
  placePill();
}
/** The sidebar marks the open AREA; the tab bar marks the open page. */
function markNavActive(id) {
  const hid = hubOf(id).id;
  for (const a of $$('#nav .nav-item')) { if (a.dataset.hub === hid) a.setAttribute('aria-current', 'page'); else a.removeAttribute('aria-current'); }
}
function navBadge(hub) {
  if (hub.id === hubOf('tweaks').id && ctx.pending.size) return { text: String(ctx.pending.size), title: 'Vorgemerkte Änderungen' };
  return null;
}
function tabBadge(id) {
  if (id === 'tweaks' && ctx.pending.size) return { text: String(ctx.pending.size), title: 'Vorgemerkte Änderungen' };
  if (id === 'detweak' && ctx.cache.detweakCount) return { text: String(ctx.cache.detweakCount), title: 'Gefundene Fremd-Tweaks' };
  return null;
}
/**
 * The bar under the top bar: the tabs of the open area on the left, its ONE "Erweitert" switch on the right. Erweitert
 * shows the area's further tabs and the deeper part of its pages - in place, per area, never a global mode.
 */
function renderHubBar(current) {
  const bar = $('#hubbar');
  if (!bar) return;
  const hub = hubOf(current);
  const adv = isAdvanced(hub.id);
  const tabs = clear($('#hubtabs'));
  const shown = hub.pages.filter(p => !p.advanced || adv || p.id === current);
  if (shown.length > 1) {
    for (const p of shown) {
      const b = tabBadge(p.id);
      tabs.appendChild(h('a', { class: ['hub-tab', p.advanced && 'is-advanced'], href: '#/' + p.id, 'data-page': p.id, 'aria-current': p.id === current ? 'page' : null },
        h('span', { class: 'hub-tab-label', text: p.label }),
        b ? h('span', { class: 'nav-badge', text: b.text, title: b.title }) : null,
        hintDot(ctx.hints.page(p.id), p.label)));
    }
  }
  const sw = $('#hub-advanced');
  const has = hubHasAdvanced(hub);
  sw.hidden = !has;
  sw.setAttribute('aria-pressed', String(adv));
  sw.title = adv ? 'Zurück zur einfachen Ansicht von „' + hub.label + '“' : 'Mehr Einstellungen in „' + hub.label + '“ zeigen';
  bar.hidden = shown.length <= 1 && !has;
  bar.dataset.hub = hub.id;
  root.dataset.view = adv ? 'advanced' : 'simple';
  root.classList.toggle('has-hubbar', !bar.hidden);
}
function placePill() {
  const pill = $('#nav-pill');
  const cur = $('#nav .nav-item[aria-current="page"]');
  if (!pill) return;
  if (!cur || cur.closest('.nav-group.is-collapsed')) { pill.style.opacity = '0'; return; }
  // ---- Themes & Motion: transform-only glide (Maximal: the pill stretches towards the new item)
  glide(pill, { x: cur.offsetLeft, y: cur.offsetTop, w: cur.offsetWidth, h: cur.offsetHeight });
  pill.style.opacity = '1';
}

/** The dots follow the findings without rebuilding the sidebar. */
function syncDots(elements, entryOf, labelOf) {
  for (const a of elements) {
    const prev = a.querySelector('.hint-dot');
    const dot = hintDot(entryOf(a), labelOf(a));
    if (prev && dot && prev.dataset.level === dot.dataset.level && prev.dataset.count === dot.dataset.count) continue;
    if (prev) prev.remove();
    if (dot) a.appendChild(dot);
  }
}
function paintHintDots() {
  syncDots($$('#nav .nav-item[data-hub]'), (a) => ctx.hints.area(a.dataset.hub), (a) => (REG.hubById.get(a.dataset.hub) || {}).label);
  syncDots($$('#hubtabs .hub-tab[data-page]'), (a) => ctx.hints.page(a.dataset.page), (a) => (REG.page.get(a.dataset.page) || {}).label);
}

// ---- "Dein Plan" (VELOX 4.1): the introduction is a card on Start, built once per version when the first scan has results - never in the
// way of the intro, the setup wizard or a running scan, never modal. The "?" in the top bar brings it back (roadmap.js show()).
let roadmapTries = 0;
let roadmapTimer = 0;
/** Builds the plan once it can be: the splash is gone, the first scan is done, the wizard is closed. A transient blocker (splash, scan, hidden window)
 *  is waited out; the wizard calls this again when it closes, so nothing polls while it is open. */
function scheduleRoadmap(retry) {
  clearTimeout(roadmapTimer);
  if (!retry) roadmapTries = 0;
  const st = ctx.roadmap.state;
  if (ended || !st || st.status !== 'pending') return;
  if (setupOpen() || (ctx.settings.setup && ctx.settings.setup.done === false)) return;   // the wizard comes first (its close hook asks again)
  const blocked = $('#app').hasAttribute('data-splash') || ctx.scanning || !ctx.state.profile || !ctx.state.lastScan || document.hidden;
  if (blocked) { if (++roadmapTries < 200) roadmapTimer = setTimeout(() => scheduleRoadmap(true), 600); return; }
  ctx.roadmap.ensure();
}

function renderChips() {
  const box = clear($('#mode-chips'));
  const m = ctx.mode || {};
  if (m.simulate) box.appendChild(h('span', { class: 'mode-chip chip-sim', title: 'Testmodus: VELOX zeigt alles an, verändert aber nichts an deinem PC.' }, icon('flask', 14), h('span', { class: 'chip-long', text: 'Testmodus – nichts wird verändert' }), h('span', { class: 'chip-short', text: 'Testmodus' })));
  if (m.admin) box.appendChild(h('span', { class: 'mode-chip chip-admin', title: 'VELOX läuft mit Administratorrechten.' }, icon('shieldCheck', 14), h('span', { class: 'chip-long', text: 'Administrator' }), h('span', { class: 'chip-short', text: 'Admin' })));
  else if (m.admin === false) box.appendChild(h('span', { class: 'mode-chip chip-warn', title: 'Ohne Administratorrechte können viele Tweaks nicht gesetzt werden. Starte VELOX über ' + startHint(false) + '.' }, icon('alert', 14), h('span', { class: 'chip-long', text: 'Keine Adminrechte' }), h('span', { class: 'chip-short', text: 'Kein Admin' })));
  if (ctx.scanning) box.appendChild(h('span', { class: 'mode-chip chip-scan', role: 'status', title: 'VELOX liest Hardware und Status neu ein. Es wird nichts verändert.' }, spinner(12), h('span', { class: 'chip-long', text: 'Scan läuft …' }), h('span', { class: 'chip-short', text: 'Scan …' })));
  const need = topNeed();
  if (need) {
    const b = h('button', { class: 'mode-chip chip-reboot ripple-host', type: 'button', title: need.text, 'data-need': need.key }, icon(need.icon, 14), h('span', { class: 'chip-long', text: need.chip }), h('span', { class: 'chip-short', text: need.short }));
    b.addEventListener('click', need.run);
    box.appendChild(b);
  }
}

/**
 * Restart / log-off / Explorer: one need at a time, by priority - a restart also covers logging off
 * and reloading Explorer, logging off also reloads Explorer.
 */
function topNeed() {
  const n = ctx.state.needs || {};
  if (n.reboot) return { key: 'reboot', icon: 'restart', chip: 'Neustart nötig', short: 'Neustart', title: 'Neustart empfohlen', text: 'Damit alle Änderungen wirken, starte den PC einmal neu. Das geht auch später.', action: 'Neu starten …', run: askReboot };
  if (n.logoff) return { key: 'logoff', icon: 'user', chip: 'Abmelden nötig', short: 'Abmelden', title: 'Einmal abmelden', text: 'Melde dich einmal ab und wieder an, damit alle Änderungen wirken.', action: null, run: () => toast({ type: 'info', title: 'Einmal abmelden', text: 'Startmenü > dein Name > Abmelden. Danach wieder anmelden – fertig.' }) };
  if (n.explorer) return { key: 'explorer', icon: 'refresh', chip: 'Explorer neu laden', short: 'Explorer', title: 'Explorer neu starten', text: 'Ein paar Änderungen werden erst sichtbar, wenn Taskleiste und Explorer neu laden. Offene Explorer-Fenster schließen sich dabei.', action: 'Explorer neu starten', run: () => runJob('explorer-restart', {}, {}) };
  return null;
}

async function askReboot() {
  const ok = await confirmDialog({
    title: 'PC jetzt neu starten?', icon: 'restart',
    text: 'Speichere vorher alles, was offen ist. Windows startet 10 Sekunden nach dem Bestätigen neu.' + (ctx.mode.simulate ? ' Im Testmodus wird der Neustart nur protokolliert.' : ''),
    confirmLabel: 'Jetzt neu starten'
  });
  if (!ok) return;
  await runJob('reboot', {}, {});
}

const BANNER_KEY = 'velox.bannerDismissed';
/** One combined banner, in full on the Übersicht only (elsewhere the top-bar chip is enough). */
function renderBanners() {
  const box = $('#banners');
  const need = topNeed();
  let dismissed = '';
  try { dismissed = sessionStorage.getItem(BANNER_KEY) || ''; } catch { /* ignore */ }
  const want = need && currentPageId() === 'overview' && dismissed !== need.key ? need.key : '';
  const cur = box.firstElementChild;
  if (cur && !cur.classList.contains('leaving') && cur.dataset.need === want) return; // unchanged: no replayed entrance
  clear(box);
  if (!want) return;
  const later = h('button', { class: 'btn btn-ghost btn-sm', type: 'button' }, h('span', { class: 'btn-label', text: 'Später' }));
  later.addEventListener('click', () => {
    try { sessionStorage.setItem(BANNER_KEY, need.key); } catch { /* ignore */ }
    const b = box.firstElementChild;
    if (b) { b.classList.add('leaving'); setTimeout(renderBanners, reducedMotion() ? 120 : 200); } else renderBanners();
    toast({ type: 'info', title: 'Erinnerung ausgeblendet', text: 'Oben rechts siehst du weiter, dass noch etwas offen ist.' });
  });
  let act = null;
  if (need.action) {
    act = h('button', { class: 'btn btn-secondary btn-sm', type: 'button', 'data-testid': 'banner-action' }, icon(need.icon, 15), h('span', { class: 'btn-label', text: need.action }));
    act.addEventListener('click', need.run);
  }
  box.appendChild(h('div', { class: 'banner ' + (need.key === 'reboot' ? 'banner-warn' : 'banner-info'), role: 'status', 'data-need': need.key },
    h('div', { class: 'banner-icon' }, icon(need.icon, 18)),
    h('div', { class: 'banner-text' }, h('strong', { text: need.title }), h('span', { text: need.text })),
    h('div', { class: 'banner-actions' }, later, act)));
}

// ------------------------------------------------------------------ router
/** "#/tweaks", "#/lab/live" -> the page id. Old addresses (register aliases: "#/backups", "#/lab/net") lead to their new home. */
function resolveHash() {
  const m = location.hash.match(/^#\/([a-z-]+)(?:\/([a-z-]+))?/);
  if (!m) return { id: 'overview', canonical: true };
  const two = m[2] ? m[1] + '/' + m[2] : null;
  if (two && REG.aliases[two] && PAGE_BY_ID.has(REG.aliases[two])) return { id: REG.aliases[two], canonical: false };
  if (PAGE_BY_ID.has(m[1])) return { id: m[1], canonical: true };
  if (REG.aliases[m[1]] && PAGE_BY_ID.has(REG.aliases[m[1]])) return { id: REG.aliases[m[1]], canonical: false };
  return { id: 'overview', canonical: false };
}
function currentPageId() { return resolveHash().id; }
let navOpts = {};
let active = null; // { id, inst, el }
function navigate(id, opts) {
  if (!PAGE_BY_ID.has(id) && REG.aliases[id]) id = REG.aliases[id];
  navOpts = opts || {};
  // a link that asks for the deeper part of a page (a category, a search, advanced: true) opens "Erweitert" of its area first
  if (navOpts.advanced || navOpts.category || navOpts.query) { openAdvanced(id, navOpts); return; }
  if (currentPageId() === id && active && active.id === id) { route(true); return; }
  location.hash = '#/' + id;
}
function route(force) {
  const res = resolveHash();
  const id = res.id;
  // an old address: show the new one (the back button then skips the old one)
  if (!res.canonical && location.hash && location.hash !== '#/' + id) { try { history.replaceState(history.state, '', '#/' + id); } catch { /* ignore */ } }
  if (active && active.id === id && force !== true) return;
  const page = PAGE_BY_ID.get(id);
  const opts = navOpts; navOpts = {};
  const swap = () => {
    if (active && active.inst && active.inst.destroy) { try { active.inst.destroy(); } catch (e) { console.error(e); } }
    if (active && active.unsubs) active.unsubs.forEach(u => u());
    const view = $('#view');
    clear(view);
    const el = h('div', { class: 'page page-' + id, 'data-page': id });
    view.appendChild(el);
    const unsubs = [];
    const hub = hubOf(id);
    const scope = Object.assign(Object.create(ctx), { on: (evt, fn) => { const u = ctx.on(evt, fn); unsubs.push(u); return u; }, isSimple: () => !isAdvanced(hub.id) });
    ctx.page = id;
    let inst = null;
    try { inst = page.mount(el, scope, opts) || null; } catch (e) { console.error(e); el.appendChild(h('div', { class: 'card pad-24', text: 'Diese Seite konnte nicht geladen werden: ' + e.message })); }
    active = { id, inst, el, unsubs };
    enterPage(el);   // ---- Themes & Motion: the page's blocks and grid cards rise in one after the other
    renderBanners();
    // the top bar names the AREA; the tab bar below names the page inside it
    const simple = !isAdvanced(hub.id);
    const tab = REG.page.get(id) || { label: page.title };
    $('#topbar-title').textContent = hub.label;
    $('#topbar-desc').textContent = simple ? (SIMPLE_DESC[id] || page.desc || '') : (page.desc || '');
    clear($('#topbar-icon')).appendChild(icon(hub.icon || page.icon, 20));
    document.title = (hub.pages.length > 1 && tab.label !== hub.label ? tab.label + ' – ' : '') + hub.label + ' · VELOX';
    el.dataset.hub = hub.id;
    $('#main').scrollTop = 0;
    markNavActive(id);
    renderHubBar(id);
    placePill();
    // the user is looking at this page now: its hints are seen (the dots of the page and its area go quiet)
    if (ctx.hints.data) ctx.hints.seen(id);
  };
  // ---- Themes & Motion: direction-aware transition (down the sidebar = the new page comes from below)
  if (active) { const from = REG.order.indexOf(active.id); const to = REG.order.indexOf(id); pageTransition(swap, from < 0 || to < 0 ? 0 : Math.sign(to - from)); } else swap();
}

// ------------------------------------------------------------------ VELOX 4: "Erweitert" per area (no global mode)
let lastAdvanced = '';
const advancedKey = () => (Array.isArray(ctx.settings.advanced) ? ctx.settings.advanced.slice().sort().join(',') : '');
let pendingTo = null;
/** The settings changed (any page): when an area's "Erweitert" flipped, redraw the tab bar and the open page. */
function onSettingsChanged() {
  const key = advancedKey();
  if (key === lastAdvanced) return;
  lastAdvanced = key;
  if (!$('#view').firstChild && !active) return;
  renderNav();
  renderChips();
  if (pendingTo) { const t = pendingTo; pendingTo = null; go(t.id, t.nav); } else route(true);
}
function go(id, nav) {
  navOpts = Object.assign({}, nav || {}); delete navOpts.advanced;
  if (currentPageId() === id && active && active.id === id) { route(true); return; }
  location.hash = '#/' + id;
}
/** Opens or closes "Erweitert" of an area. Closing it on a tab that only exists in Erweitert leads to the area's first page. */
async function setAdvanced(hubId, on, opts = {}) {
  const hub = REG.hubById.get(hubId);
  if (!hub) return false;
  const cur = new Set(Array.isArray(ctx.settings.advanced) ? ctx.settings.advanced : []);
  if (cur.has(hubId) === !!on) { if (opts.to) go(opts.to, opts.nav); return true; }
  if (on) cur.add(hubId); else cur.delete(hubId);
  const here = currentPageId();
  const leaves = !on && hubOf(here).id === hubId && (REG.page.get(here) || {}).advanced;
  pendingTo = opts.to ? { id: opts.to, nav: opts.nav } : leaves ? { id: hub.pages[0].id } : null;
  const ok = await saveSettings({ advanced: Array.from(cur) }, { silent: true });
  pendingTo = null;
  return ok;
}
/** Into the deeper part of a page: opens "Erweitert" of its area, then the page (the "Erweitert" links of the simple views). */
function openAdvanced(page, nav) {
  if (!PAGE_BY_ID.has(page) && REG.aliases[page]) page = REG.aliases[page];
  return setAdvanced(hubOf(page).id, true, { to: page, nav });
}

// ------------------------------------------------------------------ staging
async function stage(id, on, opts = {}) {
  const t = ctx.byId.get(id);
  if (!t) return false;
  if (!ctx.applicable(t)) { if (!opts.silent) toast({ type: 'warn', title: 'Nicht verfügbar', text: t.naReason || 'Dieser Tweak passt nicht zu deinem PC.' }); return false; }
  if (on && t.risk === 'risky' && ctx.settings.confirmRisky !== false && !opts.confirmed) {
    const ok = await confirmRisky([t]);
    if (!ok) return false;
  }
  if (on === ctx.isApplied(id)) ctx.pending.delete(id); else ctx.pending.set(id, !!on);
  ctx.emit('pending');
  return true;
}
async function stageMany(ids, on, opts = {}) {
  const list = ids.map(id => ctx.byId.get(id)).filter(t => t && ctx.applicable(t) && (t.kind || 'toggle') === 'toggle');
  const risky = list.filter(t => on && t.risk === 'risky');
  if (risky.length && ctx.settings.confirmRisky !== false && !opts.confirmed) {
    if (!(await confirmRisky(risky))) return 0;
  }
  let n = 0;
  for (const t of list) {
    if (on === ctx.isApplied(t.id)) { if (ctx.pending.has(t.id)) { ctx.pending.delete(t.id); } continue; }
    ctx.pending.set(t.id, !!on); n++;
  }
  ctx.emit('pending');
  return n;
}
function confirmRisky(list) {
  const body = h('div', { class: 'risk-list' }, list.map(t => h('div', { class: 'risk-item' }, icon('alert', 16), h('div', {}, h('strong', { text: t.name }), h('p', { text: t.warning || 'Dieser Tweak senkt Sicherheit oder Stabilität.' })))));
  return confirmDialog({
    title: list.length === 1 ? 'Riskanten Tweak vormerken?' : plural(list.length, 'riskanter Tweak', 'riskante Tweaks') + ' vormerken?',
    text: 'Riskante Tweaks bringen etwas Leistung, nehmen dafür aber Schutz oder Stabilität weg. Du kannst sie später jederzeit zurücksetzen.',
    body, danger: true, checkbox: 'Ich weiß, was ich tue', confirmLabel: 'Vormerken'
  });
}
function unstage(id) { if (ctx.pending.delete(id)) ctx.emit('pending'); }
function clearPending() { ctx.pending.clear(); ctx.emit('pending'); }

function renderPending() {
  const bar = $('#pending');
  const n = ctx.pending.size;
  const onN = Array.from(ctx.pending.values()).filter(Boolean).length;
  const offN = n - onN;
  bar.classList.toggle('show', n > 0);
  bar.setAttribute('aria-hidden', n > 0 ? 'false' : 'true');
  for (const b of $$('button', bar)) b.tabIndex = n > 0 ? 0 : -1;
  root.classList.toggle('has-pending', n > 0);
  const cnt = $('#pending-count');
  if (n > 0) {
    const prev = Number(cnt.dataset.value || 0);
    if (Math.abs(n - prev) > 3) countUp(cnt, n, { from: prev, duration: 300 });
    else { cnt.dataset.value = String(n); cnt.textContent = String(n); }
    if (prev !== n) { cnt.classList.remove('bump'); void cnt.offsetWidth; cnt.classList.add('bump'); }
  }
  $('#pending-label').textContent = n === 1 ? 'Änderung vorgemerkt' : 'Änderungen vorgemerkt';
  $('#pending-detail').textContent = [onN ? onN + ' aktivieren' : '', offN ? offN + ' zurücksetzen' : ''].filter(Boolean).join(' · ');
  $('#pending-apply .btn-label').textContent = 'Anwenden';
  renderNav();
  if ($('#pending-pop') && !$('#pending-pop').hidden) fillPendingList();
}
function togglePendingList() {
  const pop = $('#pending-pop');
  if (pop.hidden) { fillPendingList(); pop.hidden = false; $('#pending-list-btn').setAttribute('aria-expanded', 'true'); document.documentElement.classList.toggle('has-pending-pop', !pop.hidden); }
  else closePendingList(false);
}
function closePendingList(refocus) {
  const pop = $('#pending-pop');
  if (pop.hidden) return;
  pop.hidden = true;
  document.documentElement.classList.remove('has-pending-pop');
  $('#pending-list-btn').setAttribute('aria-expanded', 'false');
  if (refocus) $('#pending-list-btn').focus();
}
function fillPendingList() {
  const pop = clear($('#pending-pop'));
  if (!ctx.pending.size) { pop.hidden = true; document.documentElement.classList.remove('has-pending-pop'); return; }
  for (const [id, on] of ctx.pending) {
    const t = ctx.byId.get(id);
    const rm = h('button', { class: 'icon-btn', type: 'button', 'aria-label': 'Entfernen: ' + (t ? t.name : id) }, icon('x', 14));
    rm.addEventListener('click', () => unstage(id));
    pop.appendChild(h('div', { class: 'pending-item' },
      h('span', { class: 'badge ' + (on ? 'badge-accent' : 'badge-neutral'), text: on ? 'An' : 'Aus' }),
      h('span', { class: 'pending-name', text: t ? t.name : id }), rm));
  }
}

/** "Anwenden" of the Vormerken-Leiste: the staged switches are ONE plan of the source "manual" - one job, one journal, one undo. */
async function applyPending() {
  if (!ctx.pending.size) return;
  if (ctx.busy) { toast({ type: 'warn', title: 'Bitte kurz warten', text: 'Eine andere Aufgabe läuft gerade.' }); return; }
  closePendingList(false);
  const onIds = []; const offIds = [];
  for (const [id, v] of ctx.pending) (v ? onIds : offIds).push(id);
  const allowRisky = onIds.some(id => (ctx.byId.get(id) || {}).risk === 'risky');   // confirmed when it was staged (confirmRisky)
  const run = await ctx.plan.run(ctx.plan.make({ source: 'manual', on: onIds, off: offIds, options: { allowRisky } }), { quiet: true });
  if (!run.ok) { ctx.emit('pending'); return; }
  const r = run.result;
  for (const id of onIds.concat(offIds)) ctx.pending.delete(id);
  ctx.emit('pending');
  const res = r.results || [];
  const okCount = res.filter(x => x.ok).length; const bad = res.filter(x => !x.ok); const failCount = bad.length;
  const skipped = ((r.skipped && r.skipped.rejected) || []).concat((r.skipped && r.skipped.na) || []);
  if (!okCount && !failCount) {
    if (skipped.length) toast({ type: 'warn', title: 'Nichts geändert', text: tweakName(skipped[0].id) + ': ' + (skipped[0].reason || 'passt nicht zu deinem PC') });
    return;
  }
  toast({
    type: failCount ? 'warn' : 'ok',
    title: failCount ? okCount + ' erledigt, ' + failCount + (simpleNow() ? ' nicht geklappt' : ' fehlgeschlagen') : plural(okCount, 'Änderung', 'Änderungen') + inDuration(r) + ' angewendet',
    text: failCount ? tweakName(bad[0].id) + ': ' + (bad[0].error || 'Fehler') : successLine(r.needs),
    action: r.undoable && !ctx.onlyRemovals(onIds.concat(offIds)) ? { label: 'Rückgängig', onClick: () => undoBackups(r.backupIds || []) } : null
  });
}
const tweakName = (id) => (ctx.byId.get(id) || { name: id }).name;
/** "Gesichert · Neustart empfohlen": the second half of every success toast. */
function successLine(needs, removed) {
  const n = needs || {};
  const after = n.reboot ? 'Neustart empfohlen, damit alles wirkt.' : n.logoff ? 'Einmal abmelden, damit alles wirkt.' : n.explorer ? (simpleNow() ? 'Die Taskleiste neu laden, damit alles sichtbar wird.' : 'Explorer neu laden, damit alles sichtbar wird.') : 'Wirkt sofort.';
  const undo = 'Gesichert – unter „Rückgängig“ holst du alles zurück. ';
  return (removed ? 'Entfernte Apps lassen sich nur über den Microsoft Store zurückholen. ' : undo) + after;
}

// ------------------------------------------------------------------ jobs
/**
 * Starts a job and follows it. opts: { overlay (default true), title, subtitle, quiet (no result toast),
 * onUpdate(job) }. Resolves with the final job, or null when it could not start.
 */
async function runJob(type, params, opts = {}) {
  // a quiet read-only job in the background (e.g. the restore point list of the Sicherungen page)
  // never blocks what the user or the boot scan starts: wait for it instead of refusing
  if (ctx.busy && ctx.busy.background && !opts.background) {
    // "Dein Plan" asks the KI to word its steps in the background - that can take a minute (Claude Code): what the user starts goes first, the wording gives way
    // VELOX 4.1: the same for the automatic KI-Analyse of the BIOS-Check (it runs by itself, 30-90 s with Claude Code) - the user's click goes first
    if ((ctx.busy.type === 'roadmap-words' || ctx.busy.type === 'ai-analyze') && ctx.busy.id) api.cancelJob(ctx.busy.id).catch(() => {});
    await waitIdle(30000);
  }
  // retryAfterBusy: the page cannot show anything without this read (the BIOS-Check's own scan) - wait for the running job instead of giving up
  if (ctx.busy && opts.retryAfterBusy) await waitIdle(120000);
  if (ctx.busy) {
    if (!opts.quietBusy) toast({ type: 'warn', title: 'Bitte kurz warten', text: 'Gerade läuft noch: ' + busyTitle(ctx.busy.type) + '.' });
    return null;
  }
  ctx.busy = { id: null, type, background: !!opts.background };
  ctx.emit('busy', ctx.busy);
  let jobId;
  try {
    const r = await api.startJob(type, params || {});
    jobId = r.jobId;
  } catch (e) {
    ctx.busy = null; ctx.emit('busy', null);
    if (e.status === 409 && e.body && e.body.jobId) {
      await followForeign(e.body.jobId, e.body.type);
      // retryAfterBusy: a read the page needs to show anything at all (the BIOS-Check's own scan) - the other job is over now, so ask once more
      if (opts.retryAfterBusy) return runJob(type, params, Object.assign({}, opts, { retryAfterBusy: false }));
      return null;
    }
    if (e.status !== 0) toast({ type: 'error', title: failTitle(type), text: e.message });
    return null;
  }
  return follow(jobId, type, opts);
}

/** Resolves once no job runs any more (or after ms). */
function waitIdle(ms) {
  if (!ctx.busy) return Promise.resolve(true);
  return new Promise((resolve) => {
    let off = null;
    const timer = setTimeout(() => { if (off) off(); resolve(!ctx.busy); }, ms);
    off = ctx.on('busy', (b) => { if (!b) { clearTimeout(timer); off(); resolve(true); } });
  });
}

/**
 * Someone else started a job (another window, or the backend was still busy): show it under its
 * real title, then remind the user that their own staged changes are still waiting.
 */
const foreignFollows = new Map();   // jobId -> promise: several quiet jobs of one page can run into the same foreign job - ONE overlay for it
function followForeign(jobId, knownType) {
  if (foreignFollows.has(jobId)) return foreignFollows.get(jobId);
  const p = followForeignOnce(jobId, knownType).finally(() => foreignFollows.delete(jobId));
  foreignFollows.set(jobId, p);
  return p;
}
async function followForeignOnce(jobId, knownType) {
  let type = knownType;
  if (!type) { try { type = (await api.job(jobId, 0)).type; } catch { type = null; } }
  toast({ type: 'info', title: 'VELOX ist gerade beschäftigt', text: 'Ich zeige dir die laufende Aufgabe: ' + ((JOB_META[type] || {}).title || 'Aufgabe') + '.' });
  await follow(jobId, type || 'job', {});
  if (ctx.pending.size) {
    toast({ type: 'info', title: 'Deine Änderungen sind noch vorgemerkt', text: plural(ctx.pending.size, 'Änderung wartet', 'Änderungen warten') + ' unten in der Leiste.', action: { label: 'Jetzt anwenden', onClick: () => applyPending() } });
  }
}

const shownJobs = new Set();   // jobIds that already have a job window: the page's own run and a 409 follow of the SAME job get ONE window
async function follow(jobId, type, opts = {}) {
  const meta = JOB_META[type] || SIMPLE_JOB[type] ? metaOf(type) : { title: 'Aufgabe läuft', icon: 'bolt' };
  const t0 = Date.now();
  if (opts.overlay !== false && shownJobs.has(jobId)) opts = Object.assign({}, opts, { overlay: false });
  const ownsWindow = opts.overlay !== false;
  if (ownsWindow) shownJobs.add(jobId);
  try { return await followJob(jobId, type, opts, meta, t0); } finally { if (ownsWindow) shownJobs.delete(jobId); }
}
async function followJob(jobId, type, opts, meta, t0) {
  ctx.busy = { id: jobId, type, background: !!opts.background };
  ctx.emit('busy', ctx.busy);
  if (!opts.background) root.classList.add('is-busy');   // a quiet job in the background (game detection, KI wording) must not fade the user's "Anwenden"
  const overlay = opts.overlay === false ? null : jobOverlay({
    title: opts.title || meta.title, subtitle: opts.subtitle || (ctx.mode.simulate && meta.mutating ? 'Testmodus: Änderungen werden nur simuliert.' : null),
    cancellable: !!meta.cancel, icon: opts.icon || meta.icon,
    onCancel: () => api.cancelJob(jobId).catch(() => {})
  });
  // "Überspringen": shown while the backend runs a step that may be skipped (a restore point,
  // a reset command) - the job itself goes on with the next step
  const panel = overlay ? Array.from(document.querySelectorAll('.layer .dialog.job')).pop() : null;
  let skipBtn = null;
  let skipHint = null;
  const syncSkip = (j) => {
    if (!panel) return;
    const want = j.status === 'running' && !!j.skippable;
    panel.classList.toggle('is-skippable', want);
    if (want && !skipBtn) {
      skipBtn = button({ label: 'Überspringen', icon: 'arrowRight', variant: 'secondary', attrs: { 'data-testid': 'job-skip', title: 'Diesen Schritt auslassen – der Rest läuft weiter' }, onClick: () => {
        skipBtn.disabled = true;
        const lbl = skipBtn.querySelector('.btn-label'); if (lbl) lbl.textContent = 'Wird übersprungen …';
        request('POST', '/api/jobs/' + encodeURIComponent(jobId) + '/skip').catch(() => {});
      } });
      const foot = panel.querySelector('.dialog-foot');
      if (foot) {
        skipHint = h('p', { class: 'job-skip-hint', text: 'Dauert es zu lange? Dann lass nur diesen Schritt aus – der Rest läuft weiter.' });
        foot.insertBefore(skipBtn, foot.firstChild);
        foot.insertBefore(skipHint, skipBtn);
      }
    } else if (!want && skipBtn) { skipBtn.remove(); skipBtn = null; if (skipHint) { skipHint.remove(); skipHint = null; } }
  };
  let job;
  try {
    job = await pollJob(jobId, (j) => { if (overlay) { overlay.update(j); syncSkip(j); } if (opts.onUpdate) opts.onUpdate(j); });
  } catch (e) {
    if (overlay) overlay.close();
    ctx.busy = null; ctx.emit('busy', null); root.classList.remove('is-busy');
    if (e.status !== 0) toast({ type: 'error', title: meta.title, text: e.message });
    return null;
  }
  ctx.busy = null;
  ctx.emit('busy', null);
  root.classList.remove('is-busy');
  if (skipBtn) { skipBtn.remove(); skipBtn = null; }
  if (panel) panel.classList.remove('is-skippable');
  if (overlay) {
    // Stay open when there is something to read: warnings in the log, a long job the user may have
    // walked away from, or when the caller asks for it (repair tools).
    // autoClose: the caller shows its own report right behind the overlay (the Start button's result card).
    const problems = (job.log || []).some(l => l.level === 'warn' || l.level === 'error');
    const long = job.startedAt && job.finishedAt ? (Date.parse(job.finishedAt) - Date.parse(job.startedAt)) > 20000 : (Date.now() - t0) > 20000;
    overlay.finish(job, { keep: job.status === 'done' && (!!opts.keepOpen || (!opts.autoClose && (problems || long))), summary: job.status === 'done' ? (opts.summary ? opts.summary(job) : jobSummary(type, job.result || {})) : null });
  }
  if (opts.onUpdate) opts.onUpdate(job);

  // VELOX 4.2: a scan that finishes while the intro still plays hands its (heavy) result over only when the motion is over
  if (opts.afterIntro) await opts.afterIntro();
  if (job.status === 'done' && job.result) applyResultLocally(type, job.result);
  if (meta.mutating || type === 'scan') await refreshState();
  if (type === 'plan-apply' && job.status === 'done' && job.result && job.result.actions) { ctx.cache.clean = null; }
  if (meta.mutating && job.status !== 'error') { ctx.cache.backups = null; ctx.cache.restorePoints = null; ctx.emit('backups'); }

  // quietError: the page shows the error itself (e.g. the KI-Optimierer with its way out) - a sticky
  // toast saying the same would only cover the content
  const quietError = typeof opts.quietError === 'function' ? opts.quietError() : !!opts.quietError;
  // Claude-Code-Freischaltung (core/AiGate.ps1): a locked job ends with job.gate - the status is stale now, the way to unlock is one click away
  if (job.status === 'error' && job.gate && job.gate.needsClaudeCode) {
    ctx.cache.aiStatus = null; ctx.emit('ai-status');
    toast({ type: 'warn', title: 'Dafür braucht VELOX Claude Code', text: friendlyError(job.error), action: { label: 'Claude Code einrichten', onClick: () => ctx.navigate('settings', { focus: 'claude-code' }) } });
  } else
  if (job.status === 'error') { if (!quietError) toast({ type: 'error', title: failTitle(type), text: friendlyError(job.error) }); }
  else if (job.status === 'cancelled') { if (!opts.quietCancel) toast({ type: 'info', title: 'Abgebrochen', text: 'Bereits erledigte Schritte bleiben gesichert.' }); }
  else if (!opts.quiet) resultToast(type, job.result || {}, opts);
  return job;
}
/** Backend errors can carry technical tails ("| at Invoke-…"); the toast shows the plain part. */
function friendlyError(msg) {
  const m = String(msg || '').split(/\s\|\s|\r?\n\s*at\s/)[0].trim();
  if (simpleNow()) return plainError(m);   // the simple view says it in one plain sentence
  return m || 'Unbekannter Fehler';
}
/** One plain line for the job overlay once it is done. */
function jobSummary(type, r) {
  const res = r.results || [];
  if (type === 'plan-apply') {
    const ok = res.filter(x => x.ok).length; const fail = res.length - ok;
    const W = ctx.words();
    const acts = ((r.actions && r.actions.results) || []).filter(x => x.ok !== false).length;
    const exs = ((r.extras && r.extras.results) || []).filter(x => x.ok).length;   // Autostart, Netzwerk, Spiele, Wartung (core/PlanKinds.ps1)
    if (!res.length && !acts && !exs) return 'Es gab nichts zu ändern – alles ist schon so eingestellt.';
    const removed = res.length && ctx.onlyRemovals(res.map(x => x.id));
    const off = res.length && res.every(x => x.op === 'off');
    const what = removed ? plural(ok, 'App', 'Apps') + inDuration(r) + ' entfernt' : res.length ? plural(ok, W.tweak, W.tweaks) + inDuration(r) + (off ? ' ' + W.reverted : ' angewendet') : '';
    return [what, acts ? plural(acts, 'Aufräum-Aufgabe', 'Aufräum-Aufgaben') + ' erledigt' : '', exs ? plural(exs, 'weitere Einstellung', 'weitere Einstellungen') + ' gesetzt' : ''].filter(Boolean).join(' · ') + (fail ? ' · ' + fail + ' fehlgeschlagen' : '') + needsSuffix(r.needs);
  }
  if (type === 'apply' || type === 'revert') {
    const ok = res.filter(x => x.ok).length; const fail = res.length - ok;
    const removed = res.length && ctx.onlyRemovals(res.map(x => x.id));
    const W = ctx.words();
    const what = removed ? plural(ok, 'App', 'Apps') + inDuration(r) + ' entfernt' : plural(ok, W.tweak, W.tweaks) + inDuration(r) + (type === 'apply' ? ' angewendet' : ' ' + W.reverted);
    return what + (fail ? ' · ' + fail + ' fehlgeschlagen' : '') + needsSuffix(r.needs);
  }
  if (type === 'run-action') {
    const ok = res.filter(x => x.ok !== false); const fail = res.length - ok.length;
    const msgs = ok.map(x => x.message).filter(Boolean);
    return (msgs.length === 1 ? msgs[0] : plural(ok.length, 'Aufgabe erledigt', 'Aufgaben erledigt')) + (fail ? ' · ' + fail + ' fehlgeschlagen' : '');
  }
  if (type === 'restore' || type === 'plan-undo') return plural(r.restored || 0, 'Wert', 'Werte') + ' wiederhergestellt' + (r.failed ? ' · ' + r.failed + ' fehlgeschlagen' : '');
  if (type === 'detweak') return detweakLine(r) + (typeof r.durationMs === 'number' ? ' · ' + fmtDuration(r.durationMs) : '') + needsSuffix(r.needs);
  if (type === 'restorepoint-clean') return plural(r.removed || 0, 'Wiederherstellungspunkt', 'Wiederherstellungspunkte') + ' gelöscht' + (r.failed ? ' · ' + r.failed + ' nicht gelöscht' : '');
  return null;
}
function needsSuffix(n) { n = n || {}; return n.reboot ? ' · Neustart empfohlen' : n.logoff ? ' · Abmelden nötig' : n.explorer ? ' · Explorer neu laden' : ''; }
/** Detweak result in words: values and commands are counted separately when the backend says so. */
function detweakLine(r) {
  const vals = typeof r.resetValues === 'number' ? r.resetValues : (typeof r.commandsRun === 'number' ? Math.max(0, (r.reset || 0) - r.commandsRun) : (r.reset || 0));
  const parts = [plural(vals, 'Wert', 'Werte') + ' zurückgesetzt'];
  if (typeof r.commandsRun === 'number' && r.commandsRun) parts.push(plural(r.commandsRun, 'Befehl', 'Befehle') + ' ausgeführt');
  if (r.applied) parts.push(plural(r.applied, 'Tweak', 'Tweaks') + ' danach angewendet');
  return parts.join(' · ');
}

function applyResultLocally(type, r) {
  if ((type === 'apply' || type === 'revert' || type === 'plan-apply') && Array.isArray(r.results)) {
    for (const x of r.results) if (x && x.id && x.status) ctx.state.statuses[x.id] = x.status;
    ctx.emit('statuses');
  }
  if (type === 'scan' && r.statuses) {
    ctx.state.statuses = r.statuses; if (r.profile) ctx.state.profile = r.profile;
    // "nicht verfügbar" follows the scan: a tweak is applicable unless the scan found it na (reason text from the scan result)
    const na = r.naReasons || {};
    for (const t of ctx.tweaks) {
      const gone = r.statuses[t.id] === 'na';
      if (gone) { t.applicable = false; t.naReason = na[t.id] || t.naReason || 'Auf diesem PC nicht vorhanden.'; }
      else if (t.applicable === false) { t.applicable = true; t.naReason = null; }
    }
    ctx.emit('catalog'); ctx.emit('statuses'); ctx.emit('state');
  }
  if (r.needs && typeof r.needs === 'object') { Object.assign(ctx.state.needs, r.needs); renderBanners(); renderChips(); }
}

function resultToast(type, r, opts = {}) {
  switch (type) {
    case 'plan-apply': {
      const res = r.results || [];
      const ok = res.filter(x => x.ok).length; const fail = res.length - ok;
      const firstErr = res.find(x => !x.ok);
      const acts = ((r.actions && r.actions.results) || []).filter(x => x.ok !== false).length;
      const exs = ((r.extras && r.extras.results) || []).filter(x => x.ok).length;
      const skipped = ((r.skipped && r.skipped.rejected) || []).concat((r.skipped && r.skipped.na) || []);
      if (!res.length && !acts && !exs) {
        toast(skipped.length ? { type: 'warn', title: 'Nichts geändert', text: tweakName(skipped[0].id) + ': ' + (skipped[0].reason || 'passt nicht zu deinem PC') } : { type: 'info', title: 'Schon alles eingestellt', text: 'Es gab nichts zu ändern.' });
        break;
      }
      const removed = res.length > 0 && ctx.onlyRemovals(res.map(x => x.id));
      const anyRemoved = res.some(x => (ctx.byId.get(x.id) || {}).kind === 'remove');
      const allOff = res.length > 0 && res.every(x => x.op === 'off');
      const W = ctx.words();
      const noun = removed ? ['App', 'Apps', 'entfernt'] : allOff ? [W.tweak, W.tweaks, W.reverted] : [W.tweak, W.tweaks, 'angewendet'];
      toast({
        type: fail ? 'warn' : 'ok', signature: !fail,
        title: fail ? ok + ' erledigt, ' + fail + ' fehlgeschlagen' : (opts.doneTitle || (res.length ? plural(ok, noun[0], noun[1]) + inDuration(r) + ' ' + noun[2] : exs && !acts ? plural(exs, 'Einstellung', 'Einstellungen') + ' gesetzt' : plural(acts, 'Aufräum-Aufgabe', 'Aufräum-Aufgaben') + ' erledigt')),
        text: fail && firstErr ? tweakName(firstErr.id) + ': ' + (firstErr.error || 'Fehler') : removed ? 'Nicht rückgängig zu machen. Neu installieren geht über den Microsoft Store.' + needsSuffix(r.needs).replace(' · ', ' ') : successLine(r.needs, anyRemoved),
        action: r.undoable && !removed ? { label: 'Rückgängig', onClick: () => undoBackups(r.backupIds || []) } : null
      });
      break;
    }
    case 'apply': case 'revert': {
      const res = r.results || [];
      const ok = res.filter(x => x.ok).length; const fail = res.length - ok;
      const firstErr = res.find(x => !x.ok);
      const removed = ctx.onlyRemovals(res.map(x => x.id));
      const anyRemoved = res.some(x => (ctx.byId.get(x.id) || {}).kind === 'remove');
      const W = ctx.words();
      const noun = removed ? ['App', 'Apps', 'entfernt'] : type === 'apply' ? [W.tweak, W.tweaks, 'angewendet'] : [W.tweak, W.tweaks, W.reverted];
      toast({
        type: fail ? 'warn' : 'ok', signature: !fail && type === 'apply',
        title: fail ? ok + ' erledigt, ' + fail + ' fehlgeschlagen' : (opts.doneTitle || plural(ok, noun[0], noun[1]) + inDuration(r) + ' ' + noun[2]),
        text: fail && firstErr ? tweakName(firstErr.id) + ': ' + (firstErr.error || 'Fehler') : removed ? 'Nicht rückgängig zu machen. Neu installieren geht über den Microsoft Store.' + needsSuffix(r.needs).replace(' · ', ' ') : successLine(r.needs, anyRemoved),
        action: r.backupId && !removed ? { label: 'Rückgängig', onClick: () => undoBackups([r.backupId]) } : null
      });
      break;
    }
    case 'restorepoint': {
      const title = r.ok === false ? (r.skipped ? 'Wiederherstellungspunkt übersprungen' : 'Kein Wiederherstellungspunkt') : 'Wiederherstellungspunkt erstellt';
      // the backend's message often repeats the title as its first sentence: say it only once
      let text = String(r.message || '');
      if (text.toLowerCase().startsWith(title.toLowerCase())) text = text.slice(title.length).replace(/^[\s.:–-]+/, '');
      toast({ type: r.ok === false ? 'warn' : 'ok', title, text });
      break;
    }
    case 'restorepoint-clean': toast({ type: r.failed ? 'warn' : 'ok', title: r.removed ? plural(r.removed, 'alter Wiederherstellungspunkt', 'alte Wiederherstellungspunkte') + ' gelöscht' : 'Nichts zu löschen', text: r.failed ? r.failed + ' konnten nicht gelöscht werden' + (r.errors && r.errors.length ? ': ' + friendlyError(r.errors[0]) : '.') : 'Der erste VELOX-Wiederherstellungspunkt bleibt als Sicherheitsnetz erhalten.' }); break;
    case 'restore': case 'plan-undo': toast({ type: r.failed ? 'warn' : 'ok', signature: !r.failed, title: plural(r.restored || 0, 'Wert', 'Werte') + ' wiederhergestellt', text: r.failed ? r.failed + ' konnten nicht zurückgesetzt werden' + (r.errors && r.errors.length ? ': ' + friendlyError(r.errors[0]) : '.') : 'Dein PC ist wieder auf dem Stand vor dieser Änderung.' + needsSuffix(r.needs).replace(' · ', ' ') }); break;
    case 'explorer-restart': toast({ type: 'ok', title: 'Explorer neu gestartet' }); break;
    case 'reboot': toast({ type: 'info', title: ctx.mode.simulate ? 'Neustart protokolliert (Testmodus)' : 'Neustart in 10 Sekunden', text: ctx.mode.simulate ? 'Im Testmodus startet der PC nicht neu.' : 'Speichere jetzt deine offenen Dateien.' }); break;
    case 'bios-reboot': toast({ type: 'info', title: r.simulated ? 'Neustart ins BIOS protokolliert (Testmodus)' : 'Neustart ins BIOS in 10 Sekunden', text: (r.simulated ? 'Im Testmodus startet der PC nicht neu.' : 'Speichere jetzt deine offenen Dateien. Der PC öffnet danach direkt das BIOS.') + (r.bitlockerPaused ? ' BitLocker ist für diesen einen Start pausiert.' : '') }); break;
    default: break;
  }
}

/** Undo = take the given journals (newest first) back - ONE job of the Plan-Motor however many there are. */
async function undoBackups(ids) {
  const r = await ctx.plan.undo({ backupIds: ids });
  if (!r.ok) return false;
  const simple = simpleNow();
  toast({ type: r.failed ? 'warn' : 'ok', title: 'Rückgängig gemacht', text: r.failed ? (simple ? 'Ein Teil ließ sich nicht zurücknehmen. Details findest du unter „Rückgängig“.' : r.failed + ' Werte konnten nicht zurückgesetzt werden. Details unter „Rückgängig“.') : simple ? 'Alles ist wieder wie vorher.' : 'Alles ist wieder wie vorher (' + plural(r.restored, 'Wert', 'Werte') + ').' });
  ctx.emit('backups');
  return true;
}

async function refreshState() {
  ctx.settling++;
  try {
    const s = await api.state();
    ctx.state = normalizeState(s);
    ctx.emit('state');
    ctx.emit('statuses');
    // a pending change that is now already true is no longer pending
    let changed = false;
    for (const [id, on] of Array.from(ctx.pending)) if (on === ctx.isApplied(id)) { ctx.pending.delete(id); changed = true; }
    if (changed) ctx.emit('pending');
    renderChips();
    renderBanners();
  } catch { /* connection handling lives in api.js */ } finally { ctx.settling--; }
}

async function saveSettings(partial, { silent } = {}) {
  try {
    const r = await api.settings(partial);
    ctx.settings = Object.assign({}, ctx.settings, r.settings || partial);
    applyTheme();
    ctx.emit('settings');
    if (!silent) toast({ type: 'ok', title: 'Gespeichert' });
    return true;
  } catch (e) {
    toast({ type: 'error', title: 'Konnte nicht speichern', text: e.message });
    return false;
  }
}

// ------------------------------------------------------------------ splash & end states
function showSplash() {
  const app = $('#app');
  app.setAttribute('inert', '');
  app.setAttribute('data-splash', '');
  splash.scanStart();
}
function updateSplash(job) {
  splash.update(job);
}
function hideSplash() {
  const app = $('#app');
  // the intro hands over (it never cuts itself short), fades, and is destroyed; the app behind is
  // already rendered, so it is usable the moment the splash is gone
  const release = () => { if (app.hasAttribute('data-splash')) { app.removeAttribute('data-splash'); if (!overlayOpen() && !ended) app.removeAttribute('inert'); } };
  return appShown.then(() => splash.finish(release)).then(release);
}

let ended = false;
function showEnded(reason) {
  if (ended) return;
  ended = true;
  const el = $('#ended');
  const title = reason === 'token' ? 'Sitzung ungültig' : 'Keine Verbindung zu VELOX';
  const text = reason === 'token'
    ? 'Dieses Fenster gehört zu einer alten VELOX-Sitzung. Du kannst es schließen – das aktuelle VELOX-Fenster öffnet sich, wenn du VELOX über ' + startHint(!!(ctx.mode || {}).simulate) + ' startest.'
    : 'VELOX wurde beendet oder antwortet gerade nicht. Kommt es zurück, geht es hier von selbst weiter. Sonst kannst du dieses Fenster schließen und VELOX über ' + startHint(!!(ctx.mode || {}).simulate) + ' neu starten.';
  clear(el).appendChild(h('div', { class: 'ended-card' },
    h('div', { class: 'ended-icon' }, icon('power', 30)),
    h('h1', { class: 'ended-title', text: title }),
    h('p', { class: 'ended-text', text }),
    reason === 'lost' ? h('p', { class: 'ended-retry', role: 'status' }, spinner(14), h('span', { text: 'Verbinde neu …' })) : null));
  el.hidden = false;
  requestAnimationFrame(() => el.classList.add('show'));
  $('#app').setAttribute('inert', '');
  splash.hide();
  // If VELOX comes back (e.g. the PC was just busy), quietly pick up where we were.
  if (reason === 'lost') waitForBackend().then(() => location.reload());
}
function showBootError(msg) {
  if (ended) return; // the session/connection screen already explains it
  const el = $('#ended');
  const retry = h('button', { class: 'btn btn-primary', type: 'button' }, icon('refresh', 16), h('span', { class: 'btn-label', text: 'Erneut versuchen' }));
  retry.addEventListener('click', () => location.reload());
  clear(el).appendChild(h('div', { class: 'ended-card' },
    h('div', { class: 'ended-icon tone-error' }, icon('alert', 30)),
    h('h1', { class: 'ended-title', text: 'VELOX konnte nicht starten' }),
    h('p', { class: 'ended-text', text: plainBootError(msg) }), retry));
  el.hidden = false;
  el.classList.add('show');
  splash.hide();
}

function plainBootError(msg) {
  const m = String(msg || '');
  if (/autoris|token/i.test(m)) return 'Dieses Fenster gehört zu einer alten VELOX-Sitzung. Schließ es und starte VELOX über ' + startHint(!!(ctx.mode || {}).simulate) + '.';
  if (/^Anfrage fehlgeschlagen \(5/.test(m)) return 'VELOX hatte beim Start einen internen Fehler. Versuch es noch einmal; hilft das nicht, starte VELOX neu.';
  return m || 'Unbekannter Fehler.';
}

// ------------------------------------------------------------------ command palette
function openPalette() {
  if ($('.palette') || !$('#splash').hidden) return;   // not under the start sequence
  const input = h('input', { class: 'palette-input', type: 'text', placeholder: 'Tweak, Seite oder Aktion suchen …', 'aria-label': 'Suchen', autocomplete: 'off', spellcheck: 'false', autofocus: true });
  const list = h('div', { class: 'palette-list', role: 'listbox', id: 'palette-list' });
  input.setAttribute('role', 'combobox');
  input.setAttribute('aria-controls', 'palette-list');
  input.setAttribute('aria-expanded', 'true');
  const panel = h('div', { class: 'palette', tabindex: '-1' },
    h('div', { class: 'palette-search' }, icon('search', 18), input, h('kbd', { text: 'Esc' })),
    list,
    h('div', { class: 'palette-foot' }, h('span', {}, h('kbd', { text: '↑' }), h('kbd', { text: '↓' }), ' auswählen'), h('span', {}, h('kbd', { text: 'Enter' }), ' ausführen'), h('span', {}, h('kbd', { text: 'Strg' }), h('kbd', { text: 'K' }), ' öffnen')));
  const layer = openLayer({ kind: 'palette', panel, label: 'Befehlspalette' });
  let items = []; let sel = 0;
  const actions = [
    { label: 'Jetzt analysieren', hint: 'KI-Vorschlag starten', icon: 'brain', run: () => navigate('advisor', { autostart: true }) },
    { label: 'Fremd-Tweaks suchen', hint: 'Scan starten', icon: 'undo', run: () => openAdvanced('detweak', { autostart: true }) },
    { label: 'Speicher aufräumen', hint: 'Aufräumen öffnen', icon: 'broom', run: () => navigate('cleanup') },
    { label: 'Wiederherstellungspunkt erstellen', hint: 'Sicherheitsnetz für Windows', icon: 'shieldCheck', run: () => runJob('restorepoint', { label: 'Manuell' }) },
    { label: 'System neu scannen', hint: 'Hardware und Status neu lesen', icon: 'refresh', run: () => initialScan(false, true) },
    { label: 'Explorer neu starten', hint: 'Taskleiste und Explorer neu laden', icon: 'refresh', run: () => runJob('explorer-restart', {}) },
    { label: 'BIOS-Check öffnen', hint: 'Was du im BIOS für deine Spiele einstellen solltest', icon: 'chip', run: () => navigate('bios') },
    { label: 'BIOS-Update öffnen', hint: 'Neues BIOS vom Hersteller – VELOX holt die Datei und bereitet den Stick vor', icon: 'download', run: () => navigate('bios-update') },
    { label: 'Vorgemerkte Änderungen anwenden', hint: 'Anwenden-Leiste ausführen', icon: 'check', run: () => applyPending(), when: () => ctx.pending.size > 0 },
    { label: 'Wartung öffnen', hint: 'Geplante Reinigung, PC-Doktor und Score einrichten', icon: 'calendar', run: () => openAdvanced('maintenance') },
    { label: 'Einrichtungs-Assistent starten', hint: 'PC erkennen, Ziel wählen, Paket anwenden', icon: 'rocket', run: () => openSetup(ctx, { reopen: true }) },
    { label: 'PC-Score neu prüfen', hint: 'Score aus echten Signalen berechnen', icon: 'gauge', run: () => { navigate('doctor'); runJob('score-check', {}, { overlay: false, quiet: true }).then(() => ctx.emit('backups')); } },
    { label: 'Animationen umschalten', hint: 'Maximal / Reduziert', icon: 'motion', run: () => saveSettings({ motion: ctx.settings.motion === 'reduced' || ctx.settings.motion === 'off' ? 'max' : 'reduced' }) },
    { label: 'PC optimieren', hint: 'Ein Klick: passende Anpassungen mit Vorschau', icon: 'bolt', run: () => { navigate('overview'); setTimeout(() => { const b = document.querySelector('[data-testid="home-optimize"]'); if (b) b.click(); }, 350); } }
  ];
  function build() {
    const q = input.value.trim();
    items = [];
    // every page, named by its area: "Gesundheit › Aufräumen". A tab behind "Erweitert" opens with it.
    const pages = REG.order.map(id => {
      const p = PAGE_BY_ID.get(id); const hub = hubOf(id); const tab = REG.page.get(id) || { label: p.title };
      const label = hub.pages.length > 1 ? hub.label + ' › ' + tab.label : hub.label;
      return { kind: 'page', label, hint: p.desc || '', icon: p.icon, run: () => (tab.advanced ? openAdvanced(id) : navigate(id)), s: Math.max(textScore(q, label) * 3, textScore(q, tab.label) * 3, textScore(q, p.title) * 2, textScore(q, p.keywords || '') * 1.5, textScore(q, p.desc || '')) };
    }).filter(x => x.s > 0);
    const acts = actions.filter(a => !a.when || a.when()).map(a => Object.assign({ kind: 'action', s: Math.max(textScore(q, a.label) * 3, textScore(q, a.hint)) }, a)).filter(x => x.s > 0);
    let tw = [];
    if (q.length >= 2) {
      // the match decides first: the small bonuses (applicable, impact) only order real matches - added before the filter they let EVERY tweak through
      tw = ctx.tweaks.filter(t => (t.kind || 'toggle') === 'toggle').map(t => ({ t, m: tweakScore(q, t, ctx.catName(t.category)) }))
        .filter(x => x.m > 0).map(({ t, m }) => ({ t, s: m + (ctx.applicable(t) ? 0.05 : 0) + (Number(t.impact) || 1) * 0.01 }))
        .sort((a, b) => b.s - a.s).slice(0, 30)
        .map(({ t, s }) => ({ kind: 'tweak', t, label: t.name, hint: ctx.catName(t.category), icon: (ctx.catById.get(t.category) || {}).icon || 'sliders', s }));
    }
    // with a query, the group holding the best match comes first ("Sicherungen" opens the page)
    const top = (arr) => arr.reduce((m, x) => Math.max(m, x.s), 0);
    const groups = q ? [['Tweaks', tw], ['Seiten', pages], ['Aktionen', acts]].sort((a, b) => top(b[1]) - top(a[1])) : [['Seiten', pages], ['Aktionen', acts]];
    clear(list);
    for (const [name, arr] of groups) {
      if (!arr.length) continue;
      arr.sort((a, b) => b.s - a.s);
      list.appendChild(h('div', { class: 'palette-group', text: name }));
      for (const it of arr) {
        const idx = items.length;
        items.push(it);
        let right = null;
        if (it.kind === 'tweak') {
          const on = ctx.effective(it.t.id); const na = !ctx.applicable(it.t);
          right = h('span', { class: 'palette-state' }, na ? h('span', { class: 'badge badge-neutral', text: 'Nicht verfügbar' }) : h('span', { class: 'badge ' + (on ? 'badge-ok' : 'badge-neutral'), text: on ? 'An' : 'Aus' }), h('span', { class: 'palette-enter', text: na ? '' : on ? 'Enter: ausschalten' : 'Enter: einschalten' }));
        } else right = h('span', { class: 'palette-enter', text: it.kind === 'page' ? 'Öffnen' : 'Ausführen' });
        const row = h('div', { class: 'palette-item', role: 'option', id: 'pi-' + idx, 'aria-selected': 'false', dataset: { idx } },
          h('span', { class: 'palette-icon' }, icon(it.icon, 17)),
          h('span', { class: 'palette-text' }, h('span', { class: 'palette-label', text: it.label }), it.hint && h('span', { class: 'palette-hint', text: it.hint })),
          right);
        row.addEventListener('mousemove', () => select(idx, false));
        row.addEventListener('click', () => exec(idx));
        list.appendChild(row);
      }
    }
    if (!items.length) list.appendChild(h('div', { class: 'palette-empty' }, icon('search', 22), h('span', { text: 'Nichts gefunden. Versuch es mit „Maus“, „Ping“ oder „Copilot“.' })));
    select(0, true);
  }
  function select(i, scroll) {
    sel = Math.max(0, Math.min(items.length - 1, i));
    for (const r of $$('.palette-item', list)) r.setAttribute('aria-selected', String(Number(r.dataset.idx) === sel));
    const cur = $('#pi-' + sel, list);
    if (cur) { input.setAttribute('aria-activedescendant', cur.id); if (scroll) cur.scrollIntoView({ block: 'nearest' }); }
  }
  async function exec(i) {
    const it = items[i];
    if (!it) return;
    if (it.kind === 'tweak') {
      const next = !ctx.effective(it.t.id);
      layer.close(true);
      const ok = await stage(it.t.id, next);
      if (ok) toast({ type: 'ok', title: (ctx.pending.has(it.t.id) ? 'Vorgemerkt: ' : 'Zurückgenommen: ') + it.t.name, text: ctx.pending.has(it.t.id) ? (next ? 'Wird eingeschaltet' : 'Wird ausgeschaltet') + ', sobald du unten auf „Anwenden“ klickst.' : 'Die vorgemerkte Änderung wurde entfernt.' });
      return;
    }
    layer.close(true);
    it.run();
  }
  input.addEventListener('input', build);
  input.addEventListener('keydown', (e) => {
    if (e.key === 'ArrowDown') { select(sel + 1, true); e.preventDefault(); }
    else if (e.key === 'ArrowUp') { select(sel - 1, true); e.preventDefault(); }
    else if (e.key === 'Enter') { exec(sel); e.preventDefault(); }
  });
  build();
}

// ------------------------------------------------------------------ go
boot().catch((e) => { console.error(e); showBootError(e && e.message); });

