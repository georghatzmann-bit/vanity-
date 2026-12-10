// UI end-to-end tests of VELOX 4.1 "Dein Plan" - the ONE introduction (core/Roadmap.ps1, ui/js/roadmap.js): it appears once per version after the
// intro and the first scan, from the real findings of the PC, never blocks anything, and every way out works (Später, Esc, Nicht mehr zeigen, Überspringen,
// the "?"). Registered from run-ui-tests.mjs (registerRoadmap). The mock builds its steps from findings the test sets (POST /__mock/roadmap);
// --real runs the same flows against the real backend on the simulated PC and does the real things (a real network test ticks the network step).
import fs from 'node:fs';
import path from 'node:path';

export function registerRoadmap(H) {
  const { test, assert, openApp, goPage, shot, overflow, api, startServer, stopServer, MODE, FAKE_AI } = H;
  const MOCK = MODE === 'mock';
  const card = '[data-testid="plan"]';
  const get = async (t) => (await api(t.server, 'GET', '/api/roadmap')).json;
  const mockCtl = (t, body) => MOCK ? api(t.server, 'POST', '/__mock/roadmap', body) : Promise.resolve();
  const planOn = async (page, state) => page.waitForFunction(([sel, st]) => { const e = document.querySelector(sel); return !!e && !e.hidden && (!st || e.dataset.state === st); }, [card, state || ''], { timeout: 30000 });
  const planOff = (page) => page.waitForFunction((sel) => { const e = document.querySelector(sel); return !e || e.hidden; }, card, { timeout: 15000 });
  const ids = (page) => page.$$eval(card + ' li.plan-step', els => els.map(e => e.dataset.step));
  const stateOf = (page, id) => page.$eval(card + ' li.plan-step[data-step="' + id + '"]', e => e.dataset.state);
  const refresh = (page) => page.evaluate(() => window.__velox.roadmap.refresh().then(() => true));
  /** Waits until nothing runs and closes a finished job window (the Fremd-Tweaks scan the button starts shows one, like for a user). */
  const settle = async (page) => {
    await page.waitForFunction(() => window.__velox && !window.__velox.busy && !window.__velox.settling, null, { timeout: 60000 });
    // a job window may open a moment after the job ended: look for it for a short while, close it like a user does
    for (let i = 0, quiet = 0; i < 40 && quiet < 5; i++) {
      if (await page.$('.layer:not(.closing) .job')) {
        quiet = 0;
        await page.waitForFunction(() => !document.querySelector('.layer:not(.closing) .job') || document.querySelector('.layer:not(.closing) .job .job-close:not([hidden])'), null, { timeout: 120000 });
        if (await page.$('.layer:not(.closing) .job .job-close:not([hidden])')) await page.click('.layer:not(.closing) .job .job-close');
        await page.waitForFunction(() => !document.querySelector('.layer:not(.closing) .job'), null, { timeout: 10000 });
      } else { quiet++; await page.waitForTimeout(150); }
    }
  };
  const textOf = (page, sel) => page.textContent(sel).then(x => (x || '').replace(/\s+/g, ' ').trim());
  /** The real network test, started "somewhere else" (a user on the Netzwerk page would do the same). */
  async function networkTest(t) {
    const r = await api(t.server, 'POST', '/api/jobs', { type: 'net-test', params: {} });
    const id = r.json.jobId;
    for (let i = 0; i < 600; i++) {
      const j = (await api(t.server, 'GET', '/api/jobs/' + id)).json;
      if (j.status !== 'running') { assert(j.status === 'done', 'the network test ran: ' + JSON.stringify(j.error || j.status)); return j; }
      await new Promise(x => setTimeout(x, 100));
    }
    throw new Error('network test did not finish');
  }
  /** Screenshots show the top of Start (the page may have been scrolled by a click lower down). */
  const topShot = async (page, name) => { await page.evaluate(() => { for (const e of [document.getElementById('main'), document.getElementById('view'), document.scrollingElement]) if (e) e.scrollTop = 0; }); await page.waitForTimeout(450); await shot(page, name); };
  /** Opens a step (its text and buttons) - the first open one is already. */
  const openStep = async (page, id) => { const sel = card + ' li.plan-step[data-step="' + id + '"]'; if (!(await page.$eval(sel, e => e.classList.contains('is-active')))) await page.click(sel + ' [data-testid="plan-step-title"]'); };
  /** A plan that has the network step: an earlier suite may have left a network test in the history (it is not part of this test's PC). */
  const freshPlan = async (t) => { await api(t.server, 'DELETE', '/api/net/history'); await api(t.server, 'POST', '/api/roadmap', { action: 'restart' }); };
  /** The step's own "Überspringen" (opens the step first when it is not the open one). */
  const skipStep = async (page, id) => {
    const sel = card + ' li.plan-step[data-step="' + id + '"]';
    if (await page.$eval(sel, e => e.dataset.state) !== 'todo') return;
    if (!(await page.$eval(sel, e => e.classList.contains('is-active')))) await page.click(sel + ' [data-testid="plan-step-title"]');
    await page.click(sel + ' [data-testid="plan-skip"]');
    await page.waitForFunction((x) => document.querySelector(x).dataset.state === 'skipped', sel, { timeout: 25000 });
  };
  /** Back to Start by the sidebar (and a clear message when the sidebar cannot be clicked). */
  const goStart = async (page) => {
    try { await page.click('#nav .nav-item[data-hub="start"]', { timeout: 10000 }); } catch (e) {
      const st = await page.evaluate(() => { const n = document.querySelector('#nav .nav-item[data-hub="start"]'); const r = n.getBoundingClientRect(); const e2 = document.elementFromPoint(r.x + r.width / 2, r.y + r.height / 2); return { rect: [r.x, r.y, r.width, r.height], hit: e2 && (e2.tagName + '.' + e2.className), layers: [...document.querySelectorAll('.layer')].map(l => l.className), job: (document.querySelector('.layer .job') || {}).dataset && document.querySelector('.layer .job').dataset.job, busy: window.__velox.busy, hash: location.hash }; });
      throw new Error('the sidebar "Start" cannot be clicked: ' + JSON.stringify(st));
    }
  };
  const GROQ_KEY = 'gsk_' + 'a1B2c3D4e5F6g7H8i9J0k1L2m3N4';

  // ------------------------------------------------------------------ appearance
  test('Dein Plan: erscheint auf Start aus echten Befunden, nach Wirkung geordnet, der erste Schritt erklärt – ohne etwas zu blockieren', async (t) => {
    const page = await openApp(t, '');
    await planOn(page, 'open');
    const d = await get(t);
    assert(d.state.status === 'open' && d.state.offered && d.title === 'Dein Plan', 'state: ' + JSON.stringify(d.state));
    const dom = await ids(page);
    assert(dom.length >= 3 && dom.length <= 6, 'three to six steps: ' + dom);
    const CHAIN = ['detweak', 'cleanup', 'package', 'doctor', 'games', 'bios', 'network'];   // the fixed order: reset foreign tweaks, clean, optimise, games, BIOS, network
    assert(dom.every((x, i) => i === 0 || CHAIN.indexOf(x) > CHAIN.indexOf(dom[i - 1])), 'the fixed chain order: ' + dom);
    if (MOCK) assert(dom.join() === 'detweak,cleanup,package,games,bios,network', 'mock: the whole chain: ' + dom);
    assert(dom.join() === d.steps.map(s => s.id).join(), 'the card shows the backend steps in the backend order: ' + dom + ' vs ' + d.steps.map(s => s.id));
    const w = d.steps.map(s => s.weight);
    assert(w.every((x, i) => i === 0 || x <= w[i - 1]), 'ordered by effect: ' + w);
    assert(d.steps.every(s => s.title.length >= 8 && s.text.length >= 40 && s.text.length <= 320 && s.cta === 'Jetzt machen' && s.state === 'todo'), 'every step: a title, one sentence of why, one button');
    // only real findings: every step names something this PC really has (the evidence travels with it)
    assert(d.steps.every(s => s.evidence && typeof s.evidence === 'object'), 'evidence per step');
    const first = d.steps[0];
    assert(await page.$eval(card + ' li.plan-step[data-step="' + first.id + '"]', e => e.classList.contains('is-active')), 'the first step is the open one');
    assert((await page.$$(card + ' .plan-step-body')).length === 1, 'exactly one step is explained at a time (calm)');
    assert(await textOf(page, card + ' .plan-step-body .plan-step-text') === first.text, 'its text is the backend text');
    assert(/^0 von \d erledigt$/.test(await textOf(page, '[data-testid="plan-count"]')), 'progress: ' + await textOf(page, '[data-testid="plan-count"]'));
    assert((await textOf(page, '[data-testid="plan-intro"]')).length > 30, 'a short welcome');
    // without a KI provider the card never claims one
    assert(!(await page.$('[data-testid="plan-ai"]')) && !/\bKI\b/.test(await textOf(page, card)), 'no KI claim without a provider');
    assert(!/\b(null|undefined|NaN)\b/.test(await textOf(page, card)), 'no stray values in the card: ' + await textOf(page, card));
    assert(/Frag VELOX/.test(await textOf(page, card)), 'ends with "Frag VELOX"');
    // it does not block: no layer, no dimming, the app is not inert, the sidebar works, the plan is still there afterwards
    assert(await page.evaluate(() => !document.getElementById('app').hasAttribute('inert') && !document.querySelector('.layer, .scrim, .tour, .tour-veil')), 'nothing covers or dims the app');
    await page.click('#nav .nav-item[data-hub="settings"]');
    await page.waitForSelector('.page[data-page="settings"]');
    await page.click('#nav .nav-item[data-hub="start"]');
    await page.waitForSelector('.page[data-page="overview"]');
    await planOn(page, 'open');
    // it sits above the rest of Start, and "Hier zuerst" never says the same twice
    const tops = await page.evaluate((sel) => ({ plan: document.querySelector(sel).getBoundingClientRect().top, status: document.querySelector('[data-testid="home-status"]').getBoundingClientRect().top }), card);
    assert(tops.plan < tops.status, 'the plan is the first thing on Start: ' + JSON.stringify(tops));
    await topShot(page, 'plan-open-1360');
  }, { einfach: true, plan: true });

  test('Dein Plan: bei 900 und 1360 Breite sauber, nichts läuft über, auch ein langer Schritttext nicht', async (t) => {
    for (const width of [1360, 900]) {
      const page = await openApp(t, '', { viewport: { width, height: 700 } });
      await planOn(page, 'open');
      const r = await page.$eval(card, e => { const b = e.getBoundingClientRect(); return { l: b.left, r: b.right, w: innerWidth, sw: document.documentElement.scrollWidth }; });
      assert(r.l >= 0 && r.r <= r.w && r.sw <= r.w + 1, width + ': the card fits ' + JSON.stringify(r));
      const off = await overflow(page);
      assert(!off.length, width + ': nothing runs off to the side: ' + JSON.stringify(off).slice(0, 300));
      const btn = await page.$eval(card + ' [data-testid="plan-go"]', e => { const b = e.getBoundingClientRect(); return { h: b.height, r: b.right, w: innerWidth }; });
      assert(btn.h >= 28 && btn.r <= btn.w, width + ': the button is whole and on screen ' + JSON.stringify(btn));
      if (width === 900) await topShot(page, 'plan-open-900');
    }
  }, { einfach: true, plan: true });

  test('Dein Plan: ruhige Bewegung – nur transform/opacity, bei reduzierter Bewegung gar keine', async (t) => {
    const page = await openApp(t, '', { reducedMotion: 'reduce' });
    await planOn(page, 'open');
    await page.waitForTimeout(300);
    assert(await page.evaluate((sel) => document.querySelector(sel).getAnimations({ subtree: true }).length === 0, card), 'reduced motion: nothing animates');
    const css = fs.readFileSync(path.join(H.appRoot, 'ui', 'css', 'roadmap.css'), 'utf8');
    const props = new Set();
    for (const m of css.matchAll(/@keyframes\s+[\w-]+\s*\{/g)) {
      let depth = 1; let i = m.index + m[0].length; const start = i;
      while (i < css.length && depth > 0) { if (css[i] === '{') depth++; else if (css[i] === '}') depth--; i++; }
      for (const frame of css.slice(start, i - 1).matchAll(/\{([^{}]*)\}/g)) for (const p of frame[1].matchAll(/([a-z-]+)\s*:/g)) props.add(p[1]);
    }
    assert([...props].every(p => ['opacity', 'transform'].includes(p)), 'keyframes animate only transform / opacity: ' + [...props]);
    assert(!/transition:[^;]*\b(width|height|top|left|margin|padding)\b/.test(css), 'no layout transitions');
  }, { einfach: true, plan: true });

  // ------------------------------------------------------------------ the ways out
  test('Dein Plan: Später klappt ihn zur Leiste zusammen, „Plan öffnen“ und Esc, „Nicht mehr zeigen“, das „?“ holt ihn zurück', async (t) => {
    const page = await openApp(t, '');
    await planOn(page, 'open');
    const total = (await get(t)).progress.total;
    await page.click('[data-testid="plan-later"]');
    await planOn(page, 'later');
    assert((await get(t)).state.status === 'later', 'remembered by the backend');
    assert(await page.evaluate(() => document.activeElement && document.activeElement.dataset.testid === 'plan-open'), 'focus moved to "Plan öffnen" (not lost)');
    const bar = await textOf(page, card);
    assert(/Dein Plan/.test(bar) && new RegExp('0 von ' + total + ' erledigt').test(bar) && /Als Nächstes: /.test(bar), 'the bar says how far it is and what comes next: ' + bar);
    assert((await page.$$(card + ' li.plan-step')).length === 0, 'the steps are folded away');
    assert(await page.$eval('[data-testid="help-trigger"]', e => e.dataset.plan === 'later'), 'the "?" shows that a plan waits');
    const h = await page.$eval(card, e => e.getBoundingClientRect().height);
    assert(h < 80, 'a slim bar: ' + h + ' px');
    await topShot(page, 'plan-later-1360');
    // it stays folded after a reload, one click opens it
    await page.reload(); await page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });
    await planOn(page, 'later');
    await page.click('[data-testid="plan-open"]');
    await planOn(page, 'open');
    // Esc inside the card folds it again; Esc elsewhere does nothing to it
    await page.focus(card + ' [data-testid="plan-go"]');
    await page.keyboard.press('Escape');
    await planOn(page, 'later');
    await page.click('[data-testid="plan-open"]');
    await planOn(page, 'open');
    await page.click('#nav .nav-item[data-hub="start"]');
    await page.keyboard.press('Escape');
    await page.waitForTimeout(200);
    assert((await page.$eval(card, e => e.dataset.state)) === 'open', 'Esc outside the card leaves it alone');
    // "Nicht mehr zeigen": gone, not back after a reload
    await page.click('[data-testid="plan-hide"]');
    await planOff(page);
    const d = await get(t);
    assert(d.state.status === 'hidden' && d.state.neverShow && !d.state.offered, 'hidden for good: ' + JSON.stringify(d.state));
    await page.reload(); await page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });
    await page.waitForTimeout(1500);
    assert(await page.$eval(card, e => e.hidden), 'not back after a reload');
    // the "?" brings it back from today's findings, from any page
    await page.click('#nav .nav-item[data-hub="settings"]');
    await page.waitForSelector('.page[data-page="settings"]');
    await page.click('[data-testid="help-trigger"]');
    await page.waitForSelector('.page[data-page="overview"]');
    await planOn(page, 'open');
    assert((await get(t)).state.status === 'open' && !(await get(t)).state.neverShow, 'the "?" restarted it');
    // and when it is folded the "?" opens it
    await page.click('[data-testid="plan-later"]');
    await planOn(page, 'later');
    await page.click('#nav .nav-item[data-hub="games"]');
    await page.click('[data-testid="help-trigger"]');
    await page.waitForSelector('.page[data-page="overview"]');
    await planOn(page, 'open');
  }, { einfach: true, plan: true });

  test('Dein Plan: Überspringen ist jederzeit möglich, der nächste Schritt rückt nach, „Doch machen“ holt ihn zurück', async (t) => {
    const page = await openApp(t, '');
    await planOn(page, 'open');
    const before = await ids(page);
    await page.click(card + ' li.plan-step.is-active [data-testid="plan-skip"]');
    await page.waitForFunction((sel) => !!document.querySelector(sel + ' li.plan-step.is-skipped'), card, { timeout: 8000 });
    assert(await stateOf(page, before[0]) === 'skipped', 'the step is skipped');
    assert(await page.$eval(card + ' li.plan-step[data-step="' + before[1] + '"]', e => e.classList.contains('is-active')), 'the next step is now the open one');
    assert((await ids(page)).join() === before.join(), 'order and set of steps unchanged');
    assert(/1 übersprungen/.test(await textOf(page, '[data-testid="plan-count"]')), 'the count says so');
    assert((await get(t)).steps[0].state === 'skipped', 'remembered');
    await page.click(card + ' [data-testid="plan-unskip"]');
    await page.waitForFunction((sel) => !document.querySelector(sel + ' li.plan-step.is-skipped'), card, { timeout: 8000 });
    assert(await stateOf(page, before[0]) === 'todo', 'back to todo');
  }, { einfach: true, plan: true });

  // ------------------------------------------------------------------ the button leads somewhere
  test('Dein Plan: „Jetzt machen“ führt zur richtigen Stelle – das Paket öffnet die Vorschau, die anderen Schritte die Seite, das Ziel ist dezent markiert', async (t) => {
    const page = await openApp(t, '');
    await planOn(page, 'open');
    const d = await get(t);
    const pkg = d.steps.find(s => s.id === 'package');
    if (pkg) {
      await openStep(page, 'package');
      await page.click(card + ' li.plan-step[data-step="package"] [data-testid="plan-go"]');
      await page.waitForSelector('[data-testid="plan-preview"]', { timeout: 30000 });
      assert(await page.$('[data-testid="pvw-confirm"]'), 'the one preview of the Plan-Motor, with its confirm button - nothing was applied yet');
      await shot(page, 'plan-package-preview-1360');
      await page.click('[data-testid="pvw-cancel"]');
      await page.waitForFunction(() => !document.querySelector('[data-testid="plan-preview"]'), null, { timeout: 8000 });
      assert((await get(t)).steps.find(s => s.id === 'package').state === 'todo', 'cancelling changes nothing');
    }
    for (const s of d.steps.filter(x => x.action === 'page')) {
      await goStart(page);
      await page.waitForSelector('.page[data-page="overview"]');
      await planOn(page, 'open');
      const title = card + ' li.plan-step[data-step="' + s.id + '"] [data-testid="plan-step-title"]';
      if (await page.$(title)) await page.click(title);
      await page.click(card + ' li.plan-step[data-step="' + s.id + '"] [data-testid="plan-go"]');
      await page.waitForSelector('.page[data-page="' + s.page + '"]', { timeout: 15000 });
      const hub = await page.evaluate((p) => window.__velox.hubOf(p).id, s.page);
      assert(await page.$eval('#nav .nav-item[data-hub="' + hub + '"]', e => e.classList.contains('is-plan-target')), s.id + ': the target area is marked quietly');
      await settle(page);   // the scan the button may start shows its job window, like for a user
      assert(await page.evaluate(() => !document.querySelector('.layer, .scrim'), null), s.id + ': nothing dims the page');
    }
  }, { einfach: true, plan: true });

  // ------------------------------------------------------------------ steps tick themselves
  test('Dein Plan: ein Schritt hakt sich selbst ab, wenn der Nutzer die Sache woanders erledigt – und sagt es', async (t) => {
    await freshPlan(t);
    const page = await openApp(t, '');
    await planOn(page, 'open');
    const before = await get(t);
    const n = before.steps.length;
    assert(before.steps.some(s => s.id === 'network'), 'the network step is there (never tested)');
    await mockCtl(t, { fix: 'network' });
    if (!MOCK) await networkTest(t);
    await refresh(page);
    await page.waitForFunction((sel) => !!document.querySelector(sel + ' li.plan-step[data-step="network"].is-done'), card, { timeout: 15000 });
    assert(await stateOf(page, 'network') === 'done', 'the network step is ticked');
    assert(new RegExp('^1 von ' + n + ' erledigt').test(await textOf(page, '[data-testid="plan-count"]')), 'the count follows: ' + await textOf(page, '[data-testid="plan-count"]'));
    assert(/Erledigt/.test(await textOf(page, card + ' li.plan-step[data-step="network"]')), 'it says "Erledigt"');
    assert(/Erledigt: /.test(await textOf(page, '[data-testid="plan-live"]')), 'a screen reader is told: ' + await textOf(page, '[data-testid="plan-live"]'));
    assert(await page.$eval(card + ' li.plan-step[data-step="network"] .plan-num', e => !!e.querySelector('svg')), 'the number turned into a tick');
    assert((await get(t)).steps.find(s => s.id === 'network').state === 'done', 'the backend agrees');
    await topShot(page, 'plan-step-done-1360');
    // a step that is done is not offered again: no button on it
    assert(!(await page.$(card + ' li.plan-step[data-step="network"] [data-testid="plan-go"]')), 'no button on a done step');
  }, { einfach: true, plan: true });

  test('Dein Plan: das Paket über „Jetzt machen“ anwenden – der Schritt hakt sich ab und die Empfehlung steht nirgends mehr', async (t) => {
    if (MOCK) return;   // the mock has no real PC: the step ticks through its findings (see the test above)
    const page = await openApp(t, '');
    await planOn(page, 'open');
    const d = await get(t);
    assert(d.steps.some(x => x.id === 'package'), 'the package step is there: ' + d.steps.map(x => x.id));
    await openStep(page, 'package');
    await page.click(card + ' li.plan-step[data-step="package"] [data-testid="plan-go"]');
    await page.waitForSelector('[data-testid="plan-preview"]', { timeout: 30000 });
    await page.click('[data-testid="pvw-confirm"]');
    await page.waitForFunction((sel) => { const e = document.querySelector(sel + ' li.plan-step[data-step="package"]'); return !!e && e.dataset.state === 'done'; }, card, { timeout: 120000 });
    // the package of "PC optimieren" has its clean-up part: the clean-up step ticks with it (when there is one)
    assert(/^[12] von \d+ erledigt/.test(await textOf(page, '[data-testid="plan-count"]')), 'the count follows: ' + await textOf(page, '[data-testid="plan-count"]'));
    assert((await ids(page)).join() === d.steps.map(x => x.id).join(), 'the plan keeps its steps and their order');
    assert((await api(t.server, 'GET', '/api/hints')).json.hints.every(x => x.id !== 'recommend'), 'the hint "recommend" is gone too (one finding, one place)');
    assert((await get(t)).steps.find(x => x.id === 'package').state === 'done', 'the backend agrees');
  }, { einfach: true, plan: true });

  test('Dein Plan: erst zurücksetzen, dann aufräumen – Schritt 1 gibt es nur bei Fremd-Tweaks, beide haken sich ab, wenn der Nutzer es anderswo tut; ehrlicher Text', async (t) => {
    if (!MOCK) {
      // a real PC state: the simulated PC has foreign tweaks and a full temp folder - find them like the page does
      const scan = await (async () => { const r = await api(t.server, 'POST', '/api/jobs', { type: 'detweak-scan', params: {} }); for (let i = 0; i < 300; i++) { const j = (await api(t.server, 'GET', '/api/jobs/' + r.json.jobId)).json; if (j.status !== 'running') return j; await new Promise(x => setTimeout(x, 200)); } throw new Error('detweak-scan hangs'); })();
      assert(scan.status === 'done', 'detweak-scan ran');
    }
    await freshPlan(t);
    const page = await openApp(t, '');
    await planOn(page, 'open');
    const d = await get(t);
    const ids0 = d.steps.map(x => x.id);
    assert(ids0[0] === 'detweak' && ids0[1] === 'cleanup', 'step 1 is Fremd-Tweaks, step 2 Aufräumen: ' + ids0);
    const s1 = d.steps[0];
    assert(/Windows-Standard/.test(s1.text) && /in die Quere/.test(s1.text) && /rückgängig/.test(s1.text) && /nur bekannte Fremd-Tweaks/.test(s1.text), 'why first, and honest about what VELOX can see: ' + s1.text);
    assert(await page.$eval(card + ' li.plan-step[data-step="detweak"]', e => e.classList.contains('is-active')), 'step 1 is the open one');
    await topShot(page, 'plan-chain-1360');
    // "Jetzt machen" leads straight to the scan of the Fremd-Tweaks page / the clean-up page (their own preview)
    await page.click(card + ' li.plan-step[data-step="detweak"] [data-testid="plan-go"]');
    await page.waitForSelector('.page[data-page="detweak"]', { timeout: 15000 });
    await settle(page);
    if (!MOCK) assert(await page.$('[data-testid="detweak-scan"]'), 'the page is the one with the scan');
    if (process.env.PLAN_DEBUG) console.log(JSON.stringify(await page.evaluate(() => { const n = document.querySelector('#nav .nav-item[data-hub="start"]'); const r = n.getBoundingClientRect(); const e = document.elementFromPoint(r.x + 10, r.y + 10); return { r: [r.x, r.y, r.width, r.height], top: e && (e.className + ' ' + e.id), inert: document.getElementById('app').hasAttribute('inert'), layers: document.querySelectorAll('.layer').length, layer: (document.querySelector('.layer') || {}).className }; })));
    await goStart(page);
    await planOn(page, 'open');
    await openStep(page, 'cleanup');
    await page.click(card + ' li.plan-step[data-step="cleanup"] [data-testid="plan-go"]');
    await page.waitForSelector('.page[data-page="cleanup"]', { timeout: 15000 });
    await settle(page);
    if (process.env.PLAN_DEBUG) console.log('cleanup', JSON.stringify(await page.evaluate(() => { const n = document.querySelector('#nav .nav-item[data-hub="start"]'); const r = n.getBoundingClientRect(); return { r: [r.x, r.y, r.width, r.height], hash: location.hash, busy: !!window.__velox.busy, cs: getComputedStyle(n).transform }; })));
    // the user does both somewhere else
    await mockCtl(t, { fix: 'detweak' });
    await mockCtl(t, { fix: 'cleanup' });
    if (!MOCK) {
      const run = async (type, params) => { const r = await api(t.server, 'POST', '/api/jobs', { type, params }); for (let i = 0; i < 600; i++) { const j = (await api(t.server, 'GET', '/api/jobs/' + r.json.jobId)).json; if (j.status !== 'running') return j; await new Promise(x => setTimeout(x, 200)); } throw new Error(type + ' hangs'); };
      const sc = await run('detweak-scan', {});
      const keys = sc.result.items.filter(x => x.source !== 'velox').map(x => x.key);
      assert(keys.length >= 1, 'foreign tweaks to reset: ' + keys.length);
      const rs = await run('detweak', { keys, commands: [], thenApply: [], restorePoint: false });
      assert(rs.status === 'done' && rs.result.reset >= 1, 'reset ran: ' + JSON.stringify(rs.result || rs.error));
      const cl = await run('run-action', { ids: ['cleanup.user-temp'], confirmOptIn: false });
      assert(cl.status === 'done', 'clean-up ran: ' + (cl.error || cl.status));
    }
    await goStart(page);
    await planOn(page, 'open');
    await refresh(page);
    await page.waitForFunction((sel) => ['detweak', 'cleanup'].every(id => { const e = document.querySelector(sel + ' li.plan-step[data-step="' + id + '"]'); return e && e.dataset.state === 'done'; }), card, { timeout: 30000 });
    assert(/^2 von \d+ erledigt/.test(await textOf(page, '[data-testid="plan-count"]')), 'two done: ' + await textOf(page, '[data-testid="plan-count"]'));
    if (ids0[2]) assert(await page.$eval(card + ' li.plan-step[data-step="' + ids0[2] + '"]', e => e.classList.contains('is-active')), 'the next open step moved up (' + ids0[2] + ', the package when there is one)');
    await topShot(page, 'plan-chain-ticked-1360');
  }, { einfach: true, plan: true });

  test('Dein Plan: ohne Fremd-Tweaks und mit kleinem Temp-Ordner fehlen Schritt 1 und 2 – „Schon erledigt“ sagt es', async (t) => {
    if (!MOCK) return;   // the real simulated PC has both findings (the test above); the rules are in tests/Roadmap.Tests.ps1
    await mockCtl(t, { reset: true, facts: { foreign: 0, tempMB: 60 } });
    await api(t.server, 'POST', '/api/roadmap', { action: 'restart' });
    const page = await openApp(t, '');
    await planOn(page, 'open');
    const ids1 = await ids(page);
    assert(!ids1.includes('detweak') && !ids1.includes('cleanup') && ids1[0] === 'package', 'the chain starts at the package: ' + ids1);
    assert(/Schon erledigt: .*Keine Fremd-Tweaks gefunden/.test(await textOf(page, '[data-testid="plan-already"]')), 'says so: ' + await textOf(page, '[data-testid="plan-already"]'));
  }, { einfach: true, plan: true });

  test('Dein Plan: alles erledigt oder übersprungen – ein ruhiger Abschluss, einmal; danach keine Wiederholung', async (t) => {
    await freshPlan(t);
    const page = await openApp(t, '');
    await planOn(page, 'open');
    const d = await get(t);
    assert(d.steps.some(s => s.id === 'network'), 'the network step is there: ' + d.steps.map(s => s.id));
    for (const s of d.steps) if (s.id !== 'network') await skipStep(page, s.id);
    await mockCtl(t, { fix: 'network' });
    if (!MOCK) await networkTest(t);
    await refresh(page);
    await planOn(page, 'closing');
    assert(/Geschafft/.test(await textOf(page, card)) && /Frag VELOX/.test(await textOf(page, card)), 'closing words: ' + await textOf(page, card));
    assert((await page.$$(card + ' li.plan-step')).length === 0, 'the list is gone');
    await topShot(page, 'plan-closing-1360');
    await page.click('[data-testid="plan-close"]');
    await planOff(page);
    assert((await get(t)).state.status === 'done', 'closed: ' + JSON.stringify((await get(t)).state));
    await page.reload(); await page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });
    await page.waitForTimeout(1500);
    assert(await page.$eval(card, e => e.hidden), 'no repetition after it is done');
    await page.click('[data-testid="help-trigger"]');
    await planOn(page, 'open');
    assert((await ids(page)).length >= 1, 'the "?" can always start it again');
  }, { einfach: true, plan: true });

  // ------------------------------------------------------------------ "Hier zuerst" and the plan do not repeat each other
  test('Dein Plan und „Hier zuerst“ sagen nichts doppelt: was ein offener Schritt abdeckt, steht nur im Plan; Neustart & Co. bleiben oben', async (t) => {
    if (MOCK) {
      await api(t.server, 'POST', '/__mock/hints', { reset: true, findings: [
        { id: 'restart', kind: 'restart', severity: 'important', priority: 80, area: 'start', page: 'overview', title: 'Neustart nötig', text: 'Windows muss neu starten – damit alles wirkt.', cta: 'Zum Neustart', fingerprint: 'r', evidence: { source: 'needs' } },
        { id: 'games.new', kind: 'games.new', severity: 'info', priority: 40, area: 'games', page: 'games', title: 'Neues Spiel gefunden', text: 'VELOX hat Valorant entdeckt.', cta: 'Zu den Spielen', fingerprint: 'V', evidence: { source: 'games' } },
        { id: 'recommend', kind: 'recommend', severity: 'info', priority: 45, area: 'optimize', page: 'tweaks', title: '24 empfohlene Anpassungen sind noch aus', text: 'Aus dem Paket „Gaming“.', cta: 'Anpassungen ansehen', fingerprint: 'g|24', evidence: { source: 'scan' } }] });
    }
    const page = await openApp(t, '');
    await planOn(page, 'open');
    await page.waitForTimeout(800);
    const h = (await api(t.server, 'GET', '/api/hints')).json;
    const covered = h.hints.filter(x => x.covered).map(x => x.id);
    assert(covered.length >= 1, 'the open steps cover at least one hint: ' + JSON.stringify(h.hints.map(x => [x.id, x.covered])));
    assert(!h.first || !h.first.covered, '"first" is never a covered hint');
    const shown = await page.$$eval('[data-testid="first-card"] [data-hint]', els => els.map(e => e.dataset.hint));
    assert(shown.every(id => !covered.includes(id)), 'the card "Hier zuerst" shows none of them: shown ' + shown + ' covered ' + covered);
    if (MOCK) assert(shown.includes('restart'), 'an urgent thing that is not part of the plan stays on "Hier zuerst"');
    // the dots on the menu stay (they point to a page, not to a card)
    // and once the plan is hidden, the hints speak for themselves again
    await page.click('[data-testid="plan-hide"]');
    await planOff(page);
    await page.waitForTimeout(800);
    const h2 = (await api(t.server, 'GET', '/api/hints')).json;
    assert(h2.hints.every(x => !x.covered), 'without an open plan nothing is covered');
  }, { einfach: true, plan: true });

  // ------------------------------------------------------------------ once per version
  test('Dein Plan: nur beim ersten Start einer neuen Version – nicht erneut, bei einer neueren wieder; „Nicht mehr zeigen“ gilt für spätere Versionen', async (t) => {
    if (!MOCK) return;   // the real backend: tests/Roadmap.Tests.ps1 (cycle) and the seeded-version test below
    await mockCtl(t, { reset: true, version: '4.1.0', setupDone: false });
    const page = await openApp(t, '');
    await planOn(page, 'open');
    let c = (await api(t.server, 'POST', '/__mock/roadmap', {})).json;
    assert(c.calls.build === 1, 'built once: ' + JSON.stringify(c.calls));
    await page.reload(); await page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });
    await planOn(page, 'open');
    c = (await api(t.server, 'POST', '/__mock/roadmap', {})).json;
    assert(c.calls.build === 1, 'same version: not built again');
    // a newer version: a new plan, this time as an update
    await mockCtl(t, { version: '4.2.0' });
    await page.reload(); await page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });
    await planOn(page, 'open');
    c = (await api(t.server, 'POST', '/__mock/roadmap', {})).json;
    assert(c.calls.build === 2, 'a newer version builds a new plan: ' + JSON.stringify(c.calls));
    assert((await get(t)).state.kind === 'update' && (await get(t)).state.fromVersion === '4.1.0', 'as an update from 4.1.0: ' + JSON.stringify((await get(t)).state));
    // "Nicht mehr zeigen" survives the next version
    await page.click('[data-testid="plan-hide"]');
    await planOff(page);
    await mockCtl(t, { version: '4.3.0' });
    await page.reload(); await page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });
    await page.waitForTimeout(1200);
    assert(await page.$eval(card, e => e.hidden), 'hidden for good stays hidden');
    assert((await get(t)).state.status === 'hidden', 'also in the backend');
  }, { einfach: true });

  test('Dein Plan: wartet auf Intro, Scan und Einrichtungs-Assistent – und erscheint, sobald der Assistent zu ist', async (t) => {
    const s = await startServer([], { plan: true });
    try {
      await api(s, 'POST', '/api/settings', { introMode: 'off', advanced: 'none', setup: { done: false } });
      const t2 = Object.assign(Object.create(t), { server: s });
      const page = await openApp(t2, 'overview');
      await page.waitForSelector('[data-testid="setup"]', { timeout: 60000 }).catch(async (e) => { throw new Error(e.message.split('\n')[0] + ' | ' + JSON.stringify(await page.evaluate(() => ({ setup: window.__velox.settings.setup, busy: window.__velox.busy, scanning: window.__velox.scanning, splash: !document.getElementById('splash').hidden, dataSplash: document.getElementById('app').hasAttribute('data-splash'), profile: !!window.__velox.state.profile })))); });
      await page.waitForTimeout(1500);
      assert(await page.$eval(card, e => e.hidden), 'while the wizard is open there is no plan');
      assert((await get(t2)).state.status === 'pending', 'not built yet: it waits for the wizard');
      // the wizard does not list a second introduction: its last page points to the plan
      await page.click('[data-testid="setup-skip"]');
      await page.waitForSelector('.layer .dialog [data-action="confirm"]');
      await page.click('.layer .dialog [data-action="confirm"]');
      await page.waitForFunction(() => !document.querySelector('[data-testid="setup"]'), null, { timeout: 8000 });
      await planOn(page, 'open');
      const d = await get(t2);
      assert(d.state.kind === 'fresh' && d.state.status === 'open' && d.steps.length >= 3 && !d.whatsNew, 'a fresh install: the plan, no "Neu in"');
      assert(await page.evaluate(() => !document.getElementById('app').hasAttribute('inert')), 'the app is usable');
      await topShot(page, 'plan-after-setup-1360');
    } finally { stopServer(s); }
  });

  // ------------------------------------------------------------------ "Neu in 4.1" (an update only)
  test('Dein Plan: Updater sehen EINMAL „Neu in 4.1“ in der Karte (3–4 Punkte, wegklickbar, kein Popup); Neuinstallationen nicht', async (t) => {
    let s = null; let t2 = t;
    const verify = async (page) => {
      await planOn(page, 'open');
      await page.waitForSelector('[data-testid="plan-new"]', { timeout: 15000 });
      const items = await page.$$eval('[data-testid="plan-new"] li', els => els.map(e => e.textContent));
      assert(items.length >= 3 && items.length <= 4, '3-4 points: ' + items.length);
      assert(/Neu in 4\.1/.test(await textOf(page, '[data-testid="plan-new"]')), 'titled "Neu in 4.1"');
      assert(await page.evaluate((sel) => !!document.querySelector(sel + ' [data-testid="plan-new"]') && !document.querySelector('.layer') && ![...document.querySelectorAll('#toasts .toast')].some(x => /Neu in/.test(x.textContent)), card), 'it is part of the card - no popup, no toast about it');
      await topShot(page, 'plan-update-1360');
      await page.click('[data-testid="plan-new-ok"]');
      await page.waitForFunction(() => !document.querySelector('[data-testid="plan-new"]'), null, { timeout: 8000 });
      await page.reload(); await page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });
      await planOn(page, 'open');
      assert(!(await page.$('[data-testid="plan-new"]')), 'once: it does not come back');
    };
    try {
      if (MOCK) {
        await mockCtl(t, { reset: true, version: '4.1.0', setupDone: true });
      } else {
        s = await startServer([], { plan: 'keep', env: { VELOX_ROADMAP_VERSION: '4.1.0' }, seed: (root) => {
          fs.writeFileSync(path.join(root, 'hints-sim.json'), JSON.stringify({ version: 1, dismissed: {}, seen: {}, roadmap: { version: '4.0.0', kind: 'fresh', status: 'done', steps: [], neverShow: false } }));
        } });
        await api(s, 'POST', '/api/settings', { introMode: 'off', setup: { done: true }, advanced: 'none' });
        t2 = Object.assign(Object.create(t), { server: s });
      }
      const page = await openApp(t2, '');
      const d = MOCK ? null : await get(t2);
      if (d) assert(d.state.kind === 'update' && d.state.fromVersion === '4.0.0', 'an update from 4.0.0: ' + JSON.stringify(d.state));
      await verify(page);
      // a fresh install gets no "Neu in"
      if (MOCK) {
        await mockCtl(t, { reset: true, version: '4.1.0', setupDone: false });
        const p2 = await openApp(t, '');
        await planOn(p2, 'open');
        assert(!(await p2.$('[data-testid="plan-new"]')), 'a fresh install: no "Neu in"');
      }
    } finally { if (s) stopServer(s); }
  }, { einfach: true });

  test('Dein Plan: ein echter Neustart der Oberfläche – dieselbe Version baut keinen zweiten Plan, die Reihenfolge bleibt', async (t) => {
    const page = await openApp(t, '');
    await planOn(page, 'open');
    const a = await get(t);
    await page.reload(); await page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });
    await planOn(page, 'open');
    const b = await get(t);
    assert(a.state.createdAt === b.state.createdAt && a.steps.map(s => s.id).join() === b.steps.map(s => s.id).join(), 'same plan after a reload: ' + a.state.createdAt + ' vs ' + b.state.createdAt);
    assert((await ids(page)).join() === b.steps.map(s => s.id).join(), 'and the card shows it');
  }, { einfach: true, plan: true });

  // ------------------------------------------------------------------ KI wording
  test('Dein Plan: ohne KI-Anbieter formulieren Regeln und nichts behauptet KI; mit Anbieter formuliert die KI NUR um, die Schritte bleiben', async (t) => {
    let s = null; let t2 = t;
    try {
      await api(t.server, 'POST', '/api/settings', { ai: { provider: '' } });   // "automatic": a provider an earlier test chose (e.g. offline) is the user's own decision and would stop the wording
      if (!MOCK) {
        s = await startServer([], {});
        await api(s, 'POST', '/api/settings', { introMode: 'off', setup: { done: true }, advanced: 'none' });
        t2 = Object.assign(Object.create(t), { server: s });
        await api(s, 'POST', '/api/roadmap', { action: 'restart' });
      }
      // 1) no provider: rule texts, no word of KI, the KI job never runs
      const p1 = await openApp(t2, '');
      await planOn(p1, 'open');
      await p1.waitForTimeout(1200);
      const plain = await get(t2);
      assert(!plain.ai.used && plain.steps.every(x => !x.ai), 'no KI text without a provider');
      assert(!(await p1.$('[data-testid="plan-ai"]')) && !/\bKI\b|Formuliert von/.test(await textOf(p1, card)), 'the card says nothing about KI');
      if (MOCK) assert((await api(t2.server, 'POST', '/__mock/roadmap', {})).json.calls.words === 0, 'the KI job was never started');
      // 2) a provider is set up: the open steps are re-phrased, nothing else changes
      await api(t2.server, 'POST', '/api/ai/key/groq', { key: GROQ_KEY });
      if (!MOCK) FAKE_AI.roadmap = 'ok';
      const p2 = await openApp(t2, '');
      await planOn(p2, 'open');
      await p2.waitForSelector('[data-testid="plan-ai"]', { timeout: 60000 });
      const worded = await get(t2);
      assert(worded.ai.used && worded.ai.providerName === 'Groq', 'who phrased it: ' + JSON.stringify(worded.ai));
      assert(/Formuliert von Groq/.test(await textOf(p2, '[data-testid="plan-ai"]')), 'the card says so');
      assert(worded.steps.map(x => x.id).join() === plain.steps.map(x => x.id).join(), 'the same steps in the same order');
      assert(worded.steps.map(x => x.title).join('|') === plain.steps.map(x => x.title).join('|'), 'the same titles (they carry the facts)');
      const re = worded.steps.filter(x => x.state === 'todo' && x.ai);
      assert(re.length >= 1 && re.every(x => /Für deinen PC formuliert|Das lohnt sich jetzt/.test(x.text)), 're-phrased: ' + re.map(x => x.text).join(' / '));
      await shot(p2, 'plan-ki-1360');
      // 3) one try per state: a second page load does not ask again
      if (MOCK) {
        const c1 = (await api(t2.server, 'POST', '/__mock/roadmap', {})).json.calls.words;
        const p3 = await openApp(t2, ''); await planOn(p3, 'open'); await p3.waitForTimeout(1200);
        assert((await api(t2.server, 'POST', '/__mock/roadmap', {})).json.calls.words === c1, 'no second request while nothing changed');
      }
      // 4) an unusable answer: the rule texts stay, nothing claims KI, no retry loop
      if (MOCK) await mockCtl(t2, { reset: true, ai: 'bad' }); else { FAKE_AI.roadmap = 'junk'; await api(t2.server, 'POST', '/api/roadmap', { action: 'restart' }); }
      const p4 = await openApp(t2, '');
      await planOn(p4, 'open');
      await p4.waitForTimeout(2500);
      const bad = await get(t2);
      assert(!bad.ai.used && bad.steps.every(x => !x.ai) && !bad.wording.needed, 'unusable answer: rule texts, no KI claim, no retry: ' + JSON.stringify(bad.ai));
      assert(!(await p4.$('[data-testid="plan-ai"]')), 'no KI label');
    } finally { await api(t2.server, 'DELETE', '/api/ai/key/groq').catch(() => null); if (s) stopServer(s); if (!MOCK) FAKE_AI.roadmap = 'ok'; }
  }, { einfach: true, plan: true });

  test('Dein Plan: eine langsame KI hält nichts auf – was der Nutzer startet, geht vor, die Formulierung gibt nach', async (t) => {
    if (!MOCK) return;   // needs a provider that takes a minute: the mock plays Claude Code
    await mockCtl(t, { slow: true });
    await api(t.server, 'POST', '/api/settings', { ai: { provider: '' } });
    await api(t.server, 'POST', '/api/ai/key/groq', { key: GROQ_KEY });
    try {
    // not openApp(): it waits until nothing runs - and the slow wording is exactly what runs here
    const bctx = await t.browser.newContext({ viewport: { width: 1360, height: 880 } });
    t.contexts.push(bctx);
    const page = await bctx.newPage();
    t.watch(page);
    await page.goto(t.server.url);
    await page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });
    await planOn(page, 'open');
    await page.waitForFunction(() => window.__velox.busy && window.__velox.busy.type === 'roadmap-words', null, { timeout: 20000 });
    assert(await page.evaluate(() => window.__velox.busy.background === true), 'the wording runs in the background');
    assert(await page.evaluate(() => !document.documentElement.classList.contains('is-busy')), 'a background job does not fade the app (no "is-busy")');
    const t0 = Date.now();
    const started = await page.evaluate(async () => { const j = await window.__velox.runJob('games-detect', {}, { overlay: false, quiet: true }); return j ? j.status : null; });
    assert(started === 'done' && Date.now() - t0 < 10000, 'the user\'s own job ran at once (' + (Date.now() - t0) + ' ms), the wording gave way: ' + started);
    assert(!(await page.$('[data-testid="plan-ai"]')) && !(await get(t)).ai.used, 'a cancelled wording claims nothing');
    } finally { await mockCtl(t, { slow: false }); await api(t.server, 'DELETE', '/api/ai/key/groq'); }
  }, { einfach: true, plan: true });

  // ------------------------------------------------------------------ accessibility
  test('Dein Plan: barrierefrei – Überschrift, Liste, Knöpfe mit Namen, Fokus geht nicht verloren, alles per Tastatur', async (t) => {
    const page = await openApp(t, '');
    await planOn(page, 'open');
    assert(await page.$eval(card, e => e.getAttribute('aria-labelledby') === 'plan-title' && !!document.getElementById('plan-title') && document.getElementById('plan-title').tagName === 'H2'), 'a section named by its heading');
    assert(await page.$eval(card + ' ol.plan-steps', e => !!e.getAttribute('aria-label') && e.children.length >= 3), 'a labelled list');
    assert(await page.$eval(card + ' li.is-active', e => e.getAttribute('aria-current') === 'step'), 'the open step is aria-current');
    assert(await page.$eval(card + ' [data-testid="plan-go"]', e => /Jetzt machen: /.test(e.getAttribute('aria-label'))) && await page.$eval(card + ' [data-testid="plan-skip"]', e => /Überspringen: /.test(e.getAttribute('aria-label'))), 'buttons name their step');
    assert(await page.$eval('[data-testid="plan-live"]', e => e.getAttribute('aria-live') === 'polite'), 'a polite live region');
    // keyboard: Tab reaches the buttons, Enter on "Überspringen" works and the focus stays inside the card
    await page.focus(card + ' [data-testid="plan-skip"]');
    await page.keyboard.press('Enter');
    await page.waitForFunction((sel) => !!document.querySelector(sel + ' li.plan-step.is-skipped'), card, { timeout: 8000 });
    assert(await page.evaluate((sel) => document.querySelector(sel).contains(document.activeElement), card), 'focus stays in the card after an action');
    // a step title expands its text (a button with aria-expanded)
    const other = (await ids(page))[2];
    await page.focus(card + ' li.plan-step[data-step="' + other + '"] [data-testid="plan-step-title"]');
    await page.keyboard.press('Enter');
    await page.waitForFunction(([sel, id]) => document.querySelector(sel + ' li.plan-step[data-step="' + id + '"]').classList.contains('is-active'), [card, other], { timeout: 5000 });
    assert(await page.$eval(card + ' li.plan-step[data-step="' + other + '"] [data-testid="plan-step-title"]', e => e.getAttribute('aria-expanded') === 'true'), 'aria-expanded follows');
  }, { einfach: true, plan: true });
}
