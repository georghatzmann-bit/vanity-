// UI tests of VELOX 4 step F (Feinschliff): no page shows a broken value ("null", "undefined", "NaN") or one of the retired words
// (Preset, Profi, Gaming Lab, Sicherung, Detweak), the option rows of Einstellungen are body-sized (a CSS name clash once made them
// 30 px headlines) and the setup card spans the width. Registered from run-ui-tests.mjs (registerPolish); runs in --mock and --real.
export function registerPolish(H) {
  const { test, assert, openApp, goPage, shot, overflow, api, MODE } = H;
  // every page of the product, Optimieren included (Pakete, Anpassungen, KI-Vorschlag)
  const PAGES = ['overview', 'presets', 'tweaks', 'advisor', 'games', 'tuner', 'gamemode', 'lab', 'network', 'doctor', 'cleanup', 'bios', 'apps', 'maintenance', 'assistant', 'timeline', 'detweak', 'restorepoints', 'settings'];
  const BROKEN = /\b(null|undefined|NaN|\[object Object\])\b/;
  const RETIRED = /\bPresets?\b|\bProfi\b|Gaming Lab|\bLab\b|Sicherung|Detweak/;

  test('Feinschliff: keine Seite zeigt kaputte Werte (null, undefined, NaN) oder die alten Begriffe Preset, Profi, Lab, Sicherung, Detweak', async (t) => {
    const bad = [];
    for (const id of PAGES) {
      const page = await openApp(t, id);
      await page.waitForTimeout(900);
      const txt = await page.evaluate(() => document.getElementById('main').innerText);
      const b = txt.match(BROKEN), r = txt.match(RETIRED);
      if (b) bad.push(id + ': broken value "' + b[0] + '"');
      if (r) bad.push(id + ': retired word "' + r[0] + '"');
      await page.context().close();
    }
    assert(!bad.length, bad.join(' | '));
  });

  // The Optimieren area in all four looks a user meets first: night and day, wide and small. Each state a user sees there: the packages
  // with their preview drawer, the Anpassungen list, the KI-Vorschlag form and its result. No overflow, no broken value, no retired word.
  test('Feinschliff: Optimieren (Pakete mit Vorschau, Anpassungen, KI-Vorschlag mit Ergebnis) in Nacht und Tag, 1360 und 900 - kein Überlauf, keine kaputten Werte, keine alten Wörter', async (t) => {
    const bad = [];
    const look = async (page, what) => {
      const ov = await overflow(page);
      if (ov.doc > 0 || ov.main > 0) bad.push(what + ': overflow ' + JSON.stringify(ov));
      const txt = await page.evaluate(() => [document.getElementById('main'), document.querySelector('.drawer')].filter(Boolean).map(e => e.innerText).join('\n'));
      const b = txt.match(BROKEN), r = txt.match(RETIRED);
      if (b) bad.push(what + ': broken value "' + b[0] + '"');
      if (r) bad.push(what + ': retired word "' + r[0] + '"');
    };
    for (const vp of [{ width: 1360, height: 880 }, { width: 900, height: 600 }]) {
      for (const th of ['zitrus', 'tag']) {
        const page = await openApp(t, 'presets', { viewport: vp });
        await page.evaluate(async (i) => { const m = await import('/js/theme.js'); await m.applyTheme(i); }, th);
        const tag = vp.width + ' ' + th;
        await page.waitForSelector('[data-testid="pk-review"]', { timeout: 30000 });
        await page.waitForTimeout(500);
        await look(page, tag + ' Pakete');
        await page.click('[data-testid="pk-review"]');
        await page.waitForSelector('.drawer', { timeout: 15000 });
        await page.waitForTimeout(600);
        await look(page, tag + ' Pakete-Vorschau');
        await shot(page, 'opt-preview-' + th + '-' + vp.width);
        await page.keyboard.press('Escape');
        await page.waitForFunction(() => !document.querySelector('.drawer'), null, { timeout: 10000 });
        await goPage(page, 'tweaks');
        await page.waitForSelector('.tw-list .trow, .tw-list [class*="row"]', { timeout: 30000 });
        await page.waitForTimeout(500);
        await look(page, tag + ' Anpassungen');
        await shot(page, 'opt-tweaks-' + th + '-' + vp.width);
        await goPage(page, 'advisor');
        await page.waitForSelector('[data-testid="advisor-start"]', { timeout: 15000 });
        await look(page, tag + ' KI-Vorschlag');
        await shot(page, 'opt-advisor-' + th + '-' + vp.width);
        await page.click('[data-testid="advisor-start"]');
        await page.waitForSelector('[data-testid="advisor-result"]', { timeout: 90000 });
        await page.waitForTimeout(700);
        await look(page, tag + ' KI-Vorschlag mit Ergebnis');
        await shot(page, 'opt-advisor-result-' + th + '-' + vp.width);
        await page.context().close();
      }
    }
    assert(!bad.length, bad.join(' | '));
  });

  test('Feinschliff: Einstellungen - Optionszeilen in Textgröße, Einrichtungs-Assistent über die ganze Breite', async (t) => {
    const page = await openApp(t, 'settings');
    await page.waitForSelector('.opt-title');
    const sizes = await page.$$eval('#main .opt-title', els => els.map(e => parseFloat(getComputedStyle(e).fontSize)));
    assert(sizes.length >= 3 && sizes.every(n => n <= 20), 'option row titles are body-sized: ' + sizes);
    const w = await page.evaluate(() => ({ setup: document.getElementById('set-setup').getBoundingClientRect().width, theme: document.getElementById('set-theme').getBoundingClientRect().width }));
    assert(Math.abs(w.setup - w.theme) < 4, 'the setup card is as wide as the look card: ' + JSON.stringify(w));
  });

  // At 900 px wide only the open tab keeps its word (css/lab.css): the others are bare icons. Each one must still say what it is
  // (tooltip + accessible name), or a gamer on a small window has to guess which icon is "Bufferbloat" and which is "Verlauf".
  test('Feinschliff: Netzwerk- und Messen-Reiter ohne Text (schmales Fenster) haben Tooltip und Namen', async (t) => {
    const bad = [];
    for (const id of ['network', 'lab']) {
      const page = await openApp(t, id, { viewport: { width: 900, height: 600 } });
      await page.waitForSelector('.lab-tab', { timeout: 30000 });
      const tabs = await page.$$eval('.lab-tab', els => els.map(e => ({ label: e.textContent.trim(), title: e.getAttribute('title') || '', aria: e.getAttribute('aria-label') || '', hidden: getComputedStyle(e.querySelector('span')).display === 'none' })));
      assert(tabs.length >= 3, id + ': tabs are there (' + tabs.length + ')');
      assert(tabs.some(x => x.hidden), id + ': at 900 px some tab labels are hidden (the case this test is about)');
      for (const x of tabs) if (!x.label || x.title !== x.label || x.aria !== x.label) bad.push(id + ': tab "' + x.label + '" title="' + x.title + '" aria-label="' + x.aria + '"');
      await page.context().close();
    }
    assert(!bad.length, bad.join(' | '));
  });

  // "Bitte kurz warten - Gerade läuft noch: ..." names the running job; a job type the front end has no title for (BIOS update,
  // wording of the plan ...) once printed "undefined" there.
  test('Feinschliff: "Gerade läuft noch" nennt nie "undefined", auch bei Aufgaben ohne eigenen Titel', async (t) => {
    const page = await openApp(t, 'overview');
    const said = await page.evaluate(async () => {
      const c = window.__velox;
      const out = [];
      for (const type of ['bios-update-check', 'roadmap-words', 'scan', 'no-such-job-type']) {
        document.getElementById('toasts').textContent = '';
        c.busy = { id: 'x', type, background: false };
        const r = await c.runJob('apply', { ids: [] }, { overlay: false });
        out.push({ type, r, text: document.getElementById('toasts').textContent });
      }
      c.busy = null;
      return out;
    });
    for (const x of said) {
      assert(x.r === null && /Gerade läuft noch: .+\./.test(x.text) && !/undefined|null|NaN/.test(x.text), x.type + ': ' + JSON.stringify(x.text));
    }
  });

  // "vor 60 Minuten" / "vor 24 Stunden" / "vor 30 Tagen" came from rounding at the edge of the next unit
  test('Feinschliff: "vor ..." rundet nie in die nächste Einheit (59 Min, 23 Std, 29 Tage)', async (t) => {
    const page = await openApp(t, 'overview');
    const got = await page.evaluate(async () => {
      const ui = await import('/js/ui.js');
      const ago = (sec) => ui.fmtRelative(new Date(Date.now() - sec * 1000).toISOString());
      return { m: ago(3570), h: ago(86350), d: ago(29.6 * 86400), one: ago(90), hour1: ago(3700), day1: ago(90000), now: ago(20), old: ago(40 * 86400) };
    });
    assert(got.m === 'vor 59 Minuten', 'minutes: ' + got.m);
    assert(got.h === 'vor 23 Stunden', 'hours: ' + got.h);
    assert(got.d === 'vor 29 Tagen', 'days: ' + got.d);
    assert(got.one === 'vor 1 Minute' && got.hour1 === 'vor 1 Stunde' && got.day1 === 'vor 1 Tag' && got.now === 'gerade eben', JSON.stringify(got));
    assert(/^\d{1,2}\.\d{1,2}\.\d{4}$/.test(got.old), 'older than 30 days is a date: ' + got.old);
    const sizes = await page.evaluate(async () => { const ui = await import('/js/ui.js'); return [ui.fmtBytes(1023.6 * 1024), ui.fmtBytes(1023.6 * 1048576), ui.fmtBytes(500), ui.fmtBytes(2048), ui.fmtBytes(5 * 1048576), ui.fmtBytes(1.5 * 1073741824)]; });
    assert(sizes.join('|') === '1 MB|1 GB|500 B|2 KB|5 MB|1,5 GB', 'sizes never read 1.024: ' + sizes.join('|'));
  });

  // The command palette (Strg K) once listed ~30 arbitrary tweaks for a query that matches nothing ("qqqq", a typo): the bonus for
  // "applicable" and "impact" was added before the "is it a match" filter.
  test('Feinschliff: Suche (Strg K) zeigt bei Unsinn "Nichts gefunden", bei einem Treffer nur Treffer', async (t) => {
    const page = await openApp(t, 'overview');
    const ask = async (q) => {
      await page.keyboard.press('Control+k');
      const inp = page.locator('.palette-input');
      await inp.waitFor({ timeout: 10000 });
      await inp.fill(q);
      await page.waitForTimeout(400);
      const r = await page.evaluate(() => ({ empty: !!document.querySelector('.palette-empty'), tweaks: Array.from(document.querySelectorAll('.palette-item')).length, labels: Array.from(document.querySelectorAll('.palette-label')).map(e => e.textContent) }));
      await page.keyboard.press('Escape');
      await page.waitForTimeout(350);
      return r;
    };
    for (const q of ['qqqqqq', 'zzzxxy', 'asdfgh']) { const r = await ask(q); assert(r.empty && r.tweaks === 0, '"' + q + '" matches nothing: ' + JSON.stringify(r).slice(0, 200)); }
    const ping = await ask('ping');
    assert(!ping.empty && ping.tweaks > 3 && ping.tweaks <= 40, 'a real word still finds the tweaks: ' + ping.tweaks);
    assert(ping.labels.some(l => /ping|netzwerk|nagle|latenz|dns/i.test(l)), 'and they are about it: ' + ping.labels.slice(0, 5).join(' | '));
  });

  // A game whose CPU priority comes from an Anpassung (a Paket / the KI-Vorschlag set "games.cs2-priority"): "Rückgängig" on the card does not
  // touch another owner's switch (core/Extras.ps1) - the card must say so instead of "wieder normal" (it once told a lie and changed nothing).
  test('Spiele: Vorrang durch eine Anpassung - "Rückgängig" auf der Karte sagt ehrlich, woher er kommt, und führt zur Anpassung', async (t) => {
    const page = await openApp(t, 'games');
    const said = await page.evaluate(async () => {
      const kit = await import('/js/gamekit.js');
      const c = window.__velox;
      const tw = c.byId.get('games.cs2-priority');
      if (!tw) return { skip: true };
      const g = { name: 'Counter-Strike 2', boost: { priority: true, priorityTweak: 'games.cs2-priority' } };
      const yes = kit.explainTweakKeepsBoost(c, g);
      const none = kit.explainTweakKeepsBoost(c, { name: 'X', boost: { priority: true, priorityTweak: null } });
      return { yes, none, toasts: document.getElementById('toasts').textContent, tweak: tw.name };
    });
    assert(!said.skip, 'the catalog has games.cs2-priority');
    assert(said.yes === true && said.none === false, 'only a tweak-owned priority is explained: ' + JSON.stringify(said));
    assert(/bleibt geboostet/.test(said.toasts) && said.toasts.includes(said.tweak) && /Anpassung öffnen/.test(said.toasts), 'the toast names the Anpassung and offers the way: ' + said.toasts);
    if (MODE === 'real') {
      // the whole way on the real backend: the Anpassung is on, the card is "Geboostet", Rückgängig changes nothing and says why
      await page.evaluate(async () => { await window.__velox.runJob('apply', { ids: ['games.cs2-priority'], label: 'Test: Vorrang' }, { overlay: false, quiet: true }); });
      const p2 = await openApp(t, 'games');
      const sel = '.game-card[aria-label="Counter-Strike 2"] [data-testid="game-boost-btn"]';
      await p2.waitForSelector(sel, { timeout: 60000 });
      await p2.waitForFunction((q) => document.querySelector(q).getAttribute('aria-pressed') === 'true', sel, { timeout: 30000 });
      await p2.click(sel);
      await p2.waitForFunction(() => /bleibt geboostet/.test(document.getElementById('toasts').textContent), null, { timeout: 30000 });
      assert(await p2.$eval(sel, b => b.getAttribute('aria-pressed')) === 'true', 'the card is honestly still boosted');
      await p2.evaluate(async () => { await window.__velox.runJob('revert', { ids: ['games.cs2-priority'], label: 'Test: Vorrang zurück' }, { overlay: false, quiet: true }); });
    }
  });
}
