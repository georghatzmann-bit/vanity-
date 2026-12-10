// Hinweise ("Hier zuerst reinschauen"): ctx.hints - the findings of the backend (core/Hints.ps1, docs/V4-SPEED-HINTS.md) as dots
// on the sidebar areas and the tabs, plus the card "Hier zuerst" on Start. A hint exists only while a real finding says so; this
// file never makes one up. The shell (app.js) draws the dots, home.js mounts the card; the first-start introduction is "Dein Plan" (roadmap.js).
import { api } from './api.js';
import { icon } from './icons.js';
import { h, clear, button } from './ui.js';

const QUIET = Object.freeze({ count: 0, unseen: 0, badge: 0, dot: false, level: null, ids: [] });
const LEVEL_TEXT = { critical: 'Wichtig', important: 'Zum Ansehen', info: 'Tipp' };
const LEVEL_ICON = { critical: 'alert', important: 'info', info: 'sparkles' };

/** Installs ctx.hints. Refreshes after the boot, after every finished job and when the window comes back. */
export function installHints(ctx) {
  let data = null;
  let inflight = null;
  let timer = 0;
  const hints = {
    get data() { return data; },
    get list() { return data ? data.hints || [] : []; },
    get first() { return data ? data.first || null : null; },
    area(id) { return (data && data.areas && data.areas[id]) || QUIET; },
    page(id) { return (data && data.pages && data.pages[id]) || QUIET; },
    levelText: (l) => LEVEL_TEXT[l] || '',
    /** Re-reads GET /api/hints (calls that overlap share one request). */
    refresh() {
      if (inflight) return inflight;
      inflight = api.hints().then((d) => { if (d && typeof d === 'object') { data = d; ctx.emit('hints', data); } return data; }).catch(() => data).finally(() => { inflight = null; });
      return inflight;
    },
    /** Soon, once: a burst of events (job ended, settings, state) makes one request. */
    refreshSoon(ms = 350) { clearTimeout(timer); timer = setTimeout(() => hints.refresh(), ms); },
    /** The user looked at an area / tab (page id): its dot goes quiet at once, the backend remembers it. */
    seen(key) {
      if (!data) return Promise.resolve();
      let touched = false;
      for (const hint of data.hints || []) { if ((hint.area === key || hint.page === key) && !hint.seen) { hint.seen = true; touched = true; } }
      if (!touched) return Promise.resolve();
      recount();
      ctx.emit('hints', data);
      return api.hintsSeen(key).catch(() => {});
    },
    /** "Weg damit": hidden until the finding changes. */
    async dismiss(id) {
      if (data) { data.hints = (data.hints || []).filter(x => x.id !== id); data.first = data.hints.find(x => !x.covered) || null; recount(); ctx.emit('hints', data); }
      try { const r = await api.hintsDismiss(id); if (r && r.hints) { data = r.hints; ctx.emit('hints', data); } } catch { /* the next refresh corrects it */ }
    },
    async reset() { try { const r = await api.hintsReset(); if (r && r.hints) { data = r.hints; ctx.emit('hints', data); } } catch { /* ignore */ } }
  };
  /** Recomputes the dots from the visible hints (after a local seen / dismiss, before the server answers). */
  function recount() {
    if (!data) return;
    const rank = { critical: 3, important: 2, info: 1 };
    const fresh = (src) => { const o = {}; for (const k of Object.keys(src || {})) o[k] = { count: 0, unseen: 0, badge: 0, dot: false, level: null, ids: [] }; return o; };
    const areas = fresh(data.areas); const pages = fresh(data.pages);
    for (const hint of data.hints || []) {
      for (const [map, key] of [[areas, hint.area], [pages, hint.page]]) {
        const e = map[key] || (map[key] = { count: 0, unseen: 0, badge: 0, dot: false, level: null, ids: [] });
        e.count++; e.ids.push(hint.id);
        if (!hint.seen) { e.unseen++; e.badge = e.unseen; e.dot = true; }
        if (!e.level || rank[hint.severity] > rank[e.level]) e.level = hint.severity;
      }
    }
    data.areas = areas; data.pages = pages;
  }
  ctx.hints = hints;
  ctx.on('busy', (b) => { if (!b) hints.refreshSoon(); });
  document.addEventListener('visibilitychange', () => { if (!document.hidden) hints.refreshSoon(150); });
  return hints;
}

/** The little dot / number of an area or tab. Returns null when nothing is unseen. */
export function hintDot(entry, label) {
  if (!entry || !entry.dot) return null;
  const n = entry.unseen;
  const text = (LEVEL_TEXT[entry.level] || 'Hinweis') + (n > 1 ? ': ' + n + ' Hinweise' : ': 1 Hinweis') + (label ? ' – ' + label : '');
  return h('span', { class: 'hint-dot', 'data-level': entry.level || 'info', 'data-count': String(n), title: text },
    n > 1 ? h('span', { class: 'hint-dot-n', 'aria-hidden': 'true', text: n > 9 ? '9+' : String(n) }) : null,
    h('span', { class: 'sr-only', text: text }));
}

/**
 * The card "Hier zuerst" on Start: the most important visible hint with one button, "Weg damit" and the list of the others.
 * Renders nothing while there is no hint.
 */
export function mountFirstCard(ctx) {
  const el = h('section', { class: 'first-card', 'data-testid': 'first-card', hidden: true, 'aria-label': 'Hier zuerst' });
  let open = false;
  function row(hint, compact) {
    const go = () => { ctx.navigate(hint.page); };
    return h('div', { class: ['first-row', compact && 'is-compact'], 'data-hint': hint.id, 'data-level': hint.severity },
      h('span', { class: 'first-icon' }, icon(LEVEL_ICON[hint.severity] || 'info', compact ? 15 : 20)),
      h('div', { class: 'first-text' }, h('strong', { text: hint.title }), h('span', { text: hint.text })),
      h('div', { class: 'first-actions' },
        button({ label: hint.cta || 'Ansehen', variant: compact ? 'secondary' : 'primary', size: 'sm', onClick: go, attrs: { 'data-testid': compact ? 'first-go-more' : 'first-go' } }),
        button({ label: 'Weg damit', variant: 'ghost', size: 'sm', onClick: () => ctx.hints.dismiss(hint.id), attrs: { 'data-testid': compact ? 'first-dismiss-more' : 'first-dismiss', title: 'Ausblenden, bis sich der Befund ändert' } })));
  }
  function paint() {
    // what an open step of "Dein Plan" already says (hint.covered) is not said twice: it is on that card
    const list = ctx.hints.list.filter(x => !x.covered);
    const first = list[0];
    el.hidden = !first;
    clear(el);
    if (!first) return;
    el.dataset.level = first.severity;
    el.appendChild(h('div', { class: 'first-head' }, h('span', { class: 'first-eyebrow', text: 'Hier zuerst' }), list.length > 1
      ? h('button', { class: 'first-more', type: 'button', 'aria-expanded': String(open), 'data-testid': 'first-more', onClick: () => { open = !open; paint(); } }, h('span', { text: open ? 'Weniger' : 'Alle Hinweise (' + list.length + ')' }), icon('chevronDown', 14))
      : null));
    el.appendChild(row(first, false));
    if (open && list.length > 1) el.appendChild(h('div', { class: 'first-list' }, ...list.slice(1).map(x => row(x, true))));
  }
  const off = ctx.on('hints', paint);
  paint();
  return { el, destroy() { off(); } };
}
