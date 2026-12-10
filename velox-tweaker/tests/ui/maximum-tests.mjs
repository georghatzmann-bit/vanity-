// UI end-to-end tests of VELOX 4.1 (H3): the package "Maximum - alles rausholen" and its row "Noch mehr, mit Risiko" in the ONE preview, and the
// "Quellen" under the new tweaks. Registered from run-ui-tests.mjs (registerMaximum); runs against the mock AND the real backend.
//   - Maximum is a base package of the Pakete page (after Esport), says what it is (risk "Mittel", restart), and a package without risk row
//     never lists a risky tweak.
//   - The preview offers "Noch mehr, mit Risiko" OFF: nothing of it counts, the risk line stays "Mittel"; switching it on adds the trade-off
//     tweaks (protection switches stay off until ticked on their own) and the risk line turns "Riskant"; ticking it off again takes it back.
//   - Applying without the row: plain package run (source 'package', no risky tweak changed); with the row and a risky tweak ticked: source
//     'maximum', allowRisky, the risky tweak is applied - and ONE undo takes everything back.
//   - "Automatisch passend" never carries the row.
export function registerMaximum(H) {
  const { test, assert, openApp, shot, overflow, api } = H;
  const E = { einfach: true };
  const sleep = (ms) => new Promise(r => setTimeout(r, ms));
  const appliedIds = async (t) => { const st = (await api(t.server, 'GET', '/api/state')).json.statuses; return Object.keys(st).filter(k => st[k] === 'applied'); };
  async function job(t, type, params) {
    const r = await api(t.server, 'POST', '/api/jobs', { type, params });
    for (let i = 0; i < 240; i++) {
      const j = await api(t.server, 'GET', '/api/jobs/' + r.json.jobId);
      if (j.json && j.json.status && j.json.status !== 'running' && j.json.status !== 'queued') return j.json;
      await sleep(250);
    }
    throw new Error('job ' + type + ' did not finish');
  }
  async function reset(t) {
    const boot = (await api(t.server, 'GET', '/api/bootstrap')).json;
    const kind = new Map((boot.tweaks || []).map(x => [x.id, x.kind || 'toggle']));
    const st = (await api(t.server, 'GET', '/api/state')).json.statuses;
    const ids = Object.keys(st).filter(k => st[k] === 'applied' && kind.get(k) === 'toggle');
    if (ids.length) await job(t, 'revert', { ids, label: 'test reset' });
  }
  async function settled(page, timeout = 60000) {
    await page.waitForFunction(() => window.__velox && !window.__velox.busy && !window.__velox.settling && !document.querySelector('.layer .job[data-job="running"]'), null, { timeout });
    if (await page.$('.layer:not(.closing) .job .job-close:not([hidden])')) await page.click('.layer:not(.closing) .job .job-close');
    await page.waitForFunction(() => !document.querySelector('.layer .job'), null, { timeout: 8000 });
  }
  const riskyOnes = (page) => page.evaluate(() => {
    const mx = window.__velox.presets.find(p => p.id === 'maximum');
    const byId = window.__velox.byId;
    const o = ((mx && mx.optional) || {}).ids || [];
    return { risky: o.filter(id => (byId.get(id) || {}).risk === 'risky'), moderate: o.filter(id => (byId.get(id) || {}).risk === 'moderate'), all: o, auto: (mx || {}).ids || [] };
  });
  const num = async (page, sel) => Number((await page.textContent(sel)).replace(/\D/g, ''));

  test('Maximum: Grundpaket nach Esport, ehrliche Marken, Hinweis auf die Risiko-Zeile – und die steht nicht in den Zahlen', async (t) => {
    const page = await openApp(t, 'presets', E);
    await page.waitForSelector('.pk-base[data-base="maximum"]', { timeout: 60000 });
    const order = await page.$$eval('.pk-base', els => els.map(e => e.dataset.base));
    assert(order.indexOf('maximum') === order.indexOf('competitive') + 1, 'Maximum sits right after Esport: ' + order.join(','));
    const card = await page.textContent('.pk-base[data-base="maximum"]');
    assert(/Maximum/.test(card) && /Esport/.test(card), 'the card names itself and its parent: ' + card);
    assert(await page.$('.pk-base[data-base="maximum"] .pk-risk-b[data-risk="moderate"]'), 'the badge says "Mittel" - not riskier than it is');
    const cnt = await page.evaluate(() => {
      const w = window.__velox; const mx = w.presets.find(p => p.id === 'maximum'); const co = w.presets.find(p => p.id === 'competitive');
      return { mx: mx.ids.length, co: co.ids.length, risky: mx.ids.filter(id => (w.byId.get(id) || {}).risk === 'risky').length, secOff: mx.ids.filter(id => ((w.byId.get(id) || {}).tags || []).includes('security-off')).length };
    });
    assert(cnt.mx > cnt.co + 10, 'Maximum brings clearly more than Esport: ' + cnt.mx + ' vs ' + cnt.co);
    assert(cnt.risky === 0 && cnt.secOff === 0, 'nothing risky and nothing that lowers protection is automatic');
    await page.click('.pk-base[data-base="maximum"]');
    await page.waitForSelector('[data-testid="pk-optional"]', { timeout: 5000 });
    const hint = await page.textContent('[data-testid="pk-optional"]');
    assert(/Noch mehr, mit Risiko/.test(hint) && /aus/.test(hint), 'the summary points to the row, says it is off: ' + hint);
    // the row is not part of the numbers: the count is what the package changes
    const n = await num(page, '[data-testid="pk-count"]');
    const plan = await page.evaluate(async () => { const m = await import('/js/pages/presets.js'); const ctx = window.__velox; const comp = m.composePreset(ctx, 'maximum'); return m.presetPlan(ctx, comp).will.length + m.presetPlan(ctx, comp).actions.length; });
    assert(n === plan, 'the number counts only the package: ' + n + ' = ' + plan);
    const others = await page.$$eval('.pk-base', els => els.map(e => e.dataset.base).filter(b => b !== 'maximum'));
    for (const b of others) { await page.click('.pk-base[data-base="' + b + '"]'); assert(!(await page.$('[data-testid="pk-optional"]')), 'no risk row hint on ' + b); }
    await page.click('[data-testid="pk-auto"]');
    assert(!(await page.$('[data-testid="pk-optional"]')), 'Automatisch passend has no risk row');
    await page.click('.pk-base[data-base="maximum"]');
    await shot(page, 'maximum-pakete-1360');
    { const ov = await overflow(page); assert(ov.doc <= 0 && ov.main <= 0 && !ov.offenders.length, 'no horizontal overflow: ' + JSON.stringify(ov)); }
  }, E);

  test('Maximum-Vorschau: „Noch mehr, mit Risiko“ ist aus – an macht die Zahl größer und das Risiko „Riskant“, Schutz-Schalter bleiben einzeln, aus zurück', async (t) => {
    await reset(t);
    const page = await openApp(t, 'presets', E);
    await page.waitForSelector('.pk-base[data-base="maximum"]', { timeout: 60000 });
    await page.click('.pk-base[data-base="maximum"]');
    await page.waitForSelector('[data-testid="pk-review"]:not([disabled])', { timeout: 60000 });
    const ids = await riskyOnes(page);
    assert(ids.risky.length >= 1 && ids.moderate.length >= 1, 'the row holds risky and moderate switches: ' + ids.all.join(','));
    await page.click('[data-testid="pk-review"]');
    await page.waitForSelector('[data-testid="plan-preview"]', { timeout: 60000 });
    await page.waitForSelector('[data-testid="pvw-optional"]', { timeout: 10000 });
    const head = await page.textContent('[data-testid="pvw-optional"]');
    assert(/Noch mehr, mit Risiko/.test(head), 'the row is in the preview');
    const sw = '[data-testid="pvw-optional-switch"]';
    assert(!(await page.$eval(sw, e => e.checked)), 'off by default');
    const n0 = await num(page, '[data-testid="pvw-count"]');
    const risk0 = await page.textContent('[data-testid="pvw-risk-line"]');
    assert(!/Riskant/.test(risk0), 'off: the risk line does not say "Riskant": ' + risk0);
    // every row of the row is there but disabled while the switch is off
    const dis = await page.$$eval('[data-testid="pvw-optional"] .pv-item input', els => els.map(e => ({ id: e.closest('.pv-item').dataset.id, disabled: e.disabled, checked: e.checked })));
    assert(dis.length >= 3 && dis.every(d => d.disabled && !d.checked), 'rows listed, unticked and not clickable while off: ' + JSON.stringify(dis));
    // the plan handed back while off: a plain package, no risk
    await page.$eval('[data-testid="pvw-optional"]', e => e.scrollIntoView({ block: 'center' }));
    await shot(page, 'maximum-vorschau-aus-1360');
    // switch on
    await page.click(sw + ' >> xpath=..');
    await page.waitForFunction((s) => document.querySelector(s).checked, sw, { timeout: 3000 });
    const n1 = await num(page, '[data-testid="pvw-count"]');
    const sec = await page.evaluate((all) => all.filter(id => ((window.__velox.byId.get(id) || {}).tags || []).includes('security-off')), ids.all);
    const nonSec = ids.all.filter(id => !sec.includes(id));
    assert(n1 === n0 + nonSec.length, 'on: the count grows by the non-protection switches: ' + n0 + ' -> ' + n1 + ' (+' + nonSec.length + ')');
    const rows = await page.$$eval('[data-testid="pvw-optional"] .pv-item input', els => els.map(e => ({ id: e.closest('.pv-item').dataset.id, disabled: e.disabled, checked: e.checked })));
    assert(rows.every(r => !r.disabled), 'rows can be ticked now');
    for (const r of rows) assert(r.checked === !sec.includes(r.id), 'protection switches stay unticked, the others are ticked: ' + r.id + ' ' + r.checked);
    if (ids.risky.some(id => !sec.includes(id))) assert(/Riskant/.test(await page.textContent('[data-testid="pvw-risk-line"]')), 'a risky tweak is ticked: the risk line says so');
    // tick the protection switch on its own
    if (sec.length) {
      await page.click('[data-testid="pvw-optional-' + sec[0] + '"] >> xpath=..');
      assert((await num(page, '[data-testid="pvw-count"]')) === n1 + 1, 'the protection switch counts once ticked');
      assert(/Riskant/.test(await page.textContent('[data-testid="pvw-risk-line"]')), 'now the risk line says Riskant');
      await page.click('[data-testid="pvw-optional-' + sec[0] + '"] >> xpath=..');
    }
    await shot(page, 'maximum-vorschau-an-1360');
    // off again: back to the package alone
    await page.click(sw + ' >> xpath=..');
    await page.waitForFunction((s) => !document.querySelector(s).checked, sw, { timeout: 3000 });
    assert((await num(page, '[data-testid="pvw-count"]')) === n0, 'off again: the number is the package alone');
    assert(!/Riskant/.test(await page.textContent('[data-testid="pvw-risk-line"]')), 'and the risk line is calm again');
    const stillOff = await page.$$eval('[data-testid="pvw-optional"] .pv-item input', els => els.every(e => !e.checked && e.disabled));
    assert(stillOff, 'every row is unticked and locked again');
    await page.click('[data-testid="pvw-cancel"]');
    await page.waitForFunction(() => !document.querySelector('[data-testid="plan-preview"]'), null, { timeout: 5000 });
  }, E);

  test('Maximum anwenden ohne Risiko-Zeile: ein normaler Paket-Lauf, nichts Riskantes angefasst, Rückgängig stellt alles her', async (t) => {
    await reset(t);
    const page = await openApp(t, 'presets', E);
    await page.waitForSelector('.pk-base[data-base="maximum"]', { timeout: 60000 });
    await page.click('.pk-base[data-base="maximum"]');
    await page.waitForSelector('[data-testid="pk-review"]:not([disabled])', { timeout: 60000 });
    const ids = await riskyOnes(page);
    const before = await appliedIds(t);
    const nRuns = ((await api(t.server, 'GET', '/api/plan/runs')).json.runs || []).length;
    await page.click('[data-testid="pk-review"]');
    await page.waitForSelector('[data-testid="pvw-confirm"]', { timeout: 60000 });
    await page.click('[data-testid="pvw-confirm"]');
    await page.waitForSelector('[data-testid="plan-report"]', { timeout: 180000 });
    await page.waitForTimeout(1200);
    const after = await appliedIds(t);
    for (const id of ids.all) assert(!after.includes(id) || before.includes(id), 'the risk row was not applied: ' + id);
    const runs = (await api(t.server, 'GET', '/api/plan/runs')).json.runs;
    assert(runs.length === nRuns + 1 && runs[0].source === 'package', 'a plain package run (source package), not maximum: ' + runs[0].source);
    await page.click('[data-testid="rp-undo"]');
    await page.waitForSelector('[data-testid="rp-undone"]', { timeout: 180000 });
    await settled(page);
    assert((await appliedIds(t)).filter(i => !before.includes(i)).length === 0, 'one undo brings everything back');
    await page.click('[data-testid="rp-close"]');
  }, E);

  test('Maximum mit Risiko-Zeile: eingeschaltet + angehakt wird gesetzt (Quelle maximum, ausdrücklich erlaubt), ein Rückgängig nimmt alles zurück', async (t) => {
    await reset(t);
    const page = await openApp(t, 'presets', E);
    await page.waitForSelector('.pk-base[data-base="maximum"]', { timeout: 60000 });
    await page.click('.pk-base[data-base="maximum"]');
    await page.waitForSelector('[data-testid="pk-review"]:not([disabled])', { timeout: 60000 });
    const ids = await riskyOnes(page);
    const pick = ids.risky[0];
    const before = await appliedIds(t);
    const nRuns = ((await api(t.server, 'GET', '/api/plan/runs')).json.runs || []).length;
    await page.click('[data-testid="pk-review"]');
    await page.waitForSelector('[data-testid="pvw-optional"]', { timeout: 60000 });
    await page.click('[data-testid="pvw-optional-switch"] >> xpath=..');
    await page.waitForFunction(() => document.querySelector('[data-testid="pvw-optional-switch"]').checked, null, { timeout: 3000 });
    // the risky one is ticked by the group switch unless it lowers protection; tick it by hand then
    if (!(await page.$eval('[data-testid="pvw-optional-' + pick + '"]', e => e.checked))) await page.click('[data-testid="pvw-optional-' + pick + '"] >> xpath=..');
    assert(await page.$eval('[data-testid="pvw-optional-' + pick + '"]', e => e.checked), 'the risky switch is ticked');
    await page.click('[data-testid="pvw-confirm"]');
    await page.waitForSelector('[data-testid="plan-report"]', { timeout: 180000 });
    await page.waitForTimeout(1200);
    const after = await appliedIds(t);
    assert(after.includes(pick), 'the ticked risky tweak is applied: ' + pick);
    const runs = (await api(t.server, 'GET', '/api/plan/runs')).json.runs;
    assert(runs.length === nRuns + 1 && runs[0].source === 'maximum', 'the run is of the source maximum: ' + runs[0].source);
    await shot(page, 'maximum-bericht-1360');
    await page.click('[data-testid="rp-undo"]');
    await page.waitForSelector('[data-testid="rp-undone"]', { timeout: 180000 });
    await settled(page);
    assert((await appliedIds(t)).filter(i => !before.includes(i)).length === 0, 'one undo takes the package AND the risk row back');
    await page.click('[data-testid="rp-close"]');
  }, E);

  test('Quellen: neue Tweaks zeigen ihre Quellen als Links in den Details, alte (ohne Quellen) zeigen keinen leeren Kasten', async (t) => {
    const page = await openApp(t, 'tweaks', E);
    await page.waitForFunction(() => window.__velox && window.__velox.byId && window.__velox.byId.size > 100, null, { timeout: 60000 });
    const out = await page.evaluate(async () => {
      const m = await import('/js/tweakrow.js'); const ctx = window.__velox;
      const all = Array.from(ctx.byId.values()).filter(x => (x.kind || 'toggle') === 'toggle');
      const withSrc = all.find(x => Array.isArray(x.sources) && x.sources.length > 1) || all.find(x => Array.isArray(x.sources) && x.sources.length);
      const without = all.find(x => !(x.sources && x.sources.length));
      if (!withSrc || !without) return { missing: true, n: all.filter(x => x.sources && x.sources.length).length };
      const host = document.createElement('div'); host.id = 'src-probe'; document.body.appendChild(host);
      const a = m.tweakRow(ctx, withSrc, {}); const b = m.tweakRow(ctx, without, {});
      host.append(a, b);
      for (const r of [a, b]) { const e = r.querySelector('[aria-expanded]'); if (e && e.getAttribute('aria-expanded') !== 'true') e.click(); }
      return { id: withSrc.id, n: withSrc.sources.length, url: withSrc.sources[0].url, has: !!a.querySelector('[data-testid="trow-sources"]'), links: Array.from(a.querySelectorAll('.trow-source')).map(x => ({ href: x.getAttribute('href'), target: x.target, rel: x.rel })), noneHas: !!b.querySelector('[data-testid="trow-sources"]'), count: all.filter(x => x.sources && x.sources.length).length };
    });
    assert(!out.missing, 'the catalog hands the sources to the UI: ' + JSON.stringify(out));
    assert(out.count >= 25, 'all new tweaks carry sources: ' + out.count);
    assert(out.has && out.links.length === out.n, 'one link per source: ' + JSON.stringify(out));
    assert(out.links.every(l => /^https:\/\//.test(l.href) && l.target === '_blank' && /noopener/.test(l.rel)), 'https, new window, noopener');
    assert(out.links[0].href === out.url, 'the link is the catalog URL');
    assert(!out.noneHas, 'a tweak without sources shows no sources box');
  }, E);
}
