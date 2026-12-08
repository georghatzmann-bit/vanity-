// VELOX film engine: scroll-driven chapters, kinetic type, the WebGL scene and the small interactive bits.
// Progressive enhancement: this file only ever ADDS (html.film / html.pinned). Without it - or with reduced
// motion, or without WebGL - the page is plain readable HTML. No requests except same-origin files.
const doc = document, root = doc.documentElement;
const cfg = window.VELOX_SITE || {};
const q = new URLSearchParams(location.search);
const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
const POSTER = q.has('poster');
const clamp01 = (x) => Math.min(1, Math.max(0, x));
const smooth = (x) => { x = clamp01(x); return x * x * (3 - 2 * x); };
const easeOut = (x) => 1 - Math.pow(1 - clamp01(x), 3);
const store = (k, v) => { try { if (v === undefined) return localStorage.getItem(k); localStorage.setItem(k, v); } catch (e) { /* blocked */ } return null; };

// ---------------------------------------------------------------- stats (real numbers from data/, via tools/build-stats.mjs)
let stats = null;
async function loadStats() {
  try { stats = await (await fetch('assets/data/stats.json')).json(); } catch (e) { stats = null; }
  if (!stats) return;
  const get = (p) => p.split('.').reduce((o, k) => (o == null ? o : o[k]), stats);
  const map = { tweaks: 'catalog.tweaks', detweak: 'catalog.detweak', safe: 'catalog.risk.safe', moderate: 'catalog.risk.moderate', risky: 'catalog.risk.risky', cleanup: 'catalog.cleanup', repair: 'catalog.repair', games: 'tuner.games' };
  doc.querySelectorAll('[data-count],[data-stat]').forEach((el) => {
    const key = el.getAttribute('data-count');
    let v;
    if (key === 'presets') v = stats.catalog.bases + stats.catalog.addons;
    else if (key === 'themes') v = stats.themes.length;
    else v = get(map[key] || el.getAttribute('data-stat') || '');
    if (typeof v === 'number') el.setAttribute('data-final', String(v));
  });
}

// ---------------------------------------------------------------- accent colours (the page demos the app's themes)
const ACCENT_KEY = 'velox.site.accent';
let userAccent = 'signal';
function setAccent(id, persist) {
  root.setAttribute('data-accent', id);
  if (persist) { userAccent = id; store(ACCENT_KEY, id); }
  if (scene) requestAnimationFrame(() => scene.applyColors());
  doc.querySelectorAll('.swatch').forEach((b) => b.setAttribute('aria-pressed', b.dataset.id === id ? 'true' : 'false'));
  const t = stats && stats.themes.find((x) => x.id === id);
  doc.querySelectorAll('[data-theme-name]').forEach((e) => { e.textContent = t ? t.name : id; });
  const layer = doc.querySelector('#farben .shot-img');
  if (layer && stats && stats.themes.some((x) => x.id === id)) { layer.srcset = ''; layer.src = `assets/img/app/theme-${id}-760.webp`; }
}
(function initAccent() {
  const saved = store(ACCENT_KEY);
  if (saved && /^[a-z]+$/.test(saved)) { userAccent = saved; root.setAttribute('data-accent', saved); }
  else root.setAttribute('data-accent', 'signal');
})();

// ---------------------------------------------------------------- state
const heroEl = doc.querySelector('.film-hero');
const secs = [heroEl, doc.getElementById('prolog'), ...doc.querySelectorAll('#funktionen .chapter')].filter(Boolean);
const NAMES = ['', '', 'tuner', 'lab', 'doktor', 'assistent', 'pakete', 'farben', 'reinigung', 'bios', 'sicherungen'];
const ORDER = {}; secs.forEach((s, i) => { if (NAMES[i]) ORDER[NAMES[i]] = i; });
let scene = null, compact = false, enabled = false, vh = 800, S = [];

function splitWords(el) {
  if (el.dataset.split) return;
  el.dataset.split = '1';
  const text = el.textContent.trim().split(/\s+/);
  el.setAttribute('aria-label', text.join(' '));
  el.textContent = '';
  text.forEach((w, i) => { const s = doc.createElement('span'); s.className = 'w'; s.setAttribute('aria-hidden', 'true'); s.style.setProperty('--i', i); s.textContent = w; el.appendChild(s); });
  el.style.setProperty('--n', text.length);
}
function splitCut(h) {
  if (h.dataset.split) return;
  h.dataset.split = '1';
  const t = h.textContent;
  h.setAttribute('aria-label', t);
  h.innerHTML = '';
  const lo = doc.createElement('span'); lo.className = 'cut-lo'; lo.textContent = t; lo.setAttribute('aria-hidden', 'true');
  const hi = doc.createElement('span'); hi.className = 'cut-hi'; hi.textContent = t; hi.setAttribute('aria-hidden', 'true');
  h.append(lo, hi);
}

function measure() {
  vh = window.innerHeight;
  compact = window.innerWidth < 900;
  root.classList.toggle('pinned', enabled && !compact);
  secs.forEach((s) => {
    const len = +s.dataset.len || 200;
    s.style.setProperty('--len', len);
    if (enabled && !compact) s.style.height = '';       // CSS (html.pinned) sets the length
  });
  const y0 = window.scrollY;
  S = secs.map((el, k) => {
    const r = el.getBoundingClientRect(), top = r.top + y0, h = r.height;
    const pinned = enabled && !compact;
    const a = pinned ? top : (k === 0 ? 0 : top - vh * 0.3);
    const b = pinned ? top + h - vh : top + h - vh * 0.7;
    return { el, k, top, h, a, b: Math.max(b, a + 1), items: [...el.querySelectorAll('[data-r]')].map((e) => { const [x, y] = e.dataset.r.split(',').map(Number); return { e, x, y: Math.max(y, x + 0.001), last: -1 }; }) };
  });
}

// ---------------------------------------------------------------- per-frame
let ys = window.scrollY, last = performance.now(), px = 0, py = 0, tpx = 0, tpy = 0, lastY = ys, speed = 0;
let active = false, ignited = false, userBuilder = false;
const hud = {};
function buildHud() {
  const d = doc.createElement('div'); d.className = 'hud mono'; d.setAttribute('aria-hidden', 'true');
  d.innerHTML = '<span class="hud-tc"></span><span class="hud-name"></span><span class="hud-track"><span class="hud-fill"></span></span>';
  doc.body.appendChild(d);
  hud.el = d; hud.tc = d.querySelector('.hud-tc'); hud.name = d.querySelector('.hud-name'); hud.fill = d.querySelector('.hud-fill');
}
const TITLES = ['Zündung', 'Prolog', 'KI-Spiel-Tuner', 'Gaming Lab', 'PC-Doktor', 'Frag VELOX', 'Pakete', 'Farben', 'Reinigung', 'BIOS', 'Alles zurück'];

function setVar(el, name, v) { const s = v.toFixed(4); if (el.__v && el.__v[name] === s) return; (el.__v = el.__v || {})[name] = s; el.style.setProperty(name, s); }

function frame(now) {
  requestAnimationFrame(frame);
  const dt = Math.min(0.1, (now - last) / 1000); last = now;
  const Y = window.scrollY;
  ys += (Y - ys) * (1 - Math.exp(-dt * 11));
  speed += (clamp01(Math.abs(Y - lastY) / (vh * 0.06)) - speed) * 0.1; lastY = Y;
  px += (tpx - px) * 0.05; py += (tpy - py) * 0.05;
  if (!S.length) return;
  const inFilm = Y < S[S.length - 1].top + S[S.length - 1].h && Y + vh > 0;
  root.classList.toggle('in-film', inFilm);
  root.classList.toggle('past-film', !inFilm);
  if (!inFilm && !POSTER) return;

  // which station are we at
  let k = 0, s = 0;
  const pinned = root.classList.contains('pinned');
  for (let i = 0; i < S.length; i++) {
    if (ys >= S[i].a) k = i;
  }
  const cur = S[k], nxt = S[k + 1];
  if (ys > cur.b && nxt) s = clamp01((ys - cur.b) / Math.max(1, nxt.a - cur.b));
  else if (!nxt && ys > cur.b) s = 0;
  const tOf = (x) => clamp01((ys - x.a) / (x.b - x.a));
  const t = tOf(cur);

  // DOM progress
  for (let i = Math.max(0, k - 1); i <= Math.min(S.length - 1, k + 1); i++) {
    const sec = S[i], ti = i === k ? t : (i < k ? 1 : 0);
    setVar(sec.el, '--t', ti);
    for (const it of sec.items) {
      let r;
      if (pinned) r = easeOut((ti - it.x) / (it.y - it.x));
      else { const rc = it.e.getBoundingClientRect(); r = easeOut((vh * 0.92 - rc.top) / (vh * 0.3)); }
      setVar(it.e, '--r', r);
    }
    if (pinned && i !== 0 && i !== 1) {
      const el = sec.el, det = el.querySelector('.ch-detail'), ttl = el.querySelector('.ch-title');
      if (det) det.classList.toggle('is-off', ti < 0.29);
      if (ttl) ttl.classList.toggle('is-off', ti > 0.36);
      const steps = el.querySelectorAll('.step'), n = steps.length;
      const idx = n ? Math.min(n - 1, Math.max(0, Math.floor((ti - 0.34) / 0.62 * n))) : 0;
      if (el.__idx !== idx) {
        el.__idx = idx;
        steps.forEach((st, j) => st.classList.toggle('is-on', j === idx));
        el.querySelectorAll('.shot-layer').forEach((l) => l.classList.toggle('is-on', (l.dataset.for || '').split(',').includes(String(idx))));
        el.dispatchEvent(new CustomEvent('vx-step', { detail: idx }));
      }
      const body = el.querySelector('.win-body');
      if (body) setVar(body, '--zs', 1 + 0.1 * smooth((ti - 0.4) / 0.6));
      el.__t = ti;
      chapterHooks(el, ti);
    }
  }
  if (!pinned) for (const sec of S) { if (sec.k > 1) { sec.el.__t = 0.6; } }
  hudUpdate(Y, k, s, t);
  if (!pinned && !frame.once) { frame.once = true; drawChart(1); doc.querySelectorAll('.areas li').forEach((li) => li.style.setProperty('--ai', 1)); }

  // the scene
  if (scene && (active || POSTER)) {
    const name = NAMES[k], focusOf = (tt) => 1 - smooth((tt - 0.22) / 0.2);
    const focus = {}; for (const n in ORDER) focus[n] = ORDER[n] === k ? (pinned ? focusOf(t) : -0.5) : 1;
    const shiftX = pinned && ORDER.tuner <= k && k < S.length - 0 && NAMES[k] ? (secs[k].classList.contains('flip') ? 1 : -1) * 0.14 * smooth((t - 0.26) / 0.2) : 0;
    const shiftY = k === 0 && s === 0 ? 0.17 * (1 - smooth((t - 0.3) * 2.5)) : 0;
    scene.frame({ now, dt: dt * 1000, k, t: k === 0 ? t : (pinned ? t : 0.6), s, px, py, shiftX, shiftY, order: ORDER, sides: {}, focus, speed, extra: { farben: { theme: themeIdx } }, time: now / 1000, still: POSTER, igOverride: POSTER ? 3.4 : null });
  }
}

// ---------------------------------------------------------------- per-chapter behaviour
let themeIdx = 0, themeAuto = false;
function chapterHooks(el, t) {
  const id = el.id;
  if (id === 'doktor') el.querySelectorAll('.areas li').forEach((li, i) => li.style.setProperty('--ai', t > 0.34 + i * 0.07 ? 1 : 0));
  if (id === 'lab') drawChart(clamp01((t - 0.34) / 0.4));
  if (id === 'pakete' && !userBuilder) autoBuilder(t);
  if (id === 'farben') {
    if (t > 0.3 && t < 1) {
      const i = Math.min(stats ? stats.themes.length - 1 : 0, Math.floor(clamp01((t - 0.32) / 0.6) * (stats ? stats.themes.length : 1)));
      if (stats && !el.__chosen && (i !== themeIdx || !themeAuto)) { themeIdx = i; themeAuto = true; setAccent(stats.themes[i].id, false); }
    } else if (themeAuto && !el.__chosen) { themeAuto = false; setAccent(userAccent, false); }
  }
}

// frame-time example curve (decorative; the caption says so)
const chart = { c: null, g: null, pts: null };
function drawChart(p) {
  if (!chart.c) {
    chart.c = doc.querySelector('.lab-chart'); if (!chart.c) return;
    chart.g = chart.c.getContext('2d');
    chart.pts = []; let seed = 7; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
    for (let i = 0; i < 160; i++) chart.pts.push(7 + Math.sin(i * 0.31) * 0.8 + rnd() * 1.4 + (rnd() > 0.965 ? 3 + rnd() * 6 : 0));
  }
  if (chart.p === p.toFixed(3) && chart.col === root.getAttribute('data-accent')) return;
  chart.p = p.toFixed(3); chart.col = root.getAttribute('data-accent');
  const g = chart.g, W = chart.c.width, H = chart.c.height, cs = getComputedStyle(root);
  g.clearRect(0, 0, W, H);
  g.strokeStyle = cs.getPropertyValue('--vx-line-2').trim() || '#45484F'; g.lineWidth = 1;
  for (let i = 1; i < 4; i++) { g.beginPath(); g.moveTo(0, (H / 4) * i + 0.5); g.lineTo(W, (H / 4) * i + 0.5); g.stroke(); }
  g.strokeStyle = cs.getPropertyValue('--vx-signal').trim() || '#FF5A1F'; g.lineWidth = 2; g.lineJoin = 'round';
  g.beginPath();
  const n = Math.max(2, Math.floor(chart.pts.length * p));
  for (let i = 0; i < n; i++) { const x = (i / (chart.pts.length - 1)) * W, y = H - (chart.pts[i] / 16) * (H - 10) - 4; if (i === 0) g.moveTo(x, y); else g.lineTo(x, y); }
  g.stroke();
}

// package builder (names and descriptions from data/presets.json via stats.json)
const INHERIT = { gaming: 'safe', competitive: 'gaming', laptop: 'safe' };
let bState = { base: 'safe', mods: new Set() };
function builderRender() {
  const b = doc.querySelector('[data-builder]'); if (!b || !stats) return;
  const nm = (id) => (stats.presets.find((p) => p.id === id) || {}).name || id;
  b.querySelectorAll('[data-base]').forEach((c) => c.setAttribute('aria-pressed', c.dataset.base === bState.base ? 'true' : 'false'));
  b.querySelectorAll('[data-mod]').forEach((c) => c.setAttribute('aria-pressed', bState.mods.has(c.dataset.mod) ? 'true' : 'false'));
  const chain = []; for (let i = bState.base; i; i = INHERIT[i]) chain.push(nm(i));
  const mods = [...bState.mods].map(nm);
  b.querySelector('.b-out').textContent = `${chain.length > 1 ? chain[0] + ' enthält alles aus ' + chain.slice(1).map((c) => '„' + c + '“').join(' und ') + '. ' : chain[0] + ' ist die Grundlage aller anderen Pakete. '}${mods.length ? 'Dazu: ' + mods.join(', ') + '. ' : 'Noch kein Modul gewählt. '}Was sich bei dir ändert, siehst du vor dem Anwenden.`;
}
function initBuilder() {
  const b = doc.querySelector('[data-builder]'); if (!b || !stats) return;
  const rows = b.querySelectorAll('.b-row');
  stats.presets.forEach((p) => {
    const c = doc.createElement('button'); c.type = 'button'; c.className = 'chip'; c.textContent = p.name; c.setAttribute('aria-pressed', 'false');
    if (p.type === 'base') { c.dataset.base = p.id; rows[0].appendChild(c); } else { c.dataset.mod = p.id; rows[1].appendChild(c); }
    c.addEventListener('click', () => { userBuilder = true; if (p.type === 'base') bState.base = p.id; else if (bState.mods.has(p.id)) bState.mods.delete(p.id); else bState.mods.add(p.id); builderRender(); });
  });
  builderRender();
}
function autoBuilder(t) {
  const order = ['privacy', 'fivem', 'polish', 'clean', 'streaming'];
  const n = Math.floor(clamp01((t - 0.4) / 0.5) * 4);
  const base = t > 0.34 ? (t > 0.46 ? 'competitive' : 'gaming') : 'safe';
  const mods = new Set(order.slice(0, n));
  if (base !== bState.base || mods.size !== bState.mods.size) { bState = { base, mods }; builderRender(); }
}
function initSwatches() {
  const w = doc.querySelector('[data-swatches]'); if (!w || !stats) return;
  stats.themes.forEach((t) => {
    const b = doc.createElement('button'); b.type = 'button'; b.className = 'swatch'; b.dataset.id = t.id;
    b.style.setProperty('--sw', t.accent); b.style.setProperty('--sw2', t.accent2);
    b.setAttribute('aria-label', `Farbthema ${t.name}: ${t.desc}`); b.setAttribute('aria-pressed', t.id === root.getAttribute('data-accent') ? 'true' : 'false'); b.title = `${t.name} – ${t.desc}`;
    b.addEventListener('click', () => { const ch = doc.getElementById('farben'); ch.__chosen = true; themeAuto = false; setAccent(t.id, true); themeIdx = stats.themes.indexOf(t); });
    w.appendChild(b);
  });
}

// ---------------------------------------------------------------- HUD
function hudUpdate(Y, k, s, t) {
  if (!hud.el) return;
  const total = S[S.length - 1].top + S[S.length - 1].h - vh;
  const p = clamp01(Y / Math.max(1, total));
  hud.fill.style.setProperty('--hp', p.toFixed(4));
  const secs24 = Math.floor(Y / 40), f = Math.floor((Y % 40) / 40 * 24);
  const pad = (n) => String(n).padStart(2, '0');
  hud.tc.textContent = `${pad(Math.floor(secs24 / 3600))}:${pad(Math.floor(secs24 / 60) % 60)}:${pad(secs24 % 60)}:${pad(f)}`;
  const name = `${pad(k + 1)} / ${pad(S.length)} · ${TITLES[Math.min(k + (s > 0.5 ? 1 : 0), TITLES.length - 1)]}`;
  if (hud.name.textContent !== name) hud.name.textContent = name;
}

// ---------------------------------------------------------------- counters
function initCounters() {
  const els = [...doc.querySelectorAll('[data-count][data-final]')];
  els.forEach((el) => { const v = +el.getAttribute('data-final'); if (String(v) !== el.textContent.trim()) el.textContent = String(v); });
  if (!enabled || !('IntersectionObserver' in window)) return;
  const io = new IntersectionObserver((es) => es.forEach((en) => {
    if (!en.isIntersecting) return; io.unobserve(en.target);
    const el = en.target, end = +el.getAttribute('data-final'), t0 = performance.now();
    const step = (n) => { const p = clamp01((n - t0) / 1100); el.textContent = String(Math.round(end * easeOut(p))); if (p < 1) requestAnimationFrame(step); else el.textContent = String(end); };
    requestAnimationFrame(step);
  }), { threshold: 0.6 });
  els.forEach((el) => io.observe(el));
}

// ---------------------------------------------------------------- sound (off by default; a tiny synthesised ignition)
let audio = null, soundOn = false;
function ignitionSound() {
  try {
    audio = audio || new (window.AudioContext || window.webkitAudioContext)();
    const a = audio, t0 = a.currentTime, out = a.createGain(); out.gain.value = 0.35; out.connect(a.destination);
    const boom = a.createOscillator(), bg = a.createGain(); boom.type = 'sine'; boom.frequency.setValueAtTime(110, t0 + 1.5); boom.frequency.exponentialRampToValueAtTime(38, t0 + 2.4);
    bg.gain.setValueAtTime(0, t0); bg.gain.setValueAtTime(0.9, t0 + 1.5); bg.gain.exponentialRampToValueAtTime(0.001, t0 + 2.6); boom.connect(bg).connect(out); boom.start(t0 + 1.5); boom.stop(t0 + 2.7);
    const rise = a.createOscillator(), rg = a.createGain(); rise.type = 'sawtooth'; rise.frequency.setValueAtTime(60, t0); rise.frequency.exponentialRampToValueAtTime(900, t0 + 1.5);
    rg.gain.setValueAtTime(0.0001, t0); rg.gain.exponentialRampToValueAtTime(0.08, t0 + 1.45); rg.gain.setValueAtTime(0.0001, t0 + 1.52); rise.connect(rg).connect(out); rise.start(t0); rise.stop(t0 + 1.6);
    const click = a.createOscillator(), cg = a.createGain(); click.type = 'square'; click.frequency.value = 1800; cg.gain.setValueAtTime(0.25, t0 + 1.5); cg.gain.exponentialRampToValueAtTime(0.001, t0 + 1.56); click.connect(cg).connect(out); click.start(t0 + 1.5); click.stop(t0 + 1.6);
  } catch (e) { /* no audio */ }
}

// ---------------------------------------------------------------- boot
async function boot() {
  await loadStats();
  initCounters(); initBuilder(); initSwatches();
  if (stats) setAccent(root.getAttribute('data-accent') || 'signal', false);
  doc.querySelectorAll('.kin').forEach(splitWords);
  const sb = doc.getElementById('film-sound'), rp = doc.getElementById('film-replay');
  if (reduced && !POSTER) { if (sb) sb.hidden = true; if (rp) rp.hidden = true; return; }   // reduced motion: static page, poster image, no camera, no scroll film

  enabled = true;
  root.classList.add('film');
  if (POSTER) root.classList.add('poster-mode');
  doc.querySelectorAll('h2.cut').forEach(splitCut);
  buildHud();
  measure();
  addEventListener('resize', () => { measure(); if (scene) scene.resize(innerWidth, innerHeight, devicePixelRatio); });
  if ('ResizeObserver' in window) new ResizeObserver(() => { const h = doc.body.scrollHeight; if (h !== boot.h) { boot.h = h; measure(); } }).observe(doc.body);
  addEventListener('pointermove', (e) => { tpx = (e.clientX / innerWidth - 0.5) * 2; tpy = (e.clientY / innerHeight - 0.5) * 2; const w = e.target.closest && e.target.closest('.stage3d'); if (w) { const r = w.getBoundingClientRect(), win = w.querySelector('.win'); win.style.setProperty('--ty', (((e.clientX - r.left) / r.width - 0.5) * 6).toFixed(2)); win.style.setProperty('--tx', (-((e.clientY - r.top) / r.height - 0.5) * 5).toFixed(2)); } }, { passive: true });
  if ('IntersectionObserver' in window) new IntersectionObserver((es) => { active = es.some((e) => e.isIntersecting) && !doc.hidden; }, { rootMargin: '10% 0px' }).observe(doc.getElementById('funktionen').parentNode);
  doc.addEventListener('visibilitychange', () => { active = active && !doc.hidden; });
  requestAnimationFrame(frame);

  // WebGL (lazy: the module and three.js load after the page is interactive)
  const canvas = doc.createElement('canvas'); canvas.id = 'film-canvas'; canvas.setAttribute('aria-hidden', 'true'); doc.body.prepend(canvas);
  let gl = false; try { const c = doc.createElement('canvas'); gl = !!(c.getContext('webgl2') || c.getContext('webgl')); } catch (e) { gl = false; }
  if (!gl) { root.classList.add('no-gl'); return; }
  const start = async () => {
    try {
      const mod = await import('./scene.js');
      scene = await mod.createScene({ canvas, mobile: compact, themes: stats ? stats.themes : [], still: POSTER });
      scene.resize(innerWidth, innerHeight, devicePixelRatio);
      scene.ignite(performance.now() / 1000);
      active = true; root.classList.add('gl-ready'); window.__velox3d = scene;
      if (stats) setAccent(root.getAttribute('data-accent'), false);
      if (POSTER) window.__posterReady = true;
    } catch (e) { console.warn('VELOX scene could not start', e); root.classList.add('no-gl'); }
  };
  if (POSTER) start(); else if ('requestIdleCallback' in window) requestIdleCallback(start, { timeout: 800 }); else setTimeout(start, 200);

  const replay = () => { if (scene) { scene.ignite(performance.now() / 1000); if (soundOn) ignitionSound(); } window.scrollTo({ top: 0, behavior: 'smooth' }); };
  if (rp) rp.addEventListener('click', replay);
  if (sb) sb.addEventListener('click', () => { soundOn = !soundOn; sb.dataset.on = String(soundOn); sb.setAttribute('aria-pressed', String(soundOn)); sb.textContent = soundOn ? 'Ton: an' : 'Ton: aus'; if (soundOn) { ignitionSound(); if (scene) scene.ignite(performance.now() / 1000); } });
}
boot();
