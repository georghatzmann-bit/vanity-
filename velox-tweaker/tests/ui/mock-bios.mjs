// BIOS-Automatik for the UI mock backend (tests/ui/mock-server.mjs): the bios-settings*, bios-recheck and bios-update-* jobs and the
// /api/bios/pending + /api/bios/capabilities routes. The data is the backend's own output for its fake PCs (tests/ui/biosauto-sample.json,
// kept in step with core/BiosVendor*.ps1 / core/BiosUpdate*.ps1 by the 'biosauto' backend test); the --real run uses the real backend
// with VELOX_BIOSAUTO_FIXTURE. A BIOS password is checked here only to play the flow ("omen-test-pw") and is never kept.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
let SAMPLE = null;
const sample = () => { if (!SAMPLE) SAMPLE = JSON.parse(fs.readFileSync(path.join(here, 'biosauto-sample.json'), 'utf8')); return SAMPLE; };
// VELOX 4.1: ASUS / MSI / Gigabyte / ASRock (stick flow + BIOS plan) - the backend's own output, tests/ui/biosflash-sample.json ('biosflash' backend test)
let FLASH = null;
const flash = () => { if (!FLASH) FLASH = Object.assign(JSON.parse(fs.readFileSync(path.join(here, 'biosflash-sample.json'), 'utf8')), { gigabyteOc: oneclick().gigabyteOc }); return FLASH; };
// VELOX 4.2: "Alles vorbereiten" - the backend's own output for the Gigabyte B650 board (download folder, stick, picks of Claude Code) and the Dell Alienware one-pass flow
let OC = null;
const oneclick = () => { if (!OC) OC = JSON.parse(fs.readFileSync(path.join(here, 'biosoneclick-sample.json'), 'utf8')); return OC; };
const FLASH_KEY = { asus: 'asus', msi: 'msi', 'msi-blocked': 'msiBlocked', 'gigabyte-oc': 'gigabyteOc' };   // mock scenario -> key of biosflash-sample.json
const flashOf = (name) => (FLASH_KEY[name] ? flash()[FLASH_KEY[name]] : null);
const hasScenario = (name) => !!sample()[name] || !!flashOf(name);
// The sample was written through a serializer that unwraps one-element lists (PowerShell); the real backend sends arrays. Put them back.
const LISTS = new Set(['goals', 'results', 'items', 'checks', 'blockers', 'plain', 'lines', 'docs', 'attributes', 'lastResults', 'stability', 'drives', 'tools', 'ways', 'downloads', 'groups', 'keys', 'warnings', 'watching', 'releases', 'neededBy']);
function lists(o, parent) {
  if (Array.isArray(o)) return o.map(x => lists(x, parent));
  if (o && typeof o === 'object') {
    const r = {};
    for (const k of Object.keys(o)) {
      const v = o[k];
      // texts.items[].steps is a map per vendor (an object on purpose); guided.steps is a list
      const isList = (LISTS.has(k) || (k === 'steps' && (parent === 'guided' || (typeof v === 'string' && (parent === 'flashback' || parent === 'items'))))) && v !== null && v !== undefined && !Array.isArray(v) && (typeof v === 'object' || typeof v === 'string') && !(k === 'stability' && typeof v === 'object' && 'title' in v);
      r[k] = isList ? [lists(v, k)] : lists(v, k);
    }
    return r;
  }
  return o;
}
const clone = (o) => lists(JSON.parse(JSON.stringify(o)));
const pad = (n) => String(n).padStart(2, '0');
const isoNow = () => { const d = new Date(); return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + 'T' + pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds()); };

// scenario: which fake PC the settings part reports (asus = read-only, the default); update: which fake PC the update part reports
const B = { scenario: 'asus', update: 'asus', pending: [], rebooted: false, applied: null, updPending: false, updDone: false, calls: [], watch: [], stick: null, stickDone: false, dropped: false, polls: 0, refuse: false, fetched: null };
export function resetBiosAuto() { Object.assign(B, { scenario: 'asus', update: 'asus', pending: [], rebooted: false, applied: null, updPending: false, updDone: false, calls: [], watch: [], stick: null, stickDone: false, dropped: false, polls: 0, refuse: false, fetched: null }); }
export function setBiosAuto(body) {
  if (body.reset) resetBiosAuto();
  if (body.scenario && hasScenario(body.scenario)) B.scenario = body.scenario;
  if (body.update && (sample().update[body.update] || flashOf(body.update))) B.update = body.update;
  if (body.reboot) B.rebooted = true;
  if ('drop' in body) B.dropped = !!body.drop;   // VELOX 4.2: the user put the BIOS file into the download folder
  if ('refuse' in body) B.refuse = !!body.refuse;   // VELOX 4.2.3: the vendor says no to VELOX's own download (-> the hand-off)
  return { scenario: B.scenario, update: B.update, calls: B.calls.slice(), polls: B.polls, dropped: B.dropped, refuse: B.refuse };
}
const S = () => sample()[B.scenario] || flashOf(B.scenario);
/** The board scenarios (VELOX 4.1) have their own sample; 'asus' also keeps the settings/update parts of the BIOS-Automatik sample. */
const F = () => flashOf(B.update) || flash().asus;
const FP = () => flashOf(B.scenario) || flash().asus;
const updateSample = () => sample().update[B.update] || flashOf(B.update);
/** bios-scan of a BIOS-Automatik fake PC (null = the old fixtures decide). */
export function biosAutoScan() {
  if (B.scenario === 'asus') return null;
  const s = S();
  return clone(B.rebooted && s.scanAfter ? s.scanAfter : s.scan);
}

function pendingSummary() {
  const items = B.pending.map(p => ({ id: 'setting-' + p.goal, kind: 'setting', goal: p.goal, title: p.title, from: p.before, to: p.after, appliedAt: isoNow(), rebooted: B.rebooted }));
  let update = null;
  if (B.updPending) update = { kind: 'update', method: 'dell-dup', title: 'Dell Precision 3680 Tower', fromVersion: '1.21.0', expectedVersion: '1.26.1', startedAt: isoNow(), rebooted: B.rebooted };
  if (B.stick) update = { kind: 'update', method: 'usb-stick', title: B.stick.title, fromVersion: B.stick.from, expectedVersion: B.stick.to, startedAt: isoNow(), rebooted: B.rebooted };
  for (const w of B.watch) items.push({ id: 'setting-' + w.goal, kind: 'setting', goal: w.goal, title: w.title, from: 'fehlt', to: 'im BIOS einstellen', appliedAt: isoNow(), rebooted: B.rebooted });
  return { count: items.length + (update ? 1 : 0), items, update, needsRecheck: B.rebooted && (items.length > 0 || !!update), lastResults: [] };
}

/**
 * What the KI-Analyse (tests/ui/mock-aigate.mjs, core/AiAnalyze.ps1) may use of the fake PC: the goals the vendor interface can set itself
 * (Dell / HP / Lenovo scenarios), the goals that stay with the BIOS-Plan (menu paths), and the update way - the same sources as the BIOS page.
 */
export function biosAnalysisFacts() {
  const s = sample()[B.scenario];
  const wmi = []; const menu = [];
  let vendor = 'asus'; let vendorName = 'ASUS'; let passwordSet = null;
  const pl = s && s.settings && s.settings.plan && s.settings.plan.writable ? (B.rebooted && s.settingsAfter ? s.settingsAfter : s.settings).plan : null;
  const ARR = (x) => Array.isArray(x) ? x : (x === null || x === undefined ? [] : [x]);
  if (pl) {
    vendor = pl.vendor; vendorName = pl.vendorName; passwordSet = pl.passwordSet;
    for (const g of ARR(pl.goals)) if (g.canApply) wmi.push({ goal: g.item || g.id, title: g.title, risk: g.risk, why: String(g.why || '').split(/(?<=[.!?])\s/)[0] });
  } else {
    const fp = FP().plan && FP().plan.plan;
    if (fp) { vendor = fp.vendor; vendorName = fp.vendorName; }
    for (const g of ARR(fp && fp.groups)) for (const i of ARR(g.items)) if (i.kind === 'setting' && (i.status === 'todo' || i.status === 'unknown')) menu.push({ goal: i.id, title: i.title, risk: i.risk, why: i.why });
  }
  let update = null;
  const u = (sample().update[B.update] && sample().update[B.update].check) || (flashOf(B.update) && flashOf(B.update).check);
  if (u && u.status === 'update-available') {
    const k = u.method && u.method.kind;
    update = { way: u.flash && u.flash.enabled ? 'usb-stick' : (['dell-dup', 'lenovo-package', 'hp-hpia', 'windows-update'].includes(k) && u.canStart !== undefined ? 'vendor-update' : 'none'), latest: u.latest && u.latest.version, current: u.current && u.current.version };
    if (update.way === 'none') update = null;
  }
  const oc = oneclick();
  const sampleAnalysis = B.scenario === 'gigabyte-oc' ? oc.gigabyteOc.analysis : (B.scenario === 'dell' ? oc.dellOc.analysis : null);
  const sampleOneClick = B.scenario === 'gigabyte-oc' ? oc.gigabyteOc.oneclick : (B.scenario === 'dell' ? oc.dellOc.oneclick : null);
  return { vendor, vendorName, model: pl ? pl.vendorName : vendorName, version: '1.14.0', wmi, menu, passwordSet, update, applied: B.applied, sampleAnalysis, sampleOneClick };
}

export const biosAutoJobs = {
  async 'bios-settings'(p, ctx) {
    ctx.step('Frage die Herstellerschnittstelle …', 0.4); await ctx.tick(0.4);
    const s = S();
    return clone({ plan: (B.rebooted && s.settingsAfter ? s.settingsAfter : s.settings).plan, pending: pendingSummary(), scanned: isoNow() });
  },
  async 'bios-settings-apply'(p, ctx) {
    B.calls.push({ type: 'apply', goals: p.goals, password: !!p.password, confirm: !!p.confirm, suspendBitLocker: p.suspendBitLocker });
    if (!p.confirm) throw new Error('Bitte bestätige die Änderung ausdrücklich.');
    const s = S();
    ctx.step('Setze die Einstellungen …', 0.5); await ctx.tick(0.6);
    if (s.settings.plan.passwordSet === true) {
      if (!p.password) return clone(s.applyNeedsPassword);
      if (p.password !== 'omen-test-pw') return { ok: false, results: (p.goals || []).map(g => ({ goal: g, title: g, ok: false, message: 'Zugriff verweigert – das BIOS-Passwort fehlt oder ist falsch.' })), rebootNeeded: false, bitlockerPaused: false, nextStep: 'Nichts wurde geändert.' };
    }
    const r = clone(s.apply);
    r.results = r.results.filter(x => (p.goals || []).includes(x.goal));
    if (!r.results.length) throw new Error('Es wurde nichts ausgewählt.');
    B.pending = B.pending.filter(x => !r.results.some(y => y.goal === x.goal)).concat(r.results.filter(x => x.ok).map(x => ({ goal: x.goal, title: x.title, before: x.before, after: x.after })));
    B.applied = r.backupId || '20260101-000000-bios';
    r.backupId = B.applied;
    r.bitlockerPaused = !!p.suspendBitLocker && r.results.some(x => /secure|tpm/i.test(x.goal));
    return r;
  },
  async 'bios-settings-revert'(p, ctx) {
    B.calls.push({ type: 'revert', backupId: p.backupId, password: !!p.password });
    ctx.step('Setze die alten Werte zurück …', 0.5); await ctx.tick(0.5);
    const s = S();
    B.pending = []; B.applied = null;
    return clone(s.revert || { ok: true, results: [], rebootNeeded: true });
  },
  async 'bios-recheck'(p, ctx) {
    ctx.step('Lese das BIOS neu …', 0.4); await ctx.tick(0.5);
    if (p.simulateReboot) B.rebooted = true;
    if (!B.pending.length && !B.updPending && !B.stick && !B.watch.length) return { checked: false, message: 'Es wartet nichts auf einen Neustart.', items: [], update: null, summary: { done: 0, waiting: 0, failed: 0 } };
    const s = S();
    const out = { checked: true, items: [], update: null, summary: { done: 0, waiting: 0, failed: 0 }, rebooted: B.rebooted, checkedAt: isoNow() };
    // VELOX 4.1: the BIOS plan (watched goals) and the prepared stick (flashed in the BIOS by the user)
    if (B.watch.length) {
      const wsrc = (flashOf(B.scenario) && flashOf(B.scenario).watch) || flash().asus.watch;
      const w = clone(B.rebooted ? wsrc.recheckDone : wsrc.recheckWaiting);
      out.items = w.items.filter(i => B.watch.some(x => x.goal === i.goal));
      for (const i of out.items) out.summary[i.state === 'done' ? 'done' : i.state === 'failed' ? 'failed' : 'waiting']++;
      if (B.rebooted) B.watch = [];
    }
    if (B.stick) {
      const a = flash().asus;
      out.update = clone(B.rebooted ? a.recheckDone.update : a.recheckWaiting.update);
      out.summary[out.update.state === 'verified' ? 'done' : out.update.state === 'waiting' ? 'waiting' : 'failed']++;
      if (B.rebooted) { B.stick = null; B.stickDone = true; }
    }
    if (!B.pending.length && !B.updPending) return out;
    if (B.pending.length) {
      const src = clone(B.rebooted ? s.recheckDone : s.recheckWaiting);
      out.items = src.items.filter(i => B.pending.some(x => x.goal === i.goal));
      for (const i of out.items) out.summary[i.state === 'done' ? 'done' : i.state === 'failed' ? 'failed' : 'waiting']++;
      if (B.rebooted) B.pending = [];
    }
    if (B.updPending) {
      const u = sample().update.dell;
      out.update = clone(B.rebooted ? u.recheckDone.update : u.recheckWaiting.update);
      out.summary[out.update.state === 'verified' ? 'done' : out.update.state === 'waiting' ? 'waiting' : 'failed']++;
      if (B.rebooted) { B.updPending = false; B.updDone = true; }
    }
    if (B.rebooted && !B.pending.length && !B.updPending) B.rebootedDone = true;
    return out;
  },
  async 'bios-update-check'(p, ctx) {
    ctx.step('Frage die offizielle Quelle …', 0.3); await ctx.tick(0.6);
    const u = updateSample();
    if (B.stickDone && flash().asus.checkAfter && B.update === 'asus') return clone(flash().asus.checkAfter);
    return clone(B.updDone && u.checkAfter ? u.checkAfter : u.check);
  },
  async 'bios-update-apply'(p, ctx) {
    B.calls.push({ type: 'update', confirm: !!p.confirm, acknowledged: !!p.acknowledged, token: p.token, password: !!p.password });
    if (!p.confirm || !p.acknowledged) throw new Error('Bitte bestätige das BIOS-Update ausdrücklich und bestätige, dass du die Warnung gelesen hast.');
    const u = sample().update[B.update];
    if (!u.check.token || p.token !== u.check.token) throw new Error('Die Bestätigung gehört nicht zu diesem Angebot. Prüfe noch einmal auf ein BIOS-Update.');
    ctx.step('Prüfe noch einmal alles …', 0.2); await ctx.tick(0.4);
    if (!u.check.canStart) return { ok: false, started: false, blocked: true, checks: u.check.checks, blockers: u.check.blockers, message: 'Das BIOS-Update wurde nicht gestartet, weil eine Sicherheitsprüfung nicht bestanden ist.' };
    ctx.step('Bereite das BIOS-Update vor …', 0.7); await ctx.tick(0.8);
    const r = clone((u.apply || sample().update.dell.apply));
    B.updPending = true; B.updDone = false;
    return r;
  }
};

// ---- VELOX 4.1: ASUS / MSI / Gigabyte / ASRock - the stick flow, the programs of the vendors, the BIOS plan
Object.assign(biosAutoJobs, {
  async 'bios-plan'(p, ctx) {
    ctx.step('Baue deine Liste …', 0.5); await ctx.tick(0.4);
    const r = clone(FP().plan);
    r.pending = pendingSummary();
    return r;
  },
  async 'bios-usb-list'(p, ctx) {
    ctx.step('Suche USB-Sticks …', 0.5); await ctx.tick(0.3);
    return clone((flashOf(B.update) && flashOf(B.update).usbList) || flash().asus.usbList);
  },
  async 'bios-tool-open'(p, ctx) {
    B.calls.push({ type: 'tool', tool: p.tool });
    const t = clone(flash().asus.toolOpen);
    if (p.tool !== 'armoury-crate') throw new Error('Dieses Programm gehört nicht zu deinem Mainboard.');
    return t;
  },
  async 'bios-usb-prepare'(p, ctx) {
    B.calls.push({ type: 'stick', confirm: !!p.confirm, acknowledged: !!p.acknowledged, drive: p.drive, serial: p.serial, source: p.source, target: p.target, token: p.token, downloadPath: p.downloadPath });
    if (!p.confirm || !p.acknowledged) throw new Error('Bitte bestätige ausdrücklich, dass der Stick gelöscht werden darf.');
    const f = F();
    const check = f.check;
    if (p.source === 'official' && (!check.token || p.token !== check.token)) throw new Error('Die Bestätigung gehört nicht zu diesem Angebot. Prüfe noch einmal auf ein BIOS-Update.');
    const drive = (check.flash.drives || []).find(d => d.letter === p.drive);
    if (!drive || !drive.eligible) throw new Error('Dieses Laufwerk ist kein USB-Stick, den VELOX benutzen darf (oder es ist nicht mehr da). Es wurde nichts gelöscht.');
    if (!p.serial || p.serial !== drive.serial) throw new Error('Der Stick hat sich seit deiner Auswahl geändert. Wähle ihn noch einmal aus – es wurde nichts gelöscht.');
    ctx.step('Lade und prüfe die BIOS-Datei …', 0.3); await ctx.tick(0.4);
    ctx.step('Formatiere den Stick …', 0.7); await ctx.tick(0.4);
    const r = clone(p.target === 'flashback' && flash().asus.prepareFlashback && B.update === 'asus' ? flash().asus.prepareFlashback : f.prepare);
    B.stick = { title: (check.identity || {}).vendorName + ' ' + (check.identity || {}).model, from: (check.current || {}).version, to: (check.latest || {}).version || r.expectedVersion };
    B.stickDone = false;
    return r;
  }
});

// ---- VELOX 4.2: the download folder (the user puts the BIOS file there - POST /__mock/biosauto { drop: true })
Object.assign(biosAutoJobs, {
  async 'bios-download-poll'(p, ctx) {
    B.polls++;
    await ctx.tick(0.1);
    if (B.fetched) { const c = fileCand(B.fetched, 'velox'); return { ok: true, found: true, candidates: [c], best: c, polledAt: isoNow() }; }   // VELOX fetched it itself
    const pl = flashOf(B.update) && flashOf(B.update).poll;
    if (!pl) {
      // the vendor said no to VELOX's own download: after the user's one click on Download the file is in the Download folder
      const ff = F().check.flash && F().check.flash.file;
      if (B.refuse && B.dropped && ff) { const c = fileCand({ name: ff.name, version: ff.version, path: 'C:\\Users\\Gamer\\Downloads\\' + ff.name, hashChecked: false }, 'downloads'); return { ok: true, found: true, candidates: [c], best: c, polledAt: isoNow() }; }
      return { ok: true, found: false, candidates: [], best: null };
    }
    return clone(B.dropped ? pl.found : pl.empty);
  },
  // ---- VELOX 4.2.3: VELOX's own honest download first; a "no" of the vendor -> the hand-off (the exact BIOS page, one click on Download)
  async 'bios-file-fetch'(p, ctx) {
    B.calls.push({ type: 'fetch', token: p.token });
    const f = F();
    if (!f.check.token || p.token !== f.check.token) throw new Error('Die Bestätigung gehört nicht zu diesem Angebot. Prüfe noch einmal auf ein BIOS-Update.');
    ctx.step('Lade die BIOS-Datei vom Hersteller …', 0.4); await ctx.tick(0.4);
    const a = flash().asus;
    const fl = f.check.flash || {};
    const handoff = B.update === 'asus' ? clone(a.fetchRefused.handoff) : { url: fl.supportUrl, vendorName: fl.vendorName, text: 'Klick auf der ' + fl.vendorName + '-Seite einmal auf Download – den Rest macht VELOX.' };
    if (B.refuse) return Object.assign(clone(a.fetchRefused), { handoff });
    const r = B.update === 'asus' ? clone(a.fetch) : { ok: true, name: fl.file.name, version: fl.file.version, path: 'C:\\ProgramData\\VELOX\\bios-files\\' + fl.file.name, hashChecked: !!fl.file.hasChecksum, reused: false, handoff };
    B.fetched = r;
    return r;
  }
});
const fileCand = (x, origin) => ({ name: x.name, path: x.path, version: x.version, fits: true, newer: true, reason: '', sizeText: '8 MB', modified: isoNow(), origin, hashChecked: !!x.hashChecked });

export function biosAutoRoute(req, p, send, res) {
  if (p === '/api/bios/pending' && req.method === 'GET') { send(res, 200, pendingSummary()); return true; }
  if (p === '/api/bios/capabilities' && req.method === 'GET') { send(res, 200, clone(S().caps)); return true; }
  return false;
}

/** VELOX 4.1: the base 'bios-reboot' of mock-server.mjs also remembers the goals of the BIOS plan ({ watch }) for the re-check. */
const arr0 = (x) => Array.isArray(x) ? x : (x === null || x === undefined ? [] : [x]);
export function wrapBiosFlashJobs(JOBS, MUTATING) {
  MUTATING.add('bios-usb-prepare');
  const orig = JOBS['bios-reboot'];
  JOBS['bios-reboot'] = async (p, ctx) => {
    const r = await orig(p, ctx);
    const goals = Array.isArray(p.watch) ? p.watch : [];
    const known = new Map();
    const wsrc = (flashOf(B.scenario) && flashOf(B.scenario).watch) || flash().asus.watch;
    for (const g of arr0(wsrc.recheckDone.items)) known.set(g.goal, g.title);
    const kept = goals.filter(g => known.has(g));
    for (const g of kept) if (!B.watch.some(x => x.goal === g)) B.watch.push({ goal: g, title: known.get(g) });
    B.calls.push({ type: 'reboot', watch: goals });
    return Object.assign({}, r, { watching: kept });
  };
}
