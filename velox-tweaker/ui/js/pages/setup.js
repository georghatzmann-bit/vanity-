// Einrichtungs-Assistent (VELOX 2.1): the full-screen guided flow of the first start - skippable, re-openable
// from Einstellungen. Steps: Dein PC (hardware profile + games) -> Dein Ziel (Gaming / Esport / Laptop /
// Streamer / Sicher) -> Aussehen (theme + animation level) -> KI (optional, Claude Code one-click install)
// -> Vorschau (the recommended Grundpaket + Module with the diff count) -> Anwenden (one apply job, a
// restore point per settings.restorePoints) -> Fertig (powerUp). Completion is stored in settings.setup.
// It only composes what already exists: the scan profile, games-detect, presets.js (composePreset /
// presetPlan / applyPreset), settings-look.js, settings-ai.js and the apply job. Backend: core/Setup.ps1.
import { icon, wordmark } from '../icons.js';
import { h, clear, button, badge, riskBadge, needsBadge, openLayer, segmented, confirmDialog, spinner, plural, toast, append, fmtNumber, radioKeys } from '../ui.js';
import { request } from '../api.js';
import { countUp, powerUp, animating, staggerIn } from '../motion.js';
import { describeProfile } from './overview.js';
import { presetKit, parsePresetKey, composePreset, presetPlan, changeCount, applyPreset } from './presets.js';
import { lookSection } from './settings-look.js';
import { RP_MODES, rpMode } from './settings.js';
import { claudeCodeSetup } from './settings-ai.js';
import { loadAiStatus, providerStatus, statusText, statusTone, PRIVACY_TEXT } from '../ai.js';

const ALL_STEPS = [
  { id: 'pc', label: 'Dein PC', icon: 'cpu' },
  { id: 'mode', label: 'Bedienung', icon: 'sliders' },
  { id: 'goal', label: 'Dein Ziel', icon: 'target' },
  { id: 'look', label: 'Aussehen', icon: 'palette' },
  { id: 'ai', label: 'KI', icon: 'sparkles' },
  { id: 'preview', label: 'Vorschau', icon: 'stack' },
  { id: 'done', label: 'Fertig', icon: 'checkCircle' }
];
const fmt = (n) => fmtNumber(n);
const RP_TEXT = {
  first: 'Vor der allerersten Änderung legt VELOX einmalig einen Windows-Wiederherstellungspunkt an. Danach sichert VELOX jeden Wert im eigenen Journal.',
  presets: 'VELOX legt vor dem Anwenden einen Windows-Wiederherstellungspunkt an – bei großen Paketen höchstens einen pro Tag.',
  off: 'Es wird kein Windows-Wiederherstellungspunkt angelegt. Zurücknehmen geht trotzdem: jeder Wert steht im Journal unter „Sicherungen“.'
};

/** True while the wizard is on screen. */
export const setupOpen = () => !!document.querySelector('.layer-setup:not(.closing)');

/** Games the detection found, whatever shape the cache has. */
const gameList = (ctx) => { const g = ctx.cache.games; return Array.isArray(g) ? g : (g && g.games) || []; };
const hasFivem = (ctx) => gameList(ctx).some(g => g.source === 'fivem' || /fivem/i.test(g.name || ''));

/** Opens the wizard. opts.reopen: started from Einstellungen (says so, never blocks anything). Resolves when it closes. */
export function openSetup(ctx, opts = {}) {
  if (setupOpen()) return Promise.resolve(false);
  const kit = presetKit(ctx);
  const S = { step: 0, goals: [], goal: '', addons: new Set(), ai: (ctx.settings.ai && ctx.settings.ai.provider) || 'later', applied: null, busy: false, mode: ctx.uiMode(), goalTouched: false, addonTouched: false, score: null, done: false };
  const steps = () => (S.mode === 'profi' ? ALL_STEPS : ALL_STEPS.filter(x => x.id !== 'look' && x.id !== 'ai'));   // Einfach skips Aussehen and KI
  const offs = [];
  const on = (evt, fn) => { offs.push(ctx.on(evt, fn)); };
  let entry = null; let renderTimer = 0;

  const body = h('div', { class: 'wz-body', 'data-testid': 'setup-body' });
  const stepper = h('ol', { class: 'wz-steps', 'aria-label': 'Fortschritt', 'data-testid': 'setup-steps' });
  const skipBtn = button({ label: 'Überspringen', variant: 'ghost', size: 'sm', attrs: { 'data-testid': 'setup-skip' }, onClick: skip });
  const backBtn = button({ label: 'Zurück', icon: 'chevronLeft', variant: 'ghost', attrs: { 'data-testid': 'setup-back' }, onClick: () => go(S.step - 1) });
  const nextBtn = button({ label: 'Weiter', iconRight: 'arrowRight', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'setup-next' }, onClick: () => next() });
  const foot = h('footer', { class: 'wz-foot' }, backBtn, h('span', { class: 'wz-foot-gap' }), nextBtn);
  const titleEl = h('div', { class: 'wz-top-title' });
  const panel = h('div', { class: 'setup', tabindex: '-1', 'data-testid': 'setup', 'data-step': steps()[0].id },
    h('header', { class: 'wz-top' },
      wordmark(20, 'wz-logo'),
      titleEl,
      skipBtn),
    stepper,
    h('main', { class: 'wz-main' }, body),
    foot);

  // ------------------------------------------------------------------ data
  async function loadGoals() {
    try {
      const r = await request('GET', '/api/setup/info', undefined, { quietNetwork: true, timeout: 6000 });
      S.goals = r.goals || [];
    } catch { S.goals = []; }
    if (!S.goals.length) S.goals = [
      { id: 'gaming', name: 'Gaming', tagline: 'Mehr FPS, ruhige Frametimes', desc: '', icon: 'gamepad', preset: 'gaming', fivemAddon: true },
      { id: 'esport', name: 'Esport', tagline: 'Jede Millisekunde zählt', desc: '', icon: 'bolt', preset: 'competitive', fivemAddon: false },
      { id: 'laptop', name: 'Laptop', tagline: 'Flüssig und lange Akkulaufzeit', desc: '', icon: 'battery', preset: 'laptop', fivemAddon: false },
      { id: 'streamer', name: 'Streamer', tagline: 'Aufnahme und Overlays bleiben an', desc: '', icon: 'video', preset: 'gaming+streaming', fivemAddon: false },
      { id: 'safe', name: 'Sicher', tagline: 'Ohne Risiko, ohne Nachdenken', desc: '', icon: 'shieldCheck', preset: 'safe', fivemAddon: false }];
    if (!S.goal) S.goal = suggestGoal();
    applyGoalDefaults();
    schedule();
  }
  async function detectGames() {
    if (ctx.cache.games) return;
    const job = await ctx.runJob('games-detect', {}, { overlay: false, quiet: true, quietBusy: true, background: true });
    if (job && job.status === 'done') ctx.cache.games = (job.result && job.result.games) || [];
    else ctx.cache.games = (ctx.settings.games || []).slice();
    if (!S.goalTouched) { S.goal = suggestGoal(); applyGoalDefaults(); }
    schedule();
  }
  const profile = () => ctx.state.profile || null;
  const isLaptop = () => (profile() || {}).formFactor === 'laptop';
  function suggestGoal() {
    if (isLaptop()) return 'laptop';
    if (gameList(ctx).length) return 'gaming';
    return 'safe';
  }
  const goalOf = (id) => S.goals.find(g => g.id === id) || null;
  /** Preset parts of the goal (+ FiveM when it was found and the goal allows it). */
  function applyGoalDefaults() {
    const g = goalOf(S.goal);
    if (!g || S.addonTouched) return;
    const k = parsePresetKey(ctx, g.preset);
    S.addons = new Set((k && k.addons) || []);
    if (g.fivemAddon && hasFivem(ctx) && kit.addons.some(a => a.id === 'fivem') && !isLaptop()) S.addons.add('fivem');
  }
  function baseId() { const g = goalOf(S.goal); const k = g && parsePresetKey(ctx, g.preset); return (k && k.base) || (kit.bases[0] || {}).id; }
  function presetKey() { return [baseId()].concat(kit.addons.filter(a => S.addons.has(a.id)).map(a => a.id)).join('+'); }
  const comp = () => composePreset(ctx, presetKey());

  // ------------------------------------------------------------------ chrome
  function paintStepper() {
    clear(stepper);
    steps().forEach((s, i) => {
      const st = i < S.step ? 'done' : i === S.step ? 'now' : 'todo';
      const li = h('li', { class: 'wz-step is-' + st, 'aria-current': st === 'now' ? 'step' : null, 'data-step': s.id },
        h('span', { class: 'wz-step-dot' }, st === 'done' ? icon('check', 13) : h('span', { class: 'mono', text: String(i + 1) })),
        h('span', { class: 'wz-step-label', text: s.label }));
      stepper.appendChild(li);
    });
    stepper.style.setProperty('--p', String(S.step / (steps().length - 1)));
    panel.dataset.step = steps()[S.step].id;
  }
  function paintFoot() {
    const last = S.step === steps().length - 1;
    const id = steps()[S.step].id;
    backBtn.hidden = S.step === 0 || last;
    skipBtn.hidden = last;
    nextBtn.hidden = false;
    const lbl = nextBtn.querySelector('.btn-label');
    nextBtn.disabled = S.busy;
    nextBtn.setAttribute('data-step', id);
    if (id === 'preview') {
      const n = changeCount(presetPlan(ctx, comp()));
      lbl.textContent = n ? 'Anwenden (' + fmt(n) + ')' : 'Fertigstellen';
    } else if (last) lbl.textContent = 'Zur Übersicht';
    else lbl.textContent = 'Weiter';
  }
  function schedule() { if (renderTimer) return; renderTimer = requestAnimationFrame(() => { renderTimer = 0; if (entry && panel.isConnected) paint(false); }); }

  function go(i) {
    if (S.busy) return;
    S.step = Math.max(0, Math.min(steps().length - 1, i));
    paint(true);
    panel.querySelector('.wz-main').scrollTop = 0;
  }
  async function next() {
    const id = steps()[S.step].id;
    if (id === 'preview') { await applyAll(); return; }
    if (id === 'done') { finish(); return; }
    if (id === 'mode') await ctx.saveSettings({ uiMode: S.mode, uiHintSeen: true }, { silent: true });
    if (id === 'ai' && S.ai) { await ctx.saveSettings({ ai: { provider: S.ai === 'later' ? '' : S.ai } }, { silent: true }); }
    go(S.step + 1);
  }
  async function skip() {
    const ok = await confirmDialog({
      title: 'Einrichtung überspringen?', icon: 'arrowRight',
      text: opts.reopen ? 'Die Einrichtung wird beendet. Es wird nichts verändert.' : 'VELOX ändert dann nichts von selbst. Du kannst die Einrichtung jederzeit unter „Einstellungen“ starten.', confirmLabel: 'Überspringen'
    });
    if (!ok) return;
    if (!opts.reopen) await ctx.saveSettings({ setup: { done: true, skipped: true } }, { silent: true });
    close();
  }
  function close() { for (const o of offs) o(); if (renderTimer) cancelAnimationFrame(renderTimer); if (entry) entry.close(true); }
  async function finish() {
    if (!opts.reopen || (ctx.settings.setup && !ctx.settings.setup.done)) await ctx.saveSettings({ setup: { done: true, skipped: false, goal: S.goal } }, { silent: true });
    close();
    ctx.navigate('overview');
  }

  // ------------------------------------------------------------------ steps
  function intro(title, text) {
    return h('div', { class: 'wz-intro' }, h('h1', { class: 'wz-h1', text: title }), text ? h('p', { class: 'wz-lead', text }) : null);
  }

  function stepPc() {
    const cards = describeProfile(profile());
    const games = gameList(ctx);
    const loadingGames = !ctx.cache.games;
    const grid = h('div', { class: 'wz-specs', 'data-testid': 'setup-specs' });
    if (!cards) {
      for (const [ic, label] of [['cpu', 'Prozessor'], ['gpu', 'Grafikkarte'], ['ram', 'Arbeitsspeicher'], ['drive', 'Systemlaufwerk'], ['windows', 'Windows'], ['monitor', 'Bildschirm']]) {
        grid.appendChild(h('div', { class: 'wz-spec is-loading' }, h('span', { class: 'wz-spec-ic' }, icon(ic, 18)), h('span', { class: 'wz-spec-t' }, h('span', { class: 'wz-spec-l', text: label }), h('span', { class: 'skel', style: { width: '70%', height: '14px' } }))));
      }
    } else {
      for (const c of cards) grid.appendChild(h('div', { class: 'wz-spec', 'data-spec': c.key }, h('span', { class: 'wz-spec-ic' }, icon(c.icon, 18)), h('span', { class: 'wz-spec-t' }, h('span', { class: 'wz-spec-l', text: c.label }), h('span', { class: 'wz-spec-v', text: c.value }), h('span', { class: ['wz-spec-s', c.warn && 'is-warn'], text: c.sub.trim() }))));
    }
    const names = games.slice(0, 10);
    const gbox = h('div', { class: 'wz-games', 'data-testid': 'setup-games' },
      h('div', { class: 'wz-games-head' }, icon('gamepad', 16), h('strong', { text: 'Deine Spiele' }),
        loadingGames ? h('span', { class: 'wz-games-n' }, spinner(12), h('span', { text: 'Suche läuft …' })) : h('span', { class: 'wz-games-n mono', 'data-testid': 'setup-game-count', text: games.length ? plural(games.length, 'Spiel', 'Spiele') + ' gefunden' : 'keine gefunden' })),
      !loadingGames && games.length ? h('div', { class: 'wz-chips' }, names.map(g => h('span', { class: ['wz-chip', (g.source === 'fivem' || /fivem/i.test(g.name || '')) && 'is-hot'], text: g.name })), games.length > names.length ? h('span', { class: 'wz-chip is-more', text: '+' + (games.length - names.length) }) : null) : null,
      !loadingGames && !games.length ? h('p', { class: 'fine', text: 'Das ist nicht schlimm – du kannst Spiele später unter „Spiele“ hinzufügen.' }) : null);
    const form = (profile() || {}).formFactor;
    return h('div', { class: 'wz-step-view' },
      intro('Das hat VELOX auf deinem PC gefunden', 'Alles wurde nur gelesen – nichts wurde verändert. Stimmt das ungefähr? Dann geht es weiter.'),
      grid, gbox,
      form ? h('p', { class: 'fine wz-form', text: form === 'laptop' ? 'Erkannt: Laptop – VELOX schlägt dir deshalb das Akku-Paket vor.' : 'Erkannt: Desktop-PC.' }) : null);
  }

  function stepMode() {
    const wrap = h('div', { class: 'wz-modes', role: 'radiogroup', 'aria-label': 'Wie möchtest du VELOX bedienen?', 'data-testid': 'setup-modes' });
    const card = (id, ic, name, tag, items) => {
      const on = S.mode === id;
      const b = h('button', { class: ['wz-mode', 'ripple-host', on && 'is-on'], type: 'button', role: 'radio', 'aria-checked': String(on), tabindex: on ? '0' : '-1', 'data-mode': id },
        h('span', { class: 'wz-mode-top' }, h('span', { class: 'wz-mode-ic' }, icon(ic, 22)), h('span', { class: 'wz-mode-end' }, id === 'einfach' ? badge('Empfohlen', 'accent', 'star') : null, h('span', { class: 'wz-goal-radio', 'aria-hidden': 'true' }))),
        h('span', { class: 'wz-mode-name', text: name }),
        h('span', { class: 'wz-mode-tag', text: tag }),
        h('ul', { class: 'wz-mode-list' }, items.map(t => h('li', {}, icon('check', 14), h('span', { text: t })))));
      b.addEventListener('click', () => { S.mode = id; paint(false); });
      return b;
    };
    append(wrap,
      card('einfach', 'sparkles', 'Einfach', 'VELOX kümmert sich. Du klickst einmal, schaust dir an, was passiert, und bestätigst.', ['Ein Klick: „PC optimieren“', 'Sechs Seiten und klare Worte', 'Nur sichere Anpassungen – immer rückgängig']),
      card('profi', 'sliders', 'Profi', 'Du entscheidest jede Anpassung selbst und siehst, was dahintersteckt.', ['Alle Seiten und jeder Einzelschalter', 'Technische Namen, Einzelwerte, KI-Spiel-Tuner', 'Riskantes nur mit Warnung']));
    radioKeys(wrap, (b) => b.click());
    return h('div', { class: 'wz-step-view' },
      intro('Wie möchtest du VELOX bedienen?', 'Du kannst jederzeit oben rechts wechseln – nichts geht dabei verloren.'),
      wrap);
  }

  function stepGoal() {
    const wrap = h('div', { class: 'wz-goals', role: 'radiogroup', 'aria-label': 'Wofür nutzt du deinen PC?', 'data-testid': 'setup-goals' });
    const tip = suggestGoal();
    for (const g of S.goals) {
      const on = g.id === S.goal;
      const k = parsePresetKey(ctx, g.preset);
      const c = k ? composePreset(ctx, g.preset) : null;
      const n = c ? changeCount(presetPlan(ctx, c)) : 0;
      const card = h('button', { class: ['wz-goal', 'ripple-host', on && 'is-on'], type: 'button', role: 'radio', 'aria-checked': String(on), 'data-goal': g.id, tabindex: on ? '0' : '-1' },
        h('span', { class: 'wz-goal-top' }, h('span', { class: 'wz-goal-ic' }, icon(g.icon || 'stack', 22)), g.id === tip ? h('span', { class: 'badge badge-accent' }, icon('star', 11), h('span', { text: 'Tipp für dich' })) : h('span', { class: 'wz-goal-radio', 'aria-hidden': 'true' })),
        h('span', { class: 'wz-goal-name', text: g.name }),
        h('span', { class: 'wz-goal-tag', text: g.tagline }),
        h('span', { class: 'wz-goal-desc', text: g.desc || '' }),
        h('span', { class: 'wz-goal-n' }, h('strong', { class: 'mono', text: fmt(n) }), h('span', { text: n === 1 ? ' Änderung bei dir' : ' Änderungen bei dir' })));
      card.addEventListener('click', () => { S.goal = g.id; S.goalTouched = true; S.addonTouched = false; applyGoalDefaults(); paint(false); });
      wrap.appendChild(card);
    }
    radioKeys(wrap, (b) => b.click());
    const g = goalOf(S.goal);
    return h('div', { class: 'wz-step-view' },
      intro('Wofür nutzt du deinen PC am meisten?', 'Daraus baut VELOX dein Paket. Du siehst es im vorletzten Schritt, bevor irgendetwas passiert – und kannst es dort noch ändern.'),
      wrap,
      g && g.fivemAddon && hasFivem(ctx) && !isLaptop() ? h('p', { class: 'wz-note' }, icon('car', 15), h('span', { text: 'FiveM wurde gefunden – das Modul „FiveM / GTA V“ kommt automatisch dazu.' })) : null);
  }

  let lookRef = null;
  function stepLook() {
    lookRef = lookSection(ctx);
    return h('div', { class: 'wz-step-view' },
      intro('Wie soll VELOX aussehen?', 'Die Farbe siehst du sofort. „Normal“ oder „Reduziert“ sind ruhiger – das kannst du später unter „Einstellungen“ jederzeit ändern.'),
      h('div', { class: 'wz-look', 'data-testid': 'setup-look' }, lookRef.el));
  }

  function stepAi() {
    const wrap = h('div', { class: 'wz-ai', 'data-testid': 'setup-ai' });
    const cc = providerStatus(ctx, 'claude-code');
    const choice = (id, ic, title, text, extra, st) => {
      const on = S.ai === id;
      return h('div', { class: ['wz-ai-card', on && 'is-on'], 'data-provider': id },
        h('button', { class: 'wz-ai-pick ripple-host', type: 'button', role: 'radio', 'aria-checked': String(on), 'data-ai': id, onClick: () => { S.ai = id; paint(false); } },
          h('span', { class: 'wz-ai-ic' }, icon(ic, 20)),
          h('span', { class: 'wz-ai-t' }, h('span', { class: 'wz-ai-name' }, h('span', { text: title }), id === 'claude-code' ? badge('Empfohlen', 'accent', 'star') : null, st ? badge(statusText(st), statusTone(st) === 'ok' ? 'ok' : 'neutral') : null), h('span', { class: 'wz-ai-text', text: text })),
          h('span', { class: 'wz-radio', 'aria-hidden': 'true' })),
        extra);
    };
    const setup = on => (on && cc.state !== 'ready') ? claudeCodeSetup(ctx, { compact: false }) : null;
    wrap.setAttribute('role', 'radiogroup');
    wrap.setAttribute('aria-label', 'KI wählen');
    append(wrap,
      choice('claude-code', 'sparkles', 'Claude Code', 'Mit deinem Claude-Abo (Pro oder Max) – ohne API-Key. Die KI recherchiert online, stellt Spiele ein und beantwortet Fragen.', setup(S.ai === 'claude-code'), cc),
      choice('offline', 'brain', 'Nur offline', 'Die Smart-Analyse von VELOX läuft komplett auf deinem PC. Keine KI, keine Daten nach außen.', null, null),
      choice('later', 'clock', 'Später entscheiden', 'Eigener Groq- oder Claude-API-Key geht jederzeit unter „Einstellungen → KI“.', null, null));
    const sel = h('div', { class: 'wz-ai-wrap' }, wrap, h('p', { class: 'fine wz-privacy' }, icon('shieldCheck', 14), h('span', { text: PRIVACY_TEXT })));
    return h('div', { class: 'wz-step-view' }, intro('Möchtest du eine KI dazunehmen?', 'Das ist freiwillig. VELOX funktioniert vollständig ohne.'), sel);
  }

  function stepPreview() {
    const c = comp();
    const plan = c ? presetPlan(ctx, c) : null;
    const n = plan ? changeCount(plan) : 0;
    const base = kit.bases.find(b => b.id === baseId()) || {};
    const rpm = rpMode(ctx.settings);
    // the number rolls from what it showed before (0 the first time), so toggling a module shows the real difference
    const from = typeof S.lastN === 'number' ? S.lastN : 0;
    S.lastN = n;
    const big = h('div', { class: 'wz-big' }, h('strong', { class: 'wz-big-n mono', 'data-testid': 'setup-count', text: String(from) }), h('span', { class: 'wz-big-l', text: n === 1 ? 'Änderung bei dir' : 'Änderungen bei dir' }));
    requestAnimationFrame(() => { const el = big.querySelector('.wz-big-n'); if (el) { countUp(el, n, { from }); if (!animating()) el.textContent = String(n); } });
    const addons = h('div', { class: 'wz-addons', 'data-testid': 'setup-addons' });
    for (const a of kit.addons) {
      const on = S.addons.has(a.id);
      const b = h('button', { class: ['wz-addon', on && 'is-on'], type: 'button', role: 'switch', 'aria-checked': String(on), 'data-addon': a.id },
        h('span', { class: 'wz-addon-ic' }, icon(a.icon || 'plus', 16)),
        h('span', { class: 'wz-addon-t' }, h('span', { class: 'wz-addon-name', text: a.name }), h('span', { class: 'wz-addon-tag', text: a.tagline || '' })),
        h('span', { class: 'pk-switch', 'aria-hidden': 'true' }, h('span', { class: 'pk-switch-knob' })));
      b.addEventListener('click', () => { if (S.addons.has(a.id)) S.addons.delete(a.id); else S.addons.add(a.id); S.addonTouched = true; paint(false); });
      addons.appendChild(b);
    }
    const will = plan ? plan.will : [];
    const sum = (v, l, tone) => h('li', { class: ['wz-sum-row', tone && 'is-' + tone] }, h('strong', { class: 'mono', text: fmt(v) }), h('span', { text: l }));
    const list = h('details', { class: 'wz-list', 'data-testid': 'setup-list' },
      h('summary', {}, icon('chevronRight', 14), h('span', { text: 'Alle Änderungen ansehen' }), h('span', { class: 'pv-count', text: String(will.length + (plan ? plan.actions.length : 0) + (plan ? plan.revert.length : 0)) })),
      h('ul', { class: 'pv-list wz-pv' },
        will.map(t => h('li', { class: 'pv-item', 'data-id': t.id }, h('div', { class: 'pv-text' }, h('div', { class: 'pv-name', text: t.name }), h('div', { class: 'pv-desc', text: t.desc || '' })), h('div', { class: 'pv-badges' }, riskBadge(t.risk), needsBadge(t.needs)))),
        plan ? plan.revert.map(r => h('li', { class: 'pv-item', 'data-id': r.t.id }, h('div', { class: 'pv-text' }, h('div', { class: 'pv-name', text: r.t.name }), h('div', { class: 'pv-desc', text: r.why || 'Passt nicht zum Streamer-Modus' })), h('div', { class: 'pv-badges' }, badge('Wird zurückgesetzt', 'neutral', 'undo')))) : null,
        plan ? plan.actions.map(t => h('li', { class: 'pv-item', 'data-id': t.id }, h('div', { class: 'pv-text' }, h('div', { class: 'pv-name', text: t.name }), h('div', { class: 'pv-desc', text: t.desc || '' })), h('div', { class: 'pv-badges' }, badge('Einmalig', 'neutral', 'play')))) : null));
    const rp = segmented({ label: 'Wiederherstellungspunkt', value: rpm, cls: 'wz-rp', options: RP_MODES.map(m => ({ value: m.id, label: m.id === 'first' ? 'Einmal' : m.id === 'presets' ? 'Pakete' : 'Aus', title: m.label + ' – ' + m.desc })), onChange: async (v) => { await ctx.saveSettings({ restorePoints: v }, { silent: true }); paint(false); } });
    rp.dataset.testid = 'setup-rp';
    const left = h('div', { class: 'wz-prev-main' },
      h('div', { class: 'wz-pkg' },
        h('span', { class: 'wz-pkg-ic' }, icon(base.icon || 'stack', 22)),
        h('div', { class: 'wz-pkg-t' }, h('div', { class: 'eyebrow', text: 'Dein Grundpaket' }), h('h2', { class: 'wz-pkg-name', 'data-testid': 'setup-pkg', text: c ? c.name : '–' }), h('p', { class: 'fine', text: base.tagline || '' }))),
      h('div', { class: 'field-label', text: 'Module dazu' }), addons,
      list);
    const right = h('aside', { class: 'wz-prev-side' },
      big,
      plan ? h('ul', { class: 'wz-sum', 'data-testid': 'setup-sum' },
        plan.will.length ? sum(plan.will.length, plan.will.length === 1 ? 'wird eingeschaltet' : 'werden eingeschaltet') : null,
        plan.revert.length ? sum(plan.revert.length, 'werden zurückgesetzt', 'rev') : null,
        plan.actions.length ? sum(plan.actions.length, plan.actions.length === 1 ? 'einmalige Aufräum-Aktion' : 'einmalige Aufräum-Aktionen') : null,
        plan.done.length ? sum(plan.done.length, 'schon aktiv', 'muted') : null,
        plan.na.length ? sum(plan.na.length, 'passen nicht zu deinem PC', 'muted') : null) : null,
      plan && plan.x3d.length ? h('div', { class: 'note note-info' }, icon('cpu', 15), h('span', { text: 'Deine Ryzen-X3D-CPU braucht „Ausbalanciert“: ' + plan.x3d.map(t => t.name).join(', ') + ' lässt VELOX weg.' })) : null,
      h('div', { class: 'wz-safe' },
        h('div', { class: 'wz-safe-head' }, icon('shieldCheck', 16), h('strong', { text: 'So bleibt es sicher' })),
        h('ul', { class: 'wz-safe-list' },
          h('li', { text: 'Riskante Tweaks sind nie dabei.' }),
          h('li', { text: 'Jeder Wert wird vorher gesichert – „Rückgängig“ geht jederzeit.' })),
        h('div', { class: 'field-label', text: 'Windows-Wiederherstellungspunkt' }), rp, h('p', { class: 'fine', 'data-testid': 'setup-rp-text', text: RP_TEXT[rpm] || RP_TEXT.first })));
    return h('div', { class: 'wz-step-view' },
      intro('Das ändert VELOX bei dir', 'Noch ist nichts passiert. Mit „Anwenden“ wird alles in einem Schritt gesichert und eingestellt.'),
      h('div', { class: 'wz-prev' }, left, right));
  }

  function stepDone() {
    const a = S.applied || {};
    const goal = goalOf(S.goal);
    const num = h('strong', { class: 'wz-done-n mono', 'data-testid': 'setup-done-count', text: '0' });
    requestAnimationFrame(() => { countUp(num, a.count || 0, { from: 0 }); if (!animating()) num.textContent = String(a.count || 0); });
    const rows = [
      [a.count ? 'bolt' : 'check', a.count ? plural(a.count, 'Tweak', 'Tweaks') + ' angewendet' : (a.skipped ? 'Nichts verändert – du hast die Einrichtung ohne Änderungen beendet' : 'Alles war schon eingestellt'), 'done-apply'],
      ['target', 'Ziel: ' + (goal ? goal.name : '–') + (S.addons.size ? ' + ' + kit.addons.filter(x => S.addons.has(x.id)).map(x => x.name).join(', ') : ''), 'done-goal'],
      S.mode === 'profi' ? ['sparkles', S.ai === 'claude-code' ? 'KI: Claude Code' : S.ai === 'offline' ? 'KI: nur offline' : 'KI: später entscheiden', 'done-ai'] : ['sliders', 'Bedienung: Einfach – oben rechts wechselst du zu Profi', 'done-mode']
    ];
    const score = h('div', { class: 'wz-score', 'data-testid': 'setup-score', hidden: S.score === null }, icon('gauge', 18), h('span', { class: 'wz-score-l', text: 'Dein PC-Score' }), h('strong', { class: 'wz-score-n mono', text: S.score === null ? '–' : String(S.score) }), h('span', { class: 'wz-score-o', text: 'von 100' }));
    return h('div', { class: 'wz-step-view wz-done' },
      h('div', { class: 'wz-done-hero' }, h('div', { class: 'wz-done-ring' }, icon('checkCircle', 34)), h('h1', { class: 'wz-h1', text: 'Dein PC ist eingerichtet' }),
        a.count ? h('div', { class: 'wz-done-big' }, num, h('span', { text: a.count === 1 ? 'Änderung angewendet' : 'Änderungen angewendet' })) : null),
      h('ul', { class: 'wz-done-list' }, rows.map(([ic, t, id]) => h('li', { class: 'wz-done-row', 'data-testid': id }, icon(ic, 16), h('span', { text: t })))),
      score,
      a.needsReboot ? h('div', { class: 'note note-info' }, icon('restart', 15), h('span', { text: 'Ein Neustart wird empfohlen, damit alles wirkt – das geht auch später.' })) : null,
      h('div', { class: 'wz-next' },
        h('h2', { class: 'wz-h2', text: 'Und jetzt?' }),
        h('div', { class: 'wz-next-grid' },
          nextCard('hz', 'PC-Doktor', 'Prüft Laufwerke, Treiber und Sicherheit – und macht deinen Score genauer.', 'doctor'),
          S.mode === 'profi' ? nextCard('gamepad', 'KI-Spiel-Tuner', 'Stellt deine Spiele ein und misst, ob es wirklich etwas bringt.', 'tuner') : nextCard('gamepad', 'Spiele-Boost', 'Spiel wählen, boosten, fertig – jederzeit rückgängig.', 'games'),
          nextCard('timeline', 'Verlauf', 'Alles, was VELOX geändert hat – mit Rückgängig.', 'timeline'))));
  }
  function nextCard(ic, title, text, page) {
    const b = h('button', { class: 'wz-next-card ripple-host', type: 'button', 'data-testid': 'setup-go-' + page }, h('span', { class: 'wz-next-ic' }, icon(ic, 18)), h('span', { class: 'wz-next-t' }, h('strong', { text: title }), h('span', { text: text })), icon('arrowRight', 15));
    b.addEventListener('click', async () => {
      if (!opts.reopen || (ctx.settings.setup && !ctx.settings.setup.done)) await ctx.saveSettings({ setup: { done: true, skipped: false, goal: S.goal } }, { silent: true });
      close(); ctx.navigate(page);
    });
    return b;
  }

  // ------------------------------------------------------------------ apply
  async function applyAll() {
    if (S.busy) return;
    const c = comp();
    const plan = c ? presetPlan(ctx, c) : null;
    const n = plan ? changeCount(plan) : 0;
    S.busy = true; nextBtn.disabled = true; backBtn.disabled = true;
    try {
      await ctx.saveSettings({ setup: { goal: S.goal } }, { silent: true });
      let ok = true; let count = 0; let needsReboot = false;
      if (n && c) {
        const before = Object.assign({}, ctx.state.needs || {});
        ok = await applyPreset(ctx, c, undefined, { label: 'Einrichtung: ' + c.name });
        count = ok ? plan.will.length + plan.revert.length : 0;
        needsReboot = !!(ctx.state.needs && ctx.state.needs.reboot && !before.reboot);
        if (!ok) { toast({ type: 'warn', title: 'Nicht alles ist angekommen', text: 'Schau nach, was passiert ist – du kannst es in der Einrichtung noch einmal versuchen.' }); S.busy = false; nextBtn.disabled = false; backBtn.disabled = false; return; }
      }
      S.applied = { count, skipped: !n, needsReboot };
      await ctx.saveSettings({ setup: { done: true, skipped: false, goal: S.goal } }, { silent: true });
      try { const r = await request('GET', '/api/score', undefined, { quietNetwork: true, timeout: 6000 }); S.score = r && r.last && r.last.score !== null && r.last.score !== undefined ? r.last.score : null; } catch { S.score = null; }
      S.done = true;
      S.busy = false;
      go(steps().length - 1);
      // the finale: the real count rolls up in the middle of the screen (the wizard covers the whole window)
      const at = { x: Math.round(innerWidth / 2), y: Math.round(Math.min(innerHeight * 0.42, 340)) };
      setTimeout(() => powerUp(count ? Object.assign({ value: count, from: 0, prefix: '+', label: count === 1 ? 'Änderung angewendet' : 'Änderungen angewendet' }, at) : Object.assign({ label: 'Dein PC ist eingerichtet' }, at)), 420);
    } finally { S.busy = false; nextBtn.disabled = false; backBtn.disabled = false; }
  }

  // ------------------------------------------------------------------ render
  function view() {
    switch (steps()[S.step].id) {
      case 'pc': return stepPc();
      case 'mode': return stepMode();
      case 'goal': return stepGoal();
      case 'look': return stepLook();
      case 'ai': return stepAi();
      case 'preview': return stepPreview();
      default: return stepDone();
    }
  }
  function paint(entering) {
    const keepScroll = !entering ? panel.querySelector('.wz-main').scrollTop : 0;
    paintStepper(); paintFoot();
    titleEl.textContent = (opts.reopen ? 'Einrichtung erneut' : 'Einrichtung') + ' · Schritt ' + (S.step + 1) + ' von ' + steps().length;
    clear(body);
    body.dataset.step = steps()[S.step].id;
    const v = view();
    body.appendChild(v);
    if (entering && animating()) { v.classList.add('wz-enter'); staggerIn(v, ':scope > *'); }
    if (!entering) panel.querySelector('.wz-main').scrollTop = keepScroll;
    if (entering) {
      const h1 = body.querySelector('.wz-h1');
      if (h1) { h1.setAttribute('tabindex', '-1'); h1.focus({ preventScroll: true }); }
    }
  }

  entry = openLayer({ kind: 'setup', panel, dismissible: false, label: 'Einrichtungs-Assistent' });
  panel.classList.add('wz-in');
  paint(true);
  // live data: the scan may still run, games are searched, KI status changes
  on('state', schedule);
  on('settings', () => { if (steps()[S.step].id === 'preview' || steps()[S.step].id === 'ai') schedule(); });
  on('ai-status', () => { if (steps()[S.step].id === 'ai') schedule(); });
  on('statuses', () => { if (steps()[S.step].id === 'preview' || steps()[S.step].id === 'goal') schedule(); });
  loadGoals();
  detectGames();
  loadAiStatus(ctx, { background: true }).catch(() => {});
  panel.addEventListener('keydown', (e) => { if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); } });
  return entry.done;
}
