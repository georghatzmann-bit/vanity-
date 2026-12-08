// VELOX 3 start sequence "Einrasten" - the brand intro for every surface (in-app splash, VELOX.exe start screen,
// installer). 1.5 s, once.
//
//   import { VeloxIntro } from './brand/intro.js';
//   const intro = VeloxIntro.mount(document.getElementById('stage'), { variant: 'long' });
//   intro.status('System wird gelesen'); intro.progress(0.4);
//   await intro.done();                       // the motion is over: hand over to the app
//   intro.destroy();                          // always: releases the keyboard and the audio context
//
// The picture (brand/V3-IDENTITY.md, section e):
//   0 ms     a 2 px citrus line runs from the left edge to the right edge of the window (900 ms, soft)
//   100 ms   the V rises 18 px and fades in (560 ms, snap)
//   320 ms   the V's tip slides 14 px from lower left into place: the "Schnitt" (360 ms, snap)
//   500 ms   E, L, O, X rise one after the other out of a mask (50 ms apart, 520 ms each)
//   900 ms   the line stays as a hairline (28 %) under the wordmark - the loader's track
//   1500 ms  settled
//
// WHY IT DOES NOT STUTTER (measured by brand/tools/measure-intro.mjs, asserted by tests/ui and tests/native):
//   - only transform and opacity are animated, with the Web Animations API on elements that have their own
//     compositor layer: after the first frame the browser's compositor runs the whole intro, the page's main thread
//     (app boot, the PowerShell backend answering, JSON parsing) cannot delay a frame
//   - no canvas, no worker, no per-frame JavaScript (no requestAnimationFrame loop), no layout while it plays
//     (fixed sizes, contain: layout paint, one measurement before the first frame)
//   - it starts only after the fonts are loaded (document.fonts) and two animation frames have been painted, so the
//     first frame is not competing with font loading, style recalculation or the host's own start-up
//   - the sound is ~20 audio nodes created in one go, scheduled ahead on the audio thread
// No inline styles or scripts (CSP script-src / style-src 'self'; CSSOM is used).
import * as Sound from './sound.js';

const SVGNS = 'http://www.w3.org/2000/svg';
const VB = '-2 -2 228.52 60';
// the wordmark, split into the pieces that move (paths of brand/wordmark.svg)
const PIECES = [
  { id: 'v', d: 'M0 8.96L22.4 56L39.82 22.51L23.02 22.51L23.14 22.28L16.8 8.96Z' },
  { id: 'tip', d: 'M42.26 17.81L51.52 0L34.72 0L25.46 17.81Z' },
  { id: 'e', d: 'M60.52 0h11v56h-11zM60.52 0h28v11h-28zM60.52 22.5h24v11h-24zM60.52 45h28v11h-28z' },
  { id: 'l', d: 'M96.52 0h11v56h-11zM96.52 45h26v11h-26z' },
  { id: 'o', d: 'M144.52 0h16a12 12 0 0 1 12 12v32a12 12 0 0 1 -12 12h-16a12 12 0 0 1 -12 -12v-32a12 12 0 0 1 12 -12zM147.52 11h10a4 4 0 0 1 4 4v26a4 4 0 0 1 -4 4h-10a4 4 0 0 1 -4 -4v-26a4 4 0 0 1 4 -4z', evenodd: true },
  { id: 'x', d: 'M180.52 0h13.75L224.52 56h-13.75zM210.77 0h13.75L194.27 56h-13.75z' },
];

const EASE_SNAP = 'cubic-bezier(.2,.9,.1,1)';
const EASE_SOFT = 'cubic-bezier(.3,0,.1,1)';

/** Timelines in ms. `calm` = the motion is over and the app may take over; `settled` = every piece at rest. */
export const VARIANTS = {
  long: { name: 'long', calm: 1500, settled: 1500, scale: 1 },
  short: { name: 'short', calm: 900, settled: 900, scale: 0.6 },
  reduced: { name: 'reduced', calm: 240, settled: 240, scale: 0 },
  still: { name: 'still', calm: 0, settled: 0, scale: 0 },
};
/** The hand-over after calm: the loader steps back, the host fades the surface (200 ms, its own CSS). */
export const HANDOVER = { total: 160 };

function el(tag, cls, parent, text) {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text !== undefined) e.textContent = text;
  if (parent) parent.appendChild(e);
  return e;
}
function ensureCss() {
  const href = new URL('./intro.css', import.meta.url).href;
  const have = [...document.querySelectorAll('link[rel="stylesheet"]')].find((l) => l.href === href);
  if (have) return have.sheet ? Promise.resolve() : new Promise((r) => { have.addEventListener('load', r, { once: true }); setTimeout(r, 400); });
  const link = document.createElement('link'); link.rel = 'stylesheet'; link.href = href; link.dataset.vxCss = '';
  document.head.appendChild(link);
  return new Promise((r) => { link.addEventListener('load', r, { once: true }); link.addEventListener('error', r, { once: true }); setTimeout(r, 600); });
}
/** The fonts of the labels, loaded before the first frame (never longer than `ms`: the intro must not wait for a font). */
function fontsReady(ms) {
  if (!document.fonts || !document.fonts.load) return Promise.resolve();
  const load = Promise.all([document.fonts.load('600 13px "Hanken Grotesk"', 'VELOX 0123 Äöü'), document.fonts.load('700 20px "Bricolage Grotesque"', 'VELOX 0123 Äöü')]).then(() => document.fonts.ready).catch(() => {});
  return Promise.race([load, new Promise((r) => setTimeout(r, ms))]);
}
const frames = (n) => new Promise((r) => { const step = () => (n-- > 0 ? requestAnimationFrame(step) : r()); requestAnimationFrame(step); });
function readMuted() { try { return localStorage.getItem('velox.sound') === 'off'; } catch (e) { return false; } }
function writeMuted(m) { try { localStorage.setItem('velox.sound', m ? 'off' : 'on'); } catch (e) { /* no storage (e.g. NavigateToString) */ } }
const INTERACTIVE = 'button, a, input, select, textarea, label, [role="button"], [contenteditable], [data-vx-noreplay]';

function piece(parent, p) {
  const box = el('div', 'vx-pc vx-pc-' + p.id, parent);
  box.setAttribute('aria-hidden', 'true');
  const svg = document.createElementNS(SVGNS, 'svg');
  svg.setAttribute('viewBox', VB); svg.setAttribute('focusable', 'false'); svg.setAttribute('class', 'vx-svg');
  const path = document.createElementNS(SVGNS, 'path');
  path.setAttribute('d', p.d);
  if (p.evenodd) path.setAttribute('fill-rule', 'evenodd');
  svg.appendChild(path); box.appendChild(svg);
  return { box, svg };
}

export function mount(container, opts = {}) {
  const o = {
    variant: 'long', sound: true, muted: undefined, reducedMotion: 'auto', place: 'hero', loader: true,
    labels: null, statusText: 'Dienst wird gestartet', clock: 'auto', onMuteChange: null, handedOver: false, ...opts,
  };
  let reduced = o.reducedMotion === true;
  if (o.reducedMotion === 'auto') {
    reduced = !!(window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches);
    try { if (new URLSearchParams(location.search).get('reduced') === '1') reduced = true; } catch (e) { /* opaque origin */ }
  }
  const variant = o.variant === 'still' ? 'still' : reduced ? 'reduced' : (o.variant === 'short' ? 'short' : 'long');
  const asked = variant === 'long' ? (o.variant === 'full' ? 'full' : 'long') : variant;
  const V = VARIANTS[variant];
  const manual = o.clock === 'manual';
  const hasSound = !!o.sound && variant !== 'still';

  // ---- DOM
  container.classList.add('vx-host');
  const root = el('div', 'vx vx--' + asked + (asked !== variant ? ' vx--' + variant : '') + ' vx--' + o.place + (o.loader ? '' : ' vx--noload'), container);
  root.classList.add('vx--boot');
  const labels = el('div', 'vx-labels', root);
  const labL = el('span', 'vx-label', labels), labR = el('span', 'vx-label vx-label-r', labels);
  if (o.labels) { const lb = Array.isArray(o.labels) ? o.labels : [null, o.labels]; labL.textContent = lb[0] || ''; labR.textContent = lb[1] || ''; }
  labels.setAttribute('aria-hidden', 'true');
  const stage = el('div', 'vx-stage', root);
  const lock = el('div', 'vx-lock', stage);
  lock.setAttribute('role', 'img'); lock.setAttribute('aria-label', 'VELOX');
  const dash = el('div', 'vx-dash', lock); dash.setAttribute('aria-hidden', 'true');
  const parts = {};
  for (const p of PIECES) parts[p.id] = piece(lock, p);
  const hair = el('div', 'vx-hair', lock); hair.setAttribute('aria-hidden', 'true');
  const track = el('div', 'vx-track', hair);
  const seg = el('div', 'vx-seg', hair);
  const load = el('div', 'vx-load', stage);
  const meta = el('div', 'vx-meta', load);
  const statusEl = el('span', 'vx-status', meta, o.statusText);
  statusEl.setAttribute('role', 'status'); statusEl.setAttribute('aria-live', 'polite');
  const pctEl = el('span', 'vx-pct', meta, '');
  if (!o.loader) load.hidden = true;
  const slot = el('div', 'vx-slot', stage);
  const bar = el('div', 'vx-bar', root);
  const soundBtn = el('button', 'vx-btn vx-sound', bar);
  soundBtn.type = 'button';
  const soundLbl = el('span', '', soundBtn, 'Ton an'); el('kbd', 'vx-key', soundBtn, 'M');
  const skipBtn = el('button', 'vx-btn vx-skip', bar);
  skipBtn.type = 'button'; el('span', '', skipBtn, 'Überspringen'); el('kbd', 'vx-key', skipBtn, 'Esc');
  if (!hasSound) soundBtn.hidden = true;
  if (variant === 'still') skipBtn.hidden = true;

  // ---- state
  let destroyed = false, started = null, skipped = false, skipQueued = false, settledFired = false, doneFlag = false;
  let anims = [], layout = { m: 0, cw: 0, ch: 0, lockW: 0 };
  let settleTimer = 0, resolveSettled = null, resolveReady = null;
  const settled = new Promise((r) => { resolveSettled = r; });
  const ready = new Promise((r) => { resolveReady = r; });

  function measure() {
    const c = container.getBoundingClientRect(), l = lock.getBoundingClientRect();
    layout = { m: Math.round(l.left - c.left), cw: Math.round(c.width), ch: Math.round(c.height), lockW: Math.round(l.width), k: 1 };
    return layout;
  }

  // ---- the animation (WAAPI, transform + opacity only, every element on its own compositor layer)
  function animate(target, frames_, delay, duration, easing) {
    if (!target.animate) return null;
    const a = target.animate(frames_, { delay: delay * V.scale, duration: Math.max(1, duration * V.scale), easing, fill: 'both' });
    anims.push(a);
    return a;
  }
  function play() {
    anims = [];
    const m = measure();
    const dashW = dash.offsetWidth || 160;
    const cx = m.cw - m.m;                                        // the dash runs from the window's left edge to its right edge
    animate(dash, [{ transform: `translate3d(${-m.m - dashW}px,0,0)`, opacity: 1 }, { transform: `translate3d(${cx}px,0,0)`, opacity: 1 }], 0, 900, EASE_SOFT);
    animate(parts.v.box, [{ transform: 'translate3d(0,18px,0)', opacity: 0 }, { transform: 'translate3d(0,0,0)', opacity: 1 }], 100, 560, EASE_SNAP);
    animate(parts.tip.box, [{ transform: 'translate3d(-14px,14px,0)', opacity: 0, offset: 0 }, { opacity: 1, offset: 0.35 }, { transform: 'translate3d(0,0,0)', opacity: 1, offset: 1 }], 320, 360, EASE_SNAP);
    ['e', 'l', 'o', 'x'].forEach((id, i) => animate(parts[id].svg, [{ transform: 'translate3d(0,105%,0)' }, { transform: 'translate3d(0,0,0)' }], 500 + i * 50, 520, EASE_SNAP));
    animate(track, [{ opacity: 0 }, { opacity: 0.28 }], 900, 300, EASE_SOFT);
    animate(load, [{ opacity: 0 }, { opacity: 1 }], 1100, 300, EASE_SOFT);
  }
  function playReduced() {
    anims = [];
    for (const k of Object.values(parts)) animate(k.box, [{ opacity: 0 }, { opacity: 1 }], 0, 240, 'linear');
    animate(track, [{ opacity: 0 }, { opacity: 0.28 }], 0, 240, 'linear');
    animate(load, [{ opacity: 0 }, { opacity: 1 }], 0, 240, 'linear');
  }
  function fireSettled() {
    if (settledFired) return;
    settledFired = true;
    clearTimeout(settleTimer);
    root.classList.add('vx--settled');
    root.classList.remove('vx--running');
    if (!o.loader) releaseKeys();      // the installer brings its own controls once the word has settled
    resolveSettled();
  }
  function armSettleTimer(ms) { clearTimeout(settleTimer); settleTimer = setTimeout(() => { if (!destroyed) fireSettled(); }, ms + 40); }

  // ---- sound
  let ctx = null, cue = null, audible = false, replayed = false, unlocking = false, earlyResume = null;
  let muted = o.muted !== undefined ? !!o.muted : readMuted();
  const audioReady = () => hasSound && !muted && ctx && ctx.state === 'running';
  const blocked = () => hasSound && !muted && !manual && !!ctx && ctx.state !== 'running' && !settledFired;
  function startCue(fromMs) {
    if (!audioReady() || variant === 'reduced') return false;
    if (fromMs > V.calm - 100) return false;
    const plan = Sound.PLANS[variant] || Sound.PLANS.long;
    cue = Sound.scheduleCue(ctx, ctx.destination, ctx.currentTime + 0.03, plan, fromMs);
    audible = true;
    muteUi();
    return true;
  }
  function stopCue(ms = 60) { if (cue) { cue.stop(ms); cue = null; } audible = false; }
  function watchCtx() {
    if (ctx && !ctx.__vxWatched) { ctx.__vxWatched = true; ctx.addEventListener('statechange', () => { if (!destroyed) muteUi(); }); }
  }
  const curT = () => {
    if (started === null) return 0;
    const a = anims[0];
    if (a && a.currentTime != null) return Number(a.currentTime);
    return performance.now() - started;
  };
  function muteUi() {
    const b = blocked();
    soundBtn.classList.toggle('vx-blocked', b);
    soundLbl.textContent = muted ? 'Ton aus' : b ? 'Ton: klicken' : 'Ton an';
    soundBtn.setAttribute('aria-pressed', !muted && !b ? 'true' : 'false');
    soundBtn.setAttribute('aria-label', muted ? 'Ton einschalten' : b ? 'Ton ist noch blockiert. Klicken, um ihn einzuschalten' : 'Ton ausschalten');
  }

  function begin() {
    started = performance.now(); skipped = false; settledFired = false;
    root.classList.remove('vx--settled'); root.classList.add('vx--running');
    for (const a of anims) { try { a.cancel(); } catch (e) { /* gone */ } }
    if (variant === 'still') { root.classList.add('vx--static'); root.classList.remove('vx--boot'); fireSettled(); muteUi(); return; }
    if (variant === 'reduced') playReduced(); else play();
    root.classList.remove('vx--boot');
    armSettleTimer(V.settled);
    if (skipQueued) { skipQueued = false; muteUi(); skip(); return; }
    if (hasSound && !muted && !manual) {
      if (!ctx) ctx = Sound.createContext();
      if (ctx) {
        watchCtx();
        if (ctx.state === 'running') startCue(0);
        else (earlyResume || ctx.resume()).then(() => { if (!audible && !unlocking && !destroyed && ctx.state === 'running') startCue(curT()); }, () => {});
      }
    }
    muteUi();
  }

  // ---- input
  function skip() {
    if (skipped || settledFired || variant === 'still') return;
    if (!manual && started === null) { skipQueued = true; return; }
    skipped = true; stopCue(60);
    for (const a of anims) { try { a.finish(); } catch (e) { /* gone */ } }
    fireSettled();
  }
  function setMuted(m) {
    muted = !!m; writeMuted(muted); muteUi();
    if (muted) stopCue(60);
    else if (!audible && !settledFired && !manual) {
      if (!ctx) { ctx = Sound.createContext(); watchCtx(); }
      if (ctx) (ctx.state === 'running' ? Promise.resolve() : ctx.resume()).then(() => startCue(curT()), () => {});
    }
    muteUi();
    if (typeof o.onMuteChange === 'function') o.onMuteChange(muted);
  }
  const canReplay = () => !replayed && !settledFired && !doneFlag && slot.childElementCount === 0 && !slot.textContent.trim();
  function unlock() {
    if (!ctx) { ctx = Sound.createContext(); watchCtx(); }
    if (!ctx || unlocking) return;
    unlocking = true;
    ctx.resume().then(() => {
      unlocking = false;
      if (destroyed || audible) { muteUi(); return; }
      if (canReplay()) { replayed = true; begin(); }
      else if (!settledFired) startCue(curT());
      muteUi();
    }, () => { unlocking = false; });
  }
  function onPointer(e) {
    if (destroyed || manual) return;
    if (e.target.closest && e.target.closest('.vx-bar')) return;
    if (e.target.closest && slot.contains(e.target)) return;
    if (blocked() && canReplay()) unlock();
    else if (started !== null && performance.now() - started > 150) skip();
  }
  let keysOn = false;
  function onKey(e) {
    if (destroyed || e.ctrlKey || e.altKey || e.metaKey) return;
    const tgt = e.target, typing = tgt && tgt.closest && tgt.closest('input, textarea, select, [contenteditable]');
    if (typing) return;
    if ((e.key === 'm' || e.key === 'M') && hasSound) { soundAction(); return; }
    const inSlot = tgt && tgt.closest && (tgt.closest('.vx-bar') || (slot.contains(tgt) && tgt.closest(INTERACTIVE)));
    if ((e.key === 'Escape' || e.key === 'Enter' || e.key === ' ') && !settledFired && !inSlot) { e.preventDefault(); skip(); }
  }
  function soundAction() { if (blocked()) unlock(); else setMuted(!muted); }
  function releaseKeys() { if (keysOn) { keysOn = false; window.removeEventListener('keydown', onKey); } }
  soundBtn.addEventListener('click', (e) => { e.stopPropagation(); soundAction(); });
  skipBtn.addEventListener('click', (e) => { e.stopPropagation(); skip(); });
  root.addEventListener('pointerdown', onPointer);
  if (variant !== 'still' && !manual) { keysOn = true; window.addEventListener('keydown', onKey); }
  // sizes change only when the window does: one observer, no work while the intro plays (it only reads once)
  const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(() => { if (!destroyed && started !== null) measure(); }) : null;
  if (ro) ro.observe(container);

  // ---- hand-over
  let donePromise = null;
  const whenCalm = () => new Promise((r) => {
    const chk = () => { if (destroyed || settledFired || ((manual || started !== null) && curT() >= V.calm)) r(); else setTimeout(chk, Math.max(16, Math.min(200, V.calm - curT()))); };
    chk();
  });
  function done() {
    if (donePromise) return donePromise;
    donePromise = whenCalm().then(() => new Promise((resolve) => {
      if (destroyed) { resolve(); return; }
      fireSettled();
      doneFlag = true; root.classList.add('vx--done'); releaseKeys();
      setTimeout(resolve, manual ? 0 : HANDOVER.total);
    }));
    return donePromise;
  }

  // ---- celebrate (the installer's finale): the tip snaps in again, the line breathes once, the two-note close
  let celebPromise = null;
  function celebrate() {
    if (celebPromise) return celebPromise;
    celebPromise = settled.then(() => new Promise((resolve) => {
      if (destroyed) { resolve(); return; }
      if (audioReady()) Sound.scheduleFinale(ctx, ctx.destination, ctx.currentTime + 0.02);
      if (manual || reduced || variant === 'still' || !parts.tip.box.animate) { celebPromise = null; resolve(); return; }
      const a = parts.tip.box.animate([{ transform: 'translate3d(-14px,14px,0)' }, { transform: 'translate3d(0,0,0)' }], { duration: 360, easing: EASE_SNAP });
      const b = track.animate([{ opacity: 0.28 }, { opacity: 1, offset: 0.35 }, { opacity: 0.28 }], { duration: 700, easing: EASE_SOFT });
      Promise.all([a.finished, b.finished]).catch(() => {}).then(() => { celebPromise = null; resolve(); });
    }));
    return celebPromise;
  }

  // ---- progress / status
  let fill = null;
  function setProgress(p) {
    if (p === null || p === undefined || !isFinite(p)) { fill = null; pctEl.textContent = ''; root.classList.remove('vx--det'); seg.style.removeProperty('--p'); }
    else { fill = Math.max(0, Math.min(1, +p)); pctEl.textContent = Math.round(fill * 100) + ' %'; root.classList.add('vx--det'); seg.style.setProperty('--p', fill.toFixed(4)); }
  }

  // ---- start: css and fonts first, then two painted frames, then the clock
  muteUi();
  const wantsAudio = hasSound && !muted && !manual;
  const audioBoot = !wantsAudio ? Promise.resolve() : new Promise((r) => setTimeout(r, 0)).then(() => {
    if (!destroyed && !ctx) { ctx = Sound.createContext(); watchCtx(); }
    if (ctx && ctx.state !== 'running') earlyResume = ctx.resume().catch(() => {});   // the one autoplay attempt
  });
  if (o.handedOver) {            // in-app continuation of VELOX.exe's start screen: the end pose, no second intro
    doneFlag = true; donePromise = Promise.resolve();
    root.classList.add('vx--done');
    releaseKeys();
  }
  // (vx--boot hides everything until the animations exist: no frame ever shows the finished picture before it plays)
  const boot = Promise.all([(o.css === false ? Promise.resolve() : ensureCss()).then(() => fontsReady(700)), audioBoot]).then(() => {   // (the @font-face rules arrive with the css: fonts are asked for afterwards)
    if (destroyed) return null;
    measure();
    return manual ? null : frames(2);
  }).then(() => {
    if (destroyed) return;
    resolveReady();
    if (manual) { play(); for (const a of anims) a.pause(); started = performance.now(); root.classList.remove('vx--boot'); return; }
    begin();
  });

  return {
    element: root,
    slot,
    settled,
    ready: boot,
    variant: asked,
    get muted() { return muted; },
    get startedAt() { return started; },
    get audible() { return audible && !!ctx && ctx.state === 'running'; },
    get blocked() { return blocked(); },
    status(text) { statusEl.textContent = String(text); },
    progress: setProgress,
    done,
    skip,
    setMuted,
    celebrate,
    replay() {
      stopCue(30); audible = false; doneFlag = false; donePromise = null; celebPromise = null; replayed = false;
      root.classList.remove('vx--done');
      if (variant !== 'still' && !manual && !keysOn) { keysOn = true; window.addEventListener('keydown', onKey); }
      begin();
    },
    destroy() {
      destroyed = true; clearTimeout(settleTimer); stopCue(30);
      for (const a of anims) { try { a.cancel(); } catch (e) { /* gone */ } }
      releaseKeys();
      if (ro) ro.disconnect();
      if (ctx && ctx.close) setTimeout(() => ctx.close().catch(() => {}), 120);
      root.remove(); container.classList.remove('vx-host');
    },
    // captures / tests: show the picture at t ms without a running clock (clock: 'manual')
    seek(ms) {
      if (!anims.length) play();
      for (const a of anims) { a.pause(); a.currentTime = Math.max(0, ms); }
      root.classList.toggle('vx--settled', ms >= V.settled);
    },
    plan() { return Sound.PLANS[variant] || null; },
    layout() { return { ...layout }; },
    timeline() { return { name: variant, calm: V.calm, settled: V.settled, handover: HANDOVER.total }; },
    get keysActive() { return keysOn; },
    get thread() { return 'compositor'; },
    get animating() { return anims.some((a) => a.playState === 'running'); },
  };
}

// The long intro on every launch; 'short' only for people who chose "Kurz".
export function pickVariant(version, keyOrOpts = 'velox.intro.seen') {
  const opts = typeof keyOrOpts === 'string' ? { key: keyOrOpts } : { key: 'velox.intro.seen', ...keyOrOpts };
  let pref = opts.prefer;
  try {
    if (!pref) pref = localStorage.getItem('velox.intro');
    localStorage.setItem(opts.key, String(version));
  } catch (e) { /* no storage: still the long one */ }
  return pref === 'short' || pref === 'kurz' ? 'short' : 'long';
}

export const VeloxIntro = { mount, pickVariant, VARIANTS, HANDOVER, Sound };
export default VeloxIntro;
