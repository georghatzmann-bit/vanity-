// UI end-to-end tests of VELOX 4.2 (Helfer A): BIOS maximal automatisch - the ONE-CLICK flow "Alles vorbereiten" on the BIOS-Check page.
//   - Gigabyte (no Windows interface): Claude Code's analysis -> ONE button -> the BIOS file (the vendor says no to automatic readers, so VELOX WATCHES the download
//     folder and goes on by itself the moment the file lies there) -> exactly one fitting stick is proposed, the ONE confirmation says it is erased -> the list with all
//     ticked goals incl. the OPTIONAL ones of Claude Code (reason, level "Auto / Standard", nothing manual) -> countdown (cancellable) -> restart into the BIOS ->
//     automatic re-check; the card says exactly which 2-3 keys stay with the user and what VELOX cannot measure;
//   - Dell (vendor interface): ONE confirmation sets everything in one pass (BitLocker paused), restart, re-check;
//   - the optional goals can be unticked; without Claude Code the card is not there and the BIOS-Plan stays as it was.
// Registered from run-ui-tests.mjs (registerBiosOneClick). --mock plays the backend's own output (tests/ui/biosoneclick-sample.json); --real starts one simulate server
// per fake PC (fake BIOS + vendor fixtures, the fake Claude Code CLI with a crafted answer), so nothing is ever flashed, formatted or written to a BIOS.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));

export function registerBiosOneClick(H) {
  const { test, assert, openApp, goPage, toastText, shot, overflow, api, startServer, stopServer, MODE } = H;
  const MOCK = MODE === 'mock';
  const fixtures = path.join(here, '..', 'fixtures');

  /** The answer of "Claude Code" for the Gigabyte B650 board: the optional goals at vendor level, plus things that must be thrown away. */
  const GIGABYTE_ANSWER = {
    summary: 'Dein Ryzen 7 7700X und der DDR5-Speicher laufen noch mit Grundeinstellungen. Mit dem RAM-Profil, Resizable BAR und Secure Boot für Valorant holst du am meisten heraus.',
    findings: [{ severity: 'warn', title: 'RAM läuft ohne EXPO', detail: 'Dein DDR5-6000-Kit läuft mit 4800 MT/s.' }],
    tweaks: [], games: [],
    bios: {
      steps: [
        { goal: 'cpu-voltage', way: 'menu', level: 'manual', reason: 'Mehr Takt.' }, { goal: 'curve-optimizer', way: 'menu', level: 'offset', reason: 'Undervolting.' }, { goal: 'ram-timings', way: 'menu', reason: 'Schärfere Timings.' },
        { goal: 'secure-boot', way: 'menu', level: 'off', reason: 'Abschalten.' },
        { goal: 'ram-profile', way: 'menu', level: 'on', reason: 'Dein DDR5-6000-Kit läuft mit 4800 MT/s – das EXPO-Profil 1 holt die 6000 heraus.' },
        { goal: 'rebar', way: 'menu', level: 'on', reason: 'Deine RTX 4070 kann den ganzen Grafikspeicher auf einmal nutzen, Resizable BAR ist aber aus.' },
        { goal: 'secure-boot', way: 'menu', level: 'on', reason: 'Valorant startet ohne Secure Boot nicht.' },
        { goal: 'pbo-standard', way: 'menu', level: 'auto', reason: 'Dein Ryzen 7 7700X bleibt bei den Herstellerwerten – nur „Auto“, keine eigenen Limits.' },
        { goal: 'fan-profile', way: 'menu', level: 'standard', reason: 'Das fertige Lüfterprofil reicht für den 7700X und bleibt leise.' },
        { goal: 'power-auto', way: 'menu', level: 'auto', reason: 'Energiesparen auf „Auto“ ist der Herstellerstandard.' }],
      update: { way: 'usb-stick', reason: 'Dein BIOS F5 ist über zwei Jahre alt. Lade die neueste Datei im Browser herunter – VELOX sieht sie im Download-Ordner und bereitet den Stick vor.' }
    },
    order: [{ step: 'bios-menu', why: 'Alles im BIOS auf einer Liste.' }, { step: 'bios-update', why: 'Das Update zuletzt.' }]
  };

  /** fn(tt) with Claude Code logged in on the Gigabyte B650 board: the vendor says no, the BIOS file lies in `dl` once dropFile() is called. */
  async function withGigabyte(t, fn) {
    const dl = fs.mkdtempSync(path.join(os.tmpdir(), 'velox-oc-dl-'));
    const dropFile = async (tt) => {
      if (MOCK) { await api(tt.server, 'POST', '/__mock/biosauto', { drop: true }); return; }
      // a real zip with the BIOS of the board (what the browser would have downloaded)
      const { execFileSync } = await import('node:child_process');
      const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'velox-oc-zip-'));
      fs.writeFileSync(path.join(tmp, 'B650AEAX.F8'), Buffer.alloc(4096, 7)); fs.writeFileSync(path.join(tmp, 'Q-Flash.txt'), 'Q-Flash');
      execFileSync('zip', ['-j', '-q', path.join(dl, 'mb_bios_b650-aorus-elite-ax_f8.zip'), path.join(tmp, 'B650AEAX.F8'), path.join(tmp, 'Q-Flash.txt')]);
    };
    if (MOCK) {
      await api(t.server, 'POST', '/__mock/ai', { reset: true }); await api(t.server, 'POST', '/__mock/ai', { claudeCode: 'ready' });
      await api(t.server, 'POST', '/__mock/aigate', { reset: true });
      await api(t.server, 'POST', '/__mock/biosauto', { reset: true, scenario: 'gigabyte-oc', update: 'gigabyte-oc' });
      try { return await fn(t, dropFile); } finally { await api(t.server, 'POST', '/__mock/biosauto', { reset: true }); await api(t.server, 'POST', '/__mock/aigate', { reset: true }); }
    }
    const answer = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'velox-oc-an-')), 'answer.json');
    fs.writeFileSync(answer, JSON.stringify(GIGABYTE_ANSWER));
    const fx = JSON.parse(fs.readFileSync(path.join(fixtures, 'biosauto', 'gigabyte-b650-blocked.json'), 'utf8'));
    fx.update.board.downloadsDir = dl;
    const fxFile = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'velox-oc-fx-')), 'gigabyte-oc.json');
    fs.writeFileSync(fxFile, JSON.stringify(fx));
    const s = await startServer([], { env: { VELOX_BIOS_FIXTURE: 'gigabyte-b650-7700x', VELOX_BIOSAUTO_FIXTURE: fxFile, VELOX_FAKE_CLAUDE_ANALYSIS: answer } });
    try { return await fn(Object.assign(Object.create(t), { server: s }), dropFile); } finally { stopServer(s); }
  }

  async function withDell(t, fn) {
    if (MOCK) {
      await api(t.server, 'POST', '/__mock/ai', { reset: true }); await api(t.server, 'POST', '/__mock/ai', { claudeCode: 'ready' });
      await api(t.server, 'POST', '/__mock/aigate', { reset: true });
      await api(t.server, 'POST', '/__mock/biosauto', { reset: true, scenario: 'dell', update: 'dell' });
      try { return await fn(t); } finally { await api(t.server, 'POST', '/__mock/biosauto', { reset: true }); await api(t.server, 'POST', '/__mock/aigate', { reset: true }); }
    }
    const answer = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'velox-oc-an-')), 'answer.json');
    fs.writeFileSync(answer, JSON.stringify({ summary: 'Dein Alienware läuft mit dem RAM unter Nenntempo.', findings: [], tweaks: [], games: [],
      bios: { steps: [{ goal: 'ram-profile', way: 'wmi', level: 'on', reason: 'Dein RAM läuft unter Nenntempo – Profil 1 holt es heraus.' }, { goal: 'rebar', way: 'wmi', level: 'on', reason: 'Resizable BAR ist aus.' }, { goal: 'fan-profile', way: 'menu', level: 'standard', reason: 'Das fertige Lüfterprofil reicht.' }], update: { way: 'none', reason: '' } },
      order: [{ step: 'bios-settings', why: 'Erst das BIOS.' }, { step: 'bios-menu', why: 'Den Rest als Liste.' }] }));
    const s = await startServer([], { env: { VELOX_BIOS_FIXTURE: 'dell-alienware', VELOX_BIOSAUTO_FIXTURE: 'dell-alienware', VELOX_FAKE_CLAUDE_ANALYSIS: answer } });
    try { return await fn(Object.assign(Object.create(t), { server: s })); } finally { stopServer(s); }
  }

  const text = (page, sel) => page.textContent(sel).then(x => (x || '').replace(/\s+/g, ' ').trim());
  const card = '[data-testid="oc-card"]';
  const toCard = (page) => page.waitForSelector('.layer .job', { state: 'detached', timeout: 20000 }).catch(() => {}).then(() => page.$eval('[data-testid="oc-card"]', e => { e.style.scrollMarginTop = '140px'; e.scrollIntoView({ block: 'start' }); })).then(() => page.waitForTimeout(250));
  async function prep(tt) {
    await api(tt.server, 'POST', '/api/settings', { introMode: 'off', setup: { done: true }, advanced: 'all' });
    await api(tt.server, 'POST', '/api/roadmap', { action: 'hide' });
  }
  const stepState = (page, id) => page.$eval('[data-testid="oc-step-' + id + '"]', e => e.dataset.state).catch(() => null);

  // ------------------------------------------------------------------ Gigabyte
  test('BIOS Alles vorbereiten (Gigabyte): ein Klick – Datei aus dem Download-Ordner, ein Stick, Liste mit optionalen Zielen, Countdown, Neustart, Nachprüfung', async (t) => {
    await withGigabyte(t, async (tt, dropFile) => {
      await prep(tt);
      const page = await openApp(tt, '');
      await goPage(page, 'bios');
      await page.waitForSelector(card + ':not([hidden]) [data-testid="oc-go"]', { timeout: 120000 });
      assert(/Alles vorbereiten/.test(await text(page, '[data-testid="oc-title"]')), 'title');
      // ---- the goals: the core ones AND the optional ones of Claude Code, each with its reason; the level is the vendor's, never manual
      for (const id of ['ram-profile', 'rebar', 'secure-boot', 'pbo-standard', 'fan-profile', 'power-auto']) assert(await page.$('[data-testid="oc-goal-' + id + '"]'), 'goal on the list: ' + id);
      assert(await page.$eval('[data-testid="oc-goal-pbo-standard"]', e => e.checked), 'the optional goal is preselected');
      assert(await page.$eval('.oc-goal[data-goal="pbo-standard"]', e => e.dataset.optional === 'true'), 'marked as optional');
      assert(await page.$eval('.oc-goal[data-goal="ram-profile"]', e => e.dataset.optional === 'false'), 'the RAM profile is a core goal');
      assert(/Auto|Enabled/.test(await text(page, '[data-testid="oc-level-pbo-standard"]')), 'level: ' + await text(page, '[data-testid="oc-level-pbo-standard"]'));
      assert(/Standard/.test(await text(page, '[data-testid="oc-level-fan-profile"]')), 'fan: Standard');
      // never on the list: manual voltages, Curve Optimizer, timings, switching Secure Boot off
      for (const id of ['cpu-voltage', 'curve-optimizer', 'ram-timings', 'power-limits', 'amd-pbo', 'fan-curve']) assert(!(await page.$('[data-testid="oc-goal-' + id + '"]')), 'never offered: ' + id);
      assert(/Nie automatisch/.test(await text(page, '[data-testid="oc-goals"]')) && /Curve-Optimizer/.test(await text(page, '[data-testid="oc-goals"]')), 'the card says what is never automatic');
      // ---- the steps: Analyse, BIOS-Datei, USB-Stick, Liste, Neustart, Nachprüfung
      const ids = await page.$$eval('[data-testid="oc-steps"] .oc-step', els => els.map(e => e.dataset.step));
      assert(ids.join(',') === 'analyse,file,stick,list,restart,check', 'steps: ' + ids);
      // ---- the honest keys: only a few presses stay with the user
      assert(/Gigabyte/.test(await text(page, '[data-testid="oc-keys"]')) && /F10/.test(await text(page, '[data-testid="oc-keys"]')) && /keine Schnittstelle/.test(await text(page, '[data-testid="oc-keys"]')), 'honest keys: ' + await text(page, '[data-testid="oc-keys"]'));
      assert(/nicht messen|nur im BIOS|nur du/.test(await text(page, '[data-testid="oc-unmeasurable"]')), 'what VELOX cannot measure is said');
      // a goal can be unticked -> counter drops, then ticked again
      const n0 = await text(page, '[data-testid="oc-go"]');
      await page.click('[data-testid="oc-goal-fan-profile"]');
      assert(await text(page, '[data-testid="oc-go"]') !== n0, 'unticking changes the count: ' + n0 + ' -> ' + await text(page, '[data-testid="oc-go"]'));
      await page.click('[data-testid="oc-goal-fan-profile"]');
      assert(await text(page, '[data-testid="oc-go"]') === n0, 'ticked again');
      await toCard(page); await shot(page, 'state-oneclick-gigabyte-1-ready');
      // ---- ONE click
      await page.click('[data-testid="oc-go"]');
      // the vendor refuses automatic readers: VELOX waits for the file in the download folder (no click needed)
      await page.waitForSelector('[data-testid="oc-step-file"][data-state="wait"]', { timeout: 60000 });
      assert(/Download-Ordner/.test(await text(page, '[data-testid="oc-step-file"]')), 'waiting text: ' + await text(page, '[data-testid="oc-step-file"]'));
      assert(await page.$('[data-testid="oc-support-link"]'), 'link to the official download page');
      assert(await page.$('[data-testid="oc-stop"]'), 'can be stopped');
      await toCard(page); await shot(page, 'state-oneclick-gigabyte-2-waiting-file');
      // the user downloads the BIOS in the browser -> VELOX goes on by itself
      await dropFile(tt);
      await page.waitForSelector('.layer .dialog [data-testid="oc-erase-ack"]', { timeout: 60000 });
      assert(await stepState(page, 'file') === 'done', 'file step is done');
      const dlg = await text(page, '.layer .dialog');
      assert(/SANDISK|E:/.test(dlg) && /genau einen passenden Stick/.test(dlg), 'exactly one fitting stick is proposed: ' + dlg.slice(0, 200));
      assert(!/BIG-STICK/.test(dlg), 'the 64 GB stick is not offered');
      assert(await page.$eval('[data-testid="oc-confirm"]', e => e.disabled), 'the erase button waits for the tick (the one mandatory confirmation)');
      await toCard(page); await shot(page, 'state-oneclick-gigabyte-3-erase-confirm');
      await page.click('[data-testid="oc-erase-ack"]');
      await page.click('[data-testid="oc-confirm"]');
      // ---- stick prepared, list written, countdown (cancellable)
      await page.waitForSelector('[data-testid="oc-countdown"]', { timeout: 90000 });
      assert(await stepState(page, 'stick') === 'done' && await stepState(page, 'list') === 'done', 'stick + list done');
      assert(/B650AEAX\.F8|Stick E:/.test(await text(page, '[data-testid="oc-step-stick"]')), 'stick text: ' + await text(page, '[data-testid="oc-step-stick"]'));
      assert(await page.$('[data-testid="oc-cancel-count"]') && await page.$('[data-testid="oc-now"]'), 'cancel + "Jetzt neu starten"');
      assert(/Neustart ins BIOS in \d+ Sekunden/.test(await text(page, '[data-testid="oc-countdown"]')), 'countdown text');
      await toCard(page); await shot(page, 'state-oneclick-gigabyte-4-countdown');
      // cancel once: nothing restarts; then go on with the button
      await page.click('[data-testid="oc-cancel-count"]');
      await page.waitForSelector('[data-testid="oc-restart"]', { timeout: 10000 });
      assert(!(await page.$('[data-testid="oc-countdown"]')), 'cancelled: no countdown');
      if (MOCK) assert(!((await api(tt.server, 'GET', '/__mock/biosauto')).json.calls || []).some(c => c.type === 'reboot'), 'nothing was restarted');
      await page.click('[data-testid="oc-restart"]');
      // ---- restart (only logged in the Testmodus) -> automatic re-check -> the result
      await page.waitForSelector('[data-testid="oc-result-lines"]', { timeout: 90000 });
      assert(await stepState(page, 'restart') === 'done', 'restart step done');
      const lines = await page.$$eval('[data-testid="oc-result-lines"] .ba-line', els => els.map(e => e.dataset.goal + ':' + e.dataset.state));
      if (MOCK) assert(lines.some(l => /^ram-profile:done$/.test(l)) && lines.some(l => /^secure-boot:done$/.test(l)), 'the re-check says what is on now: ' + lines);
      else {
        // --real: nobody changed the (fake) BIOS, so the honest answer is "noch nicht" - with the way to do it, never a made-up success
        assert(lines.some(l => /^ram-profile:failed$/.test(l)) && !lines.some(l => /:done$/.test(l)), 'the re-check does not claim what did not happen: ' + lines);
        assert(/F10 gespeichert/.test(await text(page, '[data-testid="oc-result-lines"]')), 'honest text: ' + await text(page, '[data-testid="oc-result-lines"]'));
      }
      assert(/nur im BIOS sichtbar|Nicht messbar/.test(await text(page, '[data-testid="oc-result-unmeasured"]')), 'honest: what only the BIOS can say');
      if (MOCK) {
        const calls = (await api(tt.server, 'GET', '/__mock/biosauto')).json.calls || [];
        const rb = calls.filter(c => c.type === 'reboot');
        assert(rb.length === 1 && rb[0].watch.includes('ram-profile'), 'one restart, the ticked goals are watched: ' + JSON.stringify(rb));
        const st = calls.filter(c => c.type === 'stick');
        assert(st.length === 1 && st[0].confirm && st[0].acknowledged && st[0].source === 'downloads', 'one stick job with the confirmation, from the download folder: ' + JSON.stringify(st));
      }
      assert(await page.$('[data-testid="oc-again"]'), 'after the result: "Noch einmal vorbereiten"');
      assert(/nachgeprüft/.test(await text(page, '.oc-sub')), 'the sub line names the re-check');
      await toCard(page); await shot(page, 'state-oneclick-gigabyte-5-result');
      const o = await overflow(page);
      assert(o.doc <= 1 && o.main <= 1, 'no horizontal overflow: ' + JSON.stringify(o));
    });
  });

  test('BIOS Alles vorbereiten (Gigabyte): Abwählen wirkt – abgewählte Ziele werden nicht vorgemerkt; ohne Auto-Neustart gibt es den Knopf statt Countdown', async (t) => {
    await withGigabyte(t, async (tt, dropFile) => {
      await prep(tt);
      const page = await openApp(tt, '');
      await goPage(page, 'bios');
      await page.waitForSelector(card + ':not([hidden]) [data-testid="oc-go"]', { timeout: 120000 });
      await dropFile(tt);
      await page.click('[data-testid="oc-goal-pbo-standard"]');       // untick an optional goal
      await page.click('[data-testid="oc-goal-power-auto"]');
      await page.click('.oc-auto input');                              // no automatic restart
      await page.click('[data-testid="oc-go"]');
      await page.waitForSelector('.layer .dialog [data-testid="oc-erase-ack"]', { timeout: 90000 });
      await page.click('[data-testid="oc-erase-ack"]');
      await page.click('[data-testid="oc-confirm"]');
      await page.waitForSelector('[data-testid="oc-restart"]', { timeout: 90000 });
      assert(!(await page.$('[data-testid="oc-countdown"]')), 'no countdown without the tick');
      await page.click('[data-testid="oc-restart"]');
      await page.waitForSelector('[data-testid="oc-result-lines"]', { timeout: 90000 });
      if (MOCK) {
        const rb = ((await api(tt.server, 'GET', '/__mock/biosauto')).json.calls || []).filter(c => c.type === 'reboot')[0];
        assert(rb && rb.watch.includes('ram-profile') && !rb.watch.includes('pbo-standard') && !rb.watch.includes('power-auto'), 'unticked goals are not watched: ' + JSON.stringify(rb));
      }
    });
  });

  test('BIOS-Plan (Gigabyte): Gruppe „Von Claude Code für dich ausgewählt“ mit Begründung und Stufe; ohne Claude Code wie vorher', async (t) => {
    await withGigabyte(t, async (tt) => {
      await prep(tt);
      const page = await openApp(tt, '');
      const errs = []; page.on('pageerror', (e) => errs.push(String(e.message || e))); page.on('console', (m) => { if (m.type() === 'error') errs.push(m.text()); });
      await goPage(page, 'bios');
      await page.waitForSelector('[data-testid="bios-plan"]:not([hidden]) .bp-item', { timeout: 40000 }).catch(async (e) => { throw new Error(e.message + ' :: ' + (await page.evaluate(() => { const b = document.querySelector('[data-testid="bios-plan"]'); return b ? b.hidden + ' ' + b.innerHTML.slice(0, 400) : 'no plan el'; })) + ' ERRS ' + errs.join(' | ')); });
      await page.waitForSelector('[data-testid="oc-card"]:not([hidden])', { timeout: 120000 });
      // the plan was loaded before the analysis existed in --real (auto-analysis runs on the page): reopen so it picks the analysis up
      await goPage(page, 'overview'); await goPage(page, 'bios');
      await page.waitForSelector('[data-testid="bios-plan-ai"]', { timeout: 120000 });
      const items = await page.$$eval('[data-testid="bios-plan-ai"] .bp-item', els => els.map(e => e.dataset.id));
      assert(items.includes('pbo-standard') && items.includes('fan-profile'), 'optional picks are in the group: ' + items);
      assert(/Von Claude Code ausgewählt/.test(await text(page, '[data-testid="bios-plan-ai-pbo-standard"]')), 'each pick carries its reason');
      assert(await page.$eval('[data-testid="bios-plan-cb-pbo-standard"]', e => e.checked), 'preselected');
      await toCard(page); await shot(page, 'state-oneclick-plan-ai-group');
    });
  });

  test('BIOS Handy-Link: der QR-Link enthält die Codes der angehakten optionalen Ziele (ps / fp / pa, Status u) – abgewählte nicht', async (t) => {
    await withGigabyte(t, async (tt) => {
      await prep(tt);
      const page = await openApp(tt, '');
      await goPage(page, 'bios');
      await page.waitForSelector(card + ':not([hidden]) [data-testid="oc-go"]', { timeout: 120000 });
      const codes = async () => {
        await page.click('[data-testid="oc-phone"]');
        await page.waitForSelector('[data-testid="bios-link"]', { timeout: 15000 });
        const link = await page.textContent('[data-testid="bios-link"]');
        await page.click('.layer .dialog .btn-primary');
        await page.waitForSelector('.layer .dialog', { state: 'detached', timeout: 10000 });
        const sParam = decodeURIComponent((link.match(/[#&]s=([^&]+)/) || [])[1] || '');
        return { link, list: sParam.split('.') };
      };
      const a = await codes();
      for (const c of ['psu', 'fpu', 'pau']) assert(a.list.includes(c), 'ticked optional goal in the link: ' + c + ' in ' + a.list);
      assert(a.list.some(c => /^rp[a-z]$/.test(c)), 'the core codes are still there: ' + a.list);
      assert(a.link.length <= 300 + 80, 'the link stays short: ' + a.link.length);
      await page.click('[data-testid="oc-goal-pbo-standard"]');
      const b = await codes();
      assert(!b.list.includes('psu') && b.list.includes('fpu') && b.list.includes('pau'), 'unticked goal is gone, the others stay: ' + b.list);
      await page.click('[data-testid="oc-goal-pbo-standard"]');
      const c2 = await codes();
      assert(c2.list.includes('psu'), 'ticked again: back in the link');
    });
  });

  // ------------------------------------------------------------------ Dell
  test('BIOS Alles vorbereiten (Dell): EINE Bestätigung setzt alle Ziele in einem Durchgang, Countdown, Neustart, Nachprüfung', async (t) => {
    await withDell(t, async (tt) => {
      await prep(tt);
      const page = await openApp(tt, '');
      await goPage(page, 'bios');
      await page.waitForSelector(card + ':not([hidden]) [data-testid="oc-go"]', { timeout: 120000 });
      assert(await page.$eval(card, e => e.dataset.mode === 'wmi'), 'vendor interface mode');
      const ids = await page.$$eval('[data-testid="oc-steps"] .oc-step', els => els.map(e => e.dataset.step));
      assert(ids.join(',') === 'analyse,set,restart,check', 'steps: ' + ids);
      assert(/VELOX setzt es selbst/.test(await text(page, '.oc-goal[data-goal="ram-profile"]')), 'ram profile: VELOX sets it itself');
      assert(await page.$eval('[data-testid="oc-goal-ram-profile"]', e => e.checked), 'the RAM profile (XMP/EXPO profile 1) is preselected');
      assert(!(await page.$('[data-testid="oc-keys"]')), 'no "keys stay with you" box on a vendor-interface PC');
      await toCard(page); await shot(page, 'state-oneclick-dell-1-ready');
      await page.click('[data-testid="oc-go"]');
      await page.waitForSelector('.layer .dialog [data-testid="oc-confirm"]', { timeout: 30000 });
      const dlg = await text(page, '.layer .dialog');
      assert(/Diese BIOS-Einstellungen setzen/.test(dlg) && /RAM|Speicher/i.test(dlg), 'the one confirmation lists what is set: ' + dlg.slice(0, 200));
      assert(!(await page.$('[data-testid="oc-erase-ack"]')), 'no stick on this PC');
      await toCard(page); await shot(page, 'state-oneclick-dell-2-confirm');
      await page.click('[data-testid="oc-confirm"]');
      await page.waitForSelector('[data-testid="oc-countdown"]', { timeout: 90000 });
      assert(await stepState(page, 'set') === 'done', 'settings step done: ' + await text(page, '[data-testid="oc-step-set"]'));
      await toCard(page); await shot(page, 'state-oneclick-dell-3-countdown');
      await page.click('[data-testid="oc-now"]');
      await page.waitForSelector('[data-testid="oc-result-lines"]', { timeout: 90000 });
      const lines = await page.$$eval('[data-testid="oc-result-lines"] .ba-line', els => els.map(e => e.dataset.goal + ':' + e.dataset.state));
      assert(lines.some(l => /^ram-profile:done$/.test(l)), 'the re-check shows the RAM profile as set: ' + lines);
      assert(await stepState(page, 'check') === 'done', 'check step done');
      await toCard(page); await shot(page, 'state-oneclick-dell-4-result');
      const o = await overflow(page);
      assert(o.doc <= 1 && o.main <= 1, 'no horizontal overflow: ' + JSON.stringify(o));
    });
  });

  // ------------------------------------------------------------------ without Claude Code
  test('BIOS Alles vorbereiten: ohne Claude Code gibt es die Karte nicht – der BIOS-Plan bleibt wie er ist (frei)', async (t) => {
    if (MOCK) {
      await api(t.server, 'POST', '/__mock/ai', { reset: true }); await api(t.server, 'POST', '/__mock/ai', { claudeCode: 'logged-out' });
      await api(t.server, 'POST', '/__mock/aigate', { reset: true });
      await api(t.server, 'POST', '/__mock/biosauto', { reset: true, scenario: 'gigabyte-oc', update: 'gigabyte-oc' });
      try {
        await prep(t);
        const page = await openApp(t, '');
        await goPage(page, 'bios');
        await page.waitForSelector('[data-testid="bios-plan"]:not([hidden]) .bp-item', { timeout: 120000 });
        assert(await page.$eval('[data-testid="oc-card"]', e => e.hidden) || !(await page.$('[data-testid="oc-card"]')), 'no one-click card without Claude Code');
        assert(!(await page.$('[data-testid="bios-plan-ai"]')), 'no Claude Code group in the plan');
        assert(await page.$('[data-testid="bios-plan-reboot"]'), 'the BIOS plan with "Neustart ins BIOS" stays');
      } finally { await api(t.server, 'POST', '/__mock/ai', { reset: true }); await api(t.server, 'POST', '/__mock/ai', { claudeCode: 'ready' }); await api(t.server, 'POST', '/__mock/biosauto', { reset: true }); }
    }
  });
}
