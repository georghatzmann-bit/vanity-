// UI end-to-end tests of VELOX 4 step C (Spiele): variants with their own name and family chip (the "Retrac" case), the profile
// drawer (levels Auto | Angepasst | KI, every effect with why / effect / price, risk, "messbar", sources), Vorher messen -> Anwenden ->
// Nachher messen, the KI optimisation with ONE confirmation sheet, the waiting banner and its resume, own name / logo / family,
// forgetting and restoring a game, both window sizes in both themes. Registered from run-ui-tests.mjs (registerGames).
// Mock: the fake PC of tests/fixtures/games/pc4 is switched on with POST /__mock/games { fixture: 'pc4' }.
// Real: a second backend with VELOX_GAMES_FIXTURE=tests/fixtures/games/pc4 (Velox.ps1 -Simulate).
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const PC4 = path.resolve(here, '..', 'fixtures', 'games', 'pc4');

// a plain PNG (the logo of the edit test), built by hand: no image library in the tests
function crc32(buf) { let crc = 0xFFFFFFFF; for (const b of buf) { crc ^= b; for (let k = 0; k < 8; k++) crc = (crc >>> 1) ^ (0xEDB88320 & -(crc & 1)); } return (crc ^ 0xFFFFFFFF) >>> 0; }
function chunk(type, data) { const len = Buffer.alloc(4); len.writeUInt32BE(data.length); const td = Buffer.concat([Buffer.from(type), data]); const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td)); return Buffer.concat([len, td, crc]); }
function makePng(w, h, rgb) {
  const row = w * 3 + 1; const raw = Buffer.alloc(row * h);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { raw[y * row + 1 + x * 3] = rgb[0]; raw[y * row + 2 + x * 3] = rgb[1]; raw[y * row + 3 + x * 3] = rgb[2]; }
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 2;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
}

export function registerGames(H) {
  const { test, assert, openApp, goPage, toastText, shot, overflow, api, startServer, stopServer, MODE, REAL } = H;
  const sleep = (ms) => new Promise(r => setTimeout(r, ms));
  const E = { einfach: true };

  async function settled(page, timeout = 60000) {
    await page.waitForFunction(() => window.__velox && !window.__velox.busy && !window.__velox.settling && !document.querySelector('.layer .job[data-job="running"]'), null, { timeout });
    if (await page.$('.layer:not(.closing) .job .job-close:not([hidden])')) await page.click('.layer:not(.closing) .job .job-close');
    await page.waitForFunction(() => !document.querySelector('.layer .job'), null, { timeout: 8000 });
  }
  /** The fake PC with the Retrac case: mock = the control route, real = a second backend started with the fixture folder. */
  async function withPc4(t, fn) {
    if (!REAL) {
      await api(t.server, 'POST', '/__mock/games', { reset: true, fixture: 'pc4' });
      try { await fn(t); } finally { await api(t.server, 'POST', '/__mock/games', { reset: true }); }
      return;
    }
    const s = await startServer([], { env: { VELOX_GAMES_FIXTURE: PC4 } });
    await api(s, 'POST', '/api/settings', { introMode: 'off', setup: { done: true }, advanced: 'all' });
    await api(s, 'POST', '/api/roadmap', { action: 'hide' });
    const t2 = Object.assign(Object.create(t), { server: s });
    try { await fn(t2); } finally { stopServer(s); }
  }
  async function openGames(t, opts) {
    const page = await openApp(t, 'games', opts);
    await page.waitForSelector('.game-card[data-game]', { timeout: 90000, state: 'attached' });
    await settled(page);
    return page;
  }
  const idOf = (page, label) => page.evaluate((l) => { const c = Array.from(document.querySelectorAll('.game-card[data-game]')).find(x => (x.getAttribute('aria-label') || '').includes(l)); return c ? c.dataset.game : null; }, label);
  const cardSel = (id) => '.game-card[data-game="' + id + '"]';
  async function needCard(page, label) { const id = await idOf(page, label); assert(id, 'a card for ' + label + ': ' + (await page.$$eval('.game-card[data-game]', cs => cs.map(c => c.getAttribute('aria-label'))).catch(() => [])).join(' | ')); return id; }
  async function openProfile(page, id) {
    await page.click(cardSel(id) + ' [data-testid="game-profile-btn"]');
    await page.waitForSelector('[data-testid="game-profile-drawer"] .gp-eff, [data-testid="game-profile-drawer"] [data-testid="game-ki-panel"]', { timeout: 60000 });
    await sleep(380);   // the drawer slides in: measure only when it has arrived
  }
  async function closeLayers(page) {
    for (let i = 0; i < 4 && await page.$('.layer:not(.closing)'); i++) { await page.keyboard.press('Escape'); await sleep(250); }
    await page.waitForFunction(() => !document.querySelector('.layer:not(.closing)'), null, { timeout: 8000 });
  }

  // ------------------------------------------------------------------ cards: names, family chip, variant label, art
  test('Spiele 4: Varianten (Retrac) behalten Spielname und Titelbild, bekommen Familien-Chip und Varianten-Etikett', async (t) => {
    await withPc4(t, async (t) => {
      const page = await openGames(t);
      const retrac = await needCard(page, 'Retrac');
      const c = cardSel(retrac);
      assert((await page.textContent(c + ' .game-name')).trim() === 'Fortnite', 'the card is named after the game, the variant has its own chip');
      assert(/Retrac/.test(await page.textContent(c + ' [data-testid="game-variant"]')), 'variant label Retrac');
      assert(/Unreal/.test(await page.textContent(c + ' [data-testid="game-family"]')), 'family chip: ' + await page.textContent(c + ' [data-testid="game-family"]'));
      assert(/12[.,]41/.test(await page.textContent(c + ' .gc-meta')), 'version in the small line: ' + await page.textContent(c + ' .gc-meta'));
      // the official Fortnite next to it has no variant chip
      const official = await page.evaluate(() => Array.from(document.querySelectorAll('.game-card[data-game]')).find(x => x.getAttribute('aria-label') === 'Fortnite') ? true : false);
      assert(official, 'the store version is its own card');
      assert(!(await page.$(cardSel(await needCard(page, 'Lumen')) + ' [data-testid="game-variant"]')), 'an unknown game has no variant chip');
      assert(/Unreal/.test(await page.textContent(cardSel(await needCard(page, 'Lumen')) + ' [data-testid="game-family"]')), 'an unknown Unreal game is recognised as Unreal');
      // the Old Build of Counter-Strike keeps the cover of the game
      const old = await needCard(page, 'Old Build');
      await page.$eval(cardSel(old), e => e.scrollIntoView({ block: 'center' }));
      await page.waitForFunction((sel) => { const a = document.querySelector(sel + ' .gc-art'); return a && a.dataset.art === 'cover' && a.classList.contains('is-loaded'); }, cardSel(old), { timeout: 20000 });
      // hints from the detection: a settings folder without a game
      await page.waitForSelector('[data-testid="games-suggestion"]', { timeout: 10000 });
      assert(/GhostBay/.test(await page.textContent('[data-testid="games-suggestions"]')), 'hint names the project');
      const ov = await overflow(page);
      assert(ov.doc <= 0, 'no horizontal overflow: ' + JSON.stringify(ov));
      await page.$eval('.games-head', e => e.scrollIntoView({ block: 'start' }));
      await sleep(350);
      await shot(page, 'v4-games-variants-1360');
    });
  });

  // ------------------------------------------------------------------ profile drawer
  test('Spiele 4: Profil – Stufen, Wirkungen mit Warum/Wirkung/Preis, Risiko, „messbar“, Quellen; Anwenden und alles zurücknehmen', async (t) => {
    await withPc4(t, async (t) => {
      const page = await openGames(t);
      const id = await needCard(page, 'Retrac');
      await openProfile(page, id);
      const dr = '[data-testid="game-profile-drawer"]';
      assert((await page.$$eval(dr + ' [data-testid="game-levels"] .seg-btn', bs => bs.map(b => b.textContent.trim()))).join(',') === 'Auto,Angepasst,KI', 'levels Auto, Angepasst, KI');
      assert(/VELOX wählt/.test(await page.textContent(dr + ' [data-testid="game-level-desc"]')), 'level description');
      const groups = await page.$$eval(dr + ' .gp-group-h', hs => hs.map(h => h.textContent.trim()));
      assert(groups.includes('Prozessor') && groups.includes('Windows'), 'effects grouped: ' + groups.join(','));
      assert((await page.$$(dr + ' .gp-eff [data-risk]')).length >= 6, 'every effect has a risk chip');
      assert((await page.$$eval(dr + ' .gp-tag-meas', e => e.length)) >= 3, 'measurable effects are marked');
      // details of one effect: Warum / Wirkung / Preis and sources
      await page.click(dr + ' .gp-eff[data-effect="priority"] .gp-more-btn');
      await page.waitForFunction((d) => document.querySelector(d + ' .gp-eff[data-effect="priority"]').dataset.open === 'true', dr);
      const dl = await page.textContent(dr + ' .gp-eff[data-effect="priority"] .gp-dl');
      assert(/Warum/.test(dl) && /Wirkung/.test(dl) && /Preis/.test(dl), 'why, effect, price: ' + dl);
      const href = await page.getAttribute(dr + ' .gp-eff[data-effect="priority"] .gk-sources a', 'href');
      assert(/^https:\/\//.test(href), 'a source link: ' + href);
      assert(await page.$eval(dr + ' .gp-eff[data-effect="priority"] .gk-sources a', a => a.target === '_blank' && /noopener/.test(a.rel)), 'sources open outside the app, safely');
      // the preview of the game's own settings
      await page.click(dr + ' .gp-eff[data-effect="config"] .gp-more-btn');
      assert(/→|FPS-Grenze|Bewegungsunschärfe/.test(await page.textContent(dr + ' .gp-eff[data-effect="config"] .gp-preview')) || (await page.$(dr + ' .gp-eff[data-effect="config"] .gp-preview')), 'preview of the settings that change');
      // apply
      assert(/Anwenden \(\d+\)/.test(await page.textContent(dr + ' [data-testid="game-profile-apply"]')), 'the button counts the changes');
      await shot(page, 'v4-games-profile-1360');
      await page.click(dr + ' [data-testid="game-profile-apply"]');
      await page.waitForSelector(dr + ' [data-testid="game-profile-result"]', { timeout: 60000 });
      await settled(page);
      assert(await page.$eval(dr + ' .gp-eff[data-effect="priority"]', e => e.dataset.state === 'on'), 'priority is now active');
      assert(/Alles angewendet/.test(await page.textContent(dr + ' [data-testid="game-profile-apply"]')), 'nothing left to apply');
      assert(await page.$eval(cardSel(id), c => c.dataset.state === 'boosted' || c.dataset.state === 'tuned'), 'the card says Geboostet');
      assert(/Auto/.test(await page.textContent(cardSel(id) + ' [data-testid="game-level"]')), 'the card shows the level');
      await shot(page, 'v4-games-profile-applied-1360');
      // everything VELOX applied is taken back with one click
      await page.click(dr + ' [data-testid="game-profile-off"]');
      await page.waitForFunction((d) => /zurückgenommen|Alles angewendet|Anwenden/.test(document.querySelector(d + ' [data-testid="game-profile-apply"]').textContent) && document.querySelector(d + ' .gp-eff[data-effect="gpu"]').dataset.state !== 'on', dr, { timeout: 60000 });   // (priority can stay on: the fake PC has the catalog tweak for Fortnite's priority applied)
      await settled(page);
      await closeLayers(page);
      // the mock has nothing else applied; on the fake PC of the real backend Fortnite's priority comes from the catalog tweak and stays
      if (!REAL) await page.waitForFunction((sel) => document.querySelector(sel).dataset.level === 'off', cardSel(id), { timeout: 15000 });
    });
  });

  test('Spiele 4: Angepasst – jede Wirkung einzeln; was abgewählt ist, wird nicht angewendet', async (t) => {
    await withPc4(t, async (t) => {
      const page = await openGames(t);
      const id = await needCard(page, 'Counter-Strike 2 – Old Build');
      await openProfile(page, id);
      const dr = '[data-testid="game-profile-drawer"]';
      await page.click(dr + ' [data-testid="game-levels"] [data-value="custom"]');
      await page.waitForSelector(dr + ' [data-testid="game-effect-switch"]', { timeout: 30000 });
      await settled(page);
      assert((await page.$$(dr + ' [data-testid="game-effect-switch"]')).length >= 5, 'a switch per effect');
      const before = await page.textContent(dr + ' [data-testid="game-profile-apply"]');
      await page.click(dr + ' .gp-eff[data-effect="gpu"] [data-testid="game-effect-switch"]');
      await page.waitForFunction((a) => document.querySelector('[data-testid="game-profile-apply"]').textContent !== a, before, { timeout: 5000 });
      assert(await page.$eval(dr + ' .gp-eff[data-effect="gpu"]', e => e.dataset.state === 'off'), 'switched off = not applied');
      await page.click(dr + ' [data-testid="game-profile-apply"]');
      await page.waitForSelector(dr + ' [data-testid="game-profile-result"]', { timeout: 60000 });
      await settled(page);
      assert(await page.$eval(dr + ' .gp-eff[data-effect="priority"]', e => e.dataset.state === 'on'), 'priority applied');
      assert(await page.$eval(dr + ' .gp-eff[data-effect="gpu"]', e => e.dataset.state === 'off'), 'gpu stays off');
      assert(/Angepasst/.test(await page.textContent(cardSel(id) + ' [data-testid="game-level"]')), 'the card shows the level Angepasst');
      await page.click(dr + ' [data-testid="game-profile-off"]');
      await settled(page);
      await closeLayers(page);
    });
  });

  test('Spiele 4: Vorher messen – Anwenden – Nachher messen, ehrlicher Vergleich', async (t) => {
    await withPc4(t, async (t) => {
      const page = await openGames(t);
      const id = await needCard(page, 'Counter-Strike 2 – Old Build');
      await openProfile(page, id);
      const dr = '[data-testid="game-profile-drawer"]';
      await page.waitForSelector(dr + ' [data-testid="game-measure"]', { timeout: 20000 });
      assert(await page.$eval(dr + ' [data-testid="game-bench-after"]', b => b.disabled), 'Nachher geht erst nach Vorher');
      await page.click(dr + ' [data-testid="game-bench-before"]');
      await page.waitForSelector(dr + ' .gp-msteps li[data-done="true"] .gp-m-val', { timeout: 120000 });
      await settled(page, 120000);
      assert(!(await page.$eval(dr + ' [data-testid="game-bench-after"]', b => b.disabled)), 'Nachher is possible now');
      await page.click(dr + ' [data-testid="game-profile-apply"]');
      await page.waitForSelector(dr + ' [data-testid="game-profile-result"]', { timeout: 60000 });
      await settled(page);
      await page.click(dr + ' [data-testid="game-bench-after"]');
      await page.waitForSelector(dr + ' [data-testid="game-compare"]', { timeout: 120000 });
      await settled(page, 120000);
      const txt = await page.textContent(dr + ' [data-testid="game-compare"]');
      assert(txt.length > 10 && !/garantiert|verspricht \d/i.test(txt), 'the lab\'s own honest sentence: ' + txt);
      assert((await page.$$(dr + ' .gp-m-val')).length === 2, 'both measurements are shown');
      await page.$eval(dr + ' [data-testid="game-measure"]', e => e.scrollIntoView({ block: 'center' }));
      await shot(page, 'v4-games-measure-1360');
      await page.click(dr + ' [data-testid="game-profile-off"]');
      await settled(page);
      await closeLayers(page);
    });
  });

  // ------------------------------------------------------------------ KI optimisation
  test('Spiele 4: KI optimiert – EIN Bestätigungsblatt, Zeitleiste, Wartebanner, Rückgängig', async (t) => {
    await withPc4(t, async (t) => {
      const page = await openGames(t);
      const id = await needCard(page, 'Counter-Strike 2 – Old Build');
      await page.click(cardSel(id) + ' [data-testid="game-ki-card-btn"]');
      await page.waitForSelector('[data-testid="game-ki-sheet"]', { timeout: 120000 });
      const sheet = '[data-testid="game-ki-sheet"]';
      assert((await page.$$(sheet + ' .gk-change')).length >= 1, 'the sheet lists what will change');
      assert((await page.$$(sheet + ' .gk-sources a')).length >= 1, 'with sources');
      assert((await page.$$(sheet + ' [data-risk]')).length >= 1, 'and a risk each');
      const steps = await page.$$eval(sheet + ' .gk-step-label', e => e.map(x => x.textContent.trim()));
      assert(steps.length >= 6 && steps.some(s => /Sicherung/.test(s)) && steps.some(s => /Nachher/.test(s)), 'the whole procedure is shown: ' + steps.join(' > '));
      assert(/Hardware|Pfade/.test(await page.textContent(sheet)), 'what is sent to the KI is stated');
      assert((await api(t.server, 'GET', '/api/games/state')).json.pending.length === 0, 'nothing has been applied yet');
      await sleep(350);
      await shot(page, 'v4-games-ki-sheet-1360');
      // ONE confirmation, then it runs by itself
      await page.click('[data-testid="game-ki-confirm"]');
      await page.waitForSelector('[data-testid="games-pending"]:not([hidden]) [data-testid="game-resume"]', { timeout: 120000 });
      await settled(page, 120000);
      assert(!(await page.$('[data-testid="game-ki-sheet"]')), 'only one sheet');
      const pend = (await api(t.server, 'GET', '/api/games/state')).json.pending;
      assert(pend.length === 1 && /Spielstart|Spiel/.test(pend[0].text), 'the run waits for the next start of the game: ' + JSON.stringify(pend));
      assert(await page.$eval('[data-testid="game-resume"]', b => b.disabled), 'resume is off while the game has not started');
      assert(!(await page.$eval(cardSel(id) + ' [data-testid="game-ki-state"]', e => e.hidden)), 'the card says the KI waits');
      await page.$eval('.games-head', e => e.scrollIntoView({ block: 'start' }));
      await sleep(300);
      await shot(page, 'v4-games-ki-pending-1360');
      // Start shows the same wait as ONE quiet line with a door to Spiele (and nothing else of the run)
      await goPage(page, 'overview');
      await page.waitForSelector('[data-testid="home-waiting"]:not([hidden])', { timeout: 30000 });
      assert(/wartet auf deinen nächsten Spielstart/.test(await page.textContent('[data-testid="home-waiting"]')), 'Start says the KI waits: ' + await page.textContent('[data-testid="home-waiting"]'));
      assert(!(await page.$('[data-testid="home-waiting"] [data-testid="game-resume"]')), 'the run is controlled on Spiele only');
      await shot(page, 'v4-home-waiting-1360');
      await page.click('[data-testid="home-waiting-go"]');
      await page.waitForSelector('[data-testid="games-pending"]:not([hidden])', { timeout: 30000 });
      // the profile shows the run as a timeline, with the way back
      await openProfile(page, id);   // a game with a KI run opens on the level KI
      const dr = '[data-testid="game-profile-drawer"]';
      await page.waitForSelector(dr + ' [data-testid="game-timeline"] .gk-step', { timeout: 20000 });
      assert(/Angewendet|Spielstart/.test(await page.textContent(dr + ' [data-testid="game-ki-status"]')), 'status in words');
      assert(await page.$eval(dr + ' .gk-step[data-step="apply"]', e => e.dataset.status === 'done'), 'the apply step is done');
      assert(await page.$eval(dr + ' .gk-step[data-step="after"]', e => e.dataset.status === 'waiting'), 'the measurement after waits');
      await shot(page, 'v4-games-ki-timeline-1360');
      await page.click(dr + ' [data-testid="game-ki-undo"]');
      await page.waitForFunction(() => !document.querySelector('[data-testid="game-ki-undo"]'), null, { timeout: 60000 });
      await settled(page);
      assert((await api(t.server, 'GET', '/api/games/state')).json.pending.length === 0, 'undone: nothing waits any more');
      await closeLayers(page);
      await page.waitForFunction(() => document.querySelector('[data-testid="games-pending"]').hidden, null, { timeout: 15000 });
    });
  });

  test('Spiele 4: KI-Optimierung ablehnen ändert nichts', async (t) => {
    await withPc4(t, async (t) => {
      const page = await openGames(t);
      const id = await needCard(page, 'Counter-Strike 2 – Old Build');
      await page.click(cardSel(id) + ' [data-testid="game-ki-card-btn"]');
      await page.waitForSelector('[data-testid="game-ki-sheet"]', { timeout: 120000 });
      await page.click('[data-testid="game-ki-cancel"]');
      await page.waitForFunction(() => !document.querySelector('[data-testid="game-ki-sheet"]'), null, { timeout: 5000 });
      await settled(page, 60000);
      assert(/Nichts geändert/.test(await toastText(page)), 'the toast says nothing changed');
      const st = (await api(t.server, 'GET', '/api/games/state')).json;
      assert(st.pending.length === 0, 'nothing waits');
      assert(await page.$eval(cardSel(id), c => c.dataset.state === 'off'), 'the game is not boosted');
    });
  });

  test('Spiele 4: die wartende KI-Optimierung setzt sich fort, sobald das Spiel gestartet wurde', async (t) => {
    await api(t.server, 'POST', '/__mock/games', { reset: true, fixture: 'pc4' });
    const page = await openGames(t);
    const id = await needCard(page, 'Counter-Strike 2 – Old Build');
    await page.click(cardSel(id) + ' [data-testid="game-ki-card-btn"]');
    await page.waitForSelector('[data-testid="game-ki-confirm"]', { timeout: 60000 });
    await page.click('[data-testid="game-ki-confirm"]');
    await page.waitForSelector('[data-testid="games-pending"]:not([hidden])', { timeout: 60000 });
    await settled(page);
    // the game starts: the page polls GET /api/games/state and continues the run by itself
    await api(t.server, 'POST', '/__mock/games', { ready: true });
    await page.waitForFunction(() => document.querySelector('[data-testid="games-pending"]').hidden, null, { timeout: 30000 });
    await settled(page, 60000);
    const runs = (await api(t.server, 'GET', '/api/games/state')).json.runs;
    assert(runs[0].status === 'done' && /Messbar|Kein messbarer/.test(runs[0].headline), 'finished with an honest report: ' + JSON.stringify(runs[0]));
    assert(/Mess|fertig|Fertig/.test(await toastText(page)), 'a toast reports it');
    await openProfile(page, id);
    await page.waitForSelector('[data-testid="game-ki-report"]', { timeout: 20000 });
    assert(/FPS/.test(await page.textContent('[data-testid="game-ki-report"]')), 'the report names the measurement');
    await shot(page, 'v4-games-ki-report-1360');
    await closeLayers(page);
    await api(t.server, 'POST', '/__mock/games', { reset: true });
  }, { mockOnly: true });

  test('Spiele 4: ohne Web-Recherche sagt das Blatt es und nutzt das geprüfte Wissen; ohne PresentMon ist Messen aus', async (t) => {
    await api(t.server, 'POST', '/__mock/games', { reset: true, fixture: 'pc4', fallback: true, presentMon: false });
    const page = await openGames(t);
    const id = await needCard(page, 'Counter-Strike 2 – Old Build');
    await page.click(cardSel(id) + ' [data-testid="game-ki-card-btn"]');
    await page.waitForSelector('[data-testid="game-ki-sheet"]', { timeout: 60000 });
    assert(/nicht erreichbar/.test(await page.textContent('[data-testid="game-ki-sheet"] .gk-note')), 'the fallback is named');
    await page.click('[data-testid="game-ki-cancel"]');
    await settled(page);
    await openProfile(page, id);
    assert(await page.$eval('[data-testid="game-bench-before"]', b => b.disabled), 'measuring needs PresentMon');
    assert(/PresentMon/.test(await page.textContent('[data-testid="game-measure"]')), 'and says so');
    await closeLayers(page);
    await api(t.server, 'POST', '/__mock/games', { reset: true });
  }, { mockOnly: true });

  // ------------------------------------------------------------------ edit: own name, logo, family, forget
  test('Spiele 4: Bearbeiten – eigener Name, eigenes Logo, Familie; SVG wird abgelehnt; Zurücksetzen; Ausblenden und Einblenden', async (t) => {
    await withPc4(t, async (t) => {
      const page = await openGames(t);
      const id = await needCard(page, 'Lumen Isles');
      const c = cardSel(id);
      await page.click(c + ' [data-testid="game-edit-btn"]');
      await page.waitForSelector('[data-testid="game-edit"]', { timeout: 10000 });
      // name
      await page.fill('[data-testid="game-edit-name"]', 'Meine Insel');
      // a logo: svg is refused, png is taken (and scaled to fit the request)
      await page.setInputFiles('[data-testid="game-edit-logo-file"]', { name: 'logo.svg', mimeType: 'image/svg+xml', buffer: Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"/>') });
      await page.waitForSelector('.ge-error:not([hidden])', { timeout: 5000 });
      assert(/SVG/.test(await page.textContent('.ge-error')), 'svg is refused with a plain sentence');
      await page.setInputFiles('[data-testid="game-edit-logo-file"]', { name: 'logo.png', mimeType: 'image/png', buffer: makePng(96, 96, [200, 40, 160]) });
      await page.waitForSelector('.ge-logo img', { timeout: 5000 });
      await sleep(350);
      await shot(page, 'v4-games-edit-1360');
      await page.click('[data-testid="game-edit-save"]');
      await page.waitForFunction(() => !document.querySelector('[data-testid="game-edit"]'), null, { timeout: 30000 });
      await settled(page);
      await page.waitForFunction((l) => Array.from(document.querySelectorAll('.game-card[data-game] .game-name')).some(n => n.textContent === l), 'Meine Insel', { timeout: 15000 });
      const id2 = await needCard(page, 'Meine Insel');
      await page.$eval(cardSel(id2), e => e.scrollIntoView({ block: 'center' }));
      await page.waitForFunction((sel) => { const i = document.querySelector(sel + ' .gc-art'); return i && i.dataset.art === 'icon' && i.classList.contains('is-loaded'); }, cardSel(id2), { timeout: 20000 });
      // it survives a reload
      await page.reload();
      await page.waitForSelector('.game-card[data-game]', { timeout: 90000 });
      await settled(page);
      assert(await idOf(page, 'Meine Insel'), 'the own name is kept after a reload');
      const again = await idOf(page, 'Meine Insel');
      await page.$eval(cardSel(again), e => e.scrollIntoView({ block: 'center' }));
      await page.waitForFunction((sel) => { const i = document.querySelector(sel + ' .gc-art'); return i && i.dataset.art === 'icon' && i.classList.contains('is-loaded'); }, cardSel(again), { timeout: 20000 });
      // family
      await page.click(cardSel(again) + ' [data-testid="game-edit-btn"]');
      await page.waitForSelector('[data-testid="game-edit-family"]');
      await page.selectOption('[data-testid="game-edit-family"]', 'unity');
      await page.click('[data-testid="game-edit-save"]');
      await page.waitForFunction(() => !document.querySelector('[data-testid="game-edit"]'), null, { timeout: 30000 });
      await settled(page);
      await page.waitForFunction((sel) => /Unity/.test((document.querySelector(sel + ' [data-testid="game-family"]') || {}).textContent || ''), cardSel(again), { timeout: 15000 });
      // back to what was detected
      await page.click(cardSel(again) + ' [data-testid="game-edit-btn"]');
      await page.click('[data-testid="game-edit-reset"]');
      await page.waitForFunction(() => !document.querySelector('[data-testid="game-edit"]'), null, { timeout: 30000 });
      await settled(page);
      await page.waitForFunction((l) => Array.from(document.querySelectorAll('.game-card[data-game] .game-name')).some(n => n.textContent === l), 'Lumen Isles', { timeout: 15000 });
      // forget = hide; the chip brings it back
      const n0 = (await page.$$('.game-card[data-game]')).length;
      await page.click(cardSel(await needCard(page, 'Lumen Isles')) + ' [data-testid="game-edit-btn"]');
      await page.click('[data-testid="game-edit-forget"]');
      await page.waitForSelector('.dialog [data-action="confirm"]', { timeout: 5000 });
      await page.click('.dialog [data-action="confirm"]');
      await settled(page, 90000);
      await page.waitForFunction((n) => document.querySelectorAll('.game-card[data-game]').length === n - 1, n0, { timeout: 60000 });
      await page.waitForSelector('[data-testid="game-hidden-btn"]:not([hidden])', { timeout: 15000 });
      await page.click('[data-testid="game-hidden-btn"]');
      await page.waitForSelector('[data-testid="game-unhide"]', { timeout: 5000 });
      await page.click('[data-testid="game-unhide"]');
      await settled(page, 90000);
      await page.waitForFunction((n) => document.querySelectorAll('.game-card[data-game]').length === n, n0, { timeout: 60000 });
      await closeLayers(page);
    });
  });

  // ------------------------------------------------------------------ simple view, keyboard, sizes
  test('Spiele 4: einfache Ansicht zeigt Auto und KI; Erweitert die Stufe Angepasst, Ziel und Technik', async (t) => {
    await withPc4(t, async (t) => {
      await api(t.server, 'POST', '/api/settings', { advanced: 'all' });
      const page = await openGames(t);
      const id = await needCard(page, 'Counter-Strike 2 – Old Build');
      await openProfile(page, id);
      const dr = '[data-testid="game-profile-drawer"]';
      assert(!!(await page.$(dr + ' [data-testid="game-profile-tech"]')) && !!(await page.$(dr + ' .gp-goals')), 'Erweitert: goal and technical lines');
      await closeLayers(page);
      await api(t.server, 'POST', '/api/settings', { advanced: 'none' });
      await page.reload();
      await page.waitForSelector('.game-card[data-game]', { timeout: 90000 });
      await settled(page);
      assert(!(await page.$('[data-testid="games-deeper"]')), 'no deeper links in the simple view');
      await openProfile(page, await needCard(page, 'Counter-Strike 2 – Old Build'));
      assert((await page.$$eval(dr + ' [data-testid="game-levels"] .seg-btn', bs => bs.map(b => b.textContent.trim()))).join(',') === 'Auto,KI', 'simple: Auto | KI');
      assert(!(await page.$(dr + ' [data-testid="game-profile-tech"]')) && !(await page.$(dr + ' .gp-goals')), 'simple: no goal picker, no technical block');
      assert((await page.$$(dr + ' .gp-eff')).length >= 5, 'but every effect still explains itself');
      await shot(page, 'v4-games-profile-simple-1360');
      await closeLayers(page);
      await api(t.server, 'POST', '/api/settings', { advanced: 'all' });
    });
  }, E);

  test('Spiele 4: Tastatur – Profil mit Enter öffnen, Escape schließt und gibt den Fokus zurück; alles per Tab erreichbar', async (t) => {
    await withPc4(t, async (t) => {
      const page = await openGames(t);
      const id = await needCard(page, 'Counter-Strike 2 – Old Build');
      await page.focus(cardSel(id) + ' [data-testid="game-profile-btn"]');
      await page.keyboard.press('Enter');
      await page.waitForSelector('[data-testid="game-profile-drawer"] .gp-eff', { timeout: 60000 });
      // the effect's details open with the keyboard and say so
      await page.focus('[data-testid="game-profile-drawer"] .gp-eff[data-effect="priority"] .gp-more-btn');
      await page.keyboard.press('Enter');
      assert(await page.$eval('[data-testid="game-profile-drawer"] .gp-eff[data-effect="priority"] .gp-more-btn', b => b.getAttribute('aria-expanded') === 'true'), 'aria-expanded follows');
      // levels: arrow keys
      await page.focus('[data-testid="game-levels"] [data-value="auto"]');
      await page.keyboard.press('ArrowRight');
      await page.waitForFunction(() => document.querySelector('[data-testid="game-levels"] [aria-checked="true"]').dataset.value !== 'auto', null, { timeout: 30000 });
      await settled(page);
      await page.keyboard.press('Escape');
      await page.waitForFunction(() => !document.querySelector('.layer:not(.closing) .drawer'), null, { timeout: 5000 });
      assert(await page.evaluate((sel) => document.activeElement && document.activeElement.closest('.game-card') && document.activeElement.closest('.game-card').matches(sel), cardSel(id)), 'focus is back on the card');
    });
  });

  test('Spiele 4: bei 1360x880 und 900x600, Nacht und Tag, ohne Überlauf – Karten, Profil, KI-Blatt, Bearbeiten', async (t) => {
    await withPc4(t, async (t) => {
      for (const theme of ['zitrus', 'tag']) {
        await api(t.server, 'POST', '/api/settings', { theme });
        for (const vp of [{ width: 1360, height: 880 }, { width: 900, height: 600 }]) {
          const tag = theme + '-' + vp.width;
          const page = await openGames(t, { viewport: vp });
          let ov = await overflow(page);
          assert(ov.doc <= 0, tag + ': cards without horizontal overflow ' + JSON.stringify(ov));
          const id = await needCard(page, 'Retrac');
          const r = await page.$eval(cardSel(id), c => { const b = c.getBoundingClientRect(); return { w: b.width, sw: c.scrollWidth, cw: c.clientWidth }; });
          assert(r.sw <= r.cw + 1, tag + ': the card fits its width ' + JSON.stringify(r));
          await page.$eval(cardSel(id), e => e.scrollIntoView({ block: 'center' }));
          await sleep(300);
          await shot(page, 'v4-games-cards-' + tag);
          // profile drawer
          await openProfile(page, id);
          const d = await page.$eval('[data-testid="game-profile-drawer"]', e => { const b = e.getBoundingClientRect(); return { r: b.right, w: b.width, h: b.height, sw: e.scrollWidth, cw: e.clientWidth }; });
          assert(d.r <= vp.width + 1 && d.h <= vp.height + 1 && d.sw <= d.cw + 1, tag + ': the drawer fits ' + JSON.stringify(d));
          await page.click('[data-testid="game-profile-drawer"] .gp-eff[data-effect="config"] .gp-more-btn');
          await sleep(350);
          const body = await page.$eval('.drawer-body', e => ({ sw: e.scrollWidth, cw: e.clientWidth }));
          assert(body.sw <= body.cw + 1, tag + ': the drawer body does not scroll sideways ' + JSON.stringify(body));
          await shot(page, 'v4-games-drawer-' + tag);
          await closeLayers(page);
          // edit sheet
          await page.click(cardSel(id) + ' [data-testid="game-edit-btn"]');
          await page.waitForSelector('[data-testid="game-edit"]');
          const dlg = await page.$eval('.dialog', e => { const b = e.getBoundingClientRect(); return { r: b.right, bt: b.bottom, sw: e.scrollWidth, cw: e.clientWidth }; });
          assert(dlg.r <= vp.width + 1 && dlg.sw <= dlg.cw + 1, tag + ': the edit sheet fits ' + JSON.stringify(dlg));
          await sleep(350);
          await shot(page, 'v4-games-edit-' + tag);
          await closeLayers(page);
          // KI sheet (the mock answers at once; the real backend researches with the fake KI)
          const ci = await needCard(page, 'Counter-Strike 2 – Old Build');
          await page.click(cardSel(ci) + ' [data-testid="game-ki-card-btn"]');
          await page.waitForSelector('[data-testid="game-ki-sheet"]', { timeout: 120000 });
          const ks = await page.$eval('.dialog', e => { const b = e.getBoundingClientRect(); return { r: b.right, sw: e.scrollWidth, cw: e.clientWidth }; });
          assert(ks.r <= vp.width + 1 && ks.sw <= ks.cw + 1, tag + ': the KI sheet fits ' + JSON.stringify(ks));
          await sleep(350);
          await shot(page, 'v4-games-ki-sheet-' + tag);
          await page.click('[data-testid="game-ki-cancel"]');
          await settled(page);
          await page.context().close();
        }
      }
      await api(t.server, 'POST', '/api/settings', { theme: 'zitrus' });
    });
  });
}
