// UI end-to-end tests of VELOX 4.1 (H1): BIOS-Update über den USB-Stick (ASUS / MSI / Gigabyte / ASRock) und der BIOS-Plan.
//   - the update card shows ONE pattern for every vendor: Jetzt -> Neu, Quelle, Weg (USB-Stick / Hersteller-Programm), the big steps 1-2-3, ONE main button,
//     the honest sentence that the last press in the BIOS stays with the user; only a removable stick can be chosen; ONE warning that everything on it is erased;
//   - the vendor says no to automatic readers (MSI: 403): "kann ich gerade nicht prüfen" + support link + the way over the download folder;
//   - the BIOS plan: ALL goals in ONE list with the menu path of the vendor, ticks, risky fine-tuning only behind "Erweitert" and never preselected,
//     "Neustart ins BIOS" with the ticked goals remembered, print view, phone, the automatic re-check afterwards.
// Registered from run-ui-tests.mjs (registerBiosFlash). --mock plays the backend's own output (tests/ui/biosflash-sample.json); --real starts one simulate
// server per fake PC (tests/fixtures/bios + biosauto), so nothing is shared and nothing is ever flashed or formatted.
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';

export function registerBiosFlash(H) {
  const { test, assert, openApp, goPage, shot, overflow, api, startServer, stopServer, MODE } = H;
  const MOCK = MODE === 'mock';

  const PCS = {
    asus: { bios: 'asus-5800x3d', auto: 'asus-update', mock: { scenario: 'asus', update: 'asus' } },
    msi: { bios: 'msi-b650-pcie-low', auto: 'msi-update', mock: { scenario: 'msi', update: 'msi' } },
    'msi-blocked': { bios: 'msi-7800x3d', auto: 'msi-blocked', mock: { scenario: 'msi-blocked', update: 'msi-blocked' } },
    // 4.2.3: the update is there, but the vendor says no to VELOX's own download of the file
    'asus-refused': { bios: 'asus-5800x3d', auto: 'asus-refused', mock: { scenario: 'asus', update: 'asus', refuse: true } }
  };

  /** fn(tt) with the test context pointed at the fake PC `name` (a server of its own in --real). setup(server) runs before the page opens. */
  // cc: false = this PC without Claude Code (the free BIOS-Plan path: with Claude Code ready, "Alles vorbereiten" is the one main action instead)
  const noCliPath = (process.env.PATH || '').split(path.delimiter).filter(p => p && !fs.existsSync(path.join(p, 'claude')) && !fs.existsSync(path.join(p, 'claude.cmd'))).join(path.delimiter);
  async function withPc(t, name, fn, { einfach = false, setup, cc = true } = {}) {
    const n0 = t.contexts.length;
    const closeMine = async () => { for (const c of t.contexts.splice(n0)) { try { await c.close(); } catch { /* closed */ } } };
    const pc = PCS[name];
    if (MOCK) {
      await api(t.server, 'POST', '/__mock/biosauto', Object.assign({ reset: true }, pc.mock));
      await api(t.server, 'POST', '/__mock/reset').catch(() => {});
      await api(t.server, 'POST', '/__mock/biosauto', Object.assign({ reset: true }, pc.mock));
      await prep(t.server, einfach);
      if (!cc) await api(t.server, 'POST', '/__mock/ai', { claudeCode: 'missing' });
      try { return await fn(t); } finally { await closeMine(); await api(t.server, 'POST', '/__mock/biosauto', { reset: true }).catch(() => {}); if (!cc) await api(t.server, 'POST', '/__mock/ai', { claudeCode: 'ready' }).catch(() => {}); }
    }
    const s = await startServer([], { keepMode: true, env: Object.assign({ VELOX_BIOS_FIXTURE: pc.bios, VELOX_BIOSAUTO_FIXTURE: pc.auto }, cc ? {} : { PATH: noCliPath, VELOX_CLAUDE_CLI: '' }) });
    try {
      await prep(s, einfach);
      if (setup) await setup(s);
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
  /** 4.2.3: the update has its own tab in the area "BIOS" */
  async function openUpdate(t) {
    const page = await openApp(t, '');
    await goPage(page, 'bios-update');
    return page;
  }
  const calls = async (t) => MOCK ? (await api(t.server, 'GET', '/__mock/biosauto')).json.calls : [];
  const FLASH = '[data-testid="bios-flash"]';

  // ------------------------------------------------------------------ the update card: ONE pattern
  test('BIOS-Update (ASUS): derselbe Aufbau für jeden Hersteller – Jetzt → Neu, Quelle, Weg, drei Schritte, EIN Hauptknopf, ehrlicher Satz; nur der Wechsel-Stick ist wählbar', async (t) => {
    await withPc(t, 'asus', async (tt) => {
      const page = await openUpdate(tt);
      await page.waitForSelector(FLASH, { timeout: 90000 });
      assert(await page.$eval('[data-testid="bios-update-status"]', e => e.dataset.status === 'update-available'), 'update available');
      assert(/2803/.test(await text(page, '[data-testid="bios-update"] .ba-versions')) && /3646/.test(await text(page, '[data-testid="bios-update-latest"]')), 'Jetzt → Neu: ' + await text(page, '[data-testid="bios-update"] .ba-versions'));
      assert(/ASUS Support/.test(await text(page, '[data-testid="bios-update"]')), 'names the source');
      assert(!(await page.$('[data-testid="bios-update-go"]')), 'no "Jetzt aktualisieren": VELOX never flashes a mainboard');
      // the ways: stick (recommended) or the vendor program (Armoury Crate is installed on this fake PC)
      const ways = await page.$$eval('[data-testid="bios-ways"] .seg-btn', els => els.map(e => e.dataset.value + ':' + e.textContent.trim()));
      assert(ways.length === 2 && /usb:USB-Stick \(empfohlen\)/.test(ways[0]) && /tool:Hersteller-Programm/.test(ways[1]), 'two ways: ' + ways);
      // the three big steps - VELOX, VELOX, you
      const steps = await page.$$eval('[data-testid="bios-flash-steps"] .bf-step', els => els.map(e => e.dataset.n + e.dataset.who));
      assert(steps.join(',') === '1velox,2velox,3you', 'steps 1-2-3: ' + steps);
      assert(/EZ Flash 3/.test(await text(page, '[data-testid="bios-flash-steps"] .bf-step[data-n="3"]')), 'step 3 names the vendor tool');
      assert(/bewusst bei dir/.test(await text(page, '[data-testid="bios-flash-honest"]')) && /flasht nie selbst/.test(await text(page, '[data-testid="bios-flash-honest"]')), 'the honest sentence');
      // sticks: only removable ones; the system drive and the fixed disk are not there at all, the 64 GB stick has its reason
      const drives = await page.$$eval('[data-testid="bios-sticks"] .bf-item', els => els.map(e => e.dataset.drive + ':' + e.dataset.eligible));
      assert(drives.join(',') === 'E::true,F::false', 'only the removable drives: ' + drives);
      assert(/32 GB/.test(await text(page, '.bf-item[data-drive="F:"]')), 'the big stick says why not');
      assert(await page.$eval('[data-testid="bios-stick-E"]', e => e.checked), 'the one usable stick is preselected');
      assert(await page.$eval('[data-testid="bios-stick-F"]', e => e.disabled), 'the 64 GB stick cannot be chosen');
      assert(await page.$eval('[data-testid="bios-flash-go"]', e => !e.disabled), 'the main button is ready');
      assert(/Ist jetzt ein guter Zeitpunkt/.test(await text(page, FLASH)) && (await page.$$('[data-testid="bios-checks"] .ba-check')).length >= 4, 'the safety checks are part of it');
      assert(/Falls etwas schiefgeht/.test(await text(page, '[data-testid="bios-rescue"]')) && /FlashBack/.test(await text(page, '[data-testid="bios-rescue"]')), 'rescue hint');
      await page.$eval('[data-testid="bios-update"]', e => e.scrollIntoView({ block: 'start' }));
      await page.waitForTimeout(250);
      await shot(page, 'v41-bios-flash-1360');
      if (MOCK) assert((await calls(tt)).length === 0, 'looking changes nothing');
    });
  });

  test('BIOS-Update (ASUS): Stick vorbereiten – EINE Warnung mit Laufwerk, Name, Größe und Pflicht-Haken; Abbrechen startet nichts; danach drei Tasten im BIOS, „Neustart ins BIOS“, Nachprüfung', async (t) => {
    await withPc(t, 'asus', async (tt) => {
      const page = await openUpdate(tt);
      await page.waitForSelector(FLASH, { timeout: 90000 });
      // cancel: nothing happens
      await page.click('[data-testid="bios-flash-go"]');
      await page.waitForSelector('.layer .dialog [data-testid="bios-stick-confirm"]');
      const sum = await text(page, '[data-testid="bios-stick-summary"]');
      assert(/E:/.test(sum) && /SANDISK/.test(sum) && /14[.,]8 GB/.test(sum), 'the dialog names letter, name and size: ' + sum);
      assert(/gelöscht/.test(await text(page, '.layer .dialog')) && /FAT32/.test(await text(page, '.layer .dialog')), 'says that everything is erased (FAT32)');
      assert(await page.$eval('.layer .dialog [data-testid="bios-stick-confirm"]', e => e.disabled), 'the confirm button needs the tick');
      await shot(page, 'v41-bios-stick-confirm-1360');
      await page.click('.layer .dialog [data-action="cancel"]');
      await page.waitForSelector('.layer .dialog', { state: 'detached', timeout: 5000 }).catch(() => {});
      // the file is already fetched (VELOX's own honest download, harmless) - but cancel erases and copies nothing
      if (MOCK) assert((await calls(tt)).filter(x => x.type !== 'fetch').length === 0, 'cancel starts nothing: ' + JSON.stringify(await calls(tt)));
      assert(!(await page.$(FLASH + ' [data-testid="bios-stick-done"]')), 'nothing prepared');
      // do it
      await page.click('[data-testid="bios-flash-go"]');
      await page.waitForSelector('.layer .dialog [data-testid="bios-stick-ack"]');
      await page.click('.layer .dialog [data-testid="bios-stick-ack"] >> xpath=ancestor::label[1]');
      assert(await page.$eval('.layer .dialog [data-testid="bios-stick-confirm"]', e => !e.disabled), 'the tick frees the button');
      await page.click('.layer .dialog [data-testid="bios-stick-confirm"]');
      await page.waitForSelector('[data-testid="bios-stick-done"]', { timeout: 90000 });
      assert(/ist fertig/.test(await text(page, '[data-testid="bios-stick-done"]')) && /ROG-STRIX-B550-F-GAMING-ASUS-3646\.CAP/.test(await text(page, '[data-testid="bios-stick-done"]')), 'done: ' + await text(page, '[data-testid="bios-stick-done"]'));
      const keys = await page.$$eval('[data-testid="bios-flash-keys"] li', els => els.map(e => e.textContent));
      assert(keys.length === 3 && /F7/.test(keys[1]) && /EZ Flash 3/.test(keys[1]), 'the exact keys in the BIOS: ' + keys.join(' | '));
      assert(!(await page.$('[data-testid="bios-flash-go"]')), 'the main button is gone, the next one is "Neustart ins BIOS"');
      if (MOCK) {
        const all = await calls(tt);
        const f = all.filter(x => x.type === 'fetch');
        assert(f.length === 1 && f[0].token, 'VELOX downloaded the file itself first, once, with the token of the offer: ' + JSON.stringify(f));
        const c = all.filter(x => x.type === 'stick');
        assert(c.length === 1 && c[0].drive === 'E:' && c[0].serial === 'A1B2C3D4' && c[0].source === 'downloads' && /bios-files/.test(c[0].downloadPath || '') && c[0].target === 'bios' && c[0].confirm === true && c[0].acknowledged === true, 'one prepare call with the stick, the serial, both confirmations and the file VELOX fetched: ' + JSON.stringify(c));
        assert(all.indexOf(f[0]) < all.indexOf(c[0]), 'the download comes before the stick is erased');
      }
      // the status line: a stick waits for the flash in the BIOS - not for a normal restart
      await page.waitForSelector('[data-testid="bios-pending"]:not([hidden])', { timeout: 15000 });
      assert(/jetzt im BIOS flashen/.test(await text(page, '[data-testid="bios-pending-title"]')), 'status line: ' + await text(page, '[data-testid="bios-pending-title"]'));
      assert(!(await page.$('[data-testid="bios-restart"]')) && !!(await page.$('[data-testid="bios-pending-bios-reboot"]')), 'the line offers "Neustart ins BIOS", not a plain restart');
      await page.$eval('[data-testid="bios-stick-done"]', e => e.scrollIntoView({ block: 'center' }));
      await page.waitForTimeout(250);
      await shot(page, 'v41-bios-stick-done-1360');
      // restart into the BIOS (the dialog repeats the keys)
      await page.click('[data-testid="bios-flash-reboot"]');
      await page.waitForSelector('.layer .dialog [data-testid="bios-flash-reboot-confirm"]');
      assert(/EZ Flash 3/.test(await text(page, '.layer .dialog')), 'the dialog names the keys');
      await page.click('.layer .dialog [data-testid="bios-flash-reboot-confirm"]');
      if (MOCK) { await page.waitForTimeout(800); assert((await api(tt.server, 'GET', '/__mock/stats')).json.biosReboots.length === 1, 'one restart into the BIOS'); }
      // after the flash (mock: flashed; real: only restarted, nothing flashed): in the Testmodus the restart is only logged, so the page tells the
      // re-check "the PC was restarted" - exactly what it does by itself after a real restart
      await page.waitForSelector('[data-testid="bios-recheck-lines"] .ba-line', { timeout: 90000 });
      const line = await text(page, '[data-testid="bios-recheck-lines"]');
      if (MOCK) assert(/BIOS-Update erfolgreich: jetzt Version 3646 \(vorher 2803\)/.test(line), 'verified after the flash: ' + line);
      else assert(/noch Version 2803/.test(line) && /nicht eingespielt/.test(line), 'real fake PC: restarted but never flashed -> honest "nicht eingespielt": ' + line);
      const page2 = page;
      await shot(page2, 'v41-bios-update-verified-1360');
    });
  });

  test('BIOS-Update (ASUS): Hersteller-Programm (Armoury Crate) wird nur geöffnet; Erweitert: Flashback mit dem Dateinamen, den ASUS verlangt', async (t) => {
    await withPc(t, 'asus', async (tt) => {
      const page = await openUpdate(tt);
      await page.waitForSelector(FLASH, { timeout: 90000 });
      // Weg A
      await page.click('[data-testid="bios-ways"] .seg-btn[data-value="tool"]');
      await page.waitForSelector('[data-testid="bios-tools"]');
      assert(/Armoury Crate/.test(await text(page, '[data-testid="bios-tools"]')) && /installiert/.test(await text(page, '.bf-tool[data-tool="armoury-crate"]')), 'the program is detected');
      assert(/Wo klicken/.test(await text(page, '.bf-tool[data-tool="armoury-crate"]')), 'says where to click');
      assert(/flasht nie selbst/.test(await text(page, '[data-testid="bios-flash-honest"]')), 'honest here too');
      await page.click('[data-testid="bios-tool-open-armoury-crate"]');
      await page.waitForFunction(() => /Armoury Crate ist geöffnet/.test(document.getElementById('toasts').textContent), null, { timeout: 15000 });
      if (MOCK) assert((await calls(tt)).some(c => c.type === 'tool' && c.tool === 'armoury-crate'), 'the open job ran');
      // back to the stick; Erweitert: Flashback
      await page.click('[data-testid="bios-ways"] .seg-btn[data-value="usb"]');
      await page.waitForSelector('[data-testid="bios-flash-adv"]');
      assert(/RSB550FG\.CAP/.test(await text(page, '[data-testid="bios-flash-adv"]')), 'the file name of the flashback comes from ASUS: ' + await text(page, '[data-testid="bios-flash-adv"]'));
      assert(/SHA256/.test(await text(page, '[data-testid="bios-flash-file"]')), 'checksum named in Erweitert');
      await page.click('[data-testid="bios-target-flashback"] >> xpath=ancestor::label[1]');
      await page.click('[data-testid="bios-flash-go"]');
      await page.waitForSelector('.layer .dialog [data-testid="bios-stick-ack"]');
      assert(/RSB550FG\.CAP/.test(await text(page, '.layer .dialog')), 'the dialog names the renamed file');
      await page.click('.layer .dialog [data-testid="bios-stick-ack"] >> xpath=ancestor::label[1]');
      await page.click('.layer .dialog [data-testid="bios-stick-confirm"]');
      await page.waitForSelector('[data-testid="bios-stick-done"]', { timeout: 90000 });
      assert(/RSB550FG\.CAP/.test(await text(page, '[data-testid="bios-stick-done"]')), 'prepared for the flashback button');
      assert((await page.$$('[data-testid="bios-flash-keys"] li')).length === 3 && /FlashBack/i.test(await text(page, '[data-testid="bios-stick-done"]')), 'the flashback steps');
      assert(!(await page.$('[data-testid="bios-flash-reboot"]')), 'the flashback button needs no restart into the BIOS');
      if (MOCK) assert((await calls(tt)).some(c => c.type === 'stick' && c.target === 'flashback'), 'target flashback sent');
    });
  });

  test('BIOS-Update (ASUS, Einfach): nur Schritte und ein Knopf – kein Erweitert-Teil, keine Prüfsummen', async (t) => {
    await withPc(t, 'asus', async (tt) => {
      const page = await openUpdate(tt);
      await page.waitForSelector(FLASH, { timeout: 90000 });
      assert(!(await page.$('[data-testid="bios-flash-adv"]')) && !(await page.$('[data-testid="bios-flash-file"]')), 'no Erweitert part in the simple view');
      assert(!!(await page.$('[data-testid="bios-flash-go"]')) && (await page.$$('[data-testid="bios-flash-steps"] .bf-step')).length === 3, 'steps and the one button');
      assert(!/SHA|Prüfsumme|https:/.test(await text(page, FLASH)), 'no technical text: ' + (await text(page, FLASH)).slice(0, 200));
      for (const vp of [{ width: 1360, height: 880 }, { width: 900, height: 600 }]) {
        await page.setViewportSize(vp);
        await page.waitForTimeout(250);
        const o = await overflow(page);
        assert(o.doc <= 1 && o.main <= 1 && o.offenders.length === 0, 'no horizontal overflow at ' + vp.width + ': ' + JSON.stringify(o));
      }
      await shot(page, 'v41-bios-flash-einfach-900');
    }, { einfach: true });
  });

  // ------------------------------------------------------------------ the vendor says no to automatic readers
  test('BIOS-Update (MSI, Hersteller weist VELOX ab): „kann ich gerade nicht prüfen“, Support-Link, der Weg über den Download-Ordner – kein Absturz, nichts umgangen', async (t) => {
    const mkZip = (s) => {
      const dir = path.join(s.dataRoot, 'Downloads'); fs.mkdirSync(dir, { recursive: true });
      execFileSync('python3', ['-I', '-c', 'import zipfile,sys\nz=zipfile.ZipFile(sys.argv[1],"w",zipfile.ZIP_DEFLATED)\nz.writestr("E7D75AMS.K10",bytes(range(256))*16)\nz.writestr("Readme.txt","x")\nz.close()', path.join(dir, '7D75vK1.zip')]);
    };
    await withPc(t, 'msi-blocked', async (tt) => {
      const page = await openUpdate(tt);
      await page.waitForSelector(FLASH + '[data-found="false"]', { timeout: 90000 });
      assert(await page.$eval('[data-testid="bios-update-status"]', e => e.dataset.status === 'unknown'), 'status unknown (not "manual", not an error)');
      const whole = await text(page, '[data-testid="bios-update"]');
      assert(/Bot-Schutz/.test(whole) && /kein Fehler an deinem PC/.test(whole), 'honest reason: ' + whole.slice(0, 300));
      assert(/^https:\/\//.test(await page.$eval('[data-testid="bios-support-link"]', e => e.href)), 'the official support link');
      assert(/Download-Ordner/.test(await text(page, '[data-testid="bios-fallback"]')), 'the download folder way');
      assert(!(await page.$('[data-testid="bios-update-go"]')), 'nothing VELOX could start');
      assert(!/neu lesen|neu einlesen/i.test(await text(page, FLASH)), '4.2.3: no "neu lesen" buttons - VELOX watches by itself');
      // the file the user downloaded in the browser
      await page.waitForSelector('[data-testid="bios-downloads"] .bf-item[data-fits="true"]', { timeout: 15000 });
      assert(/7D75vK1\.zip/.test(await text(page, '[data-testid="bios-downloads"]')), 'found in the download folder');
      const fits = await page.$eval('[data-testid="bios-download-0"]', e => e.checked);
      assert(fits, 'the one fitting file is preselected');
      assert(await page.$eval('[data-testid="bios-flash-go"]', e => !e.disabled), 'main button ready');
      await page.click('[data-testid="bios-flash-go"]');
      await page.waitForSelector('.layer .dialog [data-testid="bios-stick-ack"]');
      assert(/aus deinem Download-Ordner/.test(await text(page, '.layer .dialog')), 'says the file comes from the download folder');
      await page.click('.layer .dialog [data-testid="bios-stick-ack"] >> xpath=ancestor::label[1]');
      await page.click('.layer .dialog [data-testid="bios-stick-confirm"]');
      await page.waitForSelector('[data-testid="bios-stick-done"]', { timeout: 90000 });
      assert(/E7D75AMS\.K10/.test(await text(page, '[data-testid="bios-stick-done"]')) && /M-FLASH/.test(await text(page, '[data-testid="bios-stick-done"]')), 'prepared with the file of the user: ' + await text(page, '[data-testid="bios-stick-done"]'));
      if (MOCK) { const c = (await calls(tt)).filter(x => x.type === 'stick'); assert(c.length === 1 && c[0].source === 'downloads' && c[0].downloadPath, 'source downloads: ' + JSON.stringify(c)); }
      await shot(page, 'v41-bios-blocked-1360');
    }, { setup: async (s) => mkZip(s) });
  });

  // ------------------------------------------------------------------ 4.2.3: the vendor refuses VELOX's own download -> ONE click on the vendor's page, VELOX picks the file up by itself
  test('BIOS-Update (Hersteller verweigert den Download): VELOX versucht es ehrlich, öffnet die BIOS-Seite, sagt den einen Klick – findet die Datei selbst und macht weiter', async (t) => {
    await withPc(t, 'asus-refused', async (tt) => {
      const page = await openUpdate(tt);
      await page.waitForSelector(FLASH + '[data-found="true"]', { timeout: 90000 });
      await page.evaluate(() => { window.__veloxOpened = []; });
      assert(!(await page.$('[data-testid="bios-handoff"]')), 'before the try: no hand-off - VELOX downloads by itself first');
      await page.click('[data-testid="bios-flash-go"]');
      // the honest try was refused: the exact BIOS page of the board opens, the card says the ONE thing left in plain words
      await page.waitForSelector('[data-testid="bios-handoff"]', { timeout: 30000 });
      assert(!(await page.$('.layer .dialog [data-testid="bios-stick-ack"]')), 'no erase dialog without the file');
      const say = await text(page, '[data-testid="bios-handoff"]');
      assert(/^Klick auf der ASUS-Seite einmal auf Download – den Rest macht VELOX\.$/.test(say), 'the one action in plain words: ' + say);
      const opened = await page.evaluate(() => window.__veloxOpened || []);
      assert(opened.length === 1 && /^https:\/\/www\.asus\.com\/supportonly\/.*\/helpdesk_bios\/$/.test(opened[0]) && /B550-F/i.test(opened[0]), 'the exact BIOS page of the board opened once (Testmodus: only recorded): ' + JSON.stringify(opened));
      assert(/^https:\/\/www\.asus\.com\//.test(await page.$eval('[data-testid="bios-support-link"]', e => e.href)), 'the link to open it again');
      assert(await page.$('[data-testid="bios-downloads-wait"]'), 'VELOX says it is watching the download folder');
      const btns = await page.$$eval(FLASH + ' button', els => els.map(e => e.textContent.trim()));
      assert(!btns.some(b => /neu lesen|neu einlesen|erneut prüfen/i.test(b)), 'no "neu lesen" button: ' + btns.join(' | '));
      assert(await page.$eval('[data-testid="bios-flash-go"]', e => e.disabled), 'the main button waits for the file');
      await shot(page, 'v423-bios-handoff-1360');
      // the user clicks Download on the vendor page - the browser puts the zip into the Download folder
      if (MOCK) await api(tt.server, 'POST', '/__mock/biosauto', { drop: true });
      else {
        const dir = path.join(tt.server.dataRoot, 'Downloads'); fs.mkdirSync(dir, { recursive: true });
        execFileSync('python3', ['-I', '-c', 'import zipfile,sys\nz=zipfile.ZipFile(sys.argv[1],"w",zipfile.ZIP_DEFLATED)\nz.writestr("ROG-STRIX-B550-F-GAMING-ASUS-3646.CAP",bytes(range(256))*64)\nz.close()', path.join(dir, 'ROG-STRIX-B550-F-GAMING-ASUS-3646.zip')]);
      }
      // no click: VELOX notices it, checks that it fits and chooses it
      await page.waitForSelector('[data-testid="bios-download-found"]', { timeout: 30000 });
      assert(/ROG-STRIX-B550-F-GAMING-ASUS-3646\.(zip|CAP)/i.test(await text(page, '[data-testid="bios-download-found"]')) && /passt zu deinem Board/.test(await text(page, '[data-testid="bios-download-found"]')), 'found and fits: ' + await text(page, '[data-testid="bios-download-found"]'));
      assert(!(await page.$('[data-testid="bios-handoff"]')), 'the hand-off is done');
      assert(await page.$eval('[data-testid="bios-flash-go"]', e => !e.disabled), 'the one stick (E:) was taken by itself, the main button is ready');
      assert(/Stick: E:/.test(await text(page, FLASH)), 'one usable stick: no list, just which one');
      // the erase confirmation stays
      await page.click('[data-testid="bios-flash-go"]');
      await page.waitForSelector('.layer .dialog [data-testid="bios-stick-ack"]');
      assert(/aus deinem Download-Ordner/.test(await text(page, '.layer .dialog')), 'the dialog names where the file came from');
      await page.click('.layer .dialog [data-testid="bios-stick-ack"] >> xpath=ancestor::label[1]');
      await page.click('.layer .dialog [data-testid="bios-stick-confirm"]');
      await page.waitForSelector('[data-testid="bios-stick-done"]', { timeout: 90000 });
      if (MOCK) {
        const all = await calls(tt);
        assert(all.filter(x => x.type === 'fetch').length === 1, 'one honest try, no retry loop against the vendor: ' + JSON.stringify(all));
        const c = all.filter(x => x.type === 'stick');
        assert(c.length === 1 && c[0].source === 'downloads' && /Downloads/.test(c[0].downloadPath || ''), 'the stick gets the file from the Download folder: ' + JSON.stringify(c));
        assert((await api(tt.server, 'GET', '/__mock/biosauto')).json.polls >= 1, 'found by watching, not by a button');
      }
    }, { einfach: true });
  });

  // ------------------------------------------------------------------ the BIOS plan
  test('BIOS-Plan (ASUS): EINE Liste mit den ASUS-Menüpfaden, Häkchen, riskantes nur hinter Erweitert und nie vorgewählt, „Neustart ins BIOS“ merkt sich die Ziele, Nachprüfung', async (t) => {
    await withPc(t, 'asus', async (tt) => {
      const page = await openBios(tt);
      await page.waitForSelector('[data-testid="bios-plan"]:not([hidden]) .bp-item', { timeout: 90000 });
      const plan = '[data-testid="bios-plan"]';
      assert(/Dein BIOS-Plan/.test(await text(page, plan)) && /ASUS/.test(await text(page, plan)), 'title names the vendor');
      assert(/Entf/.test(await text(page, '[data-testid="bios-plan-keys"]')) && /F10/.test(await text(page, '[data-testid="bios-plan-keys"]')), 'BIOS key + save key');
      assert(/ändert im BIOS nichts selbst/.test(await text(page, plan)), 'honest: VELOX changes nothing in the BIOS');
      const items = await page.$$eval(plan + ' [data-testid="bios-plan-main"] .bp-item', els => els.map(e => e.dataset.id + ':' + e.dataset.selected));
      assert(items.length >= 2 && items.some(i => i.startsWith('ram-profile:true')), 'goals preselected: ' + items);
      const steps = await page.$$eval('[data-testid="bios-plan-steps-ram-profile"] li', els => els.map(e => e.textContent));
      assert(steps.length >= 3 && /Advanced Mode \(F7\)/.test(steps[0]) && /EXPO I/.test(steps.join(' ')), 'the ASUS menu path for EXPO: ' + steps.join(' | '));
      const n0 = await text(page, '[data-testid="bios-plan-count"]');
      // untick one: the count follows and the steps fold away
      await page.click('[data-testid="bios-plan-cb-ram-profile"] >> xpath=ancestor::label[1]');
      const n1 = await text(page, '[data-testid="bios-plan-count"]');
      assert(n0 !== n1 && Number(n1.match(/\d+/)[0]) === Number(n0.match(/\d+/)[0]) - 1, 'count follows: ' + n0 + ' -> ' + n1);
      assert(await page.$eval('.bp-item[data-id="ram-profile"]', e => e.classList.contains('is-off')), 'unticked item is marked off');
      // risky fine-tuning: a separate group, never preselected, with a risk chip
      const risky = await page.$$eval(plan + ' [data-testid="bios-plan-optional"] .bp-item', els => els.map(e => e.dataset.id + ':' + e.dataset.selected + ':' + e.dataset.risk));
      assert(risky.length >= 1 && risky.every(r => /:false:/.test(r)) && risky.some(r => /:moderate$/.test(r)), 'risky items: never preselected, risk chip: ' + risky);
      assert((await page.$$(plan + ' [data-testid="bios-plan-optional"] .bp-item .badge[data-risk]')).length >= 1, 'a risk chip is shown');
      await page.$eval(plan, e => e.scrollIntoView({ block: 'start' }));
      await page.waitForTimeout(250);
      await shot(page, 'v41-bios-plan-1360');
      // restart into the BIOS with the ticked goals remembered
      await page.click('[data-testid="bios-reboot"]');   // 4.2.3: the ONE main action of the page head
      await page.waitForSelector('.layer .dialog [data-action="confirm"]');
      assert(/ins BIOS neu starten/.test(await text(page, '.layer .dialog')), 'the existing restart dialog');
      await page.click('.layer .dialog [data-action="confirm"]');
      await page.waitForSelector('[data-testid="bios-plan-watching"]', { timeout: 30000 });
      assert(/Nach dem nächsten Windows-Start/.test(await text(page, '[data-testid="bios-plan-watching"]')), 'tells what happens next');
      if (MOCK) { const c = (await calls(tt)).filter(x => x.type === 'reboot'); assert(c.length === 1 && c[0].watch.length >= 1 && !c[0].watch.includes('ram-profile'), 'the unticked goal is not remembered: ' + JSON.stringify(c)); }
      await page.waitForSelector('[data-testid="bios-pending"]:not([hidden])', { timeout: 15000 });
      assert(/Änderung(en)? wart(et|en) auf den Neustart/.test(await text(page, '[data-testid="bios-pending-title"]')), 'waiting line: ' + await text(page, '[data-testid="bios-pending-title"]'));
      // the next start (Testmodus: "Jetzt neu starten" only logs the restart and tells the re-check): VELOX says what is on now
      await page.click('[data-testid="bios-restart"]');
      await page.waitForSelector('.layer .dialog [data-action="confirm"]');
      await page.click('.layer .dialog [data-action="confirm"]');
      await page.waitForSelector('[data-testid="bios-recheck-lines"] .ba-line', { timeout: 90000 });
      const lines = await page.$$eval('[data-testid="bios-recheck-lines"] .ba-line', els => els.map(e => e.dataset.state + ':' + e.textContent.trim()));
      if (MOCK) assert(lines.length >= 1 && lines.every(l => l.startsWith('done:')), 'after the restart: what is on now: ' + lines.join(' | '));
      else assert(lines.length >= 1 && lines.every(l => /^failed:/.test(l) && /F10/.test(l)), 'real fake PC: nothing was set -> honest "mit F10 gespeichert?": ' + lines.join(' | '));
      const page2 = page;
      await shot(page2, 'v41-bios-plan-rechecked-1360');
    }, { cc: false });
  });

  test('BIOS-Plan (Einfach): keine riskante Gruppe, kein Feintuning; Drucken (alle Schritte offen, abgewählte weg), Handy-QR', async (t) => {
    await withPc(t, 'asus', async (tt) => {
      const page = await openBios(tt);
      await page.waitForSelector('[data-testid="bios-plan"]:not([hidden]) .bp-item', { timeout: 90000 });
      assert(!(await page.$('[data-testid="bios-plan-optional"]')), 'the risky group is behind Erweitert');
      assert((await page.$$('[data-testid="bios-plan"] .bp-item')).length >= 2, 'the list');
      // phone
      await page.click('[data-testid="bios-qr"]');   // 4.2.3: Handy and Drucken once, in the page head
      await page.waitForSelector('.layer .dialog [data-testid="bios-qr-code"] svg.qr');
      await page.click('.layer .dialog .btn-primary');
      await page.waitForSelector('.layer .dialog', { state: 'detached', timeout: 5000 }).catch(() => {});
      // print: the list prints with every step, the unticked item is gone, no buttons
      await page.evaluate(() => { window.__printed = 0; window.print = () => { window.__printed++; }; });
      await page.click('.bp-item[data-id="ram-profile"] .cb');
      await page.click('[data-testid="bios-print"]');
      assert(await page.evaluate(() => window.__printed === 1), 'window.print was called');
      await page.emulateMedia({ media: 'print' });
      const pr = await page.evaluate(() => {
        const vis = (el) => !!el && getComputedStyle(el).display !== 'none';
        const off = document.querySelector('.bp-item.is-off');
        const on = document.querySelector('.bp-item:not(.is-off) .bp-steps');
        return { plan: vis(document.querySelector('[data-testid="bios-plan"]')), off: off ? vis(off) : null, steps: vis(on), btn: vis(document.querySelector('[data-testid="bios-reboot"]')), checklist: vis(document.querySelector('.bs-list-card')) };
      });
      await page.emulateMedia({ media: 'screen' });
      assert(pr.plan && pr.off === false && pr.steps && !pr.btn, 'print view: ' + JSON.stringify(pr));
    }, { einfach: true });
  });

  test('BIOS-Plan (MSI): PCIe-Link der Grafikkarte unter „Noch mehr Leistung“ mit dem MSI-Menüpfad; MSI M-FLASH; MSI Center nicht installiert – VELOX installiert nichts', async (t) => {
    await withPc(t, 'msi', async (tt) => {
      const page = await openBios(tt);
      await page.waitForSelector('[data-testid="bios-plan-extra"] .bp-item[data-id="gpu-pcie"]', { timeout: 90000 });
      const it = '.bp-item[data-id="gpu-pcie"]';
      assert(/PCIe 4\.0/.test(await text(page, it)) && /3\.0/.test(await text(page, it)) && /x8/.test(await text(page, it)), 'the finding: ' + await text(page, it));
      assert(/PCI_E1 Link Speed/.test(await text(page, it)), 'the MSI menu path');
      assert(await page.$eval('[data-testid="bios-plan-cb-gpu-pcie"]', e => e.checked), 'preselected (safe)');
      assert(/MSI/.test(await text(page, '[data-testid="bios-plan"] .ba-desc')), 'the plan is for MSI');
      await goPage(page, 'bios-update');
      await page.waitForSelector(FLASH, { timeout: 90000 });
      assert(/M-FLASH/.test(await text(page, FLASH)), 'M-FLASH named');
      assert(/Quelle/.test(await text(page, '[data-testid="bios-update"]')), 'source shown');
      await page.click('[data-testid="bios-ways"] .seg-btn[data-value="tool"]');
      await page.waitForSelector('.bf-tool[data-tool="msi-center"]');
      assert(await page.$eval('.bf-tool[data-tool="msi-center"]', e => e.dataset.installed === 'false'), 'MSI Center not installed');
      assert(await page.$eval('[data-testid="bios-tool-open-msi-center"]', e => e.disabled), 'cannot open what is not there');
      assert(/installiert so etwas nicht selbst/.test(await text(page, '.bf-tool[data-tool="msi-center"]')), 'VELOX installs nothing');
      await shot(page, 'v41-bios-msi-1360');
    });
  });
}
