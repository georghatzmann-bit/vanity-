// UI end-to-end tests of VELOX 4 step D (Gesundheit + BIOS-Automatik):
//   - BIOS page: "wartet auf Neustart" line + the automatic re-check, the card "VELOX kann das für dich einstellen" (Dell / HP / Lenovo only,
//     ONE confirmation for all ticked goals, a password field only when the BIOS has a password, Rückgängig, "Jetzt neu starten"), the honest
//     read-only text for ASUS / MSI / Gigabyte / ASRock, the card "BIOS-Update" (status, source, changelog, check list, "Jetzt aktualisieren"
//     only when the backend says canStart, warning dialog with a mandatory tick, guided = instructions);
//   - PC-Doktor: ONE headline number, tiles that fill in from job.partial, quick scan on open / full on the button;
//   - Speicher-Analyse on the page "Aufräumen".
// Registered from run-ui-tests.mjs (registerBiosAuto). The mock plays the backend's own output (tests/ui/biosauto-sample.json); in --real
// every scenario gets its own simulate server with the fake PC of tests/fixtures/biosauto (env VELOX_BIOSAUTO_FIXTURE) so nothing is shared.
export function registerBiosAuto(H) {
  const { test, assert, openApp, goPage, shot, api, startServer, stopServer, MODE } = H;
  const MOCK = MODE === 'mock';

  // fake PCs: [BIOS board fixture, vendor-interface fixture] for --real; the mock scenario names for --mock
  const PCS = {
    dell: { bios: 'dell-alienware', auto: 'dell-alienware', mock: { scenario: 'dell', update: 'dell' } },
    hp: { bios: 'hp-omen', auto: 'hp-omen', mock: { scenario: 'hp', update: 'hp' } },
    'dell-update': { bios: 'dell-precision-3680', auto: 'dell-precision', mock: { scenario: 'dell', update: 'dell' } },
    asus: { bios: 'asus-5800x3d', auto: 'asus-update', mock: { scenario: 'asus', update: 'asus' } }
  };

  /** Runs fn(tt) with the test context pointed at the fake PC `name` (a server of its own in --real). */
  async function withPc(t, name, fn, { einfach = false } = {}) {
    const n0 = t.contexts.length;
    const closeMine = async () => { for (const c of t.contexts.splice(n0)) { try { await c.close(); } catch { /* closed */ } } };   // no page keeps polling a server that is reset or stopped
    const pc = PCS[name];
    if (MOCK) {
      await api(t.server, 'POST', '/__mock/biosauto', Object.assign({ reset: true }, pc.mock));
      await api(t.server, 'POST', '/__mock/reset').catch(() => {});
      await api(t.server, 'POST', '/__mock/biosauto', Object.assign({ reset: true }, pc.mock));
      await prep(t.server, einfach);
      try { return await fn(t); } finally { await closeMine(); await api(t.server, 'POST', '/__mock/biosauto', { reset: true }).catch(() => {}); }   // later tests find the default PC again
    }
    if (!pc.auto) return fn(t);
    const s = await startServer([], { keepMode: true, env: { VELOX_BIOS_FIXTURE: pc.bios, VELOX_BIOSAUTO_FIXTURE: pc.auto } });
    try {
      await prep(s, einfach);
      return await fn(Object.assign(Object.create(t), { server: s }));
    } finally { await closeMine(); stopServer(s); }
  }
  async function prep(server, einfach) {
    await api(server, 'POST', '/api/settings', { introMode: 'off', setup: { done: true }, advanced: einfach ? 'none' : 'all' });
    if (MOCK) await api(server, 'POST', '/__mock/hints', { reset: true, findings: [] });
    await api(server, 'POST', '/api/roadmap', { action: 'hide' });
  }
  const text = (page, sel) => page.textContent(sel).then(x => (x || '').replace(/\s+/g, ' ').trim());
  async function openBios(t) {
    const page = await openApp(t, '');
    await goPage(page, 'bios');
    return page;
  }
  /** 4.2.3: the update is a tab of its own in the area "BIOS" */
  async function openUpdate(t) {
    const page = await openApp(t, '');
    await goPage(page, 'bios-update');
    return page;
  }
  const calls = async (t) => MOCK ? (await api(t.server, 'GET', '/__mock/biosauto')).json.calls : [];

  // ------------------------------------------------------------------ BIOS settings
  test('BIOS-Automatik: Dell – Auswahl, EINE Sammelbestätigung, "wartet auf Neustart", Neustart und automatische Nachprüfung', async (t) => {
    await withPc(t, 'dell', async (tt) => {
      const page = await openBios(tt);
      await page.waitForSelector('[data-testid="bios-goals"] .ba-goal', { timeout: 60000 });
      assert(!/Dell-, HP- und Lenovo|ASUS, MSI/.test(await text(page, '[data-testid="bios-intro"]')), 'the hero does not repeat the vendor rule: ' + await text(page, '[data-testid="bios-intro"]'));
      assert(!/Bei ASUS, MSI, Gigabyte und ASRock|Nur bei Dell-, HP- und Lenovo-PCs/.test(await text(page, '.page-bios')), 'the vendor rule is said once, by the card, not as a second text');
      assert(/VELOX kann das für dich einstellen/.test(await text(page, '[data-testid="bios-settings"]')), 'card title');
      assert(/offizielle Schnittstelle von Dell/.test(await text(page, '[data-testid="bios-settings"]')), 'says it goes through the vendor interface');
      const goals = await page.$$eval('[data-testid="bios-goals"] .ba-goal', els => els.map(e => e.dataset.goal));
      assert(goals.length === 5 && goals.includes('secure-boot') && goals.includes('ram-profile'), 'five goals: ' + goals);
      assert(await page.$eval('[data-testid="bios-pending"]', e => e.hidden), 'nothing pending yet: the line is hidden');
      await shot(page, 'v4-bios-settings-1360');
      // untick one: the button counts
      assert(/5 Einstellungen setzen/.test(await text(page, '[data-testid="bios-apply"]')), 'button counts: ' + await text(page, '[data-testid="bios-apply"]'));
      await page.click('[data-testid="bios-goal-ram-profile"] >> xpath=ancestor::label[1]');
      assert(/4 Einstellungen setzen/.test(await text(page, '[data-testid="bios-apply"]')), 'button follows the ticks: ' + await text(page, '[data-testid="bios-apply"]'));
      await page.click('[data-testid="bios-apply"]');
      await page.waitForSelector('.layer .dialog [data-testid="bios-apply-confirm"]');
      const dlg = await text(page, '.layer .dialog');
      assert(/4 BIOS-Einstellungen setzen/.test(dlg) && /Secure Boot/.test(dlg) && /Neustart/.test(dlg), 'ONE confirmation listing the four goals: ' + dlg.slice(0, 160));
      assert(!(await page.$('.layer .dialog [data-testid="bios-pw"]')), 'no password field: this BIOS has no password');
      assert((await page.$$('.layer .dialog .ba-dlg-list > li')).length === 4, 'four rows in the dialog');
      await shot(page, 'v4-bios-confirm-1360');
      await page.click('.layer .dialog [data-testid="bios-apply-confirm"]');
      await page.waitForSelector('[data-testid="bios-applied"]', { timeout: 60000 });
      assert((await page.$$('[data-testid="bios-applied"] .ba-line.is-done')).length === 4, 'four lines "vorher -> nachher"');
      assert(/Disabled → Enabled|Aus → An|→/.test(await text(page, '[data-testid="bios-applied"]')), 'before and after are shown');
      // the status line
      await page.waitForSelector('[data-testid="bios-pending"]:not([hidden])', { timeout: 15000 });
      assert(/4 Änderungen warten auf den Neustart/.test(await text(page, '[data-testid="bios-pending-title"]')), 'status line: ' + await text(page, '[data-testid="bios-pending-title"]'));
      await page.$eval('[data-testid="bios-pending"]', e => e.scrollIntoView({ block: 'center' }));
      await page.waitForTimeout(300);
      await shot(page, 'v4-bios-pending-1360');
      if (MOCK) { const c = await calls(tt); assert(c.length === 1 && c[0].type === 'apply' && c[0].confirm === true && c[0].goals.length === 4 && !c[0].goals.includes('ram-profile'), 'one apply job with confirm and the four goals: ' + JSON.stringify(c)); }
      // restart (asks first), then VELOX re-reads the BIOS by itself
      await page.click('[data-testid="bios-restart"]');
      await page.waitForSelector('.layer .dialog [data-action="confirm"]');
      assert(/Neustart, kein Herunterfahren/.test(await text(page, '.layer .dialog')), 'restart dialog');
      await page.click('.layer .dialog [data-action="confirm"]');
      await page.waitForSelector('[data-testid="bios-recheck-lines"] .ba-line.is-done', { timeout: 60000 });
      assert((await page.$$('[data-testid="bios-recheck-lines"] .ba-line.is-done')).length === 4, 'after the restart all four are confirmed: ' + await text(page, '[data-testid="bios-pending"]'));
      assert(/Nach dem Neustart/.test(await text(page, '[data-testid="bios-pending-title"]')), 'title after the re-check: ' + await text(page, '[data-testid="bios-pending-title"]'));
      assert(!(await page.$('[data-testid="bios-restart"]')), 'no restart button once nothing waits');
      await shot(page, 'v4-bios-rechecked-1360');
      await page.click('[data-testid="bios-pending-hide"]');
      await page.waitForSelector('[data-testid="bios-pending"][hidden]', { state: 'attached', timeout: 5000 });
    });
  });

  test('BIOS-Automatik: Dell – "Rückgängig" setzt die alten Werte zurück und nimmt die Vormerkung weg', async (t) => {
    await withPc(t, 'dell', async (tt) => {
      const page = await openBios(tt);
      await page.waitForSelector('[data-testid="bios-goals"] .ba-goal', { timeout: 60000 });
      await page.click('[data-testid="bios-apply"]');
      await page.click('.layer .dialog [data-testid="bios-apply-confirm"]');
      await page.waitForSelector('[data-testid="bios-applied"]', { timeout: 60000 });
      await page.click('[data-testid="bios-revert"]');
      await page.waitForFunction(() => !document.querySelector('[data-testid="bios-applied"]'), null, { timeout: 60000 });
      await page.waitForFunction(() => /Zurückgesetzt/.test(document.getElementById('toasts').textContent), null, { timeout: 15000 });
      if (MOCK) assert((await calls(tt)).some(c => c.type === 'revert' && c.backupId), 'the revert job got the backup id');
      await page.waitForSelector('[data-testid="bios-pending"][hidden]', { state: 'attached', timeout: 15000 });
    });
  });

  test('BIOS-Automatik: HP – Passwortfeld nur wegen des BIOS-Passworts; ohne Passwort fragt VELOX noch einmal; nichts bleibt gespeichert', async (t) => {
    await withPc(t, 'hp', async (tt) => {
      const page = await openBios(tt);
      await page.waitForSelector('[data-testid="bios-goals"] .ba-goal', { timeout: 60000 });
      assert(/Passwort/.test(await text(page, '[data-testid="bios-settings"]')), 'says the BIOS has a password');
      await page.click('[data-testid="bios-apply"]');
      await page.waitForSelector('.layer .dialog [data-testid="bios-pw"]');
      assert(await page.$eval('.layer .dialog [data-testid="bios-pw"]', e => e.type === 'password' && e.autocomplete === 'off'), 'a real password field');
      // no password: the backend asks for it, VELOX asks again
      await page.click('.layer .dialog [data-testid="bios-apply-confirm"]');
      await page.waitForFunction(() => /falsch oder fehlt/.test((document.querySelector('.layer .dialog') || {}).textContent || ''), null, { timeout: 30000 });
      await page.fill('.layer .dialog [data-testid="bios-pw"]', 'omen-test-pw');
      await page.click('.layer .dialog [data-testid="bios-apply-confirm"]');
      await page.waitForSelector('[data-testid="bios-applied"]', { timeout: 60000 });
      assert((await page.$$('[data-testid="bios-applied"] .ba-line.is-done')).length >= 1, 'applied with the password');
      assert(!(await page.$('[data-testid="bios-pw"]')), 'the password field is gone');
      const stored = await page.evaluate(() => JSON.stringify(Object.assign({}, localStorage)) + JSON.stringify(Object.assign({}, sessionStorage)) + document.body.innerHTML);
      assert(!/omen-test-pw/.test(stored), 'the password is nowhere in the page or the browser storage');
      if (MOCK) { const c = await calls(tt); assert(c.length === 2 && !c[0].password && c[1].password === true, 'first without, then with a password (flag only): ' + JSON.stringify(c)); }
    });
  });

  test('BIOS-Automatik: ASUS/MSI/Gigabyte/ASRock – ehrlicher Satz (einmal) statt Knopf, kein Einstellungs-Job, Update nur über den Stick (nie von VELOX geflasht)', async (t) => {
    await withPc(t, 'asus', async (tt) => {
      const page = await openBios(tt);
      await page.waitForSelector('[data-testid="bios-plan"]:not([hidden]) .bp-item', { timeout: 60000 });
      const caps = (await api(tt.server, 'GET', '/api/bios/capabilities')).json;
      assert(caps.settingsWritable === false && caps.readOnlyText && caps.boardFlash === true, 'the backend says read-only, update over the stick: ' + JSON.stringify(caps));
      // 4.2.3: on a board VELOX cannot write to, the BIOS-Plan IS the way - no second card that only says "VELOX cannot set this here"
      assert(await page.$eval('[data-testid="bios-settings"]', e => e.hidden), 'no settings card on a read-only board with a plan');
      const whole = await text(page, '.page-bios');
      assert(whole.split('ändert im BIOS nichts selbst').length === 2, 'the honest sentence appears exactly once: ' + (whole.split('ändert im BIOS nichts selbst').length - 1));
      assert(!/Dell-, HP- und Lenovo-PCs setzt es/.test(whole), 'and not a second time in the hero');
      assert(!(await page.$('[data-testid="bios-apply"]')) && !(await page.$('[data-testid="bios-goals"]')), 'no apply button, no goal list');
      assert(await page.$eval('[data-testid="bios-pending"]', e => e.hidden), 'no pending line');
      // the update: one line on the check, the flow on its own tab
      await page.waitForSelector('[data-testid="bios-update-line"]:not([hidden])', { timeout: 90000 });
      // the line first says that VELOX is still looking, then names the version
      await page.waitForFunction(() => /3646/.test((document.querySelector('[data-testid="bios-update-line"]') || {}).textContent || ''), null, { timeout: 90000 }).catch(() => null);
      assert(/3646/.test(await text(page, '[data-testid="bios-update-line"]')), 'the update line names the new version: ' + await text(page, '[data-testid="bios-update-line"]'));
      await page.click('[data-testid="bios-update-link"]');
      await page.waitForSelector('.page[data-page="bios-update"]');
      // VELOX 4.1: the update is searched by itself here too (official source of the vendor); but VELOX never offers to FLASH a mainboard -
      // only the way over the stick (ui/js/pages/bios-flash.js, tests in bios-flash-tests.mjs), and the last press stays with the user
      await page.waitForSelector('[data-testid="bios-update-status"][data-status="update-available"]', { timeout: 90000 });
      assert(!(await page.$('[data-testid="bios-update-go"]')), 'no "Jetzt aktualisieren" on a board VELOX cannot flash');
      await page.waitForSelector('[data-testid="bios-flash"]', { timeout: 15000 });
      assert(/EZ Flash/.test(await text(page, '[data-testid="bios-flash"]')), 'names the vendor tool of the BIOS (EZ Flash)');
      if (MOCK) { const st = (await api(tt.server, 'GET', '/__mock/stats')).json; assert(!st.jobs['bios-settings'] && !st.jobs['bios-settings-apply'], 'no settings job ran on a read-only board: ' + JSON.stringify(st.jobs)); }
      await shot(page, 'v4-bios-readonly-1360');
    });
  });

  // ------------------------------------------------------------------ BIOS update
  test('BIOS-Update: Angebot mit Quelle, Änderungsliste, Prüfliste; "Jetzt aktualisieren" nur mit Warn-Dialog und Pflicht-Haken; danach Neustart und Prüfung', async (t) => {
    await withPc(t, 'dell-update', async (tt) => {
      const page = await openUpdate(tt);
      await page.waitForSelector('[data-testid="bios-update-status"][data-status="update-available"]', { timeout: 90000 });
      assert(/1\.26\.1/.test(await text(page, '[data-testid="bios-update-latest"]')), 'new version: ' + await text(page, '[data-testid="bios-update-latest"]'));
      assert(/Quelle: .*Dell/i.test(await text(page, '[data-testid="bios-update"]')), 'names the official source');
      assert((await page.$$('[data-testid="bios-changelog"] li')).length >= 1, 'plain-language change list');
      const checks = await page.$$eval('[data-testid="bios-checks"] .ba-check', els => els.map(e => e.dataset.check + ':' + e.dataset.state));
      assert(checks.length >= 5 && checks.some(c => c.startsWith('bitlocker')) && checks.some(c => c.startsWith('games')), 'check list: ' + checks);
      assert(await page.$eval('[data-testid="bios-method"]', e => e.dataset.kind === 'dell-dup'), 'the official Dell package is the method');
      const go = '[data-testid="bios-update-go"]';
      await page.waitForSelector(go, { timeout: 30000 });   // VELOX 4.1: the button appears once Claude Code is known to be ready (core/AiGate.ps1)
      assert(await page.$eval(go, e => !e.disabled), 'all checks passed: the button is on');
      await page.$eval('[data-testid="bios-update"]', e => e.scrollIntoView({ block: 'start' }));
      await shot(page, 'v4-bios-update-1360');
      await page.click(go);
      await page.waitForSelector('.layer .dialog [data-testid="bios-update-confirm"]');
      const dlg = await text(page, '.layer .dialog');
      assert(/Stromausfall|Strom|Netzteil/i.test(dlg) && /1\.26\.1/.test(dlg), 'the warning names the risk and the versions: ' + dlg.slice(0, 200));
      assert(await page.$eval('.layer .dialog [data-testid="bios-update-confirm"]', e => e.disabled), 'cannot confirm without the tick');
      await shot(page, 'v4-bios-update-warning-1360');
      await page.click('.layer .dialog [data-testid="bios-update-ack"] >> xpath=ancestor::label[1]');
      assert(await page.$eval('.layer .dialog [data-testid="bios-update-confirm"]', e => !e.disabled), 'the tick enables it');
      await page.click('.layer .dialog [data-testid="bios-update-confirm"]');
      await page.waitForSelector('[data-testid="bios-update-done"]', { timeout: 90000 });
      if (MOCK) { const c = await calls(tt); assert(c.some(x => x.type === 'update' && x.confirm && x.acknowledged && x.token), 'confirm + acknowledged + the offer token were sent: ' + JSON.stringify(c)); }
      await page.waitForSelector('[data-testid="bios-pending"]:not([hidden])');
      assert(/BIOS-Update/.test(await text(page, '[data-testid="bios-pending"]')), 'the status line mentions the update');
      await shot(page, 'v4-bios-update-prepared-1360');
      await page.click('[data-testid="bios-update-restart"]');
      await page.waitForSelector('.layer .dialog [data-action="confirm"]');
      await page.click('.layer .dialog [data-action="confirm"]');
      await page.waitForSelector('[data-testid="bios-recheck-lines"] .ba-line.is-done', { timeout: 90000 });
      assert(/BIOS-Update erfolgreich/.test(await text(page, '[data-testid="bios-recheck-lines"]')), 'verified after the restart: ' + await text(page, '[data-testid="bios-recheck-lines"]'));
      await shot(page, 'v4-bios-update-verified-1360');
    });
  });

  test('BIOS-Update: eine nicht bestandene Prüfung sperrt den Knopf und sagt warum (Laptop am Akku)', async (t) => {
    if (!MOCK) return;   // the blocked state needs the battery to be low: the backend test (BiosAuto.Tests.ps1) covers it, the mock plays its output
    await withPc(t, 'dell', async (tt) => {
      await api(tt.server, 'POST', '/__mock/biosauto', { update: 'lenovo-blocked' });
      const page = await openUpdate(tt);
      await page.waitForSelector('[data-testid="bios-update-status"][data-status="update-available"]', { timeout: 60000 });
      assert(await page.$eval('[data-testid="bios-update-go"]', e => e.disabled), 'the button is off');
      assert(/Noch nicht/.test(await text(page, '[data-testid="bios-update-blockers"]')) && /Akku|Netzteil/.test(await text(page, '[data-testid="bios-update-blockers"]')), 'says why: ' + await text(page, '[data-testid="bios-update-blockers"]'));
      assert((await page.$$('[data-testid="bios-checks"] .ba-check.is-fail')).length >= 2, 'the failed checks are marked');
      await page.click('[data-testid="bios-update-go"]', { force: true, timeout: 1500 }).catch(() => {});
      assert(!(await page.$('.layer .dialog')), 'no dialog opens from a disabled button');
      await page.$eval('[data-testid="bios-update"]', e => e.scrollIntoView({ block: 'start' }));
      await shot(page, 'v4-bios-update-blocked-1360');
    });
  });

  test('BIOS-Automatik: auch in der einfachen Ansicht – kein technischer Text, dieselben Knöpfe, Erweitert zeigt die Schnittstelle', async (t) => {
    await withPc(t, 'dell', async (tt) => {
      const page = await openBios(tt);
      // VELOX 4.2.3: with Claude Code ready the goals stand ONCE, in "Alles vorbereiten" - the settings card does not list them a second time
      await page.waitForSelector('[data-testid="oc-card"]:not([hidden]) .oc-goal', { timeout: 60000 });
      assert(await page.$eval('[data-testid="bios-settings"]', e => e.hidden || !e.getClientRects().length), 'no second list of the same goals');
      assert(!(await page.$('.ba-attr')) && !(await page.$('.ba-fine code')), 'no attribute names in the simple view');
      assert(!(await page.$('[data-testid="bios-update-tech"]')), 'no hashes in the simple view');
      await shot(page, 'v4-bios-einfach-1360');
    }, { einfach: true });
    await withPc(t, 'dell', async (tt) => {
      const page = await openBios(tt);
      await page.waitForSelector('[data-testid="bios-goals"] .ba-goal', { timeout: 60000 });
      assert((await page.$$('.ba-attr')).length >= 1, 'Erweitert: the BIOS attribute names show');
      assert(/Schnittstelle:/.test(await text(page, '[data-testid="bios-settings"]')), 'Erweitert: the interface is named');
    });
  });

  // ------------------------------------------------------------------ PC-Doktor
  test('PC-Doktor: EINE Kopfzahl (der PC-Score im Kopf), Details nur mit Erweitert', async (t) => {
    const page = await openApp(t, 'doctor');
    await page.waitForSelector('.page-doctor [data-testid="doctor-top"]', { timeout: 60000 });
    await page.waitForFunction(() => { const e = document.querySelector('.dr-hero [data-testid="score-value"]'); return !!e && !e._cu && /^\d+$/.test(e.textContent.trim()); }, null, { timeout: 30000 });
    assert((await page.$$('[data-testid="score-value"]')).length === 1, 'exactly one headline number');
    assert(await page.$('.dr-hero .sc-num') && await page.$('.dr-hero [data-testid="doctor-headline"]'), 'number and sentence in one hero');
    assert(await page.$('[data-testid="score-card"] [data-testid="score-components"]'), 'Erweitert: what the number is made of');
    await shot(page, 'v4-doctor-hero-1360');
  });

  test('PC-Doktor: einfache Ansicht – Kopfzahl ja, Aufschlüsselung hinter "Erweitert"', async (t) => {
    const page = await openApp(t, 'doctor');
    await page.waitForSelector('.page-doctor [data-testid="doctor-top"]', { timeout: 60000 });
    await page.waitForFunction(() => { const e = document.querySelector('.dr-hero [data-testid="score-value"]'); return !!e && /^\d+$/.test(e.textContent.trim()); }, null, { timeout: 30000 });
    assert(!(await page.$('[data-testid="score-card"]')), 'no component list in the simple view');
    assert(await page.$('[data-testid="doctor-more"] [data-testid="more-control"]'), 'a link to Erweitert');
    await page.click('[data-testid="doctor-more"] [data-testid="more-control"]');
    await page.waitForSelector('[data-testid="score-card"] [data-testid="score-components"]', { timeout: 15000 });
    assert((await page.$$('[data-testid="score-value"]')).length === 1, 'still exactly one headline number');
  }, { einfach: true });

  test('PC-Doktor: die Bereiche links füllen sich aus job.partial (fertig = Note, sonst „Prüft …“, rechts ein Platzhalter); beim Öffnen "quick", auf dem Knopf "full"', async (t) => {
    if (!MOCK) return;   // the pace of the scan can only be slowed in the mock; the real shape of job.partial is tested by Doctor.Tests.ps1 and tempo-tests
    await api(t.server, 'POST', '/__mock/reset');
    await prep(t.server, false);
    await api(t.server, 'POST', '/__mock/doctor', { fixture: 'sick', slowMs: 450 });
    // not openApp(): that waits until VELOX is idle, i.e. until the scan is over - this test watches it run
    const bctx = await t.browser.newContext({ viewport: { width: 1360, height: 880 } });
    t.contexts.push(bctx);
    const page = await bctx.newPage();
    t.watch(page);
    await page.goto(t.server.url + '#/doctor');
    await page.waitForSelector('[data-testid="doctor-scanning"]', { timeout: 30000 });
    // at one moment some areas are finished and others still wait: they come one by one, not all at the end
    await page.waitForFunction(() => document.querySelectorAll('.dr-tab[data-state="done"]').length >= 1 && document.querySelectorAll('.dr-tab[data-state="pending"]').length >= 1, null, { timeout: 20000, polling: 50 });
    const mid = await page.$$eval('.dr-tab[data-state]', els => els.map(e => e.dataset.area + ':' + e.dataset.state));
    assert(mid.length === 7 && mid.some(x => x.endsWith(':done')) && mid.some(x => x.endsWith(':pending')), 'partial areas: ' + mid);
    assert(await page.$('.dr-tab[data-state="done"] .dr-dot') && await page.$('.dr-tab[data-state="pending"] .dr-dot-wait'), 'a grade dot where it is in, a spinner where it is still pending');
    assert(await page.$('[data-testid="doctor-scanning"] [class*="skel"]'), 'a skeleton on the right while it runs');
    assert((await page.$$('.dr-area-card')).length === 0, 'no second set of area tiles next to the list');
    assert(/Untersuchung läuft/.test(await text(page, '[data-testid="doctor-headline"]')), 'headline says it is running: ' + await text(page, '[data-testid="doctor-headline"]'));
    await shot(page, 'v4-doctor-partial-1360');
    await page.waitForSelector('[data-testid="doctor-top"]', { timeout: 60000 });
    await page.waitForFunction(() => !document.querySelector('[data-testid="doctor-progress"]:not([hidden])'), null, { timeout: 30000 });
    let scans = (await api(t.server, 'GET', '/api/doctor/scans')).json.scans;
    assert(scans.length === 1 && scans[0].mode === 'quick', 'opening the page runs a quick scan: ' + JSON.stringify(scans));
    await api(t.server, 'POST', '/__mock/doctor', { slowMs: 0 });
    await page.click('[data-testid="doctor-scan"]');
    await page.waitForFunction(() => !document.querySelector('[data-testid="doctor-progress"]:not([hidden])'), null, { timeout: 30000 });
    scans = (await api(t.server, 'GET', '/api/doctor/scans')).json.scans;
    assert(scans.length === 2 && scans[1].mode === 'full', 'the button runs the full scan: ' + JSON.stringify(scans));
  });

  // ------------------------------------------------------------------ Speicher-Analyse bei Aufräumen
  test('Speicher-Analyse: gehört zu "Aufräumen" – Karte, Messung, Karte der Ordner, Sprung zur Reinigung', async (t) => {
    const page = await openApp(t, '');
    await goPage(page, 'cleanup');
    await page.waitForSelector('[data-testid="space-card"]', { timeout: 30000 });
    assert(/Wohin ist der Speicher verschwunden/.test(await text(page, '[data-testid="space-card"]')), 'the card is on the cleanup page');
    assert(!(await page.$('[data-testid="doctor-space-run"]')), 'and no longer on the Doktor');
    await page.click('[data-testid="space-run"]');
    await page.waitForSelector('[data-testid="space-treemap"] .dr-tm-box', { timeout: 90000 });
    assert((await page.$$('[data-testid="space-list"] > *')).length >= 3, 'the list of folders');
    await shot(page, 'v4-space-on-cleanup-1360');
    // a folder opens inside the map, the breadcrumb goes back
    const drill = await page.$('[data-testid="space-list"] .dr-sl-name.is-link');
    if (drill) {
      await drill.click();
      await page.waitForFunction(() => document.querySelectorAll('.dr-crumb').length >= 2, null, { timeout: 5000 });
      await page.click('.dr-crumb:first-child');
    }
    // the cleanable part points back up to the reinigung of the same page
    if (await page.$('[data-testid="space-to-clean"]')) {
      await page.click('[data-testid="space-to-clean"]');
      await page.waitForTimeout(400);
    }
    // the Doktor never starts the job
    if (MOCK) { const st = (await api(t.server, 'GET', '/__mock/stats')).json; assert(st.jobs['doctor-space'] === 1, 'one doctor-space job: ' + JSON.stringify(st.jobs)); }
    // coming back: the last result is there at once
    await goPage(page, 'doctor');
    await goPage(page, 'cleanup');
    await page.waitForSelector('[data-testid="space-treemap"] .dr-tm-box', { timeout: 15000 });
  });

  test('PC-Doktor: ein Befund zur Speicher-Analyse führt zu "Aufräumen" (kein Reiter mehr)', async (t) => {
    const page = await openApp(t, 'doctor');
    await page.waitForSelector('.page-doctor [data-testid="doctor-top"]', { timeout: 60000 });
    assert((await page.$$('.dr-tab[data-area="space"]')).length === 0, 'no space tab');
    assert((await page.$$('[data-testid="doctor-rail"] .dr-tab:not([data-area="overview"])')).length === 7, 'seven areas, shown once (the list on the left)');
    assert((await page.$$('.dr-area-card')).length === 0 && !/Alle Bereiche/.test(await text(page, '.page-doctor')), 'not a second time as tiles');
  });
}
