/* VELOX website - the home page (ES module, deferred). Six scenes; only the hero is a pinned scroll scene and it uses
 * native scrolling (position: sticky inside a tall track), so touch needs nothing special.
 *
 *   hero       scroll position -> p (0..1) -> logo (3D, lazy) + copy fade + the app window rising in
 *   minis      the product views flatten into place while they enter (--e)
 *   demos      "PC optimieren" flow, Spiele-Boost, Einfach/Profi (all labelled Demo: nothing is changed or measured)
 *   hold       "VELOX laden": hold 0.45 s fills the button and starts the download; a plain click or Enter works as well
 *   colours    the colour chips change the page (and the hero screenshot and the 3D logo)
 * Without JavaScript, with reduced motion or without WebGL the same short copy stays readable (see home.css). */
const doc = document, root = doc.documentElement;
const $ = (s, el) => (el || doc).querySelector(s);
const $$ = (s, el) => Array.prototype.slice.call((el || doc).querySelectorAll(s));
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const smooth = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };

// "Einrasten" as a scroll easing: cubic-bezier(.2,.9,.1,1) solved numerically
function bezier(x1, y1, x2, y2) {
  const cx = 3 * x1, bx = 3 * (x2 - x1) - cx, ax = 1 - cx - bx, cy = 3 * y1, by = 3 * (y2 - y1) - cy, ay = 1 - cy - by;
  const X = (t) => ((ax * t + bx) * t + cx) * t, Y = (t) => ((ay * t + by) * t + cy) * t;
  return (x) => {
    if (x <= 0) return 0; if (x >= 1) return 1;
    let lo = 0, hi = 1, t = x;
    for (let i = 0; i < 24; i++) { const v = X(t); if (Math.abs(v - x) < 1e-5) break; if (v < x) lo = t; else hi = t; t = (lo + hi) / 2; }
    return Y(t);
  };
}
const snap = bezier(0.2, 0.9, 0.1, 1);

const mqReduce = window.matchMedia ? window.matchMedia('(prefers-reduced-motion: reduce)') : { matches: false };
let motion = !mqReduce.matches;
if (motion) root.classList.add('js-motion');

// ---------------------------------------------------------------- scroll engine
const header = $('.site-header');
const track = $('[data-track]'), stage = $('[data-stage]'), copy = $('[data-copy]'), win = $('[data-window]'), cue = $('[data-cue]');
const minis = $$('[data-mini]');
let metrics = { top: 0, span: 1 }, logo = null, ticking = false, lastP = -1;

function measure() {
  if (!track || !stage) return;
  const r = track.getBoundingClientRect();
  metrics.top = r.top + window.scrollY;
  metrics.span = Math.max(1, track.offsetHeight - stage.offsetHeight);
}
function heroProgress() { return clamp((window.scrollY - metrics.top) / metrics.span); }

function update() {
  ticking = false;
  const y = window.scrollY, vh = window.innerHeight;
  if (header) header.classList.toggle('is-solid', y > (motion && track ? metrics.top + metrics.span - 8 : 24));
  if (motion && track) {
    const p = heroProgress();
    if (p !== lastP) {
      lastP = p;
      const co = 1 - smooth(0.2, 0.38, p);
      stage.style.setProperty('--co', co.toFixed(4));
      stage.style.setProperty('--wt', snap(smooth(0.34, 0.76, p)).toFixed(4));
      stage.style.setProperty('--cue', (1 - smooth(0, 0.05, p)).toFixed(3));
      if (copy) copy.classList.toggle('is-gone', co < 0.02);
      if (logo) logo.setProgress(p);
    }
    for (let i = 0; i < minis.length; i++) {
      const m = minis[i], r = m.getBoundingClientRect();
      if (r.bottom < -80 || r.top > vh * 1.2) continue;
      m.style.setProperty('--e', snap(clamp((vh * 0.98 - r.top) / (vh * 0.5))).toFixed(4));
    }
  }
}
function onScroll() { if (!ticking) { ticking = true; requestAnimationFrame(update); } }
window.addEventListener('scroll', onScroll, { passive: true });
window.addEventListener('resize', () => { measure(); lastP = -1; if (logo) logo.resize(); onScroll(); });
window.addEventListener('load', () => { measure(); lastP = -1; onScroll(); });
measure(); update();
if (doc.fonts && doc.fonts.ready) doc.fonts.ready.then(() => { measure(); lastP = -1; onScroll(); });

// ---------------------------------------------------------------- reveal
const reveals = $$('[data-reveal]');
if (motion && 'IntersectionObserver' in window) {
  const io = new IntersectionObserver((es) => es.forEach((e) => { if (e.isIntersecting) { e.target.classList.add('is-in'); io.unobserve(e.target); } }), { rootMargin: '0px 0px -8% 0px' });
  reveals.forEach((el, i) => { const sibs = el.parentElement ? $$(':scope > [data-reveal]', el.parentElement) : []; el.style.setProperty('--i', String(Math.min(5, Math.max(0, sibs.indexOf(el))))); io.observe(el); });
} else reveals.forEach((el) => el.classList.add('is-in'));

// ---------------------------------------------------------------- 3D logo (lazy, after the first paint)
function webgl() { try { const c = doc.createElement('canvas'); return !!(c.getContext('webgl2') || c.getContext('webgl')); } catch (e) { return false; } }
function markColor() { return getComputedStyle(root).getPropertyValue('--vx-mark').trim() || '#D6F23E'; }
function loadLogo() {
  const canvas = $('[data-gl]'), mark = $('[data-mark]');
  if (!motion || !canvas || !mark || !stage || !webgl()) return;
  import('./logo3d.js').then((m) => {
    if (!motion) return;
    logo = m.createLogo(canvas, stage, mark, markColor);
    logo.setProgress(heroProgress());
    window.__veloxLogo = true;
  }).catch(() => { /* the 2D mark stays */ });
}
function afterFirstPaint(fn) {
  const go = () => (window.requestIdleCallback ? window.requestIdleCallback(fn, { timeout: 1800 }) : setTimeout(fn, 400));
  if (doc.readyState === 'complete') go(); else window.addEventListener('load', go, { once: true });
}
afterFirstPaint(loadLogo);
const onMotionChange = () => {
  motion = !mqReduce.matches;
  root.classList.toggle('js-motion', motion);
  if (!motion && logo) { logo.dispose(); logo = null; }
  if (motion && !logo) loadLogo();
  measure(); lastP = -1; onScroll();
};
if (mqReduce.addEventListener) mqReduce.addEventListener('change', onMotionChange);

// ---------------------------------------------------------------- colours: screenshot, 3D logo, label
const shot = $('[data-shot]');
const NAMES = { zitrus: 'Zitrus', tag: 'Tag', lagune: 'Lagune', koralle: 'Koralle', bernstein: 'Bernstein', eis: 'Eis', flieder: 'Flieder', graphit: 'Graphit' };
function onTheme() {
  const id = root.getAttribute('data-theme') || 'zitrus';
  if (shot) {
    const b = 'assets/img/app/start-' + id, m = $('[data-shot-m]');
    if (m) m.srcset = b + '-m.webp';
    shot.srcset = b + '-1360.webp 1360w, ' + b + '-2040.webp 2040w';
    shot.src = b + '-1360.webp';
  }
  const label = $('[data-theme-name]');
  if (label) label.textContent = id === 'tag' ? 'Tag (oben umschaltbar)' : NAMES[id] || id;
  if (logo) logo.setColor();
}
window.addEventListener('velox-theme', onTheme);
onTheme();

// ---------------------------------------------------------------- demo: PC optimieren
(function () {
  const app = $('[data-demo="optimize"]');
  if (!app) return;
  const start = $('[data-start]', app), undo = $('[data-undo]', app), fill = $('[data-fill]', app), stepEl = $('[data-step]', app), last = $('[data-last]', app);
  const STEPS = [['Wiederherstellungspunkt anlegen', 0.22], ['Sichere Anpassungen anwenden', 0.62], ['Ergebnis prüfen', 0.92]];
  let timers = [];
  const clear = () => { timers.forEach(clearTimeout); timers = []; };
  const later = (fn, ms) => timers.push(setTimeout(fn, ms * (mqReduce.matches ? 0.3 : 1)));
  start.addEventListener('click', () => {
    const viaKey = doc.activeElement === start;
    clear();
    app.dataset.state = 'run';
    fill.style.setProperty('--f', '0');
    stepEl.textContent = STEPS[0][0];
    later(() => fill.style.setProperty('--f', String(STEPS[0][1])), 60);
    later(() => { stepEl.textContent = STEPS[1][0]; stepEl.classList.remove('tick'); void stepEl.offsetWidth; stepEl.classList.add('tick'); fill.style.setProperty('--f', String(STEPS[1][1])); }, 1000);
    later(() => { stepEl.textContent = STEPS[2][0]; stepEl.classList.remove('tick'); void stepEl.offsetWidth; stepEl.classList.add('tick'); fill.style.setProperty('--f', String(STEPS[2][1])); }, 2000);
    later(() => fill.style.setProperty('--f', '1'), 2900);
    later(() => { app.dataset.state = 'done'; if (last) last.textContent = 'gerade eben'; if (viaKey) undo.focus({ preventScroll: true }); }, 3500);
  });
  undo.addEventListener('click', () => {
    const viaKey = doc.activeElement === undo;
    clear(); app.dataset.state = 'idle'; if (last) last.textContent = 'nie';
    if (viaKey) start.focus({ preventScroll: true });
  });
})();

// ---------------------------------------------------------------- demo: Spiele-Boost
(function () {
  const app = $('[data-demo="boost"]');
  if (!app) return;
  const panel = $('.boost-panel', app), title = $('[data-bp-title]', app), note = $('[data-bp-note]', app);
  $$('.tile', app).forEach((t) => t.addEventListener('click', () => {
    const on = t.getAttribute('aria-pressed') !== 'true';
    t.setAttribute('aria-pressed', on ? 'true' : 'false');
    $('[data-badge]', t).textContent = on ? 'Geboostet' : 'Nicht geboostet';
    $('[data-act] span', t).textContent = on ? 'Rückgängig' : 'Boosten';
    panel.dataset.s = on ? 'on' : 'off';
    title.textContent = t.dataset.game + (on ? ' ist geboostet.' : ' ist wieder normal.');
    note.textContent = on ? 'Gilt ab dem nächsten Start des Spiels.' : 'Zurück auf Windows-Standard.';
  }));
})();

// ---------------------------------------------------------------- demo: Einfach / Profi
(function () {
  const app = $('[data-demo="mode"]');
  if (!app) return;
  const btns = $$('[data-mode-set]', app), rows = $$('.trow', app), search = $('[data-search]', app), empty = $('[data-empty]', app), shown = $('[data-count-shown]', app);
  rows.forEach((r, i) => r.style.setProperty('--k', String(Math.min(5, i))));
  function setMode(m, focus) {
    app.dataset.mode = m;
    btns.forEach((b) => { const on = b.dataset.modeSet === m; b.setAttribute('aria-checked', on ? 'true' : 'false'); b.tabIndex = on ? 0 : -1; if (on && focus) b.focus(); });
  }
  btns.forEach((b, i) => {
    b.addEventListener('click', () => setMode(b.dataset.modeSet, false));
    b.addEventListener('keydown', (e) => {
      const d = e.key === 'ArrowRight' || e.key === 'ArrowDown' ? 1 : e.key === 'ArrowLeft' || e.key === 'ArrowUp' ? -1 : 0;
      if (d) { e.preventDefault(); setMode(btns[(i + d + btns.length) % btns.length].dataset.modeSet, true); }
    });
  });
  $$('.sw-btn', app).forEach((s) => s.addEventListener('click', () => s.setAttribute('aria-checked', s.getAttribute('aria-checked') === 'true' ? 'false' : 'true')));
  search.addEventListener('input', () => {
    const q = search.value.trim().toLowerCase();
    let n = 0;
    rows.forEach((r) => { const hit = !q || r.dataset.name.indexOf(q) >= 0; r.hidden = !hit; if (hit) n++; });
    shown.textContent = String(n);
    empty.hidden = n > 0;
  });
})();

// ---------------------------------------------------------------- hold to download
(function () {
  const a = $('[data-hold]');
  if (!a) return;
  const fill = $('[data-hold-fill]', a), text = $('[data-hold-text]', a);
  const HOLD = 450;
  let timer = 0, anim = null, done = false, holding = false;
  function reset() {
    holding = false; a.classList.remove('is-holding');
    if (anim) { anim.cancel(); anim = null; }
    if (!done) fill.style.clipPath = '';
  }
  a.addEventListener('pointerdown', (e) => {
    if ((e.button && e.button !== 0) || done) return;
    holding = true; a.classList.add('is-holding');
    if (fill.animate && !mqReduce.matches) {
      anim = fill.animate([{ clipPath: 'inset(0 100% 0 0)' }, { clipPath: 'inset(0 0% 0 0)' }], { duration: HOLD, easing: 'cubic-bezier(.3,0,.1,1)', fill: 'forwards' });
    }
    timer = setTimeout(() => {
      if (!holding) return;
      done = true; a.classList.add('is-done'); fill.style.clipPath = 'inset(0 0 0 0)';
      if (text) text.textContent = 'Download startet …';
      window.location.assign(a.href);
      setTimeout(() => { done = false; a.classList.remove('is-done'); fill.style.clipPath = ''; if (text) text.textContent = 'VELOX laden'; if (anim) { anim.cancel(); anim = null; } }, 3500);
    }, HOLD);
  });
  const stop = () => { clearTimeout(timer); if (!done) reset(); };
  ['pointerup', 'pointerleave', 'pointercancel'].forEach((ev) => a.addEventListener(ev, stop));
  a.addEventListener('contextmenu', (e) => { if (holding) e.preventDefault(); });
  a.addEventListener('click', (e) => { if (done) e.preventDefault(); });   // the hold already started the download
  a.addEventListener('dragstart', (e) => e.preventDefault());
})();
