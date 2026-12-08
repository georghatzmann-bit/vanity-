// VELOX film engine: the page scroll drives one continuous film (8 chapters) on a sticky stage.
//
// Progressive enhancement: this file only ever ADDS (html.film). Without it - or with reduced motion - the page is plain,
// readable HTML (eight short scenes). Without WebGL the film still runs, on a dark ground with the DOM kinetics.
// No requests except same-origin files. Nothing is stored except the chosen colour theme (localStorage, optional).
//
// Model: the scroll position Y becomes ONE number f = 0..7, the film position. f is an integer while a chapter "holds"
// (the viewer can use the chapter's toy) and glides between two integers during a "cut" (the 3D world morphs, the camera
// flies, the headline halves slide out, the next ones in, speed lines / a blade / a ring flash across the screen).
// Everything else - HUD, headline words, widget fades - is a pure function of f, so scrolling back plays it backwards.
import { initWidgets } from './widgets.js';

const doc = document, root = doc.documentElement;
const q = new URLSearchParams(location.search);
const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
const POSTER = q.has('poster');
const clamp01 = (x) => Math.min(1, Math.max(0, x));
const smooth = (x) => { x = clamp01(x); return x * x * (3 - 2 * x); };
const easeOut = (x) => 1 - Math.pow(1 - clamp01(x), 3);
const store = (k, v) => { try { if (v === undefined) return localStorage.getItem(k); localStorage.setItem(k, v); } catch (e) { /* storage blocked */ } return null; };

const LEN = [1.2, 1.7, 1.7, 1.7, 1.7, 1.7, 1.7, 1.5];      // chapter lengths in screen heights (the cut happens at the boundary)
const CUT = 0.6;                                              // length of a cut in screen heights
const FILM_SECONDS = 48;                                      // what the timecode counts to (decoration)
const CUTS = ['speed', 'wipe', 'speed', 'iris', 'wipe', 'speed', 'iris'];   // the effect of the cut after chapter i

// ---------------------------------------------------------------- shared context for the widgets
const ctx = {
  doc, root, reduced, stats: null, scene: null, film: false,
  extra: { scrub: 0.5, theme: 0, rewind: 0, charge: 0 },
  heroCharge: 0,
  index: 0,                                                    // chapter the film rests on
};
ctx.vibrate = (p) => { try { if (!reduced && navigator.vibrate) navigator.vibrate(p); } catch (e) { /* not supported */ } };

// ---------------------------------------------------------------- tweens driven by the frame loop (so they pause with the tab)
const tweens = [];
ctx.anim = (obj, key, to, ms, ease = smooth) => new Promise((res) => {
  if (reduced || !ms) { obj[key] = to; res(); return; }
  for (let i = tweens.length - 1; i >= 0; i--) if (tweens[i].obj === obj && tweens[i].key === key) tweens.splice(i, 1);
  tweens.push({ obj, key, from: obj[key], to, t0: performance.now(), ms, ease, res });
});
function runTweens(now) {
  for (let i = tweens.length - 1; i >= 0; i--) {
    const t = tweens[i], p = clamp01((now - t.t0) / t.ms);
    t.obj[t.key] = t.from + (t.to - t.from) * t.ease(p);
    if (p >= 1) { tweens.splice(i, 1); t.res(); }
  }
}

// ---------------------------------------------------------------- stats (real numbers from data/, via tools/build-stats.mjs)
async function loadStats() {
  try { ctx.stats = await (await fetch('assets/data/stats.json')).json(); } catch (e) { ctx.stats = null; }
  const s = ctx.stats; if (!s) return;
  const val = { games: s.tuner.games, themes: s.themes.length, presets: s.catalog.bases + s.catalog.addons, addons: s.catalog.addons, tweaks: s.catalog.tweaks };
  doc.querySelectorAll('[data-count]').forEach((el) => { const v = val[el.getAttribute('data-count')]; if (typeof v === 'number') el.textContent = String(v); });
}

// ---------------------------------------------------------------- sound: off by default, a tiny synthesised ignition (no file)
let audio = null;
ctx.sound = {
  on: false,
  ctx() { try { audio = audio || new (window.AudioContext || window.webkitAudioContext)(); if (audio.state === 'suspended') audio.resume(); return audio; } catch (e) { return null; } },
  ignition() {
    if (!this.on) return; const a = this.ctx(); if (!a) return;
    try {
      const t0 = a.currentTime, out = a.createGain(); out.gain.value = 0.35; out.connect(a.destination);
      const boom = a.createOscillator(), bg = a.createGain(); boom.type = 'sine'; boom.frequency.setValueAtTime(110, t0 + 1.5); boom.frequency.exponentialRampToValueAtTime(38, t0 + 2.4);
      bg.gain.setValueAtTime(0, t0); bg.gain.setValueAtTime(0.9, t0 + 1.5); bg.gain.exponentialRampToValueAtTime(0.001, t0 + 2.6); boom.connect(bg).connect(out); boom.start(t0 + 1.5); boom.stop(t0 + 2.7);
      const rise = a.createOscillator(), rg = a.createGain(); rise.type = 'sawtooth'; rise.frequency.setValueAtTime(60, t0); rise.frequency.exponentialRampToValueAtTime(900, t0 + 1.5);
      rg.gain.setValueAtTime(0.0001, t0); rg.gain.exponentialRampToValueAtTime(0.08, t0 + 1.45); rg.gain.setValueAtTime(0.0001, t0 + 1.52); rise.connect(rg).connect(out); rise.start(t0); rise.stop(t0 + 1.6);
      const click = a.createOscillator(), cg = a.createGain(); click.type = 'square'; click.frequency.value = 1800; cg.gain.setValueAtTime(0.25, t0 + 1.5); cg.gain.exponentialRampToValueAtTime(0.001, t0 + 1.56); click.connect(cg).connect(out); click.start(t0 + 1.5); click.stop(t0 + 1.6);
    } catch (e) { /* no audio */ }
  },
  tone(freq = 880, ms = 70, vol = 0.12, type = 'triangle', slide = 0) {
    if (!this.on) return; const a = this.ctx(); if (!a) return;
    try { const t0 = a.currentTime, o = a.createOscillator(), g = a.createGain(); o.type = type; o.frequency.setValueAtTime(freq, t0); if (slide) o.frequency.exponentialRampToValueAtTime(Math.max(30, freq * slide), t0 + ms / 1000);
      g.gain.setValueAtTime(vol, t0); g.gain.exponentialRampToValueAtTime(0.0008, t0 + ms / 1000); o.connect(g).connect(a.destination); o.start(t0); o.stop(t0 + ms / 1000 + 0.02); } catch (e) { /* no audio */ }
  },
  tick() { this.tone(1200, 45, 0.08, 'square'); },
  boom() { this.tone(120, 420, 0.4, 'sine', 0.3); this.tone(900, 90, 0.1, 'square'); },
  cut() { this.tone(300, 260, 0.05, 'sawtooth', 5); },
};

// ---------------------------------------------------------------- accent colours (the page demos the app's themes)
const ACCENT_KEY = 'velox.site.accent';
let userAccent = 'signal';
ctx.setAccent = (id, opts = {}) => {
  if (!/^[a-z]+$/.test(id)) return;
  root.setAttribute('data-accent', id);
  userAccent = id;
  if (opts.persist !== false) store(ACCENT_KEY, id);
  if (ctx.scene) requestAnimationFrame(() => ctx.scene.applyColors());
  if (ctx.stats) { const i = ctx.stats.themes.findIndex((x) => x.id === id); if (i >= 0) ctx.extra.theme = i; }
  if (!reduced && opts.x != null) {
    const r = doc.createElement('div'); r.className = 'ripple';
    r.style.left = opts.x + 'px'; r.style.top = opts.y + 'px'; r.style.setProperty('--rs', String(Math.ceil(Math.max(innerWidth, innerHeight) / 18)));
    doc.body.appendChild(r); setTimeout(() => r.remove(), 1000);
  }
  if (ctx.scene && opts.x != null) { const cv = doc.getElementById('film-canvas'), cw = cv ? cv.clientWidth : innerWidth, ch = cv ? cv.clientHeight : innerHeight, nx = (opts.x / cw) * 2 - 1, ny = -((opts.y / ch) * 2 - 1); ctx.scene.shock(nx, ny, 1); ctx.scene.burst(nx, ny, 0.8); }
};
(function initAccent() {
  const saved = store(ACCENT_KEY);
  root.setAttribute('data-accent', saved && /^[a-z]+$/.test(saved) ? saved : 'signal');
})();

// ---------------------------------------------------------------- geometry of the film
const stage = doc.getElementById('stage'), reel = doc.getElementById('reel');
const scenes = [...doc.querySelectorAll('[data-scene]')];
const NCH = scenes.length;
let vh = 800, vw = 400, bounds = [], total = 1, enabled = false, compact = false, restY = [];

function measure() {
  vh = (stage && stage.clientHeight) || window.innerHeight; vw = window.innerWidth; compact = vw < 900;
  bounds = [0]; LEN.forEach((l, i) => bounds.push(bounds[i] + l * vh));
  total = bounds[NCH];
  restY = scenes.map((_, i) => (i === 0 ? 0 : bounds[i] + (LEN[i] * vh) / 2));
  if (enabled) reel.style.setProperty('--reel-h', Math.round(total + vh) + 'px');
}
// the film position for a scroll position
function filmPos(Y) {
  let f = 0; const tz = CUT * vh;
  for (let i = 1; i < NCH; i++) f += smooth((Y - (bounds[i] - tz / 2)) / tz);
  return f;
}
function holdOf(Y, i) {          // 0..1 progress through the resting part of chapter i
  const tz = CUT * vh, a = (i === 0 ? 0 : bounds[i] + tz / 2), b = bounds[i + 1] - (i === NCH - 1 ? 0 : tz / 2);
  return clamp01((Y - a) / Math.max(1, b - a));
}
ctx.geo = () => ({ bounds: bounds.slice(), rest: restY.slice(), vh, total, cut: CUT * vh, n: NCH });
ctx.goTo = (i, smoothly = true) => {
  i = Math.max(0, Math.min(NCH - 1, i));
  window.scrollTo({ top: restY[i], behavior: smoothly && !reduced ? 'smooth' : 'instant' });
};

// ---------------------------------------------------------------- headline words (the "Versatz" cut, per word)
function splitTitle(h) {
  if (h.dataset.split) return; h.dataset.split = '1';
  const words = h.textContent.trim().split(/\s+/);
  h.setAttribute('aria-label', words.join(' ')); h.textContent = '';
  words.forEach((w, i) => {
    const s = doc.createElement('span'); s.className = 'w'; s.setAttribute('aria-hidden', 'true'); s.style.setProperty('--i', String(i));
    const lo = doc.createElement('span'); lo.className = 'lo'; lo.textContent = w;
    const hi = doc.createElement('span'); hi.className = 'hi'; hi.textContent = w;
    s.append(lo, hi); h.appendChild(s);
  });
}

// ---------------------------------------------------------------- HUD: timecode + chapter dots on one timeline
const hud = {};
function buildHud() {
  const d = doc.createElement('div'); d.className = 'hud mono';
  d.innerHTML = '<div class="hud-top" aria-hidden="true"><span class="hud-tc">00:00:00</span><span class="hud-name"></span></div><nav class="hud-bar" aria-label="Kapitel"></nav>';
  const bar = d.querySelector('.hud-bar');
  hud.segs = scenes.map((s, i) => {
    const b = doc.createElement('button'); b.type = 'button'; b.className = 'hud-seg';
    b.setAttribute('aria-label', `Kapitel ${i + 1} von ${NCH}: ${s.dataset.name}`); b.title = s.dataset.name;
    b.innerHTML = '<i></i>';
    b.addEventListener('click', () => { ctx.goTo(i); ctx.vibrate(6); ctx.sound.tick(); });
    bar.appendChild(b); return b;
  });
  stage.appendChild(d); hud.el = d; hud.tc = d.querySelector('.hud-tc'); hud.name = d.querySelector('.hud-name');
}
const pad = (n) => String(n).padStart(2, '0');
function hudUpdate(P, f) {
  const frames = Math.round(P * FILM_SECONDS * 24), sec = Math.floor(frames / 24);
  const tc = `${pad(Math.floor(sec / 60))}:${pad(sec % 60)}:${pad(frames % 24)}`;
  if (hud.tcv !== tc) { hud.tcv = tc; hud.tc.textContent = tc; }
  const k = Math.round(f), name = `${pad(k + 1)} / ${pad(NCH)} · ${scenes[k].dataset.name}`;
  if (hud.namev !== name) { hud.namev = name; hud.name.textContent = name; }
  hud.segs.forEach((b, i) => {
    const s = clamp01(P * NCH - i).toFixed(3);
    if (b.__s !== s) { b.__s = s; b.style.setProperty('--s', s); }
    const reached = f >= i - 0.02, cur = i === k;
    if (b.__r !== reached) { b.__r = reached; b.classList.toggle('is-reached', reached); }
    if (b.__c !== cur) { b.__c = cur; if (cur) b.setAttribute('aria-current', 'step'); else b.removeAttribute('aria-current'); }
  });
}

// ---------------------------------------------------------------- cut effects on a 2D canvas (only drawn while a cut runs)
const fx = { c: null, g: null, w: 0, h: 0, sig: '#FF5A1F', txt: '#ECE9E2', bg: '#0C0D0F', seeds: [] };
function buildFx() {
  const host = stage.querySelector('.fx'); fx.c = doc.createElement('canvas'); host.appendChild(fx.c); fx.g = fx.c.getContext('2d');
  let s = 11; const r = () => (s = (s * 16807) % 2147483647) / 2147483647;
  for (let i = 0; i < 110; i++) fx.seeds.push([r() * 6.2832, 0.1 + r() * 0.35, 0.25 + r() * 0.75, r()]);
  fx.refresh();
}
fx.refresh = () => { const cs = getComputedStyle(root); fx.sig = cs.getPropertyValue('--signal').trim() || '#FF5A1F'; fx.txt = cs.getPropertyValue('--text').trim() || '#ECE9E2'; fx.bg = cs.getPropertyValue('--bg').trim() || '#0C0D0F'; };
function fxResize() { if (!fx.c) return; const dpr = Math.min(devicePixelRatio || 1, compact ? 1.25 : 1.5); fx.w = Math.round(innerWidth * dpr); fx.h = Math.round(innerHeight * dpr); fx.c.width = fx.w; fx.c.height = fx.h; }
let fxActive = false;
function drawFx(i, tau, dir) {
  const g = fx.g; if (!g) return;
  if (tau <= 0.001 || tau >= 0.999) { if (fxActive) { g.clearRect(0, 0, fx.w, fx.h); fxActive = false; } return; }
  fxActive = true;
  const W = fx.w, H = fx.h, cx = W / 2, cy = H * 0.48, R = Math.hypot(W, H) / 2, bell = Math.sin(tau * Math.PI), kind = CUTS[i] || 'speed';
  g.clearRect(0, 0, W, H);
  if (kind === 'speed') {
    g.lineCap = 'butt';
    for (const [a, r0, len, k] of fx.seeds) {
      const inner = R * (0.12 + r0 * 0.9 + (1 - bell) * 0.2) , outer = inner + R * len * 0.9 * bell;
      g.strokeStyle = k > 0.8 ? fx.sig : fx.txt; g.globalAlpha = bell * (0.18 + 0.5 * len); g.lineWidth = (k > 0.8 ? 2.2 : 1.2) * (H / 900 + 0.3);
      g.beginPath(); g.moveTo(cx + Math.cos(a) * inner, cy + Math.sin(a) * inner); g.lineTo(cx + Math.cos(a) * outer, cy + Math.sin(a) * outer); g.stroke();
    }
  } else if (kind === 'wipe') {
    const skew = H * 0.35, pos = (dir > 0 ? tau : 1 - tau) * (W + skew * 2) - skew, s = dir > 0 ? 1 : -1;
    g.fillStyle = fx.bg;
    for (let b = 0; b < 5; b++) {
      const w = (b + 1) * W * 0.05 * s, a = 0.34 * (1 - b / 5) * bell * 1.6;
      g.globalAlpha = Math.min(0.5, a); g.beginPath(); g.moveTo(pos, 0); g.lineTo(pos + skew, H); g.lineTo(pos + skew - w, H); g.lineTo(pos - w, 0); g.closePath(); g.fill();
    }
    g.globalAlpha = Math.min(1, bell * 2.5); g.strokeStyle = fx.sig; g.lineWidth = 3 * (H / 900 + 0.3);
    g.beginPath(); g.moveTo(pos, 0); g.lineTo(pos + skew, H); g.stroke();
    g.globalAlpha = Math.min(1, bell * 2.5) * 0.5; g.strokeStyle = fx.txt; g.lineWidth = 1; g.beginPath(); g.moveTo(pos - 14 * s, 0); g.lineTo(pos + skew - 14 * s, H); g.stroke();
  } else {
    const r1 = tau * R * 1.15, r2 = Math.max(0, tau - 0.12) * R * 1.15;
    g.strokeStyle = fx.sig; g.globalAlpha = Math.min(1, (1 - tau) * 1.6); g.lineWidth = 4 * (H / 900 + 0.3); g.beginPath(); g.arc(cx, cy, r1, 0, 6.2832); g.stroke();
    g.strokeStyle = fx.txt; g.globalAlpha = (1 - tau) * 0.45; g.lineWidth = 1.2; g.beginPath(); g.arc(cx, cy, r2, 0, 6.2832); g.stroke();
  }
  g.globalAlpha = 1;
}

// ---------------------------------------------------------------- per frame
let ys = 0, last = performance.now(), px = 0, py = 0, tpx = 0, tpy = 0, lastY = 0, speed = 0, f = 0, lastIdx = -1, live = -1;
const drag = { x: 0, y: 0, on: false };
const state = { f: 0 };
let active = true;

function frame(now) {
  requestAnimationFrame(frame);
  const dt = Math.min(0.1, (now - last) / 1000); last = now;
  runTweens(now);
  const Y = window.scrollY;
  ys += (Y - ys) * (1 - Math.exp(-dt * 16)); if (Math.abs(Y - ys) < 0.3) ys = Y;
  speed += (clamp01(Math.abs(Y - lastY) / (vh * 0.05)) - speed) * 0.1; lastY = Y;
  px += (tpx - px) * 0.05; py += (tpy - py) * 0.05;
  const past = Y > total - 1 + vh * 0.9;
  root.classList.toggle('past-film', past);

  f = filmPos(ys); state.f = f;
  const k = Math.round(f);
  if (k !== ctx.index) { ctx.index = k; if (lastIdx >= 0) { ctx.vibrate(6); ctx.sound.cut(); } lastIdx = k; doc.dispatchEvent(new CustomEvent('vx-chapter', { detail: k })); }

  // scenes: visibility and the two numbers --e / --x
  for (let i = 0; i < NCH; i++) {
    const d = f - i, isLive = Math.abs(d) < 1;
    const el = scenes[i];
    if (isLive !== el.__live) { el.__live = isLive; el.classList.toggle('is-live', isLive); if (isLive) el.removeAttribute('inert'); else el.setAttribute('inert', ''); }
    if (!isLive) continue;
    const e = d < 0 ? 1 + d : 1, x = d > 0 ? d : 0;
    const es = e.toFixed(4), xs = x.toFixed(4);
    if (el.__e !== es) { el.__e = es; el.style.setProperty('--e', es); }
    if (el.__x !== xs) { el.__x = xs; el.style.setProperty('--x', xs); }
  }
  // the cut effect
  { const i = Math.min(NCH - 2, Math.floor(f)), tau = f - i; drawFx(i, f >= NCH - 1 ? 0 : tau, i % 2 ? -1 : 1); }

  hudUpdate(clamp01(ys / Math.max(1, total)), f);

  if (ctx.scene && active) {
    const hold = holdOf(ys, k);
    // where the 3D sits on the screen: desktop copy left / widget right, phone copy top / widget bottom
    const sx = compact ? 0 : (k === 0 ? 0 : 0.17), sy = compact ? (k === 0 ? 0.1 : 0.12) : (k === 0 ? 0.14 : (k === 4 ? -0.1 : 0));
    ctx.scene.frame({ now, dt: dt * 1000, f, hold, time: now / 1000, px, py, speed, shiftX: sx, shiftY: sy, drag, charge: ctx.heroCharge, extra: ctx.extra, dim: k === 0 ? 1 : 0.92, still: POSTER, igOverride: POSTER ? 3.4 : null });
  }
}

// ---------------------------------------------------------------- input: tap = sparks, hold = charge, drag = tilt, swipe = chapters
const cvEl = () => doc.getElementById('film-canvas');
const cvW = () => (cvEl() && cvEl().clientWidth) || innerWidth, cvH = () => (cvEl() && cvEl().clientHeight) || innerHeight;
const NX = (x) => (x / cvW()) * 2 - 1, NY = (y) => -((y / cvH()) * 2 - 1);
let down = null, lastInput = 0;
function isBackground(t) { return t === stage || (t && t.classList && (t.classList.contains('scene') || t.classList.contains('scene-in') || t.classList.contains('copy') || t.classList.contains('fx'))); }
function onDown(e) {
  if (e.button > 0) return;
  lastInput = performance.now();
  const bg = isBackground(e.target);
  const noSwipe = !!(e.target.closest && e.target.closest('.lab-canvas, input, textarea, select'));
  down = { id: e.pointerId, x: e.clientX, y: e.clientY, t: performance.now(), moved: false, bg, noSwipe, type: e.pointerType, charging: false };
}
function onMove(e) {
  tpx = (e.clientX / innerWidth - 0.5) * 2; tpy = (e.clientY / innerHeight - 0.5) * 2;
  if (!down || e.pointerId !== down.id) return;
  const dx = e.clientX - down.x, dy = e.clientY - down.y;
  if (Math.hypot(dx, dy) > 10) down.moved = true;
  if (down.bg && ctx.index === 0 && down.moved) {
    drag.on = true; drag.x = Math.max(-1, Math.min(1, dx / (innerWidth * 0.35))); drag.y = Math.max(-1, Math.min(1, dy / (innerHeight * 0.35)));
    if (ctx.heroCharge > 0 && ctx.heroCharge < 0.5) ctx.heroCharge = 0;
  }
}
function onUp(e) {
  if (!down || e.pointerId !== down.id) return;
  const d = down; down = null; lastInput = performance.now();
  const dx = e.clientX - d.x, dy = e.clientY - d.y, dtm = performance.now() - d.t;
  const wasDrag = drag.on; drag.on = false; drag.x = 0; drag.y = 0;
  // swipe left / right (touch and pen): next / previous chapter
  if ((d.type === 'touch' || d.type === 'pen') && !d.noSwipe && Math.abs(dx) > 56 && Math.abs(dx) > Math.abs(dy) * 1.5 && dtm < 800 && (!wasDrag || Math.abs(dx) / dtm > 0.45)) {
    ctx.goTo(ctx.index + (dx < 0 ? 1 : -1)); ctx.vibrate(8); return;
  }
  if (!d.bg || !ctx.scene) { ctx.heroCharge = 0; return; }
  const nx = NX(e.clientX), ny = NY(e.clientY);
  if (!d.moved && dtm < 330) { ctx.scene.burst(nx, ny, 1); ctx.scene.shock(nx, ny, 0.6); ctx.vibrate(10); ctx.sound.tick(); }
  else if (!d.moved && ctx.heroCharge > 0.2) { const c = ctx.heroCharge; ctx.scene.burst(nx, ny, 1.6 + c); ctx.scene.shock(nx, ny, 1 + c); ctx.scene.pulse(c); ctx.vibrate([12, 40, 24]); ctx.sound.boom(); }
  ctx.anim(ctx, 'heroCharge', 0, 280);
}
function chargeTick() {
  // holding on the background: the charge grows (hero: the wordmark glows and trembles)
  if (down && down.bg && !down.moved && performance.now() - down.t > 220 && ctx.index === 0) { if (!down.charging) { down.charging = true; ctx.vibrate(6); } ctx.heroCharge = clamp01((performance.now() - down.t - 220) / 1100); }
}
setInterval(chargeTick, 33);

function onKey(e) {
  if (e.altKey || e.ctrlKey || e.metaKey) return;
  const t = e.target;
  if (t && t.closest && t.closest('input, textarea, select, [role="slider"]')) return;
  lastInput = performance.now();
  if (e.key === 'ArrowRight') { ctx.goTo(ctx.index + 1); e.preventDefault(); }
  else if (e.key === 'ArrowLeft') { ctx.goTo(ctx.index - 1); e.preventDefault(); }
  else if (e.key === 'Home') { ctx.goTo(0); e.preventDefault(); }
  else if (e.key === 'End') { ctx.goTo(NCH - 1); e.preventDefault(); }
}

// after the viewer lets go mid-cut, the film finishes the cut (the nearest chapter) instead of hanging between two shots
let settleTimer = 0;
function onScroll() {
  clearTimeout(settleTimer);
  settleTimer = setTimeout(() => {
    if (down || performance.now() - lastInput > 1600) return;
    const fr = f - Math.floor(f);
    if (fr > 0.04 && fr < 0.96 && f < NCH - 1) ctx.goTo(Math.round(f));
  }, 170);
}

// ---------------------------------------------------------------- boot
async function boot() {
  await loadStats();
  ctx.setAccent(root.getAttribute('data-accent') || 'signal', { persist: false });
  const sb = doc.getElementById('film-sound');
  const widgets = initWidgets(ctx);
  if (reduced && !POSTER) { if (sb) sb.hidden = true; return; }          // reduced motion: the plain page, the poster, no camera

  enabled = true; ctx.film = true; window.__veloxFilm = ctx;
  root.classList.add('film');
  if (POSTER) root.classList.add('poster-mode');
  scenes.forEach((s) => { const h = s.querySelector('.ttl'); if (h) splitTitle(h); });
  buildHud(); buildFx(); measure(); fxResize();
  scenes.forEach((s, i) => { if (i > 0) { s.setAttribute('inert', ''); s.__live = false; } });
  const place = () => { const h = decodeURIComponent(location.hash.slice(1)); const i = scenes.findIndex((s) => s.id === h); if (i > 0) window.scrollTo({ top: restY[i], behavior: 'instant' }); ys = window.scrollY; };
  place();
  addEventListener('hashchange', () => { const h = decodeURIComponent(location.hash.slice(1)); const i = scenes.findIndex((s) => s.id === h); if (i >= 0) ctx.goTo(i); });
  doc.addEventListener('click', (e) => { const a = e.target.closest && e.target.closest('a[href^="#"]'); if (!a) return; const i = scenes.findIndex((s) => '#' + s.id === a.getAttribute('href')); if (i >= 0) { e.preventDefault(); ctx.goTo(i); } });
  addEventListener('resize', () => { measure(); fxResize(); if (ctx.scene) ctx.scene.resize(cvW(), cvH(), devicePixelRatio); });
  addEventListener('scroll', onScroll, { passive: true });
  doc.addEventListener('pointerdown', onDown, { passive: true });
  doc.addEventListener('pointermove', onMove, { passive: true });
  doc.addEventListener('pointerup', onUp, { passive: true });
  doc.addEventListener('pointercancel', () => { down = null; drag.on = false; drag.x = 0; drag.y = 0; ctx.anim(ctx, 'heroCharge', 0, 200); }, { passive: true });
  doc.addEventListener('keydown', onKey);
  doc.addEventListener('visibilitychange', () => { active = !doc.hidden; });
  new MutationObserver(() => { fx.refresh(); if (ctx.scene) ctx.scene.applyColors(); }).observe(root, { attributes: true, attributeFilter: ['data-accent', 'data-theme'] });
  requestAnimationFrame(frame);

  // sound toggle (off by default)
  if (sb) sb.addEventListener('click', () => {
    const on = !ctx.sound.on; ctx.sound.on = on; sb.dataset.on = String(on); sb.setAttribute('aria-pressed', String(on));
    sb.setAttribute('aria-label', on ? 'Ton ausschalten' : 'Ton einschalten'); sb.title = on ? 'Ton (an)' : 'Ton (aus)';
    if (on) { ctx.sound.ignition(); if (ctx.scene && ctx.index === 0) ctx.scene.ignite(performance.now() / 1000); ctx.vibrate(10); }
  });

  // WebGL (lazy: the module and three.js load after the page is interactive)
  const canvas = doc.createElement('canvas'); canvas.id = 'film-canvas'; canvas.setAttribute('aria-hidden', 'true'); doc.body.prepend(canvas);
  let gl = false; try { const c = doc.createElement('canvas'); gl = !!(c.getContext('webgl2') || c.getContext('webgl')); } catch (e) { gl = false; }
  if (!gl) { root.classList.add('no-gl'); return; }
  const start = async () => {
    try {
      const mod = await import('./scene.js');
      ctx.scene = await mod.createScene({ canvas, mobile: compact || matchMedia('(pointer: coarse)').matches, themes: ctx.stats ? ctx.stats.themes : [], still: POSTER });
      ctx.scene.resize(cvW(), cvH(), devicePixelRatio);
      ctx.scene.ignite(performance.now() / 1000);
      root.classList.add('gl-ready'); window.__velox3d = ctx.scene; window.__veloxFilm = ctx;
      ctx.scene.applyColors(true);
      for (const w of widgets) if (w && w.sceneReady) w.sceneReady(ctx.scene);
      if (POSTER) window.__posterReady = true;
    } catch (e) { console.warn('VELOX scene could not start', e); root.classList.add('no-gl'); }
  };
  if (POSTER) start(); else if ('requestIdleCallback' in window) requestIdleCallback(start, { timeout: 800 }); else setTimeout(start, 200);
  window.__veloxFilm = ctx; ctx.state = state; ctx.drag = drag;
}
boot();
