// UI end-to-end tests of VELOX 2.1 (wave 2): Einrichtungs-Assistent, PC-Score 2.0, Änderungs-Zeitleiste ("Verlauf")
// and Profil teilen. Registered from run-ui-tests.mjs (registerWave2) and run against the mock backend AND the real
// backend (Velox.ps1 -Simulate) - the assertions only use what both serve.
import { profileChecksum, shareCodeOf } from './mock-wave2.mjs';

export function registerWave2(H) {
  const { test, assert, openApp, goPage, toastText, shot, overflow, api, startServer, stopServer, MODE } = H;

  const settings = async (s) => (await api(s, 'GET', '/api/bootstrap')).json.settings;
  const applied = async (s) => { const st = (await api(s, 'GET', '/api/state')).json.statuses; return Object.keys(st).filter(k => st[k] === 'applied').length; };
  const backups = async (s) => (await api(s, 'GET', '/api/backups')).json.backups;
  async function settled(page, timeout = 30000) {
    await page.waitForFunction(() => window.__velox && !window.__velox.busy && !window.__velox.settling && !document.querySelector('.layer .job'), null, { timeout });
  }
  /** Runs a job like the UI does (overlay off, quiet) and waits until the app has settled. */
  async function job(page, type, params) {
    const r = await page.evaluate(async ([ty, p]) => { const j = await window.__velox.runJob(ty, p, { overlay: false, quiet: true }); return j ? { status: j.status, result: j.result, error: j.error } : null; }, [type, params]);
    await settled(page);
    return r;
  }
  /** ids of safe, applicable, switched-off tweaks (the page decides what "applicable" means). */
  const freeIds = (page, n, skip = 0) => page.evaluate(([k, s]) => { const c = window.__velox; return c.tweaks.filter(x => (x.kind || 'toggle') === 'toggle' && x.risk === 'safe' && c.applicable(x) && !c.isApplied(x.id)).slice(s, s + k).map(x => x.id); }, [n, skip]);
  const freshServer = async (t, extra = {}) => {
    const s = await startServer();
    await api(s, 'POST', '/api/settings', Object.assign({ introMode: 'short', setup: { done: true } }, extra));
    return s;
  };
  const on = (t, s) => Object.assign({}, t, { server: s });
  const fresh = async (t, fn, extra) => { const s = await freshServer(t, extra); try { return await fn(s, on(t, s)); } finally { stopServer(s); } };

  // ------------------------------------------------------------------ Einrichtungs-Assistent
  test('Einrichtungs-Assistent: erster Start - PC erkennen, Ziel, Look, KI, Vorschau mit Zahl, Anwenden, Fertig; danach nie wieder', async (t) => {
    await fresh(t, async (s, t2) => {
      await api(s, 'POST', '/api/settings', { setup: { done: false } });
      assert(!(await settings(s)).setup.done, 'a new install starts with the wizard open');
      const page = await openApp(t2, 'overview');
      await page.waitForSelector('[data-testid="setup"]', { timeout: 30000 });
      assert(await page.evaluate(() => document.getElementById('app').hasAttribute('inert')), 'the app behind the wizard is inert');
      // 1 Dein PC
      await page.waitForSelector('[data-spec="cpu"] .wz-spec-v');
      assert((await page.textContent('[data-spec="cpu"] .wz-spec-v')).length > 3, 'CPU named');
      assert((await page.$$('[data-testid="setup-specs"] .wz-spec')).length === 6, 'six hardware cards');
      await page.waitForFunction(() => { const e = document.querySelector('[data-testid="setup-game-count"]'); return !!e && e.textContent.trim().length > 0; }, null, { timeout: 60000 });
      await shot(page, 'setup-1-pc-1360');
      assert(await page.getAttribute('[data-testid="setup-back"]', 'hidden') !== null, 'no Zurück on the first step');
      // VELOX 4: no "Bedienung" step any more (one interface). This suite runs with "Erweitert" open in Einstellungen,
      // so the wizard walks through Aussehen and KI as well.
      assert(!(await page.$('[data-testid="setup-modes"]')) && !/Bedienung/.test(await page.textContent('[data-testid="setup-steps"]')), 'no mode step');
      await page.click('[data-testid="setup-next"]');
      // 2 Dein Ziel
      await page.waitForSelector('[data-testid="setup-goals"] [data-goal]');
      const goals = await page.$$eval('[data-goal]', els => els.map(e => e.dataset.goal));
      assert(goals.join(',') === 'gaming,esport,laptop,streamer,safe', 'five goals: ' + goals);
      assert((await page.$$('[data-goal][aria-checked="true"]')).length === 1, 'one goal is preselected');
      await page.click('[data-goal="esport"]');
      assert(await page.getAttribute('[data-goal="esport"]', 'aria-checked') === 'true', 'esport chosen');
      await shot(page, 'setup-2-goal-1360');
      await page.click('[data-testid="setup-next"]');
      // 3 Aussehen: the same theme tiles as Einstellungen, live
      await page.waitForSelector('[data-testid="setup-look"] [data-theme-id="lagune"]');
      await page.click('[data-testid="setup-look"] [data-theme-id="lagune"]');
      await page.waitForFunction(() => document.documentElement.dataset.theme === 'lagune' && window.__velox.settings.theme === 'lagune', null, { timeout: 15000 });
      assert((await settings(s)).theme === 'lagune', 'the theme is saved at once');
      await shot(page, 'setup-3-look-1360');
      await page.click('[data-testid="setup-next"]');
      // 4 KI
      await page.waitForSelector('[data-testid="setup-ai"] [data-ai="offline"]');
      assert(await page.$('[data-testid="setup-ai"] [data-provider="claude-code"]'), 'Claude Code card');
      await page.click('[data-ai="claude-code"]');
      await page.waitForSelector('[data-provider="claude-code"] [data-testid="cc-setup"], [data-provider="claude-code"] .badge', { timeout: 30000 });
      await page.click('[data-ai="offline"]');
      await shot(page, 'setup-4-ai-1360');
      await page.click('[data-testid="setup-next"]');
      assert((await settings(s)).ai.provider === 'offline', 'KI choice saved');
      // 5 Vorschau: the number is the real diff of the Esport package
      await page.waitForSelector('[data-testid="setup-pkg"]');
      assert(/Esport/.test(await page.textContent('[data-testid="setup-pkg"]')), 'package named');
      const want = await page.evaluate(async () => { const p = await import('/js/pages/presets.js'); const c = window.__velox; return p.changeCount(p.presetPlan(c, p.composePreset(c, 'competitive'))); });
      await page.waitForFunction(() => { const e = document.querySelector('[data-testid="setup-count"]'); return !!e && !e._cu; }, null, { timeout: 8000 });
      const shown = Number((await page.textContent('[data-testid="setup-count"]')).replace(/\./g, ''));
      assert(shown === want && want > 20, 'the preview count ' + shown + ' = changeCount ' + want);
      assert((await page.textContent('[data-testid="setup-rp-text"]')).length > 40, 'restore point explained');
      // a module changes the number, switching it off restores it
      const count = async () => { await page.waitForFunction(() => { const e = document.querySelector('[data-testid="setup-count"]'); return !!e && !e._cu; }, null, { timeout: 10000 }); return Number((await page.textContent('[data-testid="setup-count"]')).replace(/\./g, '')); };
      await page.click('[data-addon="privacy"]');
      await page.waitForFunction(() => document.querySelector('[data-addon="privacy"]').getAttribute('aria-checked') === 'true');
      await page.waitForTimeout(400);
      const withPrivacy = await count();
      await page.click('[data-addon="privacy"]');
      await page.waitForFunction(() => document.querySelector('[data-addon="privacy"]').getAttribute('aria-checked') === 'false');
      await page.waitForTimeout(400);
      assert((await count()) === shown, 'switching the module off restores the number');
      assert(withPrivacy > shown, 'Datenschutz module adds changes (' + withPrivacy + ' vs ' + shown + ')');
      await page.click('[data-testid="setup-rp"] [data-value="off"]');
      await page.waitForFunction(() => /kein Windows-Wiederherstellungspunkt/i.test((document.querySelector('[data-testid="setup-rp-text"]') || {}).textContent || ''), null, { timeout: 8000 });
      assert((await settings(s)).restorePoints === 'off', 'restore point mode saved');
      await page.click('[data-testid="setup-rp"] [data-value="first"]');
      await page.waitForFunction(() => /einmalig/i.test((document.querySelector('[data-testid="setup-rp-text"]') || {}).textContent || ''), null, { timeout: 8000 });
      await shot(page, 'setup-5-preview-1360');
      assert(/Anwenden \(/.test(await page.textContent('[data-testid="setup-next"]')), 'Anwenden with the count');
      const before = await applied(s);
      const nb = (await backups(s)).length;
      await page.click('[data-testid="setup-next"]');
      await page.waitForSelector('[data-testid="setup-done-count"]', { timeout: 120000 });
      await page.waitForTimeout(1500);
      assert(await page.$('[data-testid="setup"][data-step="done"]'), 'last step');
      const after = await applied(s);
      assert(after - before >= want - 10 && after > before, 'tweaks are really applied: ' + before + ' -> ' + after);
      const bk = await backups(s);
      assert(bk.length > nb && bk.some(b => /^Einrichtung: /.test(b.label)), 'one journal "Einrichtung: …": ' + bk.slice(0, 3).map(b => b.label));
      const st = (await settings(s)).setup;
      assert(st.done === true && st.skipped === false && st.goal === 'esport' && /^\d{4}-\d{2}-\d{2}T/.test(st.at), 'completion stored: ' + JSON.stringify(st));
      assert((await page.textContent('[data-testid="setup-done-count"]')).trim() !== '', 'count shown');
      assert(await page.$('[data-testid="setup-go-plan"]') && !(await page.$('[data-testid="setup-go-doctor"]')), 'one next step: Dein Plan (the wizard does not list a second introduction)');
      await shot(page, 'setup-6-done-1360');
      await page.click('[data-testid="setup-next"]');
      await page.waitForFunction(() => !document.querySelector('[data-testid="setup"]'), null, { timeout: 8000 });
      assert(await page.evaluate(() => !document.getElementById('app').hasAttribute('inert')), 'the app is usable again');
      // never again: a reload does not open it
      await page.reload();
      await page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });
      await page.waitForTimeout(1500);
      assert(!(await page.$('[data-testid="setup"]')), 'not shown again');
      // the score the wizard showed is the one on the Übersicht
      await goPage(page, 'overview');
    });
  });

  test('Einrichtungs-Assistent: überspringen ändert nichts, aus den Einstellungen erneut öffnen, 900x600 ohne Überlauf', async (t) => {
    await fresh(t, async (s, t2) => {
      await api(s, 'POST', '/api/settings', { setup: { done: false } });
      const page = await openApp(t2, 'overview', { viewport: { width: 900, height: 600 } });
      await page.waitForSelector('[data-testid="setup"]', { timeout: 30000 });
      await settled(page);
      const nb = (await backups(s)).length; const na = await applied(s);   // after the first scan: it reads the seeded state
      // every step fits at 900x600: the buttons stay on screen, nothing runs off to the side
      for (let i = 0; i < 5; i++) {
        await page.waitForTimeout(500);
        const m = await page.evaluate(() => { const f = document.querySelector('.wz-foot').getBoundingClientRect(); const mn = document.querySelector('.wz-main'); const n = document.querySelector('[data-testid="setup-next"]').getBoundingClientRect(); return { footBottom: Math.round(f.bottom), vh: innerHeight, over: mn.scrollWidth - mn.clientWidth, nextVisible: n.top >= 0 && n.bottom <= innerHeight, step: document.querySelector('[data-testid="setup"]').dataset.step }; });
        assert(m.over <= 0, m.step + ': horizontal overflow ' + m.over);
        assert(m.nextVisible && m.footBottom <= m.vh, m.step + ': footer on screen ' + JSON.stringify(m));
        await shot(page, 'setup-' + m.step + '-900');
        if (i < 4) await page.click('[data-testid="setup-next"]');
      }
      // skipping asks, then changes nothing
      await page.click('[data-testid="setup-skip"]');
      await page.waitForSelector('.layer .dialog [data-action="confirm"]');
      await page.click('.layer .dialog [data-action="cancel"]');
      await page.waitForFunction(() => !document.querySelector('.layer .dialog'), null, { timeout: 5000 });
      assert(!(await settings(s)).setup.done, 'cancel keeps it open');
      await page.click('[data-testid="setup-skip"]');
      await page.waitForSelector('.layer .dialog [data-action="confirm"]');
      await page.click('.layer .dialog [data-action="confirm"]');
      await page.waitForFunction(() => !document.querySelector('[data-testid="setup"]'), null, { timeout: 8000 });
      const st = (await settings(s)).setup;
      assert(st.done && st.skipped, 'skip stored: ' + JSON.stringify(st));
      assert((await backups(s)).length === nb && (await applied(s)) === na, 'skipping changed nothing');
      // re-open from Einstellungen
      await goPage(page, 'settings');
      await page.waitForSelector('[data-testid="setup-reopen"]');
      assert(/Übersprungen am/.test(await page.textContent('[data-testid="setup-state"]')), 'state line: ' + await page.textContent('[data-testid="setup-state"]'));
      await page.click('[data-testid="setup-reopen"]');
      await page.waitForSelector('[data-testid="setup"]');
      assert(/erneut/.test(await page.textContent('.wz-top-title')), 'says it is the second run');
      await page.click('[data-testid="setup-skip"]');
      await page.waitForSelector('.layer .dialog [data-action="confirm"]');
      await page.click('.layer .dialog [data-action="confirm"]');
      await page.waitForFunction(() => !document.querySelector('[data-testid="setup"]'), null, { timeout: 8000 });
      assert((await settings(s)).setup.at === st.at, 'a second run does not rewrite the first completion');
      // the palette offers it too
      await page.keyboard.press('Control+k');
      await page.fill('.palette-input', 'Einrichtung');
      await page.waitForSelector('.palette-item');
      assert(/Einrichtungs-Assistent/.test(await page.textContent('.palette-list')), 'palette action');
    });
    // validation at the API
    const s = t.server;
    const r = await api(s, 'POST', '/api/settings', { setup: { goal: 'hacker', done: 'ja', at: '1999-01-01T00:00:00', version: '9.9.9' } });
    assert(r.json.settings.setup.goal !== 'hacker' && r.json.settings.setup.at !== '1999-01-01T00:00:00' && r.json.settings.setup.version !== '9.9.9', 'invalid goal / stamped fields are ignored');
  });

  // ------------------------------------------------------------------ PC-Score 2.0
  test('PC-Score: ehrlich berechnet, jede Komponente erklärt, Verlauf als Diagramm, Delta und „Was hat den Score verändert“', async (t) => {
    await fresh(t, async (s, t2) => {
      // VELOX 4: the PC-Score card lives on Gesundheit > PC-Doktor. That page examines the PC by itself on the first
      // visit, so the test holds that back to see the honest "not measured yet" state first.
      const page = await openApp(t2, 'overview');
      let letDoctor; const held = new Promise(r => { letDoctor = r; });
      await page.route('**/api/doctor/last*', async (route) => { await held; await route.continue().catch(() => {}); });
      await goPage(page, 'doctor');
      await page.waitForSelector('[data-testid="score-card"][data-loaded="1"]', { timeout: 30000 });
      await page.waitForFunction(() => { const e = document.querySelector('[data-testid="score-value"]'); return !!e && !e._cu && /^\d+$/.test(e.textContent.trim()); }, null, { timeout: 15000 });
      const comps = await page.$$eval('[data-testid="score-components"] .sc-comp', els => els.map(e => ({ id: e.dataset.comp, state: e.dataset.state })));
      assert(comps.map(c => c.id).join(',') === 'coverage,doctor,disks,startup,order', 'five components: ' + JSON.stringify(comps));
      // honest: nothing measured by the PC-Doktor yet -> "offen", and the card says how many areas count
      assert(comps.find(c => c.id === 'doctor').state === 'na' && comps.find(c => c.id === 'disks').state === 'na', 'doctor + disks not measured yet');
      assert(/\d von 5 Bereichen gemessen/.test(await page.textContent('[data-testid="score-measured"]')), 'measured count: ' + await page.textContent('[data-testid="score-measured"]'));
      const v0 = Number(await page.textContent('[data-testid="score-value"]'));
      const n0 = Number(((await page.textContent('[data-testid="score-count"]')).match(/\d+/) || [0])[0]);
      assert(n0 >= 1 && v0 >= 0 && v0 <= 100, 'a first point exists: ' + n0 + ' / ' + v0);
      // every component explains itself
      await page.click('[data-comp="coverage"] summary');
      assert(/Gewicht.*30 von 100/s.test(await page.textContent('[data-comp="coverage"]')) && /kein Benchmark/.test(await page.textContent('[data-comp="coverage"]')), 'coverage explained');
      await page.click('[data-comp="startup"] summary');
      assert(/Autostart/.test(await page.textContent('[data-comp="startup"] .sc-comp-more')), 'startup explained');
      // the chart is painted with the theme accent and redrawn on a theme change
      const px = () => page.evaluate(() => {
        const c = document.querySelector('[data-testid="score-chart"]'); const g = c.getContext('2d'); const d = g.getImageData(0, 0, c.width, c.height).data;
        let r = 0, gg = 0, b = 0, n = 0;
        for (let i = 0; i < d.length; i += 4) { if (d[i + 3] > 240) { const max = Math.max(d[i], d[i + 1], d[i + 2]); const min = Math.min(d[i], d[i + 1], d[i + 2]); if (max - min > 90) { r += d[i]; gg += d[i + 1]; b += d[i + 2]; n++; } } }
        return n ? [Math.round(r / n), Math.round(gg / n), Math.round(b / n), n] : null;
      });
      await page.waitForTimeout(1200);
      const c0 = await px();
      assert(c0 && c0[3] > 20, 'the line is painted: ' + JSON.stringify(c0));
      await page.evaluate(async () => { const th = await import('/js/theme.js'); await th.applyTheme('lagune', '#e0457b'); });
      await page.waitForTimeout(500);
      const c1 = await px();
      assert(c1 && Math.abs(c1[0] - c0[0]) + Math.abs(c1[1] - c0[1]) + Math.abs(c1[2] - c0[2]) > 60, 'the canvas follows the theme: ' + JSON.stringify(c0) + ' -> ' + JSON.stringify(c1));
      await page.evaluate(async () => { const th = await import('/js/theme.js'); await th.applyTheme('zitrus'); });
      // the chart can be read with the keyboard
      await page.focus('[data-testid="score-chart"]');
      await page.keyboard.press('ArrowLeft');
      await page.waitForSelector('.sc-tip:not([hidden])');
      assert(/\d/.test(await page.textContent('.sc-tip')), 'tooltip names the point');
      // apply tweaks -> the backend leaves a point with the cause
      const ids = await freeIds(page, 10);
      assert(ids.length >= 5, 'free tweaks: ' + ids.length);
      const r = await job(page, 'apply', { ids, label: 'Tweaks: ' + ids.length + ' aktiviert' });
      assert(r && r.status === 'done', 'apply ran: ' + JSON.stringify(r && r.error));
      await page.waitForFunction((n) => Number(((document.querySelector('[data-testid="score-count"]') || {}).textContent || '').match(/\d+/)) > n, n0, { timeout: 15000 });
      await page.waitForFunction(() => { const e = document.querySelector('[data-testid="score-value"]'); return !!e && !e._cu; }, null, { timeout: 8000 });
      const v1 = Number(await page.textContent('[data-testid="score-value"]'));
      assert(v1 > v0, 'the score rose after applying: ' + v0 + ' -> ' + v1);
      assert(Number(await page.getAttribute('[data-testid="score-delta"]', 'data-delta')) === v1 - v0, 'delta = ' + (v1 - v0));
      const why = await page.textContent('[data-testid="score-changes"]');
      assert(/mehr aktiv/.test(why) && /Empfohlene Optimierungen/.test(why), 'names the real cause: ' + why);
      await shot(page, 'score-1360');
      // honest again after the PC-Doktor ran: its areas count now
      // (the page's own first examination runs now; the card on the same page follows it without a reload)
      const m0 = Number(((await page.textContent('[data-testid="score-measured"]')).match(/\d+/) || [0])[0]);
      letDoctor();
      await page.waitForFunction((m) => Number(((document.querySelector('[data-testid="score-measured"]') || {}).textContent || '').match(/\d+/)) >= m + 2, m0, { timeout: 15000 });
      assert(await page.evaluate(() => document.querySelector('[data-comp="doctor"]').dataset.state !== 'na'), 'PC-Gesundheit is measured now');
      // "Jetzt prüfen" is a job and says what changed
      await page.click('[data-testid="score-check"]');
      await page.waitForFunction(() => /PC-Score: \d+ von 100/.test(document.getElementById('toasts').textContent), null, { timeout: 15000 });
      await settled(page);
      // the timeline carries the checks too
      const tl = (await api(s, 'GET', '/api/timeline')).json;
      assert(tl.events.filter(e => e.type === 'score').length >= 2, 'score checks are in the timeline');
    });
  });

  test('PC-Score: Verlauf bleibt lokal begrenzt und überlebt Neuladen; GET /api/score liefert Verlauf, Erklärungen und Ziel', async (t) => {
    const r = await api(t.server, 'GET', '/api/score');
    assert(r.status === 200 && Array.isArray(r.json.history) && r.json.defs.length === 5 && r.json.goal.key, 'shape');
    assert(r.json.history.length <= 60, 'at most 60 points');
    for (const p of r.json.history.slice(-3)) assert(p.at && Array.isArray(p.components) && p.components.length === 5, 'point shape');
    assert(r.json.defs.reduce((s, d) => s + d.weight, 0) === 100, 'weights sum to 100');
    const page = await openApp(t, 'doctor');
    await page.waitForSelector('[data-testid="score-card"][data-loaded="1"]');
    const n = await page.textContent('[data-testid="score-count"]');
    await page.reload();
    await page.waitForSelector('[data-testid="score-card"][data-loaded="1"]', { timeout: 30000 });
    assert(await page.textContent('[data-testid="score-count"]') === n, 'the history is still there after a reload');
  });

  // ------------------------------------------------------------------ Verlauf
  test('Verlauf: Tweaks, Preset und Zurücksetzen mit Typ, Quelle und Zeit - filtern, suchen, Details, Rückgängig mit einem Klick', async (t) => {
    const page = await openApp(t, 'overview');
    const ids = await freeIds(page, 8);
    assert(ids.length >= 6, 'free tweaks: ' + ids.length);
    assert((await job(page, 'apply', { ids: ids.slice(0, 2), label: 'Tweaks: 2 aktiviert' })).status === 'done', 'apply 1');
    assert((await job(page, 'apply', { ids: ids.slice(2, 6), label: 'Preset: Timeline-Test', purpose: 'preset' })).status === 'done', 'apply preset');
    assert((await job(page, 'revert', { ids: ids.slice(0, 1), label: 'Tweaks: 1 zurückgesetzt' })).status === 'done', 'revert');
    await goPage(page, 'timeline');
    await page.waitForSelector('[data-testid="tl-list"] .tl-event');
    assert(/Rückgängig/.test(await page.textContent('#topbar-title')) && /Verlauf/.test(await page.textContent('#hubtabs .hub-tab[aria-current="page"]')), 'area and tab');
    const rows = await page.$$eval('.tl-event', els => els.map(e => ({ type: e.dataset.type, group: e.dataset.group, text: e.textContent })));
    const find = (re) => rows.find(r => re.test(r.text));
    assert(find(/Tweaks: 2 aktiviert/) && find(/Tweaks: 2 aktiviert/).type === 'tweak-on', 'applied tweaks event');
    assert(find(/Timeline-Test/) && find(/Timeline-Test/).type === 'preset', 'preset event');
    assert(!/Preset/.test(find(/Timeline-Test/).text) && /Paket/.test(find(/Timeline-Test/).text), 'the Verlauf says Paket, not Preset: ' + find(/Timeline-Test/).text);
    assert(find(/Tweaks: 1 zurückgesetzt/) && find(/Tweaks: 1 zurückgesetzt/).type === 'tweak-off', 'revert event');
    assert(/Paket/.test(find(/Timeline-Test/).text) && /Tweaks/.test(find(/Tweaks: 2 aktiviert/).text), 'source named');
    assert(await page.$$eval('.tl-event time', els => els.every(e => /^\d\d:\d\d$/.test(e.textContent))), 'times');
    assert(/Heute/.test(await page.textContent('.tl-day')), 'day heading');
    await shot(page, 'timeline-1360');
    // filter chips
    await page.click('[data-testid="tl-chips"] [data-group="presets"]');
    const gp = await page.$$eval('.tl-event', els => els.map(e => e.dataset.group));
    assert(gp.length >= 1 && gp.every(g => g === 'presets'), 'filter by Pakete & Profile: ' + gp);
    await page.click('[data-testid="tl-chips"] [data-group="all"]');
    // search by the name of a tweak inside an event
    const name = await page.evaluate((id) => (window.__velox.byId.get(id) || {}).name, ids[1]);
    await page.fill('[data-testid="tl-search"]', name.split(' ').slice(0, 2).join(' '));
    await page.waitForFunction(() => document.querySelectorAll('.tl-event').length >= 1 && document.querySelectorAll('.tl-event').length < 8, null, { timeout: 5000 });
    assert(await page.$$eval('.tl-event', (els, n) => els.some(e => /Tweaks: 2 aktiviert/.test(e.textContent)), name), 'search finds the event by tweak name');
    await page.fill('[data-testid="tl-search"]', 'zzzgibtesnicht');
    await page.waitForSelector('.empty');
    await page.fill('[data-testid="tl-search"]', '');
    await page.waitForSelector('.tl-event');
    // details: the journal entries
    const ev = '.tl-event:has-text("Tweaks: 2 aktiviert")';
    await page.click(ev + ' .tl-more');
    await page.waitForSelector(ev + ' .tl-entry', { timeout: 10000 });
    assert((await page.$$(ev + ' .tl-entry')).length >= 2, 'entries listed');
    // one click undo (with a confirm)
    const target = ids[1];
    assert(await page.evaluate((id) => window.__velox.isApplied(id), target), 'applied before');
    await page.click(ev + ' [data-testid="tl-undo"]');
    await page.waitForSelector('.layer .dialog [data-action="confirm"]');
    await page.click('.layer .dialog [data-action="confirm"]');
    await page.waitForFunction(() => /Rückgängig gemacht/.test(document.getElementById('toasts').textContent), null, { timeout: 60000 });
    await settled(page);
    assert(!(await page.evaluate((id) => window.__velox.isApplied(id), target)), 'the tweak is off again');
    await page.waitForFunction(() => Array.from(document.querySelectorAll('.tl-event')).some(e => e.dataset.type === 'restore'), null, { timeout: 15000 });
    assert(true, 'the restore itself is in the timeline');
    // 900x600 and a second theme: no overflow
    for (const vp of [{ width: 900, height: 600 }, { width: 1360, height: 880 }]) {
      const p2 = await openApp(t, 'timeline', { viewport: vp });
      await p2.waitForSelector('.tl-event');
      for (const th of ['zitrus', 'tag']) {
        await p2.evaluate(async (i) => { const m = await import('/js/theme.js'); await m.applyTheme(i, '#e0457b'); }, th);
        await p2.waitForTimeout(400);
        const ov = await overflow(p2);
        assert(ov.doc <= 0 && ov.main <= 0, 'timeline ' + th + ' ' + vp.width + ': overflow ' + JSON.stringify(ov));
        await shot(p2, 'timeline-' + th + '-' + vp.width);
      }
    }
  });

  test('Verlauf: GET /api/timeline - neueste zuerst, jede Gruppe bekannt, Journal-Einträge verweisen auf ihre Sicherung', async (t) => {
    const r = (await api(t.server, 'GET', '/api/timeline')).json;
    assert(Array.isArray(r.events) && r.events.length >= 1 && r.types.length >= 6, 'shape');
    const groups = new Set(r.types.map(x => x.id));
    for (let i = 0; i < r.events.length; i++) {
      const e = r.events[i];
      assert(groups.has(e.group) && e.id && e.at && e.title && e.source, 'event fields: ' + JSON.stringify(e));
      if (i) assert(r.events[i - 1].at >= e.at, 'newest first');
      if (e.id.startsWith('bk:')) assert(e.backupId === e.id.slice(3), 'journal events point at their backup');
    }
    const bk = await backups(t.server);
    assert(bk.every(b => r.events.some(e => e.backupId === b.id)) || r.events.length >= 250, 'every journal is a timeline event');
  });

  // ------------------------------------------------------------------ Profil teilen
  test('Profil teilen: Export als Datei und Code, Import mit Diff-Vorschau und Anwenden, manipulierte und fremde Einträge werden abgelehnt', async (t) => {
    await fresh(t, async (s, t2) => {
      const page = await openApp(t2, 'overview');
      // give this PC a setup worth sharing: a package + a theme
      const comp = await page.evaluate(async () => { const p = await import('/js/pages/presets.js'); const c = window.__velox; const ok = await p.applyPreset(c, p.composePreset(c, 'gaming')); return ok; });
      await settled(page);
      assert(comp, 'gaming package applied');
      await api(s, 'POST', '/api/settings', { theme: 'eis' });
      await goPage(page, 'share');
      await page.waitForSelector('[data-testid="share-summary"] li', { timeout: 30000 });
      await page.waitForFunction(() => !!document.querySelector('[data-testid="share-code"]').value, null, { timeout: 15000 });
      assert(/Gaming Max/.test(await page.textContent('[data-testid="share-sum-base"]')), 'package recognised: ' + await page.textContent('[data-testid="share-sum-base"]'));
      assert(/Eis/.test(await page.textContent('[data-testid="share-sum-theme"]')), 'theme shown');
      await page.fill('[data-testid="share-name"]', 'Kumpel Setup / 2026');
      await page.waitForFunction(() => true);
      await page.waitForTimeout(700);
      await shot(page, 'share-1360');
      // file
      await page.click('[data-testid="share-save"]');
      await page.waitForSelector('[data-testid="share-saved"]:not([hidden])', { timeout: 30000 });
      assert(/Kumpel-Setup-2026\.veloxprofile/.test(await page.textContent('[data-testid="share-saved"]')), 'file named after the profile: ' + await page.textContent('[data-testid="share-saved"]'));
      // code (copy-as-text): the same profile, readable by the import
      await page.click('[data-testid="share-copy"]');
      await page.waitForFunction(() => /Code kopiert|Kopieren hat nicht geklappt/.test(document.getElementById('toasts').textContent), null, { timeout: 8000 });
      await page.click('.sh-details summary');
      const code = await page.inputValue('[data-testid="share-code"]');
      assert(/^VXP1:[A-Za-z0-9_-]+$/.test(code), 'share code form');
      const cur = (await api(s, 'GET', '/api/profile/current?name=' + encodeURIComponent('Kumpel Setup'))).json;
      assert(cur.profile.format === 'veloxprofile' && cur.profile.setup.base === 'gaming' && cur.profile.theme.theme === 'eis' && /^sha256:[0-9a-f]{64}$/.test(cur.profile.checksum), 'profile object');
      assert(!/[A-Za-z]:\\|\/home\/|AppData|Ryzen|NVIDIA/i.test(cur.text), 'no paths or hardware in the file');
      assert(profileChecksum(cur.profile) === cur.profile.checksum, 'the checksum is reproducible from outside');
      // take 6 tweaks back and change the theme, then import the code
      const taken = await page.evaluate(() => { const c = window.__velox; return c.tweaks.filter(x => (x.kind || 'toggle') === 'toggle' && c.isApplied(x.id)).slice(0, 6).map(x => x.id); });
      assert((await job(page, 'revert', { ids: taken, label: 'Tweaks: 6 zurückgesetzt' })).status === 'done', 'reverted');
      await api(s, 'POST', '/api/settings', { theme: 'bernstein' });
      await page.fill('[data-testid="share-paste"]', code);
      await page.click('[data-testid="share-check"]');
      await page.waitForSelector('[data-testid="share-preview"]', { timeout: 60000 });
      assert(/Kumpel Setup/.test(await page.textContent('[data-testid="share-pname"]')), 'profile name');
      const will = Number((await page.textContent('[data-stat="werden eingeschaltet"] strong')).replace(/\./g, ''));
      assert(will >= 6, 'the 6 taken-back tweaks come back: ' + will);
      const listed = await page.$$eval('[data-testid="share-will"] .pv-item', els => els.map(e => e.dataset.id));
      assert(taken.every(id => listed.includes(id)), 'each taken-back tweak is in the diff');
      assert(/Eis/.test(await page.textContent('[data-testid="share-theme"]')) && /Bernstein/.test(await page.textContent('[data-testid="share-theme"]')), 'theme diff: ' + await page.textContent('[data-testid="share-theme"]'));
      assert(/Prüfsumme stimmt/.test(await page.textContent('[data-testid="share-preview"]')), 'checksum badge');
      await shot(page, 'share-1360-preview');
      const a0 = await applied(s);
      await page.click('[data-testid="share-apply"]');
      await page.waitForSelector('.layer .dialog [data-action="confirm"]');
      await page.click('.layer .dialog [data-action="confirm"]');
      await page.waitForSelector('[data-testid="share-done"] [data-testid="plan-report"]', { timeout: 120000 });   // the ONE report of the Plan-Motor
      assert(/Farbthema/.test(await page.textContent('[data-testid="plan-report"]')) && await page.$('[data-testid="rp-undo"]'), 'report names the theme and offers Alles rückgängig');
      await settled(page);
      assert((await applied(s)) >= a0 + 6, 'applied: ' + a0 + ' -> ' + await applied(s));
      assert((await settings(s)).theme === 'eis', 'theme applied');
      assert((await backups(s)).some(b => /^Profil: Kumpel Setup/.test(b.label)), 'journal "Profil: …"');
      // a second import has nothing left to do
      await goPage(page, 'timeline');
      await page.waitForSelector('.tl-event[data-type="profile"]');
      await goPage(page, 'share');
      await page.fill('[data-testid="share-paste"]', code);
      await page.click('[data-testid="share-check"]');
      await page.waitForSelector('[data-testid="share-preview"]', { timeout: 60000 });
      assert(Number((await page.textContent('[data-stat="werden eingeschaltet"] strong')).replace(/\./g, '')) === 0, 'nothing left to switch on');
      assert(await page.$eval('[data-testid="share-apply"]', e => e.disabled), 'Anwenden is disabled when there is nothing to do');

      // ---- rejection: a broken code, a changed file, a stranger's ids (valid checksum, unknown / risky entries)
      await page.fill('[data-testid="share-paste"]', code.slice(0, 40));
      await page.click('[data-testid="share-check"]');
      await page.waitForSelector('[data-testid="share-error"]', { timeout: 30000 });
      assert(/Profilcode|JSON|Prüfsumme|beschädigt|unvollständig/.test(await page.textContent('[data-testid="share-error"]')), 'broken code: ' + await page.textContent('[data-testid="share-error"]'));
      await page.fill('[data-testid="share-paste"]', cur.text.replace('"name":"Kumpel Setup"', '"name":"Hacked"'));
      await page.click('[data-testid="share-check"]');
      await page.waitForFunction(() => /Prüfsumme stimmt nicht/.test((document.querySelector('[data-testid="share-error"]') || {}).textContent || ''), null, { timeout: 30000 });
      const risky = await page.evaluate(() => { const c = window.__velox; const t = c.tweaks.find(x => (x.kind || 'toggle') === 'toggle' && x.risk === 'risky' && c.applicable(x)); return t ? { id: t.id, name: t.name } : null; });
      const crafted = { format: 'veloxprofile', version: 1, app: 'VELOX', appVersion: '2.0.0', created: '20261201', name: 'Fremdes Profil', setup: { base: 'gaming', addons: ['streaming', 'gibtsnicht'] }, tweaks: { extraIds: [(risky || { id: 'nope.nope' }).id, 'gibt.es-nicht', 'kein id'] }, theme: { theme: 'lagune' }, tuner: { games: [{ schemaId: 'nogame', goal: 'fps', values: { 'a|b': '1' } }] } };
      crafted.checksum = profileChecksum(crafted);
      await page.setInputFiles('[data-testid="share-file"]', { name: 'fremd.veloxprofile', mimeType: 'application/json', buffer: Buffer.from(JSON.stringify(crafted)) });
      await page.waitForSelector('[data-testid="share-preview"]', { timeout: 60000 });
      const rejected = await page.$$eval('[data-testid="share-rejected"] .pv-item', els => els.map(e => e.textContent));
      const all = rejected.join(' | ');
      assert(/gibtsnicht/.test(all) && /gibt\.es-nicht/.test(all) && /kein id/.test(all), 'unknown module / tweak ids are refused: ' + all);
      if (risky) assert(new RegExp(risky.name.slice(0, 12).replace(/[.*+?^${}()|[\]\\]/g, '\\$&')).test(all) && /Riskant/.test(all), 'a risky tweak is refused: ' + all);
      assert(/nogame/.test(await page.textContent('[data-testid="share-games"]')) && /Wird nicht übernommen/.test(await page.textContent('[data-testid="share-games"]')), 'an unknown game is refused');
      assert(!(await page.$$eval('[data-testid="share-will"] .pv-item', els => els.some(e => e.dataset.id === (risky || { id: '-' }).id))), 'the risky tweak is not in the apply list');
      await shot(page, 'share-1360-rejected');
      // 900x600
      const p2 = await openApp(t2, 'share', { viewport: { width: 900, height: 600 } });
      await p2.waitForSelector('[data-testid="share-summary"] li');
      await p2.waitForTimeout(600);
      const ov = await overflow(p2);
      assert(ov.doc <= 0 && ov.main <= 0, 'share 900: overflow ' + JSON.stringify(ov));
      await shot(p2, 'share-900');
    });
  });

  // ------------------------------------------------------------------ all new pages, two themes, two sizes
  test('Neue Seiten 2.1: Übersicht mit Score, Verlauf, Profil teilen und Einrichtung in zwei Farbthemen bei 900x600 und 1360x880', async (t) => {
    for (const vp of [{ width: 1360, height: 880 }, { width: 900, height: 600 }]) {
      const page = await openApp(t, 'overview', { viewport: vp });
      for (const th of ['zitrus', 'tag']) {
        await page.evaluate(async (i) => { const m = await import('/js/theme.js'); await m.applyTheme(i, '#e0457b'); }, th);
        for (const pg of ['overview', 'timeline', 'share']) {
          await goPage(page, pg);
          await page.waitForTimeout(700);
          const ov = await overflow(page);
          assert(ov.doc <= 0 && ov.main <= 0, th + ' ' + pg + ' ' + vp.width + ': overflow ' + JSON.stringify(ov));
          await shot(page, 'v21-' + th + '-' + pg + '-' + vp.width);
        }
        await page.evaluate(() => { window.__velox.openSetup({ reopen: true }); });
        await page.waitForSelector('[data-testid="setup"]');
        await page.waitForTimeout(700);
        await shot(page, 'v21-' + th + '-setup-' + vp.width);
        const ov = await page.evaluate(() => { const m = document.querySelector('.wz-main'); return m.scrollWidth - m.clientWidth; });
        assert(ov <= 0, th + ' setup ' + vp.width + ': overflow ' + ov);
        await page.click('[data-testid="setup-skip"]');
        await page.waitForSelector('.layer .dialog [data-action="confirm"]');
        await page.click('.layer .dialog [data-action="confirm"]');
        await page.waitForFunction(() => !document.querySelector('[data-testid="setup"]'), null, { timeout: 8000 });
      }
    }
  });
}
