// UI tests of VELOX 4 step F (Feinschliff): no page shows a broken value ("null", "undefined", "NaN") or one of the retired words
// (Preset, Profi, Gaming Lab, Sicherung, Detweak), the option rows of Einstellungen are body-sized (a CSS name clash once made them
// 30 px headlines) and the setup card spans the width. Registered from run-ui-tests.mjs (registerPolish); runs in --mock and --real.
export function registerPolish(H) {
  const { test, assert, openApp } = H;
  // every page that is not owned by step B (Optimieren, KI-Vorschlag)
  const PAGES = ['overview', 'games', 'tuner', 'gamemode', 'lab', 'network', 'doctor', 'cleanup', 'bios', 'apps', 'maintenance', 'assistant', 'timeline', 'detweak', 'restorepoints', 'settings'];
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

  test('Feinschliff: Einstellungen - Optionszeilen in Textgröße, Einrichtungs-Assistent über die ganze Breite', async (t) => {
    const page = await openApp(t, 'settings');
    await page.waitForSelector('.opt-title');
    const sizes = await page.$$eval('#main .opt-title', els => els.map(e => parseFloat(getComputedStyle(e).fontSize)));
    assert(sizes.length >= 3 && sizes.every(n => n <= 20), 'option row titles are body-sized: ' + sizes);
    const w = await page.evaluate(() => ({ setup: document.getElementById('set-setup').getBoundingClientRect().width, theme: document.getElementById('set-theme').getBoundingClientRect().width }));
    assert(Math.abs(w.setup - w.theme) < 4, 'the setup card is as wide as the look card: ' + JSON.stringify(w));
  });
}
