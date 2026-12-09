// The first-start tour (data/tour/tour.json via GET /api/tour): seven short steps, one per area, skippable at any time (Esc, "Überspringen"),
// offered once, restartable with the "?" in the top bar. It never blocks the app: a small card beside the sidebar, the area it talks
// about is highlighted. State (done / skipped / step) lives in the backend (hints-<mode>.json).
import { api } from './api.js';
import { h, button } from './ui.js';

let live = null;

export function tourOpen() { return !!live; }

/** Starts the tour at `from` (the stored step, or 0). Resolves with 'done' | 'skipped'. */
export async function startTour(ctx, { from } = {}) {
  if (live) return 'busy';
  let data;
  try { data = await api.tour(); } catch { return 'error'; }
  const steps = (data && data.steps) || [];
  if (!steps.length) return 'error';
  let i = Math.max(0, Math.min(steps.length - 1, from !== undefined ? from : ((data.state && data.state.step) || 0)));
  const root = document.documentElement;
  const card = h('section', { class: 'tour', role: 'dialog', 'aria-label': 'Kurze Einweisung', 'aria-modal': 'false', 'data-testid': 'tour', tabindex: '-1' });
  document.body.appendChild(card);
  root.classList.add('has-tour');

  return new Promise((resolve) => {
    const mark = (area) => {
      for (const a of document.querySelectorAll('#nav .nav-item.is-tour')) a.classList.remove('is-tour');
      const a = area ? document.querySelector('#nav .nav-item[data-hub="' + area + '"]') : null;
      if (a) a.classList.add('is-tour');
    };
    let ended = false;
    const finish = async (how) => {
      if (ended) return;
      ended = true;
      document.removeEventListener('keydown', onKey, true);
      mark(null);
      card.classList.add('leaving');
      root.classList.remove('has-tour');
      setTimeout(() => card.remove(), 180);
      live = null;
      try { await api.tourSet(how === 'done' ? 'done' : 'skip'); } catch { /* the next start offers it again */ }
      if (ctx.hints) ctx.hints.refreshSoon(100);
      resolve(how);
    };
    const onKey = (e) => { if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); finish('skipped'); } };
    document.addEventListener('keydown', onKey, true);
    const show = (n, focus) => {
      i = n;
      const s = steps[i];
      const last = i === steps.length - 1;
      card.replaceChildren(
        h('div', { class: 'tour-head' },
          h('span', { class: 'tour-count', text: (i + 1) + ' von ' + steps.length }),
          h('div', { class: 'tour-dots', 'aria-hidden': 'true' }, ...steps.map((_, k) => h('i', { class: k === i ? 'is-on' : k < i ? 'is-past' : '' })))),
        h('h2', { class: 'tour-title', text: s.title }),
        h('p', { class: 'tour-text', text: s.text }),
        h('div', { class: 'tour-actions' },
          button({ label: 'Überspringen', variant: 'ghost', size: 'sm', onClick: () => finish('skipped'), attrs: { 'data-testid': 'tour-skip' } }),
          h('span', { class: 'tour-spacer' }),
          i > 0 ? button({ label: 'Zurück', variant: 'secondary', size: 'sm', onClick: () => show(i - 1, true), attrs: { 'data-testid': 'tour-back' } }) : null,
          button({ label: last ? 'Fertig' : 'Weiter', variant: 'primary', size: 'sm', onClick: () => (last ? finish('done') : show(i + 1, true)), attrs: { 'data-testid': 'tour-next' } })));
      card.dataset.step = s.id;
      mark(s.area);
      if (!last || true) api.tourSet('step', i).catch(() => {});
      if (focus) { const b = card.querySelector('[data-testid="tour-next"]'); if (b) b.focus({ preventScroll: true }); }
    };
    live = { finish };
    show(i, false);
  });
}

/** Stops a running tour (the app is closing, or another overlay needs the stage). */
export function stopTour() { if (live) live.finish('skipped'); }
