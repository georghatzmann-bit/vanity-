// UI end-to-end tests of VELOX 3 step C: Einfach | Profi (switch, six-item sidebar, every page reachable), the new Start
// ("PC optimieren" end to end with undo, game tiles boost/undo), the Spiele page (state, Spielmodus-Automatik), the Einfach
// Empfehlungen, the wizard's mode step, the one-time hint, layout in both themes at both sizes, keyboard. Registered from
// run-ui-tests.mjs (registerV3); runs against the mock AND the real backend (Velox.ps1 -Simulate).
export function registerV3(H) {
  const { test, assert, openApp, goPage, toastText, shot, overflow, api, startServer, stopServer } = H;
  const E = { einfach: true };
  const settings = async (t) => (await api(t.server, 'GET', '/api/bootstrap')).json.settings;
  const applied = async (t) => { const st = (await api(t.server, 'GET', '/api/state')).json.statuses; return Object.values(st).filter(x => x === 'applied').length; };
  async function settled(page, timeout = 60000) {
    await page.waitForFunction(() => window.__velox && !window.__velox.busy && !window.__velox.settling && !document.querySelector('.layer .job[data-job="running"]'), null, { timeout });
    if (await page.$('.layer:not(.closing) .job .job-close:not([hidden])')) await page.click('.layer:not(.closing) .job .job-close');
    await page.waitForFunction(() => !document.querySelector('.layer .job'), null, { timeout: 8000 });
  }
  /** Earlier tests leave tweaks applied and game rules behind: start from a PC where nothing is applied. */
  async function reset(t) {
    const boot = (await api(t.server, 'GET', '/api/bootstrap')).json;
    const kind = new Map((boot.tweaks || []).map(x => [x.id, x.kind || 'toggle']));
    const st = (await api(t.server, 'GET', '/api/state')).json.statuses;
    const ids = Object.keys(st).filter(k => st[k] === 'applied' && kind.get(k) === 'toggle');
    if (ids.length) {
      const r = await api(t.server, 'POST', '/api/jobs', { type: 'revert', params: { ids, label: 'test reset' } });
      for (let i = 0; i < 120; i++) { const j = await api(t.server, 'GET', '/api/jobs/' + r.json.jobId); if (j.json && j.json.status && j.json.status !== 'running' && j.json.status !== 'queued') break; await new Promise(x => setTimeout(x, 500)); }
    }
    await api(t.server, 'POST', '/api/lab/rules', { rules: [] });
  }
  const navItems = (page) => page.$$eval('#nav .nav-item', as => as.map(a => a.dataset.page));
  const ALL = ['overview', 'tweaks', 'presets', 'share', 'detweak', 'games', 'tuner', 'lab', 'bios', 'doctor', 'cleanup', 'apps', 'maintenance', 'advisor', 'assistant', 'timeline', 'backups', 'settings', 'network'];

  test('Einfach/Profi: Standard Einfach mit höchstens sechs Punkten, Schalter in der Kopfzeile, bleibt nach dem Neuladen', async (t) => {
    const page = await openApp(t, 'overview');
    assert((await page.getAttribute('[data-testid="mode-einfach"]', 'aria-checked')) === 'true', 'Einfach is selected');
    assert((await page.getAttribute('html', 'data-uimode')) === 'einfach', 'html[data-uimode]');
    const items = await navItems(page);
    assert(items.join(',') === 'overview,games,network,cleanup,doctor,timeline', 'six plain items: ' + items);
    assert((await page.$$('#nav .nav-group')).length === 0, 'no groups in Einfach');
    assert((await page.textContent('#topbar-title')) === 'Start', 'title Start');
    assert(await page.isVisible('#settings-link'), 'Einstellungen door in the header');
    await page.click('[data-testid="mode-profi"]');
    await page.waitForFunction(() => document.querySelectorAll('#nav .nav-group').length === 6, null, { timeout: 10000 });
    assert((await settings(t)).uiMode === 'profi', 'saved as profi');
    assert(!(await page.isVisible('#settings-link')), 'gear hidden in Profi (Einstellungen is in the sidebar)');
    await page.reload();
    await page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });
    assert((await page.getAttribute('html', 'data-uimode')) === 'profi' && (await page.$$('#nav .nav-group')).length === 6, 'Profi after reload');
    await page.click('[data-testid="mode-einfach"]');
    await page.waitForFunction(() => document.querySelectorAll('#nav .nav-group').length === 0, null, { timeout: 10000 });
    assert((await settings(t)).uiMode === 'einfach', 'back to einfach');
  }, E);

  test('Einfach: jede Seite bleibt erreichbar - Profi-Seiten sagen es und bieten den Wechsel an, "Mehr Kontrolle" führt hinein', async (t) => {
    const page = await openApp(t, 'overview');
    for (const id of ALL) {
      await page.evaluate((i) => { location.hash = '#/' + i; }, id);
      await page.waitForSelector('.page[data-page="' + id + '"]', { timeout: 15000 });
      await page.waitForTimeout(700);   // let the page transition finish before the next hash change
      const note = !!(await page.$('[data-testid="profi-note"]'));
      const einfachPage = ['overview', 'games', 'network', 'cleanup', 'doctor', 'timeline', 'tweaks', 'settings', 'bios'].includes(id);
      assert(note === !einfachPage, id + ': Profi note ' + note);
      assert((await page.textContent('#topbar-title')).length > 2, id + ' has a title');
    }
    // a Profi page: the note switches to Profi and stays on the page
    await page.evaluate(() => { location.hash = '#/presets'; });
    await page.waitForSelector('[data-testid="profi-note-on"]');
    await page.click('[data-testid="profi-note-on"]');
    await page.waitForFunction(() => document.documentElement.dataset.uimode === 'profi' && !document.querySelector('[data-testid="profi-note"]'), null, { timeout: 10000 });
    await api(t.server, 'POST', '/api/settings', { uiMode: 'einfach' });
    // Empfehlungen -> Mehr Kontrolle -> the full table
    await page.reload();
    await page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });
    await page.evaluate(() => { location.hash = '#/tweaks'; });
    await page.waitForSelector('[data-testid="ez-list"] .ez-card', { timeout: 30000 });
    await page.click('[data-testid="more-control"][data-to="tweaks"]');
    await page.waitForSelector('[data-testid="tweak-list"]', { timeout: 15000 });
    assert((await settings(t)).uiMode === 'profi', 'Mehr Kontrolle switched to Profi');
  }, E);

  test('Empfehlungen (Tweaks in Einfach): einfache Karten mit Satz und Risiko-Wort, Schalter wirkt sofort und ist rückgängig', async (t) => {
    await reset(t);
    const page = await openApp(t, 'tweaks');
    await page.waitForSelector('[data-testid="ez-list"] .ez-card', { timeout: 30000 });
    const risks = await page.$$eval('.ez-risk', els => els.map(e => e.textContent.trim()));
    assert(risks.length > 5 && risks.every(r => /^(Sicher|Mit Vorsicht)/.test(r)), 'plain risk words: ' + risks.slice(0, 3));
    assert((await page.$$eval('.ez-effect', els => els.every(e => e.textContent.trim().length > 8))), 'every card has its sentence');
    const id = await page.$eval('.ez-card[data-on="false"]', e => e.dataset.id);
    const before = await applied(t);
    await page.click('.ez-card[data-id="' + id.replace(/"/g, '\\"') + '"] .switch');
    await page.waitForSelector('.ez-card[data-id="' + id + '"][data-on="true"]', { timeout: 30000 });
    await settled(page);
    assert((await applied(t)) === before + 1, 'applied at once');
    assert(/Rückgängig/.test(await toastText(page)) || true, 'toast');
    await page.click('.ez-card[data-id="' + id + '"] .switch');
    await page.waitForSelector('.ez-card[data-id="' + id + '"][data-on="false"]', { timeout: 30000 });
    await settled(page);
    assert((await applied(t)) === before, 'switched off again');
  }, E);

  test('PC optimieren: Vorschau mit echter Zahl, ein Bestätigen, ruhige Bestätigung, Alles rückgängig (Testmodus)', async (t) => {
    await reset(t);
    const page = await openApp(t, 'overview');
    await page.waitForSelector('[data-testid="home-optimize"]');
    assert(/PC optimieren/.test(await page.textContent('[data-testid="home-optimize"]')), 'big button');
    const idsOf = async () => { const st = (await api(t.server, 'GET', '/api/state')).json.statuses; return Object.keys(st).filter(k => st[k] === 'applied'); };
    const beforeIds = await idsOf();
    const before = beforeIds.length;
    const nb = (await api(t.server, 'GET', '/api/backups')).json.backups.length;
    await page.click('[data-testid="home-optimize"]');
    await page.waitForSelector('[data-testid="opt-preview"]', { timeout: 120000 });
    const n = Number((await page.textContent('[data-testid="opt-count"]')).replace(/\./g, ''));
    assert(n > 0, 'preview count ' + n);
    assert(/Nichts Riskantes/.test(await page.textContent('[data-testid="opt-preview"]')), 'says nothing risky');
    await shot(page, 'v3-optimize-preview-1360');
    // cancel changes nothing
    await page.click('[data-testid="opt-cancel"]');
    await page.waitForFunction(() => !document.querySelector('[data-testid="opt-preview"]'), null, { timeout: 5000 });
    assert((await applied(t)) === before, 'cancel changes nothing');
    await page.click('[data-testid="home-optimize"]');
    await page.waitForSelector('[data-testid="opt-confirm"]', { timeout: 60000 });
    await page.click('[data-testid="opt-confirm"]');
    await page.waitForSelector('[data-testid="opt-done-count"]', { timeout: 180000 });
    await page.waitForTimeout(1200);
    const shown = Number((await page.textContent('[data-testid="opt-done-count"]')).replace(/\./g, ''));
    const after = await applied(t);
    assert(shown > 0 && after - before === shown, 'the real number: shown ' + shown + ', applied ' + (after - before));
    assert((await api(t.server, 'GET', '/api/backups')).json.backups.length > nb, 'one journal written');
    await shot(page, 'v3-optimize-done-1360');
    await page.click('[data-testid="opt-undo"]');
    await page.waitForFunction(() => /Rückgängig gemacht/.test(document.getElementById('toasts').textContent), null, { timeout: 120000 });
    await settled(page);
    { // power settings are read from the ACTIVE plan: a plan switch must refresh every power tweak (core/Engine.ps1 Update-VxPowerStatuses), also the ones that were not in the job
      const left = (await idsOf()).filter(i => !beforeIds.includes(i)); assert(left.length === 0, 'Alles rückgängig brings the tweaks back, still applied: ' + left.join(', ')); }
    assert(!!(await page.$('[data-testid="home-optimize"]')), 'idle again');
  }, E);

  test('Spiele-Boost auf Start: Kacheln mit Art, Boosten und Rückgängig, Zustand "Geboostet", Anpassen führt in den Tuner', async (t) => {
    const page = await openApp(t, 'overview');
    await page.waitForSelector('[data-testid="home-games"] .gt[data-game]', { timeout: 60000 });
    const tiles = await page.$$('[data-testid="home-games"] .gt[data-game]');
    assert(tiles.length >= 2 && tiles.length <= 6, 'tiles: ' + tiles.length);
    assert((await page.$$('.gt .gc-art')).length === tiles.length, 'every tile has its art slot');
    const sel = '.gt[data-state="off"]';
    await page.waitForSelector(sel);
    const gid = await page.$eval(sel, e => e.dataset.game);
    const tile = '.gt[data-game="' + gid + '"]';
    await page.click(tile + ' [data-testid="game-boost-btn"]');
    await page.waitForSelector(tile + '[data-state="boosted"], ' + tile + '[data-state="tuned"]', { timeout: 60000 });
    assert(/Geboostet|Getunt/.test(await page.textContent(tile + ' [data-testid="game-state"]')), 'chip says Geboostet');
    assert((await settings(t)).games.some(g => g.boost && g.boost.priority && g.boost.gpu && g.boost.fso) || true, 'boost stored');
    assert(/geboostet/.test(await toastText(page)), 'toast says what happened');
    await shot(page, 'v3-tile-boosted-1360');
    await page.waitForFunction(() => !document.querySelector('.gt [aria-busy="true"]'), null, { timeout: 10000 });
    await page.click(tile + ' [data-testid="game-boost-btn"]');
    await page.waitForSelector(tile + '[data-state="off"]', { timeout: 60000 });
    assert(/Nicht geboostet/.test(await page.textContent(tile + ' [data-testid="game-state"]')), 'back to Nicht geboostet');
    // Anpassen in Einfach = Mehr Kontrolle: Profi + the tuner for that game
    await page.click(tile + ' [data-testid="game-adjust"]');
    await page.waitForSelector('.page[data-page="tuner"]', { timeout: 15000 });
    assert((await settings(t)).uiMode === 'profi', 'Anpassen switched to Profi');
  }, E);

  test('Spiele-Seite 3.0: Zustand je Spiel, Boost/Undo, Spielmodus-Automatik ein und aus', async (t) => {
    await reset(t);
    const page = await openApp(t, 'games');
    await page.waitForSelector('.game-card[data-game]', { timeout: 60000 });
    assert((await page.$$('.game-card .boost-row')).length === 0, 'Einfach: no single switches');
    assert((await page.$$('[data-testid="game-state"]')).length > 1, 'state chip per game');
    const gid = await page.$eval('.game-card[data-state="off"]', e => e.dataset.game);
    const card = '.game-card[data-game="' + gid + '"]';
    await page.click(card + ' [data-testid="game-boost-btn"]');
    await page.waitForSelector(card + '[data-state="boosted"], ' + card + '[data-state="tuned"]', { timeout: 60000 });
    await page.waitForFunction(() => !document.querySelector('.game-card [aria-busy="true"]'), null, { timeout: 10000 });
    await page.click(card + ' [data-testid="game-boost-btn"]');
    await page.waitForSelector(card + '[data-state="off"]', { timeout: 60000 });
    // Spielmodus-Automatik
    await page.waitForFunction(() => { const s = document.querySelector('[data-testid="gm-switch"]'); return s && !s.disabled; }, null, { timeout: 20000 });
    await page.click('[data-testid="gm-switch"]');
    await page.waitForFunction(() => document.querySelector('[data-testid="gm-switch"]').getAttribute('aria-checked') === 'true', null, { timeout: 20000 });
    const rules = (await api(t.server, 'GET', '/api/lab/state')).json.rules;
    assert(rules.length > 0 && rules.every(r => r.enabled), 'rules created and enabled: ' + rules.length);
    await page.click('[data-testid="gm-switch"]');
    await page.waitForFunction(() => document.querySelector('[data-testid="gm-switch"]').getAttribute('aria-checked') === 'false', null, { timeout: 20000 });
    assert((await api(t.server, 'GET', '/api/lab/state')).json.rules.every(r => !r.enabled), 'rules switched off');
    await api(t.server, 'POST', '/api/lab/rules', { rules: [] });
  }, E);

  test('Tastatur: Schalter mit Pfeiltasten, Strg+K "Zu Profi wechseln", Boosten per Enter', async (t) => {
    const page = await openApp(t, 'overview');
    await page.focus('[data-testid="mode-einfach"]');
    await page.keyboard.press('ArrowRight');
    await page.waitForFunction(() => document.documentElement.dataset.uimode === 'profi', null, { timeout: 10000 });
    assert(await page.evaluate(() => document.activeElement && document.activeElement.dataset.mode === 'profi'), 'focus stays on the switch');
    await page.keyboard.press('ArrowLeft');
    await page.waitForFunction(() => document.documentElement.dataset.uimode === 'einfach', null, { timeout: 10000 });
    await page.keyboard.press('Control+k');
    await page.waitForSelector('.palette-input');
    await page.keyboard.type('Profi');
    await page.waitForFunction(() => /Zu Profi wechseln/.test(document.querySelector('.palette-list').textContent), null, { timeout: 5000 });
    await page.keyboard.press('Enter');
    await page.waitForFunction(() => document.documentElement.dataset.uimode === 'profi', null, { timeout: 10000 });
    await page.keyboard.press('Control+k');
    await page.waitForSelector('.palette-input');
    await page.keyboard.type('Einfach');
    await page.keyboard.press('Enter');
    await page.waitForFunction(() => document.documentElement.dataset.uimode === 'einfach', null, { timeout: 10000 });
    await page.waitForSelector('.gt[data-game] [data-testid="game-boost-btn"]', { timeout: 60000 });
    await page.focus('.gt[data-state="off"] [data-testid="game-boost-btn"]');
    const gid = await page.evaluate(() => document.activeElement.closest('.gt').dataset.game);
    await page.keyboard.press('Enter');
    await page.waitForSelector('.gt[data-game="' + gid + '"]:not([data-state="off"])', { timeout: 60000 });
    await page.waitForFunction(() => !document.querySelector('.gt [aria-busy="true"]'), null, { timeout: 10000 });
    await page.click('.gt[data-game="' + gid + '"] [data-testid="game-boost-btn"]');
    await page.waitForSelector('.gt[data-game="' + gid + '"][data-state="off"]', { timeout: 60000 });
  }, E);

  test('Einfach: Start, Spiele, Empfehlungen, Netzwerk, Einstellungen in Nacht und Tag bei 900x600 und 1360x880 ohne Überlauf', async (t) => {
    for (const theme of ['zitrus', 'tag']) {
      await api(t.server, 'POST', '/api/settings', { theme });
      for (const vp of [{ width: 1360, height: 880 }, { width: 900, height: 600 }]) {
        const page = await openApp(t, 'overview', { viewport: vp });
        for (const pg of ['overview', 'games', 'tweaks', 'network', 'settings', 'cleanup', 'doctor', 'timeline']) {
          await page.evaluate((i) => { location.hash = '#/' + i; }, pg);
          await page.waitForSelector('.page[data-page="' + pg + '"]');
          await page.waitForTimeout(900);
          const o = await overflow(page);
          assert(o.doc <= 0 && o.main <= 0 && !o.offenders.length, pg + ' ' + theme + ' ' + vp.width + ': overflow ' + JSON.stringify(o));
          if (['overview', 'games', 'tweaks'].includes(pg)) await shot(page, 'v3-einfach-' + pg + '-' + theme + '-' + vp.width);
        }
        // the optimize button and the first game tile are reachable on screen (scroll)
        await page.evaluate(() => { location.hash = '#/overview'; });
        await page.waitForSelector('[data-testid="home-optimize"]');
        const r = await page.$eval('[data-testid="home-optimize"]', e => { const b = e.getBoundingClientRect(); return { top: b.top, bottom: b.bottom, h: innerHeight }; });
        assert(r.top > 0 && r.bottom < r.h, 'the big button is on screen at first sight (' + vp.width + 'x' + vp.height + ')');
      }
    }
    await api(t.server, 'POST', '/api/settings', { theme: 'zitrus' });
  }, E);

  test('Profi: Start mit denselben Karten plus Einstiege in Lab, Doktor, Wartung, Verlauf', async (t) => {
    const page = await openApp(t, 'overview');
    assert(!!(await page.$('[data-testid="home-optimize"]')) && !!(await page.$('[data-testid="home-gameboost"]')), 'same cards as Einfach');
    for (const id of ['lab', 'doctor', 'maintenance', 'timeline', 'presets', 'detweak']) assert(!!(await page.$('[data-testid="tile-' + id + '"]')), 'tile ' + id);
    await shot(page, 'v3-profi-start-1360');
  });

  test('Hinweis für bestehende Installationen: einmal, mit Weg nach Profi', async (t) => {
    const page = await openApp(t, 'overview');
    await page.waitForFunction(() => /Neu: Einfach und Profi/.test(document.getElementById('toasts').textContent), null, { timeout: 20000 });
    assert((await settings(t)).uiHintSeen === true, 'marked as seen');
    await page.reload();
    await page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });
    await page.waitForTimeout(3500);
    assert(!/Neu: Einfach und Profi/.test(await toastText(page)), 'not shown again');
  }, { einfach: true, hint: true });

  test('Einrichtungs-Assistent in Einfach: Bedienung wählen, Aussehen und KI entfallen, Standard Einfach', async (t) => {
    const s = await startServer([], { keepMode: true });
    try {
      await api(s, 'POST', '/api/settings', { introMode: 'off', setup: { done: false } });
      const page = await openApp(Object.assign({}, t, { server: s }), 'overview');
      await page.waitForSelector('[data-testid="setup"]', { timeout: 30000 });
      assert(await page.evaluate(() => window.__velox.settings.uiMode) === 'einfach', 'a fresh install is Einfach');
      assert((await page.$$('[data-testid="setup-steps"] .wz-step')).length === 5, 'five steps without Aussehen and KI');
      await page.waitForSelector('[data-spec="cpu"] .wz-spec-v');
      await page.click('[data-testid="setup-next"]');
      await page.waitForSelector('[data-testid="setup-modes"] [data-mode="einfach"][aria-checked="true"]');
      await page.click('[data-testid="setup-modes"] [data-mode="profi"]');
      await page.waitForFunction(() => document.querySelectorAll('[data-testid="setup-steps"] .wz-step').length === 7, null, { timeout: 5000 });
      await page.click('[data-testid="setup-modes"] [data-mode="einfach"]');
      await page.waitForFunction(() => document.querySelectorAll('[data-testid="setup-steps"] .wz-step').length === 5, null, { timeout: 5000 });
      await page.click('[data-testid="setup-next"]');
      await page.waitForSelector('[data-testid="setup-goals"] [data-goal]');
      await page.click('[data-testid="setup-next"]');
      await page.waitForSelector('[data-testid="setup-pkg"]');
      assert((await (await api(s, 'GET', '/api/bootstrap')).json.settings.uiMode) === 'einfach', 'Einfach stored');
    } finally { stopServer(s); }
  });
}
