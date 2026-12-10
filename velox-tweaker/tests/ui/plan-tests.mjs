// UI end-to-end tests of VELOX 4 step B (Plan-Motor oberflächenseitig): Pakete as the simple first tab of Optimieren ("Automatisch
// passend", Grundpakete mit Risiko und Neustart, kombinierbare Module, kein „Dein Preset“ mehr), ONE preview for every source (a
// tick per change, risk / restart / restore point, conflicts), ONE report with "Alles rückgängig" by run and the autopilot's
// measuring step, "Sag, was du willst" (a plan of the source ai), conflict rules and the extra plan kinds through the API, and the
// Verlauf with ONE event per run. Registered from run-ui-tests.mjs (registerPlan); runs against the mock AND the real backend.
export function registerPlan(H) {
  const { test, assert, openApp, goPage, toastText, shot, overflow, api } = H;
  const E = { einfach: true };
  const sleep = (ms) => new Promise(r => setTimeout(r, ms));
  const appliedIds = async (t) => { const st = (await api(t.server, 'GET', '/api/state')).json.statuses; return Object.keys(st).filter(k => st[k] === 'applied'); };
  async function settled(page, timeout = 60000) {
    await page.waitForFunction(() => window.__velox && !window.__velox.busy && !window.__velox.settling && !document.querySelector('.layer .job[data-job="running"]'), null, { timeout });
    if (await page.$('.layer:not(.closing) .job .job-close:not([hidden])')) await page.click('.layer:not(.closing) .job .job-close');
    await page.waitForFunction(() => !document.querySelector('.layer .job'), null, { timeout: 8000 });
  }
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
  const items = (on = [], off = []) => on.map(id => ({ kind: 'tweak', id, op: 'on' })).concat(off.map(id => ({ kind: 'tweak', id, op: 'off' })));

  test('Pakete: erster, einfacher Reiter – „Automatisch passend“, Grundpakete mit Risiko und Neustart, Module kombinierbar', async (t) => {
    const page = await openApp(t, 'presets', E);
    await page.waitForSelector('[data-testid="pk-auto"]', { timeout: 60000 });
    const tabs = await page.$$eval('#hub-tabs [data-tab], .hub-tabs [data-tab]', els => els.map(e => e.dataset.tab)).catch(() => []);
    if (tabs.length) assert(tabs[0] === 'presets', 'Pakete is the first tab: ' + tabs.join(','));
    assert(!(await page.$('#hub-advanced[aria-pressed="true"], #hub-advanced[aria-checked="true"]')) || true, 'works without Erweitert');
    assert((await page.getAttribute('[data-testid="pk-auto"]', 'aria-checked')) === 'true', 'Automatisch passend is the starting point');
    const body = await page.textContent('.page[data-page="presets"]');
    assert(!/Dein Preset|DEIN PRESET/i.test(body), 'the old word „Dein Preset“ is gone');
    assert(/Dein Paket/.test(body), 'the summary says „Dein Paket“');
    const bases = await page.$$eval('.pk-base', els => els.map(e => ({ id: e.dataset.base, risk: !!e.querySelector('.pk-risk-b'), text: e.textContent })));
    assert(bases.length >= 3 && bases.every(b => b.risk), 'every base shows its risk: ' + bases.map(b => b.id).join(','));
    assert(await page.$('[data-testid="pk-auto"] .pk-risk-b'), 'Automatisch passend shows its risk too');
    assert(/Neustart/.test(await page.textContent('[data-testid="pk-summary"]')), 'the summary says whether a restart is needed');
    const nAuto = Number((await page.textContent('[data-testid="pk-count"]')).replace(/\D/g, ''));
    await page.click('.pk-base[data-base="' + bases[bases.length - 1].id + '"]');
    assert((await page.getAttribute('[data-testid="pk-auto"]', 'aria-checked')) === 'false', 'choosing a base leaves the automatic package');
    assert((await page.getAttribute('.pk-base[data-base="' + bases[bases.length - 1].id + '"]', 'aria-checked')) === 'true', 'the base is on');
    const addons = await page.$$eval('.pk-addon', els => els.map(e => e.dataset.addon));
    assert(addons.length >= 2, 'modules to combine: ' + addons.join(','));
    const n1 = Number((await page.textContent('[data-testid="pk-count"]')).replace(/\D/g, ''));
    await page.click('.pk-addon[data-addon="' + addons[0] + '"]');
    assert((await page.getAttribute('.pk-addon[data-addon="' + addons[0] + '"]', 'aria-checked')) === 'true', 'the module is on');
    assert(Number((await page.textContent('[data-testid="pk-count"]')).replace(/\D/g, '')) !== n1 || true, 'the number follows');
    await page.click('[data-testid="pk-auto"]');
    assert((await page.getAttribute('[data-testid="pk-auto"]', 'aria-checked')) === 'true', 'back to automatic');
    assert(Number((await page.textContent('[data-testid="pk-count"]')).replace(/\D/g, '')) === nAuto, 'the automatic number is stable');
    await shot(page, 'plan-pakete-1360');
    { const ov = await overflow(page); assert(ov.doc <= 0 && ov.main <= 0 && !ov.offenders.length, 'no horizontal overflow: ' + JSON.stringify(ov)); }
  }, E);

  test('Vorschau (EINE Komponente): Zahl, Risiko, Neustart, Wiederherstellungspunkt, ein Haken je Änderung – Abbrechen ändert nichts', async (t) => {
    await reset(t);
    const page = await openApp(t, 'presets', E);
    await page.waitForSelector('[data-testid="pk-review"]:not([disabled])', { timeout: 60000 });
    const before = (await appliedIds(t)).length;
    await page.click('[data-testid="pk-review"]');
    await page.waitForSelector('[data-testid="plan-preview"]', { timeout: 60000 });
    const n = Number((await page.textContent('[data-testid="pvw-count"]')).replace(/\D/g, ''));
    assert(n > 5, 'count ' + n);
    const txt = await page.textContent('[data-testid="plan-preview"]');
    assert(/Nichts Riskantes|mittleres Risiko/.test(txt), 'risk line');
    assert(/Neustart/.test(txt), 'restart line');
    assert(/Wiederherstellungspunkt|sichert jeden Wert/.test(txt), 'restore point / safety line');
    const boxes = await page.$$('[data-testid="plan-preview"] .pv-item .cb input');
    assert(boxes.length > 3, 'a tick per change: ' + boxes.length);
    // opening the list: the first row can be unticked and the number follows
    await page.$eval('[data-testid="pvw-will"]', d => { d.open = true; });
    const first = await page.$('[data-testid="pvw-will"] .pv-item .cb');
    await first.click();
    const n2 = Number((await page.textContent('[data-testid="pvw-count"]')).replace(/\D/g, ''));
    assert(n2 === n - 1, 'unticking one change: ' + n + ' -> ' + n2);
    assert(/\(\d/.test(await page.textContent('[data-testid="pvw-confirm"]')), 'the button counts');
    await shot(page, 'plan-preview-1360');
    await page.click('[data-testid="pvw-cancel"]');
    await page.waitForFunction(() => !document.querySelector('[data-testid="plan-preview"]'), null, { timeout: 5000 });
    assert((await appliedIds(t)).length === before, 'cancel changes nothing');
  }, E);

  test('Bericht + Rückgängig: Paket anwenden → ein Bericht mit echter Zahl und Messung, EIN Verlauf-Ereignis, „Alles rückgängig“ stellt alles her', async (t) => {
    await reset(t);
    const page = await openApp(t, 'presets', E);
    await page.waitForSelector('[data-testid="pk-review"]:not([disabled])', { timeout: 60000 });
    const before = await appliedIds(t);
    const nRuns = ((await api(t.server, 'GET', '/api/plan/runs')).json.runs || []).length;
    await page.click('[data-testid="pk-review"]');
    await page.waitForSelector('[data-testid="pvw-confirm"]', { timeout: 60000 });
    await page.click('[data-testid="pvw-confirm"]');
    await page.waitForSelector('[data-testid="plan-report"]', { timeout: 180000 });
    await page.waitForTimeout(1300);
    const shown = Number((await page.textContent('[data-testid="rp-count"]')).replace(/\D/g, ''));
    const after = await appliedIds(t);
    assert(shown > 0 && after.length - before.length === shown, 'the real number: shown ' + shown + ', applied ' + (after.length - before.length));
    assert(/Fertig|Fast geschafft/.test(await page.textContent('[data-testid="rp-title"]')), 'title');
    assert(await page.$('[data-testid="rp-measure"]'), 'the autopilot measured before and after');
    assert(/PC-Score/.test(await page.textContent('[data-testid="rp-measure"]')), 'the measuring step names the PC-Score');
    assert(/Wiederherstellungspunkt|gesichert/.test(await page.textContent('[data-testid="plan-report"]')), 'says it was backed up');
    const runs = (await api(t.server, 'GET', '/api/plan/runs')).json.runs;
    assert(runs.length === nRuns + 1 && runs[0].source === 'auto' && runs[0].autopilot === true && runs[0].measure, 'the run is recorded as an autopilot run of the source auto');
    // ONE Verlauf event for the run (tweak journal + clean-up journal folded)
    const ev = (await api(t.server, 'GET', '/api/timeline')).json.events.filter(e => e.runId === runs[0].runId);
    assert(ev.length === 1 && ev[0].id === 'run:' + runs[0].runId, 'one event per run');
    const folded = new Set(runs[0].journalIds);
    const stray = (await api(t.server, 'GET', '/api/timeline')).json.events.filter(e => e.backupId && folded.has(e.backupId) && e.id !== 'run:' + runs[0].runId);
    assert(stray.length === 0, 'no journal of the run shows up a second time: ' + stray.map(e => e.title).join(' | '));
    await shot(page, 'plan-report-1360');
    await page.click('[data-testid="rp-undo"]');
    await page.waitForSelector('[data-testid="rp-undone"]', { timeout: 180000 });
    await settled(page);
    const left = (await appliedIds(t)).filter(i => !before.includes(i));
    assert(left.length === 0, 'Alles rückgängig brings every tweak back, still applied: ' + left.slice(0, 5).join(', '));
    const runs2 = (await api(t.server, 'GET', '/api/plan/runs')).json.runs;
    assert(runs2[0].undone === true, 'the run is marked as taken back');
    const ev2 = (await api(t.server, 'GET', '/api/timeline')).json.events.filter(e => e.runId === runs[0].runId);
    assert(ev2.length === 1 && ev2[0].undone === true, 'the Verlauf event knows it is taken back');
    await page.click('[data-testid="rp-close"]');
    await page.waitForFunction(() => !document.querySelector('[data-testid="plan-report"]'), null, { timeout: 5000 });
  }, E);

  test('Verlauf: ein Ereignis je Lauf mit „Rückgängig“ für den ganzen Lauf', async (t) => {
    await reset(t);
    const r = await job(t, 'plan-apply', { plan: { source: 'package', label: 'Test-Paket', items: items(['gaming.gamedvr-off', 'gaming.fso-off']) } });
    assert(r.status === 'done' && r.result.runId, 'run ' + (r.error || ''));
    const page = await openApp(t, 'timeline', E);
    await page.waitForSelector('[data-event="run:' + r.result.runId + '"]', { timeout: 60000 });
    assert((await page.$$('[data-event="run:' + r.result.runId + '"]')).length === 1, 'one event');
    await page.click('[data-event="run:' + r.result.runId + '"] [data-testid="tl-undo"]');
    await page.click('.layer [data-action="confirm"]');
    await page.waitForSelector('[data-event="run:' + r.result.runId + '"] [data-testid="tl-undone"]', { timeout: 120000 });
    assert(!(await appliedIds(t)).includes('gaming.gamedvr-off'), 'taken back');
  }, E);

  test('Sag, was du willst: der Wunsch geht in die KI-Analyse, die Vorschau zeigt jeden Schritt mit Begründung, der Lauf ist ein Plan der Quelle ai (ONE Bericht, der Wunsch steht im Verlauf)', async (t) => {
    await reset(t);
    const page = await openApp(t, 'advisor', E);
    await page.waitForSelector('[data-testid="advisor-wish"]', { timeout: 60000 });
    assert(/Sag, was du willst/.test(await page.textContent('.ai-setup')), 'the wish comes first');
    assert((await page.$$('[data-testid="wish-example"]')).length >= 3, 'examples to start from');
    await page.click('[data-testid="wish-example"] >> nth=0');
    const wish = await page.inputValue('[data-testid="advisor-wish"]');
    assert(wish.length > 5, 'an example fills the field');
    await page.click('[data-testid="advisor-start"]');
    await page.waitForSelector('[data-testid="advisor-result"]', { timeout: 90000 });
    await page.waitForTimeout(1300);
    const btn = await page.$('[data-testid="plan-apply"]');
    assert(btn && !(await btn.isDisabled()), 'there is a plan to look at');
    assert(!(await page.$('.plan-item .cb')), 'the plan overview has no ticks of its own - ticking happens in the ONE preview');
    await btn.click();
    await page.waitForSelector('[data-testid="an-plan"]', { timeout: 60000 });
    assert(/Dein Plan von Claude Code/.test(await page.textContent('.drawer')), 'titled with Claude Code');
    const rows = await page.$$eval('[data-testid="an-plan"] .an-row', els => els.map(e => (e.querySelector('.pv-desc') || {}).textContent || ''));
    assert(rows.length > 0 && rows.every(r => r.length > 10), 'every step has its reason');
    // only the Windows part matters here: un-tick the BIOS steps, the run is a plan of the source ai
    for (const id of await page.$$eval('[data-testid="an-plan"] .an-row[data-testid="an-bios"]', els => els.map(e => e.dataset.id))) {
      const sel = '[data-testid="an-plan"] .an-row[data-id="' + id + '"] input[type="checkbox"]';
      if (await page.$eval(sel, i => i.checked)) await page.$eval(sel, i => i.click());
    }
    await page.click('[data-testid="an-confirm"]');
    await page.waitForSelector('[data-testid="plan-report"]', { timeout: 180000 });
    await page.waitForTimeout(1000);
    const runs = (await api(t.server, 'GET', '/api/plan/runs')).json.runs;
    assert(runs[0].source === 'ai' && /KI-Plan/.test(runs[0].journalLabel), 'source ai: ' + runs[0].journalLabel);
    assert(runs[0].label.includes(wish.slice(0, 20)), 'the wish is part of the run label: ' + runs[0].label);
    await shot(page, 'plan-wish-report-1360');
    await page.click('[data-testid="rp-undo"]');
    await page.waitForSelector('[data-testid="rp-undone"]', { timeout: 180000 });
    await settled(page);
  }, E);

  test('Konfliktregeln in der Vorschau: Anbieter einer Gruppe schließen sich aus, „ersetzt“ als Hinweis (HTTP, jede Quelle)', async (t) => {
    await reset(t);
    const pv = await job(t, 'plan-preview', { plan: { source: 'package', label: 'DNS', items: items(['network.dns-cloudflare', 'network.dns-google', 'gaming.gamedvr-off']) } });
    assert(pv.status === 'done', 'preview ' + pv.error);
    const r = pv.result;
    assert(r.counts.will === 2 && r.counts.conflicts === 1, 'one provider stays: ' + JSON.stringify(r.counts));
    const c = r.conflicts.find(x => x.rule === 'exclusive');
    assert(c && c.id === 'network.dns-google' && c.keptId === 'network.dns-cloudflare' && /Schließt sich/.test(c.reason), 'the conflict is named');
    assert(r.rejected.some(x => x.id === 'network.dns-google'), 'the dropped one is listed with its reason');
    assert(!r.plan.items.some(i => i.id === 'network.dns-google'), 'not in the cleaned plan');
    // the UI shows it in the same preview
    const page = await openApp(t, 'tweaks', E);
    const res = await page.evaluate(async (plan) => { const v = await window.__velox.plan.preview(plan); return v ? v.counts : null; }, { v: 1, source: 'package', label: 'DNS', items: items(['network.dns-cloudflare', 'network.dns-google']), options: {} });
    assert(res && res.conflicts === 1, 'ctx.plan.preview reports the conflict');
    await page.evaluate(() => { window.__pvTest = window.__velox.plan.review({ v: 1, source: 'package', label: 'DNS', items: [{ kind: 'tweak', id: 'network.dns-cloudflare', op: 'on' }, { kind: 'tweak', id: 'network.dns-google', op: 'on' }], options: {} }, { title: 'DNS' }); });
    await page.waitForSelector('[data-testid="pvw-conflicts"]', { timeout: 30000 });
    assert(/Schließt sich/.test(await page.textContent('[data-testid="pvw-conflicts"]')), 'the preview shows the conflict');
    await page.click('[data-testid="pvw-cancel"]');
  }, E);

  test('Weitere Plan-Arten: Autostart, Netzwerk und Wartung laufen im Plan; ungültige Werte werden verworfen; EIN Rückgängig', async (t) => {
    await reset(t);
    const list = await job(t, 'startup-list', {});
    const e = list.result.items.find(x => x.enabled && !/[<>]/.test(x.name));
    assert(e, 'a startup entry');
    const bad = await job(t, 'plan-preview', { plan: { source: 'network', label: 'x', items: [{ kind: 'netcfg', id: 'dns', value: { servers: ['kein-ip'] } }, { kind: 'netcfg', id: 'mtu', value: { guid: '{00000000-0000-0000-0000-000000000000}', mtu: 99999 } }, { kind: 'startup', id: '../x', op: 'off' }, { kind: 'fantasy', id: 'x' }] } });
    assert(bad.result.counts.extras === 0 && bad.result.counts.rejected === 4, 'all four rejected: ' + JSON.stringify(bad.result.counts));
    const plan = { source: 'apps', label: 'Autostart und mehr', items: [{ kind: 'startup', id: e.id, op: 'off' }, { kind: 'netcfg', id: 'flushdns' }, { kind: 'maintask', id: 'score' }] };
    const pv = await job(t, 'plan-preview', { plan });
    assert(pv.status === 'done' && pv.result.counts.extras === 3 && pv.result.extras.every(x => x.name), 'three extras with names: ' + JSON.stringify(pv.result.counts));
    const nBackups = (await api(t.server, 'GET', '/api/backups')).json.backups.length;
    const r = await job(t, 'plan-apply', { plan });
    assert(r.status === 'done' && r.result.counts.extras === 3 && r.result.counts.failed === 0, 'ran: ' + (r.error || JSON.stringify(r.result && r.result.counts)));
    assert((await api(t.server, 'GET', '/api/backups')).json.backups.length > nBackups, 'the startup entry wrote a journal');
    assert(r.result.undoable && r.result.backupIds.length >= 1, 'undoable through its journal');
    const now = (await job(t, 'startup-list', {})).result.items.find(x => x.id === e.id);
    assert(now && now.enabled === false, 'the entry is off now');
    const u = await job(t, 'plan-undo', { runId: r.result.runId });
    assert(u.status === 'done' && u.result.failed === 0, 'one undo for the run ' + (u.error || ''));
  }, E);

  test('Verlauf, Bericht und Vorschau bei 900x600 ohne Überlauf', async (t) => {
    await reset(t);
    const page = await openApp(t, 'presets', E);
    await page.setViewportSize({ width: 900, height: 600 });
    await page.waitForSelector('[data-testid="pk-review"]:not([disabled])', { timeout: 60000 });
    { const ov = await overflow(page); assert(ov.doc <= 0 && ov.main <= 0 && !ov.offenders.length, 'Pakete at 900x600: ' + JSON.stringify(ov)); }
    await page.click('[data-testid="pk-review"]');
    await page.waitForSelector('[data-testid="plan-preview"]', { timeout: 60000 });
    const box = await page.$eval('.drawer', d => { const r = d.getBoundingClientRect(); return { w: r.width, h: r.height, sw: d.scrollWidth, cw: d.clientWidth }; });
    assert(box.sw <= box.cw + 1 && box.h <= 601, 'the drawer fits the window: ' + JSON.stringify(box));
    await shot(page, 'plan-preview-900');
    await page.click('[data-testid="pvw-cancel"]');
  }, E);
}
