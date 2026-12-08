// VELOX motion system (2.0, area "Themes & Motion"): one place for every app-wide animation.
// Pages and other areas import the helpers; they never need their own timing code.
//
//   levels (settings.motion): 'max' (default) | 'normal' | 'reduced' | 'off'; 'auto' / 'full' / missing =
//   not chosen by the user: Windows' "weniger Bewegung" (prefers-reduced-motion) -> 'reduced', else 'max'.
//   On <html>: data-motion = full | reduced | off (the shared contract every page's CSS uses),
//   data-fx = max | normal (how intense "full" is), data-motion-set (the user chose - Windows' wish
//   no longer overrides it), data-bg = on | off (settings.bgAnim: the living background).
//
//   import { countUp, staggerIn, powerUp, burstFx, motionLevel, animating, energize } from '../motion.js';
//   countUp(el, 42)                       numbers that roll up (instant with reduced / off)
//   staggerIn(container, '.row')          staggered entrance of children
//   powerUp({ value: 12, label: 'Tweaks angewendet' })   the big moment (shockwave, sparks, count-up)
//   burstFx(x, y)                         a small spark burst in the theme colours
//   energize(ms)                          the background speeds up for a moment (a job, a success)
//
// Performance rules (tests/ui "Bewegung: Performance"): only transform / opacity / filter / clip-path
// are animated, every rAF loop stops when nothing moves or the window is hidden, the background
// renders at 1/6 of the window size, at most 30 fps while idle and stays far below 2 ms per frame.
import { themeColors, contrast, mix, luminance } from './theme.js';

const root = document.documentElement;
const mqReduced = window.matchMedia('(prefers-reduced-motion: reduce)');
const STORE = 'velox.motion';

export const MOTION_LEVELS = [
  { value: 'max', label: 'Maximal', title: 'Alles in voller Stärke: Seitenwechsel, Lichteffekte, Power-up' },
  { value: 'normal', label: 'Normal', title: 'Ruhigere, kürzere Bewegungen' },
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
/** true for Maximal and Normal */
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
  root.dataset.bg = lastSettings.bgAnim === false ? 'off' : 'on';
  try { localStorage.setItem(STORE, JSON.stringify({ motion: root.dataset.motion, fx: root.dataset.fx, bg: root.dataset.bg, set: userChoseMotion(lastSettings) })); } catch { /* blocked */ }
  field.sync();
  return level;
}
mqReduced.addEventListener('change', () => applyMotion(lastSettings));

// ------------------------------------------------------------------ numbers
const nf = new Intl.NumberFormat('de-DE', { maximumFractionDigits: 0 });
/**
 * Rolls el's number to `to` (expo-out: fast, then it settles; Maximal ends with a short pulse).
 * opts: from, duration, format(v). Instant with reduced / no motion. el._cu is 0 once it is done.
 */
export function countUp(el, to, opts = {}) {
  const format = opts.format || ((v) => nf.format(Math.round(v)));
  to = Number(to) || 0;
  const start = opts.from !== undefined ? Number(opts.from) : Number(el.dataset.value || 0);
  el.dataset.value = String(to);
  if (el._cu) cancelAnimationFrame(el._cu);
  el._cu = 0;
  const level = motionLevel();
  if (!animating() || start === to || opts.duration === 0) { el.textContent = format(to); return Promise.resolve(); }
  const dur = opts.duration || (level === 'max' ? 1200 : 800);
  return new Promise((resolve) => {
    const t0 = performance.now();
    const step = (now) => {
      const p = Math.max(0, Math.min(1, (now - t0) / dur));
      const e = p >= 1 ? 1 : level === 'max' ? 1 - Math.pow(2, -10 * p) : 1 - Math.pow(1 - p, 3);
      el.textContent = format(start + (to - start) * e);
      if (p < 1) { el._cu = requestAnimationFrame(step); return; }
      el._cu = 0;
      if (level === 'max' && opts.pulse !== false && el.animate) {
        el.animate([{ transform: 'scale(1.08)', filter: 'brightness(1.5)' }, { transform: 'none', filter: 'none' }], { duration: 320, easing: 'cubic-bezier(.2,.9,.3,1)' });
      }
      resolve();
    };
    el._cu = requestAnimationFrame(step);
  });
}

// ------------------------------------------------------------------ entrances
/** Staggered entrance of container's children (or of `selector` inside it), first 24 only. */
export function staggerIn(container, selector, opts = {}) {
  if (!container) return container;
  const kids = selector ? container.querySelectorAll(selector) : container.children;
  let i = 0;
  for (const k of kids) {
    if (!(k instanceof HTMLElement) || k.classList.contains('enter')) continue;
    k.style.setProperty('--i', String(Math.min(i, 24) + (opts.offset || 0)));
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
    k.style.setProperty('--i', String(Math.min(n++, 10)));
    k.classList.add('fx-in');
  }
  for (const g of page.querySelectorAll(GRID_SEL)) {
    let j = 0;
    for (const c of g.children) {
      if (!(c instanceof HTMLElement) || c.classList.contains('enter') || c.classList.contains('fx-in')) continue;
      c.style.setProperty('--i', String(Math.min(j++, 18) + 1));
      c.classList.add('fx-in');
    }
  }
}

// ------------------------------------------------------------------ page transitions
/**
 * Swaps the page inside a direction-aware transition: dir > 0 = to a page further down the
 * sidebar (the new page wipes in from below), dir < 0 = up, 0 = same place. View Transitions API
 * when available (clip-path wipe + slide on the snapshots), else the CSS fallback on .page.
 */
// Maximal: a line of light runs over the new page in the travel direction (transform only)
function scanLine(dir) {
  const main = document.getElementById('main');
  if (!main || !isMax()) return;
  const line = document.createElement('div');
  line.className = 'fx-scan' + (dir < 0 ? ' up' : '');
  line.setAttribute('aria-hidden', 'true');
  // fixed (not inside the scroller): a transformed child would grow the page's scroll area
  const r = main.getBoundingClientRect();
  line.style.left = r.left + 'px'; line.style.width = r.width + 'px'; line.style.top = r.top + 'px';
  line.style.setProperty('--h', Math.round(r.height - 4) + 'px');
  main.appendChild(line);
  setTimeout(() => line.remove(), 900);
}
export function pageTransition(swap, dir) {
  root.dataset.navDir = dir > 0 ? 'down' : dir < 0 ? 'up' : 'none';
  scanLine(dir);
  if (animating() && document.startViewTransition) {
    try {
      const vt = document.startViewTransition(swap);
      vt.finished.catch(() => {}).then(() => { if (!document.startViewTransition || !root.classList.contains('vt-theme')) delete root.dataset.navDir; });
      return vt;
    } catch { /* fall through */ }
  }
  swap();
  return null;
}

// ------------------------------------------------------------------ nav indicator
/**
 * Moves the nav pill to box {x, y, w, h}. Maximal: it stretches towards the new item first (the
 * leading edge arrives, then the trailing edge follows) - transform only.
 */
export function glide(pill, box) {
  if (!pill) return;
  const prev = pill._box;
  pill._box = box;
  if (!prev || prev.w !== box.w || prev.h !== box.h) { pill.style.width = box.w + 'px'; pill.style.height = box.h + 'px'; }
  const to = 'translate(' + box.x + 'px,' + box.y + 'px)';
  if (pill._glide) { pill._glide.cancel(); pill._glide = null; }
  pill.style.transform = to;
  if (!prev || !isMax() || !pill.animate || (prev.x === box.x && prev.y === box.y) || prev.h !== box.h || pill.style.opacity === '0') return;
  const top = Math.min(prev.y, box.y);
  const span = (Math.abs(box.y - prev.y) + box.h) / box.h;
  const from = 'translate(' + prev.x + 'px,' + prev.y + 'px)';
  const mid = 'translate(' + box.x + 'px,' + top + 'px) scaleY(' + span.toFixed(3) + ')';
  pill._glide = pill.animate([
    { transform: from, offset: 0 },
    { transform: mid, offset: 0.42, easing: 'cubic-bezier(.3,0,.2,1)' },
    { transform: to, offset: 1 }
  ], { duration: 420, easing: 'cubic-bezier(.5,0,.2,1)' });
  pill._glide.onfinish = () => { pill._glide = null; };
}

// ------------------------------------------------------------------ spotlight (cards light up under the pointer)
const SPOT_SEL = '.card, .trow, .tile, .goal, .model, .fx-spot';
const spot = { el: null, rim: null, card: null, raf: 0, ev: null };
function spotMove(e) {
  spot.ev = e;
  if (spot.raf) return;
  spot.raf = requestAnimationFrame(() => {
    spot.raf = 0;
    const ev = spot.ev;
    const main = document.getElementById('main');
    if (!main || !animating() || !ev || ev.pointerType === 'touch') { spotHide(); return; }
    const card = ev.target instanceof Element ? ev.target.closest(SPOT_SEL) : null;
    if (!card || !main.contains(card) || card.offsetHeight < 40 || card.closest('.layer')) { spotHide(); return; }
    if (!spot.el) {
      spot.el = document.createElement('div'); spot.el.className = 'fx-spotlight'; spot.el.setAttribute('aria-hidden', 'true');
      spot.rim = document.createElement('div'); spot.rim.className = 'fx-rim';
      spot.el.appendChild(spot.rim);
    }
    if (spot.el.parentElement !== main) main.appendChild(spot.el);
    const r = card.getBoundingClientRect(); const m = main.getBoundingClientRect();
    if (spot.card !== card) {
      spot.card = card;
      spot.el.style.width = r.width + 'px'; spot.el.style.height = r.height + 'px';
      spot.el.style.borderRadius = getComputedStyle(card).borderRadius;
    }
    spot.el.style.transform = 'translate(' + (r.left - m.left + main.scrollLeft) + 'px,' + (r.top - m.top + main.scrollTop) + 'px)';
    // Maximal: clickable cards tilt towards the pointer (a few degrees, transform only)
    if (isMax() && card.matches('.card.clickable, button.card, .tile, .preset-card, .stat-card')) {
      card.style.setProperty('--fx-rx', (((ev.clientY - r.top) / r.height - 0.5) * -4).toFixed(2) + 'deg');
      card.style.setProperty('--fx-ry', (((ev.clientX - r.left) / r.width - 0.5) * 5).toFixed(2) + 'deg');
    }
    spot.el.style.setProperty('--mx', (ev.clientX - r.left).toFixed(0) + 'px');
    spot.el.style.setProperty('--my', (ev.clientY - r.top).toFixed(0) + 'px');
    spot.el.classList.add('on');
  });
}
function spotHide() { if (spot.el) spot.el.classList.remove('on'); spot.card = null; }

// ------------------------------------------------------------------ sparks (canvas, theme colours)
function sparkColors() {
  const c = themeColors();
  return [c.accent, c.accent, c.accent2, c.text, c.accent2];
}
/**
 * Spark burst at (x, y). opts: n, power (speed), colors ([[r,g,b]]). One canvas, removed when the
 * last spark has died (about 1.3 s). No-op with reduced / no motion.
 */
export function burstFx(x, y, opts = {}) {
  if (!animating()) return Promise.resolve();
  const max = isMax();
  const n = opts.n || (max ? 90 : 36);
  const power = (opts.power || 1) * (max ? 1 : 0.7);
  const colors = opts.colors || sparkColors();
  const cv = document.createElement('canvas');
  cv.className = 'fx-sparks'; cv.setAttribute('aria-hidden', 'true');
  const dpr = Math.min(1.5, window.devicePixelRatio || 1);
  cv.width = Math.ceil(innerWidth * dpr); cv.height = Math.ceil(innerHeight * dpr);
  (opts.parent || document.body).appendChild(cv);
  const g = cv.getContext('2d');
  const ps = [];
  for (let i = 0; i < n; i++) {
    const a = Math.random() * Math.PI * 2;
    const v = (220 + Math.random() * 760) * power;
    ps.push({ x, y, vx: Math.cos(a) * v, vy: Math.sin(a) * v - 120 * power, life: 0.55 + Math.random() * 0.8, age: 0, w: 1 + Math.random() * 2.2, c: colors[i % colors.length] });
  }
  return new Promise((resolve) => {
    let last = performance.now();
    const step = (now) => {
      const dt = Math.min(0.05, (now - last) / 1000); last = now;
      g.setTransform(1, 0, 0, 1, 0, 0);
      g.clearRect(0, 0, cv.width, cv.height);
      g.setTransform(dpr, 0, 0, dpr, 0, 0);
      g.globalCompositeOperation = 'lighter';
      g.lineCap = 'round';
      let alive = 0;
      for (const p of ps) {
        p.age += dt;
        if (p.age >= p.life) continue;
        alive++;
        const px = p.x, py = p.y;
        p.vx *= Math.pow(0.12, dt); p.vy = p.vy * Math.pow(0.12, dt) + 900 * dt;
        p.x += p.vx * dt; p.y += p.vy * dt;
        const k = 1 - p.age / p.life;
        g.strokeStyle = 'rgba(' + p.c[0] + ',' + p.c[1] + ',' + p.c[2] + ',' + (k * 0.95).toFixed(3) + ')';
        g.lineWidth = p.w * (0.4 + k);
        g.beginPath(); g.moveTo(px - (p.x - px) * 1.5, py - (p.y - py) * 1.5); g.lineTo(p.x, p.y); g.stroke();
      }
      if (alive) requestAnimationFrame(step); else { cv.remove(); resolve(); }
    };
    requestAnimationFrame(step);
  });
}

// ------------------------------------------------------------------ POWER-UP
/**
 * The big moment after a preset / a tuning / an apply job: a flash, two shockwaves and a spark
 * burst in the theme colours from (x, y) (default: the middle of the content), the number rolling
 * up in the middle and the label under it. Normal: sparks and the number, no shockwave.
 * Reduced / off: nothing (the caller's toast says it in words). Resolves when it is gone.
 *   powerUp({ value: 12, from: 0, label: 'Tweaks angewendet', prefix: '+', suffix: '' })
 */
export function powerUp(opts = {}) {
  if (!animating()) return Promise.resolve();
  const max = isMax();
  const main = document.getElementById('main');
  const mr = main ? main.getBoundingClientRect() : { left: 0, top: 0, width: innerWidth, height: innerHeight };
  const x = opts.x !== undefined ? opts.x : mr.left + mr.width / 2;
  const y = opts.y !== undefined ? opts.y : mr.top + Math.min(mr.height * 0.42, 340);
  const layer = document.createElement('div');
  layer.className = 'fx-power' + (max ? ' is-max' : '');
  layer.setAttribute('aria-hidden', 'true');
  layer.style.setProperty('--x', x + 'px');
  layer.style.setProperty('--y', y + 'px');
  layer.style.setProperty('--r', Math.ceil(Math.hypot(Math.max(x, innerWidth - x), Math.max(y, innerHeight - y))) + 'px');
  if (max) {
    for (const cls of ['fx-flash', 'fx-wave', 'fx-wave fx-wave-2', 'fx-ring']) { const d = document.createElement('div'); d.className = cls; layer.appendChild(d); }
  }
  const hasNum = opts.value !== undefined && opts.value !== null;
  if (hasNum || opts.label) {
    const read = document.createElement('div'); read.className = 'fx-readout';
    if (hasNum) {
      const num = document.createElement('div'); num.className = 'fx-num';
      const pre = opts.prefix === undefined ? '' : String(opts.prefix);
      const suf = opts.suffix ? String(opts.suffix) : '';
      num.textContent = pre + nf.format(Number(opts.from) || 0) + suf;
      read.appendChild(num);
      setTimeout(() => countUp(num, opts.value, { from: Number(opts.from) || 0, duration: max ? 900 : 700, pulse: false, format: (v) => pre + nf.format(Math.round(v)) + suf }), max ? 120 : 60);
    }
    if (opts.label) { const l = document.createElement('div'); l.className = 'fx-label' + (hasNum ? '' : ' fx-label-only'); l.textContent = opts.label; read.appendChild(l); }
    layer.appendChild(read);
  }
  document.body.appendChild(layer);
  energize(max ? 2600 : 1400);
  const sparks = burstFx(x, y, { parent: layer, n: max ? 110 : 40, power: max ? 1.25 : 0.8 });
  const life = new Promise((r) => setTimeout(r, max ? 1750 : 1300));
  return Promise.all([sparks, life]).then(() => {
    layer.classList.add('out');
    return new Promise((r) => setTimeout(() => { layer.remove(); r(); }, 260));
  });
}

// ------------------------------------------------------------------ the living background
// A slow aurora in the theme colours on a canvas at 1/6 of the window size (the browser scales it
// up: soft for free). Brightness is budgeted per theme: wherever it shines, --muted text on the
// ground keeps 4.5:1 (field.budget, checked by tests/ui). Calm when idle (<= 30 fps), faster and
// brighter while a job runs (html.is-busy) or after energize(). Stops when the window is hidden,
// under the start sequence, with data-bg="off"; reduced motion keeps one still frame.
const SCALE = 6;
const field = {
  wrap: null, cv: null, g: null, raf: 0, last: 0, t: 0, speed: 1, energy: 0, energyUntil: 0, w: 0, h: 0,
  colors: null, alphas: [0.05, 0.04, 0.03], budget: 0, frames: 0, drawTotal: 0, drawMax: 0, stillFrames: 0,
  install() {
    if (this.wrap) return;
    this.wrap = document.createElement('div'); this.wrap.id = 'vx-bg'; this.wrap.setAttribute('aria-hidden', 'true');
    this.cv = document.createElement('canvas'); this.cv.className = 'vx-field';
    this.wrap.appendChild(this.cv);
    document.body.insertBefore(this.wrap, document.body.firstChild);
    this.g = this.cv.getContext('2d', { alpha: true });
    this.grain();
    this.resize();
    let rt = 0;
    window.addEventListener('resize', () => { clearTimeout(rt); rt = setTimeout(() => { this.resize(); this.sync(); }, 120); });
    document.addEventListener('visibilitychange', () => this.sync());
    window.addEventListener('vx-themechange', () => { this.colors = null; this.sync(true); });
    new MutationObserver(() => this.sync()).observe(root, { attributes: true, attributeFilter: ['class', 'data-bg', 'data-motion'] });
    const sp = document.getElementById('splash');
    if (sp) new MutationObserver(() => this.sync()).observe(sp, { attributes: true, attributeFilter: ['hidden', 'class'] });
    this.sync(true);
  },
  // static film grain on the ground: dithers the soft gradients (no banding), generated once
  grain() {
    try {
      const c = document.createElement('canvas'); c.width = c.height = 128;
      const g = c.getContext('2d'); const img = g.createImageData(128, 128);
      for (let i = 0; i < img.data.length; i += 4) { const v = Math.random() * 255; img.data[i] = img.data[i + 1] = img.data[i + 2] = v; img.data[i + 3] = 14; }
      g.putImageData(img, 0, 0);
      this.wrap.style.setProperty('--vx-grain', 'url("' + c.toDataURL('image/png') + '")');
    } catch { /* no grain */ }
  },
  resize() {
    if (!this.cv) return;
    this.w = Math.max(32, Math.ceil(innerWidth / SCALE)); this.h = Math.max(24, Math.ceil(innerHeight / SCALE));
    this.cv.width = this.w; this.cv.height = this.h;
  },
  splashUp() { const s = document.getElementById('splash'); return !!s && !s.hidden && !s.classList.contains('gone'); },
  want() { return !!this.cv && root.dataset.bg !== 'off' && root.dataset.motion === 'full' && document.visibilityState !== 'hidden' && !this.splashUp(); },
  sync(redraw) {
    if (!this.cv) return;
    if (this.want()) { if (!this.raf) { this.last = performance.now(); this.raf = requestAnimationFrame((n) => this.frame(n)); } return; }
    if (this.raf) { cancelAnimationFrame(this.raf); this.raf = 0; }
    // reduced motion with the background on: one still frame
    if ((redraw || !this.stillFrames) && root.dataset.bg !== 'off' && root.dataset.motion === 'reduced' && document.visibilityState !== 'hidden') { this.draw(); this.stillFrames++; }
  },
  pickColors() {
    const c = themeColors();
    // the brightest the aurora may get anywhere: --muted on the lit ground still >= 4.6:1
    const worst = luminance(c.accent) > luminance(c.accent2) ? c.accent : c.accent2;
    let a = 0;
    while (a < 0.3 && contrast(c.muted, mix(worst, c.bg, a + 0.005)) >= 4.6) a += 0.005;
    this.budget = a;
    const max = root.dataset.fx !== 'normal';
    // blob 1 (top right) and blob 2 (bottom left) never meet; the roaming blob 3 may cross either,
    // so no two of them add up to more than the budget
    const k = a * (max ? 1 : 0.7);
    this.alphas = [k * 0.62, k * 0.55, k * 0.38];
    this.colors = [c.accent, c.accent2, c.accent];
  },
  frame(now) {
    this.raf = 0;
    if (!this.want()) return;
    this.raf = requestAnimationFrame((n) => this.frame(n));
    const busy = root.classList.contains('is-busy') || now < this.energyUntil;
    const interval = busy ? 0 : 1000 / 30 - 2;
    if (now - this.last < interval) return;
    const dt = Math.min(0.1, (now - this.last) / 1000);
    this.last = now;
    const target = busy ? 3.4 : 1;
    this.speed += (target - this.speed) * (1 - Math.exp(-2.5 * dt));
    this.energy += ((busy ? 1 : 0) - this.energy) * (1 - Math.exp(-3 * dt));
    this.t += dt * this.speed * (root.dataset.fx === 'normal' ? 0.6 : 1) * 0.11;
    this.draw();
  },
  draw() {
    const t0 = performance.now();
    if (!this.colors) this.pickColors();
    const { g, w, h, t } = this;
    g.globalCompositeOperation = 'source-over';
    g.clearRect(0, 0, w, h);
    g.globalCompositeOperation = 'lighter';
    const R = Math.max(w, h);
    const blobs = [
      [0.78 + 0.16 * Math.sin(t * 1.0 + 0.4), 0.12 + 0.16 * Math.cos(t * 0.8), 0.62 + 0.06 * Math.sin(t * 1.7)],
      [0.14 + 0.14 * Math.cos(t * 0.7 + 1.3), 0.86 + 0.12 * Math.sin(t * 0.9 + 2.1), 0.58 + 0.07 * Math.cos(t * 1.3)],
      [0.48 + 0.3 * Math.sin(t * 0.45 + 2.6), 0.5 + 0.28 * Math.cos(t * 0.55 + 0.7), 0.42 + 0.05 * Math.sin(t * 2.1)]
    ];
    const boost = 1 + 0.25 * this.energy;   // busy: brighter, but never past the budget's 4.6:1 margin
    for (let i = 0; i < blobs.length; i++) {
      const [bx, by, br] = blobs[i];
      const c = this.colors[i]; const a = Math.min(this.alphas[i] * boost, this.budget * [0.62, 0.55, 0.38][i]);
      const x = bx * w, y = by * h, r = br * R;
      const gr = g.createRadialGradient(x, y, 0, x, y, r);
      gr.addColorStop(0, 'rgba(' + c[0] + ',' + c[1] + ',' + c[2] + ',' + a.toFixed(4) + ')');
      gr.addColorStop(0.45, 'rgba(' + c[0] + ',' + c[1] + ',' + c[2] + ',' + (a * 0.4).toFixed(4) + ')');
      gr.addColorStop(1, 'rgba(' + c[0] + ',' + c[1] + ',' + c[2] + ',0)');
      g.fillStyle = gr;
      g.fillRect(0, 0, w, h);
    }
    const ms = performance.now() - t0;
    this.frames++; this.drawTotal += ms; if (ms > this.drawMax) this.drawMax = ms;
  }
};
/** The background runs faster and brighter for ms (jobs do this by themselves via html.is-busy). */
export function energize(ms = 1500) { field.energyUntil = Math.max(field.energyUntil, performance.now() + ms); field.sync(); }

// ------------------------------------------------------------------ install (once, from app.js)
let installed = false;
export function installMotion() {
  if (installed) return;
  installed = true;
  field.install();
  document.addEventListener('pointermove', spotMove, { passive: true });
  document.addEventListener('pointerleave', spotHide, { passive: true });
  document.addEventListener('scroll', () => spotHide(), { passive: true, capture: true });
  // tests and dev tools: what the motion system is doing right now (no secrets)
  window.__vxFx = {
    get level() { return motionLevel(); },
    get bgRunning() { return !!field.raf; },
    get frames() { return field.frames; },
    get avgDrawMs() { return field.frames ? field.drawTotal / field.frames : 0; },
    get maxDrawMs() { return field.drawMax; },
    get budget() { return field.budget; },
    get alphas() { return field.alphas.slice(); },
    get stillFrames() { return field.stillFrames; },
    resetStats() { field.frames = 0; field.drawTotal = 0; field.drawMax = 0; }
  };
}
