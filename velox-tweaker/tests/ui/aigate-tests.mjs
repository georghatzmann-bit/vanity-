// UI end-to-end tests of VELOX 4.1 (H5): Claude-Code-Freischaltung + KI-Analyse (core/AiGate.ps1, core/AiAnalyze.ps1, ui/js/pages/analysis.js).
//   - without Claude Code the automatic / individual features show the calm card "Mit Claude Code freischalten" instead of the button (KI-Vorschlag, BIOS-Check,
//     games), the free ways stay (BIOS-Plan with "Neustart ins BIOS", packages, "Dein Plan"), and the backend refuses a locked job with gate = { needsClaudeCode, state };
//   - the install / login flow of the card opens the feature right away (--mock plays it; --real runs the Testmodus simulation of cc-install / cc-login);
//   - with Claude Code: KI-Analyse -> ONE preview with the reason of every step -> ONE confirmation -> report with "Alles rückgängig"; invented ids, goals and ways are
//     dropped and said so; on the BIOS-Check the analysis runs by itself and one click applies it;
//   - Einstellungen › KI says "Claude Code: angemeldet als ..." and has the switch for the automatic analysis.
// Registered from run-ui-tests.mjs (registerAiGate). --mock uses tests/ui/mock-aigate.mjs; --real has the fake Claude Code CLI (logged in) or, for the locked
// state, a server without any CLI on the PATH (the Testmodus simulation: cc-install, cc-login).
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));

export function registerAiGate(H) {
  const { test, assert, openApp, goPage, toastText, shot, overflow, api, startServer, stopServer, MODE } = H;
  const MOCK = MODE === 'mock';
  const fakeCliDir = path.join(here, '..', 'fixtures', 'claude-cli');
  // a PATH without ANY claude (neither the fake nor a real Claude Code of the machine the test runs on): the Testmodus simulation decides then
  const hasClaude = (dir) => ['claude', 'claude.exe', 'claude.cmd'].some(n => { try { return fs.existsSync(path.join(dir, n)); } catch { return false; } });
  const noCliPath = (process.env.PATH || '').split(path.delimiter).filter(p => p && !hasClaude(p)).join(path.delimiter);

  /** A fresh --real server behaves like the runner's own: no intro, no first-run wizard, no roadmap card, advanced areas open. */
  async function fresh(s) {
    await api(s, 'POST', '/api/settings', { introMode: 'off' });
    await api(s, 'POST', '/api/settings', { setup: { done: true } });
    await api(s, 'POST', '/api/settings', { advanced: 'all' });
    await api(s, 'POST', '/api/roadmap', { action: 'hide' });
    if (!MOCK) await runJobRaw({ server: s }, 'scan', {});   // the first scan of a fresh server runs for a while: pages that wait for it (BIOS-Check) start warm
    return s;
  }
  /** fn(tt) with Claude Code in `state` ('missing' | 'logged-out'): the mock switches, --real starts a server without any CLI (the Testmodus simulation). */
  async function locked(t, state, fn, { env = {} } = {}) {
    if (MOCK) {
      await api(t.server, 'POST', '/__mock/ai', { reset: true });
      await api(t.server, 'POST', '/__mock/ai', { claudeCode: state });
      await api(t.server, 'POST', '/__mock/aigate', { reset: true });
      try { return await fn(t); } finally { await api(t.server, 'POST', '/__mock/ai', { reset: true }); await api(t.server, 'POST', '/__mock/ai', { claudeCode: 'ready' }); await api(t.server, 'POST', '/__mock/aigate', { reset: true }); }
    }
    const s = await fresh(await startServer([], { env: Object.assign({ PATH: noCliPath, VELOX_CLAUDE_CLI: '' }, env) }));
    try { return await fn(Object.assign(Object.create(t), { server: s })); } finally { stopServer(s); }
  }
  /** fn(tt) with Claude Code logged in (the mock default / the fake CLI) on a fake PC: dell = vendor interface, asus = BIOS-Plan only. */
  async function ready(t, pc, fn, { answer = null } = {}) {
    // the answer of "Claude Code": the fake CLI's default file (tests/fixtures/claude/analysis-ok.json, with invented entries on purpose) or the test's own
    const file = answer ? path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'velox-an-')), 'answer.json') : path.join(here, '..', 'fixtures', 'claude', 'analysis-ok.json');
    if (answer) fs.writeFileSync(file, JSON.stringify(answer));
    if (MOCK) {
      await api(t.server, 'POST', '/__mock/ai', { reset: true }); await api(t.server, 'POST', '/__mock/ai', { claudeCode: 'ready' });
      await api(t.server, 'POST', '/__mock/aigate', { reset: true, answer: JSON.parse(fs.readFileSync(file, 'utf8')) });
      await api(t.server, 'POST', '/__mock/biosauto', { reset: true, scenario: pc, update: pc });
      try { return await fn(t); } finally { await api(t.server, 'POST', '/__mock/biosauto', { reset: true }); await api(t.server, 'POST', '/__mock/aigate', { reset: true }); }
    }
    const env = Object.assign(pc === 'dell' ? { VELOX_BIOS_FIXTURE: 'dell-alienware', VELOX_BIOSAUTO_FIXTURE: 'dell-alienware' } : { VELOX_BIOS_FIXTURE: 'asus-5800x3d', VELOX_BIOSAUTO_FIXTURE: 'asus-prime-b650' }, { VELOX_FAKE_CLAUDE_ANALYSIS: file });
    const s = await fresh(await startServer([], { env }));
    try { return await fn(Object.assign(Object.create(t), { server: s })); } finally { stopServer(s); }
  }
  const unlock = '[data-testid="cc-unlock"]';
  const waitIdle = (page) => page.waitForFunction(() => window.__velox && !window.__velox.busy, null, { timeout: 90000 });
  async function runJobRaw(t, type, params) {
    let r = await api(t.server, 'POST', '/api/jobs', { type, params });
    for (let i = 0; i < 300 && r.status === 409; i++) { await new Promise(x => setTimeout(x, 100)); r = await api(t.server, 'POST', '/api/jobs', { type, params }); }   // one job at a time
    assert(r.status === 200, type + ' accepted: ' + r.status);
    const id = r.json.jobId;
    for (let i = 0; i < 900; i++) {
      const j = (await api(t.server, 'GET', '/api/jobs/' + id)).json;
      if (j.status !== 'running') return j;
      await new Promise(x => setTimeout(x, 100));
    }
    throw new Error('job did not finish: ' + type);
  }
  /** A safe toggle tweak that is not applied yet (so a run really changes something and can be undone). */
  async function freeTweak(t) {
    const b = (await api(t.server, 'GET', '/api/bootstrap')).json;
    let st = (await api(t.server, 'GET', '/api/state')).json.statuses;
    if (!MOCK && !Object.keys(st || {}).length) { await runJobRaw(t, 'scan', {}); st = (await api(t.server, 'GET', '/api/state')).json.statuses; }   // a fresh real server has no statuses before the first scan
    const x = b.tweaks.find(w => (w.kind || 'toggle') === 'toggle' && w.risk === 'safe' && st[w.id] === 'default' && !(w.tags || []).includes('security-off'));
    assert(x, 'a free safe tweak exists');
    return x.id;
  }
  /** Walks the unlock card through install + login (the page must show it). */
  async function unlockByCard(page) {
    await page.waitForSelector(unlock + ' [data-testid="cc-install"]', { timeout: 30000 });
    await page.click(unlock + ' [data-testid="cc-install"]');
    await waitIdle(page).catch(() => {});
    const closeBtn = await page.$('.layer:not(.closing) .job .job-close:not([hidden])');
    if (closeBtn) await closeBtn.click();
    await page.waitForSelector(unlock + ' [data-testid="cc-login"]', { timeout: 90000 });
    await page.click(unlock + ' [data-testid="cc-login"]');
    await page.waitForSelector('[data-testid="cc-login-steps"]', { timeout: 15000 });
    await page.waitForTimeout(3500);
    const check = await page.$('[data-testid="cc-login-check"]');
    if (check) await check.click().catch(() => {});
  }

  // ------------------------------------------------------------------ the gate
  test('Claude-Code-Freischaltung: KI-Vorschlag zeigt ohne Claude Code die Karte, Installieren + Anmelden öffnet ihn sofort', async (t) => {
    await locked(t, 'missing', async (tt) => {
      const page = await openApp(tt, 'advisor');
      await page.waitForSelector('.page[data-page="advisor"] ' + unlock, { timeout: 30000 });
      assert(!(await page.$('[data-testid="advisor-start"]')), 'no analysis button while locked');
      const card = await page.textContent(unlock);
      assert(/Mit Claude Code freischalten/.test(card) && /analysiert zuerst deinen PC und plant dann individuell/.test(card), 'why: Claude Code analyses first, then plans individually: ' + card.slice(0, 200));
      assert(/noch nicht installiert/.test(card), 'says what is missing');
      assert(!/\b(null|undefined)\b/.test(card), 'the card prints no stray null / undefined: ' + card.slice(0, 300));
      assert(await page.$('[data-testid="cc-install"]'), 'one-click install');
      const free = await page.textContent('[data-testid="advisor-free"]');
      assert(/Schritt für Schritt/.test(free) && /Pakete/.test(free), 'the free way is named: ' + free.slice(0, 160));
      const frees = await page.textContent('[data-testid="cc-unlock-free"]');
      assert(/einzelne Schalter/.test(frees) && /BIOS-Plan/.test(frees) && /Dein Plan/.test(frees), 'says what stays free: ' + frees);
      await shot(page, 'state-aigate-unlock-card');
      await page.setViewportSize({ width: 900, height: 600 });
      await page.waitForTimeout(250);
      const o = await overflow(page);
      assert(o.doc <= 0 && o.main <= 0 && !o.offenders.length, 'the card fits 900x600: ' + JSON.stringify(o));
      await page.setViewportSize({ width: 1360, height: 880 });
      // install, log in: the card turns into the page
      await unlockByCard(page);
      await page.waitForSelector('[data-testid="advisor-start"]', { timeout: 60000 });
      assert(!(await page.$(unlock)), 'the card is gone');
    });
  });

  test('Claude-Code-Freischaltung: das Backend sperrt, die Oberfläche nicht allein – gesperrte Jobs enden mit needsClaudeCode + state, Freies läuft', async (t) => {
    await locked(t, 'logged-out', async (tt) => {
      if (!MOCK) { /* --real without any CLI: not installed */ }
      const want = MOCK ? 'not-logged-in' : 'not-installed';
      for (const [type, params, feature] of [['bios-settings-apply', { goals: ['ram-profile'], confirm: true }, 'bios'], ['ai-analyze', {}, 'analyze'], ['plan-apply', { plan: { v: 1, source: 'ai', label: 'x', items: [{ kind: 'tweak', id: 'gaming.gamedvr-off', op: 'on' }] } }, 'analyze'],
        ['game-auto', { id: '0123456789', phase: 'plan' }, 'games-ki'], ['tuner-research', { sessionId: 'x' }, 'tuner']]) {
        const j = await runJobRaw(tt, type, params);
        assert(j.status === 'error' && j.gate && j.gate.needsClaudeCode === true && j.gate.state === want && j.gate.feature === feature, type + ' is locked: ' + JSON.stringify({ s: j.status, g: j.gate, e: j.error }));
        assert(/Claude Code/.test(j.error || ''), 'clear German reason for ' + type);
      }
      // what stays free
      for (const [type, params] of [['bios-settings', {}], ['bios-plan', {}], ['bios-reboot', { watch: ['ram-profile'] }], ['plan-preview', { plan: { v: 1, source: 'package', label: 'x', items: [{ kind: 'tweak', id: 'gaming.gamedvr-off', op: 'on' }] } }]]) {
        const j = await runJobRaw(tt, type, params);
        assert(j.status === 'done' && !j.gate, type + ' stays free: ' + JSON.stringify({ s: j.status, e: j.error }));
      }
      const free = await freeTweak(tt);
      const pk = await runJobRaw(tt, 'plan-apply', { plan: { v: 1, source: 'package', label: 'Test', items: [{ kind: 'tweak', id: free, op: 'on' }] } });
      assert(pk.status === 'done' && !pk.gate, 'a package runs without Claude Code');
      const un = await runJobRaw(tt, 'plan-undo', { runId: pk.result.runId });
      assert(un.status === 'done' && !un.gate, 'undo stays free');
    });
  });

  test('Claude-Code-Freischaltung: BIOS-Check ohne Claude Code – BIOS-Plan Schritt für Schritt (frei) + Karte, nichts Automatisches', async (t) => {
    await locked(t, 'logged-out', async (tt) => {
      if (MOCK) await api(tt.server, 'POST', '/__mock/biosauto', { reset: true, scenario: 'dell', update: 'dell' });
      const page = await openApp(tt, 'bios');
      await page.waitForSelector('[data-testid="an-free"]', { timeout: 30000 });
      const free = await page.textContent('[data-testid="an-free"]');
      assert(/Ohne Claude Code/.test(free) && /Dein BIOS-Plan Schritt für Schritt/.test(free), 'free way named: ' + free.slice(0, 200));
      assert(await page.$('.an-card-wrap ' + unlock), 'the unlock card is there');
      assert(!(await page.$('[data-testid="an-card"]')), 'no analysis card while locked');
      assert(/BIOS-Plan|Menüpfade/.test(await page.textContent('.an-card-wrap [data-testid="cc-unlock-free"]')), 'the card says the BIOS-Plan stays free');
      // the automatic parts are not offered
      await page.waitForSelector('[data-testid="bios-settings"]', { timeout: 30000 });
      await page.waitForFunction(() => !document.querySelector('[data-testid="bios-settings"]').hidden, null, { timeout: 30000 }).catch(() => {});
      assert(!(await page.$('[data-testid="bios-apply"]')), 'no "Auswahl einstellen" without Claude Code');
      assert(!(await page.$('[data-testid="bios-update-go"]')), 'no "Jetzt aktualisieren" without Claude Code');
      await shot(page, 'state-aigate-bios-locked');
      // "Neustart ins BIOS" (the BIOS-Plan) stays free
      await page.click('[data-testid="bios-reboot"]');
      await page.waitForFunction(() => /Neustart ins BIOS/.test(document.body.textContent), null, { timeout: 15000 });
      await page.waitForTimeout(800);
      assert(!/Claude Code/.test(await toastText(page)), '"Neustart ins BIOS" works without Claude Code: ' + await toastText(page));
    }, { env: { VELOX_BIOS_FIXTURE: 'dell-alienware', VELOX_BIOSAUTO_FIXTURE: 'dell-alienware' } });
  });

  test('Claude-Code-Freischaltung: Spiele „KI optimieren“ fragt nach Claude Code und läuft nach der Anmeldung weiter', async (t) => {
    await locked(t, 'logged-out', async (tt) => {
      const page = await openApp(tt, 'games');
      await page.waitForSelector('[data-testid="game-ki-card-btn"]', { timeout: 60000 });
      await page.click('[data-testid="game-ki-card-btn"]');
      await page.waitForSelector('.layer .dialog ' + unlock, { timeout: 15000 });
      assert(/KI-Optimierung braucht Claude Code|Claude Code/.test(await page.textContent('.layer .dialog')), 'dialog names Claude Code');
      assert(/Spiele-Boost/.test(await page.textContent('.layer .dialog [data-testid="cc-unlock-free"]')), 'Boost Auto/Angepasst stays free');
      await shot(page, 'state-aigate-games-dialog');
      await page.click('[data-testid="cc-require-close"]');
      await page.waitForSelector('.layer .dialog', { state: 'detached' });
      assert(!(await page.$('[data-testid="game-ki-sheet"]')), 'nothing started');
    });
  });

  // ------------------------------------------------------------------ the analysis
  const WISH = 'Mehr FPS in FiveM';
  async function analyze(page) {
    await page.waitForSelector('[data-testid="advisor-start"]', { timeout: 60000 });
    await page.fill('[data-testid="advisor-wish"]', WISH);
    await page.click('[data-testid="advisor-start"]');
    await page.waitForSelector('[data-testid="advisor-radar"]', { timeout: 15000 });
    assert(/Claude Code analysiert/.test(await page.textContent('[data-testid="advisor-radar"] .eyebrow')), 'radar names Claude Code');
    await page.waitForSelector('[data-testid="advisor-result"]', { timeout: 120000 });
    await page.waitForTimeout(1500);
  }

  test('KI-Analyse (Dell): Claude Code analysiert, EINE Vorschau mit Begründungen, EINE Bestätigung, Bericht, Alles rückgängig (Windows + BIOS)', async (t) => {
    await ready(t, 'dell', async (tt) => {
      const page = await openApp(tt, 'advisor');
      await analyze(page);
      const head = await page.textContent('[data-testid="advisor-result"]');
      assert(/VELOX hat deinen PC analysiert – das passt zu deinem System/.test(head), 'headline: ' + head.slice(0, 160));
      await shot(page, 'state-aigate-analysis-result');
      const groups = await page.$$eval('[data-testid="advisor-plan"] .an-group', els => els.map(e => ({ key: e.dataset.testid, text: e.textContent })));
      assert(groups.some(g => /tweaks/.test(g.key)) && groups.some(g => /bios-settings/.test(g.key)), 'the plan has a Windows part and a BIOS part: ' + groups.map(g => g.key));
      assert(groups.every(g => /\d\. /.test(g.text)), 'steps are numbered in Claude Code\'s order');
      assert(/Claude Code entscheidet, was zu deinem System passt/.test(await page.textContent('[data-testid="advisor-plan"] .an-honest')), 'the honest line');
      // invented ids / goals / ways were dropped and the page says so
      assert(/nicht übernommen/.test(await page.textContent('[data-testid="an-dropped-note"]')), 'dropped note');
      // ---- the ONE preview
      await page.click('[data-testid="plan-apply"]');
      await page.waitForSelector('[data-testid="an-plan"]', { timeout: 15000 });
      await shot(page, 'state-aigate-analysis-preview');
      const rows = await page.$$eval('[data-testid="an-plan"] .an-row', els => els.map(e => ({ kind: e.dataset.testid, id: e.dataset.id, reason: (e.querySelector('.pv-desc') || {}).textContent || '', tick: e.querySelector('input[type="checkbox"]') ? e.querySelector('input[type="checkbox"]').checked : null, text: e.textContent })));
      assert(rows.length >= 3, 'rows: ' + rows.length);
      assert(rows.every(r => r.reason.length > 10), 'every step has its reason');
      const bios = rows.filter(r => r.kind === 'an-bios');
      assert(bios.length >= 1 && bios.every(r => /VELOX setzt es selbst/.test(r.text)), 'Dell: BIOS goals through the vendor interface: ' + JSON.stringify(bios.map(b => b.id)));
      const moderate = bios.filter(r => /Mittel/.test(r.text));
      // VELOX 4.2: a moderate goal never starts ticked - except the RAM profile (XMP/EXPO profile 1 = the vendor's default level, backend rule standardPreselect)
      assert(moderate.filter(r => r.id !== 'ram-profile').every(r => r.tick === false), 'a moderate BIOS goal never starts ticked (except the vendor-default RAM profile 1)');
      assert(moderate.filter(r => r.id === 'ram-profile').every(r => r.tick === true), 'the RAM profile (profile 1) starts ticked and can be unticked');
      assert(bios.some(r => r.tick === true) || bios.every(r => /Mittel/.test(r.text)), 'safe BIOS goals start ticked');
      assert(!rows.some(r => /vbs|does-not-exist|power-limits|vcore/.test(r.id)), 'no risky / invented / voltage entries in the preview');
      // un-tick one Windows tweak: the count follows
      const label0 = await page.textContent('[data-testid="an-confirm"]');
      const tw = rows.find(r => r.kind === 'an-tweak' && r.tick);
      await page.$eval('[data-testid="an-plan"] .an-row[data-id="' + tw.id + '"] input[type="checkbox"]', i => i.click());
      const label1 = await page.textContent('[data-testid="an-confirm"]');
      assert(Number(label1.replace(/\D/g, '')) === Number(label0.replace(/\D/g, '')) - 1, 'one step less: ' + label0 + ' -> ' + label1);
      await page.$eval('[data-testid="an-plan"] .an-row[data-id="' + tw.id + '"] input[type="checkbox"]', i => i.click());
      // ---- ONE confirmation
      const tick = rows.filter(r => r.kind === 'an-tweak' && r.tick).map(r => r.id);
      await page.click('[data-testid="an-confirm"]');
      await page.waitForSelector('[data-testid="an-report"]', { timeout: 120000 });
      await shot(page, 'state-aigate-analysis-report');
      const lines = await page.textContent('[data-testid="an-report-lines"]');
      assert(/Anpassungen/.test(lines) && /BIOS-Einstellungen gesetzt/.test(lines), 'report says what ran: ' + lines);
      assert(await page.$('[data-testid="an-report"] [data-testid="plan-report"]'), 'the Plan-Motor report for the Windows part');
      assert(await page.$('[data-testid="an-bios-undo"]'), 'BIOS part can be taken back');
      assert(/Das bleibt für dich/.test(await page.textContent('[data-testid="an-next"]')) && /neu starten/i.test(await page.textContent('[data-testid="an-next"]')), 'what stays: restart');
      const runs = (await api(tt.server, 'GET', '/api/plan/runs')).json.runs;
      assert(runs[0].source === 'ai' && /KI-Plan/.test(runs[0].journalLabel), 'one run of the source ai: ' + runs[0].journalLabel);
      // ---- ONE undo for the Windows side
      const statuses0 = (await api(tt.server, 'GET', '/api/state')).json.statuses;
      assert(tick.every(id => statuses0[id] === 'applied'), 'the ticked tweaks are on');
      await page.click('[data-testid="an-report"] [data-testid="rp-undo"]');
      await page.waitForSelector('[data-testid="an-report"] [data-testid="rp-undone"]', { timeout: 60000 });
      const statuses1 = (await api(tt.server, 'GET', '/api/state')).json.statuses;
      assert(tick.every(id => statuses1[id] !== 'applied'), 'Alles rückgängig took the Windows side back');
      await page.click('[data-testid="an-bios-undo"]');
      await page.waitForFunction(() => !document.querySelector('[data-testid="an-bios-undo"]'), null, { timeout: 60000 });
      await page.click('[data-testid="an-report-close"]');
    });
  });

  test('KI-Analyse (ASUS): kein BIOS-Schreiben – Liste mit Menüpfaden, letzter Druck beim Nutzer; Claude Codes erfundene Ziele und Wege werden abgelehnt', async (t) => {
    // the model invents things on an ASUS board: a way it does not have (wmi), a voltage goal, a goal that does not exist
    const answer = { summary: 'Dein ASUS-Mainboard hat keine Herstellerschnittstelle – ich schlage dir eine Liste für das BIOS vor.', findings: [{ severity: 'info', title: 'ASUS ohne Schnittstelle', detail: 'VELOX kann hier nichts im BIOS selbst setzen.' }],
      tweaks: [{ id: 'gaming.gamedvr-off', reason: 'Weniger Ruckler.' }, { id: 'gaming.does-not-exist', reason: 'Erfunden.' }], games: [],
      bios: { steps: [{ goal: 'tpm', way: 'wmi', reason: 'Geht bei ASUS nicht.' }, { goal: 'ram-profile', way: 'menu', reason: 'Dein Arbeitsspeicher läuft ohne Profil.' }, { goal: 'power-limits', way: 'menu', reason: 'Mehr Leistung.' }, { goal: 'vcore-overvolt', way: 'menu', reason: 'Erfunden.' }], update: { way: 'none', reason: '' } },
      order: [{ step: 'tweaks', why: 'Erst Windows.' }, { step: 'bios-menu', why: 'Dann die BIOS-Liste.' }] };
    await ready(t, 'asus', async (tt) => {
      const page = await openApp(tt, 'advisor');
      await analyze(page);
      const dropped = await page.textContent('[data-testid="an-dropped-note"]');
      assert(/nicht übernommen/.test(dropped), 'dropped note: ' + dropped);
      assert(/letzten Druck im BIOS/.test(await page.textContent('[data-testid="advisor-plan"] .an-honest')), 'ASUS: the last press stays with the user');
      await page.click('[data-testid="plan-apply"]');
      await page.waitForSelector('[data-testid="an-plan"]', { timeout: 15000 });
      const rows = await page.$$eval('[data-testid="an-plan"] .an-row', els => els.map(e => ({ kind: e.dataset.testid, id: e.dataset.id, text: e.textContent })));
      assert(!rows.some(r => r.kind === 'an-bios' && /VELOX setzt es selbst/.test(r.text)), 'no automatic BIOS step on ASUS');
      assert(rows.some(r => r.kind === 'an-bios' && r.id === 'ram-profile' && /letzten Druck/.test(r.text)), 'menu step says who does the last press: ' + JSON.stringify(rows.map(r => r.id)));
      assert(!rows.some(r => /does-not-exist|power-limits|vcore/.test(r.id)), 'invented / voltage entries are not in the preview');
      const dtext = await page.textContent('[data-testid="an-dropped"]');
      assert(/Nicht übernommen/.test(dtext) && /nie automatisch/.test(dtext), 'the preview lists what was dropped and why (voltage goals are never automatic): ' + dtext.slice(0, 300));
      // the menu step is the point of this test: tick it if the real catalog rates it more careful than "safe" (then it is not preselected)
      await page.$eval('[data-testid="an-plan"] .an-row[data-id="ram-profile"] input[type="checkbox"]', i => { if (!i.checked) i.click(); });
      await page.click('[data-testid="an-confirm"]');
      await page.waitForSelector('[data-testid="an-report"]', { timeout: 120000 });
      assert(!(await page.$('[data-testid="an-bios-undo"]')), 'VELOX changed nothing in the BIOS');
      const nextEl = await page.waitForSelector('[data-testid="an-next"]', { timeout: 5000 }).catch(() => null);
      assert(nextEl, 'what stays for the user is listed; the report says: ' + (await page.textContent('[data-testid="an-report"]')).replace(/\s+/g, ' ').slice(0, 600));
      assert(/Neustart ins BIOS mit deiner Liste/.test(await page.textContent('[data-testid="an-next"]')), 'what stays: restart into the BIOS with the list');
      await page.click('[data-testid="an-next"] [data-testid="an-next-open"]');
      await page.waitForSelector('.page[data-page="bios"]', { timeout: 15000 });
    }, { answer });
  });

  test('KI-Analyse im BIOS-Check: läuft mit Claude Code von selbst; EINE Karte „Alles vorbereiten“ trägt die Analyse, ein Klick führt zum ganzen Plan; Einstellung schaltet es aus', async (t) => {
    await ready(t, 'dell', async (tt) => {
      const page = await openApp(tt, 'bios');
      // VELOX 4.2.3: with Claude Code ready, the analysis and "Alles vorbereiten" are ONE card - the separate analysis card is not shown next to it
      await page.waitForSelector('[data-testid="oc-card"]:not([hidden])', { timeout: 120000 });
      await page.waitForFunction(() => /Claude Code hat (\d+ Punkte? fürs BIOS ausgewählt|deinen PC analysiert)/.test((document.querySelector('[data-testid="oc-sub"]') || {}).textContent || ''), null, { timeout: 120000 });
      assert(!(await page.isVisible('[data-testid="an-card"]')), 'no second analysis card next to "Alles vorbereiten"');
      assert(await page.isVisible('.bs-hero [data-testid="oc-go"]'), 'the one main action sits in the head card');
      await shot(page, 'state-aigate-bios-card');
      assert(!(await page.$(unlock)) && !(await page.$('[data-testid="an-free"]')), 'no unlock card while Claude Code is ready');
      // the whole plan (Windows too) is one click away: the card links to it, the result page opens the ONE preview
      await page.waitForSelector('[data-testid="oc-windows"]', { timeout: 30000 });
      assert(/Dazu \d+ Windows-Anpassung/.test(await page.textContent('[data-testid="oc-windows"]')), 'the counts of the analysis are in the card');
      await page.click('[data-testid="oc-windows"]');
      await page.waitForSelector('[data-testid="advisor-result"]', { timeout: 30000 });
      assert(/VELOX hat deinen PC analysiert – das passt zu deinem System/.test(await page.textContent('[data-testid="advisor-result"]')), 'headline of the analysis');
      await page.click('[data-testid="plan-apply"]');
      await page.waitForSelector('[data-testid="an-plan"]', { timeout: 15000 });
      assert(/Dein Plan von Claude Code/.test(await page.textContent('.drawer')), 'the ONE preview opens');
      await page.click('[data-testid="an-cancel"]');
      await page.waitForSelector('.drawer', { state: 'detached' });
      // the switch in Einstellungen: off = nothing by itself (a second visit does not start another analysis)
      await goPage(page, 'settings');
      await page.waitForSelector('[data-testid="cc-status"]', { timeout: 30000 });
      await page.waitForFunction(() => /angemeldet/.test(document.querySelector('[data-testid="cc-status-line"]').textContent), null, { timeout: 30000 });
      const line = await page.textContent('[data-testid="cc-status-line"]');
      assert(/Claude Code: angemeldet als \S+@\S+/.test(line), 'status line: ' + line);
      await page.click('[data-testid="cc-status"] label.cb');
      await page.waitForFunction(() => window.__velox.settings.ai.autoAnalyze === false, null, { timeout: 8000 });
      await page.click('[data-testid="cc-status"] label.cb');
      await page.waitForFunction(() => window.__velox.settings.ai.autoAnalyze === true, null, { timeout: 8000 });
    });
  });

  test('Einstellungen › KI: Status „Claude Code: angemeldet als …“ bzw. nicht installiert, was frei bleibt, 900x600 ohne Überlauf', async (t) => {
    await locked(t, 'missing', async (tt) => {
      const page = await openApp(tt, 'settings');
      await page.waitForSelector('[data-testid="cc-status-line"]', { timeout: 30000 });
      await page.waitForFunction(() => /nicht installiert/.test(document.querySelector('[data-testid="cc-status-line"]').textContent), null, { timeout: 30000 });
      const txt = await page.textContent('[data-testid="cc-status"]');
      assert(/einzelne Schalter, Pakete, Rückgängig, Aufräumen, PC-Doktor, Netzwerk und der BIOS-Plan/.test(txt), 'says what stays free: ' + txt.slice(0, 300));
      assert(/BIOS-Automatik/.test(txt) && /KI-Spiel-Tuner/.test(txt), 'lists what Claude Code unlocks');
      assert(!(await page.$('[data-testid="cc-status"] label.cb')), 'no auto-analysis switch while locked');
      await shot(page, 'state-aigate-settings-locked');
      await page.close();   // --real: this server is stopped right after, a page still polling it would log connection errors
    });
    await ready(t, 'dell', async (tt) => {
      const page = await openApp(tt, 'settings');
      await page.waitForFunction(() => { const e = document.querySelector('[data-testid="cc-status-line"]'); return e && /angemeldet als/.test(e.textContent); }, null, { timeout: 30000 });
      await shot(page, 'state-aigate-settings-ready');
      await page.setViewportSize({ width: 900, height: 600 });
      await page.waitForTimeout(250);
      const o = await overflow(page);
      assert(o.doc <= 0 && o.main <= 0 && !o.offenders.length, 'no overflow at 900x600: ' + JSON.stringify(o));
      await page.setViewportSize({ width: 1360, height: 880 });
    });
  });
}
