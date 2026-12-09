// VELOX motion system (VELOX 3, "Einrasten"): one place for every app-wide animation.
// Pages and other areas import the helpers; they never need their own timing code.
//
//   levels (settings.motion): 'max' ("Voll", default) | 'normal' ("Ruhig") | 'reduced' | 'off'; 'auto' / 'full' / missing =
//   not chosen by the user: Windows' "weniger Bewegung" (prefers-reduced-motion) -> 'reduced', else 'max'.
//   On <html>: data-motion = full | reduced | off (the shared contract every page's CSS uses),
//   data-fx = max | normal (how much "full" does), data-motion-set (the user chose - Windows' wish
//   no longer overrides it). settings.bgAnim (the 2.x living background) is no longer used.
//
//   import { countUp, staggerIn, powerUp, motionLevel, animating } from '../motion.js';
//   countUp(el, 42)                       numbers that roll up (instant with reduced / off)
//   staggerIn(container, '.row')          staggered entrance of children (50 ms apart, at most 6)
//   powerUp({ value: 12, label: 'Tweaks angewendet' })   the confirmation moment: a card with the number, a line that
//                                         draws itself under it, then it leaves (no particles, no flash, no sound)
//
// Rules (identity, "Bewegungssprache"): only transform / opacity / clip-path are animated, one snap curve, nothing
// springs, shakes or glows, no looping background, no particles. Durations 120 / 200 / 320 / 560 ms.

const root = document.documentElement;
const mqReduced = window.matchMedia('(prefers-reduced-motion: reduce)');
const STORE = 'velox.motion';
const SNAP = 'cubic-bezier(.2,.9,.1,1)';

export const MOTION_LEVELS = [
  { value: 'max', label: 'Voll', title: 'Seitenwechsel, gestaffelte Einblendung und der Erfolgsmoment' },
  { value: 'normal', label: 'Ruhig', title: 'Kürzer und ohne Staffelung' },
  { value: 'reduced', label: 'Reduziert', title: 'Nur sanfte Überblendungen' },
  { value: 'off', label: 'Aus', title: 'Keine Animationen' }
];
const EXPLICIT = new Set(['max', 'normal', 'reduced', 'off']);

/** settings -> 'max' | 'normal' | 'reduced' | 'off' */
export function levelOf(settings) {
  const m = settings && settings.motion;
  if (EXPLICIT.has(m)) return m;              // 'reduced' of 1.x was always the user's own choice
  return mqReduced.matches ? 'reduced' : 'max';
}
export function userChoseMotion(settings) { return EXPLICIT.has(settings && settings.motion); }
/** what is on screen now */
export function motionLevel() {
  const m = root.dataset.motion;
  if (m === 'off') return 'off';
  if (m === 'reduced') return 'reduced';
  return root.dataset.fx === 'normal' ? 'normal' : 'max';
}
/** true for Voll and Ruhig */
export function animating() { const l = motionLevel(); return l === 'max' || l === 'normal'; }
export const isMax = () => motionLevel() === 'max';

let lastSettings = {};
/** settings -> <html> attributes (called on boot and after every save; Windows changes re-apply). */
export function applyMotion(settings) {
  lastSettings = settings || {};
  const level = levelOf(lastSettings);
  root.dataset.motion = level === 'off' ? 'off' : level === 'reduced' ? 'reduced' : 'full';
  root.dataset.fx = level === 'normal' ? 'normal' : 'max';
  if (userChoseMotion(lastSettings)) root.setAttribute('data-motion-set', ''); else root.removeAttribute('data-motion-set');
  root.dataset.bg = 'off';
  try { localStorage.setItem(STORE, JSON.stringify({ motion: root.dataset.motion, fx: root.dataset.fx, bg: 'off', set: userChoseMotion(lastSettings) })); } catch { /* blocked */ }
  return level;
}
mqReduced.addEventListener('change', () => applyMotion(lastSettings));

// ------------------------------------------------------------------ numbers
const nf = new Intl.NumberFormat('de-DE', { maximumFractionDigits: 0 });
/**
 * Rolls el's number to `to` (ease-out: fast, then it settles). opts: from, duration, format(v). Instant with reduced /
 * no motion. el._cu is 0 once it is done.
 */
export function countUp(el, to, opts = {}) {
  const format = opts.format || ((v) => nf.format(Math.round(v)));
  to = Number(to) || 0;
  const start = opts.from !== undefined ? Number(opts.from) : Number(el.dataset.value || 0);
  el.dataset.value = String(to);
  if (el._cu) cancelAnimationFrame(el._cu);
  el._cu = 0;
  if (!animating() || start === to || opts.duration === 0) { el.textContent = format(to); return Promise.resolve(); }
  const dur = opts.duration || (isMax() ? 700 : 480);
  return new Promise((resolve) => {
    const t0 = performance.now();
    const step = (now) => {
      const p = Math.max(0, Math.min(1, (now - t0) / dur));
      const e = p >= 1 ? 1 : 1 - Math.pow(1 - p, 3);
      el.textContent = format(start + (to - start) * e);
      if (p < 1) { el._cu = requestAnimationFrame(step); return; }
      el._cu = 0;
      resolve();
    };
    el._cu = requestAnimationFrame(step);
  });
}

// ------------------------------------------------------------------ entrances
const MAX_STAGGER = 6;
/** Staggered entrance of container's children (or of `selector` inside it): 50 ms apart, the first 6 only. */
export function staggerIn(container, selector, opts = {}) {
  if (!container) return container;
  const kids = selector ? container.querySelectorAll(selector) : container.children;
  let i = 0;
  for (const k of kids) {
    if (!(k instanceof HTMLElement) || k.classList.contains('enter')) continue;
    k.style.setProperty('--i', String(Math.min(i, MAX_STAGGER) + (opts.offset || 0)));
    k.classList.remove('fx-in'); void k.offsetWidth;   // replays when called again on the same rows
    k.classList.add('fx-in');
    i++;
  }
  return container;
}
// the page's own blocks and the cards in its grids rise in, one after the other
const GRID_SEL = '.sys-grid, .stat-grid, .preset-grid, .finding-grid, .game-grid, .repair-grid, .tile-grid, .set-grid, .fx-stagger';
export function enterPage(page) {
  if (!page || !animating()) return;
  let n = 0;
  for (const k of page.children) {
    if (!(k instanceof HTMLElement) || k.classList.contains('enter') || k.classList.contains('fx-in')) continue;
    k.style.setProperty('--i', String(Math.min(n++, MAX_STAGGER)));
    k.classList.add('fx-in');
  }
  for (const g of page.querySelectorAll(GRID_SEL)) {
    let j = 0;
    for (const c of g.children) {
      if (!(c instanceof HTMLElement) || c.classList.contains('enter') || c.classList.contains('fx-in')) continue;
      c.style.setProperty('--i', String(Math.min(j++, MAX_STAGGER) + 1));
      c.classList.add('fx-in');
    }
  }
}

// ------------------------------------------------------------------ page transitions
/**
 * Swaps the page inside a transition: the old page leaves in 120 ms, the new one arrives 8 px lower and settles in 200 ms
 * (View Transitions API when available, else the CSS fallback on .page). dir > 0 = further down the sidebar, < 0 = up
 * (kept in html[data-nav-dir] for tests and pages).
 */
export function pageTransition(swap, dir) {
  root.dataset.navDir = dir > 0 ? 'down' : dir < 0 ? 'up' : 'none';
  if (animating() && document.startViewTransition) {
    try {
      const vt = document.startViewTransition(swap);
      // a new transition skips the running one: its three promises reject with "Transition was skipped" - expected, never an error
      vt.ready.catch(() => {}); vt.updateCallbackDone.catch(() => {});
      vt.finished.catch(() => {}).then(() => { if (!document.startViewTransition || !root.classList.contains('vt-theme')) delete root.dataset.navDir; });
      return vt;
    } catch { /* fall through */ }
  }
  swap();
  return null;
}

// ------------------------------------------------------------------ nav indicator
/** Moves the nav pill to box {x, y, w, h}: a transform with a CSS transition (200 ms, snap), nothing stretches. */
export function glide(pill, box) {
  if (!pill) return;
  const prev = pill._box;
  pill._box = box;
  if (!prev || prev.w !== box.w || prev.h !== box.h) { pill.style.width = box.w + 'px'; pill.style.height = box.h + 'px'; }
  pill.style.transform = 'translate(' + box.x + 'px,' + box.y + 'px)';
}

// ------------------------------------------------------------------ the confirmation moment
/** VELOX 2's particle burst is gone (identity: no particles, no sparks). Kept so callers keep working. */
export function burstFx() { return Promise.resolve(); }
/** VELOX 2's living background is gone. Kept so callers keep working. */
export function energize() { /* nothing */ }

/**
 * The moment after a preset / a tuning / an apply job: a card with the number rolling up and a label, a 2 px accent
 * line drawing itself under it, held for a moment, then it leaves. Transform and opacity only; Voll and Ruhig play it,
 * Reduziert / Aus show nothing (the caller's toast says it in words). Resolves when it is gone.
 *   powerUp({ value: 12, from: 0, label: 'Tweaks angewendet', prefix: '+', suffix: '' })
 */
export function powerUp(opts = {}) {
  if (!animating()) return Promise.resolve();
  const max = isMax();
  const main = document.getElementById('main');
  const mr = main ? main.getBoundingClientRect() : { left: 0, top: 0, width: innerWidth, height: innerHeight };
  const x = opts.x !== undefined ? opts.x : mr.left + mr.width / 2;
  const y = opts.y !== undefined ? opts.y : mr.top + Math.min(mr.height * 0.42, 320);
  const layer = document.createElement('div');
  layer.className = 'fx-power' + (max ? ' is-max' : '');
  layer.setAttribute('aria-hidden', 'true');
  const card = document.createElement('div');
  card.className = 'fx-card';
  card.style.left = x + 'px'; card.style.top = y + 'px';
  const hasNum = opts.value !== undefined && opts.value !== null;
  let num = null;
  const pre = opts.prefix === undefined ? '' : String(opts.prefix);
  const suf = opts.suffix ? String(opts.suffix) : '';
  if (hasNum) {
    num = document.createElement('div'); num.className = 'fx-num';
    num.textContent = pre + nf.format(Number(opts.from) || 0) + suf;
    card.appendChild(num);
  }
  if (opts.label) { const l = document.createElement('div'); l.className = 'fx-label' + (hasNum ? '' : ' fx-label-only'); l.textContent = opts.label; card.appendChild(l); }
  const line = document.createElement('div'); line.className = 'fx-line'; card.appendChild(line);
  layer.appendChild(card);
  document.body.appendChild(layer);
  const anims = [];
  if (card.animate) {
    anims.push(card.animate([{ opacity: 0, transform: 'translate(-50%, calc(-50% + 10px))' }, { opacity: 1, transform: 'translate(-50%, -50%)' }], { duration: 320, easing: SNAP, fill: 'both' }));
    anims.push(line.animate([{ transform: 'scaleX(0)' }, { transform: 'scaleX(1)' }], { duration: 420, delay: 160, easing: SNAP, fill: 'both' }));
  }
  if (num) countUp(num, opts.value, { from: Number(opts.from) || 0, duration: max ? 640 : 440, format: (v) => pre + nf.format(Math.round(v)) + suf });
  const hold = new Promise((r) => setTimeout(r, max ? 1500 : 1100));
  return hold.then(() => new Promise((resolve) => {
    if (!card.animate) { layer.remove(); resolve(); return; }
    const out = card.animate([{ opacity: 1, transform: 'translate(-50%, -50%)' }, { opacity: 0, transform: 'translate(-50%, calc(-50% - 6px))' }], { duration: 200, easing: 'cubic-bezier(.5,0,.9,.4)', fill: 'forwards' });
    out.onfinish = () => { layer.remove(); resolve(); };
    out.oncancel = () => { layer.remove(); resolve(); };
  }));
}

// ------------------------------------------------------------------ install (once, from app.js)
let installed = false;
export function installMotion() {
  if (installed) return;
  installed = true;
  // tests and dev tools: what the motion system is doing right now (no secrets)
  window.__vxFx = {
    get level() { return motionLevel(); },
    get bgRunning() { return false; },       // VELOX 3: there is no animated background
    get frames() { return 0; },
    get avgDrawMs() { return 0; },
    get maxDrawMs() { return 0; },
    get budget() { return 0; },
    get alphas() { return []; },
    get stillFrames() { return 0; },
    resetStats() { /* nothing to reset */ }
  };
}
