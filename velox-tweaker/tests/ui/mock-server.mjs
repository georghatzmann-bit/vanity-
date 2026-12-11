#!/usr/bin/env node
// VELOX UI mock backend - implements docs/ARCHITECTURE.md section 7 in Node, so the front end can be
// developed and tested without PowerShell. Never touches the system; all state is in memory.
//
//   node tests/ui/mock-server.mjs [--port 0] [--token <hex>] [--profile desktop|laptop]
//        [--speed <ms per job step>] [--latency <ms per API call>] [--bulk <n extra tweaks>]
//        [--fresh-scan] [--fresh-setup] [--no-admin] [--exit-on-shutdown] [--quiet]
//
// Prints exactly one line "VELOX_READY http://127.0.0.1:<port>/?t=<token>" when listening.
// Catalog: data/ first, then tests/fixtures/, then the built-in sample (tests/ui/sample-data.mjs),
// decided per file so a half-written catalog still loads. Unparseable files are skipped with a warning.
//
// Mock-only endpoints (token required, never part of the real API):
//   GET  /__mock/stats   counters (heartbeats, shutdown requests, job types started)
//   POST /__mock/kill    stop answering (simulates the backend having exited)
//   POST /__mock/reset   rebuild all state from scratch
//   POST /__mock/mode    { hosted: bool } bootstrap.mode.hosted (VELOX.exe window, ARCHITECTURE section 11)
//   POST /__mock/ai      { claudeCode: 'ready'|'logged-out'|'missing', failNext: '<provider>' } KI provider state
//   POST /__mock/bios    { fixture: 'asus-5800x3d'|'dell-legacy' } which fake PC bios-scan reports (tests/ui/bios-sample.json)

import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';
import * as sample from './sample-data.mjs';
// ---- Gaming Lab: /api/lab/* + lab-* jobs (tests/ui/mock-lab.mjs)
import { labJobs, labRoute, resetLab } from './mock-lab.mjs';
// ---- PC-Doktor: /api/doctor/* + doctor-* jobs (tests/ui/mock-doctor.mjs)
import { doctorJobs, doctorRoute, resetDoctor, doctorFixture, doctorHeal } from './mock-doctor.mjs';
// >>> BIOS-AUTOMATIK (step D) >>>
import { biosAutoJobs, biosAutoRoute, biosAutoScan, resetBiosAuto, setBiosAuto, wrapBiosFlashJobs, biosAnalysisFacts } from './mock-bios.mjs';
// VELOX 4.1: Claude-Code-Freischaltung (the gate table) + KI-Analyse (ai-analyze, ai-analyze-apply, GET /api/ai/analysis)
import { createAiGate } from './mock-aigate.mjs';
// <<< BIOS-AUTOMATIK <<<
// ---- KI-Spiel-Tuner: /api/tuner/* + tuner-* jobs (tests/ui/mock-tuner.mjs)
import { tunerJobs, tunerRoute, resetTuner, tunerControl } from './mock-tuner.mjs';
// >>> SPIELE (step C) >>>
import { createGames, decorateGames, detectMeta, ownLogo, artBase, resetGames } from './mock-games.mjs';
// <<< SPIELE <<<
// ---- VELOX 2.1: Einrichtung, PC-Score, Zeitleiste, Profil teilen (tests/ui/mock-wave2.mjs)
import { createWave2 } from './mock-wave2.mjs';
// ---- VELOX 2.2: geplante Wartung (tests/ui/mock-maint.mjs)
import { createMaint } from './mock-maint.mjs';
// ---- VELOX 3: Netzwerk-Optimierer (tests/ui/mock-net.mjs)
import { createNet } from './mock-net.mjs';
// ---- VELOX 4 step E: Hinweise + Einweisung (tests/ui/mock-hints.mjs)
import { createHints } from './mock-hints.mjs';
// ---- VELOX 4.1: "Dein Plan", the one introduction (tests/ui/mock-roadmap.mjs)
import { createRoadmap } from './mock-roadmap.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const appRoot = path.resolve(here, '..', '..');
const uiRoot = path.join(appRoot, 'ui');

// ---------------------------------------------------------------- args
const argv = process.argv.slice(2);
function arg(name, def) {
  const i = argv.indexOf('--' + name);
  if (i < 0) return def;
  const v = argv[i + 1];
  return v === undefined || v.startsWith('--') ? true : v;
}
const opt = {
  port: Number(arg('port', 0)) || 0,
  token: String(arg('token', '')) || crypto.randomBytes(32).toString('hex'),
  profile: String(arg('profile', 'desktop')),
  speed: Number(arg('speed', 140)),
  latency: Number(arg('latency', 0)),
  bulk: Number(arg('bulk', 0)),
  freshScan: !!arg('fresh-scan', false),
  admin: !arg('no-admin', false),
  exitOnShutdown: !!arg('exit-on-shutdown', false),
  quiet: !!arg('quiet', false),
  dataRoot: String(arg('data-root', appRoot)),
  sample: !!arg('sample', false),
  claudeCode: String(arg('claude-code', 'missing')),
  // ---- VELOX 2.1: the Einrichtungs-Assistent is open on a new install (real backend); the mock starts "done" so the old
  // tests and servers need no setup step - the wizard tests post { setup: { done: false } } or pass --fresh-setup
  freshSetup: !!arg('fresh-setup', false)
};
// the one version number, like Velox.ps1 ($ctx.Version from VERSION)
const APP_VERSION = (() => { try { const v = fs.readFileSync(path.join(appRoot, 'VERSION'), 'utf8').trim(); return /^\d+\.\d+\.\d+$/.test(v) ? v : '1.0.0'; } catch { return '1.0.0'; } })();
const log = (...a) => { if (!opt.quiet) console.error('[mock]', ...a); };
// VELOX 4: the navigation comes from data/register.json - the same file the backend sends (core/Register.ps1 Get-VxRegisterDto)
const REGISTER = (() => {
  const r = JSON.parse(fs.readFileSync(path.join(appRoot, 'data', 'register.json'), 'utf8'));
  return { version: r.version || 1, hubs: r.hubs.map(h => ({ id: h.id, label: h.label, icon: h.icon, foot: !!h.foot, pages: h.pages.map(p => ({ id: p.id, label: p.label, advanced: !!p.advanced, deep: !!p.deep })) })),
    aliases: r.aliases || {}, catalog: { default: (r.catalog && r.catalog.default) || 'tweaks', homes: (r.catalog && r.catalog.homes) || {} } };
})();

// ---------------------------------------------------------------- catalog loading
function readJson(file) {
  try {
    if (!fs.existsSync(file)) return undefined;
    return JSON.parse(fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, ''));
  } catch (e) {
    log('skipping unparseable', path.relative(appRoot, file), '-', e.message);
    return undefined;
  }
}
function candidates(rel) {
  return [path.join(opt.dataRoot, 'data', rel), path.join(appRoot, 'tests', 'fixtures', rel), path.join(appRoot, 'tests', 'fixtures', 'data', rel)];
}
function firstJson(rel, pick) {
  if (opt.sample) return { value: undefined, from: 'built-in sample' };
  for (const f of candidates(rel)) {
    const j = readJson(f);
    const v = j === undefined ? undefined : pick(j);
    if (v !== undefined && v !== null) return { value: v, from: path.relative(appRoot, f) };
  }
  return { value: undefined, from: 'built-in sample' };
}
function loadTweakFiles() {
  // Per category: real data/ file first, then fixtures, then the built-in sample for categories
  // nobody has written yet (the catalog is being authored in parallel).
  const out = []; const covered = new Set(); const from = [];
  if (!opt.sample) {
    for (const dir of candidates('tweaks')) {
      if (!fs.existsSync(dir)) continue;
      const files = fs.readdirSync(dir).filter(f => f.endsWith('.json')).sort();
      let n = 0;
      for (const f of files) {
        const j = readJson(path.join(dir, f));
        if (!j || !Array.isArray(j.tweaks)) continue;
        const cat = j.category || f.replace(/\.json$/, '');
        if (covered.has(cat)) continue;
        covered.add(cat);
        for (const t of j.tweaks) if (t && t.id) { out.push(Object.assign({}, t, { category: cat })); n++; }
      }
      if (n) from.push(n + ' from ' + path.relative(appRoot, dir));
    }
  }
  let n = 0;
  for (const [cat, list] of Object.entries(sample.tweaks)) {
    if (covered.has(cat)) continue;
    for (const t of list) { out.push(Object.assign({}, t, { category: cat })); n++; }
  }
  if (n) from.push(n + ' from built-in sample');
  return { tweaks: out, from: from.join(', '), pureSample: covered.size === 0 };
}

const profile = JSON.parse(JSON.stringify(sample.profiles[opt.profile] || sample.profiles.desktop));
const INSTALLED_MISSING = new Set(['Microsoft.549981C3F5F10']);

function buildOf(p) { return Number((p.os && p.os.build) || 0); }
function evalWhen(w) {
  if (!w) return null;
  const build = buildOf(profile);
  const vendorName = { nvidia: 'NVIDIA', amd: 'AMD', intel: 'Intel' };
  if (w.os === 'win11' && build < 22000) return 'Nur für Windows 11';
  if (w.os === 'win10' && build >= 22000) return 'Nur für Windows 10';
  if (w.minBuild && build < w.minBuild) return w.minBuild >= 26100 ? 'Erst ab Windows 11 24H2 verfügbar' : 'Braucht eine neuere Windows-Version (Build ' + w.minBuild + ')';
  if (w.maxBuild && build > w.maxBuild) return 'Nur für ältere Windows-Versionen';
  if (w.formFactor && w.formFactor !== profile.formFactor) return w.formFactor === 'laptop' ? 'Nur für Laptops' : 'Nur für Desktop-PCs';
  if (w.gpuVendor && !profile.gpus.some(g => g.vendor === w.gpuVendor)) return 'Keine ' + vendorName[w.gpuVendor] + '-Grafikkarte gefunden';
  if (w.cpuVendor && profile.cpu.vendor !== w.cpuVendor) return 'Nur für ' + vendorName[w.cpuVendor] + '-Prozessoren';
  if (w.systemDisk && profile.systemDisk !== w.systemDisk) return w.systemDisk === 'ssd' ? 'Nur wenn Windows auf einer SSD liegt' : 'Nur wenn Windows auf einer Festplatte (HDD) liegt';
  if (w.minRamGB && profile.ram.totalGB < w.minRamGB) return 'Braucht mindestens ' + w.minRamGB + ' GB Arbeitsspeicher';
  if (w.maxRamGB && profile.ram.totalGB > w.maxRamGB) return 'Nur bei höchstens ' + w.maxRamGB + ' GB Arbeitsspeicher';
  if (w.package && INSTALLED_MISSING.has(w.package)) return 'App ist nicht installiert';
  return null;
}

function hash(s) { let h = 2166136261; for (const c of s) { h ^= c.charCodeAt(0); h = Math.imul(h, 16777619); } return h >>> 0; }
function fmtMb(b) { return b >= 1073741824 ? (b / 1073741824).toFixed(1).replace(".", ",") + " GB" : Math.round(b / 1048576) + " MB"; }

let W; // world state
function buildWorld() {
  const cats = firstJson('categories.json', j => Array.isArray(j.categories) ? j.categories : undefined);
  const tw = loadTweakFiles();
  const pr = firstJson('presets.json', j => Array.isArray(j.presets) ? j.presets : undefined);
  // Presets & KI: the kit around the entries (features, goals, legacy ids), like core/Presets.ps1 Get-VxPresetKitDto
  const prKit = firstJson('presets.json', j => Array.isArray(j.presets) ? { version: j.version || 1, features: j.features || null, goals: j.goals || null, legacy: j.legacy || null } : undefined).value || null;
  const dt = firstJson('detweak.json', j => (j && typeof j === 'object' && (j.registry || j.services || j.bcd)) ? j : undefined);
  const categories = JSON.parse(JSON.stringify(cats.value || sample.categories));
  let tweaks = tw.tweaks;

  if (opt.bulk > 0) {
    const catIds = categories.map(c => c.id).filter(c => !['cleanup', 'repair', 'apps'].includes(c));
    const risks = ['safe', 'safe', 'safe', 'moderate', 'risky'];
    for (let n = 0; n < opt.bulk; n++) {
      const cat = catIds[n % catIds.length];
      const risk = risks[n % risks.length];
      tweaks.push({ id: cat + '.bulk-' + n, category: cat, name: 'Lasttest-Eintrag ' + (n + 1), desc: 'Synthetischer Eintrag, um die Liste mit sehr vielen Zeilen zu testen.', kind: 'toggle',
        group: 'Lasttest', impact: 1 + (n % 3), risk, warning: risk === 'safe' ? null : 'Nur ein Test-Eintrag.', needs: n % 7 === 0 ? 'reboot' : 'none', tags: ['fps'],
        actions: [{ type: 'reg', path: 'HKCU\\Software\\VeloxBulk', name: 'Value' + n, kind: 'DWord', value: 1, default: null }] });
    }
  }
  const known = new Set(tweaks.map(t => t.id));
  for (const t of tweaks) if (!categories.some(c => c.id === t.category)) categories.push({ id: t.category, order: 99, icon: 'layers', name: t.category, desc: '' });
  categories.sort((a, b) => (a.order || 0) - (b.order || 0));

  const decorated = tweaks.map(t => {
    const naReason = evalWhen(t.when);
    return Object.assign({ kind: 'toggle', warning: null, needs: 'none', tags: [] }, t, { applicable: !naReason, naReason });
  });
  const presets = JSON.parse(JSON.stringify(pr.value || sample.presets)).map(p => {
    let ids = (p.ids || []).filter(id => known.has(id));
    if (p.id === 'ultimate' && ids.length === 0) ids = decorated.filter(t => t.kind === 'toggle' && t.risk !== 'risky' && t.applicable && !['cleanup', 'repair', 'apps', 'security'].includes(t.category)).map(t => t.id);
    return Object.assign({}, p, { ids });
  });
  const detweak = JSON.parse(JSON.stringify(dt.value || sample.detweak));

  const statuses = {};
  const seeds = { applied: ['gaming.gamedvr-off', 'privacy.adid-off', 'ui.file-ext', 'system.menu-delay'], custom: ['gaming.priority-sep', 'gaming.responsiveness'], partial: ['privacy.telemetry-min'], unknown: ['network.autotuning'] };
  const sampleIds = new Set(Object.values(sample.tweaks).flat().map(t => t.id));
  for (const t of decorated) {
    if (t.kind === 'action') continue;
    if (!t.applicable) { statuses[t.id] = 'na'; continue; }
    let st = 'default';
    if (t.kind === 'toggle') {
      if (sampleIds.has(t.id)) { for (const [k, ids] of Object.entries(seeds)) if (ids.includes(t.id)) st = k; }
      else { const h = hash(t.id); if (h % 11 === 0) st = 'applied'; else if (h % 23 === 1) st = 'custom'; else if (h % 29 === 2) st = 'partial'; }
    }
    statuses[t.id] = st;
  }

  // foreign tweaks seeded like section 6 describes
  const foreign = new Map();
  const regSeeds = { Win32PrioritySeparation: 38, SystemResponsiveness: 0, NetworkThrottlingIndex: 4294967295, LargeSystemCache: 1 };
  for (const r of detweak.registry || []) if (r.name in regSeeds) foreign.set('reg:' + r.path + '|' + r.name, { kind: 'reg', entry: r, current: regSeeds[r.name] });
  const ifeo = (detweak.registryKeys || [])[0];
  if (ifeo) foreign.set('key:' + ifeo.path.replace('*', 'csgo.exe'), { kind: 'key', entry: ifeo, current: 'vorhanden', path: ifeo.path.replace('*', 'csgo.exe') });
  for (const b of detweak.bcd || []) if (['useplatformclock', 'disabledynamictick'].includes(b.name)) foreign.set('bcd:' + b.name, { kind: 'bcd', entry: b, current: 'yes' });
  for (const s of detweak.services || []) if (s.name === 'SysMain') foreign.set('svc:' + s.name, { kind: 'svc', entry: s, current: 'Disabled' });

  const twoDaysAgo = new Date(Date.now() - 2 * 86400000);
  const seedBackup = {
    id: stamp(twoDaysAgo) + '-apply', label: 'Preset: Sicherer Boost', kind: 'apply', created: iso(twoDaysAgo), simulate: true, restorePoint: true,
    entries: decorated.filter(t => statuses[t.id] === 'applied').flatMap(t => journalFor(t, 'apply'))
  };

  log('catalog:', 'categories from', cats.from, '| tweaks', decorated.length, 'from', tw.from, '| presets from', pr.from, '| detweak from', dt.from);
  return {
    categories, tweaks: decorated, byId: new Map(decorated.map(t => [t.id, t])), presets, detweak, presetKit: prKit,
    settings: { accent: 'violet', motion: 'full', theme: 'zitrus', themeColor: '#3da9ff', bgAnim: true, confirmRisky: true, restorePoints: 'first', autoRestorePoint: true, startSound: true, minimizeToTray: false, introMode: 'long', introSeen: '', advanced: [], claude: { hasKey: false, model: 'claude-opus-5-5' },
      setup: { done: !opt.freshSetup, skipped: false, at: opt.freshSetup ? '' : iso(new Date()), goal: '', version: APP_VERSION },
      ai: { provider: '', autoAnalyze: true, claudeCode: { model: 'sonnet' }, groq: { hasKey: false, model: '' } },
      games: [{ id: 'fivem', name: 'FiveM', exe: 'FiveM_GTAProcess.exe', path: 'C:\\Users\\Spieler\\AppData\\Local\\FiveM\\FiveM.app\\data\\cache\\subprocess\\FiveM_GTAProcess.exe', boost: { priority: true, gpu: true, fso: false } }] },
    state: { statuses, profile: opt.freshScan ? profile : null, lastScan: opt.freshScan ? iso(new Date()) : null, needs: { explorer: false, reboot: false, logoff: false } },
    foreign,
    claudeCode: opt.claudeCode, aiFailNext: null,
    backups: [seedBackup],
    jobs: new Map(),
    running: null,
    restorePointDone: false,
    // like core/Engine.ps1 Get-VxSimRestorePoints: one Windows point + old VELOX points (one per job)
    restorePoints: [
      [12, 'Windows Update'], [9, 'VELOX: Preset: Sicherer Boost'], [8, 'VELOX: Tweaks: 3 aktiviert'], [6, 'VELOX: Detweak'],
      [5, 'VELOX: Tweaks: 1 aktiviert'], [3, 'VELOX: Preset: Gaming Max']
    ].map((x, i) => ({ sequence: 41 + i, description: x[1], created: iso(new Date(Date.now() - x[0] * 86400000)) })),
    rpNext: 47,
    restorePointBaseline: null,
    cleanSizes: null,
    startup: [
      { id: 'run:hkcu:Discord', name: 'Discord', command: '"C:\\Users\\Spieler\\AppData\\Local\\Discord\\Update.exe" --processStart Discord.exe', location: 'HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run', enabled: true },
      { id: 'run:hkcu:Steam', name: 'Steam', command: '"C:\\Program Files (x86)\\Steam\\steam.exe" -silent', location: 'HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run', enabled: true },
      { id: 'run:hkcu:OneDrive', name: 'Microsoft OneDrive', command: '"C:\\Program Files\\Microsoft OneDrive\\OneDrive.exe" /background', location: 'HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run', enabled: true },
      { id: 'run:hkcu:Spotify', name: 'Spotify', command: '"C:\\Users\\Spieler\\AppData\\Roaming\\Spotify\\Spotify.exe" --autostart --minimized', location: 'HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run', enabled: false },
      { id: 'run:hklm:EpicGamesLauncher', name: 'Epic Games Launcher', command: '"C:\\Program Files (x86)\\Epic Games\\Launcher\\Portal\\Binaries\\Win64\\EpicGamesLauncher.exe" -silent', location: 'HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Run', enabled: true },
      { id: 'folder:user:Updater.lnk', name: 'Updater <img src=x onerror="window.__veloxXss=1">', command: 'C:\\Temp\\<script>window.__veloxXss=2</script>\\upd.exe', location: 'Autostart-Ordner (Benutzer)', enabled: true },
      { id: 'task:NvTmRep', name: 'NVIDIA Telemetry Report', command: 'C:\\Program Files\\NVIDIA Corporation\\NvTelemetry\\NvTmRep.exe', location: 'Aufgabenplanung', enabled: true },
      { id: 'hklm-run|SecurityHealth', name: 'SecurityHealth', command: '%windir%\\system32\\SecurityHealthSystray.exe', location: 'Alle Benutzer (Registry)', enabled: true }
    ],
    stats: { heartbeats: 0, shutdowns: 0, bootstraps: 0, jobs: {}, unauthorized: 0, settingsPosts: [], biosReboots: [] },
    planRuns: [],   // VELOX 4 Plan-Motor: the runs (one undo per run)
    biosFixture: 'asus-5800x3d',
    shutdownTimer: null,
    shutdownSession: '',
    shutdownAt: 0,
    sessions: new Map(),
    foreignKeys: null,
    dead: false
  };
}

function iso(d) { return new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 19); }
function stamp(d) { return iso(d).replace(/[-:]/g, '').replace('T', '-'); }

function journalFor(t, mode) {
  const toApplied = mode === 'apply';
  return (t.actions || []).map(a => {
    const e = { tweakId: t.id };
    switch (a.type) {
      case 'reg': {
        const before = { exists: a.default !== null, kind: a.kind, value: a.default };
        const after = { exists: true, kind: a.kind, value: a.value };
        return Object.assign(e, { op: 'reg', path: a.path, name: a.name, before: toApplied ? before : after, after: toApplied ? after : before });
      }
      case 'regkey': return Object.assign(e, { op: 'regkey', path: a.path, before: toApplied ? a.default : a.present, after: toApplied ? a.present : a.default, tree: null });
      case 'service': return Object.assign(e, { op: 'service', name: a.name, before: toApplied ? a.default : a.start, after: toApplied ? a.start : a.default });
      case 'task': return Object.assign(e, { op: 'task', path: a.path, before: toApplied ? a.default : a.enabled, after: toApplied ? a.enabled : a.default });
      case 'bcd': return Object.assign(e, { op: 'bcd', name: a.name, before: toApplied ? a.default : a.value, after: toApplied ? a.value : a.default });
      case 'powerplan': return Object.assign(e, { op: 'powerplan', before: '381b4222-f694-41f0-9685-ff5bb260df2e', after: 'e9a42b02-d5df-448d-aa00-03f14749eb61' });
      case 'powersetting': return Object.assign(e, { op: 'powersetting', subgroup: a.subgroup, setting: a.setting, before: a.default, after: { ac: a.ac, dc: a.dc } });
      case 'feature': return Object.assign(e, { op: 'feature', name: a.name, before: a.default, after: a.enabled });
      case 'appx': return Object.assign(e, { op: 'appx', package: a.package, restorable: false });
      default: return Object.assign(e, { op: 'ps', mode });
    }
  });
}

// ---------------------------------------------------------------- jobs
const sleep = ms => new Promise(r => setTimeout(r, ms));
const MUTATING = new Set(['apply', 'revert', 'restorepoint', 'restore', 'detweak', 'run-action', 'startup-set', 'game-boost', 'explorer-restart', 'reboot', 'restorepoint-clean', 'bios-reboot', 'game-profile-apply', 'game-auto', 'bios-settings-apply', 'bios-settings-revert', 'bios-update-apply', 'profile-apply', 'plan-apply', 'plan-undo']);

function newJob(type, params) {
  const job = { id: crypto.randomBytes(6).toString('hex'), type, status: 'running', progress: 0, step: 'Wird vorbereitet …', log: [], result: null, error: null, _cancel: false, _params: params,
    skippable: false, _skip: false, durationMs: null, _start: Date.now() };
  W.jobs.set(job.id, job);
  W.running = job.id;
  W.stats.jobs[type] = (W.stats.jobs[type] || 0) + 1;
  const ctx = {
    step(text, p) { job.step = text; if (typeof p === 'number') job.progress = Math.max(job.progress, Math.min(1, p)); },
    log(level, msg) { job.log.push({ i: job.log.length, t: iso(new Date()), level, msg }); },
    async tick(mult) {
      // _mockDelayMs is a mock-only test hook (keeps a job running long enough to attach to it)
      if (params && params._mockDelayMs && !job._delayed) { job._delayed = true; await sleep(Math.min(20000, Number(params._mockDelayMs) || 0)); }
      await sleep(opt.speed * (mult || 1)); if (job._cancel) throw Object.assign(new Error('cancelled'), { cancelled: true }); },
    /** Like core/Common.ps1 Invoke-VxIsolated -Skippable: waits up to ms, ends early on "Überspringen". Returns true when skipped. */
    async skippableWait(ms) {
      job.skippable = true; job._skip = false;
      try {
        const end = Date.now() + ms;
        while (Date.now() < end) {
          await sleep(50);
          if (job._cancel) throw Object.assign(new Error('cancelled'), { cancelled: true });
          if (job._skip) return true;
        }
        return false;
      } finally { job.skippable = false; job._skip = false; }
    }
  };
  (async () => {
    try {
      const fn = JOBS[type];
      aigate.assertGate(type, params);   // Claude-Code-Freischaltung: a locked job without Claude Code ends with job.gate (core/AiGate.ps1)
      job.result = await fn(params || {}, ctx, job);
      try { wave2.after(type); } catch (e) { log('score', e.message); }   // ---- PC-Score: a point after jobs that change the picture
      job.durationMs = Date.now() - job._start;
      if (job.result && typeof job.result === 'object' && !Array.isArray(job.result)) job.result.durationMs = job.durationMs;
      job.progress = 1;
      job.status = 'done';
      job.step = 'Fertig';
    } catch (e) {
      if (e.cancelled) { job.status = 'cancelled'; job.step = 'Abgebrochen'; ctx.log('warn', 'Vom Benutzer abgebrochen.'); }
      else { job.status = 'error'; job.error = e.message || String(e); job.step = 'Fehlgeschlagen'; if (e.gate) job.gate = e.gate; ctx.log('error', job.error); }
    } finally {
      if (job.durationMs === null) job.durationMs = Date.now() - job._start;
      if (W.running === job.id) W.running = null;
    }
  })();
  return job;
}

function addNeeds(t) { if (t && t.needs && t.needs !== 'none' && W.state.needs[t.needs] !== undefined) W.state.needs[t.needs] = true; }
/** settings.restorePoints like core/Common.ps1 Get-VxRestorePointMode (old bool autoRestorePoint migrated). */
function rpMode() {
  const m = W.settings.restorePoints;
  return ['first', 'presets', 'off'].includes(m) ? m : (W.settings.autoRestorePoint === false ? 'off' : 'first');
}
const RP_STEP = 'Wiederherstellungspunkt wird erstellt – das kann bis zu 1–2 Minuten dauern';
/** Like core/Engine.ps1 New-VxRestorePoint in Testmodus: the baseline adopts the oldest VELOX point. */
async function makeRestorePoint(ctx, label, kind, p) {
  ctx.step(RP_STEP);
  const own = W.restorePoints.filter(x => x.description.startsWith('VELOX')).sort((a, b) => a.sequence - b.sequence);
  const baseline = kind === 'baseline' || !W.restorePointBaseline || !['created', 'adopted', 'skipped'].includes(W.restorePointBaseline.status);
  // _mockRpWaitMs: mock-only test hook - a slow restore point that can be skipped
  const skipped = await ctx.skippableWait(Math.min(20000, Number((p && p._mockRpWaitMs) || 0) || opt.speed * 2));
  if (skipped) {
    ctx.log('warn', 'Wiederherstellungspunkt übersprungen. VELOX sichert trotzdem jeden Wert im eigenen Journal.');
    if (baseline) W.restorePointBaseline = { status: 'skipped', created: iso(new Date()), sequence: null, description: 'VELOX: ' + label };
    return { ok: false, skipped: true, message: 'Wiederherstellungspunkt übersprungen. VELOX sichert trotzdem jeden Wert im eigenen Journal.' };
  }
  let item;
  if (baseline && own.length) {
    item = own[0];
    W.restorePointBaseline = { status: 'adopted', created: item.created, sequence: item.sequence, description: item.description };
    ctx.log('ok', 'Dein erster VELOX-Wiederherstellungspunkt gilt als Ausgangspunkt – es wird kein neuer angelegt.');
  } else {
    item = { sequence: W.rpNext++, description: 'VELOX: ' + label, created: iso(new Date()) };
    W.restorePoints.push(item);
    W.restorePointLast = item.created;
    if (baseline) W.restorePointBaseline = { status: 'created', created: item.created, sequence: item.sequence, description: item.description };
    ctx.log('info', 'Testmodus: Wiederherstellungspunkt "' + item.description + '" nur simuliert.');
  }
  W.restorePointDone = true;
  return { ok: true, skipped: false, message: 'Wiederherstellungspunkt erstellt.' };
}
/** Like core/Engine.ps1 Invoke-VxAutoRestorePoint: one baseline ever; mode 'presets' adds one before
 *  presets / KI plans / Detweak with 10+ tweaks, at most one per 24 h; everything else never. */
async function maybeRestorePoint(ctx, p, purpose, count) {
  const mode = rpMode();
  if (mode === 'off') return;
  const b = W.restorePointBaseline;
  if (!b || !['created', 'adopted', 'skipped'].includes(b.status)) {
    if (W.rpTried) return;
    W.rpTried = true;
    await makeRestorePoint(ctx, 'Ausgangszustand vor der ersten Änderung', 'baseline', p);
    return;
  }
  if (mode !== 'presets' || !['preset', 'plan', 'detweak'].includes(purpose) || (count || 0) < 10) return;
  const last = W.restorePointLast || (b && b.created);
  if (last && Date.now() - Date.parse(last) < 86400000) { ctx.log('info', 'Der letzte Wiederherstellungspunkt ist jünger als 24 Stunden – VELOX legt keinen weiteren an.'); return; }
  await makeRestorePoint(ctx, (p && p.label) || 'Großes Paket', 'extra', p);
}
function rpList() {
  const items = W.restorePoints.slice().sort((a, b) => a.sequence - b.sequence)
    .map(x => Object.assign({}, x, { velox: /^\s*VELOX/.test(x.description), manual: /^\s*VELOX:\s*(VELOX\s+)?manuell/i.test(x.description) }));
  const own = items.filter(x => x.velox);
  const b = W.restorePointBaseline;
  const keep = (b && b.sequence != null && own.find(x => x.sequence === b.sequence)) || own[0] || null;
  return { items, keep, extra: own.filter(x => !x.manual && (!keep || x.sequence !== keep.sequence)).length };
}
/** Same shape as core/Common.ps1 Get-VxStateDto: statuses, profile, lastScan, needs, foreignCount (null before the first detweak scan). */
function stateDto() {
  const s = W.state;
  return { statuses: s.statuses, profile: s.profile || null, lastScan: s.lastScan || null, needs: s.needs, foreignCount: typeof s.foreignCount === 'number' ? s.foreignCount : null,
    restorePointBaseline: W.restorePointBaseline };
}
/** Like core/Detweak.ps1 Set-VxForeignKeys: foreign keys of the last scan, count in state + profile. */
function setForeignKeys(keys) {
  W.foreignKeys = new Set(keys);
  W.state.foreignCount = W.foreignKeys.size;
  if (W.state.profile) W.state.profile.foreignCount = W.foreignKeys.size;
}
/** Like core/Detweak.ps1 Update-VxForeignAfterChange: what VELOX just reset/applied is not foreign. */
function dropForeign(keys) {
  if (!W.foreignKeys) return;
  for (const k of keys) W.foreignKeys.delete(k);
  setForeignKeys([...W.foreignKeys]);
}
/** source "velox": the tweak is applied and VELOX's newest journal for it set it (not a revert/restore). */
function setByVelox(id) {
  if (W.state.statuses[id] !== 'applied') return false;
  const b = W.backups.find(x => x.entries.some(e => e.tweakId === id));
  return !!b && b.kind !== 'revert' && b.kind !== 'restore';
}

function saveBackup(kind, label, entries) {
  const id = stamp(new Date()) + '-' + kind + '-' + crypto.randomBytes(2).toString('hex');
  W.backups.unshift({ id, label: label || kind, kind, created: iso(new Date()), simulate: true, restorePoint: W.restorePointDone, entries });
  return id;
}

const GOALS = {
  gaming: ['fps', 'stutter', 'latency', 'input'], competitive: ['latency', 'input', 'ping', 'competitive', 'fps'], balanced: ['quality-of-life', 'boot', 'bloat', 'fps'],
  privacy: ['privacy', 'telemetry', 'ads', 'ai'], laptop: ['bloat', 'boot', 'quality-of-life', 'ads'], streaming: ['streaming', 'network', 'fps'], fivem: ['fivem', 'gta', 'fps', 'stutter']
};
function advisorResult(params, engine) {
  const goal = GOALS[params.goal] ? params.goal : 'balanced';
  const tags = new Set(GOALS[goal]);
  const text = String(params.text || '').toLowerCase();
  if (/ruckel|stutter|lag|hänger|freeze/.test(text)) { tags.add('stutter'); tags.add('fps'); }
  if (/ping|lag|verbindung|netz/.test(text)) { tags.add('ping'); tags.add('network'); }
  if (/fivem|gta|stadt/.test(text)) { tags.add('fivem'); tags.add('gta'); }
  const laptop = profile.formFactor === 'laptop' || goal === 'laptop';
  const relevant = W.tweaks.filter(t => t.kind === 'toggle' && t.applicable && (t.risk !== 'risky' || params.allowRisky) && (t.tags || []).some(x => tags.has(x)) && !(laptop && (t.tags || []).includes('laptop-bad')));
  const weight = t => t.impact || 1;
  const total = relevant.reduce((s, t) => s + weight(t), 0) || 1;
  const done = relevant.filter(t => W.state.statuses[t.id] === 'applied').reduce((s, t) => s + weight(t), 0);
  const foreignPenalty = Math.min(12, W.foreign.size * 2);
  const score = Math.max(18, Math.min(96, Math.round(35 + 55 * done / total - foreignPenalty)));
  const plan = relevant.filter(t => W.state.statuses[t.id] !== 'applied').sort((a, b) => (b.impact || 0) - (a.impact || 0)).slice(0, 18)
    .map(t => ({ id: t.id, reason: reasonFor(t, goal), priority: t.impact >= 3 ? 1 : t.impact === 2 ? 2 : 3 }));
  const scoreAfter = Math.min(98, Math.max(score + 4, Math.round(35 + 55 * (done + plan.reduce((s, p) => s + weight(W.byId.get(p.id)), 0)) / total) + (W.foreign.size ? 4 : 0)));
  const findings = [];
  const st = W.state.statuses;
  if (st['power.ultimate-plan'] && st['power.ultimate-plan'] !== 'applied' && W.byId.get('power.ultimate-plan').applicable && !laptop)
    findings.push({ id: 'power-plan', severity: 'warn', title: 'Energieplan bremst deinen Prozessor', detail: 'Aktiv ist "Ausbalanciert". Der Prozessor taktet zwischen zwei Bildern herunter und braucht dann Zeit, um wieder hochzukommen.', fix: { type: 'tweaks', ids: ['power.ultimate-plan'] } });
  if (W.foreign.size > 0)
    findings.push({ id: 'foreign', severity: 'bad', title: W.foreign.size + ' Fremd-Tweaks von anderen Tools gefunden', detail: 'Einige Werte wurden von anderen Tweakern verstellt (z. B. HPET erzwungen). Das kann Ruckler verursachen. Setz sie unter „Fremd-Tweaks“ zurück.', fix: { type: 'page', page: 'detweak' } });
  if (st['gaming.gamedvr-off'] === 'applied') findings.push({ id: 'dvr', severity: 'good', title: 'Hintergrund-Aufnahme ist aus', detail: 'Game DVR kostet keine Leistung mehr.', fix: null });
  findings.push({ id: 'gfx-settings', severity: 'info', title: 'Grafikeinstellungen pro Spiel prüfen', detail: 'In den Windows-Grafikeinstellungen kannst du jedem Spiel die schnelle Grafikkarte fest zuweisen.', fix: { type: 'open', target: 'ms-settings:display-advancedgraphics' } });
  if (/ruckel|stutter|lag/.test(text)) findings.push({ id: 'stutter', severity: 'warn', title: 'Ruckler: wahrscheinliche Ursachen', detail: 'Hintergrund-Aufnahme, Energiesparen der CPU und Fremd-Timer-Einstellungen sind die häufigsten Gründe. Der Plan unten geht genau das an.', fix: { type: 'tweaks', ids: plan.slice(0, 3).map(p => p.id) } });
  if (profile.systemDriveFreeGB < 80) findings.push({ id: 'disk', severity: 'warn', title: 'Systemlaufwerk wird voll', detail: 'Weniger als 80 GB frei. Eine Reinigung schafft Platz.', fix: { type: 'page', page: 'cleanup' } });
  const goalName = { gaming: 'Gaming', competitive: 'Esport', balanced: 'Ausgewogen', privacy: 'Datenschutz', laptop: 'Laptop', streaming: 'Streaming', fivem: 'FiveM' }[goal];
  const summary = AI_NAMES[engine]
    ? AI_NAMES[engine] + ' hat dein System für „' + goalName + '“ bewertet: ' + plan.length + ' Änderungen bringen dich von ' + score + ' auf ' + scoreAfter + ' Punkte. Die größten Hebel sind Energieplan und Hintergrund-Aufnahmen.'
    : 'Dein PC ist gut ausgestattet, aber noch nicht auf „' + goalName + '“ eingestellt. ' + plan.length + ' Änderungen bringen dich von ' + score + ' auf ' + scoreAfter + ' Punkte.';
  return { engine, goal, score, scoreAfter, summary, findings, plan };
}
function reasonFor(t, goal) {
  const tg = t.tags || [];
  if (tg.includes('fivem')) return 'Speziell für FiveM: ' + t.desc;
  if (tg.includes('latency') || tg.includes('input')) return 'Senkt die Eingabeverzögerung. ' + t.desc;
  if (tg.includes('privacy') || tg.includes('telemetry')) return 'Weniger Daten an Microsoft. ' + t.desc;
  if (tg.includes('ping') || tg.includes('network')) return 'Stabilerer Ping. ' + t.desc;
  return t.desc;
}

const JOBS = {
  async scan(p, ctx, job) {
    const steps = ['Prozessor wird erkannt', 'Grafikkarte wird erkannt', 'Arbeitsspeicher wird gelesen', 'Laufwerke werden geprüft', 'Bildschirm wird erkannt', 'Windows-Version wird gelesen', 'Tweak-Status wird ermittelt'];
    // like core/Scan.ps1: job.partial grows in stages (hardware -> statuses -> details -> done)
    const total = W.tweaks.filter(t => (t.kind || 'toggle') !== 'action').length;
    let seq = 0;
    const publish = (stage, done) => {
      job.partial = { seq: ++seq, stage, atMs: Date.now() - job._start, hardwareCached: false, profile: JSON.parse(JSON.stringify(profile)),
        statuses: stage === 'hardware' ? {} : JSON.parse(JSON.stringify(W.state.statuses)), done, total, pending: total - done };
    };
    for (let i = 0; i < steps.length; i++) {
      ctx.step(steps[i] + ' …', (i + 1) / (steps.length + 1)); ctx.log('info', steps[i]);
      if (i < 5) publish('hardware', 0);
      else if (i === 5) { publish('statuses', Math.round(total * 0.85)); await sleep(450); }   // a poll (250 ms) sees the "x von y" stage
      await ctx.tick();
    }
    W.state.profile = profile; W.state.lastScan = iso(new Date());
    publish('done', total);
    ctx.log('ok', W.tweaks.length + ' Tweaks geprüft.');
    const naReasons = {};
    for (const [id, st] of Object.entries(W.state.statuses)) if (st === 'na') { const t = W.tweaks.find(x => x.id === id); naReasons[id] = (t && t.naReason) || 'Auf diesem PC nicht vorhanden.'; }
    return { profile, statuses: W.state.statuses, naReasons };
  },
  async apply(p, ctx) { return applyRevert(p, ctx, 'apply'); },
  async revert(p, ctx) { return applyRevert(p, ctx, 'revert'); },
  async restorepoint(p, ctx) {
    const x = await makeRestorePoint(ctx, p.label || 'Manuell', 'manual', p);
    return { ok: x.ok, message: x.ok ? 'Wiederherstellungspunkt erstellt (Testmodus: nur simuliert).' : x.message, skipped: x.skipped, timedOut: false, baseline: W.restorePointBaseline };
  },
  async 'restorepoint-list'(p, ctx) {
    ctx.step('Lese Wiederherstellungspunkte ...', 0.2); await ctx.tick(0.5);
    return Object.assign({ ok: true, message: '', baseline: W.restorePointBaseline, mode: rpMode() }, rpList());
  },
  async 'restorepoint-clean'(p, ctx) {
    ctx.step('Lese Wiederherstellungspunkte ...', 0.1); await ctx.tick(0.5);
    const l = rpList();
    const drop = l.items.filter(x => x.velox && !x.manual && (!l.keep || x.sequence !== l.keep.sequence));
    ctx.step('Lösche ' + drop.length + ' Wiederherstellungspunkte ...', 0.4); await ctx.tick();
    const gone = new Set(drop.map(x => x.sequence));
    W.restorePoints = W.restorePoints.filter(x => !gone.has(x.sequence));
    if (l.keep && (!W.restorePointBaseline || W.restorePointBaseline.sequence !== l.keep.sequence)) W.restorePointBaseline = { status: 'adopted', created: l.keep.created, sequence: l.keep.sequence, description: l.keep.description };
    ctx.log(drop.length ? 'ok' : 'info', drop.length ? drop.length + ' überflüssige VELOX-Wiederherstellungspunkte gelöscht.' : 'Keine überflüssigen VELOX-Wiederherstellungspunkte gefunden.');
    return { removed: drop.length, failed: 0, kept: l.keep, errors: [], baseline: W.restorePointBaseline };
  },
  async restore(p, ctx) {
    const b = W.backups.find(x => x.id === p.backupId);
    if (!b) throw new Error('Sicherung nicht gefunden.');
    await maybeRestorePoint(ctx, p, 'restore', 0);
    const entries = b.entries.slice().reverse();
    let restored = 0;
    for (let i = 0; i < entries.length; i++) {
      const e = entries[i];
      ctx.step('Wird wiederhergestellt: ' + (e.name || e.path || e.package || e.tweakId || e.op), (i + 1) / (entries.length + 1));
      if (e.detweakKey && e.foreign) W.foreign.set(e.detweakKey, e.foreign);
      if (e.op === 'netcfg') net.restore(e);
      restored++;
      ctx.log('ok', 'Zurückgesetzt: ' + (e.name || e.path || e.op));
      await ctx.tick(0.4);
    }
    const ids = new Set(b.entries.map(e => e.tweakId).filter(Boolean));
    for (const id of ids) {
      const t = W.byId.get(id);
      if (!t || t.kind === 'remove') continue;
      const dir = (b.entries.find(e => e.tweakId === id && e.planOp) || {}).planOp;   // a plan journal holds both directions
      if (dir) W.state.statuses[id] = dir === 'on' ? 'default' : 'applied';
      else if (b.kind === 'apply') W.state.statuses[id] = 'default';
      else if (b.kind === 'revert' || b.kind === 'detweak') W.state.statuses[id] = 'applied';
    }
    saveBackup('restore', 'Wiederherstellung: ' + b.label, []);
    return { restored, failed: 0, errors: [] };
  },
  // ---- VELOX 4 Plan-Motor (like core/Plan.ps1): one plan object, one pipeline, one undo
  async 'plan-preview'(p, ctx) { ctx.step('Prüfe den Plan für deinen PC ...', 0.3); await ctx.tick(0.3); return planPreview(p.plan); },
  async 'plan-apply'(p, ctx, job) { return planApply(p, ctx, job); },
  async 'plan-undo'(p, ctx, job) {
    let ids = Array.isArray(p.backupIds) ? p.backupIds.filter(Boolean) : [];
    if (p.runId) {
      const run = W.planRuns.find(r => r.runId === p.runId);
      if (!run) throw new Error('Diesen Lauf gibt es nicht mehr. Im Verlauf kannst du die Änderung einzeln zurücknehmen.');
      ids = run.backupIds.slice().reverse();
    }
    ids = Array.from(new Set(ids));
    if (!ids.length) throw new Error('Es gibt nichts zurückzunehmen.');
    let restored = 0; let failed = 0; const errors = [];
    for (const id of ids) {
      try { const r = await JOBS.restore({ backupId: id }, ctx, job); restored += r.restored; failed += r.failed; }
      catch (e) { if (e.cancelled) throw e; failed++; errors.push(e.message); }
    }
    for (const r of W.planRuns) if (r.backupIds.length && r.backupIds.every(b => ids.includes(b))) r.undone = true;
    return { restored, failed, errors, journals: ids.length, runId: p.runId || '', needs: W.state.needs };
  },
  async 'detweak-scan'(p, ctx) {
    const groups = ['Registry wird durchsucht', 'Boot-Einstellungen werden gelesen', 'Dienste werden geprüft', 'Geplante Aufgaben werden geprüft', 'Katalog-Tweaks werden verglichen'];
    for (let i = 0; i < groups.length; i++) { ctx.step(groups[i] + ' …', (i + 1) / (groups.length + 1)); ctx.log('info', groups[i]); await ctx.tick(); }
    const items = [];
    for (const [key, f] of W.foreign) {
      const e = f.entry;
      if (f.kind === 'reg') items.push({ key, source: 'detweak', tweakId: null, label: e.label, group: e.group, current: f.current, default: e.default });
      if (f.kind === 'key') items.push({ key, source: 'detweak', tweakId: null, label: e.label + ' (' + f.path.split('\\').slice(-2, -1)[0] + ')', group: e.group, current: 'vorhanden', default: 'nicht vorhanden' });
      if (f.kind === 'bcd') items.push({ key, source: 'detweak', tweakId: null, label: e.label, group: e.group, current: f.current, default: null });
      if (f.kind === 'svc') items.push({ key, source: 'detweak', tweakId: null, label: e.label, group: e.group, current: f.current, default: e.default });
    }
    for (const t of W.tweaks) {
      const s = W.state.statuses[t.id];
      if (t.kind !== 'toggle' || !['applied', 'custom', 'partial'].includes(s)) continue;
      const cat = W.categories.find(c => c.id === t.category);
      // like core/Detweak.ps1: real values for a single registry value, else the status text
      const acts = t.actions || [];
      const one = acts.length === 1 && acts[0].type === 'reg' && !String(acts[0].path).includes('*') ? acts[0] : null;
      const show = v => v === null || v === undefined ? 'nicht gesetzt' : Array.isArray(v) ? v.join(', ') : String(v);
      const current = one && s === 'applied' ? show(one.value) : s === 'applied' ? 'Angepasst' : s === 'partial' ? 'Teilweise angepasst' : 'Von anderem Tool geändert';
      items.push({ key: 'tweak:' + t.id, source: setByVelox(t.id) ? 'velox' : 'catalog', tweakId: t.id, label: t.name, group: cat ? cat.name : t.category, current, default: one ? show(one.default) : 'Windows-Standard' });
    }
    const foreign = items.filter(i => i.source !== 'velox');
    ctx.log(foreign.length ? 'warn' : 'ok', foreign.length + ' Fremd-Tweaks gefunden, ' + (items.length - foreign.length) + ' von VELOX selbst gesetzt.');
    setForeignKeys(foreign.map(i => i.key));
    return { items, commands: (W.detweak.commands || []).map(c => ({ id: c.id, label: c.label, desc: c.desc, defaultOn: !!c.defaultOn, needs: c.needs || 'none', risk: c.risk || 'safe' })), foreignCount: foreign.length };
  },
  async detweak(p, ctx) {
    const keys = Array.isArray(p.keys) ? p.keys : [];
    // like core/Detweak.ps1: no forced restore point any more - the policy decides
    await maybeRestorePoint(ctx, p, keys.length + (p.thenApply || []).length >= 10 ? 'detweak' : '', keys.length + (p.thenApply || []).length);
    const entries = [];
    let reset = 0, failed = 0, applied = 0, resetValues = 0, commandsRun = 0;
    const done = [];
    const total = keys.length + (p.commands || []).length + (p.thenApply || []).length + 1;
    let n = 0;
    for (const key of keys) {
      n++;
      ctx.step('Wird zurückgesetzt …', n / total);
      if (key.startsWith('tweak:')) {
        const id = key.slice(6); const t = W.byId.get(id);
        if (t) { entries.push(...journalFor(t, 'revert')); W.state.statuses[id] = 'default'; reset++; resetValues++; done.push(key); ctx.log('ok', 'Standard: ' + t.name); }
        else { failed++; ctx.log('error', 'Unbekannt: ' + key); }
      } else if (W.foreign.has(key)) {
        const f = W.foreign.get(key);
        entries.push({ op: f.kind === 'reg' ? 'reg' : f.kind === 'bcd' ? 'bcd' : f.kind === 'svc' ? 'service' : 'regkey', name: f.entry.name, path: f.path || f.entry.path, before: f.current, after: f.entry.default === undefined ? null : f.entry.default, detweakKey: key, foreign: f });
        W.foreign.delete(key); reset++; resetValues++; done.push(key); ctx.log('ok', 'Standard: ' + f.entry.label);
      } else { failed++; ctx.log('warn', 'Schon auf Standard: ' + key); }
      await ctx.tick(0.5);
    }
    for (const c of p.commands || []) {
      n++;
      const cmd = (W.detweak.commands || []).find(x => x.id === c);
      ctx.step('Befehl: ' + (cmd ? cmd.label : c), n / total);
      ctx.log('info', 'Testmodus: ' + (cmd ? cmd.script : c) + ' nur protokolliert.');
      if (cmd && cmd.needs && cmd.needs !== 'none') W.state.needs[cmd.needs] = true;
      if (cmd) { reset++; commandsRun++; } else failed++; // like the backend: reset = values + commands
      await ctx.tick(0.6);
    }
    for (const id of p.thenApply || []) {
      n++;
      const t = W.byId.get(id);
      if (!t || !t.applicable || t.kind !== 'toggle') continue;
      ctx.step('Wird angewendet: ' + t.name, n / total);
      entries.push(...journalFor(t, 'apply'));
      W.state.statuses[id] = 'applied'; applied++; addNeeds(t); done.push('tweak:' + id);
      ctx.log('ok', 'Angewendet: ' + t.name);
      await ctx.tick(0.4);
    }
    const backupId = saveBackup('detweak', 'Detweak', entries);
    dropForeign(done);
    return { reset, resetValues, commandsRun, failed, applied, backupId, needs: W.state.needs, errors: [], foreignCount: typeof W.state.foreignCount === 'number' ? W.state.foreignCount : 0 };
  },
  async advisor(p, ctx) { return advise(p, ctx, 'local'); },
  // ---- Presets & KI: "Frag VELOX" / Problem-Doktor / Genauer erklären (core/Assistant.ps1) + Claude Code setup (core/Claude.ps1)
  async assistant(p, ctx) {
    const prov = p.provider || 'offline';
    const mode = ['chat', 'explain', 'doctor'].includes(p.mode) ? p.mode : 'chat';
    const q = String(p.question || p.text || '').trim();
    if (mode === 'explain' && !W.byId.get(p.tweakId)) throw new Error('Diesen Tweak gibt es nicht (mehr) im Katalog.');
    if (mode !== 'explain' && !q) throw new Error('Schreib zuerst deine Frage.');
    const name = AI_NAMES[prov === 'claude-api' ? 'claude' : prov];
    ctx.step('Stelle die Daten deines PCs zusammen …', 0.3); await ctx.tick(1);
    let fallback = null; let offline = prov === 'offline';
    if (!offline && prov === 'claude-code' && W.claudeCode !== 'ready') { fallback = { provider: prov, error: 'Claude Code ist nicht angemeldet. Öffne PowerShell (nicht als Administrator), gib „claude auth login“ ein und melde dich an. Dann noch einmal versuchen.' }; offline = true; }
    if (!offline) { ctx.step((name || 'Die KI') + ' denkt nach …', 0.6); await ctx.tick(3); }
    const open = W.tweaks.filter(t => t.kind === 'toggle' && t.applicable && t.risk !== 'risky' && W.state.statuses[t.id] !== 'applied');
    const pick = (re) => open.filter(t => re.test(t.id + ' ' + (t.tags || []).join(' '))).slice(0, 6).map(t => t.id);
    const game = /fivem|gta/i.test(q) ? (/fivem/i.test(q) ? 'FiveM' : 'GTA V') : /valorant/i.test(q) ? 'Valorant' : null;
    const sent = ['Hardware (ohne Namen)', 'Tweak-Status (' + W.tweaks.filter(t => W.state.statuses[t.id] === 'applied').length + ' aktiv)', '3 Befunde der Smart-Analyse'];
    const base = { mode, provider: prov, engine: offline ? 'local' : prov, model: offline ? null : (prov === 'groq' ? 'openai/gpt-oss-120b' : prov === 'claude-api' ? W.settings.claude.model : 'claude-sonnet-5-5'), usage: null, offline, fallback, sent, tweakId: mode === 'explain' ? p.tweakId : null, dropped: [] };
    if (mode === 'explain') {
      const t = W.byId.get(p.tweakId);
      const verdict = !t.applicable ? 'passt-nicht' : t.risk === 'risky' ? 'eher-nicht' : (t.tags || []).some(x => ['fps', 'stutter', 'latency'].includes(x)) ? 'empfohlen' : 'neutral';
      const acts = verdict === 'empfohlen' && W.state.statuses[t.id] !== 'applied' ? [{ kind: 'tweaks', ids: [t.id], label: 'Diesen Tweak vormerken', reason: 'Passt zu deinem PC.' }, { kind: 'check', target: 'lab-bench', label: 'Vorher/Nachher messen', reason: 'Mit dem FPS-Benchmark siehst du, ob es bei dir etwas bringt.' }] : [];
      return Object.assign(base, { answer: t.desc + '\n' + (t.info || '') + '\nBei dir: ' + (verdict === 'empfohlen' ? 'empfohlen – deine Hardware profitiert davon.' : verdict === 'passt-nicht' ? (t.naReason || 'passt nicht zu deinem PC.') : 'kein Muss.'), verdict, causes: [], steps: [], actions: acts });
    }
    const acts = [];
    const tw = pick(/stutter|fps|latency/);
    if (/xmp|ram/i.test(q)) acts.push({ kind: 'page', target: 'bios', label: 'BIOS-Optimierer öffnen', reason: 'Dort steht, wie du XMP/EXPO für dein Mainboard einschaltest.' });
    if (tw.length) acts.push({ kind: 'tweaks', ids: tw, label: tw.length + ' passende Tweaks vormerken', reason: 'Weniger Hintergrund-Last und Ruckler für dein Spiel.' });
    acts.push({ kind: 'check', target: 'lab-bench', label: 'FPS messen', reason: 'Ein Benchmark zeigt, ob eine Änderung wirklich hilft – vorher und nachher.' });
    if (/stream|obs/i.test(q)) acts.push({ kind: 'preset', target: 'gaming+streaming', name: 'Gaming Max + Streamer-Modus', label: 'Preset mit Streamer-Modus', reason: 'Aufnahme und Overlays bleiben an.' });
    if (game) acts.push({ kind: 'page', target: 'tuner', game, label: 'Mit dem KI-Spiel-Tuner einrichten', reason: 'Der KI-Spiel-Tuner stellt ' + game + ' gezielt für deinen PC ein und misst das Ergebnis.' });
    if (mode === 'doctor') {
      acts.splice(1, 0, { kind: 'check', target: 'doctor', label: 'PC-Doktor-Check', reason: 'Liest Bluescreens, Absturzberichte und Hardware-Fehler aus – nur lesend.' });
      return Object.assign(base, { answer: offline ? 'Ohne KI kann VELOX nur die lokale Smart-Analyse befragen. Das fällt bei dir auf – und das kannst du gleich tun:' : 'Am wahrscheinlichsten bremst dein Arbeitsspeicher: er läuft ohne XMP-Profil. Dazu kommt Hintergrund-Last durch die Spielaufnahme.',
        verdict: 'keins', causes: [{ title: 'Arbeitsspeicher läuft nur mit 2133 MHz', detail: 'Dein DDR4 schafft deutlich mehr. Ohne XMP-Profil fehlen in CPU-lastigen Szenen spürbar Bilder.', likelihood: 'hoch' }, { title: 'Hintergrund-Aufnahme der Game Bar', detail: 'Windows hält eine Aufnahme bereit und kostet dabei etwas Leistung.', likelihood: 'mittel' }, { title: 'Shader-Cache des Spiels', detail: 'Nach Treiber-Updates baut das Spiel Shader neu – das ruckelt die ersten Minuten.', likelihood: 'gering' }],
        steps: [{ title: 'Miss einmal deine FPS', detail: 'Dann siehst du später, ob die Änderungen wirken.' }, { title: 'Schalte im BIOS XMP ein', detail: 'Der BIOS-Optimierer zeigt dir die Schritte für dein Mainboard.' }, { title: 'Merk die passenden Tweaks vor und wende sie an', detail: 'Alles wird vorher gesichert.' }, { title: 'Miss danach noch einmal', detail: 'Vergleich Vorher und Nachher im Gaming Lab.' }], actions: acts });
    }
    const answer = offline ? 'Das sagt die lokale Smart-Analyse zu deiner Frage (ohne KI, offline):\n- Bildschirm läuft nur mit 60 Hz: Stell in den Anzeigeeinstellungen 165 Hz ein.\n- Arbeitsspeicher läuft nur mit 2133 MHz: Schalte im BIOS XMP ein.\nFür eine richtige Antwort wähl oben eine KI.'
      : /xmp/i.test(q) ? 'Ja, bei dir lohnt sich XMP: dein DDR4-RAM läuft nur mit 2133 MHz, typisch für deine Riegel sind 3200 MHz. Das bringt in CPU-lastigen Spielen spürbar flüssigere Bilder.\n- Das geht nur im BIOS, nicht per Software.\n- Danach einmal FPS messen, dann siehst du den Unterschied.'
      : 'Bei dir bremst vor allem die Hintergrund-Aufnahme der Game Bar, und dein Bildschirm läuft nur mit 60 statt 165 Hz.\n- Stell die Bildwiederholrate in Windows auf 165 Hz.\n- Merk die Ruckler-Tweaks unten vor.\n- Miss vorher und nachher im Gaming Lab.';
    return Object.assign(base, { answer, verdict: 'keins', causes: [], steps: [], actions: acts.slice(0, 5) });
  },
  async 'cc-install'(p, ctx) {
    if (W.claudeCode !== 'missing') return { ok: true, alreadyInstalled: true, simulated: true, message: claudeCodeRow().message, status: claudeCodeRow() };
    ctx.log('info', 'Testmodus: Es wird nichts heruntergeladen oder installiert – VELOX spielt die Installation nur durch.');
    ctx.step('Lade das offizielle Installationsprogramm …', 0.12); await ctx.tick(2);
    ctx.step('Lädt Claude Code von downloads.claude.ai und prüft die Prüfsumme …', 0.3); await ctx.tick(3);
    ctx.log('info', 'Installer: Setting up Claude Code...');
    ctx.step('Richtet Claude Code für dein Konto ein …', 0.75); await ctx.tick(2);
    ctx.log('info', 'Installer: Claude Code successfully installed!'); ctx.log('info', 'Installer: Installation complete!');
    W.claudeCode = 'logged-out';
    const st = Object.assign(claudeCodeRow(), { simulated: true, canLogin: true });
    ctx.log('ok', 'Claude Code ist installiert (2.1.289). Jetzt noch anmelden.');
    return { ok: true, alreadyInstalled: false, simulated: true, message: st.message, status: st };
  },
  async 'cc-login'(p, ctx) {
    if (W.claudeCode === 'missing') throw new Error('Claude Code ist auf diesem PC nicht installiert.');
    ctx.log('info', 'Testmodus: Das Anmeldefenster wird nur simuliert – die Anmeldung gilt in 3 Sekunden als erledigt.');
    setTimeout(() => { if (W.claudeCode === 'logged-out') W.claudeCode = 'ready'; }, 3000);
    return { ok: true, opened: false, simulated: true, message: 'Testmodus: Anmeldung wird simuliert.', steps: ['Im neuen Fenster öffnet sich dein Browser – melde dich mit deinem Claude-Konto (Pro oder Max) an.', 'Steht im Fenster „Login successful“, drück dort Enter.', 'VELOX merkt die Anmeldung von selbst – oder klick auf „Fertig, prüfen“.'] };
  },
  async 'ai-status'(p, ctx) {
    const rows = [];
    if (!p.test || p.test === 'claude-code') {
      ctx.step('Suche Claude Code …', 0.3); await ctx.tick(2);
      rows.push(claudeCodeRow());
    }
    const s = W.settings;
    const api = { id: 'claude-api', name: 'Claude API', ready: s.claude.hasKey, hasKey: s.claude.hasKey, state: s.claude.hasKey ? 'ready' : 'no-key', model: s.claude.model, message: s.claude.hasKey ? 'API-Key hinterlegt.' : 'Kein API-Key hinterlegt.', tested: false };
    if (p.test === 'claude-api') { await ctx.tick(2); Object.assign(api, { tested: true, ok: s.claude.hasKey, message: s.claude.hasKey ? 'Verbindung klappt – der Key ist gültig. (Der Test hat nichts gekostet.)' : 'Noch kein API-Key hinterlegt.' }); }
    rows.push(api);
    const g = s.ai.groq;
    const groq = { id: 'groq', name: 'Groq', ready: g.hasKey, hasKey: g.hasKey, state: g.hasKey ? 'ready' : 'no-key', model: g.model, models: null, message: g.hasKey ? 'API-Key hinterlegt.' : 'Kein API-Key hinterlegt.', tested: false };
    if (p.test === 'groq') {
      await ctx.tick(2);
      const models = [{ id: 'openai/gpt-oss-120b', label: 'GPT-OSS 120B – beste Qualität', strict: true, recommended: true }, { id: 'openai/gpt-oss-20b', label: 'GPT-OSS 20B – sehr schnell', strict: true, recommended: false }, { id: 'llama-3.1-8b-instant', label: 'Llama 3.1 8B – am schnellsten, einfachere Antworten', strict: false, recommended: false }];
      Object.assign(groq, g.hasKey ? { tested: true, ok: true, models, message: 'Verbindung klappt – 3 Modelle verfügbar. (Der Test hat nichts gekostet.)' } : { ok: false, message: 'Noch kein Groq-Key hinterlegt.' });
    }
    rows.push(groq);
    rows.push({ id: 'offline', name: 'Smart-Analyse', ready: true, state: 'ready', message: 'Läuft immer, komplett offline.' });
    return { providers: rows, recommended: 'claude-code', preferred: s.ai.provider, gate: !p.test || p.test === 'claude-code' ? aigate.dto() : null };
  },
  async ai(p, ctx) {
    const prov = p.provider;
    if (prov === 'offline') return advise(p, ctx, 'local');
    if (!['claude-code', 'claude-api', 'groq'].includes(prov)) throw new Error("Unbekannte KI '" + prov + "'.");
    if (prov === 'claude-api' && !W.settings.claude.hasKey) throw new Error('Es ist noch kein Claude-API-Key hinterlegt. Trag ihn in den Einstellungen unter „KI“ ein.');
    if (prov === 'groq' && !W.settings.ai.groq.hasKey) throw new Error('Es ist noch kein Groq-API-Key hinterlegt. Trag ihn in den Einstellungen unter „KI“ ein – er ist kostenlos (console.groq.com/keys).');
    if (prov === 'claude-code' && W.claudeCode === 'missing') throw new Error('Claude Code ist auf diesem PC nicht installiert. Installier es in PowerShell (nicht als Administrator) mit: irm https://claude.ai/install.ps1 | iex – dann „claude“ starten und mit deinem Claude-Konto anmelden.');
    if (prov === 'claude-code' && W.claudeCode === 'logged-out') throw new Error('Claude Code ist nicht angemeldet. Öffne PowerShell (nicht als Administrator), gib „claude auth login“ ein und melde dich an. Dann noch einmal versuchen.');
    if (W.aiFailNext === prov) { W.aiFailNext = null; await ctx.tick(2); throw new Error(prov === 'groq' ? 'Dein kostenloses Groq-Limit ist gerade aufgebraucht. Versuch es in 30 Sekunden noch einmal oder nimm solange die Smart-Analyse.' : 'Dein Claude-Nutzungslimit ist gerade erreicht. Warte, bis es zurückgesetzt wird (Claude Code zeigt dir die Uhrzeit), oder nimm solange Groq oder die Smart-Analyse.'); }
    const r = await advise(p, ctx, prov);
    const model = prov === 'claude-api' ? W.settings.claude.model : prov === 'groq' ? (W.settings.ai.groq.model || 'openai/gpt-oss-120b') : 'claude-' + (W.settings.ai.claudeCode.model || 'sonnet') + '-5-5';
    return Object.assign(r, { engine: prov === 'claude-api' ? 'claude' : prov, provider: prov, model, usage: { input_tokens: 18234, output_tokens: 1420 } });
  },
  async claude(p, ctx) {
    if (!W.settings.claude.hasKey) throw new Error('Kein API-Key hinterlegt. Trage ihn unter Einstellungen ein.');
    const r = await advise(p, ctx, 'claude');
    return Object.assign(r, { model: W.settings.claude.model, usage: { input_tokens: 18234, output_tokens: 1420 } });
  },
  async 'clean-scan'(p, ctx) {
    // like core/Clean.ps1: every action tweak with a tier, a clean action or measure paths
    const measurable = (t) => (t.actions || []).some(a => a.type === 'clean' || (a.measure && a.measure.length));
    const list = W.tweaks.filter(t => t.kind === 'action' && (t.tier || measurable(t)));
    if (!W.cleanSizes) {
      W.cleanSizes = Object.fromEntries(list.map(t => {
        const id = t.id;
        const found = !/brave|vivaldi|opera-gx|ea-cache|chat-apps/.test(id);
        const running = /browser-chrome/.test(id) ? ['Chrome'] : [];
        return [id, { bytes: found ? (hash(id) % 1900 + 20) * 1048576 + (hash(id + 'b') % 1048576) : 0, files: found ? hash(id) % 4000 + 12 : 0, found, partial: id === 'cleanup.windows-old', measurable: measurable(t), running }];
      }));
    }
    for (let i = 0; i < list.length; i++) { ctx.step('Messe: ' + list[i].name, (i + 1) / (list.length + 1)); if (i % 6 === 0) await ctx.tick(0.3); }
    const items = list.map(t => Object.assign({ id: t.id }, W.cleanSizes[t.id] || { bytes: 0, files: 0, found: true, partial: false, measurable: measurable(t), running: [] }));
    return { items, totalBytes: items.reduce((s, x) => s + (x.measurable ? x.bytes : 0), 0) };
  },
  async 'run-action'(p, ctx, job) {
    // like core/Clean.ps1 Invoke-VxRunActionJob: job.live per item, opt-in only with confirmOptIn,
    // apps that run are skipped, tools report live percent, every item can be skipped
    const ids = Array.isArray(p.ids) ? p.ids : [];
    const results = [];
    const live = { id: '', index: 0, total: ids.length, progress: -1, percent: -1, elapsedSec: 0, files: 0, freed: 0, note: '', done: [] };
    job.live = live;
    const finish = (row) => { results.push(row); live.done.push(row); };
    for (let i = 0; i < ids.length; i++) {
      const t = W.byId.get(ids[i]);
      if (!t) { finish({ id: ids[i], ok: false, freedBytes: 0, message: 'Unbekannte Aktion.', status: 'failed', skipped: false, running: [] }); continue; }
      Object.assign(live, { id: t.id, index: i + 1, progress: -1, percent: -1, elapsedSec: 0, files: 0, freed: 0, note: '' });
      ctx.step('Führe aus: ' + t.name, i / ids.length);
      const size = W.cleanSizes && W.cleanSizes[t.id];
      if (t.tier === 'optin' && !p.confirmOptIn) { finish({ id: t.id, ok: false, freedBytes: 0, status: 'skipped', skipped: true, running: [], message: 'Nicht ausgeführt: Dieser Punkt braucht deine ausdrückliche Bestätigung („Alles“ mit Häkchen).' }); continue; }
      if (size && size.running && size.running.length) { finish({ id: t.id, ok: true, freedBytes: 0, status: 'skipped', skipped: true, running: size.running, message: 'Übersprungen: ' + size.running.join(', ') + ' läuft gerade. Schließe das Programm ganz (auch im Infobereich) und starte die Reinigung noch einmal.' }); continue; }
      const tool = (t.actions || []).find(a => a.type === 'tool');
      job.skippable = true; job._skip = false;
      let skipped = false;
      const steps = tool ? [0, 8.4, 21.7, 40.2, 62.3, 62.3, 81, 100] : [0.25, 0.5, 0.75, 1];
      for (let k = 0; k < steps.length; k++) {
        await ctx.tick(tool ? 20 : 2);
        if (job._skip) { skipped = true; break; }
        if (tool) {
          live.percent = steps[k]; live.progress = steps[k] / 100; live.elapsedSec = k * 7;
          live.note = k === 5 ? 'DISM wartet auf Windows (seit 10 Min. keine neue Meldung).' : '';
          ctx.step(t.name + ' – ' + String(steps[k]).replace('.', ',') + ' % · 0:' + String(k * 7).padStart(2, '0'), (i + steps[k] / 100) / ids.length);
        } else if (size) {
          live.progress = steps[k]; live.files = Math.round((size.files || 0) * steps[k]); live.freed = Math.round((size.bytes || 0) * steps[k]);
          ctx.step('Führe aus: ' + t.name, (i + steps[k]) / ids.length);
        }
      }
      job.skippable = false; job._skip = false;
      if (skipped) { ctx.log('warn', t.name + ': übersprungen'); finish({ id: t.id, ok: true, freedBytes: live.freed, status: 'skipped', skipped: true, running: [], message: 'Übersprungen.' }); continue; }
      const freed = size && size.measurable !== false ? size.bytes : (t.actions || []).some(a => a.type === 'clean') ? 42 * 1048576 : 0;
      const locked = size && size.files > 100 ? 3 : 0;
      if (size) W.cleanSizes[t.id] = Object.assign({}, size, { bytes: 0, files: locked });
      addNeeds(t);
      const message = tool ? (t.category === 'repair' ? 'Keine Fehler gefunden' : 'Fertig, ohne Fehler') : freed ? fmtMb(freed) + ' freigegeben' + (locked ? ' – ' + locked + ' Dateien waren gerade in Benutzung und bleiben' : '') : 'Ausgeführt';
      finish({ id: t.id, ok: true, freedBytes: freed, status: locked ? 'partial' : 'ok', skipped: false, running: [], locked, deleted: size ? size.files - locked : 0, message });
      ctx.log(locked ? 'warn' : 'ok', t.name + ': ' + message);
    }
    live.id = '';
    return { results, freedBytes: results.reduce((s, r) => s + (r.freedBytes || 0), 0) };
  },
  async 'startup-list'(p, ctx) { ctx.step('Autostart wird gelesen …', 0.5); await ctx.tick(); return { items: W.startup }; },
  async 'startup-set'(p, ctx) {
    const item = W.startup.find(i => i.id === p.id);
    if (!item) throw new Error('Eintrag nicht gefunden.');
    await ctx.tick(0.5);
    item.enabled = !!p.enabled;
    saveBackup('startup', (item.enabled ? 'Autostart an: ' : 'Autostart aus: ') + item.name, [{ op: 'startup', id: item.id, before: !item.enabled, after: item.enabled }]);
    return { ok: true, item };
  },
  async 'games-detect'(p, ctx) {
    const libs = ['Steam-Bibliotheken', 'Epic Games', 'GOG', 'Xbox / PC Game Pass', 'Rockstar Launcher', 'FiveM', 'Riot Games'];
    for (let i = 0; i < libs.length; i++) { ctx.step('Suche: ' + libs[i] + ' …', (i + 1) / 8); await ctx.tick(0.4); }
    const found = [
      { id: 'fivem', name: 'FiveM', exe: 'FiveM_GTAProcess.exe', path: 'C:\\Users\\Spieler\\AppData\\Local\\FiveM\\FiveM.app\\data\\cache\\subprocess\\FiveM_GTAProcess.exe', source: 'fivem' },
      { id: 'gta5', name: 'Grand Theft Auto V', exe: 'GTA5.exe', path: 'C:\\Program Files\\Rockstar Games\\Grand Theft Auto V\\GTA5.exe', source: 'rockstar', running: true },
      { id: 'cs2', name: 'Counter-Strike 2', exe: 'cs2.exe', path: 'C:\\Program Files (x86)\\Steam\\steamapps\\common\\Counter-Strike Global Offensive\\game\\bin\\win64\\cs2.exe', source: 'steam', appid: '730' },
      { id: 'valorant', name: 'VALORANT', exe: 'VALORANT-Win64-Shipping.exe', path: 'C:\\Riot Games\\VALORANT\\live\\ShooterGame\\Binaries\\Win64\\VALORANT-Win64-Shipping.exe', source: 'riot' },
      { id: 'fortnite', name: 'Fortnite', exe: 'FortniteClient-Win64-Shipping.exe', path: 'C:\\Program Files\\Epic Games\\Fortnite\\FortniteGame\\Binaries\\Win64\\FortniteClient-Win64-Shipping.exe', source: 'epic', appid: 'Fortnite' },
      { id: 'ironharbor', name: 'Iron Harbor', exe: 'IronHarbor-Win64-Shipping.exe', path: 'D:\\SteamLibrary\\steamapps\\common\\Iron Harbor\\IronHarbor\\Binaries\\Win64\\IronHarbor-Win64-Shipping.exe', source: 'steam', appid: '999002' },
      { id: 'skycourier', name: 'Sky Courier', exe: 'SkyCourier.exe', path: 'C:\\XboxGames\\Sky Courier\\Content\\SkyCourier.exe', source: 'xbox', appid: 'Contoso.SkyCourier' },
      { id: 'lanternkeep', name: 'Lantern Keep', exe: 'LanternKeep.exe', path: 'C:\\GOG Games\\Lantern Keep\\LanternKeep.exe', source: 'gog', appid: '1207658924' }
    ];
    const games = found.map(g => {
      const b = W.settings.games.find(x => x.path.toLowerCase() === g.path.toLowerCase());
      const a = MOCK_ART[g.id];
      return Object.assign(g, { boost: b ? b.boost : { priority: false, gpu: false, fso: false }, art: a ? { cover: !!a.cover, icon: !!a.icon, shape: a.shape || 'wide', v: 'm1' } : { cover: false, icon: false, shape: null, v: '' } });
    });
    for (const b of W.settings.games) if (!games.some(g => g.path.toLowerCase() === b.path.toLowerCase())) games.push(Object.assign({ source: 'manual' }, b));
    ctx.log('ok', games.length + ' Spiele gefunden.');
    // >>> SPIELE (step C) >>> family, variant, own name/logo, profile level, hidden games, hints (tests/ui/mock-games.mjs)
    W.__gameList = decorateGames(games, W.settings.games);
    return Object.assign({ games: W.__gameList }, detectMeta());
    // <<< SPIELE <<<
  },
  async 'game-boost'(p, ctx) {
    if (!p.path || typeof p.path !== 'string') throw new Error('Kein Pfad angegeben.');
    if (!/\.exe$/i.test(p.path)) throw new Error('Bitte wähle eine .exe-Datei.');
    await ctx.tick(0.5);
    const exe = p.path.split(/[\\/]/).pop();
    let g = W.settings.games.find(x => x.path.toLowerCase() === p.path.toLowerCase());
    if (!g) { g = { id: exe.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/-exe$/, ''), name: exe.replace(/\.exe$/i, ''), exe, path: p.path, boost: {} }; W.settings.games.push(g); }
    g.boost = { priority: !!p.priority, gpu: !!p.gpu, fso: !!p.fso };
    saveBackup('game', 'Spiel-Boost: ' + g.name, [{ op: 'game', path: g.path, after: g.boost }]);
    return { ok: true, game: Object.assign({ source: 'manual' }, g) };
  },
  async 'pick-file'(p, ctx) { await ctx.tick(0.3); ctx.log('info', 'Testmodus: kein Dateidialog.'); return { path: null }; },
  async 'explorer-restart'(p, ctx) { ctx.step('Explorer wird neu gestartet …', 0.5); await ctx.tick(2); W.state.needs.explorer = false; ctx.log('ok', 'Explorer neu gestartet (Testmodus).'); return { ok: true }; },
  async reboot(p, ctx) { ctx.step('Neustart wird geplant …', 0.5); await ctx.tick(); ctx.log('info', 'Testmodus: shutdown /r /t 10 nur protokolliert.'); return { ok: true }; },
  // BIOS-Optimierer: the backend's own output for its fake PCs (tests/ui/bios-sample.json, kept in
  // step with core/Bios.ps1 by the 'bios' backend test)
  async 'bios-scan'(p, ctx) {
    ctx.step('Lese BIOS und Mainboard …', 0.2); await ctx.tick(0.6);
    const r = biosAutoScan() || JSON.parse(JSON.stringify(biosSample()[W.biosFixture])); // biosAutoScan: the BIOS-Automatik fake PCs (mock-bios.mjs)
    r.scanned = iso(new Date());
    if (W.state.profile) {
      const f = r.facts;
      W.state.profile.board = { vendor: f.board.vendor, vendorName: f.board.vendorName, model: f.board.model, biosVersion: f.bios.version, biosDate: f.bios.date, firmware: f.firmware.mode };
      W.state.profile.ram = Object.assign({}, W.state.profile.ram, { profile: f.ram.profile, profileConfidence: f.ram.profileConfidence });
    }
    const s = r.summary;
    ctx.log('ok', 'BIOS-Check: ' + s.ok + ' von ' + s.total + ' Punkten passen schon, ' + s.todo + ' fehlen, ' + s.unknown + ' unklar.');
    return r;
  },
  async 'bios-reboot'(p, ctx) {
    const f = biosSample()[W.biosFixture].facts;
    ctx.step('Prüfe, ob der Neustart ins BIOS geht …', 0.3); await ctx.tick();
    if (f.firmware.mode !== 'uefi') throw new Error('Dein PC startet nicht im UEFI-Modus – der Neustart direkt ins BIOS geht dann nicht. Starte normal neu und drück beim Start die BIOS-Taste (meist Entf oder F2).');
    const paused = !!p.suspendBitLocker && f.bitlocker.state === 'on';
    if (paused) ctx.log('info', '[Testmodus] BitLocker würde für genau einen Neustart pausiert.');
    ctx.log('info', '[Testmodus] shutdown /r /fw /t 10 wurde nur protokolliert – der PC startet nicht neu.');
    W.stats.biosReboots.push({ suspendBitLocker: !!p.suspendBitLocker });
    return { ok: true, simulated: true, bitlockerPaused: paused };
  }
};
// ---- Gaming Lab jobs
Object.assign(JOBS, labJobs);
// ---- PC-Doktor jobs
Object.assign(JOBS, doctorJobs);
// ---- BIOS-Automatik jobs (step D)
Object.assign(JOBS, biosAutoJobs);
wrapBiosFlashJobs(JOBS, MUTATING);   // VELOX 4.1: bios-reboot { watch } + bios-usb-prepare is a mutating job
// ---- KI-Spiel-Tuner jobs
Object.assign(JOBS, tunerJobs);
// >>> SPIELE (step C) >>> game-edit, game-profile, game-profile-apply, game-bench, game-auto + /api/games/* (tests/ui/mock-games.mjs)
const gamesMock = createGames({ W: () => W, saveBackup: (kind, label, entries) => saveBackup(kind, label, entries) });
Object.assign(JOBS, gamesMock.jobs);
// <<< SPIELE <<<
// ---- VELOX 2.1: Einrichtung, PC-Score, Zeitleiste, Profil teilen
const maint = createMaint({ W: () => W });
const hintsMock = createHints({ appRoot, hubs: REGISTER.hubs, now: () => iso(new Date()), covered: () => roadmapMock.covered() });
const roadmapMock = createRoadmap({ appRoot, now: () => iso(new Date()), version: () => APP_VERSION, W: () => W });
Object.assign(JOBS, roadmapMock.jobs);
const net = createNet({ W: () => W, applyRevert: (p, ctx, mode) => applyRevert(p, ctx, mode), saveBackup: (kind, label, entries) => saveBackup(kind, label, entries) });
Object.assign(JOBS, net.jobs);
const wave2 = createWave2({ extraEvents: () => maint.events(), W: () => W, appRoot, version: () => APP_VERSION, applyRevert: (p, ctx, mode) => applyRevert(p, ctx, mode), planApply: (p, ctx, job) => planApply(p, ctx, job) });
Object.assign(JOBS, wave2.jobs);
Object.assign(JOBS, maint.jobs);
const aigate = createAiGate({ W: () => W, JOBS, MUTATING, advisorResult: (p, e) => advisorResult(p, e), planApply: (p, ctx, job) => planApply(p, ctx, job), biosFacts: () => biosAnalysisFacts(), iso });

let BIOS_SAMPLE = null;
function biosSample() {
  if (!BIOS_SAMPLE) BIOS_SAMPLE = JSON.parse(fs.readFileSync(path.join(here, 'bios-sample.json'), 'utf8'));
  return BIOS_SAMPLE;
}

// ---------------------------------------------------------------- VELOX 4 Plan-Motor (like core/Plan.ps1)
// ---- VELOX 4 step B: the extra plan kinds (like core/PlanKinds.ps1)
const EXTRA_KINDS = ['startup', 'netcfg', 'gameboost', 'gamecfg', 'maintask'];
function planExtra(kind, it) {
  const id = String(it.id || ''); const op = it.op === 'off' ? 'off' : 'on';
  const R = (state, reason, row, item) => ({ state, reason: reason || '', row: row || null, item: item || null });
  const row = (name, detail, risk, category, o) => Object.assign({ kind, id, op, name, detail, risk, needs: 'none', category, removes: false }, o || {});
  if (kind === 'startup') {
    if (!/^[A-Za-z0-9_|:. -]{1,200}$/.test(id)) return R('rejected', 'Ungültige Autostart-Kennung.');
    const e = W.startup.find(i => i.id === id);
    if (!e) return R('rejected', 'Diesen Autostart-Eintrag gibt es nicht (mehr).');
    if (!!e.enabled === (op === 'on')) return R('done', '', null, { kind, id, op });
    return R('will', '', row(e.name, 'Autostart – ' + e.location, 'safe', 'startup'), { kind, id, op });
  }
  if (kind === 'netcfg') {
    const v = it.value || {}; const item = { kind, id };
    if (id === 'autotuning') return R('will', '', row('TCP-Empfangspuffer auf „normal“', 'Netzwerk', 'safe', 'network'), item);
    if (id === 'flushdns') return R('will', '', row('DNS-Zwischenspeicher leeren', 'Netzwerk', 'safe', 'network'), item);
    if (id === 'dns') {
      const servers = (Array.isArray(v.servers) ? v.servers : []).map(s => String(s).trim()).filter(Boolean);
      if (servers.length > 4) return R('rejected', 'Höchstens vier DNS-Server.');
      for (const s of servers) if (!/^(\d{1,3}\.){3}\d{1,3}$|^[0-9a-fA-F:]{3,45}$/.test(s)) return R('rejected', "'" + s.slice(0, 40) + "' ist keine gültige IP-Adresse.");
      item.value = { servers, adapters: v.adapters || 'all' };
      return R('will', '', row(servers.length ? 'DNS-Server: ' + servers.join(', ') : 'DNS wieder automatisch (vom Router)', 'Netzwerk', 'moderate', 'network'), item);
    }
    if (id === 'mtu') {
      const mtu = Number(v.mtu);
      if (!Number.isInteger(mtu) || mtu < 576 || mtu > 9000) return R('rejected', 'Die MTU muss zwischen 576 und 9000 liegen.');
      if (!/^\{?[0-9a-fA-F-]{36}\}?$/.test(String(v.guid || ''))) return R('rejected', 'Ungültige Adapter-Kennung.');
      item.value = { guid: v.guid, mtu };
      return R('will', '', row('MTU auf ' + mtu, 'Netzwerk', 'moderate', 'network'), item);
    }
    if (id === 'qos') {
      const dscp = Number(v.dscp);
      if (!/^[A-Za-z0-9_. -]{1,64}\.exe$/.test(String(v.exe || ''))) return R('rejected', 'Ungültiger Programmname.');
      if (!Number.isInteger(dscp) || dscp < 0 || dscp > 63) return R('rejected', 'DSCP muss zwischen 0 und 63 liegen.');
      item.value = { exe: v.exe, dscp };
      return R('will', '', row('Netzwerk-Priorität für ' + v.exe, 'DSCP ' + dscp, 'safe', 'network'), item);
    }
    if (id === 'qos-remove') {
      if (!/^[A-Za-z0-9_. -]{1,80}$/.test(String(v.name || ''))) return R('rejected', 'Ungültiger Regelname.');
      item.value = { name: v.name };
      return R('will', '', row('Netzwerk-Regel „' + v.name + '“ entfernen', 'Netzwerk', 'safe', 'network', { op: 'off' }), item);
    }
    return R('rejected', 'Unbekannte Netzwerk-Einstellung.');
  }
  if (kind === 'maintask') {
    const defs = { clean: 'Reinigung (schnell)', doctor: 'PC-Doktor-Untersuchung', score: 'PC-Score prüfen', update: 'VELOX-Update prüfen' };
    if (!defs[id]) return R('rejected', 'Diese Wartungsaufgabe gibt es nicht.');
    return R('will', '', row('Wartung: ' + defs[id], '', 'safe', 'maintenance'), { kind, id });
  }
  return R('rejected', 'Dieses Spiel kennt VELOX nicht – suche zuerst nach Spielen.');   // gameboost / gamecfg: the mock has no game library behind the plan
}
// a stand-in for the PC-Score signals: how much of the safe tweaks is active (the backend uses core/Score.ps1)
function mockMeasure() {
  const safe = W.tweaks.filter(t => (t.kind || 'toggle') === 'toggle' && t.risk === 'safe' && W.state.statuses[t.id] !== 'na');
  const applied = safe.filter(t => W.state.statuses[t.id] === 'applied').length;
  return { score: safe.length ? Math.round(100 * applied / safe.length) : null, measured: 2, confidence: 'low', applied, total: safe.length };
}

const PLAN_SOURCES = {
  auto: { name: 'PC optimieren (automatisch passend)', format: 'Preset: {0}', purpose: 'preset', risky: false }, package: { name: 'Paket', format: 'Preset: {0}', purpose: 'preset', risky: false },
  setup: { name: 'Einrichtungs-Assistent', format: 'Einrichtung: {0}', purpose: 'preset', risky: false }, manual: { name: 'Einzel-Anpassungen', format: '{0}', purpose: 'toggles', risky: true },
  ai: { name: 'KI-Vorschlag', format: 'KI-Plan ({0})', purpose: 'plan', risky: true }, assistant: { name: 'Frag VELOX', format: 'KI-Plan ({0})', purpose: 'plan', risky: false },
  profile: { name: 'Profil', format: 'Profil: {0}', purpose: 'preset', risky: false }, apps: { name: 'Apps entfernen', format: '{0}', purpose: 'toggles', risky: false },
  network: { name: 'Netzwerk', format: '{0}', purpose: 'plan', risky: false }, game: { name: 'Spiel', format: '{0}', purpose: 'toggles', risky: false },
  maintenance: { name: 'Wartung', format: 'Wartung: {0}', purpose: 'toggles', risky: false },
  // VELOX 4.1: Maximum package - the automatic part is safe, its optional row may carry risky tweaks (only with options.allowRisky)
  maximum: { name: 'Maximum-Paket', format: 'Preset: {0}', purpose: 'preset', risky: true },
  // VELOX 4.2: the PC-Doktor's "Alles beheben" - safe repairs only; items carry `reason` (why) and `fix`
  doctor: { name: 'PC-Doktor', format: 'Doktor: {0}', purpose: 'plan', risky: false }
};
function planPreview(raw) {
  raw = raw || {};
  const source = raw.source || 'manual';
  const src = PLAN_SOURCES[source];
  if (!src) throw new Error("Unbekannte Plan-Quelle '" + source + "'.");
  const o = raw.options || {};
  const allowRisky = o.allowRisky === true; const rp = o.restorePoint === 'skip' ? 'skip' : 'policy';
  const will = []; const done = []; const na = []; const rejected = []; const actions = []; const items = []; const seen = new Map();
  const extras = []; const conflicts = []; const autopilot = o.autopilot === true; const measure = o.measure === true || autopilot;
  const cpuName = String(((W.state.profile || {}).cpu || {}).name || '');
  const dualX3d = source !== 'manual' && /\b(7900|7950|9900|9950)X3D\b/i.test(cpuName);
  const x3dHostile = (t) => (t.actions || []).some(a => a.type === 'powerplan' || (a.type === 'powersetting' && ['0cc5b647-c1df-4637-891a-dec35c318583', 'ea062031-0e34-4ff1-9b6d-eb1059334028'].includes(String(a.setting || '').toLowerCase()))) || /X3D/.test(String(t.warning || '') + ' ' + String(t.info || ''));
  for (const it of Array.isArray(raw.items) ? raw.items : []) {
    const id = String((it && it.id) || ''); const kind = (it && it.kind) || 'tweak';
    if (EXTRA_KINDS.includes(kind)) {   // like core/PlanKinds.ps1
      const xk = kind + ':' + id;
      if (seen.has(xk)) { if (seen.get(xk).op !== String(it.op || '')) rejected.push({ kind, id, reason: 'Steht im Plan gleichzeitig auf An und Aus.' }); continue; }
      seen.set(xk, { op: String(it.op || '') });
      const x = planExtra(kind, it);
      if (x.state === 'will') { if (it.reason) x.row.reason = String(it.reason).replace(/[\x00-\x1F<>"]/g, ' ').slice(0, 400); extras.push(x.row); items.push(x.item); } else if (x.state === 'done') done.push({ kind, id, op: it.op || 'on' }); else if (x.state === 'na') na.push({ kind, id, reason: x.reason }); else rejected.push({ kind, id, reason: x.reason });
      continue;
    }
    if (!/^[a-z0-9]+(\.[a-z0-9-]+)+$/.test(id)) { rejected.push({ id, reason: 'Ungültige Kennung.' }); continue; }
    const t = W.byId.get(id);
    if (!t) { rejected.push({ id, reason: 'Unbekannt - steht nicht im Katalog.' }); continue; }
    if (kind === 'action' || t.kind === 'action') {
      if (t.kind !== 'action') { rejected.push({ id, reason: 'Keine Einmal-Aktion.' }); continue; }
      if (seen.has(id)) continue;
      seen.set(id, 'action');
      if (!t.applicable) { na.push({ id, reason: t.naReason }); continue; }
      actions.push(Object.assign({ kind: 'action', id, name: t.name, category: t.category, warning: t.warning || null, risk: t.risk, needs: t.needs || 'none', duration: t.duration || '' }, it.reason ? { reason: String(it.reason).replace(/[\x00-\x1F<>"]/g, ' ').slice(0, 400) } : {})); items.push({ kind: 'action', id });
      continue;
    }
    if (kind !== 'tweak') { rejected.push({ id, reason: "Die Art '" + kind + "' kennt der Plan-Motor nicht." }); continue; }
    const op = it.op === 'off' ? 'off' : 'on';
    if (seen.has(id)) { if (seen.get(id) !== op) rejected.push({ id, reason: 'Steht im Plan gleichzeitig auf An und Aus.' }); continue; }
    seen.set(id, op);
    if (op === 'on' && dualX3d && x3dHostile(t)) { const why = 'Würde bei deinem Ryzen X3D mit zwei Chiplets Leistung kosten - VELOX lässt es weg.'; na.push({ id, reason: why }); conflicts.push({ rule: 'x3d', id, name: t.name, reason: why }); continue; }
    if (t.kind === 'remove' && op === 'off') { rejected.push({ id, reason: 'Entfernte Apps kommen nur über den Microsoft Store zurück.' }); continue; }
    if (op === 'on' && t.risk === 'risky') {
      if (!src.risky) { rejected.push({ id, reason: 'Riskant - nie Teil von „' + src.name + '“.' }); continue; }
      if (!allowRisky) { rejected.push({ id, reason: 'Riskant - nur mit ausdrücklicher Bestätigung.' }); continue; }
    }
    const st = W.state.statuses[id];
    if (!t.applicable || st === 'na') { na.push({ id, reason: t.naReason || 'Auf diesem PC nicht vorhanden.' }); continue; }
    if ((op === 'on' && st === 'applied') || (op === 'off' && st === 'default')) { done.push({ id, op }); continue; }
    will.push(Object.assign({ kind: 'tweak', id, op, name: t.name, risk: t.risk, needs: t.needs || 'none', category: t.category, removes: t.kind === 'remove', exclusive: t.exclusive || '' }, it.reason ? { reason: String(it.reason).replace(/[\x00-\x1F<>"]/g, ' ').slice(0, 400) } : {}));
    items.push({ kind: 'tweak', id, op });
  }
  // exclusive groups: one winner per group (the active one first, else the first in the plan) - like ConvertTo-VxPlanPreview
  const claim = new Map();
  for (const d of done) { const dt = d.kind ? null : W.byId.get(d.id); if (dt && d.op === 'on' && dt.exclusive && !claim.has(dt.exclusive)) claim.set(dt.exclusive, d.id); }
  for (const w of will.slice()) {
    if (w.op !== 'on' || !w.exclusive) continue;
    if (!claim.has(w.exclusive)) { claim.set(w.exclusive, w.id); continue; }
    const keep = W.byId.get(claim.get(w.exclusive)); const why = 'Schließt sich mit „' + (keep ? keep.name : claim.get(w.exclusive)) + '“ aus - beides geht nicht zugleich.';
    conflicts.push({ rule: 'exclusive', group: w.exclusive, id: w.id, name: w.name, keptId: claim.get(w.exclusive), keptName: keep ? keep.name : '', reason: why });
    rejected.push({ id: w.id, reason: why }); will.splice(will.indexOf(w), 1); const ii = items.findIndex(i => i.kind === 'tweak' && i.id === w.id); if (ii >= 0) items.splice(ii, 1);
  }
  if (claim.has('dns-server')) for (const x of extras.slice()) if (x.kind === 'netcfg' && x.id === 'dns') {
    const why = 'Ein DNS-Anbieter des Plans setzt die DNS-Server schon - die eigene DNS-Einstellung wird nicht zusätzlich gesetzt.';
    conflicts.push({ rule: 'exclusive', group: 'dns-server', id: 'dns', name: x.name, keptId: claim.get('dns-server'), reason: why }); rejected.push({ kind: 'netcfg', id: 'dns', reason: why });
    extras.splice(extras.indexOf(x), 1); items.splice(items.findIndex(i => i.kind === 'netcfg' && i.id === 'dns'), 1);
  }
  for (const w of will) {
    if (w.op !== 'on' || !w.exclusive) continue;
    const rep = W.tweaks.filter(t2 => t2.exclusive === w.exclusive && t2.id !== w.id && W.state.statuses[t2.id] === 'applied').map(t2 => t2.name);
    if (rep.length) conflicts.push({ rule: 'replaces', group: w.exclusive, id: w.id, name: w.name, replaces: rep, reason: 'Ersetzt: ' + rep.join(', ') });
  }
  const on = will.filter(w => w.op === 'on').length; const off = will.length - on;
  const ord = { safe: 0, moderate: 1, risky: 2 };
  let maxRisk = 'safe'; const needs = { explorer: false, reboot: false, logoff: false };
  for (const w of will.concat(extras)) { if (w.op === 'on' && ord[w.risk] > ord[maxRisk]) maxRisk = w.risk; if (needs[w.needs] !== undefined) needs[w.needs] = true; }
  if (source === 'doctor') for (const ax of actions) { if (needs[ax.needs] !== undefined && ax.needs !== 'none') needs[ax.needs] = true; if (ord[ax.risk] > ord[maxRisk]) maxRisk = ax.risk; }   // like ConvertTo-VxPlanPreview
  let label = String(raw.label || '').trim().slice(0, 120);
  if (!label) label = on && off ? 'Tweaks: ' + on + ' aktiviert, ' + off + ' zurückgesetzt' : off ? 'Tweaks: ' + off + ' zurückgesetzt' : on ? 'Tweaks: ' + on + ' aktiviert' : src.name;
  let purpose = rp === 'skip' ? 'toggles' : src.purpose;
  if (!on && off && !extras.length) purpose = 'revert';
  const mode = rpMode(); const b = W.restorePointBaseline;
  const settled = b && ['created', 'adopted', 'skipped'].includes(b.status);
  const forecast = { mode, willCreate: mode !== 'off' && (!settled ? !W.rpTried : (mode === 'presets' && ['preset', 'plan', 'detweak'].includes(purpose) && will.length >= 10 && !(W.restorePointLast && Date.now() - Date.parse(W.restorePointLast) < 86400000))), why: '' };
  return {
    plan: { v: 1, source, label, ref: String(raw.ref || '').slice(0, 120), items, options: { allowRisky, restorePoint: rp, confirmOptIn: o.confirmOptIn === true, measure, autopilot } },
    journalLabel: src.format.replace('{0}', label), purpose, will, extras, done, na, rejected, actions, conflicts,
    counts: { will: will.length, on, off, actions: actions.length, extras: extras.length, done: done.length, na: na.length, rejected: rejected.length, conflicts: conflicts.filter(c => c.rule !== 'replaces').length },
    maxRisk, needs, undoable: will.some(w => !w.removes) || extras.some(x => !['maintask'].includes(x.kind) && !(x.kind === 'netcfg' && x.id === 'flushdns')), measure, autopilot, restorePoint: forecast
  };
}
async function planApply(p, ctx, job) {
  ctx.step('Prüfe den Plan für deinen PC ...', 0.01);
  const pv = planPreview(p.plan);
  const runId = stamp(new Date()) + '-' + crypto.randomBytes(2).toString('hex');
  for (const x of pv.rejected) ctx.log('warn', 'Nicht im Plan: ' + x.id + ' - ' + x.reason);
  const steps = pv.will.filter(w => w.op === 'on').concat(pv.will.filter(w => w.op === 'off'));
  const measureBefore = pv.measure ? mockMeasure() : null;
  const results = []; const entries = []; const backupIds = [];
  let rpMade = false;
  if (steps.length) {
    const before = W.restorePoints.length;
    await maybeRestorePoint(ctx, { label: pv.journalLabel, _mockRestorePointMs: p._mockRestorePointMs, _mockDelayMs: p._mockDelayMs }, pv.purpose, steps.length);
    rpMade = W.restorePoints.length > before;
    for (let i = 0; i < steps.length; i++) {
      const w = steps[i]; const t = W.byId.get(w.id); const mode = w.op === 'on' ? 'apply' : 'revert';
      ctx.step((mode === 'apply' ? 'Wird angewendet: ' : 'Wird zurückgesetzt: ') + t.name, 0.05 + 0.7 * (i + 0.5) / steps.length);
      await ctx.tick(0.6);
      if (t.id.endsWith('.bulk-13')) { results.push({ id: t.id, op: w.op, ok: false, status: W.state.statuses[t.id], error: 'Zugriff verweigert (Test)' }); ctx.log('error', t.name + ': Zugriff verweigert'); continue; }
      entries.push(...journalFor(t, mode).map(e => Object.assign(e, { planOp: w.op })));
      const status = mode === 'apply' ? 'applied' : 'default';
      W.state.statuses[t.id] = status;
      addNeeds(t);
      for (const a of t.actions || []) ctx.log('info', describe(a, mode));
      ctx.log('ok', (mode === 'apply' ? 'Angewendet: ' : 'Zurückgesetzt: ') + t.name);
      results.push({ id: t.id, op: w.op, ok: true, status, error: null });
    }
    if (entries.length) { const bid = saveBackup(steps.some(w => w.op === 'on') ? 'apply' : 'revert', pv.journalLabel, entries); backupIds.push(bid); }
    dropForeign(results.filter(r => r.ok).map(r => 'tweak:' + r.id));
  }
  let act = null; const journalIds = backupIds.slice();
  const newJournals = (before) => W.backups.map(b => b.id).filter(id => !before.has(id)).sort();
  if (pv.actions.length) { const before = new Set(W.backups.map(b => b.id)); act = await JOBS['run-action']({ ids: pv.actions.map(a => a.id), confirmOptIn: pv.plan.options.confirmOptIn }, ctx, job); journalIds.push(...newJournals(before)); }
  // the extra kinds: each executor keeps its own journal (like core/PlanKinds.ps1 Invoke-VxPlanExtras)
  const exResults = [];
  for (const kind of EXTRA_KINDS) {
    const its = pv.plan.items.filter(i => i.kind === kind);
    if (!its.length) continue;
    const before = new Set(W.backups.map(b => b.id));
    for (const it of its) {
      try {
        if (kind === 'startup') await JOBS['startup-set']({ id: it.id, enabled: it.op === 'on' }, ctx, job);
        else if (kind === 'netcfg') await JOBS['net-apply']({ label: pv.journalLabel, tweaks: [], revertTweaks: [], autotuning: it.id === 'autotuning', flushDns: it.id === 'flushdns', dns: it.id === 'dns' ? it.value : undefined, mtu: it.id === 'mtu' ? it.value : undefined, qos: it.id === 'qos' ? it.value : undefined, qosRemove: it.id === 'qos-remove' ? it.value.name : undefined }, ctx, job);
        else if (kind === 'maintask') await JOBS['maintenance-run']({ items: [it.id] }, ctx, job);
        exResults.push({ kind, id: it.id, op: it.op || '', ok: true, error: '', summary: '' });
      } catch (e) { if (e && e.cancelled) throw e; exResults.push({ kind, id: it.id, op: it.op || '', ok: false, error: e.message, summary: '' }); }
    }
    journalIds.push(...newJournals(before));
  }
  ctx.step('Prüfe das Ergebnis ...', 0.96); await ctx.tick(0.3);
  let measure = null;
  if (pv.measure) { const after = mockMeasure(); measure = { kind: 'score', before: measureBefore, after, delta: measureBefore.score !== null && after.score !== null ? after.score - measureBefore.score : null, note: 'Der PC-Score zählt, wie vollständig dein Setup ist. Er misst keine FPS - dafür gibt es unter „Spiele › Messen“ die Messung im Spiel.' }; }
  const ok = results.filter(r => r.ok).length;
  const actOk = act ? act.results.filter(r => r.ok !== false).length : 0;
  const exOk = exResults.filter(r => r.ok).length;
  const restorableJ = journalIds.filter(id => { const b = W.backups.find(x => x.id === id); return backupIds.includes(id) || (b && b.entries.some(e => e.op !== 'appx' && e.op !== 'cmd')); });
  const counts = { ok, failed: results.length - ok + (exResults.length - exOk), on: results.filter(r => r.ok && r.op === 'on').length, off: results.filter(r => r.ok && r.op === 'off').length, actions: actOk, extras: exOk, done: pv.counts.done, na: pv.counts.na, rejected: pv.counts.rejected, conflicts: pv.counts.conflicts };
  const undoable = restorableJ.length > 0 && pv.undoable;
  backupIds.splice(0, backupIds.length, ...Array.from(new Set(restorableJ)).sort());
  if (journalIds.length || actOk || exOk) W.planRuns.unshift({ runId, at: iso(new Date()), source: pv.plan.source, label: pv.plan.label, journalLabel: pv.journalLabel, ref: pv.plan.ref, counts, backupIds: backupIds.slice(), journalIds: Array.from(new Set(journalIds)).sort(), undoable, undone: false, autopilot: pv.autopilot, measure });
  const needs = { explorer: false, reboot: false, logoff: false };
  for (const r of results) { const t = W.byId.get(r.id); if (r.ok && t && needs[t.needs] !== undefined) needs[t.needs] = true; }
  if (pv.plan.source === 'doctor') { for (const a of (act ? act.results : [])) { const t = W.byId.get(a.id); if (a.ok !== false && t && t.needs === 'reboot') needs.reboot = true; } doctorHeal(); }   // VELOX 4.2: the fixture PC of the Doktor is repaired for its next scan
  return { runId, source: pv.plan.source, label: pv.plan.label, journalLabel: pv.journalLabel, plan: pv.plan, results, actions: act, extras: { results: exResults }, counts,
    verify: { checked: ok, ok, mismatches: [] }, skipped: { done: pv.done, na: pv.na, rejected: pv.rejected }, conflicts: pv.conflicts,
    backupId: journalIds[0] || null, backupIds, journalIds: Array.from(new Set(journalIds)).sort(), undoable, needs, autopilot: pv.autopilot, measure, restorePoint: { created: rpMade, forecast: pv.restorePoint }, timing: null, durationMs: 800 };
}

async function applyRevert(p, ctx, mode) {
  const ids = Array.isArray(p.ids) ? p.ids : [];
  if (!ids.length) throw new Error('Keine Tweaks ausgewählt.');
  const lbl = String(p.label || '');
  const purpose = p.purpose === 'plan' || /^KI-Plan/.test(lbl) ? 'plan' : /^Preset/.test(lbl) ? 'preset' : '';
  await maybeRestorePoint(ctx, p, mode === 'apply' ? purpose : 'revert', ids.length);
  const results = []; const entries = [];
  for (let i = 0; i < ids.length; i++) {
    const t = W.byId.get(ids[i]);
    ctx.step((mode === 'apply' ? 'Wird angewendet: ' : 'Wird zurückgesetzt: ') + (t ? t.name : ids[i]), (i + 0.5) / ids.length);
    await ctx.tick(0.6);
    if (!t) { results.push({ id: ids[i], ok: false, status: 'unknown', error: 'Unbekannter Tweak' }); ctx.log('error', 'Unbekannt: ' + ids[i]); continue; }
    if (!t.applicable) { results.push({ id: t.id, ok: false, status: 'na', error: t.naReason }); ctx.log('warn', t.name + ': ' + t.naReason); continue; }
    if (mode === 'revert' && t.kind === 'remove') { results.push({ id: t.id, ok: false, status: W.state.statuses[t.id], error: 'Entfernte Apps lassen sich nur über den Microsoft Store neu installieren.' }); continue; }
    if (t.id.endsWith('.bulk-13')) { results.push({ id: t.id, ok: false, status: W.state.statuses[t.id], error: 'Zugriff verweigert (Test)' }); ctx.log('error', t.name + ': Zugriff verweigert'); continue; }
    entries.push(...journalFor(t, mode));
    const status = mode === 'apply' ? 'applied' : 'default';
    W.state.statuses[t.id] = status;
    addNeeds(t);
    for (const a of t.actions || []) ctx.log('info', describe(a, mode));
    ctx.log('ok', (mode === 'apply' ? 'Angewendet: ' : 'Zurückgesetzt: ') + t.name);
    results.push({ id: t.id, ok: true, status, error: null });
  }
  const backupId = saveBackup(mode, p.label || (mode === 'apply' ? 'Tweaks angewendet' : 'Tweaks zurückgesetzt'), entries);
  dropForeign(results.filter(r => r.ok).map(r => 'tweak:' + r.id)); // like core/Engine.ps1 Invoke-VxApplyJob
  return { results, backupId, needs: W.state.needs };
}
function describe(a, mode) {
  const v = mode === 'apply';
  switch (a.type) {
    case 'reg': return 'Registry ' + a.path + '\\' + a.name + ' = ' + JSON.stringify(v ? a.value : a.default);
    case 'service': return 'Dienst ' + a.name + ' -> ' + (v ? a.start : a.default);
    case 'task': return 'Aufgabe ' + a.path + ' -> ' + ((v ? a.enabled : a.default) ? 'an' : 'aus');
    case 'bcd': return 'bcdedit ' + a.name + ' -> ' + (v ? a.value : 'Standard');
    default: return 'Aktion ' + a.type + ' (Testmodus)';
  }
}
const AI_NAMES = { claude: 'Claude', 'claude-api': 'Claude', 'claude-code': 'Claude Code', groq: 'Groq' };
function claudeCodeRow() {
  const st = W.claudeCode;
  const base = { id: 'claude-code', name: 'Claude Code', model: W.settings.ai.claudeCode.model, installCommand: 'irm https://claude.ai/install.ps1 | iex', runsAs: null };
  if (st === 'ready') return Object.assign(base, { ready: true, installed: true, loggedIn: true, state: 'ready', version: '2.1.289', account: 'gamer@example.com', subscription: 'max', authMethod: 'claude.ai', message: 'Claude Code 2.1.289 gefunden – angemeldet als gamer@example.com (Max).', steps: [] });
  if (st === 'logged-out') return Object.assign(base, { canLogin: true, ready: false, installed: true, loggedIn: false, state: 'logged-out', version: '2.1.289', message: 'Claude Code ist installiert, aber nicht angemeldet.',
    steps: ['Öffne PowerShell als normaler Benutzer (Startmenü → „PowerShell“, nicht als Administrator).', 'Gib ein: claude auth login – oder starte „claude“ und tippe /login.', 'Melde dich im Browser mit deinem Claude-Konto (Pro oder Max) an.', 'Zurück in VELOX auf „Erneut prüfen“ klicken.'] });
  return Object.assign(base, { canInstall: true, canLogin: false, install: { source: 'https://claude.ai/install.ps1', docs: 'https://code.claude.com/docs/en/setup', target: '%USERPROFILE%\\.local\\bin\\claude.exe', points: ['Das offizielle Installationsprogramm von Anthropic (claude.ai/install.ps1) – derselbe Befehl, den die Anleitung von Anthropic nennt.', 'Es lädt claude.exe von downloads.claude.ai und prüft die SHA-256-Prüfsumme gegen die signierte Liste von Anthropic.', 'Installiert nur für dein Windows-Konto nach %USERPROFILE%\\.local\\bin – ohne Adminrechte, VELOX startet es ohne seine Rechte.', 'Git for Windows ist nicht nötig. Claude Code aktualisiert sich danach selbst; es gelten die Bedingungen von Anthropic.'] } }, { ready: false, installed: false, loggedIn: false, state: 'missing', message: 'Claude Code ist auf diesem PC nicht installiert. Mit deinem Claude-Abo (Pro oder Max) ist es die beste Wahl – ganz ohne API-Key.',
    steps: ['Öffne PowerShell als normaler Benutzer (Startmenü → „PowerShell“, nicht als Administrator).', 'Gib ein: irm https://claude.ai/install.ps1 | iex – und drück Enter.', 'Danach „claude“ eingeben und dich im Browser mit deinem Claude-Konto (Pro oder Max) anmelden.', 'Zurück in VELOX auf „Erneut prüfen“ klicken.'] });
}
async function advise(p, ctx, engine) {
  const name = AI_NAMES[engine];
  const steps = name
    ? ['Systemprofil wird anonymisiert', 'Katalog wird zusammengefasst', 'Anfrage an ' + name + ' wird gesendet', name + ' denkt nach', 'Antwort wird geprüft', 'Plan wird bewertet']
    : ['Hardware-Profil wird ausgewertet', 'Energieplan wird geprüft', 'Grafik-Einstellungen werden geprüft', 'Netzwerk wird geprüft', 'Hintergrund-Dienste werden geprüft', 'Datenschutz wird geprüft', 'Fremd-Tweaks werden gesucht', 'Plan wird erstellt'];
  for (let i = 0; i < steps.length; i++) { ctx.step(steps[i] + ' …', (i + 1) / (steps.length + 1)); ctx.log(i === 6 && W.foreign.size ? 'warn' : 'info', steps[i]); await ctx.tick(name ? 1.5 : 1); }
  const r = advisorResult(p, engine);
  ctx.log('ok', r.findings.length + ' Befunde, ' + r.plan.length + ' Vorschläge.');
  return r;
}

// ---------------------------------------------------------------- http
// game art like core/Server.ps1 (GET /api/game-art/<id>?kind=cover|icon&v=&t=): placeholder art of
// the fixture PC in tests/fixtures/games/pc - only for ids games-detect announced
const ART_PC = path.join(appRoot, 'tests', 'fixtures', 'games', 'pc');
const ART_LC = path.join(ART_PC, 'C', 'Program Files (x86)', 'Steam', 'appcache', 'librarycache');
const MOCK_ART = {
  gta5: { cover: path.join(ART_LC, '271590_header.jpg'), icon: path.join(ART_LC, '271590_icon.jpg') },
  cs2: { cover: path.join(ART_LC, '730', 'header.jpg'), icon: path.join(ART_LC, '730', '8dbc71957312bbd3baea65848b545be9eae2a355.jpg') },
  ironharbor: { cover: path.join(ART_LC, '999002', 'library_600x900.jpg'), shape: 'tall' },
  skycourier: { cover: path.join(ART_PC, 'C', 'XboxGames', 'Sky Courier', 'Content', 'Splash.png'), icon: path.join(ART_PC, 'C', 'XboxGames', 'Sky Courier', 'Content', 'Logo150.png') },
  lanternkeep: { icon: path.join(ART_PC, 'C', 'GOG Games', 'Lantern Keep', 'goggame-1207658924.ico') }
};
function serveGameArt(req, res, p, url) {
  const kind = url.searchParams.get('kind');
  if (kind !== 'cover' && kind !== 'icon') return send(res, 400, { error: 'Unbekannte Bildart.' });
  const id = decodeURIComponent(p.slice('/api/game-art/'.length));
  // >>> SPIELE (step C) >>> the player's own logo replaces the art (game-edit logo)
  const own = kind === 'icon' ? ownLogo(id) : null;
  if (own) { res.writeHead(200, { 'Content-Type': own.type, 'Content-Length': own.buf.length, 'Cache-Control': 'private, max-age=86400', 'X-Content-Type-Options': 'nosniff' }); res.end(req.method === 'HEAD' ? undefined : own.buf); return; }
  // <<< SPIELE <<<
  const artId = artBase(id) || id;   // a variant shows the cover of its base game
  const file = Object.prototype.hasOwnProperty.call(MOCK_ART, artId) ? MOCK_ART[artId][kind] : null;
  if (!file || !fs.existsSync(file)) return send(res, 404, { error: 'Kein Bild für dieses Spiel.' });
  const buf = fs.readFileSync(file);
  const type = { '.jpg': 'image/jpeg', '.png': 'image/png', '.ico': 'image/x-icon' }[path.extname(file).toLowerCase()] || 'application/octet-stream';
  res.writeHead(200, { 'Content-Type': type, 'Content-Length': buf.length, 'Cache-Control': 'private, max-age=86400', 'X-Content-Type-Options': 'nosniff' });
  res.end(req.method === 'HEAD' ? undefined : buf);
}

const MIME = { '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8', '.json': 'application/json; charset=utf-8', '.svg': 'image/svg+xml', '.png': 'image/png', '.ico': 'image/x-icon', '.woff2': 'font/woff2', '.webm': 'video/webm', '.txt': 'text/plain; charset=utf-8' };
let port = 0;

function send(res, code, obj) {
  const body = Buffer.from(JSON.stringify(obj), 'utf8');
  res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8', 'Content-Length': body.length, 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' });
  res.end(body);
}
function readBody(req) {
  return new Promise((resolve) => {
    let data = '';
    req.on('data', c => { data += c; if (data.length > 1e6) req.destroy(); });
    req.on('end', () => { if (!data) return resolve({}); try { resolve(JSON.parse(data)); } catch { resolve(null); } });
  });
}
function publicJob(job, since) {
  return { id: job.id, type: job.type, status: job.status, progress: job.progress, step: job.step, log: job.log.filter(l => l.i >= since), result: job.result, error: job.error,
    skippable: !!job.skippable, durationMs: job.durationMs === null ? Date.now() - job._start : job.durationMs,
    live: job.live ? JSON.parse(JSON.stringify(job.live)) : null, partial: job.partial || null, gate: job.gate || null };
}
function cancelShutdown() { if (W.shutdownTimer) { clearTimeout(W.shutdownTimer); W.shutdownTimer = null; log('shutdown cancelled'); } }

function serveStatic(req, res, pathname) {
  let rel;
  try { rel = decodeURIComponent(pathname); } catch { res.writeHead(400); return res.end(); }
  if (rel === '/' || rel === '') rel = '/index.html';
  if (rel.includes('\0') || rel.includes('..') || rel.includes('\\')) { res.writeHead(403, { 'Cache-Control': 'no-store' }); return res.end('forbidden'); }
  const file = path.resolve(uiRoot, '.' + rel);
  if (!file.startsWith(uiRoot + path.sep)) { res.writeHead(403); return res.end('forbidden'); }
  fs.readFile(file, (err, buf) => {
    if (err) { res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'no-store' }); return res.end('not found'); }
    res.writeHead(200, { 'Content-Type': MIME[path.extname(file).toLowerCase()] || 'application/octet-stream', 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' });
    res.end(buf);
  });
}

async function handle(req, res) {
  if (W.dead) { req.socket.destroy(); return; }
  const host = req.headers.host || '';
  if (host !== '127.0.0.1:' + port && host !== 'localhost:' + port) { res.writeHead(403); return res.end('bad host'); }
  const origin = req.headers.origin;
  if (origin && origin !== 'http://127.0.0.1:' + port && origin !== 'http://localhost:' + port) { res.writeHead(403); return res.end('bad origin'); }
  if (req.method === 'OPTIONS') { res.writeHead(403); return res.end(); }
  const url = new URL(req.url, 'http://' + host);
  const p = url.pathname;

  if (!p.startsWith('/api/') && !p.startsWith('/__mock/')) {
    if (req.method !== 'GET' && req.method !== 'HEAD') { res.writeHead(405); return res.end(); }
    return serveStatic(req, res, p);
  }

  // game art: an <img> cannot send headers, the token comes as ?t= (GET/HEAD only)
  if (p.startsWith('/api/game-art/') && (req.method === 'GET' || req.method === 'HEAD') && url.searchParams.get('t') === opt.token) return serveGameArt(req, res, p, url);
  const tokenOk = req.headers['x-velox-token'] === opt.token || (p === '/api/shutdown' && req.method === 'POST' && url.searchParams.get('t') === opt.token);
  if (!tokenOk) { W.stats.unauthorized++; return send(res, 401, { error: 'unauthorized' }); }
  if (opt.latency) await sleep(opt.latency);
  if (W.dead) { req.socket.destroy(); return; }

  const body = req.method === 'POST' ? await readBody(req) : {};
  if (body === null) return send(res, 400, { error: 'invalid json' });
  const m = (method, re) => req.method === method && re.test(p);

  if (m('GET', /^\/api\/bootstrap$/)) {
    cancelShutdown(); W.stats.bootstraps++;
    return send(res, 200, {
      app: { name: 'VELOX', version: APP_VERSION },
      mode: { simulate: true, admin: opt.admin, windows: false, os: profile.os.caption + ' ' + profile.os.displayVersion + ' (' + profile.os.build + ')', ps: '7.6.0 (Mock)', userMismatch: false, hosted: !!W.hosted },
      categories: W.categories, tweaks: W.tweaks, presets: W.presets, presetKit: W.presetKit, register: REGISTER, settings: W.settings, state: stateDto(),
      // same as core/Server.ps1: busy is a boolean, activeJob tells which job to attach to
      busy: !!W.running,
      activeJob: W.running ? { id: W.running, type: W.jobs.get(W.running).type } : null
    });
  }
  if (m('GET', /^\/api\/state$/)) return send(res, 200, stateDto());
  if (m('POST', /^\/api\/jobs$/)) {
    const type = body.type;
    if (!JOBS[type]) return send(res, 400, { error: 'Unbekannter Job-Typ: ' + String(type) });
    if (W.running) return send(res, 409, { error: 'busy', jobId: W.running, type: W.jobs.get(W.running).type });
    const job = newJob(type, body.params || {});
    return send(res, 200, { jobId: job.id });
  }
  let mm = p.match(/^\/api\/jobs\/([a-f0-9]+)$/);
  if (mm && req.method === 'GET') {
    const job = W.jobs.get(mm[1]);
    if (!job) return send(res, 404, { error: 'not found' });
    return send(res, 200, publicJob(job, Number(url.searchParams.get('since')) || 0));
  }
  // "Überspringen" like core/Server.ps1 POST /api/jobs/<id>/skip: ok only while a skippable step runs
  mm = p.match(/^\/api\/jobs\/([a-f0-9]+)\/skip$/);
  if (mm && req.method === 'POST') {
    const job = W.jobs.get(mm[1]);
    if (!job) return send(res, 404, { error: 'Job nicht gefunden.' });
    const ok = job.status === 'running' && job.skippable;
    if (ok) { job._skip = true; job.log.push({ i: job.log.length, t: iso(new Date()), level: 'warn', msg: 'Überspringen angefordert ...' }); }
    return send(res, 200, { ok });
  }
  mm = p.match(/^\/api\/jobs\/([a-f0-9]+)\/cancel$/);
  if (mm && req.method === 'POST') {
    const job = W.jobs.get(mm[1]);
    if (!job) return send(res, 404, { error: 'not found' });
    job._cancel = true;
    return send(res, 200, { ok: true });
  }
  if (m('POST', /^\/api\/settings$/)) {
    const s = W.settings;
    if (['violet', 'blue', 'cyan', 'green', 'pink', 'orange'].includes(body.accent)) s.accent = body.accent;
    if (['full', 'reduced'].includes(body.motion)) s.motion = body.motion;
    // ---- Themes & Motion (like core/Common.ps1 Merge-VxLookSettings)
    if (['auto', 'max', 'normal', 'reduced', 'off'].includes(body.motion)) s.motion = body.motion;
    if (body.motion === 'full') s.motion = 'auto';
    { const LEG = { signal: 'zitrus', cyber: 'lagune', toxic: 'zitrus', blutmond: 'koralle', ultraviolett: 'flieder', gold: 'bernstein' };   // VELOX 2 ids are mapped like core/Common.ps1 does
      const t = typeof body.theme === 'string' && Object.prototype.hasOwnProperty.call(LEG, body.theme) ? LEG[body.theme] : body.theme;
      if (['zitrus', 'tag', 'lagune', 'koralle', 'bernstein', 'eis', 'flieder', 'graphit', 'custom'].includes(t)) s.theme = t; }
    if (typeof body.themeColor === 'string' && /^#[0-9a-fA-F]{6}$/.test(body.themeColor)) s.themeColor = body.themeColor.toLowerCase();
    if (typeof body.bgAnim === 'boolean') s.bgAnim = body.bgAnim;
    if (typeof body.confirmRisky === 'boolean') s.confirmRisky = body.confirmRisky;
    if (typeof body.startSound === 'boolean') s.startSound = body.startSound;
    if (typeof body.minimizeToTray === 'boolean') s.minimizeToTray = body.minimizeToTray;
    if (['long', 'short', 'off'].includes(body.introMode)) s.introMode = body.introMode;   // like core/Common.ps1
    // ---- VELOX 4 (like core/Common.ps1 ConvertTo-VxAdvanced): "Erweitert" per area - hub ids, or 'all' / 'none'; no global mode
    { const hubIds = REGISTER.hubs.map(h => h.id);
      if (body.advanced === 'all') s.advanced = hubIds.slice();
      else if (body.advanced === 'none') s.advanced = [];
      else if (Array.isArray(body.advanced)) s.advanced = Array.from(new Set(body.advanced.filter(x => typeof x === 'string' && hubIds.includes(x)))); }
    if (typeof body.introSeen === 'string' && (body.introSeen === '' || /^\d{1,4}\.\d{1,4}\.\d{1,4}$/.test(body.introSeen))) s.introSeen = body.introSeen;
    // ---- Einrichtungs-Assistent (like core/Common.ps1 Merge-VxSetupSettings): at / version are stamped here, never taken from the request
    if (body.setup && typeof body.setup === 'object' && !Array.isArray(body.setup)) {
      const su = s.setup; const bs = body.setup;
      if (typeof bs.goal === 'string' && (bs.goal === '' || ['gaming', 'esport', 'laptop', 'streamer', 'safe'].includes(bs.goal))) su.goal = bs.goal;
      if (typeof bs.skipped === 'boolean') su.skipped = bs.skipped;
      if (typeof bs.done === 'boolean') { if (bs.done && !su.done) { su.at = iso(new Date()); su.version = APP_VERSION; } su.done = bs.done; }
    }
    W.stats.settingsPosts.push(Object.keys(body).sort().join(','));
    if (['first', 'presets', 'off'].includes(body.restorePoints)) s.restorePoints = body.restorePoints;
    else if (typeof body.autoRestorePoint === 'boolean') s.restorePoints = body.autoRestorePoint ? (s.restorePoints === 'off' ? 'first' : s.restorePoints) : 'off';
    s.autoRestorePoint = s.restorePoints !== 'off';
    if (body.claude && ['claude-opus-5-5', 'claude-sonnet-5-5'].includes(body.claude.model)) s.claude.model = body.claude.model;
    if (body.ai && typeof body.ai === 'object') {
      if (['', 'claude-code', 'claude-api', 'groq', 'offline'].includes(body.ai.provider)) s.ai.provider = body.ai.provider;
      if (typeof body.ai.autoAnalyze === 'boolean') s.ai.autoAnalyze = body.ai.autoAnalyze;
      if (body.ai.claudeCode && ['sonnet', 'opus', 'haiku'].includes(body.ai.claudeCode.model)) s.ai.claudeCode.model = body.ai.claudeCode.model;
      if (body.ai.groq && typeof body.ai.groq.model === 'string' && (body.ai.groq.model === '' || /^[A-Za-z0-9][A-Za-z0-9._/:-]{1,100}$/.test(body.ai.groq.model))) s.ai.groq.model = body.ai.groq.model;
    }
    return send(res, 200, { settings: s });
  }
  if (m('POST', /^\/api\/claude\/key$/)) {
    if (typeof body.key !== 'string' || body.key.trim().length < 20) return send(res, 400, { error: 'Der Schlüssel sieht nicht gültig aus.' });
    W.settings.claude.hasKey = true;
    return send(res, 200, { hasKey: true });
  }
  if (m('DELETE', /^\/api\/claude\/key$/)) { W.settings.claude.hasKey = false; return send(res, 200, { hasKey: false }); }
  mm = p.match(/^\/api\/ai\/key\/(claude-api|groq)$/);
  if (mm) {
    const prov = mm[1];
    if (req.method === 'POST') {
      const key = typeof body.key === 'string' ? body.key.trim() : '';
      if (prov === 'groq' && !/^gsk_[A-Za-z0-9]{20,200}$/.test(key)) return send(res, 400, { error: 'Das sieht nicht wie ein Groq-API-Key aus (er beginnt mit „gsk_“).' });
      if (prov === 'claude-api' && key.length < 20) return send(res, 400, { error: 'Das sieht nicht wie ein Anthropic-API-Key aus (er beginnt mit „sk-ant-“).' });
      if (prov === 'groq') W.settings.ai.groq.hasKey = true; else W.settings.claude.hasKey = true;
      return send(res, 200, { provider: prov, hasKey: true, settings: W.settings });
    }
    if (req.method === 'DELETE') {
      if (prov === 'groq') W.settings.ai.groq.hasKey = false; else W.settings.claude.hasKey = false;
      return send(res, 200, { provider: prov, hasKey: false, settings: W.settings });
    }
    return send(res, 405, { error: 'Methode nicht erlaubt.' });
  }
  if (m('GET', /^\/api\/backups$/)) {
    return send(res, 200, { backups: W.backups.map(b => ({ id: b.id, label: b.label, kind: b.kind, created: b.created, count: b.entries.length, tweakCount: new Set(b.entries.map(e => e.tweakId).filter(x => /^[a-z0-9]+(\.[a-z0-9-]+)+$/.test(String(x)))).size, simulate: b.simulate, restorable: b.kind !== 'restore' && b.entries.some(e => e.op !== 'appx') })) });
  }
  mm = p.match(/^\/api\/backups\/([A-Za-z0-9-]+)$/);
  if (mm && req.method === 'GET') {
    const b = W.backups.find(x => x.id === mm[1]);
    if (!b) return send(res, 404, { error: 'not found' });
    return send(res, 200, Object.assign({}, b, { entries: b.entries.map(e => { const c = Object.assign({}, e); delete c.foreign; delete c.detweakKey; return c; }) }));
  }
  if (m('POST', /^\/api\/open$/)) {
    const t = String(body.target || '');
    const allowed = t === 'backups' || /^ms-settings:[a-z-]+$/.test(t);
    if (!allowed) return send(res, 400, { error: 'Ziel nicht erlaubt.' });
    log('open', t);
    return send(res, 200, { ok: true });
  }
  // window sessions like core/Server.ps1: ?s=<id> on heartbeat and shutdown beacon
  const sess = /^[A-Za-z0-9_-]{4,64}$/.test(url.searchParams.get('s') || '') ? url.searchParams.get('s') : '';
  if (m('POST', /^\/api\/heartbeat$/)) {
    W.stats.heartbeats++;
    const now = Date.now();
    // the closing window's heartbeat that was already in flight does not cancel its own shutdown
    const stray = sess && W.shutdownTimer && W.shutdownSession === sess && now - W.shutdownAt < 1000;
    if (!stray) { if (sess) W.sessions.set(sess, now); cancelShutdown(); }
    return send(res, 200, { ok: true, busy: !!W.running });
  }
  if (m('POST', /^\/api\/shutdown$/)) {
    W.stats.shutdowns++;
    if (sess) {
      W.sessions.delete(sess);
      const other = [...W.sessions.values()].some(t => Date.now() - t <= 4000);
      if (other) { log('shutdown: another window is still open'); return send(res, 200, { ok: true, closing: false }); }
    }
    cancelShutdown();
    W.shutdownSession = sess; W.shutdownAt = Date.now();
    W.shutdownTimer = setTimeout(() => {
      W.shutdownTimer = null;
      if (opt.exitOnShutdown) { log('shutdown: exiting'); process.exit(0); }
      log('shutdown timer elapsed (mock keeps running; use --exit-on-shutdown to exit)');
    }, 4000);
    return send(res, 200, { ok: true, closing: true });
  }
  if (m('GET', /^\/__mock\/stats$/)) return send(res, 200, Object.assign({}, W.stats, { shutdownPending: !!W.shutdownTimer }));
  if (m('POST', /^\/__mock\/kill$/)) { send(res, 200, { ok: true }); setTimeout(() => { W.dead = true; }, 20); return; }
  if (m('POST', /^\/__mock\/reset$/)) { W = buildWorld(); resetGames(); resetLab(); resetDoctor(); resetBiosAuto(); resetTuner(); wave2.reset(); maint.reset(); net.reset(); hintsMock.reset(); roadmapMock.reset(); return send(res, 200, { ok: true }); }
  // ---- Gaming Lab routes
  if (m('GET', /^\/api\/plan\/runs$/)) return send(res, 200, { runs: W.planRuns });
  if (m('GET', /^\/api\/plan\/sources$/)) return send(res, 200, { sources: Object.entries(PLAN_SOURCES).map(([id, x]) => ({ id, name: x.name, purpose: x.purpose, risky: x.risky })), kinds: ['tweak', 'action'], reserved: ['netcfg', 'gamecfg', 'gameboost', 'startup', 'maintask'] });
  if (p.startsWith('/api/lab/') && labRoute(req, p, url, body, send, res)) return;
  // ---- BIOS-Automatik routes (step D): /api/bios/pending, /api/bios/capabilities
  if (p.startsWith('/api/bios/') && biosAutoRoute(req, p, send, res)) return;
  // ---- PC-Doktor routes
  if (p.startsWith('/api/doctor/') && doctorRoute(req, p, url, body, send, res)) return;
  // ---- KI-Spiel-Tuner routes
  if (p.startsWith('/api/tuner/') && tunerRoute(req, p, url, body, send, res)) return;
  // ---- VELOX 2.1 routes: /api/setup/info, /api/score, /api/timeline, /api/profile/current
  if ((p.startsWith('/api/setup/') || p === '/api/score' || p === '/api/timeline' || p.startsWith('/api/profile/')) && wave2.route(req, p, url, body, send, res)) return;
  if (p.startsWith('/api/net/') && net.route(req, p, url, body, send, res)) return;
  if (p.startsWith('/api/maintenance') && maint.route(req, p, url, body, send, res)) return;
  if (p.startsWith('/api/hints') && hintsMock.route(req, p, url, body, send, res)) return;
  if (p === '/api/roadmap' && roadmapMock.route(req, p, url, body, send, res)) return;
  if (m('POST', /^\/__mock\/roadmap$/)) return send(res, 200, roadmapMock.control(body));
  if (m('POST', /^\/__mock\/hints$/)) return send(res, 200, hintsMock.control(body));
  if (m('POST', /^\/__mock\/tuner$/)) return send(res, 200, tunerControl(body));
  // >>> SPIELE (step C) >>>
  if (p.startsWith('/api/games/') && gamesMock.route(req, p, url, body, send, res)) return;
  if (m('POST', /^\/__mock\/games$/)) return send(res, 200, gamesMock.control(body));
  // <<< SPIELE <<<
  if (m('POST', /^\/__mock\/doctor$/)) return send(res, 200, { fixture: doctorFixture(body.fixture, body) });
  if (m('POST', /^\/__mock\/ai$/)) {
    if (['ready', 'logged-out', 'missing'].includes(body.claudeCode)) W.claudeCode = body.claudeCode;
    if ('failNext' in body) W.aiFailNext = body.failNext || null;
    if (body.reset) { W.settings.claude.hasKey = false; W.settings.ai = { provider: '', autoAnalyze: true, claudeCode: { model: 'sonnet' }, groq: { hasKey: false, model: '' } }; W.claudeCode = opt.claudeCode; W.aiFailNext = null; aigate.reset(); }
    return send(res, 200, { claudeCode: W.claudeCode, settings: W.settings });
  }
  if (m('POST', /^\/__mock\/bios$/)) { if (body.fixture && biosSample()[body.fixture]) W.biosFixture = body.fixture; return send(res, 200, { fixture: W.biosFixture }); }
  if (m('POST', /^\/__mock\/aigate$/)) return send(res, 200, aigate.control(body));   // VELOX 4.1: { answer, fail, reset }
  if (m('GET', /^\/api\/ai\/analysis$/)) return send(res, 200, aigate.route());
  if (m('POST', /^\/__mock\/biosauto$/)) return send(res, 200, setBiosAuto(body)); // step D: { scenario, update, reboot, reset }
  if (m('GET', /^\/__mock\/biosauto$/)) return send(res, 200, setBiosAuto({}));
  if (m('POST', /^\/__mock\/mode$/)) { W.hosted = !!body.hosted; return send(res, 200, { hosted: W.hosted }); }
  if (m('POST', /^\/__mock\/state$/)) { if (body.needs) Object.assign(W.state.needs, body.needs); return send(res, 200, W.state); }
  return send(res, 404, { error: 'not found' });
}

W = buildWorld();
const server = http.createServer((req, res) => { handle(req, res).catch(e => { log('error', e); try { send(res, 500, { error: String(e.message || e) }); } catch { /* ignore */ } }); });
server.listen(opt.port, '127.0.0.1', () => {
  port = server.address().port;
  process.stdout.write('VELOX_READY http://127.0.0.1:' + port + '/?t=' + opt.token + '\n');
});
for (const sig of ['SIGINT', 'SIGTERM']) process.on(sig, () => process.exit(0));
