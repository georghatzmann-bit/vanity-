// Tempo (VELOX 4 step E): small helpers that keep the UI smooth - nothing here changes what the app does.
//   idle(fn)            run non-urgent work when the browser has nothing better to do (requestIdleCallback, else a timeout)
//   installPerf()       <html class="is-hidden"> while the window is hidden and <html class="has-layer"> while a dialog / job overlay
//                       covers the page - the ENDLESS animations are paused then (Web Animations API); a longtask observer
//                       that keeps what it saw in window.__veloxPerf (the UI tests fail on a long task while a page is built)
//   preBlur(img)        the blurred copy behind a tall game cover, computed ONCE on a tiny canvas instead of a CSS blur on every paint
//   rafDebounce(fn)     one call per animation frame, however often it is asked for

/** Runs fn when the main thread is idle (at the latest after `timeout` ms). */
export function idle(fn, timeout = 300) {
  if (typeof requestIdleCallback === 'function') return requestIdleCallback(() => fn(), { timeout });
  return setTimeout(fn, 16);
}

/** One call per frame: the arguments of the LAST ask win. */
export function rafDebounce(fn) {
  let queued = false;
  let last = [];
  const run = () => { queued = false; fn(...last); };
  const f = (...args) => { last = args; if (!queued) { queued = true; requestAnimationFrame(run); } };
  f.flush = () => { if (queued) { queued = false; fn(...last); } };
  return f;
}

const state = { longTasks: [], maxTask: 0, started: 0 };

/** window.__veloxPerf: { longTasks: [{ start, duration, page }], maxTask, reset() } - read by tests/ui. */
export function perfStats() { return state; }

/**
 * Pauses every ENDLESS CSS animation (spinners, shimmer, pulses) while `rest` is true and lets exactly those go on afterwards.
 * Finite animations (a page or dialog entering) are never touched - paused halfway they would leave a control invisible.
 */
const paused = new WeakSet();
function setRest(rest) {
  if (typeof document.getAnimations !== 'function') return;
  for (const a of document.getAnimations()) {
    let endless = false;
    try { endless = a.effect && a.effect.getComputedTiming().iterations === Infinity; } catch { endless = false; }
    if (rest && endless && a.playState === 'running') { a.pause(); paused.add(a); }
    else if (!rest && paused.has(a)) { paused.delete(a); try { a.play(); } catch { /* finished or cancelled meanwhile */ } }
  }
}

export function installPerf() {
  const root = document.documentElement;
  let layers = null;
  const rest = () => setRest(document.hidden || (layers ? layers.childElementCount > 0 : false));
  const sync = () => { root.classList.toggle('is-hidden', document.hidden); rest(); };
  document.addEventListener('visibilitychange', sync);
  layers = document.getElementById('layers');
  if (layers && typeof MutationObserver === 'function') {
    const syncLayers = () => { root.classList.toggle('has-layer', layers.childElementCount > 0); rest(); };
    new MutationObserver(syncLayers).observe(layers, { childList: true });
    syncLayers();
  }
  sync();
  state.started = performance.now();
  try {
    if (typeof PerformanceObserver === 'function' && (PerformanceObserver.supportedEntryTypes || []).includes('longtask')) {
      new PerformanceObserver((list) => {
        for (const e of list.getEntries()) {
          state.longTasks.push({ start: Math.round(e.startTime), duration: Math.round(e.duration), page: (location.hash || '#/').slice(1) });
          if (e.duration > state.maxTask) state.maxTask = e.duration;
        }
      }).observe({ type: 'longtask', buffered: true });
    }
  } catch { /* no long task API: the counters stay empty */ }
  state.reset = () => { state.longTasks.length = 0; state.maxTask = 0; };
  window.__veloxPerf = state;
}

/**
 * A tall cover's blurred backdrop: the picture is drawn once at about 28 px wide (the smoothing of the scale-up IS the blur)
 * and darkened a little; the <img> then shows that small picture and the CSS filter is switched off (.is-baked).
 * Any failure leaves the CSS blur in place - the card looks the same, only costs more to paint.
 */
export function preBlur(imgEl) {
  try {
    if (!imgEl || !imgEl.naturalWidth || imgEl.classList.contains('is-baked')) return;
    const w = 28;
    const hgt = Math.max(8, Math.round(w * imgEl.naturalHeight / imgEl.naturalWidth));
    const c = document.createElement('canvas');
    c.width = w; c.height = hgt;
    const g = c.getContext('2d');
    if (!g) return;
    g.imageSmoothingEnabled = true;
    g.drawImage(imgEl, 0, 0, w, hgt);
    g.fillStyle = 'rgba(8, 9, 11, .3)';
    g.fillRect(0, 0, w, hgt);
    const url = c.toDataURL('image/jpeg', 0.7);
    imgEl.addEventListener('load', () => imgEl.classList.add('is-baked'), { once: true });
    imgEl.src = url;
  } catch { /* tainted canvas or no canvas: keep the CSS blur */ }
}
