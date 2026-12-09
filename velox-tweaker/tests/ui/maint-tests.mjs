// UI end-to-end tests of VELOX 2.2: the grouped sidebar, the Wartung page (geplante Aufgaben, Jetzt ausführen, Hinweise,
// Taskleisten-Symbol switch). Registered from run-ui-tests.mjs (registerMaint); run against the mock backend AND the real
// backend (Velox.ps1 -Simulate) - the assertions only use what both serve.
export function registerMaint(H) {
  const { test, assert, openApp, goPage, toastText, shot, overflow, api, startServer, stopServer } = H;
  const freshServer = async () => { const s = await startServer(); await api(s, 'POST', '/api/settings', { introMode: 'short', setup: { done: true } }); return s; };
  const fresh = async (t, fn) => { const s = await freshServer(); try { return await fn(s, Object.assign({}, t, { server: s })); } finally { stopServer(s); } };
  async function settled(page, timeout = 60000) {
    await page.waitForFunction(() => window.__velox && !window.__velox.busy && !window.__velox.settling && !document.querySelector('.layer .job[data-job="running"]'), null, { timeout });
    if (await page.$('.layer:not(.closing) .job .job-close:not([hidden])')) await page.click('.layer:not(.closing) .job .job-close');
    await page.waitForFunction(() => !document.querySelector('.layer .job'), null, { timeout: 8000 });
  }
  const card = (id) => '[data-testid="mt-card"][data-item="' + id + '"]';

  // ------------------------------------------------------------------ navigation
  test('Navigation 2.2: sechs Gruppen mit Kopfzeile, jede Seite erreichbar, fortlaufende Nummern, Tastatur und Einklappen', async (t) => {
    const page = await openApp(t, 'overview', { viewport: { width: 1360, height: 880 } });
    const groups = await page.$$eval('#nav .nav-group', gs => gs.map(g => ({ id: g.dataset.group, label: g.querySelector('.nav-group-label').textContent, pages: Array.from(g.querySelectorAll('.nav-item')).map(a => a.dataset.page) })));
    assert(groups.map(g => g.label).join(',') === 'Start,Optimieren,Gaming,Gesundheit,KI,System', 'group labels: ' + groups.map(g => g.label));
    const all = groups.flatMap(g => g.pages);
    assert(all.length === 19 && new Set(all).size === 19, '19 distinct pages (Netzwerk joined the Gaming group in VELOX 3): ' + all.length);
    assert(groups.find(g => g.id === 'health').pages.includes('maintenance'), 'Wartung sits in Gesundheit');
    const nums = await page.$$eval('#nav .nav-item .nav-num', es => es.map(e => e.textContent));
    assert(nums.join(',') === all.map((_, i) => String(i + 1).padStart(2, '0')).join(','), 'numbers follow the sidebar order: ' + nums.join(','));
    // every page opens from the sidebar (opening its group first when it is folded)
    for (const id of all) { await goPage(page, id); assert((await page.getAttribute('#nav .nav-item[data-page="' + id + '"]', 'aria-current')) === 'page', id + ' is current'); }
    await goPage(page, 'overview');
    // folding a group: aria-expanded flips, items are hidden from the tab order and the pill stays with the open page
    const head = '#nav .nav-group-head[data-group="gaming"]';
    assert((await page.getAttribute(head, 'aria-expanded')) === 'true', 'open at 1360x880 by default');
    await page.click(head);
    await page.waitForTimeout(800);
    assert((await page.getAttribute(head, 'aria-expanded')) === 'false', 'folded');
    assert(!(await page.isVisible('#nav .nav-item[data-page="games"]')), 'games hidden while folded: ' + await page.evaluate(() => { const i = document.querySelector('.nav-item[data-page="games"]'); const b = i.closest('.nav-group-body'); return JSON.stringify({ v: getComputedStyle(i).visibility, bv: getComputedStyle(b).visibility, cls: i.closest('.nav-group').className, sb: document.documentElement.dataset.sidebar, w: innerWidth }); }));
    await page.click(head);
    await page.waitForTimeout(350);
    assert(await page.isVisible('#nav .nav-item[data-page="games"]'), 'games visible again');
    // keyboard: Tab onto a header, Enter folds, Enter opens
    await page.focus('#nav .nav-group-head[data-group="ai"]');
    await page.keyboard.press('Enter');
    await page.waitForTimeout(300);
    assert((await page.getAttribute('#nav .nav-group-head[data-group="ai"]', 'aria-expanded')) === 'false', 'Enter folds');
    await page.keyboard.press('Enter');
    await page.waitForTimeout(300);
    assert((await page.getAttribute('#nav .nav-group-head[data-group="ai"]', 'aria-expanded')) === 'true', 'Enter opens');
    // the open page's group cannot stay folded behind its back: the palette opens it and the pill sits on the item
    await page.click('#nav .nav-group-head[data-group="health"]');
    await page.waitForTimeout(300);
    await page.keyboard.press('Control+k');
    await page.fill('.palette-input', 'Wartung');
    await page.keyboard.press('Enter');
    await page.waitForSelector('.page[data-page="maintenance"]');
    await page.waitForTimeout(600);
    assert((await page.getAttribute('#nav .nav-group-head[data-group="health"]', 'aria-expanded')) === 'true', 'the group of the open page is open');
    const near = await page.evaluate(() => { const p = document.getElementById('nav-pill').getBoundingClientRect(); const a = document.querySelector('#nav .nav-item[aria-current="page"]').getBoundingClientRect(); return { dy: Math.abs(p.top - a.top), dh: Math.abs(p.height - a.height), op: getComputedStyle(document.getElementById('nav-pill')).opacity }; });
    assert(near.dy < 3 && near.dh < 3 && Number(near.op) > 0.9, 'the pill sits on the open item ' + JSON.stringify(near));
    await shot(page, 'nav-groups-1360');
  });

  test('Navigation 2.2: kurzes Fenster (1360x640) - nur die Gruppe der offenen Seite ist aufgeklappt, alles erreichbar, Zustand bleibt nach dem Neuladen', async (t) => {
    const page = await openApp(t, 'overview', { viewport: { width: 1360, height: 640 } });
    const heads = await page.$$eval('#nav .nav-group-head', hs => hs.map(h => ({ id: h.dataset.group, open: h.getAttribute('aria-expanded') })));
    assert(heads.length === 6, 'six groups');
    assert(heads.filter(h => h.open === 'true').map(h => h.id).join() === 'start', 'compact start: ' + JSON.stringify(heads));
    await page.click('#nav .nav-group-head[data-group="gaming"]');
    await page.waitForTimeout(350);
    await shot(page, 'nav-groups-1360x640');
    const ov = await overflow(page);
    assert(ov.doc <= 0 && ov.main <= 0, 'no overflow: ' + JSON.stringify(ov));
    for (const g of ['optimize', 'health', 'ai', 'system']) await page.click('#nav .nav-group-head[data-group="' + g + '"]');
    await page.waitForTimeout(400);
    const sc = await page.$eval('#nav', n => ({ clipped: n.scrollWidth > n.clientWidth }));
    assert(!sc.clipped, 'no horizontal clipping in the nav');
    await page.$eval('#nav .nav-group-head[data-group="system"]', e => e.scrollIntoView());
    assert(await page.isVisible('#nav .nav-item[data-page="settings"]'), 'the last page is reachable by scrolling');
    await page.click('#nav .nav-group-head[data-group="ai"]');
    await page.waitForTimeout(300);
    await page.reload();
    await page.waitForFunction(() => document.documentElement.classList.contains('ready'));
    await page.waitForSelector('#nav .nav-group-head[data-group="ai"]');
    assert((await page.getAttribute('#nav .nav-group-head[data-group="ai"]', 'aria-expanded')) === 'false', 'folded group stays folded after a reload');
  });

  test('Navigation 2.2: 900x600 (Icon-Leiste) - Gruppen als Haarlinie, alle 19 Seiten erreichbar, nichts läuft über', async (t) => {
    const page = await openApp(t, 'overview', { viewport: { width: 900, height: 600 } });
    const info = await page.evaluate(() => ({ w: document.getElementById('sidebar').getBoundingClientRect().width, labels: Array.from(document.querySelectorAll('.nav-group-label')).filter(e => e.getBoundingClientRect().width > 0).length, items: document.querySelectorAll('#nav .nav-item').length }));
    assert(info.w < 120 && info.labels === 0 && info.items === 19, 'rail without group labels ' + JSON.stringify(info));
    const ov = await overflow(page);
    assert(ov.doc <= 0 && ov.main <= 0, 'no overflow: ' + JSON.stringify(ov));
    await page.$eval('#nav .nav-item[data-page="settings"]', e => e.scrollIntoView());
    await page.click('#nav .nav-item[data-page="settings"]');
    await page.waitForSelector('.page[data-page="settings"]');
    await page.$eval('#nav .nav-item[data-page="maintenance"]', e => e.scrollIntoView());
    await page.click('#nav .nav-item[data-page="maintenance"]');
    await page.waitForSelector('.page[data-page="maintenance"]');
    await shot(page, 'nav-rail-900');
  });

  // ------------------------------------------------------------------ Wartung
  test('Wartung: vier Punkte, alle aus; Einschalten legt eine Aufgabe an, Zeitplan ändern, Neuladen, Ausschalten', async (t) => {
    await fresh(t, async (s, t2) => {
      const page = await openApp(t2, 'maintenance');
      await page.waitForSelector(card('clean'));
      assert((await page.$$('[data-testid="mt-card"]')).length === 4, 'four cards');
      assert((await page.$$eval('[data-testid="mt-card"]', cs => cs.every(c => c.dataset.enabled === 'false'))), 'everything off by default');
      assert(/Nichts geplant/.test(await page.textContent('[data-testid="mt-count"]')), 'count: nothing planned');
      assert(!(await page.$(card('clean') + ' [data-testid="mt-edit"]')), 'no editor while off');
      // on
      await page.click(card('clean') + ' [data-testid="mt-toggle"]');
      await page.waitForSelector(card('clean') + '[data-enabled="true"] [data-testid="mt-edit"]');
      let d = (await api(s, 'GET', '/api/maintenance')).json;
      let c = d.items.find(i => i.id === 'clean');
      assert(c.schedule.enabled && c.task.state === 'active' && c.task.path === '\\VELOX\\Wartung-clean', 'task created: ' + JSON.stringify(c.task));
      assert(/Nächster Lauf/.test(await page.textContent(card('clean') + ' [data-testid="mt-next"]')), 'next run shown');
      assert(/1 Aufgabe aktiv/.test(await page.textContent('[data-testid="mt-count"]')), 'count: 1 active');
      // weekday + time
      await page.click(card('clean') + ' [data-testid="mt-day"] [data-value="3"]');
      await page.waitForFunction(() => document.querySelector('[data-item="clean"] [data-testid="mt-day"] [data-value="3"]').getAttribute('aria-checked') === 'true');
      await page.fill(card('clean') + ' [data-testid="mt-time"]', '20:45');
      await page.waitForFunction(async () => { const r = await (await fetch('/api/maintenance', { headers: { 'X-Velox-Token': sessionStorage.getItem('velox.token') } })).json(); const c = r.items.find(i => i.id === 'clean'); return c.schedule.time === '20:45' && c.schedule.day === 3; }, null, { timeout: 8000 });
      // monthly + startup
      await page.click(card('clean') + ' [data-testid="mt-freq"] [data-value="monthly"]');
      await page.waitForSelector(card('clean') + ' [data-testid="mt-dom"]');
      await page.selectOption(card('clean') + ' [data-testid="mt-dom"]', '15');
      await page.waitForFunction(() => /15\./.test(document.querySelector('[data-item="clean"] .mt-when-chip').textContent), null, { timeout: 8000 });
      await page.click(card('clean') + ' [data-testid="mt-freq"] [data-value="startup"]');
      await page.waitForFunction(() => !document.querySelector('[data-item="clean"] [data-testid="mt-time"]'), null, { timeout: 8000 });
      assert(/Anmeldung/.test(await page.textContent(card('clean') + ' [data-testid="mt-next"]')), 'startup text');
      d = (await api(s, 'GET', '/api/maintenance')).json; c = d.items.find(i => i.id === 'clean');
      assert(c.schedule.freq === 'startup' && c.schedule.dom === 15 && c.schedule.day === 3 && c.schedule.time === '20:45', 'saved: ' + JSON.stringify(c.schedule));
      // survives a reload
      await page.reload();
      await page.waitForSelector(card('clean') + '[data-enabled="true"]');
      assert((await page.getAttribute(card('clean') + ' [data-testid="mt-freq"] [data-value="startup"]', 'aria-checked')) === 'true', 'frequency kept after reload');
      // the change is in the journal list (undoable) and in the Verlauf
      const bk = (await api(s, 'GET', '/api/backups')).json.backups;
      assert(bk.some(b => /Wartung: Reinigung/.test(b.label)), 'journaled: ' + bk.map(b => b.label).slice(0, 4));
      // off again: the Windows task is gone
      await page.click(card('clean') + ' [data-testid="mt-toggle"]');
      await page.waitForSelector(card('clean') + '[data-enabled="false"]');
      d = (await api(s, 'GET', '/api/maintenance')).json;
      assert(d.items.every(i => i.task.state === 'none' && !i.schedule.enabled), 'all tasks removed');
    });
  });

  test('Wartung: ungültige Eingaben werden abgelehnt oder auf sichere Werte gesetzt (API)', async (t) => {
    await fresh(t, async (s) => {
      const bad = await api(s, 'POST', '/api/maintenance/schedule', { item: 'format-c', enabled: true });
      assert(bad.status === 400, 'unknown item: ' + bad.status);
      const r = await api(s, 'POST', '/api/maintenance/schedule', { item: 'score', enabled: true, freq: 'daily', day: 12, dom: 99, time: '99:99' });
      assert(r.status === 200, 'accepted with safe values: ' + r.status);
      const sc = r.json.items.find(i => i.id === 'score').schedule;
      assert(sc.freq === 'weekly' && sc.day === 7 && sc.dom === 1 && /^\d\d:\d\d$/.test(sc.time) && sc.time !== '99:99', 'defaults: ' + JSON.stringify(sc));
      const n = await api(s, 'POST', '/api/maintenance/notify', { notify: 'ja' });
      assert(n.status === 400, 'notify only boolean');
    });
  });

  test('Wartung: „Jetzt ausführen“ meldet das Ergebnis, steht unter „Letzte Läufe“ und im Verlauf', async (t) => {
    await fresh(t, async (s, t2) => {
      const page = await openApp(t2, 'maintenance');
      await page.waitForSelector(card('score'));
      assert(await page.isVisible('[data-testid="mt-runs"] .empty, [data-testid="mt-runs"] .empty-state') || (await page.$$('[data-testid="mt-run-row"]')).length === 0, 'no runs yet');
      await page.click(card('score') + ' [data-testid="mt-run"]');
      await page.waitForFunction(() => /PC-Score/.test(document.getElementById('toasts').textContent), null, { timeout: 90000 });
      await settled(page);
      await page.waitForSelector('[data-testid="mt-run-row"]');
      const txt = await page.textContent('[data-testid="mt-run-row"]');
      assert(/Von Hand/.test(txt) && /PC-Score/.test(txt), 'run row: ' + txt);
      assert(/PC-Score/.test(await page.textContent(card('score') + ' .mt-last')), 'last result on the card');
      await page.click('[data-testid="mt-run-row"] .mt-run-more');
      assert(await page.isVisible('[data-testid="mt-run-row"] .mt-run-items'), 'details open');
      // the run is in the Verlauf under its own filter
      await goPage(page, 'timeline');
      await page.waitForSelector('.tl-event');
      assert((await page.$$('.tl-event[data-type="maintenance"]')).length >= 1, 'timeline has the maintenance event');
      assert(await page.isVisible('.tl-chip[data-group="maintenance"]'), 'filter chip Wartung');
      const last = (await api(s, 'GET', '/api/maintenance/last')).json.last;
      assert(last && last.source === 'manual' && last.items[0].id === 'score', 'last run via API');
    });
  });

  test('Wartung: Windows-Hinweis und Taskleisten-Symbol sind Schalter, standardmäßig Hinweis an und Symbol aus; „Alles entfernen“', async (t) => {
    await fresh(t, async (s, t2) => {
      const page = await openApp(t2, 'maintenance');
      await page.waitForSelector('[data-testid="mt-notify"]');
      assert((await page.getAttribute('[data-testid="mt-notify"]', 'aria-checked')) === 'true', 'notification on by default');
      assert((await page.getAttribute('[data-testid="mt-tray"]', 'aria-checked')) === 'false', 'tray off by default');
      assert((await api(s, 'GET', '/api/bootstrap')).json.settings.minimizeToTray === false, 'setting false in bootstrap');
      await page.click('[data-testid="mt-tray"]');
      await page.waitForFunction(() => document.querySelector('[data-testid="mt-tray"]').getAttribute('aria-checked') === 'true');
      assert((await api(s, 'GET', '/api/bootstrap')).json.settings.minimizeToTray === true, 'minimizeToTray saved');
      await page.click('[data-testid="mt-notify"]');
      await page.waitForFunction(async () => (await (await fetch('/api/maintenance', { headers: { 'X-Velox-Token': sessionStorage.getItem('velox.token') } })).json()).notify === false, null, { timeout: 8000 });
      // plan two, remove all
      await page.click(card('score') + ' [data-testid="mt-toggle"]');
      await page.waitForSelector(card('score') + '[data-enabled="true"]');
      await page.click(card('update') + ' [data-testid="mt-toggle"]');
      await page.waitForSelector(card('update') + '[data-enabled="true"]');
      assert(/2 Aufgaben aktiv/.test(await page.textContent('[data-testid="mt-count"]')), 'two active');
      await page.click('[data-testid="mt-removeall"]');
      await page.waitForSelector('.layer .dialog [data-action="confirm"]');
      await page.click('.layer .dialog [data-action="confirm"]');
      await page.waitForFunction(() => /Nichts geplant/.test(document.querySelector('[data-testid="mt-count"]').textContent), null, { timeout: 15000 });
      const d = (await api(s, 'GET', '/api/maintenance')).json;
      assert(d.items.every(i => !i.schedule.enabled && i.task.state === 'none'), 'everything removed');
    });
  });

  test('Wartung: Seite in zwei Farbthemen bei 900x600 und 1360x880 ohne Überlauf', async (t) => {
    await fresh(t, async (s, t2) => {
      await api(s, 'POST', '/api/maintenance/schedule', { item: 'clean', enabled: true, freq: 'weekly', day: 7, time: '19:00' });
      await api(s, 'POST', '/api/maintenance/schedule', { item: 'doctor', enabled: true, freq: 'monthly', dom: 1, time: '19:15' });
      await api(s, 'POST', '/api/maintenance/schedule', { item: 'update', enabled: true, freq: 'startup' });
      for (const vp of [{ width: 1360, height: 880 }, { width: 900, height: 600 }]) {
        const page = await openApp(t2, 'maintenance', { viewport: vp });
        await page.waitForSelector(card('clean') + '[data-enabled="true"]');
        await page.click(card('score') + ' [data-testid="mt-run"]');
        await page.waitForFunction(() => document.querySelectorAll('[data-testid="mt-run-row"]').length >= 1, null, { timeout: 90000 });
        await settled(page);
        for (const th of ['zitrus', 'tag']) {
          await page.evaluate(async (i) => { const m = await import('/js/theme.js'); await m.applyTheme(i, '#e0457b'); }, th);
          await page.waitForTimeout(700);
          const ov = await overflow(page);
          assert(ov.doc <= 0 && ov.main <= 0, 'maintenance ' + th + ' ' + vp.width + ': overflow ' + JSON.stringify(ov));
          await shot(page, 'maintenance-' + th + '-' + vp.width);
        }
      }
    });
  });
}
