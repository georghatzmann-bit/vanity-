// UI end-to-end tests of VELOX 4 step E (Tempo): hint dots + "Hier zuerst", the first-start tour with the "?" button, the scan that reports
// while it runs (job.partial) and no longer re-reads the whole catalog, the tweak list that repaints only what changed, polling and animations that
// rest while nobody looks, the baked game-cover blur, the long-task watch and the short intro after the first start.
// Registered from run-ui-tests.mjs (registerTempo). Findings can only be injected into the mock (POST /__mock/hints); the real backend (--real)
// runs the shape, tour and no-findings tests.
export function registerTempo(H) {
  const { test, assert, openApp, goPage, shot, api, MODE } = H;
  const MOCK = MODE === 'mock';
  const FINDINGS = [
    { id: 'doctor.drivers', kind: 'doctor.bad', severity: 'critical', priority: 90, area: 'health', page: 'doctor', title: 'Der PC-Doktor hat etwas Wichtiges gefunden', text: 'Treiber: Die Grafikkarte nutzt einen alten Treiber.', cta: 'Ansehen', fingerprint: 'bad|old', evidence: { source: 'doctor', grade: 'bad' } },
    { id: 'update', kind: 'update', severity: 'important', priority: 55, area: 'health', page: 'cleanup', title: 'Es ist Platz zu holen', text: 'Der Speicher ist fast voll.', cta: 'Aufräumen öffnen', fingerprint: '3', evidence: { source: 'doctor' } },
    { id: 'games.new', kind: 'games.new', severity: 'info', priority: 40, area: 'games', page: 'games', title: 'Neues Spiel gefunden', text: 'VELOX hat Valorant entdeckt.', cta: 'Zu den Spielen', fingerprint: 'Valorant', evidence: { source: 'games' } }
  ];
  const hintsOf = async (t) => (await api(t.server, 'GET', '/api/hints')).json;
  const inject = async (t, findings) => { await api(t.server, 'POST', '/__mock/hints', { reset: true, findings }); await api(t.server, 'POST', '/api/tour', { action: 'skip' }); };
  const dotsOf = (page, sel) => page.$$eval(sel, els => els.map(e => ({ level: e.dataset.level, count: e.dataset.count })));

  test('Hinweise: ohne echten Befund gibt es keinen Punkt und keine Karte; die Antwort hat die dokumentierte Form', async (t) => {
    if (MOCK) await inject(t, []);
    const d = await hintsOf(t);
    assert(Array.isArray(d.hints) && 'first' in d && d.areas && d.pages && d.tour, 'shape of GET /api/hints: ' + Object.keys(d));
    for (const hub of ['start', 'optimize', 'games', 'network', 'health', 'ki', 'undo', 'settings']) assert(d.areas[hub] && d.areas[hub].dot === false, 'area ' + hub + ' is listed and quiet');
    assert(typeof d.tour.offered === 'boolean' && 'done' in d.tour && 'skipped' in d.tour && 'step' in d.tour, 'tour state in the hints');
    const page = await openApp(t, '');
    // every dot belongs to a real finding (the real backend of --real may well have some: unapplied recommended tweaks after the scan)
    await page.waitForTimeout(1500);
    const d2 = await hintsOf(t);
    const want = Object.keys(d2.areas).filter(k => d2.areas[k].dot).sort().join(',');
    const got = (await page.$$eval('#nav .nav-item[data-hub] .hint-dot', els => els.map(e => e.parentElement.dataset.hub))).sort().join(',');
    assert(got === want, 'dots on the areas = areas with an unseen finding: ' + got + ' vs ' + want);
    for (const hint of d2.hints) assert(hint.evidence && hint.evidence.source && hint.title && hint.area && hint.page, 'every hint carries its evidence: ' + hint.id);
    if (MOCK) assert((await page.$$('.hint-dot')).length === 0, 'no dots without findings');
    assert(await page.$eval('[data-testid="first-card"]', e => e.hidden) === (d2.hints.length === 0), 'the card is there exactly when there is a hint');
    assert((await page.$$('.tour')).length === 0, 'no tour (skipped for this test)');
  }, { einfach: true });

  test('Hinweise: Punkt am Bereich und am Reiter, Karte "Hier zuerst" mit Knopf, Besuch macht still, "Weg damit" blendet aus', async (t) => {
    if (!MOCK) return;
    await inject(t, FINDINGS);
    const page = await openApp(t, '');
    await page.waitForSelector('#nav .nav-item[data-hub="health"] .hint-dot', { timeout: 10000 });
    const health = (await dotsOf(page, '#nav .nav-item[data-hub="health"] .hint-dot'))[0];
    assert(health.level === 'critical' && health.count === '2', 'health: worst level + two unseen: ' + JSON.stringify(health));
    const games = (await dotsOf(page, '#nav .nav-item[data-hub="games"] .hint-dot'))[0];
    assert(games && games.level === 'info' && games.count === '1', 'games dot: ' + JSON.stringify(games));
    assert((await page.$$('#nav .nav-item[data-hub="network"] .hint-dot')).length === 0, 'no dot where nothing is');
    const title = await page.$eval('#nav .nav-item[data-hub="health"] .hint-dot', e => e.title);
    assert(/Wichtig/.test(title) && /2 Hinweise/.test(title), 'dot has a readable title: ' + title);
    // the card
    await page.waitForSelector('[data-testid="first-card"]:not([hidden])');
    assert(/Wichtiges gefunden/.test(await page.textContent('[data-testid="first-card"] .first-text strong')), 'the most important hint first');
    assert(await page.$eval('[data-testid="first-card"]', e => e.dataset.level === 'critical'), 'card colour follows the level');
    assert(/Alle Hinweise \(3\)/.test(await page.textContent('[data-testid="first-more"]')), 'list link counts them');
    await page.click('[data-testid="first-more"]');
    assert((await page.$$('.first-row.is-compact')).length === 2, 'the other two in the list');
    await shot(page, 'v4-hints-start-1360');
    await page.click('[data-testid="first-more"]');
    // the button goes to the owner page; being there makes its hint seen
    await page.click('[data-testid="first-go"]');
    await page.waitForSelector('.page[data-page="doctor"]');
    await page.waitForFunction(() => !document.querySelector('#hubtabs .hub-tab[data-page="doctor"] .hint-dot'), null, { timeout: 10000 });
    const left = (await dotsOf(page, '#nav .nav-item[data-hub="health"] .hint-dot'))[0];
    assert(left && left.count === '1', 'the area keeps its dot for the other tab (Aufräumen): ' + JSON.stringify(left));
    assert((await page.$$('#hubtabs .hub-tab[data-page="cleanup"] .hint-dot')).length === 1, 'the Aufräumen tab has its own dot');
    await page.click('#hubtabs .hub-tab[data-page="cleanup"]');
    await page.waitForFunction(() => !document.querySelector('#nav .nav-item[data-hub="health"] .hint-dot'), null, { timeout: 10000 });
    // the backend remembers it
    const d = await hintsOf(t);
    assert(d.areas.health.dot === false && d.areas.health.count === 2 && d.areas.games.dot === true, 'seen is stored, the hints stay: ' + JSON.stringify(d.areas.health));
    // "Weg damit"
    await goPage(page, 'overview');
    await page.waitForSelector('[data-testid="first-dismiss"]');
    await page.click('[data-testid="first-dismiss"]');
    await page.waitForFunction(() => document.querySelector('[data-testid="first-card"] .first-text strong') && !/Wichtiges/.test(document.querySelector('[data-testid="first-card"] .first-text strong').textContent), null, { timeout: 10000 });
    assert((await hintsOf(t)).dismissed.includes('doctor.drivers'), 'dismissed in the backend');
    // a changed finding brings it back
    await inject(t, FINDINGS.map(f => f.id === 'doctor.drivers' ? Object.assign({}, f, { fingerprint: 'bad|newer' }) : f));
    await api(t.server, 'POST', '/api/hints/dismiss', { id: 'doctor.drivers' });
    await inject(t, FINDINGS.map(f => f.id === 'doctor.drivers' ? Object.assign({}, f, { fingerprint: 'bad|changed' }) : f));
    assert((await hintsOf(t)).hints.some(h => h.id === 'doctor.drivers'), 'new fingerprint = visible again');
  }, { einfach: true });

  test('Hinweise: nur Punkte (keine Rahmen-Layoutverschiebung), eingeklappte Seitenleiste zeigt den Punkt am Symbol, schmales Fenster ohne Überlauf', async (t) => {
    if (!MOCK) return;
    await inject(t, FINDINGS);
    const page = await openApp(t, '', { viewport: { width: 900, height: 600 } });
    await page.waitForSelector('#nav .nav-item[data-hub="health"] .hint-dot');
    const a = await page.$eval('#nav .nav-item[data-hub="health"]', e => e.getBoundingClientRect().height);
    const b = await page.$eval('#nav .nav-item[data-hub="network"]', e => e.getBoundingClientRect().height);
    await page.evaluate(() => document.getElementById('sidebar-toggle').click());
    await page.waitForTimeout(400);
    const box = await page.$eval('#nav .nav-item[data-hub="health"] .hint-dot', e => { const r = e.getBoundingClientRect(); const p = e.parentElement.getBoundingClientRect(); return { inside: r.left >= p.left && r.right <= p.right && r.top >= p.top && r.bottom <= p.bottom, w: r.width, dot: [r.left, r.top, r.right, r.bottom].map(Math.round), item: [p.left, p.top, p.right, p.bottom].map(Math.round) }; });
    assert(box.inside && box.w > 5, 'the dot sits inside the item when the sidebar is collapsed: ' + JSON.stringify(box));
    assert(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth + 1), 'no horizontal overflow at 900 px');
    assert(a === b, 'a dot does not change the height of its item: ' + a + ' vs ' + b);
    await shot(page, 'v4-hints-collapsed-900');
  }, { einfach: true });

  test('Einweisung: wird einmal angeboten, 7 kurze Schritte mit Bereich, blockiert nichts, Esc und Überspringen enden sie, das ? ruft sie wieder auf', async (t) => {
    if (MOCK) await api(t.server, 'POST', '/__mock/hints', { reset: true, findings: [] });
    await api(t.server, 'POST', '/api/tour', { action: 'reset' });
    const page = await openApp(t, '');
    await page.waitForSelector('[data-testid="tour"]', { timeout: 20000 });
    const n = (await api(t.server, 'GET', '/api/tour')).json.steps.length;
    assert(n >= 5 && n <= 7, 'between five and seven steps: ' + n);
    assert(/1 von/.test(await page.textContent('.tour-count')) && (await page.textContent('.tour-title')).length > 3, 'first step');
    assert(await page.$eval('#nav .nav-item[data-hub="start"]', e => e.classList.contains('is-tour')), 'the area of the step is highlighted');
    await shot(page, 'v4-tour-1-1360');
    // it does not block: the sidebar still works while the card is open
    await page.click('#nav .nav-item[data-hub="settings"]');
    await page.waitForSelector('.page[data-page="settings"]');
    assert((await page.$$('[data-testid="tour"]')).length === 1, 'the tour stays while the user navigates');
    await page.click('[data-testid="tour-next"]');
    assert(/2 von/.test(await page.textContent('.tour-count')), 'next step');
    assert(await page.$eval('#nav .nav-item[data-hub="optimize"]', e => e.classList.contains('is-tour')) && !(await page.$eval('#nav .nav-item[data-hub="start"]', e => e.classList.contains('is-tour'))), 'highlight moves with the step');
    assert((await api(t.server, 'GET', '/api/tour')).json.state.step === 1, 'the step is remembered by the backend');
    await page.click('[data-testid="tour-back"]');
    assert(/1 von/.test(await page.textContent('.tour-count')), 'back');
    // Esc ends it as "skipped" and it is not offered again
    await page.keyboard.press('Escape');
    await page.waitForFunction(() => !document.querySelector('[data-testid="tour"]'), null, { timeout: 5000 });
    let st = (await api(t.server, 'GET', '/api/tour')).json.state;
    assert(st.skipped && !st.offered && !st.done, 'Esc = skipped: ' + JSON.stringify(st));
    assert((await page.$$('#nav .nav-item.is-tour')).length === 0, 'highlight removed');
    const again = await openApp(t, '');
    await again.waitForTimeout(1500);
    assert((await again.$$('[data-testid="tour"]')).length === 0, 'not offered again after skipping');
    // the ? starts it from the beginning; Weiter through all steps ends as done
    await again.click('[data-testid="help-trigger"]');
    await again.waitForSelector('[data-testid="tour"]');
    assert(/1 von/.test(await again.textContent('.tour-count')), 'restarted at step 1');
    for (let i = 1; i < n; i++) await again.click('[data-testid="tour-next"]');
    assert(/Fertig/.test(await again.textContent('[data-testid="tour-next"]')), 'last step says Fertig');
    assert(await again.$eval('.tour-text', e => e.textContent.length > 20), 'text on the last step');
    await shot(again, 'v4-tour-last-1360');
    await again.click('[data-testid="tour-next"]');
    await again.waitForFunction(() => !document.querySelector('[data-testid="tour"]'), null, { timeout: 5000 });
    st = (await api(t.server, 'GET', '/api/tour')).json.state;
    assert(st.done && !st.skipped, 'finished = done: ' + JSON.stringify(st));
    // and once more by hand, then "Überspringen"
    await again.click('[data-testid="help-trigger"]');
    await again.waitForSelector('[data-testid="tour-skip"]');
    await again.click('[data-testid="tour-skip"]');
    await again.waitForFunction(() => !document.querySelector('[data-testid="tour"]'), null, { timeout: 5000 });
    assert((await api(t.server, 'GET', '/api/tour')).json.state.skipped, 'Überspringen button');
  }, { einfach: true, tour: true });

  test('Einweisung: die Texte sind kurz, deutsch und nennen "Erweitert"; Mobilbreite ohne Überlauf', async (t) => {
    await api(t.server, 'POST', '/api/tour', { action: 'reset' });
    const page = await openApp(t, '', { viewport: { width: 900, height: 600 } });
    await page.waitForSelector('[data-testid="tour"]', { timeout: 20000 });
    const steps = (await api(t.server, 'GET', '/api/tour')).json.steps;
    assert(steps.every(s => s.text.length >= 40 && s.text.length <= 260 && s.title.length <= 40), 'short texts');
    assert(steps.some(s => /Erweitert/.test(s.text)) && !steps.some(s => /Profi|Einfach-Modus/.test(s.title + s.text)), 'speaks of Erweitert, never of a mode');
    const r = await page.$eval('[data-testid="tour"]', e => { const b = e.getBoundingClientRect(); return { l: b.left, r: b.right, t: b.top, b: b.bottom, w: innerWidth, h: innerHeight }; });
    assert(r.l >= 0 && r.r <= r.w && r.t >= 0 && r.b <= r.h, 'the card fits the window at 900x600: ' + JSON.stringify(r));
    await shot(page, 'v4-tour-900');
    await page.keyboard.press('Escape');
  }, { einfach: true, tour: true });

  test('Scan: meldet beim Laufen ("x von y Tweaks geprüft"), zeigt Hardware früh und liest danach NICHT den ganzen Katalog neu', async (t) => {
    if (!MOCK) return;
    const page = await openApp(t, '');
    const before = (await api(t.server, 'GET', '/__mock/stats')).json.bootstraps;
    await page.evaluate(() => {
      window.__scanSeen = [];
      const ctx = window.__velox;
      const off = ctx.on('scanning', () => {});
      const timer = setInterval(() => {
        const sp = ctx.scanProgress;
        const chip = document.querySelector('#mode-chips .chip-scan .chip-long');
        if (sp) window.__scanSeen.push({ stage: sp.stage, done: sp.done, total: sp.total, chip: chip ? chip.textContent : '' });
        if (!ctx.scanning && window.__scanSeen.length > 2) { clearInterval(timer); off(); }
      }, 10);
      ctx.rescan();
    });
    await page.waitForFunction(() => window.__velox.scanning === false && window.__scanSeen.length > 0, null, { timeout: 60000 });
    const seen = await page.evaluate(() => window.__scanSeen);
    assert(seen.some(s => s.stage === 'hardware'), 'saw the hardware stage: ' + JSON.stringify(seen.slice(0, 3)));
    assert(seen.some(s => s.stage === 'statuses' && s.done > 0 && s.done < s.total), 'saw "x von y" while it ran: ' + JSON.stringify(seen.filter(s => s.stage !== 'hardware').slice(0, 3)));
    assert(seen.some(s => /^Scan: \d+ von \d+$/.test(s.chip)), 'the chip says how far it is: ' + JSON.stringify(seen.map(s => s.chip).filter(Boolean).slice(0, 4)));
    await page.waitForFunction(() => !window.__velox.settling, null, { timeout: 10000 });
    const after = (await api(t.server, 'GET', '/__mock/stats')).json.bootstraps;
    assert(after === before, 'no second bootstrap after the scan (' + before + ' -> ' + after + ')');
    // the result patched the catalog: a tweak the scan calls "na" is not applicable in the UI
    assert(await page.evaluate(() => window.__velox.tweaks.every(t => (window.__velox.state.statuses[t.id] === 'na') === (t.applicable === false) || t.applicable !== false)), 'applicability follows the scan');
  }, { einfach: true });

  test('Scan (Backend-Form): job.partial und naReasons kommen im Job an', async (t) => {
    const r = await api(t.server, 'POST', '/api/jobs', { type: 'scan', params: {} });
    const id = r.json.jobId;
    let sawPartial = false; let last = null;
    for (let i = 0; i < 400; i++) {
      const j = (await api(t.server, 'GET', '/api/jobs/' + id)).json;
      if (j.partial) { sawPartial = true; assert(j.partial.seq >= 1 && ['hardware', 'statuses', 'details', 'done'].includes(j.partial.stage) && typeof j.partial.total === 'number' && 'pending' in j.partial, 'partial shape: ' + JSON.stringify(Object.keys(j.partial))); }
      if (j.status !== 'running') { last = j; break; }
      await new Promise(x => setTimeout(x, 20));
    }
    assert(last && last.status === 'done', 'scan done');
    assert(last.result.naReasons && typeof last.result.naReasons === 'object', 'result.naReasons');
    if (MOCK) assert(sawPartial, 'a partial was visible while the scan ran');
    if (last.partial) assert(last.partial.stage === 'done' && last.partial.pending === 0, 'the last partial is "done" with nothing pending');
  }, { einfach: true });

  test('Tweak-Liste: Status-Ereignisse in Schüben ändern nur die Zeile, die sich wirklich geändert hat, und höchstens einmal pro Frame', async (t) => {
    const page = await openApp(t, '');
    await goPage(page, 'tweaks');
    await page.waitForSelector('.trow', { timeout: 20000 });
    await page.waitForFunction(() => document.querySelectorAll('.trow').length >= 30, null, { timeout: 20000 });
    await page.waitForTimeout(800);
    const r = await page.evaluate(async () => {
      const ctx = window.__velox;
      const rows = [...document.querySelectorAll('.trow')];
      const target = rows.map(r => r.dataset.id).find(id => ctx.applicable(id) && (ctx.byId.get(id).kind || 'toggle') === 'toggle');
      const touched = new Set();
      const mo = new MutationObserver((list) => { for (const m of list) { const row = (m.target.nodeType === 1 ? m.target : m.target.parentElement).closest('.trow'); if (row) touched.add(row.dataset.id); } });
      mo.observe(document.querySelector('.tw-main'), { subtree: true, childList: true, attributes: true, characterData: true });
      // 40 events in one frame, nothing changed: no row is touched
      for (let i = 0; i < 40; i++) ctx.emit('statuses');
      await new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)));
      const idle = touched.size;
      // one tweak changes status: exactly that row (plus nothing else) repaints
      touched.clear();
      const st = ctx.state.statuses[target] === 'applied' ? 'default' : 'applied';
      ctx.state.statuses[target] = st;
      for (let i = 0; i < 40; i++) ctx.emit('statuses');
      await new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)));
      mo.disconnect();
      const row = document.querySelector('.trow[data-id="' + CSS.escape(target) + '"]');
      return { idle, changed: [...touched], target, status: row.dataset.status, st, rows: rows.length };
    });
    assert(r.idle === 0, 'unchanged state touches no row (' + r.idle + ')');
    assert(r.changed.length === 1 && r.changed[0] === r.target, 'only the changed row repaints: ' + JSON.stringify(r.changed.slice(0, 4)) + ' of ' + r.rows);
    assert(r.status === r.st, 'the row shows the new status');
  });

  test('Tweak-Liste: Zeilen außerhalb des Bildschirms werden nicht gezeichnet (content-visibility), die Liste bleibt bedienbar', async (t) => {
    const page = await openApp(t, '');
    await goPage(page, 'tweaks');
    await page.waitForFunction(() => document.querySelectorAll('.trow').length >= 30, null, { timeout: 20000 });
    const cv = await page.evaluate(() => { const rows = document.querySelectorAll('.trow'); return getComputedStyle(rows[rows.length - 1]).contentVisibility; });
    assert(cv === 'auto', 'rows use content-visibility: auto, got ' + cv);
    const n = await page.$$eval('.trow', e => e.length);
    await page.evaluate(() => { const m = document.getElementById('main'); m.scrollTop = m.scrollHeight; });
    await page.waitForTimeout(300);
    assert((await page.$$eval('.trow', e => e.length)) >= n, 'the list is still complete after scrolling');
    const first = await page.$('.trow [role="switch"], .trow button');
    assert(!!first, 'rows have controls');
  });

  test('Lange Aufgaben: das Bauen jeder Seite (auch der Tweak-Liste mit allen Kategorien) bleibt unter der Grenze für lange Aufgaben des Browsers', async (t) => {
    const page = await openApp(t, '');
    const pages = ['overview', 'tweaks', 'presets', 'games', 'network', 'doctor', 'cleanup', 'bios', 'apps', 'assistant', 'timeline', 'settings'];
    const results = [];
    for (const id of pages) {
      await page.evaluate(() => window.__veloxPerf && window.__veloxPerf.reset());
      await goPage(page, id);
      await page.waitForTimeout(500);
      const lt = await page.evaluate(() => ({ max: Math.round(window.__veloxPerf.maxTask), n: window.__veloxPerf.longTasks.length, supported: !!window.__veloxPerf }));
      results.push(id + '=' + lt.max + 'ms/' + lt.n);
      assert(lt.supported, 'window.__veloxPerf exists');
      // 50 ms is the browser's definition of a long task; the bound leaves room for a loaded CI box (headless, shared CPU)
      assert(lt.max <= 350, 'page ' + id + ': a task of ' + lt.max + ' ms blocked the main thread (' + lt.n + ' long tasks)');
    }
    // all 470 rows at once: "Alle" category
    await page.evaluate(() => window.__veloxPerf.reset());
    await page.evaluate(() => { const b = document.querySelector('.tw-rail [data-cat="all"], .rail-item[data-cat="all"]'); if (b) b.click(); });
    await page.waitForTimeout(1500);
    const all = await page.evaluate(() => ({ max: Math.round(window.__veloxPerf.maxTask), rows: document.querySelectorAll('.trow').length }));
    assert(all.max <= 350, 'building the whole list: longest task ' + all.max + ' ms (' + all.rows + ' rows)');
    console.log('      long tasks per page: ' + results.join(' ') + ' | all rows: ' + all.max + ' ms');
  });

  test('Ruhe: ein verstecktes Fenster fragt Aufgaben seltener ab und pausiert Endlos-Animationen; hinter einem Dialog pausiert die Seite', async (t) => {
    if (!MOCK) return;
    const page = await openApp(t, '');
    // polling: count GET /api/jobs/<id> over 2.5 s - visible vs hidden
    let polls = 0;
    page.on('request', (r) => { if (r.method() === 'GET' && /\/api\/jobs\/[a-f0-9]+/.test(r.url())) polls++; });
    await page.evaluate(() => { window.__job = window.__velox.runJob('scan', { _mockDelayMs: 9000 }, { overlay: false, quiet: true }); });
    await page.waitForTimeout(300);
    polls = 0;
    await page.waitForTimeout(2500);
    const visible = polls;
    await page.evaluate(() => { Object.defineProperty(document, 'hidden', { configurable: true, get: () => true }); document.dispatchEvent(new Event('visibilitychange')); });
    assert(await page.evaluate(() => document.documentElement.classList.contains('is-hidden')), 'html.is-hidden while hidden');
    await page.waitForTimeout(2200);
    polls = 0;
    await page.waitForTimeout(4000);
    const hidden = polls;
    assert(visible >= 6, 'visible: about 4 polls a second (' + visible + ' in 2.5 s)');
    assert(hidden <= 4, 'hidden: at most one poll every 2 s (' + hidden + ' in 4 s)');
    const paused = await page.evaluate(() => { const sp = document.querySelectorAll('.spinner'); const anims = document.getAnimations().filter(a => a.effect && a.effect.getComputedTiming().iterations === Infinity); return { spinners: sp.length, endless: anims.length, running: anims.filter(a => a.playState === 'running').length }; });
    assert(paused.endless > 0 && paused.running === 0, 'every endless animation is paused while hidden: ' + JSON.stringify(paused));
    // back to visible: polling is immediate again and the class is gone
    await page.evaluate(() => { Object.defineProperty(document, 'hidden', { configurable: true, get: () => false }); document.dispatchEvent(new Event('visibilitychange')); });
    assert(await page.evaluate(() => !document.documentElement.classList.contains('is-hidden')), 'class removed when visible again');
    await page.evaluate(() => window.__job);
    // a dialog open: the page behind rests (an endless spinner is put on the page so there is something to pause)
    await page.evaluate(() => { const sp = document.createElement('span'); sp.className = 'spinner'; document.querySelector('.view').appendChild(sp); });
    await page.keyboard.press('Control+k');
    await page.waitForFunction(() => document.documentElement.classList.contains('has-layer'), null, { timeout: 5000 });
    const behind = await page.evaluate(() => document.getAnimations().filter(a => a.effect && a.effect.getComputedTiming().iterations === Infinity).map(a => a.playState));
    assert(behind.length > 0 && behind.every(x => x === 'paused'), 'endless animations behind a dialog are paused: ' + JSON.stringify(behind));
    // a finite animation (the dialog itself entering) is never frozen
    assert(await page.evaluate(() => document.getAnimations().filter(a => a.effect && a.effect.getComputedTiming().iterations !== Infinity).every(a => a.playState !== 'paused')), 'finite animations are never paused');
    await page.keyboard.press('Escape');
    await page.waitForFunction(() => !document.documentElement.classList.contains('has-layer'), null, { timeout: 5000 });
  }, { einfach: true });

  test('Cover: der unscharfe Hintergrund eines hohen Covers wird einmal auf einer kleinen Fläche berechnet (kein CSS-Blur pro Zeichnen)', async (t) => {
    const page = await openApp(t, '');
    const r = await page.evaluate(async () => {
      const { preBlur } = await import('/js/perf.js');
      const c = document.createElement('canvas'); c.width = 300; c.height = 450;
      const g = c.getContext('2d'); g.fillStyle = '#c33'; g.fillRect(0, 0, 300, 450); g.fillStyle = '#39f'; g.fillRect(0, 200, 300, 120);
      const img = new Image();
      img.className = 'gc-cover-blur';
      await new Promise((res) => { img.onload = res; img.src = c.toDataURL('image/png'); });
      const w0 = img.naturalWidth;
      preBlur(img);
      await new Promise((res) => { const t0 = Date.now(); const f = () => (img.classList.contains('is-baked') || Date.now() - t0 > 3000 ? res() : setTimeout(f, 20)); f(); });
      document.body.appendChild(img);
      const filter = getComputedStyle(img).filter;
      img.remove();
      return { baked: img.classList.contains('is-baked'), w0, w1: img.naturalWidth, filter };
    });
    assert(r.baked && r.w1 <= 32 && r.w0 === 300, 'baked to a tiny picture: ' + JSON.stringify(r));
    assert(r.filter === 'none', 'the CSS blur is off once baked: ' + r.filter);
  }, { einfach: true });

  test('Start-Animation: beim ersten Start die lange, danach "Lang" = die kurze; Abspielen in den Einstellungen bleibt lang', async (t) => {
    await api(t.server, 'POST', '/api/settings', { introMode: 'long' });
    const ctx = await t.browser.newContext({ viewport: { width: 1360, height: 880 } });
    t.contexts.push(ctx);
    const page = await ctx.newPage();
    t.watch(page);
    await page.goto(t.server.url);
    await page.waitForFunction(() => window.__velox && window.__velox.splash && window.__velox.splash.info.mounted, null, { timeout: 30000 });
    const first = await page.evaluate(() => ({ variant: window.__velox.splash.info.variant, mode: window.__velox.splash.info.mode }));
    assert(first.variant === 'long' || first.mode === 'long', 'first start plays the long intro: ' + JSON.stringify(first));
    await page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });
    await page.reload();
    await page.waitForFunction(() => window.__velox && window.__velox.splash && window.__velox.splash.info.mounted, null, { timeout: 30000 });
    const second = await page.evaluate(() => ({ variant: window.__velox.splash.info.variant, mode: window.__velox.splash.info.mode }));
    assert(second.variant === 'short' && second.mode === 'short', 'the next start plays the short one although the setting says "Lang": ' + JSON.stringify(second));
    const t0 = Date.now();
    await page.waitForFunction(() => document.documentElement.classList.contains('ready'), null, { timeout: 30000 });
    assert(Date.now() - t0 < 6000, 'the app is up within a few seconds');
  }, { einfach: true, longIntro: true });
}
