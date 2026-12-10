// "Dein Plan" (VELOX 4.1) - the ONE introduction. A card on Start, built by the backend (core/Roadmap.ps1, GET/POST /api/roadmap) from the
// real findings of this PC: which step first, why, and one button that goes there. It is never modal and never in the way: the app is
// usable the moment it is on screen; "Später" folds it into a small bar, "Nicht mehr zeigen" ends it, Esc folds it, the "?" in the top
// bar brings it back. A step ticks itself when the user fixes the thing anywhere else (the backend re-reads the findings on every refresh).
// The texts come from rules; with a KI provider set up the job roadmap-words may re-phrase them (the card then says who did) - without one
// nothing here claims KI. This file only draws and sends the user's clicks; it decides nothing about the steps.
import { api } from './api.js';
import { icon } from './icons.js';
import { h, clear, button } from './ui.js';
import { defaultProvider, loadAiStatus } from './ai.js';
import { loadGames } from './gamekit.js';

/** Installs ctx.roadmap: the state of the plan, refreshed after jobs, hints and when the window comes back. */
export function installRoadmap(ctx) {
  let data = null;
  let inflight = null;
  let again = false;
  let timer = 0;
  let wording = false;
  let wordTried = '';
  let ensuring = null;
  const help = () => document.getElementById('help-trigger');

  const rm = {
    get data() { return data; },
    get state() { return (data && data.state) || null; },
    /** The card is on Start (open or folded) or shows its closing words. */
    get shown() { return !!(data && data.state && data.state.offered); },
    /** Re-reads GET /api/roadmap (overlapping calls share one request). */
    refresh() {
      // a call during a running request asks for one more right after it (the answer in flight may be older than what the caller knows)
      if (inflight) { again = true; return inflight; }
      inflight = api.roadmap().then((d) => { if (d && d.state) { data = d; ctx.emit('roadmap', data); paintHelp(); maybeWord(); } return data; }).catch(() => data).finally(() => { inflight = null; if (again) { again = false; rm.refresh(); } });
      return inflight;
    },
    refreshSoon(ms = 350) { clearTimeout(timer); timer = setTimeout(() => rm.refresh(), ms); },
    /** One click of the user (later, open, hide, close, skip-step, unskip-step, dismiss-new, restart). Answers with the new state. */
    async act(action, id) {
      try {
        const r = await api.roadmapSet(action, id);
        if (r && r.state) { data = r; ctx.emit('roadmap', data); paintHelp(); }
      } catch { /* the next refresh shows what is true */ }
      if (ctx.hints) ctx.hints.refreshSoon(100);   // what a step covers moves between this card and "Hier zuerst"
      return data;
    },
    /** Builds this version's plan once there are scan results: the games are known first (their names are part of a step). */
    ensure() {
      if (ensuring) return ensuring;
      ensuring = (async () => {
        if (!data) await rm.refresh();
        if (!data || data.state.status !== 'pending') return data;
        if (!ctx.state.profile || !ctx.state.lastScan) return data;
        try { await loadGames(ctx); } catch { /* no games found is a finding too */ }
        // the first step is "Fremd-Tweaks zurücksetzen": whether there are any is only known after a read-only scan (never changes anything)
        const known = typeof ctx.state.foreignCount === 'number' || (ctx.state.profile && typeof ctx.state.profile.foreignCount === 'number');
        if (!known) { try { await ctx.runJob('detweak-scan', {}, { overlay: false, quiet: true, background: true, quietBusy: true }); } catch { /* the step is simply left out */ } }
        return rm.act('build');
      })().finally(() => { ensuring = null; });
      return ensuring;
    },
    /** The "?" in the top bar: open the plan on Start; when there is none (closed, hidden, done) start it again from today's findings. */
    async show() {
      await rm.refresh();
      const st = data && data.state ? data.state.status : '';
      ctx.navigate('overview');
      if (st === 'later') await rm.act('open');
      else if (st !== 'open') await rm.act('restart');
      setTimeout(() => { const t = document.querySelector('[data-testid="plan"] .plan-title'); if (t) { t.focus({ preventScroll: false }); } }, 80);
    }
  };

  /** The "?" shows that a plan waits (only while it is folded) and how far it is. */
  function paintHelp() {
    const b = help();
    if (!b) return;
    const st = data && data.state;
    const open = !!(st && (st.status === 'later' || st.status === 'open'));
    const p = data && data.progress;
    b.dataset.plan = st && st.status === 'later' ? 'later' : '';
    b.setAttribute('aria-label', open && p ? 'Dein Plan zeigen (' + p.done + ' von ' + p.total + ' erledigt)' : 'Dein Plan zeigen');
    b.setAttribute('data-tip', 'Dein Plan');
  }

  /** The KI may re-phrase the open steps - only for people who set a provider up (never a guess), once per state of the findings. */
  async function maybeWord() {
    if (wording || !data || !data.wording || !data.wording.needed || !data.state.offered) return;
    const sig = (data.wording.steps || []).join(',');
    if (sig === wordTried) return;
    wording = true; wordTried = sig;
    try {
      const s = ctx.settings.ai || {};
      let id = defaultProvider(ctx);
      if (id === 'offline' && s.provider && s.provider !== 'offline') { await loadAiStatus(ctx, { background: true }); id = defaultProvider(ctx); }
      if (!id || id === 'offline') return;
      const job = await ctx.runJob('roadmap-words', { provider: id }, { overlay: false, quiet: true, background: true, quietBusy: true });
      if (!job) wordTried = '';   // another job was running: try again with the next refresh
      await rm.refresh();
    } catch { /* the rule texts stay */ } finally { wording = false; }
  }

  ctx.roadmap = rm;
  ctx.on('busy', (b) => { if (!b) rm.refreshSoon(); });
  ctx.on('hints', () => rm.refreshSoon(250));
  document.addEventListener('visibilitychange', () => { if (!document.hidden) rm.refreshSoon(150); });
  return rm;
}

const plural = (n, one, many) => n + ' ' + (n === 1 ? one : many);

/**
 * The card on Start. Three looks of the same element: open (the steps; the first open one explained), folded (one slim bar) and closing
 * (the last words once everything is done or skipped). Hidden while there is no plan or the user ended it.
 * runPackage(): opens the preview of "PC optimieren" in place (the package step).
 */
export function mountRoadmapCard(ctx, { runPackage } = {}) {
  const el = h('section', { class: 'plan', hidden: true, 'data-testid': 'plan', 'aria-labelledby': 'plan-title' });
  const live = h('p', { class: 'sr-only', 'aria-live': 'polite', 'data-testid': 'plan-live' });
  let openId = null;
  let sig = '';
  let doneIds = null;
  let markTimer = 0;

  const rm = ctx.roadmap;
  const d = () => rm.data;

  function mark(page) {
    document.querySelectorAll('#nav .nav-item.is-plan-target').forEach(n => n.classList.remove('is-plan-target'));
    const hub = ctx.hubOf ? ctx.hubOf(page) : null;
    const n = hub ? document.querySelector('#nav .nav-item[data-hub="' + hub.id + '"]') : null;
    if (!n) return;
    n.classList.add('is-plan-target');
    clearTimeout(markTimer);
    markTimer = setTimeout(() => n.classList.remove('is-plan-target'), 3200);
  }
  function go(step) {
    if (step.action === 'package' && runPackage) { runPackage(); return; }
    mark(step.page);
    // Fremd-Tweaks: the page starts its scan at once (the list is the preview); Aufräumen scans by itself and shows what would go
    ctx.navigate(step.page, step.kind === 'detweak' ? { autostart: true } : undefined);
  }
  const act = (action, id) => rm.act(action, id);

  function stepRow(step, i, active) {
    const state = step.state;
    const num = h('span', { class: 'plan-num', 'aria-hidden': 'true' }, state === 'done' ? icon('check', 15) : h('span', { class: 'mono', text: String(i + 1) }));
    const title = h('button', {
      class: 'plan-step-title', type: 'button', 'aria-expanded': String(active && state === 'todo'), 'data-fk': 'title-' + step.id, 'data-testid': 'plan-step-title',
      onClick: () => { openId = active ? null : step.id; paint(true); }
    }, h('span', { text: step.title }), state === 'todo' ? icon('chevronDown', 14, 'plan-chev') : null);
    const status = state === 'done' ? h('span', { class: 'plan-step-state', text: 'Erledigt' })
      : state === 'skipped' ? h('span', { class: 'plan-step-state', text: 'Übersprungen' }) : null;
    const undo = state === 'skipped' ? button({ label: 'Doch machen', variant: 'ghost', size: 'sm', onClick: () => act('unskip-step', step.id), attrs: { 'data-testid': 'plan-unskip', 'data-fk': 'unskip-' + step.id, 'aria-label': 'Doch machen: ' + step.title } }) : null;
    const row = h('div', { class: 'plan-step-row' }, num, state === 'todo' ? title : h('span', { class: 'plan-step-title is-static', text: step.title }), status, undo);
    let body = null;
    if (state === 'todo' && active) {
      body = h('div', { class: 'plan-step-body', 'data-testid': 'plan-step-body' },
        h('p', { class: 'plan-step-text', text: step.text }),
        h('div', { class: 'plan-step-actions' },
          button({ label: step.cta || 'Jetzt machen', variant: 'primary', cls: 'btn-brand', size: 'sm', onClick: () => go(step), attrs: { 'data-testid': 'plan-go', 'data-fk': 'go-' + step.id, 'aria-label': (step.cta || 'Jetzt machen') + ': ' + step.title } }),
          button({ label: 'Überspringen', variant: 'ghost', size: 'sm', onClick: () => act('skip-step', step.id), attrs: { 'data-testid': 'plan-skip', 'data-fk': 'skip-' + step.id, 'aria-label': 'Überspringen: ' + step.title } })));
    }
    return h('li', { class: ['plan-step', 'is-' + state, active && state === 'todo' && 'is-active'], 'data-step': step.id, 'data-state': state, 'aria-current': active && state === 'todo' ? 'step' : null }, row, body);
  }

  function newBlock(wn) {
    return h('div', { class: 'plan-new', 'data-testid': 'plan-new' },
      h('div', { class: 'plan-new-head' }, h('strong', { text: wn.title }),
        button({ label: 'Verstanden', variant: 'ghost', size: 'sm', onClick: () => act('dismiss-new'), attrs: { 'data-testid': 'plan-new-ok', 'data-fk': 'new-ok' } })),
      h('ul', { class: 'plan-new-list' }, wn.items.map(it => h('li', { 'data-new': it.id },
        it.page ? h('button', { class: 'plan-new-link', type: 'button', onClick: () => ctx.navigate(it.page) }, h('strong', { text: it.title })) : h('strong', { text: it.title }),
        h('span', { text: ' – ' + it.text })))));
  }

  function paint(force) {
    const p = d();
    const st = p && p.state;
    const show = !!(st && st.offered);
    el.hidden = !show;
    if (!show) { sig = ''; clear(el); return; }
    const todo = p.steps.filter(s => s.state === 'todo');
    if (!openId || !todo.some(s => s.id === openId)) openId = todo.length ? todo[0].id : null;
    // the card is only redrawn when something it shows changed (a refresh that finds nothing new keeps focus and scroll)
    const next = JSON.stringify([st.status, st.closing, openId, p.intro, p.ai, p.already, p.whatsNew, p.steps.map(s => [s.id, s.state, s.text, s.title]), p.progress]);
    if (next === sig && !force) return;
    sig = next;
    const focusKey = document.activeElement && el.contains(document.activeElement) ? document.activeElement.getAttribute('data-fk') : null;
    // announce what ticked itself (screen readers) - never on the first paint
    const nowDone = new Set(p.steps.filter(s => s.state === 'done').map(s => s.id));
    if (doneIds) { for (const id of nowDone) if (!doneIds.has(id)) { const s = p.steps.find(x => x.id === id); live.textContent = 'Erledigt: ' + (s ? s.title : id); } }
    doneIds = nowDone;
    el.dataset.state = st.closing ? 'closing' : st.status;
    clear(el);
    const put = (...nodes) => el.append(...nodes.filter(Boolean));   // native append() would write "null" for a missing block
    const pr = p.progress;
    const count = pr.total ? pr.done + ' von ' + pr.total + ' erledigt' + (pr.skipped ? ' · ' + pr.skipped + ' übersprungen' : '') : '';
    if (st.closing && p.closing) {
      put(
        h('div', { class: 'plan-closing' },
          h('span', { class: 'plan-closing-ic', 'aria-hidden': 'true' }, icon('checkCircle', 26)),
          h('div', { class: 'plan-closing-t' }, h('h2', { class: 'plan-title', id: 'plan-title', tabindex: '-1', text: p.closing.title }), h('p', { class: 'plan-intro', text: p.closing.text })),
          h('div', { class: 'plan-closing-actions' },
            p.outro ? button({ label: p.outro.cta, variant: 'secondary', size: 'sm', iconRight: 'arrowRight', onClick: () => { act('close'); ctx.navigate(p.outro.page); }, attrs: { 'data-testid': 'plan-ask', 'data-fk': 'ask' } }) : null,
            button({ label: 'Schließen', variant: 'primary', size: 'sm', onClick: () => act('close'), attrs: { 'data-testid': 'plan-close', 'data-fk': 'close' } }))),
        live);
    } else if (st.status === 'later') {
      const next1 = todo[0];
      put(
        h('div', { class: 'plan-bar' },
          h('span', { class: 'plan-bar-ic', 'aria-hidden': 'true' }, icon('target', 18)),
          h('div', { class: 'plan-bar-t' },
            h('h2', { class: 'plan-bar-title', id: 'plan-title', tabindex: '-1', text: p.title }),
            h('span', { class: 'plan-bar-sub', text: count + (next1 ? ' · Als Nächstes: ' + next1.title : '') })),
          button({ label: 'Plan öffnen', variant: 'secondary', size: 'sm', iconRight: 'chevronDown', onClick: () => act('open'), attrs: { 'data-testid': 'plan-open', 'data-fk': 'open' } }),
          h('button', { class: 'plan-x', type: 'button', 'aria-label': 'Nicht mehr zeigen', 'data-tip': 'Nicht mehr zeigen', 'data-testid': 'plan-hide', 'data-fk': 'hide', onClick: () => act('hide') }, icon('x', 16))),
        live);
    } else {
      put(
        h('div', { class: 'plan-head' },
          h('div', { class: 'plan-head-t' },
            h('h2', { class: 'plan-title', id: 'plan-title', tabindex: '-1', text: p.title }),
            count ? h('span', { class: 'plan-count', 'data-testid': 'plan-count', text: count }) : null),
          h('div', { class: 'plan-head-actions' },
            button({ label: 'Später', variant: 'ghost', size: 'sm', onClick: () => later(), attrs: { 'data-testid': 'plan-later', 'data-fk': 'later', title: 'Klappt den Plan zu einer kleinen Leiste zusammen – du holst ihn mit „Plan öffnen“ oder dem „?“ zurück.' } }),
            button({ label: 'Nicht mehr zeigen', variant: 'ghost', size: 'sm', onClick: () => act('hide'), attrs: { 'data-testid': 'plan-hide', 'data-fk': 'hide', title: 'Der Plan kommt nicht wieder von selbst. Über das „?“ oben rechts holst du ihn jederzeit zurück.' } }))),
        h('p', { class: 'plan-intro', 'data-testid': 'plan-intro' }, h('span', { text: p.intro }), p.ai && p.ai.used ? h('small', { class: 'plan-ai', 'data-testid': 'plan-ai', text: 'Formuliert von ' + p.ai.providerName }) : null),
        p.whatsNew ? newBlock(p.whatsNew) : null,
        p.steps.length ? h('ol', { class: 'plan-steps', 'data-testid': 'plan-steps', 'aria-label': 'Deine Schritte, ' + plural(p.steps.length, 'Schritt', 'Schritte') }, p.steps.map((s, i) => stepRow(s, i, s.id === openId))) : null,
        p.already && p.already.length ? h('p', { class: 'plan-already', 'data-testid': 'plan-already' }, icon('check', 14), h('span', { text: 'Schon erledigt: ' + p.already.join(' ') })) : null,
        // VELOX 4.1: with Claude Code ONE analysis covers all of this at once (ui/js/pages/analysis.js); without it these steps are the way. No "KI" word here: the plan never claims KI wording (roadmap tests)
        h('p', { class: 'plan-cc', 'data-testid': 'plan-cc' }, icon('brain', 14), h('span', { text: 'Mit Claude Code geht alles auf einmal: Es analysiert deinen PC und plant Tweaks, BIOS und Spiele – du bestätigst nur einmal.' }),
          button({ label: 'Zur Analyse', variant: 'ghost', size: 'sm', iconRight: 'arrowRight', onClick: () => ctx.navigate('advisor'), attrs: { 'data-testid': 'plan-cc-go' } })),
        p.outro ? h('div', { class: 'plan-foot' },
          h('span', { text: p.outro.text }),
          button({ label: p.outro.cta, variant: 'ghost', size: 'sm', iconRight: 'arrowRight', onClick: () => ctx.navigate(p.outro.page), attrs: { 'data-testid': 'plan-ask', 'data-fk': 'ask' } })) : null,
        live);
    }
    el.classList.add('plan');
    if (focusKey) {
      // the button that was used may be gone (a skipped step has no buttons any more): the next open step takes the focus, never the page
      const t = el.querySelector('[data-fk="' + focusKey + '"]') || el.querySelector('[data-testid="plan-go"]') || el.querySelector('button');
      if (t) t.focus({ preventScroll: true });
    }
  }

  /** "Später": fold into the bar and keep the focus on something that exists. */
  async function later() {
    await act('later');
    const b = el.querySelector('[data-testid="plan-open"]');
    if (b) b.focus({ preventScroll: true });
  }

  // Esc folds an open plan (only while focus is inside it - nothing else is touched)
  el.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape' || e.defaultPrevented) return;
    const st = d() && d().state;
    if (!st || st.status !== 'open' || st.closing) return;
    e.preventDefault(); e.stopPropagation();
    later();
  });

  const off = ctx.on('roadmap', () => paint());
  // the page is the place where the user comes back to: read the findings again (a step that was done meanwhile ticks)
  rm.refreshSoon(0);
  paint();
  return { el, destroy() { off(); clearTimeout(markTimer); } };
}
