// VELOX start sequence "Einrasten" (VELOX 4.1) - the brand intro for every surface (in-app splash, VELOX.exe start
// screen, installer). The long one (first start, installer) is 1.8 s, the short one 0.7 s.
//
//   import { VeloxIntro } from './brand/intro.js';
//   const intro = VeloxIntro.mount(document.getElementById('stage'), { variant: 'long' });
//   intro.status('System wird gelesen'); intro.progress(0.4);
//   await intro.done();                       // the motion is over: hand over to the app
//   await intro.landOn(rect);                 // (in-app) the wordmark flies to its place in the sidebar and hands over
//   intro.destroy();                          // always: releases the keyboard and the audio context
//
// The picture (brand/V3-IDENTITY.md, section e), VELOX 4.2.2 "Raster". Giant forms that condense into the word, and the cut of the V's tip:
//   the rendered intro (brand/intro-long.webm etc., played by default - see VIDEO below): long - a poster of five columns, each a giant detail
//     of one letter, contracts into the wordmark, then the tip is cut off (CLICK); short - its own film: each letter slides into its window
//     at its final size, one after another, then the quick cut. Times in brand/sound.js BEATS
//   the CSS intro (fallback and "Eigene Farbe"; transform and opacity only). Long (SEQ below):
//   80       E L O X, one after another (70 ms apart), come down from 2.4 x their size to their place, each cropped by its own column (560 ms)
//   360      the V follows the same way, its tip still on its arm (the uncut V)
//   820      CLICK: the tip is cut off and snaps one step up its arm (110 ms); the whole wordmark gives 1.4 units (the press)
//   1250     the loader (status + percent, never a line) comes in; 1500 settled
//   Short (playShort, on BEATS.short): the letters slide into their columns at their final size, alternately from below and above; the cut.
// WHY IT DOES NOT STUTTER (measured by brand/tools/measure-intro.mjs, asserted by tests/ui and tests/native):
//   - only transform and opacity are animated, with the Web Animations API on elements that have their own
//     compositor layer: after the first frame the browser's compositor runs the whole intro, the page's main thread
//     (app boot, the PowerShell backend answering, JSON parsing) cannot delay a frame
//   - every piece is its own layer; the crop of the giant letters is the piece's static overflow box: nothing is repainted per frame
//   - no canvas, no worker, no per-frame JavaScript (no requestAnimationFrame loop), no layout while it plays
//     (fixed sizes, contain: layout paint, one measurement before the first frame)
//   - it starts only after the fonts are loaded (document.fonts) and two animation frames have been painted, so the
//     first frame is not competing with font loading, style recalculation or the host's own start-up
//   - the sound is ~40 audio nodes created in one go, scheduled ahead on the audio thread
// No inline styles or scripts (CSP script-src / style-src 'self'; CSSOM is used).
import * as Sound from './sound.js';
import { BEATS, CSS_SEQ, FINALE_CUT } from './sound.js';

const SVGNS = 'http://www.w3.org/2000/svg';
const VB = '-2 -2 228.52 60';
// the wordmark, split into the pieces that move (paths of brand/wordmark.svg)
export const PIECES = [
  { id: 'v', d: 'M0 8.96L22.4 56L39.82 22.51L23.02 22.51L23.14 22.28L16.8 8.96Z' },
  { id: 'tip', d: 'M42.26 17.81L51.52 0L34.72 0L25.46 17.81Z' },
  { id: 'e', d: 'M60.52 0h11v56h-11zM60.52 0h28v11h-28zM60.52 22.5h24v11h-24zM60.52 45h28v11h-28z' },
  { id: 'l', d: 'M96.52 0h11v56h-11zM96.52 45h26v11h-26z' },
  { id: 'o', d: 'M144.52 0h16a12 12 0 0 1 12 12v32a12 12 0 0 1 -12 12h-16a12 12 0 0 1 -12 -12v-32a12 12 0 0 1 12 -12zM147.52 11h10a4 4 0 0 1 4 4v26a4 4 0 0 1 -4 4h-10a4 4 0 0 1 -4 -4v-26a4 4 0 0 1 4 -4z', evenodd: true },
  { id: 'x', d: 'M180.52 0h13.75L224.52 56h-13.75zM210.77 0h13.75L194.27 56h-13.75z' },
];

const EASE_SNAP = 'cubic-bezier(.2,.9,.1,1)';
const EASE_SOFT = 'cubic-bezier(.3,0,.1,1)';
const EASE_FLY = 'cubic-bezier(.55,0,.1,1)';        // the wordmark's flights (installer header, sidebar): a soft start, a long, quiet landing
const EASE_CUT = 'cubic-bezier(.15,.75,.25,1)';     // the cut: out at once, a hard, clean stop

// the tip sits exactly on the line of the V's right arm, pushed one step up along it: TIP_BACK (wordmark units) puts it back (the uncut V).
// (x 1.06: a hair further down the arm, so the attached tip overlaps the arm and no seam shows between the two layers)
const TIP_BACK = (() => { const x = 39.82 - 22.4, y = 22.51 - 56, l = Math.hypot(x, y), k = (22.51 - 17.81) / (-y / l) * 1.06; return [-x / l * k, -y / l * k]; })();
// CSS intro: each piece sits in its own column (its letter's box + 2 units, wordmark units; the V and its tip share one) that crops it, and
// its drawing comes down from SCALE_IN x around the letter's centre - the poster's giant details condensing into the word
const COLUMN = { v: [-2, 53.52, 25.76], tip: [-2, 53.52, 25.76], e: [58.52, 90.52, 74.52], l: [94.52, 124.52, 109.52], o: [130.52, 174.52, 152.52], x: [178.52, 226.52, 202.52] };
const SCALE_IN = 2.4;

/** The CSS intro's long clock in ms: brand/sound.js CSS_SEQ, which the sound (PLANS.long) follows. The short one is playShort() on BEATS.short. */
export const SEQ = CSS_SEQ;

/** Timelines in ms. `calm` = the motion is over and the app may take over; `settled` = every piece at rest. */
export const VARIANTS = {
  long: { name: 'long', calm: 1500, settled: 1500, scale: 1 },
  short: { name: 'short', calm: 800, settled: 800, scale: 1 },     // its own choreography (playShort), on BEATS.short's clock
  reduced: { name: 'reduced', calm: 240, settled: 240, scale: 0 },
  still: { name: 'still', calm: 0, settled: 0, scale: 0 },
};
/**
 * VELOX 4.2: the rendered intro (4.2.2: the scene "Raster"). brand/tools/render-intro.mjs draws a flat 2D scene (long: a poster of giant letter
 * details contracts into the wordmark, then the V's tip is cut off; short: the letters slide into their windows, the cut) to intro-long.webm / intro-short.webm (VP9, the ink
 * baked in as ground). The video element is 1.75 x the wordmark's width and centred on it, so its last frame lies exactly on the static
 * wordmark; the clip is opaque (no blend mode: that is expensive over a full-window video without a GPU).
 * The page plays the clip of the active built-in theme (one pair per theme, the ground and the colours baked in); every other case -
 * "Eigene Farbe", reduced motion, a missing codec, a file that does not load in time, an error - runs the CSS intro below.
 */
export const VIDEO = {
  scale: 1.75, loadMs: 800, flightMs: 600, files: { long: 'intro-long.webm', short: 'intro-short.webm' },
  // every built-in theme also has a 1920 x 1080 pair (intro-<long|short>[-<theme>]-hd.webm, the same picture at 1.5 x), played from this
  // devicePixelRatio on (a hero word of 460 px at 2 x needs 1610 px of picture; the 1280 px clips are sharp up to about 1.5 x). Surfaces that
  // do not carry it (the installer, whose word never gets that big) mount with { hd: false }. VELOX 4.2.2: all themes (before: the default only).
  hdFrom: 1.75,
  // one pair per built-in colour theme (the web UI carries them; Zitrus, the default, is the pair above); "Eigene Farbe" has none and plays the CSS intro
  themes: ['tag', 'lagune', 'koralle', 'bernstein', 'eis', 'flieder', 'graphit'],
};
/** The clip for a variant in a theme: intro-long.webm for the default, intro-long-<theme>.webm for the others; with `hd` the 1080p one (-hd). */
export function videoFile(variant, theme, hd) {
  const name = theme && theme !== 'zitrus' ? VIDEO.files[variant].replace('.webm', '-' + theme + '.webm') : VIDEO.files[variant];
  return hd ? name.replace('.webm', '-hd.webm') : name;
}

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
  // the column: a static crop (overflow) in % of the lock; the svg inside spans the whole lock box again, so at rest it is the plain wordmark
  const [x0, x1, cx] = COLUMN[p.id], W = 228.52, l = (x0 + 2) / W, w = (x1 - x0) / W;
  box.style.setProperty('left', (l * 100).toFixed(4) + '%'); box.style.setProperty('width', (w * 100).toFixed(4) + '%');
  const svg = document.createElementNS(SVGNS, 'svg');
  svg.setAttribute('viewBox', VB); svg.setAttribute('focusable', 'false'); svg.setAttribute('class', 'vx-svg');
  svg.style.setProperty('left', (-l / w * 100).toFixed(4) + '%'); svg.style.setProperty('width', (100 / w).toFixed(4) + '%');
  svg.style.setProperty('transform-origin', (((cx + 2) / W) * 100).toFixed(3) + '% 50%');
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
  let V = VARIANTS[variant];
  const manual = o.clock === 'manual';
  const hasSound = !!o.sound && variant !== 'still';
  // the rendered intro: long / short only, default colours, a codec for it, not under a manual clock (captures use the CSS pieces)
  const wantVideo = (() => {
    if (o.video === false || manual || (variant !== 'long' && variant !== 'short')) return false;
    try { if (new URLSearchParams(location.search).get('video') === '0') return false; } catch (e) { /* opaque origin */ }
    const th = document.documentElement.getAttribute('data-theme');
    if (th && th !== 'zitrus' && VIDEO.themes.indexOf(th) < 0) return false;
    const t = document.createElement('video');
    return !!(t.canPlayType && t.canPlayType('video/webm; codecs="vp9"'));
  })();
  let useVideo = wantVideo;
  const B = BEATS[variant] || BEATS.long;
  const flight = o.place === 'header' ? VIDEO.flightMs : 0;     // the installer: the word plays big in the middle, then flies to its header place
  if (useVideo) V = { name: variant, calm: B.dur + flight, settled: B.dur + flight, scale: 1 };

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
  let vid = null;
  if (useVideo) {
    vid = document.createElement('video');
    vid.className = 'vx-video'; vid.muted = true; vid.defaultMuted = true; vid.playsInline = true; vid.preload = 'auto'; vid.loop = false;
    vid.disablePictureInPicture = true; vid.tabIndex = -1; vid.setAttribute('aria-hidden', 'true'); vid.setAttribute('muted', ''); vid.setAttribute('playsinline', '');
    const hd = o.hd !== false && (window.devicePixelRatio || 1) >= VIDEO.hdFrom;   // the theme's 1080p pair on a sharp screen
    vid.src = new URL('./' + videoFile(variant, document.documentElement.getAttribute('data-theme'), hd), import.meta.url).href;
    stage.appendChild(vid);                       // NOT inside the lock: the lock moves (the press, the flights), the video is placed by pixels
  }
  const parts = {};
  for (const p of PIECES) parts[p.id] = piece(lock, p);
  const load = el('div', 'vx-load', stage);
  const meta = el('div', 'vx-meta', load);
  el('span', 'vx-dot', meta).setAttribute('aria-hidden', 'true');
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
    layout = { m: Math.round(l.left - c.left), cw: Math.round(c.width), ch: Math.round(c.height), lockW: Math.round(l.width), k: 1, u: l.width / 228.52 };
    return layout;
  }

  // ---- the animation (WAAPI, transform + opacity only, every element on its own compositor layer)
  function animate(target, frames_, delay, duration, easing, fill = 'both') {
    if (!target.animate) return null;
    const a = target.animate(frames_, { delay: delay * V.scale, duration: Math.max(1, duration * V.scale), easing, fill });
    anims.push(a);
    return a;
  }
  function play() {
    anims = [];
    const m = measure();
    const u = Math.max(0.4, m.u || 1);                            // one wordmark unit in px: distances follow the size
    const Z = (x, y) => `translate3d(${(x * u).toFixed(2)}px,${(y * u).toFixed(2)}px,0)`;
    // the same gesture as the rendered intro, on the compositor: giant letters come down to their place, cropped by the word's box
    // (each piece's own overflow), E L O X first, then the V with its tip still on its arm; then the cut: the tip snaps one step up its arm
    ['e', 'l', 'o', 'x'].forEach((id, i) => {
      animate(parts[id].svg, [{ transform: `scale(${SCALE_IN})`, opacity: 0 }, { opacity: 1, offset: 0.25 }, { transform: 'scale(1)', opacity: 1 }], SEQ.letters + i * SEQ.letterGap, SEQ.letterDur, EASE_SNAP);
    });
    animate(parts.v.svg, [{ transform: `scale(${SCALE_IN})`, opacity: 0 }, { opacity: 1, offset: 0.25 }, { transform: 'scale(1)', opacity: 1 }], SEQ.v, SEQ.vDur, EASE_SNAP);
    animate(parts.tip.svg, [{ transform: `scale(${SCALE_IN})`, opacity: 0 }, { opacity: 1, offset: 0.25 }, { transform: 'scale(1)', opacity: 1 }], SEQ.v, SEQ.vDur, EASE_SNAP);
    // the tip's offset lives on its column box (a second layer): on the arm - scaled with the V while it comes down (the same curve, so
    // the uncut V stays one piece) - until the cut, then one snap up the arm
    animate(parts.tip.box, [{ transform: Z(TIP_BACK[0] * SCALE_IN, TIP_BACK[1] * SCALE_IN) }, { transform: Z(TIP_BACK[0], TIP_BACK[1]) }], SEQ.v, SEQ.vDur, EASE_SNAP, 'both');
    animate(parts.tip.box, [{ transform: Z(TIP_BACK[0], TIP_BACK[1]) }, { transform: Z(0, 0) }], SEQ.cut, SEQ.cutDur, EASE_CUT, 'forwards');
    animate(lock, [{ transform: Z(0, 0) }, { transform: Z(0, 1.4), offset: 0.3 }, { transform: Z(0, 0) }], SEQ.cut, 260, EASE_SNAP, 'none');
    animate(load, [{ opacity: 0 }, { opacity: 1 }], SEQ.loader, SEQ.loaderDur, EASE_SOFT);
  }
  // the short CSS intro, its own choreography (as the rendered short film): no poster - each letter slides into its own column window at its
  // final size, one after another, alternately from below and from above; then the quick cut of the tip
  function playShort() {
    anims = [];
    const m = measure();
    const u = Math.max(0.4, m.u || 1);
    const Z = (x, y) => `translate3d(${(x * u).toFixed(2)}px,${(y * u).toFixed(2)}px,0)`;
    const R = BEATS.short.rise, order = ['v', 'e', 'l', 'o', 'x'];
    order.forEach((id, i) => {
      const dir = i % 2 ? -1 : 1, from = Z(0, dir * R.dist);
      for (const k of id === 'v' ? [parts.v.svg, parts.tip.svg] : [parts[id].svg]) animate(k, [{ transform: from }, { transform: Z(0, 0) }], R.t + i * R.gap, R.dur, EASE_SNAP);
    });
    animate(parts.tip.box, [{ transform: Z(TIP_BACK[0], TIP_BACK[1]) }, { transform: Z(0, 0) }], BEATS.short.cut, BEATS.short.cutDur, EASE_CUT, 'both');
    animate(lock, [{ transform: Z(0, 0) }, { transform: Z(0, 1.4), offset: 0.3 }, { transform: Z(0, 0) }], BEATS.short.cut, 240, EASE_SNAP, 'none');
    animate(load, [{ opacity: 0 }, { opacity: 1 }], BEATS.short.cut, 200, EASE_SOFT);
  }
  function playReduced() {
    anims = [];
    for (const k of [parts.v, parts.tip, parts.e, parts.l, parts.o, parts.x]) animate(k.svg, [{ opacity: 0 }, { opacity: 1 }], 0, 240, 'linear');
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
    const plan = Sound.PLANS[(useVideo ? 'v' : '') + variant] || Sound.PLANS[variant] || Sound.PLANS.long;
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
    if (useVideo && vid) return vEnded ? V.calm : Math.round(vid.currentTime * 1000);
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

  // ---- the rendered intro (VELOX 4.2)
  let vEnded = false, flightAnim = null, bigStr = '';
  function placeVideo(cx, cy, w) {              // the video is 3.2 x the word's width, centred on the word (pixels in the container)
    if (!vid) return;
    const vw = w * VIDEO.scale;
    vid.style.setProperty('width', vw.toFixed(1) + 'px');
    vid.style.setProperty('left', (cx - vw / 2).toFixed(1) + 'px');
    vid.style.setProperty('top', (cy - vw * 9 / 32).toFixed(1) + 'px');
  }
  function placeVideoNatural() {
    const c = container.getBoundingClientRect(), l = lock.getBoundingClientRect();
    if (l.width > 8) placeVideo(l.left - c.left + l.width / 2, l.top - c.top + l.height / 2, l.width);
  }
  function setupBig() {                         // installer: the word plays big in the middle of the window, then flies to its header place
    const c = container.getBoundingClientRect(), l = lock.getBoundingClientRect();
    if (!(l.width > 8)) return;
    const w = Math.max(220, Math.min(460, c.width * 0.34)), k = w / l.width;
    const dx = c.left + (c.width - w) / 2 - l.left, dy = c.top + c.height * 0.46 - (l.height * k) / 2 - l.top;
    bigStr = `translate3d(${dx.toFixed(2)}px,${dy.toFixed(2)}px,0) scale(${k.toFixed(5)})`;
    placeVideo(c.width / 2, c.height * 0.46, w);
    root.style.setProperty('--vx-big', bigStr);
    root.classList.add('vx--bigstage');
  }
  function endVideo(quick) {
    if (vEnded) return;
    vEnded = true;
    try { vid.pause(); } catch (e) { /* gone */ }
    clearTimeout(settleTimer);
    root.classList.add('vx--vend');             // the word's own pieces lie exactly on the last frame; the video fades out beneath them
    const finish = () => { flightAnim = null; root.classList.remove('vx--flying'); fireSettled(); };
    if (flight && !quick && lock.animate && bigStr) {
      root.classList.add('vx--flying'); root.classList.remove('vx--bigstage');
      flightAnim = lock.animate([{ transform: bigStr }, { transform: 'none' }], { duration: VIDEO.flightMs, easing: EASE_FLY });
      flightAnim.finished.then(finish, finish);
    } else { root.classList.remove('vx--bigstage'); finish(); }
  }
  function fallbackToCss() {                    // a video that does not load, play or decode: the CSS intro (same code as without video)
    if (!useVideo) return;
    useVideo = false; vEnded = false; V = VARIANTS[variant];
    if (flightAnim) { try { flightAnim.cancel(); } catch (e) { /* gone */ } flightAnim = null; }
    if (vid) { try { vid.pause(); vid.removeAttribute('src'); vid.load(); } catch (e) { /* gone */ } vid.remove(); vid = null; }
    root.classList.remove('vx--video', 'vx--vend', 'vx--bigstage', 'vx--flying');
    root.style.removeProperty('--vx-big');
    stopCue(30);
    if (started !== null && !destroyed && !settledFired) begin();
  }
  function beginVideo() {
    started = performance.now(); skipped = false; settledFired = false; vEnded = false;
    root.classList.remove('vx--settled', 'vx--vend', 'vx--flying'); root.classList.add('vx--running', 'vx--video');
    anims = [];
    if (flight) setupBig(); else placeVideoNatural();
    animate(load, [{ opacity: 0 }, { opacity: 1 }], B.settle[1], 300, EASE_SOFT);
    root.classList.remove('vx--boot');
    armSettleTimer(B.dur + flight + 900);       // a stalled video never holds the app: the picture ends by itself
    try { vid.currentTime = 0; } catch (e) { /* not seekable yet */ }
    const p = vid.play();
    const go = () => {
      if (destroyed || !useVideo) return;
      started = performance.now() - vid.currentTime * 1000;
      if (skipQueued) { skipQueued = false; muteUi(); skip(); return; }
      if (hasSound && !muted && !manual) {
        if (!ctx) ctx = Sound.createContext();
        if (ctx) {
          watchCtx();
          if (ctx.state === 'running') startCue(curT());
          else (earlyResume || ctx.resume()).then(() => { if (!audible && !unlocking && !destroyed && ctx.state === 'running' && !vEnded) startCue(curT()); }, () => {});
        }
      }
      muteUi();
    };
    if (p && p.then) p.then(go, () => fallbackToCss()); else go();
    muteUi();
  }

  function begin() {
    started = performance.now(); skipped = false; settledFired = false;
    root.classList.remove('vx--settled'); root.classList.add('vx--running');
    for (const a of anims) { try { a.cancel(); } catch (e) { /* gone */ } }
    if (variant === 'still') { root.classList.add('vx--static'); root.classList.remove('vx--boot'); fireSettled(); muteUi(); return; }
    if (useVideo && vid) { beginVideo(); return; }
    if (variant === 'reduced') playReduced(); else if (variant === 'short') playShort(); else play();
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
    if (useVideo && vid) { if (!vEnded) endVideo(true); else if (flightAnim) { try { flightAnim.finish(); } catch (e) { /* gone */ } } return; }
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
  const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(() => { if (!destroyed && started !== null && !root.classList.contains('vx--bigstage')) { measure(); if (useVideo && !vEnded) placeVideoNatural(); } }) : null;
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

  // ---- celebrate (the installer's finale, ~0.7 s): the cut once more - the tip glides back onto its arm and is snapped off again - and the two-note close
  let celebPromise = null;
  function celebrate() {
    if (celebPromise) return celebPromise;
    celebPromise = settled.then(() => new Promise((resolve) => {
      if (destroyed) { resolve(); return; }
      if (audioReady()) Sound.scheduleFinale(ctx, ctx.destination, ctx.currentTime + 0.02);
      if (manual || reduced || variant === 'still' || !parts.tip.box.animate) { celebPromise = null; resolve(); return; }
      const u = Math.max(0.4, layout.u || 1);
      const Z = (x, y) => `translate3d(${(x * u).toFixed(2)}px,${(y * u).toFixed(2)}px,0)`;
      // the tip glides back onto its arm (the uncut V), a breath, then the cut: at FINALE_CUT ms, the same moment as the finale's click
      const D = 680, k = FINALE_CUT / D, back = Z(TIP_BACK[0], TIP_BACK[1]);
      const a = parts.tip.box.animate([{ transform: Z(0, 0), easing: EASE_SOFT }, { transform: back, offset: k - 0.08 }, { transform: back, offset: k, easing: EASE_CUT }, { transform: Z(0, 0), offset: k + 0.16 }, { transform: Z(0, 0) }], { duration: D, easing: 'linear' });
      const b = lock.animate([{ transform: 'translate3d(0,0,0)' }, { transform: Z(0, 1.4), offset: 0.3 }, { transform: 'translate3d(0,0,0)' }], { duration: 260, delay: FINALE_CUT, easing: EASE_SNAP });
      Promise.all([a.finished, b.finished]).catch(() => {}).then(() => { celebPromise = null; resolve(); });
    }));
    return celebPromise;
  }

  // ---- landing (in-app): the wordmark flies to its place in the sidebar, the rest of the screen steps back
  let landPromise = null;
  function landOn(rect, opts = {}) {
    if (landPromise) return landPromise;
    if (destroyed || reduced || manual || !rect || !(rect.width > 8) || !lock.animate) return Promise.resolve(false);
    const l = lock.getBoundingClientRect();
    if (!(l.width > 8)) return Promise.resolve(false);
    const s = rect.width / l.width;
    const dx = rect.left - l.left, dy = rect.top - l.top;
    const dur = opts.duration || 560;
    root.classList.add('vx--landing');
    const fly = lock.animate([{ transform: 'translate3d(0,0,0) scale(1)' }, { transform: `translate3d(${dx.toFixed(2)}px,${dy.toFixed(2)}px,0) scale(${s.toFixed(5)})` }], { duration: dur, easing: EASE_FLY, fill: 'forwards' });
    anims.push(fly);
    const rest = [labels, bar, load, slot].map((e) => e.animate && e.animate([{ opacity: getComputedStyle(e).opacity }, { opacity: 0 }], { duration: 180, easing: 'linear', fill: 'forwards' })).filter(Boolean);
    landPromise = Promise.all([fly.finished, ...rest.map((r) => r.finished)]).then(() => true, () => false);
    return landPromise;
  }

  // ---- progress / status
  let fill = null;
  function setProgress(p) {
    if (p === null || p === undefined || !isFinite(p)) { fill = null; pctEl.textContent = ''; root.classList.remove('vx--det'); }
    else { fill = Math.max(0, Math.min(1, +p)); pctEl.textContent = Math.round(fill * 100) + ' %'; root.classList.add('vx--det'); }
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
  // the rendered intro starts only when it is buffered; a file that is late (VIDEO.loadMs) or broken means the CSS intro, at once
  const videoReady = !useVideo ? Promise.resolve() : new Promise((res) => {
    let done = false;
    const fin = (ok) => { if (done) return; done = true; if (!ok) fallbackToCss(); res(); };
    vid.addEventListener('canplaythrough', () => fin(true), { once: true });
    vid.addEventListener('error', () => fin(false), { once: true });
    setTimeout(() => fin(!!vid && vid.readyState >= 3), VIDEO.loadMs);
  });
  if (useVideo) {
    vid.addEventListener('ended', () => { if (!destroyed && useVideo) endVideo(false); });
    vid.addEventListener('error', () => { if (!destroyed && useVideo && !vEnded) fallbackToCss(); });
  }
  const boot = Promise.all([(o.css === false ? Promise.resolve() : ensureCss()).then(() => fontsReady(700)), audioBoot, videoReady]).then(() => {   // (the @font-face rules arrive with the css: fonts are asked for afterwards)
    if (destroyed) return null;
    measure();
    return manual ? null : frames(2);
  }).then(() => {
    if (destroyed) return;
    resolveReady();
    if (manual) { if (variant === 'short') playShort(); else play(); for (const a of anims) a.pause(); started = performance.now(); root.classList.remove('vx--boot'); return; }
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
    landOn,
    replay() {
      stopCue(30); audible = false; doneFlag = false; donePromise = null; celebPromise = null; replayed = false;
      root.classList.remove('vx--done');
      if (variant !== 'still' && !manual && !keysOn) { keysOn = true; window.addEventListener('keydown', onKey); }
      begin();
    },
    destroy() {
      destroyed = true; clearTimeout(settleTimer); stopCue(30);
      if (flightAnim) { try { flightAnim.cancel(); } catch (e) { /* gone */ } }
      if (vid) { try { vid.pause(); vid.removeAttribute('src'); vid.load(); } catch (e) { /* gone */ } }
      for (const a of anims) { try { a.cancel(); } catch (e) { /* gone */ } }
      releaseKeys();
      if (ro) ro.disconnect();
      if (ctx && ctx.close) setTimeout(() => ctx.close().catch(() => {}), 120);
      root.remove(); container.classList.remove('vx-host');
    },
    // captures / tests: show the picture at t ms without a running clock (clock: 'manual')
    seek(ms) {
      if (!anims.length) { if (variant === 'short') playShort(); else play(); }
      for (const a of anims) { a.pause(); a.currentTime = Math.max(0, ms); }
      root.classList.toggle('vx--settled', ms >= V.settled);
    },
    plan() { return Sound.PLANS[variant] || null; },
    layout() { return { ...layout }; },
    timeline() { return { name: variant, calm: V.calm, settled: V.settled, handover: HANDOVER.total, video: useVideo }; },
    get keysActive() { return keysOn; },
    get thread() { return 'compositor'; },
    get animating() { return (useVideo && !!vid && !vEnded && !vid.paused) || anims.some((a) => a.playState === 'running'); },
    get video() { return useVideo; },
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

export const VeloxIntro = { mount, pickVariant, VARIANTS, HANDOVER, SEQ, Sound };
export default VeloxIntro;
