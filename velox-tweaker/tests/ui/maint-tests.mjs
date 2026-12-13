// UI end-to-end tests of the sidebar (VELOX 4: areas and tabs; it was the grouped sidebar of 2.2) and of the Wartung page (geplante Aufgaben, Jetzt ausführen, Hinweise,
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
  test('Navigation 4: Bereiche statt Gruppen - jede Seite per Klick, die Markierung sitzt auf dem Bereich, der Reiter auf der Seite', async (t) => {
    const page = await openApp(t, 'overview', { viewport: { width: 1360, height: 880 } });
    const hubs = await page.$$eval('#nav .nav-item', as => as.map(a => ({ hub: a.dataset.hub, label: a.querySelector('.nav-label').textContent })));
    assert(hubs.map(h => h.label).join(',') === 'Start,Optimieren,Spiele,Netzwerk,BIOS,Gesundheit,KI,Rückgängig,Einstellungen', 'area labels: ' + hubs.map(h => h.label));
    assert((await page.$$('#nav .nav-group, #nav .nav-group-head, #nav .nav-num')).length === 0, 'no groups, no folding, no numbers');
    // every tab of every area opens (Erweitert is open in this suite, so every tab is there)
    const all = [];
    for (const h of hubs) {
      await page.click('#nav .nav-item[data-hub="' + h.hub + '"]');
      await page.waitForFunction((x) => document.getElementById('hubbar').dataset.hub === x, h.hub, { timeout: 10000 });
      await page.waitForTimeout(350);
      const tabs = await page.$$eval('#hubtabs .hub-tab', as => as.map(a => a.dataset.page));
      for (const id of (tabs.length ? tabs : [await page.$eval('.page', e => e.dataset.page)])) { all.push(id); await goPage(page, id); assert((await page.getAttribute('#nav .nav-item[data-hub="' + h.hub + '"]', 'aria-current')) === 'page', id + ': its area is current'); }
    }
    assert(all.length === 21 && new Set(all).size === 21, '21 distinct pages (4.2.3: + BIOS-Update), each in exactly one area: ' + all.length);
    await goPage(page, 'maintenance');
    assert((await page.textContent('#topbar-title')) === 'Gesundheit', 'Wartung sits in Gesundheit');
    await page.waitForTimeout(600);
    const near = await page.evaluate(() => { const p = document.getElementById('nav-pill').getBoundingClientRect(); const a = document.querySelector('#nav .nav-item[aria-current="page"]').getBoundingClientRect(); return { dy: Math.abs(p.top - a.top), dh: Math.abs(p.height - a.height), op: getComputedStyle(document.getElementById('nav-pill')).opacity }; });
    assert(near.dy < 3 && near.dh < 3 && Number(near.op) > 0.9, 'the pill sits on the open area ' + JSON.stringify(near));
    // the tab bar: the open tab is marked, a tab is a link (keyboard: focus + Enter)
    assert((await page.$eval('#hubtabs .hub-tab[aria-current="page"]', a => a.dataset.page)) === 'maintenance', 'the open tab is marked');
    await page.focus('#hubtabs .hub-tab[data-page="cleanup"]');
    await page.keyboard.press('Enter');
    await page.waitForSelector('.page[data-page="cleanup"]');
    await shot(page, 'nav-areas-1360');
  });

  test('Navigation 4: kurzes Fenster (1360x640) - die ganze Seitenleiste passt ohne Scrollen, nichts läuft über', async (t) => {
    const page = await openApp(t, 'overview', { viewport: { width: 1360, height: 640 } });
    const fit = await page.$eval('#nav', n => ({ scrolls: n.scrollHeight > n.clientHeight + 1, clipped: n.scrollWidth > n.clientWidth, items: n.querySelectorAll('.nav-item').length }));
    assert(fit.items === 9 && !fit.scrolls && !fit.clipped, 'nine items (eight areas + Einstellungen, 4.2.3) fit without scrolling: ' + JSON.stringify(fit));
    assert(await page.isVisible('#nav .nav-item[data-hub="settings"]'), 'Einstellungen is visible at the foot');
    const ov = await overflow(page);
    assert(ov.doc <= 0 && ov.main <= 0, 'no overflow: ' + JSON.stringify(ov));
    await shot(page, 'nav-areas-1360x640');
  });

  test('Navigation 4: 900x600 (Icon-Leiste) - neun Symbole (acht Bereiche + Einstellungen), Reiter und „Erweitert“ passen, alle Seiten erreichbar, nichts läuft über', async (t) => {
    const page = await openApp(t, 'overview', { viewport: { width: 900, height: 600 } });
    const info = await page.evaluate(() => ({ w: document.getElementById('sidebar').getBoundingClientRect().width, labels: Array.from(document.querySelectorAll('#nav .nav-label')).filter(e => Number(getComputedStyle(e).opacity) > 0.05).length, items: document.querySelectorAll('#nav .nav-item').length, scrolls: document.getElementById('nav').scrollHeight > document.getElementById('nav').clientHeight + 1 }));
    assert(info.w < 120 && info.labels === 0 && info.items === 9 && !info.scrolls, 'icon rail ' + JSON.stringify(info));
    for (const id of ['settings', 'maintenance', 'restorepoints', 'lab', 'share']) {
      await goPage(page, id);
      const ov = await overflow(page);
      assert(ov.doc <= 0 && ov.main <= 0 && !ov.offenders.length, id + ': no overflow ' + JSON.stringify(ov));
      const bar = await page.evaluate(() => { const b = document.getElementById('hubbar'); const s = document.getElementById('hub-advanced'); const r = s.getBoundingClientRect(); return { hidden: b.hidden, right: r.right, vw: innerWidth, sw: s.hidden }; });
      assert(bar.hidden || bar.sw || bar.right <= bar.vw, id + ': the Erweitert switch is on screen ' + JSON.stringify(bar));
    }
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
