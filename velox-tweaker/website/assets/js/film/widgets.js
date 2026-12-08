// VELOX film - the small toys inside the chapters. Each one is tiny, works with mouse, touch and keyboard, and is honest:
// demos say "Demo", the curve says "Beispielkurve", the app windows are real screenshots from the test mode.
// They run in the film and in the plain page (reduced motion), because they only react to the viewer.
const clamp01 = (x) => Math.min(1, Math.max(0, x));

export function initWidgets(ctx) {
  const doc = ctx.doc, root = ctx.root;
  const $ = (sel, el = doc) => el.querySelector(sel);
  const $$ = (sel, el = doc) => [...el.querySelectorAll(sel)];
  const wait = (ms) => new Promise((r) => setTimeout(r, ctx.reduced ? 0 : ms));
  const centre = (el) => { const r = el.getBoundingClientRect(); return { x: r.left + r.width / 2, y: r.top + r.height / 2 }; };
  const spark = (el, power = 0.7) => {            // a little burst in the 3D world where a control sits
    if (!ctx.scene) return; const c = centre(el), w = doc.getElementById('film-canvas'), cw = w ? w.clientWidth : innerWidth, ch = w ? w.clientHeight : innerHeight;
    ctx.scene.burst((c.x / cw) * 2 - 1, -((c.y / ch) * 2 - 1), power);
  };
  const out = [];
  let screens = null;
  const screensP = fetch('assets/data/screens.json').then((r) => r.json()).then((j) => { screens = j.shots; }).catch(() => { screens = null; });

  // ------------------------------------------------------------ KI-Tuner: tap a game -> research -> plan -> before/after (demo)
  (function tuner() {
    const w = $('[data-widget="tuner"]'); if (!w) return;
    const chips = $$('.chip', w), steps = $$('[data-step]', w), bars = $$('[data-bar]', w);
    let token = 0;
    const reset = () => { steps.forEach((s) => { s.classList.remove('is-run', 'is-done'); $('[data-st]', s).textContent = '–'; }); bars.forEach((b) => b.style.setProperty('--bw', '0')); };
    async function start(chip) {
      const my = ++token;
      chips.forEach((c) => c.setAttribute('aria-pressed', c === chip ? 'true' : 'false'));
      reset(); spark(chip, 0.7); ctx.vibrate(10); ctx.sound.tick();
      for (let i = 0; i < steps.length; i++) {
        steps[i].classList.add('is-run'); $('[data-st]', steps[i]).textContent = 'läuft';
        await wait(i === 0 ? 1100 : 800); if (my !== token) return;
        steps[i].classList.remove('is-run'); steps[i].classList.add('is-done'); $('[data-st]', steps[i]).textContent = i === 2 ? 'Demo' : 'fertig';
        ctx.vibrate(6); ctx.sound.tone(700 + i * 160, 60, 0.07);
      }
      bars[0].style.setProperty('--bw', '1'); await wait(250); if (my !== token) return; bars[1].style.setProperty('--bw', '0.68');
      ctx.vibrate([8, 30, 14]); if (ctx.scene) ctx.scene.pulse(0.4);
    }
    chips.forEach((c) => c.addEventListener('click', () => start(c)));
    w.__start = start;
  })();

  // ------------------------------------------------------------ Gaming Lab: scrub a frame-time example curve
  (function lab() {
    const w = $('[data-widget="lab"]'); if (!w) return;
    const cv = $('.lab-canvas', w), read = $('[data-lab-read]', w), g = cv.getContext('2d');
    const pts = []; let seed = 7; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
    for (let i = 0; i < 180; i++) pts.push(6.5 + Math.sin(i * 0.23) * 0.9 + Math.sin(i * 0.07 + 1) * 0.7 + rnd() * 1.3 + ([34, 77, 121, 150].some((s) => Math.abs(i - s) < 2) ? 5 + rnd() * 4 : 0));
    const MAX = 16;
    const st = { pos: 0.5, reveal: 1 };
    function draw() {
      const cs = getComputedStyle(root), sig = cs.getPropertyValue('--signal').trim() || '#FF5A1F', ln = cs.getPropertyValue('--line-2').trim() || '#45484F', tx = cs.getPropertyValue('--text').trim() || '#ECE9E2', t3 = cs.getPropertyValue('--text-3').trim() || '#807D77';
      const W = cv.width, H = cv.height, dpr = W / Math.max(1, cv.clientWidth || 1), pad = 6 * dpr;
      g.clearRect(0, 0, W, H); g.lineWidth = 1; g.strokeStyle = ln; g.globalAlpha = 0.55;
      for (let i = 1; i < 4; i++) { g.beginPath(); g.moveTo(0, Math.round((H / 4) * i) + 0.5); g.lineTo(W, Math.round((H / 4) * i) + 0.5); g.stroke(); }
      g.globalAlpha = 1;
      const X = (i) => (i / (pts.length - 1)) * W, Y = (v) => H - (v / MAX) * (H - pad * 2) - pad;
      const n = Math.max(2, Math.floor(pts.length * st.reveal)), at = st.pos * (pts.length - 1);
      g.lineJoin = 'round';
      // the part after the playhead: dim
      g.strokeStyle = t3; g.globalAlpha = 0.55; g.lineWidth = 1.5 * dpr; g.beginPath();
      for (let i = 0; i < n; i++) { if (i === 0) g.moveTo(X(i), Y(pts[i])); else g.lineTo(X(i), Y(pts[i])); } g.stroke();
      // the part before it: bright, in the accent colour
      g.globalAlpha = 1; g.strokeStyle = sig; g.lineWidth = 2.4 * dpr; g.beginPath();
      for (let i = 0; i < Math.min(n, Math.floor(at) + 1); i++) { if (i === 0) g.moveTo(X(i), Y(pts[i])); else g.lineTo(X(i), Y(pts[i])); } g.stroke();
      // the playhead
      const px = st.pos * W, i0 = Math.min(pts.length - 1, Math.floor(at)), v = pts[i0];
      g.strokeStyle = tx; g.lineWidth = 1 * dpr; g.globalAlpha = 0.9; g.beginPath(); g.moveTo(px, 0); g.lineTo(px, H); g.stroke();
      g.globalAlpha = 1; g.fillStyle = sig; g.beginPath(); g.arc(px, Y(v), 5 * dpr, 0, 6.2832); g.fill();
      g.strokeStyle = tx; g.lineWidth = 2 * dpr; g.stroke();
      const spike = v > 11; read.textContent = spike ? 'Ruckler' : 'ruhig'; cv.setAttribute('aria-valuetext', read.textContent); cv.setAttribute('aria-valuenow', String(Math.round(st.pos * 100)));
    }
    function setPos(p, fromUser) { st.pos = clamp01(p); ctx.extra.scrub = st.pos; draw(); if (fromUser) { const spike = pts[Math.min(pts.length - 1, Math.floor(st.pos * (pts.length - 1)))] > 11; if (spike !== setPos.spike) { setPos.spike = spike; if (spike) { ctx.vibrate(12); ctx.sound.tone(180, 90, 0.1, 'square'); } else ctx.vibrate(4); } } }
    const fit = () => { const dpr = Math.min(devicePixelRatio || 1, 2), w0 = Math.max(200, Math.round(cv.clientWidth * dpr)); if (cv.width !== w0) { cv.width = w0; cv.height = Math.round(w0 * 300 / 760); draw(); } };
    if ('ResizeObserver' in window) new ResizeObserver(fit).observe(cv); fit();
    const posOf = (e) => { const r = cv.getBoundingClientRect(); return (e.clientX - r.left) / Math.max(1, r.width); };
    let dragging = false;
    cv.addEventListener('pointerdown', (e) => { dragging = true; try { cv.setPointerCapture(e.pointerId); } catch (er) { /* ignore */ } setPos(posOf(e), true); ctx.sound.tick(); });
    cv.addEventListener('pointermove', (e) => { if (dragging) setPos(posOf(e), true); });
    const end = () => { dragging = false; };
    cv.addEventListener('pointerup', end); cv.addEventListener('pointercancel', end); cv.addEventListener('lostpointercapture', end);
    cv.addEventListener('keydown', (e) => { const d = { ArrowLeft: -0.03, ArrowRight: 0.03, ArrowDown: -0.03, ArrowUp: 0.03, PageDown: -0.1, PageUp: 0.1 }[e.key]; if (d !== undefined) { setPos(st.pos + d, true); e.preventDefault(); e.stopPropagation(); } else if (e.key === 'Home') { setPos(0, true); e.preventDefault(); } else if (e.key === 'End') { setPos(1, true); e.preventDefault(); } });
    // the curve draws itself when the chapter comes in
    doc.addEventListener('vx-chapter', (e) => { if (e.detail === 2 && !ctx.reduced) { st.reveal = 0; ctx.anim(st, 'reveal', 1, 1100, (x) => 1 - Math.pow(1 - x, 3)); const t = () => { draw(); if (st.reveal < 1) requestAnimationFrame(t); }; t(); } });
    new MutationObserver(draw).observe(root, { attributes: true, attributeFilter: ['data-accent', 'data-theme'] });
    draw(); w.__st = st;
  })();

  // ------------------------------------------------------------ the app window: tap = next real screenshot, flying through the old one
  const devices = $$('.device').map((btn) => {
    const stageEl = $('.dev-stage', btn), nameEl = $('[data-dev-name]', btn), nEl = $('[data-dev-n]', btn);
    const themes = btn.dataset.set === 'themes';
    let ids = themes ? (ctx.stats ? ctx.stats.themes.map((t) => 'theme-' + t.id) : ['theme-signal']) : (btn.dataset.set || '').split(',').filter(Boolean);
    let idx = 0, busy = false; const imgs = {};
    const first = $('.dev-img', btn); imgs[0] = first;
    const info = (i) => {
      const id = ids[i]; const s = screens && screens[id];
      if (themes) { const t = ctx.stats && ctx.stats.themes[i]; return { src: `assets/img/app/${id}-760.webp`, alt: `VELOX in den Farben „${t ? t.name : id}“`, name: t ? t.name : id }; }
      return { src: s ? s.files[1] : first.getAttribute('src'), alt: s ? 'VELOX: ' + s.alt : '', name: s ? s.alt.replace(/^Gaming Lab: /, '') : id };
    };
    const make = (i) => { if (imgs[i]) return imgs[i]; const m = info(i), im = doc.createElement('img'); im.className = 'dev-img'; im.alt = m.alt; im.width = 760; im.height = 492; im.decoding = 'async'; im.src = m.src; stageEl.appendChild(im); imgs[i] = im; return im; };
    const api = {
      el: btn, get index() { return idx; }, get count() { return ids.length; },
      async show(i) {
        i = ((i % ids.length) + ids.length) % ids.length; if (i === idx && !themes) return;
        await screensP; const m = info(i), cur = imgs[idx], next = make(i);
        if (next === cur) return;
        if (ctx.reduced) { cur.classList.remove('is-on'); next.classList.add('is-on'); }
        else {
          cur.classList.remove('is-on'); cur.classList.add('is-out');
          next.classList.remove('is-out'); void next.offsetWidth; next.classList.add('is-on');
          setTimeout(() => { if (imgs[idx] !== cur) cur.classList.remove('is-out'); }, 700);
        }
        idx = i; if (nameEl) nameEl.textContent = m.name; if (nEl) nEl.textContent = String(i + 1);
      },
      next() { return this.show(idx + 1); },
    };
    const preload = () => { screensP.then(() => ids.forEach((_, i) => { const m = info(i); const im = new Image(); im.src = m.src; })); };
    doc.addEventListener('vx-chapter', (e) => { const sc = btn.closest('[data-scene]'); const at = sc ? [...doc.querySelectorAll('[data-scene]')].indexOf(sc) : -9; if (Math.abs(e.detail - at) <= 1 && !api.pre) { api.pre = true; preload(); } });
    // tilt towards the pointer (mouse); a touch tilts it towards the finger for a moment
    btn.addEventListener('pointermove', (e) => { const r = btn.getBoundingClientRect(); stageEl.style.setProperty('--ry', (((e.clientX - r.left) / r.width - 0.5) * 10).toFixed(2)); stageEl.style.setProperty('--rx', (-((e.clientY - r.top) / r.height - 0.5) * 8).toFixed(2)); });
    const flat = () => { stageEl.style.setProperty('--ry', '0'); stageEl.style.setProperty('--rx', '0'); };
    btn.addEventListener('pointerleave', flat); btn.addEventListener('pointerup', () => setTimeout(flat, 220));
    if (!themes) btn.addEventListener('click', () => { api.next(); ctx.vibrate(8); ctx.sound.tick(); spark(btn, 0.6); });
    out.push(api); return api;
  });

  // ------------------------------------------------------------ Farben: a tap recolours the whole page and the 3D world
  (function farben() {
    const w = $('[data-widget="farben"]'); if (!w || !ctx.stats) return;
    const box = $('[data-swatches]', w), dev = devices.find((d) => w.contains(d.el));
    const cur = root.getAttribute('data-accent') || 'signal', all = [];
    ctx.stats.themes.forEach((t, i) => {
      const b = doc.createElement('button'); b.type = 'button'; b.className = 'swatch'; b.dataset.id = t.id;
      b.style.setProperty('--sw', t.accent); b.style.setProperty('--sw2', t.accent2);
      b.setAttribute('aria-label', `Farbthema ${t.name}: ${t.desc}`); b.setAttribute('aria-pressed', t.id === cur ? 'true' : 'false'); b.title = `${t.name} – ${t.desc}`;
      b.addEventListener('click', (e) => { const c = e.detail === 0 ? centre(b) : { x: e.clientX, y: e.clientY }; pick(i, c.x, c.y); });
      box.appendChild(b); all.push(b);
    });
    function pick(i, x, y) {
      const t = ctx.stats.themes[i]; ctx.setAccent(t.id, { x, y });
      all.forEach((b, j) => b.setAttribute('aria-pressed', j === i ? 'true' : 'false'));
      if (dev) dev.show(i); ctx.vibrate([8, 24, 8]); ctx.sound.tone(500 + i * 90, 120, 0.1, 'triangle', 1.5);
    }
    // the app window itself: a tap goes on to the next colour
    if (dev) dev.el.addEventListener('click', (e) => { const i = (dev.index + 1) % ctx.stats.themes.length; const c = e.detail === 0 ? centre(dev.el) : { x: e.clientX, y: e.clientY }; pick(i, c.x, c.y); });
    // show the remembered theme in the window
    const i0 = Math.max(0, ctx.stats.themes.findIndex((t) => t.id === cur));
    ctx.extra.theme = i0;
    if (dev) screensP.then(() => { if (i0 !== 0) dev.show(i0); });
  })();

  // ------------------------------------------------------------ Pakete: modules stack up as 3D blocks (live count)
  (function pakete() {
    const w = $('[data-widget="pakete"]'); if (!w) return;
    const chips = $$('[data-mod]', w), count = $('[data-stack-count]', w), on = chips.map(() => false);
    const sync = () => { count.textContent = String(on.filter(Boolean).length); if (ctx.scene) on.forEach((v, i) => ctx.scene.setBlock(i, v)); };
    chips.forEach((c, i) => c.addEventListener('click', () => {
      on[i] = !on[i]; c.setAttribute('aria-pressed', on[i] ? 'true' : 'false');
      count.textContent = String(on.filter(Boolean).length);
      if (ctx.scene) ctx.scene.setBlock(i, on[i]);
      ctx.vibrate(on[i] ? [10, 30, 6] : 6); ctx.sound.tone(on[i] ? 260 : 200, 110, 0.1, 'square', on[i] ? 1.6 : 0.7);
    }));
    out.push({ sceneReady() { sync(); } });
  })();

  // ------------------------------------------------------------ Alles rückgängig: wind the dial back (demo animation)
  (function rewind() {
    const w = $('[data-widget="rewind"]'); if (!w) return;
    const btn = $('[data-rewind]', w), note = $('[data-rw-note]', w); let busy = false;
    btn.addEventListener('click', async () => {
      if (busy) return; busy = true; btn.classList.add('is-run'); note.textContent = 'Spult zurück …';
      ctx.vibrate([8, 30, 8, 30, 8, 30, 16]); ctx.sound.tone(900, 900, 0.1, 'sawtooth', 0.12);
      await ctx.anim(ctx.extra, 'rewind', 1, ctx.reduced ? 0 : 1500, (x) => x * x * (3 - 2 * x));
      note.textContent = 'Alles wie vorher – Demo-Animation'; btn.classList.remove('is-run');
      ctx.vibrate(14); if (ctx.scene) ctx.scene.pulse(0.5);
      await ctx.anim(ctx.extra, 'rewind', 0, ctx.reduced ? 0 : 900);
      setTimeout(() => { note.textContent = 'Demo-Animation'; busy = false; }, ctx.reduced ? 0 : 1600);
    });
  })();

  // ------------------------------------------------------------ Download: hold 0.6 s to charge (or just click)
  (function download() {
    const a = $('[data-charge]'); if (!a) return;
    const sub = $('[data-charge-sub]', a); let c = 0, t0 = 0, raf = 0, fired = false, holding = false, holdFired = false, resetT = 0;
    const HOLD = 600;
    const set = (v) => { c = clamp01(v); a.style.setProperty('--c', c.toFixed(3)); ctx.extra.charge = c; };
    const chg = { get v() { return c; }, set v(x) { set(x); } };
    const startDownload = () => { const l = doc.createElement('a'); l.href = a.href; l.setAttribute('download', ''); l.rel = 'noopener'; l.hidden = true; doc.body.appendChild(l); l.click(); l.remove(); };
    const done = () => { a.classList.add('is-fired'); a.classList.remove('is-holding'); sub.textContent = 'Download gestartet'; clearTimeout(resetT); resetT = setTimeout(() => { a.classList.remove('is-fired'); sub.textContent = 'Halten oder klicken'; fired = false; }, 4500); };
    function fire() {
      if (fired) return; fired = true; holdFired = true; holding = false; cancelAnimationFrame(raf); set(1); done();
      setTimeout(() => { holdFired = false; }, 800);
      ctx.vibrate([20, 40, 70]); ctx.sound.boom(); startDownload();
      if (ctx.scene) { const p = centre(a), cv = doc.getElementById('film-canvas'), cw = cv ? cv.clientWidth : innerWidth, ch = cv ? cv.clientHeight : innerHeight; const nx = (p.x / cw) * 2 - 1, ny = -((p.y / ch) * 2 - 1); ctx.scene.shock(nx, ny, 1.6); ctx.scene.burst(nx, ny, 2); ctx.scene.pulse(1); }
      ctx.anim(chg, 'v', 0, 900);
    }
    function loop(now) { if (!holding) return; set((now - t0) / HOLD); if (c >= 1) { fire(); return; } raf = requestAnimationFrame(loop); }
    a.addEventListener('pointerdown', (e) => { if (e.button > 0 || fired) return; holding = true; t0 = performance.now(); a.classList.add('is-holding'); sub.textContent = 'Weiter halten …'; ctx.vibrate(6); raf = requestAnimationFrame(loop); });
    const release = (cancelled) => {
      if (!holding) return; holding = false; cancelAnimationFrame(raf);
      if (cancelled && c > 0.75 && !fired) { fire(); return; }          // a long press that the phone cancels late still counts
      a.classList.remove('is-holding'); sub.textContent = 'Halten oder klicken';
      ctx.anim(chg, 'v', 0, 250);
    };
    a.addEventListener('pointerup', () => release(false)); a.addEventListener('pointerleave', () => release(false)); a.addEventListener('pointercancel', () => release(true));
    a.addEventListener('contextmenu', (e) => e.preventDefault());
    a.addEventListener('dragstart', (e) => e.preventDefault());
    a.addEventListener('click', (e) => {
      if (holdFired) { e.preventDefault(); holdFired = false; return; }     // the hold already started the download
      // a plain click or Enter: the link does its work (the file downloads); give feedback
      ctx.vibrate(14); ctx.sound.tick(); fired = true; done();
      if (ctx.scene) ctx.scene.pulse(0.6);
    });
  })();

  return out;
}
