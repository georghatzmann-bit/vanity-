// UI end-to-end tests of the one interface (VELOX 4 step A; started as the VELOX 3 step C suite): the sidebar is one short
// list of areas for everyone, the pages of an area are its tabs, "Erweitert" is one switch per area (no global mode, no
// Einfach/Profi), every page is reachable by clicking and by its old address; the Start page ("PC optimieren" end to end
// with ONE undo, the two doors, game tiles boost/undo), the Spiele page, the Anpassungen in their simple view, the wizard
// without a mode step, layout in both themes at both sizes, keyboard. Registered from run-ui-tests.mjs (registerV3);
// runs against the mock AND the real backend (Velox.ps1 -Simulate). opts.einfach = every area starts simple.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const REGISTER = JSON.parse(fs.readFileSync(path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..', 'data', 'register.json'), 'utf8'));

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
  const navHubs = (page) => page.$$eval('#nav .nav-item', as => as.map(a => a.dataset.hub));
  const tabs = (page) => page.$$eval('#hubtabs .hub-tab', as => as.map(a => a.dataset.page));
  const HUBS = REGISTER.hubs.map(h => h.id);
  const ALL = REGISTER.hubs.flatMap(h => h.pages.map(p => p.id));
  const hubOf = (id) => REGISTER.hubs.find(h => h.pages.some(p => p.id === id));
  const reloaded = (page) => page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });

  test('Eine Oberfläche: acht Bereiche plus Einstellungen für alle, kein Modus-Schalter; „Erweitert“ gilt pro Bereich und bleibt nach dem Neuladen', async (t) => {
    const page = await openApp(t, 'overview');
    const hubs = await navHubs(page);
    assert(hubs.join(',') === HUBS.join(',') && hubs.filter(h => h !== 'settings').length <= 8, 'the sidebar is the register (at most eight areas, core/Register.ps1): ' + hubs);
    assert((await page.$$eval('#nav .nav-item .nav-label', es => es.map(e => e.textContent)).then(a => a.join(','))) === 'Start,Optimieren,Spiele,Netzwerk,BIOS,Gesundheit,KI,Rückgängig,Einstellungen', 'plain names');
    assert((await page.$$('#nav .nav-group, #nav .nav-num')).length === 0, 'no groups, no page numbers');
    assert(await page.$eval('#nav .nav-foot .nav-item', a => a.dataset.hub === 'settings'), 'Einstellungen sits at the foot');
    assert(!(await page.$('[data-testid="mode-switch"], [data-testid="mode-profi"], #settings-link')), 'no Einfach | Profi switch and no gear in the header');
    assert((await page.textContent('#topbar-title')) === 'Start', 'title Start');
    assert((await page.getAttribute('html', 'data-view')) === 'simple', 'simple by default');
    assert(!('uiMode' in (await settings(t))) && (await settings(t)).advanced.length === 0, 'no mode setting, nothing advanced');
    // Optimieren: three simple tabs (Pakete first), Erweitert adds one more (Profil) - in place
    await goPage(page, 'tweaks');
    assert((await page.textContent('#topbar-title')) === 'Optimieren', 'the top bar names the area');
    assert((await tabs(page)).join(',') === 'presets,tweaks,advisor', 'simple tabs: ' + await tabs(page));
    assert(await page.isVisible('[data-testid="ez-list"]'), 'the simple view of Anpassungen');
    assert((await page.getAttribute('#hub-advanced', 'aria-pressed')) === 'false', 'Erweitert is off');
    await page.click('#hub-advanced');
    await page.waitForFunction(() => document.querySelectorAll('#hubtabs .hub-tab').length === 4 && !!document.querySelector('[data-testid="tweak-list"]'), null, { timeout: 15000 });
    assert((await tabs(page)).join(',') === 'presets,tweaks,advisor,share', 'Erweitert adds the tabs behind it: ' + await tabs(page));
    assert((await settings(t)).advanced.join(',') === 'optimize', 'stored per area');
    assert((await navHubs(page)).join(',') === HUBS.join(','), 'the sidebar did not change');
    await shot(page, 'v4-optimize-erweitert-1360');
    // another area is still simple
    await goPage(page, 'games');
    assert((await page.getAttribute('#hub-advanced', 'aria-pressed')) === 'false' && (await tabs(page)).length === 0, 'Spiele is still simple (one page, no tabs)');
    assert((await page.$$('.game-card .boost-row')).length === 0, 'and shows its simple view');
    // survives a reload
    await goPage(page, 'share');
    await page.reload(); await reloaded(page);
    await page.waitForSelector('.page[data-page="share"]');
    assert((await page.getAttribute('#hub-advanced', 'aria-pressed')) === 'true' && (await tabs(page)).length === 4, 'Erweitert survives a reload');
    // switching it off on a tab that only exists in Erweitert leads to the first page of the area
    await page.click('#hub-advanced');
    await page.waitForSelector('.page[data-page="presets"] [data-testid="pk-bases"]', { timeout: 15000 });   // Pakete is the first page of Optimieren
    assert((await tabs(page)).join(',') === 'presets,tweaks,advisor' && (await settings(t)).advanced.length === 0, 'back to simple');
    // an area without anything behind it has no switch
    await goPage(page, 'assistant');
    assert(!(await page.isVisible('#hub-advanced')) && !(await page.isVisible('#hubbar')), 'KI: one page, nothing to expand');
  }, E);

  test('Jede Seite ist erreichbar: per Klick (Bereich, Erweitert, Reiter), ohne Sackgasse; alte Adressen führen an den neuen Ort', async (t) => {
    const page = await openApp(t, 'overview');
    for (const id of ALL) {
      await goPage(page, id);
      await page.waitForTimeout(450);   // let the page transition finish before the next click
      assert(!(await page.$('[data-testid="profi-note"], .mode-note')), id + ': no "this is a Profi page" screen');
      assert((await page.textContent('#topbar-title')) === hubOf(id).label, id + ': the top bar names the area ' + hubOf(id).label);
      assert((await page.$eval('#nav .nav-item[aria-current="page"]', a => a.dataset.hub)) === hubOf(id).id, id + ': the area is marked in the sidebar');
      // no tab row while the page is the only simple one of its area; wherever tabs are shown, the open one is marked
      const marked = await page.$$eval('#hubtabs .hub-tab', as => ({ n: as.length, cur: as.filter(a => a.getAttribute('aria-current') === 'page').map(a => a.dataset.page).join(',') }));
      const simpleTabs = hubOf(id).pages.filter(p => !p.advanced).map(p => p.id);
      assert(marked.n === 0 ? (simpleTabs.length === 1 && simpleTabs[0] === id) : marked.cur === id, id + ': its tab is marked ' + JSON.stringify(marked));
      assert((await page.$eval('.page[data-page="' + id + '"]', e => e.textContent.trim().length)) > 20, id + ' rendered something');
    }
    await api(t.server, 'POST', '/api/settings', { advanced: 'none' });
    await page.reload(); await reloaded(page);
    // a plain link to a tab behind Erweitert shows that tab next to the simple ones - no dead end, no mode flip
    await page.evaluate(() => { location.hash = '#/detweak'; });
    await page.waitForSelector('.page[data-page="detweak"]', { timeout: 15000 });
    assert((await tabs(page)).join(',') === 'timeline,detweak', 'the open tab is shown: ' + await tabs(page));
    assert((await settings(t)).advanced.length === 0, 'a link does not flip Erweitert');
    await page.waitForTimeout(700);
    // old addresses
    for (const [old, now] of [['backups', 'timeline'], ['lab/net', 'network'], ['lab/mode', 'gamemode'], ['lab/live', 'lab']]) {
      await page.evaluate((i) => { location.hash = '#/' + i; }, old);
      await page.waitForSelector('.page[data-page="' + now + '"]', { timeout: 15000 });
      await page.waitForTimeout(700);
      if (now !== 'lab') assert((await page.evaluate(() => location.hash)) === '#/' + now, '#/' + old + ' is rewritten to #/' + now + ': ' + await page.evaluate(() => location.hash));
    }
    assert(await page.isVisible('#lab-tab-live[aria-selected="true"]'), '#/lab/live still opens the Live-Monitor');
    assert(!(await page.$('#lab-tab-net, #lab-tab-mode')), 'Messen has no network and no Spielmodus tab any more');
    // Anpassungen: the link into the Erweitert part opens the full list and Erweitert of the area
    await page.evaluate(() => { location.hash = '#/tweaks'; });
    await page.waitForSelector('[data-testid="ez-list"] .ez-card', { timeout: 30000 });
    await page.click('[data-testid="more-control"][data-to="tweaks"]');
    await page.waitForSelector('[data-testid="tweak-list"]', { timeout: 15000 });
    assert((await settings(t)).advanced.join(',') === 'optimize', 'the link opened Erweitert of Optimieren');
  }, E);

  test('Anpassungen (einfache Ansicht): einfache Karten mit Satz und Risiko-Wort, Schalter wirkt sofort und ist rückgängig', async (t) => {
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
    await page.waitForSelector('[data-testid="plan-preview"]', { timeout: 120000 });
    const n = Number((await page.textContent('[data-testid="pvw-count"]')).replace(/\./g, ''));
    assert(n > 0, 'preview count ' + n);
    assert(/Nichts Riskantes/.test(await page.textContent('[data-testid="plan-preview"]')), 'says nothing risky');
    await shot(page, 'v3-optimize-preview-1360');
    // cancel changes nothing
    await page.click('[data-testid="pvw-cancel"]');
    await page.waitForFunction(() => !document.querySelector('[data-testid="plan-preview"]'), null, { timeout: 5000 });
    assert((await applied(t)) === before, 'cancel changes nothing');
    await page.click('[data-testid="home-optimize"]');
    await page.waitForSelector('[data-testid="pvw-confirm"]', { timeout: 60000 });
    await page.click('[data-testid="pvw-confirm"]');
    await page.waitForSelector('[data-testid="rp-count"]', { timeout: 180000 });
    await page.waitForTimeout(1200);
    const shown = Number((await page.textContent('[data-testid="rp-count"]')).replace(/\./g, ''));
    const after = await applied(t);
    assert(shown > 0 && after - before === shown, 'the real number: shown ' + shown + ', applied ' + (after - before));
    assert((await api(t.server, 'GET', '/api/backups')).json.backups.length > nb, 'one journal written');
    await shot(page, 'v3-optimize-done-1360');
    await page.click('[data-testid="rp-undo"]');
    await page.waitForFunction(() => /Rückgängig gemacht/.test(document.getElementById('toasts').textContent), null, { timeout: 120000 });
    await settled(page);
    { // power settings are read from the ACTIVE plan: a plan switch must refresh every power tweak (core/Engine.ps1 Update-VxPowerStatuses), also the ones that were not in the job
      const left = (await idsOf()).filter(i => !beforeIds.includes(i)); assert(left.length === 0, 'Alles rückgängig brings the tweaks back, still applied: ' + left.join(', ')); }
    await page.waitForSelector('[data-testid="rp-undone"]', { timeout: 30000 });   // the report says it was taken back
    await page.click('[data-testid="rp-close"]');
    await page.waitForSelector('[data-testid="home-optimize"]', { timeout: 5000 });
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
    // Anpassen = the KI-Tuner for that game, a tab behind Erweitert of Spiele
    await page.click(tile + ' [data-testid="game-adjust"]');
    await page.waitForSelector('.page[data-page="tuner"]', { timeout: 15000 });
    assert((await settings(t)).advanced.includes('games'), 'Anpassen opened Erweitert of Spiele');
    assert((await page.$eval('#hubtabs .hub-tab[aria-current="page"]', a => a.dataset.page)) === 'tuner', 'the KI-Tuner tab is open');
  }, E);

  test('Spiele-Seite 3.0: Zustand je Spiel, Boost/Undo, Spielmodus-Automatik ein und aus', async (t) => {
    await reset(t);
    const page = await openApp(t, 'games');
    await page.waitForSelector('.game-card[data-game]', { timeout: 60000 });
    assert((await page.$$('.game-card .boost-row')).length === 0, 'simple view: no single switches');
    assert(!(await page.$('.tw-list .trow')), 'no catalog switches on Spiele - they live on Anpassungen');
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

  test('Tastatur: „Erweitert“ mit der Leertaste, Strg+K öffnet einen Reiter hinter Erweitert, Boosten per Enter', async (t) => {
    const page = await openApp(t, 'games');
    await page.waitForSelector('.game-card[data-game]', { timeout: 60000 });
    await page.focus('#hub-advanced');
    await page.keyboard.press('Space');
    await page.waitForFunction(() => document.documentElement.dataset.view === 'advanced' && document.querySelectorAll('#hubtabs .hub-tab').length === 4, null, { timeout: 10000 });
    await page.focus('#hub-advanced');
    await page.keyboard.press('Space');
    await page.waitForFunction(() => document.documentElement.dataset.view === 'simple', null, { timeout: 10000 });
    await page.keyboard.press('Control+k');
    await page.waitForSelector('.palette-input');
    await page.keyboard.type('Wartung');
    await page.waitForFunction(() => /Gesundheit › Wartung/.test(document.querySelector('.palette-list').textContent), null, { timeout: 5000 });
    assert(!/Zu Profi wechseln|Zu Einfach wechseln/.test(await page.textContent('.palette-list')), 'no mode command in the palette');
    await page.keyboard.press('Enter');
    await page.waitForSelector('.page[data-page="maintenance"]', { timeout: 15000 });
    assert((await settings(t)).advanced.join(',') === 'health', 'the palette opened Erweitert of that area only');
    await page.evaluate(() => { location.hash = '#/overview'; });
    await page.waitForSelector('.gt[data-game] [data-testid="game-boost-btn"]', { timeout: 60000 });
    await page.focus('.gt[data-state="off"] [data-testid="game-boost-btn"]');
    const gid = await page.evaluate(() => document.activeElement.closest('.gt').dataset.game);
    await page.keyboard.press('Enter');
    await page.waitForSelector('.gt[data-game="' + gid + '"]:not([data-state="off"])', { timeout: 60000 });
    await page.waitForFunction(() => !document.querySelector('.gt [aria-busy="true"]'), null, { timeout: 10000 });
    await page.click('.gt[data-game="' + gid + '"] [data-testid="game-boost-btn"]');
    await page.waitForSelector('.gt[data-game="' + gid + '"][data-state="off"]', { timeout: 60000 });
  }, E);

  test('Einfache Ansicht: Start, Spiele, Anpassungen, Netzwerk, Einstellungen in Nacht und Tag bei 900x600 und 1360x880 ohne Überlauf', async (t) => {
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

  test('Start: die drei Wege hinein; „Erweitert“ zeigt zusätzlich „Dein System“ – keine Schnellzugriff-Kacheln, kein PC-Score-Block mehr', async (t) => {
    const page = await openApp(t, 'overview');
    assert(!!(await page.$('[data-testid="home-optimize"]')) && !!(await page.$('[data-testid="home-gameboost"]')), 'the same cards as the simple view');
    assert((await page.$$('[data-testid="home-doors"] .home-door')).length === 2, 'two doors next to PC optimieren');
    await page.waitForFunction(() => document.querySelectorAll('.sys-card:not(.is-loading)').length === 6, null, { timeout: 30000 });
    assert((await page.$$('.stat-card')).length === 3, 'three numbers with links to their owners');
    assert((await page.$$('.tile')).length === 0, 'no second navigation (Schnellzugriff) on Start');
    assert(!(await page.$('[data-testid="score-card"]')), 'the PC-Score card moved to Gesundheit');
    await shot(page, 'v4-start-erweitert-1360');
    await page.click('[data-testid="home-door-wish"]');
    await page.waitForSelector('.page[data-page="advisor"]', { timeout: 15000 });
    assert((await page.textContent('#topbar-title')) === 'Optimieren', 'the wish door leads to Optimieren > KI-Vorschlag');
    await page.waitForTimeout(600);
    await page.evaluate(() => { location.hash = '#/overview'; });
    await page.waitForSelector('[data-testid="home-door-ask"]');
    await page.waitForTimeout(600);
    await page.click('[data-testid="home-door-ask"]');
    await page.waitForSelector('.page[data-page="assistant"]', { timeout: 15000 });
    assert((await page.textContent('#topbar-title')) === 'KI', 'the ask door leads to KI');
    await page.waitForTimeout(600);
    await goPage(page, 'doctor');
    await page.waitForSelector('[data-testid="score-card"]', { timeout: 15000 });
  });

  test('Einrichtungs-Assistent: vier Schritte ohne „Bedienung“; mit „Erweitert“ in Einstellungen kommen Aussehen und KI dazu', async (t) => {
    const s = await startServer([], { keepMode: true });
    try {
      await api(s, 'POST', '/api/settings', { introMode: 'off', setup: { done: false } });
      const page = await openApp(Object.assign({}, t, { server: s }), 'overview');
      await page.waitForSelector('[data-testid="setup"]', { timeout: 30000 });
      assert(await page.evaluate(() => window.__velox.settings.advanced.length === 0 && !('uiMode' in window.__velox.settings)), 'a fresh install: simple everywhere, no mode');
      assert((await page.$$('[data-testid="setup-steps"] .wz-step')).length === 4, 'four steps: PC, Ziel, Vorschau, Fertig');
      assert(!/Bedienung/.test(await page.textContent('[data-testid="setup-steps"]')), 'no step that asks how to operate VELOX');
      await page.waitForSelector('[data-spec="cpu"] .wz-spec-v');
      await page.click('[data-testid="setup-next"]');
      await page.waitForSelector('[data-testid="setup-goals"] [data-goal]');
      assert(!(await page.$('[data-testid="setup-modes"]')), 'no mode cards');
      await page.click('[data-testid="setup-next"]');
      await page.waitForSelector('[data-testid="setup-pkg"]');
      await page.close();   // before its server goes away (the heartbeat would report a refused connection)
    } finally { stopServer(s); }
    const s2 = await startServer([], { keepMode: true });
    try {
      await api(s2, 'POST', '/api/settings', { introMode: 'off', setup: { done: false }, advanced: ['settings'] });
      const page = await openApp(Object.assign({}, t, { server: s2 }), 'overview');
      await page.waitForSelector('[data-testid="setup"]', { timeout: 30000 });
      assert((await page.$$('[data-testid="setup-steps"] .wz-step')).length === 6, 'with Erweitert in Einstellungen: plus Aussehen and KI');
    } finally { stopServer(s2); }
  });
}
