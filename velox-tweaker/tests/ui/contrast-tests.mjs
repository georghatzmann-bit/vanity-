// VELOX 4.2 "Kontrast": WCAG AA in every colour theme, measured on what the app really paints.
// The audit (tests/ui/contrast-audit.mjs) runs on every page and on the states a user meets (toasts, dialogs, the preview drawer, hint
// dots, "Dein Plan" ...) in all eight themes; the list of violations must stay empty. Registered from run-ui-tests.mjs (registerContrast);
// mock only (it needs data in every state). tests/ui/contrast-tests.mjs is also what the scratch driver imports (prepare()).
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { auditContrast } from './contrast-audit.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const REGISTER = JSON.parse(fs.readFileSync(path.join(here, '..', '..', 'data', 'register.json'), 'utf8'));
export const THEMES = ['zitrus', 'tag', 'lagune', 'koralle', 'bernstein', 'eis', 'flieder', 'graphit'];

const hubOfPage = (id) => REGISTER.hubs.find((h) => h.pages.some((p) => p.id === id));
const READY = { doctor: '[data-testid="doctor-top"]' };   // pages that load their content after the first paint
async function go(page, id) {
  const hub = hubOfPage(id);
  await page.click('#nav .nav-item[data-hub="' + hub.id + '"]');
  await page.waitForFunction((h) => document.getElementById('hubbar').dataset.hub === h, hub.id, { timeout: 10000 });
  if (hub.pages[0].id !== id) {
    const tab = '#hubtabs .hub-tab[data-page="' + id + '"]';
    if (!(await page.$(tab))) { await page.click('#hub-advanced'); await page.waitForSelector(tab, { timeout: 10000 }); }
    await page.click(tab);
  }
  await page.waitForSelector('.page[data-page="' + id + '"]');
  if (READY[id]) await page.waitForSelector(READY[id], { timeout: 15000 }).catch(() => {});
  await page.waitForFunction(() => !document.querySelector('.page .skeleton'), null, { timeout: 8000 }).catch(() => {});
  await page.waitForTimeout(350);
}
/** Opens what a page keeps folded (details, row details, accordions) so the audit sees it too. */
async function openAll(page) {
  await page.evaluate(() => { for (const d of document.querySelectorAll('.page details')) d.open = true; });
  for (const sel of ['.page .trow-expand', '.page .bs-head']) {
    const n = Math.min((await page.$$(sel)).length, 10);
    for (let i = 0; i < n; i++) { const b = (await page.$$(sel))[i]; if (b && (await b.getAttribute('aria-expanded')) === 'false') await b.click({ timeout: 2000 }).catch(() => {}); }
  }
  await page.waitForTimeout(300);
}
const PAGE_IDS = REGISTER.hubs.flatMap((h) => h.pages.map((p) => p.id));
export const bootWait = (page) => page.waitForFunction(() => document.documentElement.classList.contains('ready') && document.getElementById('splash').hidden, null, { timeout: 60000 });

const HINTS = [
  { id: 'doctor.drivers', kind: 'doctor.bad', severity: 'critical', priority: 90, area: 'health', page: 'doctor', title: 'Der PC-Doktor hat etwas Wichtiges gefunden', text: 'Treiber: Die Grafikkarte nutzt einen alten Treiber.', cta: 'Ansehen', fingerprint: '1', evidence: { source: 'doctor' } },
  { id: 'update', kind: 'update', severity: 'important', priority: 55, area: 'health', page: 'cleanup', title: 'Es ist Platz zu holen', text: 'Der Speicher ist fast voll.', cta: 'Aufräumen öffnen', fingerprint: '3', evidence: { source: 'doctor' } },
  { id: 'games.new', kind: 'games.new', severity: 'info', priority: 40, area: 'games', page: 'games', title: 'Neues Spiel gefunden', text: 'VELOX hat Valorant entdeckt.', cta: 'Zu den Spielen', fingerprint: 'Valorant', evidence: { source: 'games' } },
];
const closeAll = async (page) => {
  await page.evaluate(() => { try { window.__job && window.__job.close(); } catch { /* gone */ } window.__job = null; document.getElementById('toasts').replaceChildren(); });
  await page.keyboard.press('Escape');
  await page.waitForTimeout(350);
};

// one view = a state of the app; setup(page, H) brings the app there, teardown(page, H) leaves it again
export const VIEWS = [
  ...PAGE_IDS.map((id) => ({ name: 'page:' + id, hover: true, setup: async (page) => { await go(page, id); await openAll(page); } })),
  // Optimieren: a filter chip pressed, a staged change (the pending bar with its list)
  { name: 'state:tweaks-staged', setup: async (page) => {
    await go(page, 'tweaks');
    await page.click('.tw-chips .chip[data-filter] >> nth=3').catch(() => {});
    await page.waitForTimeout(250);
    const sw = await page.$('.tw-list .trow:not(.is-na) .switch:not(:disabled)');
    if (sw) await sw.click();
    await page.waitForSelector('#pending.show', { timeout: 4000 }).catch(() => {});
    await page.click('#pending-list-btn').catch(() => {});
    await page.waitForTimeout(400);
  }, teardown: async (page) => { await page.keyboard.press('Escape'); await page.click('#pending-discard', { timeout: 2000 }).catch(() => {}); await page.waitForTimeout(300); } },
  { name: 'state:preview-drawer', setup: async (page) => {
    await go(page, 'presets');
    const n = (await page.$$('.pk-base')).length;
    for (let i = 0; i < n; i++) {
      await page.click('.pk-base >> nth=' + i);
      if (await page.$eval('[data-testid="pk-review"]', (b) => b.disabled)) continue;
      await page.click('[data-testid="pk-review"]');
      await page.waitForSelector('.drawer', { timeout: 5000 });
      break;
    }
    await page.evaluate(() => { for (const d of document.querySelectorAll('.drawer details')) d.open = true; });
    await page.waitForTimeout(500);
  }, teardown: closeAll },
  // PC-Doktor: "Alles beheben" - the preview with its cards
  { name: 'state:doctor-fix', setup: async (page) => {
    await go(page, 'doctor');
    await page.waitForSelector('[data-testid="doctor-fix-all"]:not([hidden])', { timeout: 20000 }).catch(() => {});
    if (await page.$('[data-testid="doctor-fix-all"]:not([hidden])')) { await page.click('[data-testid="doctor-fix-all"]'); await page.waitForSelector('.drawer', { timeout: 8000 }).catch(() => {}); }
    await page.evaluate(() => { for (const d of document.querySelectorAll('.drawer details')) d.open = true; });
    await page.waitForTimeout(500);
  }, teardown: closeAll },
  { name: 'state:search', setup: async (page) => { await go(page, 'overview'); await page.keyboard.press('Control+k'); await page.waitForSelector('.palette', { timeout: 4000 }); await page.keyboard.type('ein'); await page.waitForTimeout(400); }, teardown: closeAll },
  { name: 'state:plan', mockOnly: true, setup: async (page, H) => { await H.api('POST', '/api/roadmap', { action: 'restart' }); await page.reload(); await bootWait(page); await go(page, 'overview'); await page.waitForTimeout(800); }, teardown: async (page, H) => { await H.api('POST', '/api/roadmap', { action: 'hide' }); } },
  { name: 'state:hints', mockOnly: true, setup: async (page, H) => { await H.api('POST', '/__mock/hints', { reset: true, findings: HINTS }); await page.reload(); await bootWait(page); await go(page, 'overview'); await page.waitForSelector('.hint-dot', { timeout: 8000 }).catch(() => {}); await page.waitForTimeout(500); }, teardown: async (page, H) => { await H.api('POST', '/__mock/hints', { reset: true, findings: [] }); } },
  // the four kinds of toast (+ the signature one) with an action, an error that stays
  { name: 'state:toasts', setup: async (page) => {
    await go(page, 'overview');
    await page.evaluate(async () => {
      const m = await import('/js/ui.js');
      m.toast({ type: 'ok', title: 'Angewendet', text: '3 Anpassungen sind aktiv.', duration: 600000 });
      m.toast({ type: 'warn', title: 'Fast geschafft', text: 'Ein Neustart ist nötig.', duration: 600000 });
      m.toast({ type: 'error', title: 'Das hat nicht geklappt', text: 'Die Anpassung konnte nicht gesetzt werden.' });
      m.toast({ type: 'info', title: 'Zur Info', text: 'Ein Wiederherstellungspunkt wurde angelegt.', action: { label: 'Rückgängig', onClick() {} }, duration: 600000 });
    });
    await page.waitForTimeout(500);
  }, teardown: closeAll },
  { name: 'state:toast-signature', setup: async (page) => { await go(page, 'overview'); await page.evaluate(async () => { const m = await import('/js/ui.js'); m.toast({ type: 'ok', title: 'Fertig', text: 'Dein PC ist bereit.', signature: true, duration: 600000 }); }); await page.waitForTimeout(500); }, teardown: closeAll },
  { name: 'state:dialog-danger', setup: async (page) => { await go(page, 'overview'); await page.evaluate(async () => { const m = await import('/js/ui.js'); m.confirmDialog({ title: 'Wirklich alles entfernen?', text: 'Das lässt sich nicht rückgängig machen.', confirmLabel: 'Entfernen', danger: true, checkbox: 'Ich habe verstanden, was passiert' }); }); await page.waitForTimeout(500); }, teardown: closeAll },
  { name: 'state:dialog-info', setup: async (page) => { await go(page, 'overview'); await page.evaluate(async () => { const m = await import('/js/ui.js'); m.confirmDialog({ title: 'Anwenden?', text: 'VELOX legt vorher einen Wiederherstellungspunkt an.', confirmLabel: 'Anwenden' }); }); await page.waitForTimeout(500); }, teardown: closeAll },
  { name: 'state:job', setup: async (page) => {
    await go(page, 'overview');
    await page.evaluate(async () => {
      const m = await import('/js/ui.js');
      const j = m.jobOverlay({ title: 'Anpassungen werden angewendet', subtitle: 'Das dauert einen Moment.', cancellable: true }); window.__job = j;
      j.update({ progress: 0.42, step: 'Schritt 3 von 7', log: [{ level: 'info', msg: 'Wiederherstellungspunkt wird angelegt' }, { level: 'ok', msg: 'Angelegt' }, { level: 'warn', msg: 'Ein Dienst reagiert langsam' }, { level: 'error', msg: 'Eine Anpassung ist fehlgeschlagen' }] });
    });
    await page.waitForTimeout(500);
  }, teardown: closeAll },
  { name: 'state:job-done', setup: async (page) => {
    await go(page, 'overview');
    await page.evaluate(async () => {
      const m = await import('/js/ui.js');
      const j = m.jobOverlay({ title: 'Anpassungen werden angewendet', subtitle: 'Das dauert einen Moment.' }); window.__job = j;
      j.finish({ status: 'done', progress: 1, log: [{ level: 'ok', msg: 'Fertig' }, { level: 'warn', msg: 'Neustart nötig' }] }, { keep: true, summary: '6 Anpassungen angewendet.' });
    });
    await page.waitForTimeout(500);
  }, teardown: closeAll },
];

/** The states under the mouse: the first of each kind of control on the page (and one sidebar item) hovered in turn, the card around it audited again. */
async function hoverPass(page, theme, viewName, found, log) {
  const sig = await page.evaluate(() => {
    const out = []; const seen = new Set();
    const els = [...document.querySelectorAll('#main button, #main a[href], #main [role="tab"], #main [role="radio"], #main [role="switch"], #main label.cb, #main .trow, #main .chip, #nav .nav-item')];
    for (const el of els) {
      const r = el.getBoundingClientRect(); if (r.width < 4 || r.height < 4 || r.bottom < 0 || r.top > innerHeight || el.disabled) continue;
      const k = el.tagName + '.' + (typeof el.className === 'string' ? el.className.replace(/\b(is-|has-)[\w-]+|\benter\b|\bripple-host\b/g, '').trim() : '');
      if (seen.has(k)) continue; seen.add(k);
      el.setAttribute('data-hv', String(out.length)); out.push(k);
      if (out.length >= 9) break;
    }
    return out;
  });
  log(theme + ' ' + viewName + ': hover pass over ' + sig.length + ' kinds of control');
  for (let i = 0; i < sig.length; i++) {
    const h = await page.$('[data-hv="' + i + '"]'); if (!h) continue;
    try {
      await h.hover({ timeout: 1500 });
      await page.waitForTimeout(80);
      const list = await page.evaluate(auditContrast, { root: await h.evaluateHandle((el) => el.closest('li, article, .card, .trow, .pk-base, .pk-addon, .pk-auto, .tn-game, .rail-item, .chip-row, .page-head, section, nav, .nav') || el.parentElement) });
      for (const x of list) found.push({ theme, view: viewName + ' (Maus über ' + sig[i] + ')', ...x });
    } catch (e) { /* scrolled away or covered: nothing to hover */ }
  }
  await page.mouse.move(2, 2);
  await page.evaluate(() => document.querySelectorAll('[data-hv]').forEach((e) => e.removeAttribute('data-hv')));
}

async function settle(page) {
  await page.waitForFunction(() => window.__velox && !window.__velox.busy && !window.__velox.settling, null, { timeout: 30000 }).catch(() => {});
  await page.evaluate(() => Promise.all(document.getAnimations().filter((a) => a.effect && a.effect.getComputedTiming().iterations !== Infinity).map((a) => a.finished.catch(() => {})))).catch(() => {});
  await page.waitForTimeout(120);
}

/** Runs the audit over themes x views. H = { browser, url, api(method, path, body) }; returns [{ theme, view, kind, sel, text, fg, bg, ratio, need, ... }]. */
export async function prepare(H, { themes, views, log = () => {} } = {}) {
  const found = [];
  const T = themes || THEMES;
  const V = views ? VIEWS.filter((v) => views.some((x) => v.name.includes(x))) : VIEWS;
  await H.api('POST', '/api/settings', { introMode: 'off', setup: { done: true }, advanced: 'all', motion: 'off' });
  await H.api('POST', '/api/roadmap', { action: 'hide' });
  if (!H.real) await H.api('POST', '/__mock/hints', { reset: true, findings: [] });
  for (const theme of T) {
    const ctx = await H.browser.newContext({ viewport: { width: 1360, height: 880 } });
    const page = await ctx.newPage();
    const errs = [];
    page.on('pageerror', (e) => errs.push(e.message));
    await page.goto(H.url);
    await bootWait(page);
    await page.evaluate(async (id) => { const th = await import('/js/theme.js'); if (id.startsWith('custom:')) await th.applyTheme('custom', id.slice(7)); else await th.applyTheme(id); }, theme);
    for (const v of V) {
      try {
        await v.setup(page, H);
        await settle(page);
        const list = await page.evaluate(auditContrast, {});
        for (const x of list) found.push({ theme, view: v.name, ...x });
        log(theme + ' ' + v.name + ': ' + list.length);
        if (v.hover) await hoverPass(page, theme, v.name, found, log);
      } catch (e) { found.push({ theme, view: v.name, kind: 'ERROR', sel: String(e.message).split('\n')[0], text: '', fg: '', bg: '', ratio: 0, need: 0 }); log(theme + ' ' + v.name + ' ERROR ' + e.message.split('\n')[0]); }
      if (v.teardown) await v.teardown(page, H).catch(() => {});
    }
    if (errs.length) found.push({ theme, view: 'pageerror', kind: 'ERROR', sel: errs[0], text: '', fg: '', bg: '', ratio: 0, need: 0 });
    await ctx.close();
  }
  return found;
}

// ------------------------------------------------------------------ the tests
const CUSTOM = ['custom:#e0457b', 'custom:#7a7a7a', 'custom:#ffee00', 'custom:#2f6bff'];   // "Eigene Farbe": a pink, a grey, a yellow, a blue
const fmt = (x) => '  ' + x.view + ' [' + x.kind + '] ' + x.ratio + ':1 < ' + x.need + ':1  ' + x.fg + ' on ' + x.bg + '  ' + x.sel + (x.text ? '  "' + x.text + '"' : '');
export function registerContrast(H) {
  const { test, assert, api, MODE, REAL } = H;
  const run = async (t, themes) => {
    const views = REAL ? VIEWS.filter((v) => !v.mockOnly) : VIEWS;
    const list = await prepare({ browser: t.browser, url: t.server.url, real: REAL, api: (m, p, b) => api(t.server, m, p, b) }, { themes, views: views.map((v) => v.name) });
    assert(!list.length, themes.join(', ') + ': ' + list.length + ' colour pair(s) below WCAG AA:\n' + list.slice(0, 25).map(fmt).join('\n'));
  };
  for (const id of THEMES) test('Kontrast: alle Seiten und Zustände in "' + id + '" erreichen WCAG AA (Text 4,5:1, Bedienelemente 3:1)', (t) => run(t, [id]));
  test('Kontrast: "Eigene Farbe" (Rosa, Grau, Gelb, Blau) erreicht WCAG AA', (t) => run(t, CUSTOM));
  // the audit itself must catch what it is for - and leave good pairs alone (it is the guard of everything above)
  test('Kontrast: der Prüfer erkennt zu schwache Paare und lässt gute in Ruhe', async (t) => {
    const ctx = await t.browser.newContext({ viewport: { width: 1360, height: 880 } });
    t.contexts.push(ctx);
    const page = await ctx.newPage();
    await page.goto(t.server.url);
    await bootWait(page);
    await page.evaluate(() => {   // (the page's CSP forbids style attributes in markup: the CSSOM is fine)
      const box = document.createElement('div');
      box.id = 'audit-probe'; box.style.cssText = 'position:fixed;left:0;top:0;z-index:9999;background:#999999;padding:8px';
      const add = (tag, id, text, css) => { const e = document.createElement(tag); e.id = id; if (text) e.textContent = text; e.style.cssText = css; box.appendChild(e); return e; };
      add('p', 'bad', 'zu schwach', 'color:#888888;margin:0');
      add('p', 'big', 'gross und noch ok', 'color:#707070;font-size:26px;margin:0');
      add('p', 'good', 'gut lesbar', 'color:#000000;margin:0');
      add('input', 'ph', '', 'color:#000;background:#999;border:0').setAttribute('placeholder', 'Platzhalter');
      document.body.appendChild(box);
    });
    const list = await page.evaluate(auditContrast, {});
    const hit = (txt) => list.some((x) => x.text === txt && /#(bad|big|good)\b/.test(x.sel));
    assert(hit('zu schwach'), 'the weak pair #888 on #999 is reported');
    assert(!hit('gut lesbar'), 'black on #999 is fine');
    const big = list.find((x) => x.text === 'gross und noch ok' && x.sel.includes('#big'));
    assert(big && big.need === 3, 'large text (26 px) is reported against 3:1, not 4.5:1: ' + JSON.stringify(big));
    assert(list.some((x) => x.kind === 'placeholder' && x.sel.includes('#ph')), 'a weak placeholder is reported');
    await page.evaluate(() => document.getElementById('audit-probe').remove());
  });
}
