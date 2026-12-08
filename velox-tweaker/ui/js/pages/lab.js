// Gaming Lab: messen statt raten. Five tabs - FPS-Benchmark (Intel PresentMon, frame times, 1 % /
// 0,1 % lows, VORHER/NACHHER with an honest noise estimate), Live-Monitor (1 s samples while the tab
// is visible), Netz-Check (ping/jitter/loss, bufferbloat grade, DNS benchmark + "schnellsten DNS
// setzen" through the catalog's journalled DNS tweaks), Spielmodus (rules per game, applied by the
// backend's watcher while the game runs, reverted afterwards; X3D cache chiplet) and Latenz (timer
// resolution, platform clock, DPC/ISR share, mouse polling rate). Backend: core/Lab.ps1,
// core/LabMon.ps1, core/LabNet.ps1 (docs/ARCHITECTURE.md section 7b).
// Colours: never hard-coded - charts read the CSS variables at draw time and redraw on
// "vx-themechange" (themes).
import { icon } from '../icons.js';
import { request } from '../api.js';
import {
  h, clear, button, badge, toast, plural, confirmDialog, segmented, toggle, emptyState, fmtNumber,
  spinner, stagger, iconButton, reducedMotion, dialog
} from '../ui.js';
import { countUp as rollTo, staggerIn } from '../motion.js';

// ------------------------------------------------------------------ api
const labApi = {
  state: () => request('GET', '/api/lab/state'),
  monitor: (since) => request('GET', '/api/lab/monitor?since=' + (since || 0), undefined, { quietNetwork: true, timeout: 6000 }),
  run: (id) => request('GET', '/api/lab/runs/' + encodeURIComponent(id)),
  deleteRun: (id) => request('DELETE', '/api/lab/runs/' + encodeURIComponent(id)),
  renameRun: (id, label) => request('POST', '/api/lab/runs/' + encodeURIComponent(id), { label }),
  compare: (a, b) => request('GET', '/api/lab/compare/' + encodeURIComponent(a) + '/' + encodeURIComponent(b)),
  rules: (rules) => request('POST', '/api/lab/rules', { rules }),
  stopGame: () => request('POST', '/api/lab/gamemode/stop'),
  simGame: (exe, running) => request('POST', '/api/lab/sim/game', { exe, running }),
  processes: () => request('GET', '/api/lab/processes'),
  gamemode: () => request('GET', '/api/lab/gamemode', undefined, { quietNetwork: true, timeout: 4000 })
};

const TABS = [
  { id: 'bench', label: 'FPS-Benchmark', icon: 'gauge' },
  { id: 'live', label: 'Live-Monitor', icon: 'cpu' },
  { id: 'net', label: 'Netz-Check', icon: 'wifi' },
  { id: 'mode', label: 'Spielmodus', icon: 'gamepad' },
  { id: 'latency', label: 'Latenz', icon: 'hz' }
];
const TAB_KEY = 'velox.lab.tab';

// ------------------------------------------------------------------ small helpers
const nf = (v, d = 0) => (v === null || v === undefined || !isFinite(Number(v))) ? '–' : fmtNumber(Number(v), d);
const isTuner = (r) => (r && (r.source === 'tuner' || /^tuner:/.test(String(r.tag || ''))));
function fmtWhen(iso) {
  const m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})/.exec(String(iso || ''));
  return m ? m[3] + '.' + m[2] + '. ' + m[4] + ':' + m[5] : '';
}
function fmtClock(iso) { const m = /T(\d{2}):(\d{2})/.exec(String(iso || '')); return m ? m[1] + ':' + m[2] + ' Uhr' : ''; }
function fmtSec(s) { s = Math.max(0, Math.round(Number(s) || 0)); if (s < 60) return s + ' s'; const m = Math.floor(s / 60); return m + ':' + String(s % 60).padStart(2, '0') + ' min'; }
const TONE_ICON = { good: 'checkCircle', info: 'info', warn: 'warn', bad: 'alert' };
function noteRow(tone, text) {
  return h('div', { class: 'lab-note is-' + (tone || 'info') }, icon(TONE_ICON[tone] || 'info', 16), h('p', { text }));
}
function stat(label, value, sub, attrs) {
  return h('div', Object.assign({ class: 'lab-stat' }, attrs || {}),
    h('span', { class: 'lab-stat-label', text: label }),
    h('span', { class: 'lab-stat-value', text: value }),
    sub ? h('span', { class: 'lab-stat-sub', text: sub }) : null);
}
function card(cls, ...kids) { return h('section', { class: 'card lab-card ' + (cls || '') }, ...kids); }
function head(title, desc, ...actions) {
  return h('div', { class: 'lab-card-head' },
    h('div', { class: 'lab-card-titles' }, h('h2', { class: 'section-title', text: title }), desc ? h('p', { class: 'section-desc', text: desc }) : null),
    actions.length ? h('div', { class: 'lab-card-actions' }, ...actions) : null);
}

// ------------------------------------------------------------------ canvas (theme-aware)
function palette() {
  const cs = getComputedStyle(document.documentElement);
  const g = (n) => cs.getPropertyValue(n).trim();
  return { text: g('--text'), muted: g('--muted'), faint: g('--faint'), line: g('--s4'), ok: g('--ok'), warn: g('--warn'), err: g('--err'), alt: g('--accent-2') || g('--muted'), mono: g('--mono') };
}
function fitCanvas(c) {
  const r = c.getBoundingClientRect();
  const dpr = Math.max(1, window.devicePixelRatio || 1);
  const w = Math.max(1, Math.round(r.width * dpr)); const hh = Math.max(1, Math.round(r.height * dpr));
  if (c.width !== w || c.height !== hh) { c.width = w; c.height = hh; }
  const g = c.getContext('2d');
  g.setTransform(dpr, 0, 0, dpr, 0, 0);
  g.clearRect(0, 0, r.width, r.height);
  return { g, w: r.width, h: r.height };
}
/** Sparkline of values (0..max) in a canvas; colour = a CSS variable name. */
function drawSpark(c, values, { max = 100, color = '--text' } = {}) {
  if (!c.isConnected) return;
  const { g, w, h: hh } = fitCanvas(c);
  const vals = (values || []).filter(v => v !== null && v !== undefined && isFinite(v));
  if (vals.length < 2 || w < 4) return;
  const col = getComputedStyle(document.documentElement).getPropertyValue(color).trim();
  const n = 60;
  const pts = values.slice(-n);
  const top = Math.max(max, ...vals) || 1;
  const x = (i) => w - (pts.length - 1 - i) * (w / (n - 1));
  const y = (v) => hh - 2 - (Math.max(0, v) / top) * (hh - 4);
  g.beginPath();
  let started = false;
  pts.forEach((v, i) => { if (v === null || v === undefined) return; if (!started) { g.moveTo(x(i), y(v)); started = true; } else g.lineTo(x(i), y(v)); });
  g.strokeStyle = col; g.lineWidth = 1.5; g.lineJoin = 'round'; g.stroke();
  g.lineTo(x(pts.length - 1), hh); g.lineTo(x(pts.findIndex(v => v !== null && v !== undefined)), hh); g.closePath();
  g.globalAlpha = 0.1; g.fillStyle = col; g.fill(); g.globalAlpha = 1;
}

/**
 * Frame-time chart: time on x, frame time (ms) on y, every pixel column shows the min..max of its
 * frames (nothing is averaged away). series: [{ ft:[ms], color:'--text', label, limit }]. Hover = readout.
 */
function frameChart(series, { height = 220 } = {}) {
  const c = h('canvas', { class: 'lab-chart', role: 'img', 'aria-label': 'Frame-Zeiten über die Messung' });
  const wrap = h('div', { class: 'lab-chart-wrap' }, c);
  wrap.style.height = height + 'px';
  const tip = h('div', { class: 'lab-chart-tip', hidden: true });
  wrap.appendChild(tip);
  let hoverX = null;
  const prep = series.map(s => {
    const t = new Float64Array(s.ft.length); let acc = 0;
    for (let i = 0; i < s.ft.length; i++) { acc += s.ft[i]; t[i] = acc / 1000; }
    const sorted = Float64Array.from(s.ft).sort();
    return Object.assign({}, s, { t, total: acc / 1000, p999: sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * 0.999))] || 0, med: sorted[Math.floor(sorted.length / 2)] || 0 });
  });
  const tMax = Math.max(1, ...prep.map(s => s.total));
  let yMax = Math.max(...prep.map(s => Math.max(s.p999 * 1.35, s.med * 2.6)), 10);
  const step = yMax > 60 ? 20 : yMax > 30 ? 10 : 5;
  yMax = Math.ceil(yMax / step) * step;
  const L = 40; const B = 22; const T = 10; const R = 8;
  function draw() {
    if (!c.isConnected) return;
    const p = palette();
    const { g, w, h: hh } = fitCanvas(c);
    const pw = Math.max(10, w - L - R); const ph = Math.max(10, hh - T - B);
    const X = (t) => L + (t / tMax) * pw; const Y = (v) => T + ph - (Math.min(v, yMax) / yMax) * ph;
    g.font = '11px ' + (p.mono || 'monospace');
    g.textBaseline = 'middle';
    // grid
    for (let v = 0; v <= yMax; v += step) {
      g.strokeStyle = p.line; g.globalAlpha = v === 0 ? 1 : 0.6; g.lineWidth = 1;
      g.beginPath(); g.moveTo(L, Math.round(Y(v)) + 0.5); g.lineTo(L + pw, Math.round(Y(v)) + 0.5); g.stroke();
      g.globalAlpha = 1; g.fillStyle = p.faint; g.textAlign = 'right'; g.fillText(String(v), L - 6, Y(v));
    }
    const tStep = tMax > 150 ? 30 : tMax > 60 ? 15 : tMax > 20 ? 5 : 2;
    g.textAlign = 'center'; g.textBaseline = 'top';
    for (let t = 0; t <= tMax + 0.01; t += tStep) { g.fillStyle = p.faint; g.fillText(t + ' s', X(t), T + ph + 6); }
    // series, last first so the first (the main run) is on top
    for (let si = prep.length - 1; si >= 0; si--) {
      const s = prep[si];
      const col = getComputedStyle(document.documentElement).getPropertyValue(s.color || '--text').trim() || p.text;
      const cols = Math.max(1, Math.floor(pw));
      const mn = new Float64Array(cols).fill(Infinity); const mx = new Float64Array(cols).fill(-Infinity);
      for (let i = 0; i < s.ft.length; i++) {
        const ci = Math.min(cols - 1, Math.floor((s.t[i] / tMax) * cols));
        if (s.ft[i] < mn[ci]) mn[ci] = s.ft[i];
        if (s.ft[i] > mx[ci]) mx[ci] = s.ft[i];
      }
      g.strokeStyle = col; g.lineWidth = 1; g.globalAlpha = prep.length > 1 && si > 0 ? 0.75 : 1;
      g.beginPath();
      for (let ci = 0; ci < cols; ci++) {
        if (mx[ci] === -Infinity) continue;
        const x = L + ci + 0.5;
        g.moveTo(x, Y(mn[ci])); g.lineTo(x, Math.min(Y(mn[ci]) - 0.8, Y(mx[ci])));
      }
      g.stroke(); g.globalAlpha = 1;
      // stutter ticks (only for the main run)
      if (si === 0 && s.limit) {
        g.fillStyle = p.warn;
        for (let ci = 0; ci < cols; ci++) if (mx[ci] >= s.limit) g.fillRect(L + ci - 1, T, 2, 6);
      }
    }
    // median of the main run
    if (prep[0]) {
      g.setLineDash([3, 4]); g.strokeStyle = p.muted; g.lineWidth = 1;
      g.beginPath(); g.moveTo(L, Math.round(Y(prep[0].med)) + 0.5); g.lineTo(L + pw, Math.round(Y(prep[0].med)) + 0.5); g.stroke(); g.setLineDash([]);
    }
    if (hoverX !== null && hoverX >= L && hoverX <= L + pw) {
      g.strokeStyle = p.muted; g.globalAlpha = 0.8; g.beginPath(); g.moveTo(Math.round(hoverX) + 0.5, T); g.lineTo(Math.round(hoverX) + 0.5, T + ph); g.stroke(); g.globalAlpha = 1;
      const t = ((hoverX - L) / pw) * tMax;
      const parts = prep.map(s => {
        let worst = 0; const t0 = t - tMax / pw; const t1 = t + tMax / pw;
        for (let i = 0; i < s.ft.length; i++) { if (s.t[i] >= t0 && s.t[i] <= t1 && s.ft[i] > worst) worst = s.ft[i]; }
        return (s.label ? s.label + ': ' : '') + (worst ? fmtNumber(worst, 1) + ' ms' : '–');
      });
      tip.textContent = fmtNumber(t, 1) + ' s · ' + parts.join(' · ');
      tip.hidden = false;
      tip.style.left = Math.min(Math.max(0, hoverX + 10), Math.max(0, w - tip.offsetWidth - 4)) + 'px';
    } else tip.hidden = true;
  }
  c.addEventListener('pointermove', (e) => { const r = c.getBoundingClientRect(); hoverX = e.clientX - r.left; draw(); });
  c.addEventListener('pointerleave', () => { hoverX = null; draw(); });
  const ro = new ResizeObserver(() => draw());
  ro.observe(wrap);
  window.addEventListener('vx-themechange', draw);
  wrap.redraw = draw;
  wrap.dispose = () => { ro.disconnect(); window.removeEventListener('vx-themechange', draw); };
  requestAnimationFrame(draw);
  return wrap;
}

// ------------------------------------------------------------------ game mode chip (app-wide)
let chipTimer = null;
/** A top-bar chip "Spielmodus: <Spiel>" on every page while a game session runs (polls every 4 s). */
export function mountLabChip(ctx) {
  if (chipTimer) return;
  const bar = document.querySelector('.topbar-right');
  const chips = document.getElementById('mode-chips');
  if (!bar || !chips) return;
  const chip = h('a', { id: 'lab-chip', class: 'mode-chip chip-lab', href: '#/lab/mode', hidden: true, title: 'Der Spielmodus des Gaming Labs ist aktiv – klick für Details.' },
    h('span', { class: 'lab-live-dot', 'aria-hidden': 'true' }), h('span', { class: 'chip-long' }), h('span', { class: 'chip-short', text: 'Spielmodus' }));
  chip.addEventListener('click', () => { try { sessionStorage.setItem(TAB_KEY, 'mode'); } catch { /* ignore */ } });
  bar.insertBefore(chip, chips);
  const tick = async () => {
    if (document.visibilityState === 'visible') {
      try {
        const g = await labApi.gamemode();
        chip.hidden = !g.active;
        if (g.active) chip.querySelector('.chip-long').textContent = 'Spielmodus: ' + (g.game || 'aktiv');
        if (ctx && ctx.emit) ctx.emit('lab-gamemode', g);
      } catch { /* backend gone: api.js handles it */ }
    }
    chipTimer = setTimeout(tick, 4000);
  };
  chipTimer = setTimeout(tick, 1200);
}

// ================================================================== page
export default {
  id: 'lab', title: 'Gaming Lab', icon: 'gauge', desc: 'Messen statt raten: FPS, Live-Werte, Netz, Spielmodus',
  keywords: 'gaming lab fps benchmark presentmon frametime frame time 1% low ruckler stutter vorher nachher live monitor cpu gpu temperatur ping jitter paketverlust bufferbloat dns spielmodus game mode x3d cache ccd timer hpet dpc latenz maus hz polling',
  mount(el, ctx) {
    let lab = null;           // /api/lab/state
    let tab = initialTab();
    let tabCleanup = null;
    const tabBtns = new Map();

    // ---------------------------------------------------------------- hero + tabs
    const heroMode = h('span', { class: 'lab-hero-pill', 'data-testid': 'lab-hero-mode' });
    const heroTool = h('span', { class: 'lab-hero-pill', 'data-testid': 'lab-hero-tool' });
    const hero = h('section', { class: 'card lab-hero', 'aria-label': 'Gaming Lab' },
      h('div', { class: 'lab-hero-text' },
        h('span', { class: 'eyebrow', text: 'Gaming Lab' }),
        h('h2', { class: 'lab-hero-title', text: 'Messen statt raten' }),
        h('p', { class: 'lab-hero-desc', text: 'Echte Frame-Zeiten, echte Live-Werte, echter Ping – und ein Spielmodus, der nur so lange wirkt, wie du spielst. Alles, was VELOX ändert, wird danach zurückgesetzt.' })),
      h('div', { class: 'lab-hero-side' }, heroMode, heroTool));
    const tabBar = h('div', { class: 'lab-tabs', role: 'tablist', 'aria-label': 'Bereiche des Gaming Labs' });
    for (const t of TABS) {
      const b = h('button', { class: 'lab-tab', type: 'button', role: 'tab', id: 'lab-tab-' + t.id, 'aria-controls': 'lab-panel', 'aria-selected': String(t.id === tab), tabindex: t.id === tab ? '0' : '-1', 'data-tab': t.id },
        icon(t.icon, 17), h('span', { text: t.label }));
      b.addEventListener('click', () => select(t.id, true));
      b.addEventListener('keydown', (e) => {
        const i = TABS.findIndex(x => x.id === t.id);
        let n = null;
        if (e.key === 'ArrowRight') n = TABS[(i + 1) % TABS.length];
        else if (e.key === 'ArrowLeft') n = TABS[(i + TABS.length - 1) % TABS.length];
        else if (e.key === 'Home') n = TABS[0];
        else if (e.key === 'End') n = TABS[TABS.length - 1];
        if (n) { e.preventDefault(); select(n.id, true); tabBtns.get(n.id).focus(); }
      });
      tabBtns.set(t.id, b);
      tabBar.appendChild(b);
    }
    const panel = h('div', { class: 'lab-panel', id: 'lab-panel', role: 'tabpanel', 'aria-labelledby': 'lab-tab-' + tab, tabindex: '-1' });
    el.append(hero, tabBar, panel);
    stagger(el, ':scope > *');

    function initialTab() {
      const m = /^#\/lab\/([a-z]+)/.exec(location.hash);
      if (m && TABS.some(t => t.id === m[1])) return m[1];
      let s = null; try { s = sessionStorage.getItem(TAB_KEY); } catch { s = null; }
      return TABS.some(t => t.id === s) ? s : 'bench';
    }
    function select(id, user) {
      if (id === tab && panel.firstChild) return;
      tab = id;
      try { sessionStorage.setItem(TAB_KEY, id); } catch { /* ignore */ }
      try { history.replaceState(history.state, '', '#/lab/' + id); } catch { /* ignore */ }
      for (const [k, b] of tabBtns) { b.setAttribute('aria-selected', String(k === id)); b.tabIndex = k === id ? 0 : -1; }
      panel.setAttribute('aria-labelledby', 'lab-tab-' + id);
      renderTab();
    }
    function renderTab() {
      if (tabCleanup) { try { tabCleanup(); } catch (e) { console.error(e); } tabCleanup = null; }
      clear(panel);
      panel.classList.remove('lab-enter'); void panel.offsetWidth; panel.classList.add('lab-enter');
      const r = ({ bench: renderBench, live: renderLive, net: renderNet, mode: renderMode, latency: renderLatency })[tab](panel);
      tabCleanup = r || null;
    }
    function renderHero() {
      if (!lab) return;
      const gm = lab.gamemode || {};
      clear(heroMode).append(h('span', { class: 'lab-dot' + (gm.active ? ' is-live' : '') }), h('span', { text: gm.active ? 'Spielmodus aktiv: ' + ((gm.session || {}).game || '') : gm.watching ? 'Spielmodus wartet auf ein Spiel' : 'Spielmodus aus' }));
      const pm = lab.presentmon || {};
      clear(heroTool).append(icon(pm.verified ? 'checkCircle' : 'download', 14), h('span', { text: pm.verified ? 'PresentMon ' + pm.version + ' bereit' : 'PresentMon noch nicht geladen' }));
    }
    async function loadState() {
      try { lab = await labApi.state(); } catch (e) { if (e.status !== 0) toast({ type: 'error', title: 'Gaming Lab nicht lesbar', text: e.message }); return null; }
      renderHero();
      return lab;
    }
    const offGm = ctx.on('lab-gamemode', (g) => { if (lab && lab.gamemode && !!lab.gamemode.active !== !!g.active) { loadState().then(() => { if (tab === 'mode') renderTab(); }); } });

    // ============================================================ FPS-Benchmark
    function renderBench(root) {
      let runs = [];
      let selected = null;        // full run (with ft)
      let chart = null;
      let cmpChart = null;
      const settings = { exe: '', name: '', gameId: '', seconds: 60, delay: 10, label: '' };
      try { Object.assign(settings, JSON.parse(sessionStorage.getItem('velox.lab.bench') || '{}')); } catch { /* ignore */ }
      const save = () => { try { sessionStorage.setItem('velox.lab.bench', JSON.stringify(settings)); } catch { /* ignore */ } };

      // ---- setup
      const gameSel = h('select', { class: 'select lab-game-select', 'aria-label': 'Spiel', 'data-testid': 'lab-bench-game' });
      const exeIn = h('input', { class: 'input mono', type: 'text', placeholder: 'oder .exe-Name, z. B. GTA5.exe', 'aria-label': 'Name der .exe', spellcheck: 'false', autocomplete: 'off' });
      const detectBtn = button({ label: 'Spiele erkennen', icon: 'search', variant: 'ghost', size: 'sm', onClick: () => detect(true) });
      const secSeg = segmented({ label: 'Dauer', value: String(settings.seconds), options: [{ value: '30', label: '30 s' }, { value: '60', label: '60 s' }, { value: '120', label: '2 min' }], onChange: (v) => { settings.seconds = Number(v); save(); } });
      const delaySeg = segmented({ label: 'Vorlauf', value: String(settings.delay), options: [{ value: '0', label: 'Sofort' }, { value: '5', label: '5 s' }, { value: '10', label: '10 s' }], onChange: (v) => { settings.delay = Number(v); save(); } });
      const labelIn = h('input', { class: 'input', type: 'text', maxlength: '40', placeholder: 'Name, z. B. „Vorher“', 'aria-label': 'Name der Messung', value: settings.label || '' });
      labelIn.addEventListener('input', () => { settings.label = labelIn.value; save(); });
      const quick = h('div', { class: 'chip-row' }, ...['Vorher', 'Nachher', 'Mit Spielmodus'].map(l => { const c = h('button', { class: 'chip', type: 'button', text: l }); c.addEventListener('click', () => { labelIn.value = l; settings.label = l; save(); }); return c; }));
      const startBtn = button({ label: 'Messung starten', icon: 'play', variant: 'primary', cls: 'btn-brand', onClick: () => start(), attrs: { 'data-testid': 'lab-bench-start' } });
      const toolBox = h('div', { class: 'lab-tool', 'data-testid': 'lab-tool' });
      exeIn.addEventListener('input', () => { if (exeIn.value.trim()) { gameSel.value = ''; } });
      gameSel.addEventListener('change', () => { exeIn.value = ''; });
      const setup = card('lab-bench-setup',
        head('Neue Messung', 'Starte dein Spiel, geh in eine echte Spielszene und starte dann hier. VELOX misst im Hintergrund jeden einzelnen Frame.'),
        h('div', { class: 'lab-setup-grid' },
          h('div', { class: 'lab-field' }, h('span', { class: 'field-label', text: 'Spiel' }), h('div', { class: 'lab-row' }, gameSel, detectBtn), exeIn),
          h('div', { class: 'lab-field' }, h('span', { class: 'field-label', text: 'Dauer' }), secSeg, h('span', { class: 'field-label', text: 'Vorlauf zum Wechseln ins Spiel' }), delaySeg),
          h('div', { class: 'lab-field' }, h('span', { class: 'field-label', text: 'Name der Messung (optional)' }), labelIn, quick)),
        h('div', { class: 'lab-setup-foot' }, toolBox, startBtn));

      const resultBox = h('div', { class: 'lab-result', 'data-testid': 'lab-result' });
      const listBox = h('div', { class: 'lab-runs', 'data-testid': 'lab-runs' });
      const cmpBox = h('div', { class: 'lab-compare', 'data-testid': 'lab-compare' });
      root.append(setup,
        card('lab-result-card', head('Ergebnis', 'Frame-Zeiten der Messung – jede senkrechte Linie zeigt die schnellsten bis langsamsten Frames dieses Augenblicks.'), resultBox),
        card('lab-compare-card', head('Vorher / Nachher', 'Zwei Messungen desselben Spiels vergleichen – mit ehrlicher Messschwankung.'), cmpBox),
        card('lab-runs-card', head('Deine Messungen', 'Gespeichert in VELOX – nichts davon verlässt deinen PC.'), listBox));

      function gamesList() { return (ctx.cache.games || ctx.settings.games || []).filter(g => g && g.exe); }
      function fillGames() {
        const games = gamesList().slice().sort((a, b) => (b.running ? 1 : 0) - (a.running ? 1 : 0) || String(a.name).localeCompare(String(b.name), 'de'));
        clear(gameSel);
        gameSel.appendChild(h('option', { value: '', text: games.length ? 'Spiel auswählen …' : 'Noch keine Spiele erkannt' }));
        for (const g of games) gameSel.appendChild(h('option', { value: g.exe, text: g.name + (g.running ? ' – läuft' : ''), dataset: { name: g.name, id: g.id || '' } }));
        if (settings.exe && games.some(g => g.exe === settings.exe)) gameSel.value = settings.exe;
        else if (games.find(g => g.running)) gameSel.value = games.find(g => g.running).exe;
        else if (settings.exe) exeIn.value = settings.exe;
      }
      async function detect(manual) {
        detectBtn.disabled = true;
        const job = await ctx.runJob('games-detect', {}, { overlay: false, quiet: true, quietBusy: !manual });
        detectBtn.disabled = false;
        if (job && job.status === 'done') { ctx.cache.games = (job.result && job.result.games) || []; fillGames(); if (manual) toast({ type: 'ok', title: plural(ctx.cache.games.length, 'Spiel', 'Spiele') + ' gefunden' }); }
      }
      function renderTool() {
        const pm = (lab && lab.presentmon) || {};
        clear(toolBox);
        const link = h('a', { href: pm.home || 'https://github.com/GameTechDev/PresentMon', target: '_blank', rel: 'noopener noreferrer', class: 'link-btn', text: 'Quelle & Lizenz' });
        if (pm.verified) {
          toolBox.append(h('span', { class: 'lab-tool-ico is-ok' }, icon('checkCircle', 16)),
            h('div', { class: 'lab-tool-text' }, h('strong', { text: 'Intel PresentMon ' + pm.version + (pm.simulated ? ' (Testmodus)' : '') }), h('span', { text: 'MIT-Lizenz, ' + (pm.copyright || 'Intel Corporation') + ' · Prüfsumme geprüft · ' }, link)));
          startBtn.disabled = false;
        } else {
          const dl = button({ label: 'PresentMon laden', icon: 'download', variant: 'secondary', size: 'sm', onClick: () => install(), attrs: { 'data-testid': 'lab-tool-install' } });
          toolBox.append(h('span', { class: 'lab-tool-ico' }, icon('download', 16)),
            h('div', { class: 'lab-tool-text' }, h('strong', { text: 'Messwerkzeug fehlt noch' }), h('span', { text: 'Intel PresentMon ' + (pm.version || '') + ' (MIT-Lizenz, ca. ' + Math.round((pm.size || 980000) / 1000) + ' KB) – direkt von der offiziellen GitHub-Seite, die SHA-256-Prüfsumme wird geprüft. ' }, link)), dl);
          startBtn.disabled = !(lab && lab.simulate);
        }
      }
      async function install() {
        const job = await ctx.runJob('lab-tool-install', { tool: 'presentmon' }, { quiet: true, title: 'PresentMon wird geladen' });
        if (job && job.status === 'done') { toast({ type: 'ok', title: 'PresentMon ist bereit', text: job.result && job.result.simulated ? 'Testmodus: Es wurde nichts heruntergeladen.' : 'Geladen und Prüfsumme geprüft.' }); await loadState(); renderTool(); }
      }
      async function start() {
        let exe = exeIn.value.trim();
        let name = ''; let gameId = '';
        if (!exe && gameSel.value) { exe = gameSel.value; const o = gameSel.selectedOptions[0]; name = (o && o.dataset.name) || ''; gameId = (o && o.dataset.id) || ''; }
        if (!exe) { toast({ type: 'warn', title: 'Welches Spiel?', text: 'Wähle ein Spiel aus oder gib den Namen der .exe ein.' }); gameSel.focus(); return; }
        if (!/\.exe$/i.test(exe)) exe += '.exe';
        if (!/^[A-Za-z0-9 ._()+-]{1,80}\.exe$/.test(exe)) { toast({ type: 'warn', title: 'Ungültiger Name', text: 'Nur der Dateiname der .exe, ohne Ordner.' }); return; }
        settings.exe = exe; save();
        if (lab && lab.simulate) { try { await labApi.simGame(exe, true); } catch { /* not in the mock */ } }
        const job = await ctx.runJob('lab-bench', { exe, name, gameId, seconds: settings.seconds, delay: settings.delay, label: labelIn.value.trim() }, {
          quiet: true, title: 'FPS-Messung läuft', subtitle: settings.delay ? 'Wechsle jetzt ins Spiel – VELOX misst im Hintergrund.' : null,
          summary: (j) => { const s = (j.result && j.result.run && j.result.run.stats) || {}; return 'Ø ' + nf(s.avgFps, 1) + ' FPS · 1 % Low ' + nf(s.low1, 1) + ' · ' + plural(s.stutters || 0, 'Ruckler', 'Ruckler'); }
        });
        if (lab && lab.simulate) { try { await labApi.simGame(exe, false); } catch { /* ignore */ } }
        if (job && job.status === 'done' && job.result && job.result.run) {
          const r = job.result.run;
          toast({ type: 'ok', title: 'Ø ' + nf(r.stats.avgFps, 1) + ' FPS gemessen', text: '1 % Low ' + nf(r.stats.low1, 1) + ' · 0,1 % Low ' + nf(r.stats.low01, 1) + (r.simulated ? ' · Testmodus: Beispieldaten' : '') });
          await loadState();
          runs = lab.runs || [];
          await show(r.id);
          renderList(); renderCompare(true);
        }
      }
      async function show(id) {
        if (!id) { selected = null; renderResult(); return; }
        try { selected = await labApi.run(id); } catch (e) { toast({ type: 'error', title: 'Messung nicht lesbar', text: e.message }); selected = null; }
        renderResult();
        for (const r of listBox.querySelectorAll('.lab-run')) r.setAttribute('aria-current', String(r.dataset.id === id));
      }
      function renderResult() {
        if (chart) { chart.dispose(); chart = null; }
        clear(resultBox);
        if (!selected) {
          resultBox.appendChild(emptyState({ icon: 'gauge', title: 'Noch keine Messung', text: 'Starte oben deine erste Messung – nach 30 bis 120 Sekunden siehst du hier Ø FPS, 1 % und 0,1 % Lows, Ruckler und den Verlauf jeder Frame-Zeit.' }));
          return;
        }
        const r = selected; const s = r.stats || {};
        const tags = h('div', { class: 'lab-run-tags' },
          r.simulated ? badge('Testmodus: Beispieldaten', 'info', 'flask') : null,
          isTuner(r) ? badge('KI-Tuner', 'accent', 'sparkles') : null,
          badge(fmtWhen(r.created), 'info', 'clock'));
        resultBox.append(
          h('div', { class: 'lab-result-head' },
            h('div', {}, h('h3', { class: 'lab-result-title', text: (r.label ? r.label + ' · ' : '') + ((r.game || {}).name || '') }), h('p', { class: 'muted', text: fmtSec(s.durationSec) + ' · ' + nf(s.frames) + ' Frames · ' + ((r.game || {}).process || (r.game || {}).exe || '') })),
            tags),
          h('div', { class: 'lab-stats' },
            stat('Ø FPS', nf(s.avgFps, 1), 'Durchschnitt über alle Frames', { 'data-testid': 'lab-avg' }),
            stat('1 % Low', nf(s.low1, 1), 'Ø der langsamsten 1 % Frames'),
            stat('0,1 % Low', nf(s.low01, 1), 'Ø der langsamsten 0,1 %'),
            stat('Ruckler', nf(s.stutters), 'Frames ab ' + nf(s.stutterLimit, 1) + ' ms', { 'data-testid': 'lab-stutters' })),
          h('div', { class: 'lab-pct', 'aria-label': 'Frame-Zeit-Perzentile' },
            ...[['Median', s.p50], ['P90', s.p90], ['P95', s.p95], ['P99', s.p99], ['P99,9', s.p999], ['Max', s.maxFt]].map(([l, v]) => h('div', { class: 'lab-pct-cell' }, h('span', { class: 'lab-pct-label', text: l }), h('span', { class: 'lab-pct-val', text: nf(v, 2) + ' ms' })))));
        if (Array.isArray(r.ft) && r.ft.length) {
          chart = frameChart([{ ft: r.ft, color: '--text', limit: s.stutterLimit }]);
          resultBox.append(chart, h('p', { class: 'lab-legend' }, h('span', { class: 'lab-key is-main' }), h('span', { text: 'Frame-Zeit (ms, kleiner = besser)' }), h('span', { class: 'lab-key is-median' }), h('span', { text: 'Median' }), h('span', { class: 'lab-key is-stutter' }), h('span', { text: 'Ruckler' })));
        }
        const notes = h('div', { class: 'lab-notes' }, ...(r.notes || []).map(n => noteRow(n.tone, n.text)));
        resultBox.appendChild(notes);
        // the numbers roll up (motion.js; instant with reduced / no motion)
        const vals = resultBox.querySelectorAll('.lab-stat-value');
        [s.avgFps, s.low1, s.low01].forEach((v, i) => { if (vals[i] && isFinite(Number(v))) rollTo(vals[i], Number(v), { from: 0, format: (x) => fmtNumber(x, 1) }); });
      }
      function renderList() {
        clear(listBox);
        if (!runs.length) { listBox.appendChild(h('p', { class: 'muted', text: 'Noch keine gespeicherten Messungen.' })); return; }
        for (const r of runs) {
          const s = r.stats || {};
          const del = iconButton({ icon: 'trash', label: 'Messung löschen', onClick: async (e) => {
            e.stopPropagation();
            const ok = await confirmDialog({ title: 'Messung löschen?', text: (r.label || (r.game || {}).name || 'Diese Messung') + ' vom ' + fmtWhen(r.created) + ' wird gelöscht.', confirmLabel: 'Löschen', danger: true });
            if (!ok) return;
            try { await labApi.deleteRun(r.id); } catch (err) { toast({ type: 'error', title: 'Nicht gelöscht', text: err.message }); return; }
            runs = runs.filter(x => x.id !== r.id);
            if (selected && selected.id === r.id) { selected = null; await show(runs[0] && runs[0].id); }
            renderList(); renderCompare(true);
          } });
          const row = h('div', { class: 'lab-run', role: 'button', tabindex: '0', 'data-id': r.id, 'aria-current': String(!!selected && selected.id === r.id) },
            h('div', { class: 'lab-run-main' },
              h('span', { class: 'lab-run-name', text: (r.label ? r.label + ' · ' : '') + ((r.game || {}).name || '') }),
              h('span', { class: 'lab-run-meta' }, h('span', { text: fmtWhen(r.created) + ' · ' + fmtSec(s.durationSec) }), isTuner(r) ? badge('KI-Tuner', 'accent', 'sparkles') : null, r.simulated ? badge('Testmodus', 'info') : null)),
            h('div', { class: 'lab-run-nums' },
              h('span', {}, h('b', { text: nf(s.avgFps, 1) }), ' Ø'),
              h('span', {}, h('b', { text: nf(s.low1, 1) }), ' 1 %'),
              h('span', {}, h('b', { text: nf(s.low01, 1) }), ' 0,1 %')),
            del);
          const open = () => show(r.id);
          row.addEventListener('click', open);
          row.addEventListener('keydown', (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); open(); } });
          listBox.appendChild(row);
        }
        staggerIn(listBox, '.lab-run');
      }
      // ---- VORHER / NACHHER
      const cmpSel = { a: null, b: null };
      function renderCompare(reset) {
        if (cmpChart) { cmpChart.dispose(); cmpChart = null; }
        clear(cmpBox);
        if (runs.length < 2) { cmpBox.appendChild(h('p', { class: 'muted', text: 'Mach zwei Messungen desselben Spiels – zum Beispiel vor und nach einem Preset –, dann zeigt VELOX hier, ob sich wirklich etwas geändert hat.' })); return; }
        if (reset || !runs.some(r => r.id === cmpSel.a) || !runs.some(r => r.id === cmpSel.b)) { cmpSel.b = runs[0].id; const same = runs.slice(1).find(r => (r.game || {}).exe === (runs[0].game || {}).exe); cmpSel.a = (same || runs[1]).id; }
        const mk = (key, label) => {
          const sel = h('select', { class: 'select', 'aria-label': label, 'data-testid': 'lab-cmp-' + key });
          for (const r of runs) sel.appendChild(h('option', { value: r.id, text: (r.label ? r.label + ' · ' : '') + ((r.game || {}).name || '') + ' · ' + fmtWhen(r.created) + ' · Ø ' + nf((r.stats || {}).avgFps, 1) }));
          sel.value = cmpSel[key];
          sel.addEventListener('change', () => { cmpSel[key] = sel.value; run(); });
          return h('label', { class: 'lab-field' }, h('span', { class: 'field-label', text: label }), sel);
        };
        const out = h('div', { class: 'lab-cmp-out', 'aria-live': 'polite' });
        cmpBox.append(h('div', { class: 'lab-cmp-pick' }, mk('a', 'Vorher'), h('span', { class: 'lab-cmp-arrow', 'aria-hidden': 'true' }, icon('arrowRight', 18)), mk('b', 'Nachher')), out);
        async function run() {
          clear(out).appendChild(h('div', { class: 'lab-loading' }, spinner(14), h('span', { text: 'Vergleiche …' })));
          if (cmpSel.a === cmpSel.b) { clear(out).appendChild(h('p', { class: 'muted', text: 'Wähle zwei verschiedene Messungen.' })); return; }
          let c; let ra; let rb;
          try { [c, ra, rb] = await Promise.all([labApi.compare(cmpSel.a, cmpSel.b), labApi.run(cmpSel.a), labApi.run(cmpSel.b)]); } catch (e) { clear(out).appendChild(noteRow('bad', e.message)); return; }
          if (cmpChart) { cmpChart.dispose(); cmpChart = null; }
          clear(out);
          out.appendChild(h('div', { class: 'lab-verdict is-' + c.verdict, 'data-testid': 'lab-verdict' }, icon(c.verdict === 'better' ? 'checkCircle' : c.verdict === 'worse' ? 'alert' : 'scale', 20), h('p', { text: c.text })));
          const tbl = h('div', { class: 'lab-cmp-table', role: 'table', 'aria-label': 'Vergleich' },
            h('div', { class: 'lab-cmp-row is-head', role: 'row' }, ...['', 'Vorher', 'Nachher', 'Änderung', 'Schwankung'].map(t => h('span', { role: 'columnheader', text: t }))));
          for (const m of c.metrics || []) {
            const cls = m.significant ? (m.better ? 'is-better' : 'is-worse') : 'is-same';
            tbl.appendChild(h('div', { class: 'lab-cmp-row ' + cls, role: 'row' },
              h('span', { role: 'rowheader', text: m.label }), h('span', { role: 'cell', class: 'mono', text: nf(m.before, 1) }), h('span', { role: 'cell', class: 'mono', text: nf(m.after, 1) }),
              h('span', { role: 'cell', class: 'mono lab-diff', text: (m.diffPct > 0 ? '+' : '') + nf(m.diffPct, 1) + ' %' }), h('span', { role: 'cell', class: 'mono muted', text: '± ' + nf(m.noisePct, 1) + ' %' })));
          }
          const st = c.stutters || {};
          tbl.appendChild(h('div', { class: 'lab-cmp-row', role: 'row' }, h('span', { role: 'rowheader', text: 'Ruckler' }), h('span', { role: 'cell', class: 'mono', text: nf(st.before) }), h('span', { role: 'cell', class: 'mono', text: nf(st.after) }), h('span', { role: 'cell' }), h('span', { role: 'cell' })));
          out.appendChild(tbl);
          for (const n of c.notes || []) out.appendChild(noteRow('info', n));
          if (ra && rb && ra.ft && rb.ft) {
            cmpChart = frameChart([{ ft: rb.ft, color: '--text', label: 'Nachher', limit: (rb.stats || {}).stutterLimit }, { ft: ra.ft, color: '--accent-2', label: 'Vorher' }], { height: 200 });
            out.append(cmpChart, h('p', { class: 'lab-legend' }, h('span', { class: 'lab-key is-main' }), h('span', { text: 'Nachher' }), h('span', { class: 'lab-key is-alt' }), h('span', { text: 'Vorher' })));
          }
        }
        run();
      }

      (async () => {
        await loadState();   // fresh list every time the tab opens (the KI-Tuner adds runs in the background)
        if (!root.isConnected) return;
        runs = (lab && lab.runs) || [];
        fillGames(); renderTool(); renderList(); renderCompare(true);
        await show(runs[0] && runs[0].id);
        if (!gamesList().length) ctx.whenIdle(() => { if (root.isConnected && !gamesList().length) detect(false); });
      })();
      const redraw = () => { if (chart) chart.redraw(); if (cmpChart) cmpChart.redraw(); };
      window.addEventListener('vx-themechange', redraw);
      return () => { window.removeEventListener('vx-themechange', redraw); if (chart) chart.dispose(); if (cmpChart) cmpChart.dispose(); };
    }

    // ============================================================ Live-Monitor
    function renderLive(root) {
      const hist = { cpu: [], ram: [], gpu: [], disk: [], net: [] };
      let seq = 0; let timer = null; let last = null; let info = null; let alive = true;
      const tile = (id, title, ic) => {
        const value = h('span', { class: 'lab-live-value', text: '–' });
        const sub = h('span', { class: 'lab-live-sub' });
        const canvas = h('canvas', { class: 'lab-spark', 'aria-hidden': 'true' });
        const body = h('div', { class: 'lab-live-body' });
        const t = h('section', { class: 'card lab-live-tile', 'data-tile': id, 'aria-label': title },
          h('div', { class: 'lab-live-head' }, icon(ic, 16), h('span', { text: title })), value, sub, canvas, body);
        return { t, value, sub, canvas, body };
      };
      const T = { cpu: tile('cpu', 'Prozessor', 'cpu'), gpu: tile('gpu', 'Grafikkarte', 'gpu'), ram: tile('ram', 'Arbeitsspeicher', 'ram'), disk: tile('disk', 'Datenträger', 'drive'), net: tile('net', 'Netzwerk', 'wifi') };
      const procs = h('section', { class: 'card lab-live-tile lab-procs', 'data-tile': 'procs', 'aria-label': 'Top-Prozesse' }, h('div', { class: 'lab-live-head' }, icon('layers', 16), h('span', { text: 'Was gerade am meisten rechnet' })), h('div', { class: 'lab-proc-list', 'data-testid': 'lab-procs' }));
      const status = h('p', { class: 'lab-live-status muted', 'aria-live': 'polite' });
      const grid = h('div', { class: 'lab-live-grid', 'data-testid': 'lab-live' }, T.cpu.t, T.gpu.t, T.ram.t, T.disk.t, T.net.t, procs);
      root.append(h('div', { class: 'lab-live-top' }, h('p', { class: 'section-desc', text: 'Jede Sekunde neu – nur solange dieser Bereich offen ist. VELOX liest dafür nur Zähler von Windows (und bei NVIDIA nvidia-smi), es ändert nichts.' }), status), grid);
      function push(k, v) { hist[k].push(v === undefined ? null : v); if (hist[k].length > 90) hist[k].shift(); }
      function rowKV(k, v, na) { return h('div', { class: 'lab-kv' + (na ? ' is-na' : '') }, h('span', { text: k }), h('span', { class: 'mono', text: v })); }
      function render() {
        const s = last;
        if (!s) return;
        const c = s.cpu; const g = s.gpu; const r = s.ram; const d = s.disk; const n = s.net;
        // CPU
        T.cpu.value.textContent = c ? nf(c.total, 0) + ' %' : 'nicht lesbar';
        T.cpu.sub.textContent = (info && info.cpu && info.cpu.name) ? info.cpu.name : '';
        clear(T.cpu.body);
        if (c && Array.isArray(c.cores)) {
          const bars = h('div', { class: 'lab-cores', 'aria-label': 'Last pro Kern' });
          c.cores.forEach((v, i) => { const b = h('span', { class: 'lab-core', title: 'Thread ' + i + ': ' + nf(v, 0) + ' %' }, h('i')); b.firstChild.style.transform = 'scaleY(' + Math.max(0.02, Math.min(1, v / 100)) + ')'; bars.appendChild(b); });
          T.cpu.body.append(bars, rowKV('Treiber-Zeit (DPC / ISR)', c.dpc === null || c.dpc === undefined ? 'nicht lesbar' : nf(c.dpc, 2) + ' % / ' + nf(c.isr, 2) + ' %'));
        }
        // GPU
        const gi = (info && info.gpu) || {};
        T.gpu.value.textContent = g && g.load !== null && g.load !== undefined ? nf(g.load, 0) + ' %' : 'nicht lesbar';
        T.gpu.sub.textContent = gi.name || '';
        clear(T.gpu.body).append(
          rowKV('Videospeicher', g && g.vramUsedMB !== null && g.vramUsedMB !== undefined ? nf(g.vramUsedMB / 1024, 1) + (g.vramTotalMB ? ' / ' + nf(g.vramTotalMB / 1024, 1) : '') + ' GB' : 'nicht lesbar', !(g && g.vramUsedMB)),
          rowKV('Temperatur', g && g.tempC !== null && g.tempC !== undefined ? nf(g.tempC) + ' °C' : 'nicht lesbar', !(g && g.tempC)),
          rowKV('Takt', g && g.clockMHz ? nf(g.clockMHz) + ' MHz' : 'nicht lesbar', !(g && g.clockMHz)),
          rowKV('Leistung', g && g.powerW ? nf(g.powerW, 0) + ' W' : 'nicht lesbar', !(g && g.powerW)),
          h('p', { class: 'lab-source', text: gi.source === 'nvidia-smi' ? 'Quelle: nvidia-smi (NVIDIA-Treiber)' : gi.note || 'Quelle: Windows-Leistungsindikatoren' }));
        // RAM
        T.ram.value.textContent = r ? nf(r.usedGB, 1) + ' GB' : 'nicht lesbar';
        T.ram.sub.textContent = r ? 'von ' + nf(r.totalGB, 0) + ' GB · ' + nf(100 * r.usedGB / Math.max(1, r.totalGB), 0) + ' % belegt' : '';
        clear(T.ram.body);
        // disk / net
        T.disk.value.textContent = d ? nf((d.readMBs || 0) + (d.writeMBs || 0), 1) + ' MB/s' : 'nicht lesbar';
        T.disk.sub.textContent = d ? 'Lesen ' + nf(d.readMBs, 1) + ' · Schreiben ' + nf(d.writeMBs, 1) + ' MB/s' : '';
        T.net.value.textContent = n ? nf(n.downMbit, n.downMbit < 10 ? 2 : 0) + ' Mbit/s' : 'nicht lesbar';
        T.net.sub.textContent = n ? '↓ ' + nf(n.downMbit, 2) + ' · ↑ ' + nf(n.upMbit, 2) + ' Mbit/s' : '';
        // processes
        const pl = clear(procs.querySelector('.lab-proc-list'));
        pl.appendChild(h('div', { class: 'lab-proc is-head' }, h('span', { text: 'Programm' }), h('span', { text: 'CPU' }), h('span', { text: 'RAM' })));
        for (const p of (s.procs || [])) pl.appendChild(h('div', { class: 'lab-proc' }, h('span', { class: 'lab-proc-name', text: p.name }), h('span', { class: 'mono', text: nf(p.cpu, 1) + ' %' }), h('span', { class: 'mono', text: nf(p.ramMB) + ' MB' })));
        drawAll();
      }
      function drawAll() {
        drawSpark(T.cpu.canvas, hist.cpu, { max: 100 });
        drawSpark(T.gpu.canvas, hist.gpu, { max: 100 });
        drawSpark(T.ram.canvas, hist.ram, { max: 100 });
        drawSpark(T.disk.canvas, hist.disk, { max: 50 });
        drawSpark(T.net.canvas, hist.net, { max: 10 });
      }
      async function tick() {
        timer = null;
        if (!alive) return;
        if (document.visibilityState === 'visible') {
          try {
            const m = await labApi.monitor(seq);
            if (!alive) return;
            info = m;
            for (const s of m.samples || []) {
              seq = Math.max(seq, s.seq || 0);
              push('cpu', s.cpu ? s.cpu.total : null); push('gpu', s.gpu ? s.gpu.load : null);
              push('ram', s.ram ? 100 * s.ram.usedGB / Math.max(1, s.ram.totalGB) : null);
              push('disk', s.disk ? (s.disk.readMBs || 0) + (s.disk.writeMBs || 0) : null); push('net', s.net ? s.net.downMbit : null);
              last = s;
            }
            if (m.seq < seq) seq = 0;   // the backend restarted
            status.textContent = (m.simulated ? 'Testmodus: Beispielwerte · ' : '') + (last ? 'aktualisiert ' + new Date(last.t).toLocaleTimeString('de-DE') : 'Werte kommen gleich …');
            render();
          } catch (e) { status.textContent = 'Keine Werte: ' + e.message; }
        }
        if (alive) timer = setTimeout(tick, 1000);
      }
      const vis = () => { if (document.visibilityState === 'visible' && alive && !timer) tick(); };
      document.addEventListener('visibilitychange', vis);
      const ro = new ResizeObserver(() => drawAll());
      ro.observe(grid);
      window.addEventListener('vx-themechange', drawAll);
      tick();
      return () => { alive = false; if (timer) clearTimeout(timer); document.removeEventListener('visibilitychange', vis); ro.disconnect(); window.removeEventListener('vx-themechange', drawAll); };
    }

    // ============================================================ Netz-Check
    function renderNet(root) {
      const want = new Set(['cloudflare', 'google']);
      let custom = ''; try { custom = localStorage.getItem('velox.lab.server') || ''; } catch { custom = ''; }
      const targets = h('div', { class: 'chip-row', role: 'group', 'aria-label': 'Ziele' });
      const serverIn = h('input', { class: 'input mono', type: 'text', placeholder: 'Dein Server, z. B. 123.45.67.89:30120', 'aria-label': 'Eigener Server (IP:Port)', value: custom, spellcheck: 'false', autocomplete: 'off', 'data-testid': 'lab-net-server' });
      serverIn.addEventListener('input', () => { try { localStorage.setItem('velox.lab.server', serverIn.value.trim()); } catch { /* ignore */ } });
      const pingOut = h('div', { class: 'lab-ping-out', 'data-testid': 'lab-ping' });
      const bbOut = h('div', { class: 'lab-bb-out', 'data-testid': 'lab-bb' });
      const dnsOut = h('div', { class: 'lab-dns-out', 'data-testid': 'lab-dns' });
      const pingBtn = button({ label: 'Ping messen', icon: 'play', variant: 'primary', cls: 'btn-brand', onClick: () => ping(), attrs: { 'data-testid': 'lab-ping-start' } });
      const bbBtn = button({ label: 'Bufferbloat testen', icon: 'play', variant: 'secondary', onClick: () => bloat(), attrs: { 'data-testid': 'lab-bb-start' } });
      const dnsBtn = button({ label: 'DNS vergleichen', icon: 'play', variant: 'secondary', onClick: () => dnsBench(), attrs: { 'data-testid': 'lab-dns-start' } });
      const regionNote = h('p', { class: 'lab-fine' });
      root.append(
        card('lab-net-ping', head('Ping, Jitter, Paketverlust', '20 Pakete pro Ziel. Jitter = wie stark der Ping von Paket zu Paket schwankt – genau das spürst du als Lag.', pingBtn),
          h('div', { class: 'lab-net-targets' }, targets, serverIn), regionNote, pingOut),
        card('lab-net-bb', head('Bufferbloat', 'Was passiert mit deinem Ping, wenn jemand im Haushalt etwas herunterlädt? VELOX lädt kurz selbst voll und misst den Ping dabei.', bbBtn), bbOut),
        card('lab-net-dns', head('DNS-Vergleich', 'Wer übersetzt Namen wie „fivem.net“ am schnellsten in Adressen? Der DNS macht Seiten und Server-Listen schneller – nicht den Ping im Spiel.', dnsBtn), dnsOut));
      function fillTargets() {
        clear(targets);
        for (const t of ((lab && lab.net && lab.net.targets) || [])) {
          const c = h('button', { class: 'chip', type: 'button', 'aria-pressed': String(want.has(t.id)), title: t.desc || '', 'data-target': t.id }, h('span', { class: 'chip-dot' }), h('span', { text: t.label + ' ' }), h('span', { class: 'mono lab-chip-ip', text: t.host }));
          c.addEventListener('click', () => { if (want.has(t.id)) want.delete(t.id); else want.add(t.id); c.setAttribute('aria-pressed', String(want.has(t.id))); });
          targets.appendChild(c);
        }
        regionNote.textContent = (lab && lab.net && lab.net.regionNote) || '';
      }
      async function ping() {
        const srv = serverIn.value.trim();
        if (!want.size && !srv) { toast({ type: 'warn', title: 'Kein Ziel', text: 'Wähle mindestens ein Ziel oder trag deinen Server ein.' }); return; }
        const job = await ctx.runJob('lab-net', { targets: Array.from(want), custom: srv, count: 20 }, { quiet: true, title: 'Ping wird gemessen' });
        if (job && job.status === 'done') renderPing(job.result);
      }
      function renderPing(r) {
        clear(pingOut);
        const tbl = h('div', { class: 'lab-net-table', role: 'table', 'aria-label': 'Ping-Ergebnis' },
          h('div', { class: 'lab-net-row is-head', role: 'row' }, ...['Ziel', 'Ø Ping', 'Min / Max', 'Jitter', 'Verlust'].map(t => h('span', { role: 'columnheader', text: t }))));
        for (const t of r.targets || []) {
          const s = t.stats || {};
          tbl.appendChild(h('div', { class: 'lab-net-row is-' + t.tone, role: 'row', 'data-target': t.id },
            h('span', { role: 'rowheader', class: 'lab-net-name' }, h('b', { text: t.label }), t.method === 'tcp' ? badge('TCP', 'info') : null, t.server && t.server.name ? h('span', { class: 'lab-net-server', text: t.server.name + ' · ' + t.server.players + ' / ' + t.server.maxPlayers + ' Spieler' }) : null),
            h('span', { role: 'cell', class: 'mono lab-big', text: s.avgMs === null || s.avgMs === undefined ? '–' : nf(s.avgMs, 1) + ' ms' }),
            h('span', { role: 'cell', class: 'mono', text: s.minMs === null || s.minMs === undefined ? '–' : nf(s.minMs, 0) + ' / ' + nf(s.maxMs, 0) }),
            h('span', { role: 'cell', class: 'mono', text: s.jitterMs === null || s.jitterMs === undefined ? '–' : nf(s.jitterMs, 1) + ' ms' }),
            h('span', { role: 'cell', class: 'mono', text: nf(s.lossPct, 1) + ' %' })));
          tbl.appendChild(h('div', { class: 'lab-net-verdict', role: 'row' }, h('span', { role: 'cell' }, noteRow(t.tone, t.verdict))));
        }
        pingOut.append(tbl);
        if ((r.targets || []).some(t => t.method === 'tcp')) pingOut.appendChild(h('p', { class: 'lab-fine', text: 'TCP = der Server blockt normales Ping (ICMP) – VELOX misst stattdessen, wie lange der Verbindungsaufbau zum Port dauert. Das ist ehrlich vergleichbar, nur minimal höher.' }));
        if (r.simulated) pingOut.appendChild(h('p', { class: 'lab-fine', text: 'Testmodus: Beispielwerte, es wurde nichts gesendet.' }));
      }
      async function bloat() {
        const ok = await confirmDialog({ title: 'Bufferbloat-Test starten?', icon: 'wifi', text: 'Der Test dauert etwa 25 Sekunden und lädt dabei bis zu ca. 360 MB über Cloudflares offiziellen Speedtest (speed.cloudflare.com). Bei begrenztem Datenvolumen (Handy-Hotspot) lieber nicht. Schließ Downloads und Streams, damit das Ergebnis stimmt.', confirmLabel: 'Test starten' });
        if (!ok) return;
        const job = await ctx.runJob('lab-bufferbloat', {}, { quiet: true, title: 'Bufferbloat-Test läuft' });
        if (job && job.status === 'done') renderBloat(job.result);
      }
      function renderBloat(r) {
        clear(bbOut);
        const g = String(r.grade || '?');
        bbOut.append(h('div', { class: 'lab-bb' },
          h('div', { class: 'lab-grade is-' + g.replace('+', 'p').toLowerCase(), 'data-testid': 'lab-grade', 'aria-label': 'Note ' + g }, h('span', { text: g })),
          h('div', { class: 'lab-bb-text' },
            h('p', { class: 'lab-bb-lead', text: r.text }),
            h('div', { class: 'lab-stats is-compact' },
              stat('Ruhe-Ping', nf((r.idle || {}).medianMs, 0) + ' ms', 'Median ohne Last'),
              stat('Beim Download', '+' + nf((r.download || {}).addedMs, 0) + ' ms', nf((r.download || {}).mbit, 0) + ' Mbit/s'),
              stat('Beim Upload', '+' + nf((r.upload || {}).addedMs, 0) + ' ms', nf((r.upload || {}).mbit, 0) + ' Mbit/s')))),
        h('p', { class: 'lab-fine', text: 'Noten wie beim Waveform-Test: A+ unter 5 ms zusätzlicher Verzögerung, A unter 30, B unter 60, C unter 200, D unter 400 ms. Messpunkte: ' + (r.source || 'speed.cloudflare.com') + (r.simulated ? ' · Testmodus: Beispielergebnis' : ' · verbraucht: ca. ' + nf(r.usedMB) + ' MB') }));
      }
      async function dnsBench() {
        const job = await ctx.runJob('lab-dns-bench', {}, { quiet: true, title: 'DNS-Server werden verglichen' });
        if (job && job.status === 'done') renderDns(job.result);
      }
      function appliedDns() { return ((lab && lab.net && lab.net.resolvers) || []).find(x => x.tweak && ctx.state.statuses[x.tweak] === 'applied') || null; }
      let lastDns = null;
      function renderDns(r) {
        lastDns = r;
        clear(dnsOut);
        const worst = (r.resolvers || []).filter(x => x.medianMs !== null && x.medianMs !== undefined).reduce((m, x) => Math.max(m, x.medianMs), 0) || 1;
        const list = h('div', { class: 'lab-dns-list' });
        for (const x of r.resolvers || []) {
          const bar = h('span', { class: 'lab-dns-bar' }, h('i'));
          bar.firstChild.style.transform = 'scaleX(' + (x.medianMs ? Math.max(0.03, x.medianMs / worst) : 0) + ')';
          list.appendChild(h('div', { class: 'lab-dns-row' + (x.fastest ? ' is-fastest' : ''), 'data-resolver': x.id },
            h('span', { class: 'lab-dns-name' }, h('b', { text: x.label }), h('span', { class: 'mono muted', text: x.ip }), x.current ? badge('Aktuell', 'info') : null, x.fastest ? badge('Am schnellsten', 'ok', 'trophy') : null),
            bar,
            h('span', { class: 'mono lab-big', text: x.medianMs === null || x.medianMs === undefined ? 'keine Antwort' : nf(x.medianMs, 1) + ' ms' }),
            h('span', { class: 'mono muted', text: x.misses ? x.misses + ' von ' + x.queries + ' ohne Antwort' : 'alle ' + x.queries + ' beantwortet' })));
        }
        dnsOut.append(list, h('p', { class: 'lab-fine', text: 'Median über ' + r.domains + ' bekannte Domains, je zweimal abgefragt – direkt beim jeweiligen Server, ohne Windows-Zwischenspeicher. Erste Abfrage (noch nicht im Speicher des DNS) zählt mit.' + (r.simulated ? ' Testmodus: Beispielwerte.' : '') }));
        const fast = (r.resolvers || []).find(x => x.fastest);
        const applied = appliedDns();
        const actions = h('div', { class: 'lab-dns-actions' });
        if (fast && !fast.current && fast.tweak) {
          const t = ctx.byId.get(fast.tweak);
          const gain = r.gainMs ? ' – im Median ' + nf(r.gainMs, 1) + ' ms schneller als dein aktueller' : '';
          actions.append(h('p', { text: fast.label + ' ist am schnellsten' + gain + '.' }),
            button({ label: fast.label + ' als DNS einstellen', icon: 'bolt', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'lab-dns-set' }, onClick: () => setDns(fast, t) }));
        } else if (fast && fast.current) actions.append(noteRow('good', 'Dein aktueller DNS ist schon der schnellste – nichts zu tun.'));
        if (applied) actions.append(h('div', { class: 'lab-dns-applied' }, h('p', { text: 'VELOX hat deinen DNS auf ' + applied.label + ' gestellt.' }), button({ label: 'Zurück auf automatisch', icon: 'undo', variant: 'ghost', size: 'sm', onClick: () => resetDns(applied) })));
        if (actions.childNodes.length) dnsOut.appendChild(actions);
      }
      async function setDns(fast, t) {
        const prev = appliedDns();
        const ok = await confirmDialog({
          title: fast.label + ' als DNS einstellen?', icon: 'wifi',
          text: 'VELOX stellt den DNS aller echten Netzwerkkarten auf ' + fast.label + ' (' + fast.ip + '). Gesichert – unter „Sicherungen“ oder hier mit „Zurück auf automatisch“ jederzeit rückgängig.',
          body: t && t.warning ? h('div', { class: 'risk-list' }, h('div', { class: 'risk-item' }, icon('info', 16), h('div', {}, h('strong', { text: 'Gut zu wissen' }), h('p', { text: t.warning })))) : null,
          confirmLabel: 'Einstellen'
        });
        if (!ok) return;
        if (prev && prev.tweak !== fast.tweak) {
          const j0 = await ctx.runJob('revert', { ids: [prev.tweak], label: 'Gaming Lab: DNS ' + prev.label + ' zurück' }, { quiet: true });
          if (!j0 || j0.status !== 'done') return;
        }
        const job = await ctx.runJob('apply', { ids: [fast.tweak], label: 'Gaming Lab: DNS ' + fast.label, purpose: 'toggles' }, {});
        if (job && job.status === 'done' && lastDns) { await loadState(); renderDns(lastDns); }
      }
      async function resetDns(applied) {
        const job = await ctx.runJob('revert', { ids: [applied.tweak], label: 'Gaming Lab: DNS automatisch' }, {});
        if (job && job.status === 'done') { const a = dnsOut.querySelector('.lab-dns-applied'); if (a) a.remove(); }
      }
      (async () => { if (!lab) await loadState(); if (root.isConnected) fillTargets(); })();
      return null;
    }

    // ============================================================ Spielmodus
    function renderMode(root) {
      let rules = ((lab && lab.rules) || []).map(r => JSON.parse(JSON.stringify(r)));
      let saveTimer = null; let poll = null; let alive = true;
      const statusBox = h('div', { class: 'lab-gm-status', 'data-testid': 'lab-gm-status', 'aria-live': 'polite' });
      const rulesBox = h('div', { class: 'lab-rules', 'data-testid': 'lab-rules' });
      const addSel = h('select', { class: 'select', 'aria-label': 'Spiel für eine neue Regel' });
      const addBtn = button({ label: 'Regel anlegen', icon: 'plus', variant: 'secondary', onClick: () => addRule(), attrs: { 'data-testid': 'lab-rule-add' } });
      const saved = h('span', { class: 'lab-saved muted', 'aria-live': 'polite' });
      const simBox = h('div', { class: 'lab-sim-box' });
      const x3dBox = h('div', { class: 'lab-x3d', 'data-testid': 'lab-x3d' });
      const logBox = h('details', { class: 'lab-log' });
      root.append(card('lab-gm-card', statusBox),
        card('lab-rules-card', head('Regeln pro Spiel', 'Startet eines dieser Spiele, schaltet VELOX den Spielmodus ein – und alles wieder zurück, sobald du das Spiel schließt oder VELOX beendest.', saved),
          h('div', { class: 'lab-add-rule' }, addSel, addBtn), rulesBox, simBox),
        card('lab-x3d-card', head('CPU-Zuweisung für Ryzen X3D', 'Bei Ryzen X3D mit zwei Chiplets hat nur eines den großen Spiele-Cache.'), x3dBox),
        logBox);
      function gamesList() { return (ctx.cache.games || ctx.settings.games || []).filter(g => g && g.exe); }
      function fillAdd() {
        clear(addSel);
        const have = new Set(rules.map(r => r.exe.toLowerCase()));
        const games = gamesList().filter(g => !have.has(String(g.exe).toLowerCase()));
        addSel.appendChild(h('option', { value: '', text: games.length ? 'Spiel wählen …' : 'Erst unter „Spiele“ erkennen lassen' }));
        for (const g of games) addSel.appendChild(h('option', { value: g.exe, text: g.name, dataset: { name: g.name } }));
      }
      function persist() {
        clearTimeout(saveTimer);
        saved.textContent = 'Speichert …';
        saveTimer = setTimeout(async () => {
          try { const r = await labApi.rules(rules); rules = r.rules || rules; if (lab) { lab.rules = rules; lab.gamemode = r.gamemode || lab.gamemode; } saved.textContent = 'Gespeichert'; renderStatus(); }
          catch (e) { saved.textContent = ''; toast({ type: 'error', title: 'Regel nicht gespeichert', text: e.message }); }
        }, 350);
      }
      function addRule() {
        const exe = addSel.value;
        if (!exe) { toast({ type: 'info', title: 'Welches Spiel?', text: 'Wähle oben ein Spiel. Fehlt es, lass VELOX auf der Seite „Spiele“ danach suchen.' }); return; }
        const o = addSel.selectedOptions[0];
        const cpu = (lab && lab.cpu) || {};
        rules.push({ exe, name: (o && o.dataset.name) || exe.replace(/\.exe$/i, ''), enabled: true, power: cpu.x3d !== 'dual', priority: 'high', quiet: true, apps: [], timer: false, purge: false, purgeMB: 1024, x3d: !!cpu.dual });
        persist(); renderRules(); fillAdd();
      }
      function opt(title, desc, control, extra) {
        return h('div', { class: 'lab-opt' }, h('div', { class: 'lab-opt-text' }, h('span', { class: 'lab-opt-title', text: title }), h('span', { class: 'lab-opt-desc', text: desc }), extra || null), control);
      }
      function renderRules() {
        clear(rulesBox);
        const cpu = (lab && lab.cpu) || {};
        if (!rules.length) { rulesBox.appendChild(emptyState({ icon: 'gamepad', title: 'Noch keine Regel', text: 'Leg oben für dein Spiel eine Regel an – zum Beispiel FiveM oder GTA V. Ab dann schaltet VELOX beim Spielstart von selbst um.' })); return; }
        for (const r of rules) {
          const sw = (key, label) => toggle({ checked: !!r[key], label, onChange: (v) => { r[key] = v; persist(); return true; } });
          const del = iconButton({ icon: 'trash', label: 'Regel löschen', onClick: async () => {
            if (!(await confirmDialog({ title: 'Regel löschen?', text: 'Der Spielmodus startet für ' + r.name + ' dann nicht mehr von selbst.', confirmLabel: 'Löschen', danger: true }))) return;
            rules = rules.filter(x => x !== r); persist(); renderRules(); fillAdd();
          } });
          const prio = segmented({ label: 'Priorität', value: r.priority, options: [{ value: 'none', label: 'Normal' }, { value: 'abovenormal', label: 'Höher' }, { value: 'high', label: 'Hoch' }], onChange: (v) => { r.priority = v; persist(); } });
          const apps = h('div', { class: 'lab-apps' });
          const fillApps = () => {
            clear(apps);
            for (const a of r.apps) {
              const rm = h('button', { class: 'icon-btn lab-app-x', type: 'button', 'aria-label': a.name + ' entfernen' }, icon('x', 12));
              rm.addEventListener('click', () => { r.apps = r.apps.filter(x => x !== a); persist(); fillApps(); });
              apps.appendChild(h('span', { class: 'lab-app' }, h('span', { text: a.name }), h('span', { class: 'lab-app-mode', text: a.mode === 'close' ? 'schließen' : 'pausieren' }), rm));
            }
            const add = button({ label: 'App wählen', icon: 'plus', variant: 'ghost', size: 'sm', onClick: () => pickApp(r, fillApps) });
            apps.appendChild(add);
          };
          fillApps();
          const purgeMb = h('input', { class: 'input mono lab-mb', type: 'number', min: '256', max: '16384', step: '256', value: String(r.purgeMB || 1024), 'aria-label': 'Grenze in MB' });
          purgeMb.addEventListener('change', () => { r.purgeMB = Math.max(256, Math.min(16384, Number(purgeMb.value) || 1024)); purgeMb.value = String(r.purgeMB); persist(); });
          const dual = cpu.x3d === 'dual';
          const body = h('div', { class: 'lab-rule-body' },
            opt('Energieplan „Höchstleistung“', dual ? 'Bei deinem Ryzen X3D mit zwei Chiplets bleibt der Plan auf „Ausbalanciert“ – AMD braucht ihn, damit Spiele auf den Cache-Kernen laufen.' : 'Nur während das Spiel läuft. Danach wieder dein bisheriger Plan.', dual ? badge('Bleibt aus', 'info') : sw('power', 'Energieplan Höchstleistung')),
            opt('Priorität des Spiels', 'Hilft, wenn im Hintergrund viel läuft. Manche Anti-Cheat-Systeme erlauben das nicht – dann steht es im Protokoll.', prio),
            opt('Benachrichtigungen stumm', 'Keine Windows-Banner mitten im Spiel. Danach wieder wie vorher.', sw('quiet', 'Benachrichtigungen stumm')),
            opt('Apps pausieren oder schließen', 'Nur Apps, die du hier wählst. Pausierte Apps laufen nach dem Spiel weiter (Achtung: pausiertes Discord = kein Voice-Chat). Geschlossene startet VELOX nicht neu.', h('span'), apps),
            opt('Timer-Auflösung 0,5 ms', 'Ehrlich: Seit Windows 10 (2004) gilt das pro Programm – es beschleunigt nur VELOX selbst. Systemweit wirkt es auf Windows 11 nur mit dem Tweak „Timer-Auflösung wieder systemweit“.', sw('timer', 'Timer-Auflösung')),
            opt('Standby-RAM leeren', 'Wenn weniger als die Grenze frei ist, leert VELOX die Standby-Liste (höchstens alle 30 s). Hilft nur bei seltenen Rucklern mit wenig RAM – sonst macht Windows das selbst gut.', sw('purge', 'Standby-RAM leeren'), h('label', { class: 'lab-mb-row' }, h('span', { text: 'Grenze' }), purgeMb, h('span', { text: 'MB frei' }))),
            cpu.dual ? opt('Spiel auf die Cache-Kerne (X3D)', 'Legt das Spiel fest auf das Chiplet mit dem 3D-V-Cache – wie Process Lasso. Nur nötig, wenn AMDs Treiber das Spiel nicht erkennt.', sw('x3d', 'Cache-Kerne')) : null);
          const enabled = toggle({ checked: !!r.enabled, label: 'Regel für ' + r.name + ' aktiv', onChange: (v) => { r.enabled = v; persist(); ruleCard.classList.toggle('is-off', !v); return true; } });
          const ruleCard = h('article', { class: 'lab-rule' + (r.enabled ? '' : ' is-off'), 'data-exe': r.exe },
            h('header', { class: 'lab-rule-head' }, h('div', { class: 'lab-rule-titles' }, h('h3', { text: r.name }), h('span', { class: 'mono muted', text: r.exe })), enabled, del),
            body);
          rulesBox.appendChild(ruleCard);
        }
        renderSim();
      }
      async function pickApp(rule, done) {
        let list = [];
        try { list = (await labApi.processes()).processes || []; } catch (e) { toast({ type: 'error', title: 'Apps nicht lesbar', text: e.message }); return; }
        const have = new Set(rule.apps.map(a => a.exe.toLowerCase()));
        let mode = 'suspend';
        const body = h('div', { class: 'lab-pick' },
          segmented({ label: 'Was passieren soll', value: 'suspend', options: [{ value: 'suspend', label: 'Pausieren' }, { value: 'close', label: 'Schließen' }], onChange: (v) => { mode = v; } }),
          h('div', { class: 'lab-pick-list' }, ...(list.length ? list : []).filter(p => !have.has(p.exe.toLowerCase())).map(p => {
            const b = h('button', { class: 'lab-pick-item', type: 'button' }, h('span', { class: 'lab-pick-name', text: p.name }), h('span', { class: 'mono muted', text: p.exe + ' · ' + nf(p.ramMB) + ' MB' }));
            b.addEventListener('click', () => { rule.apps.push({ exe: p.exe, name: p.name, mode }); persist(); done(); d.close(true); });
            return b;
          })),
          list.length ? null : h('p', { class: 'muted', text: 'Gerade läuft keine App, die VELOX pausieren dürfte.' }),
          h('p', { class: 'lab-fine', text: 'Windows-Teile, Virenschutz, Anti-Cheat und Launcher, die dein Spiel braucht (Steam, Epic, Rockstar …), stehen absichtlich nicht in der Liste.' }));
        const d = dialog({ title: 'App für ' + rule.name + ' wählen', icon: 'layers', body, wide: true });
      }
      function renderSim() {
        clear(simBox);
        if (!(lab && lab.simulate) || !rules.length) return;
        const gm = (lab && lab.gamemode) || {};
        const running = new Set((gm.simGames || []).map(x => x.toLowerCase()));
        simBox.append(h('p', { class: 'lab-fine', text: 'Testmodus: Hier kannst du so tun, als würde ein Spiel starten – der Spielmodus reagiert dann wie auf einem echten PC, ändert aber nichts.' }),
          h('div', { class: 'chip-row' }, ...rules.map(r => {
            const on = running.has(r.exe.toLowerCase());
            return button({ label: (on ? 'Spielende simulieren: ' : 'Spielstart simulieren: ') + r.name, icon: on ? 'x' : 'play', variant: 'ghost', size: 'sm', attrs: { 'data-testid': 'lab-sim-' + r.exe.toLowerCase() }, onClick: async () => {
              try { await labApi.simGame(r.exe, !on); } catch (e) { toast({ type: 'error', title: 'Nicht möglich', text: e.message }); return; }
              toast({ type: 'info', title: on ? 'Spiel „beendet“' : 'Spiel „gestartet“', text: 'Der Spielmodus reagiert in wenigen Sekunden.' });
              setTimeout(refresh, 600);
            } });
          })));
      }
      function renderStatus() {
        const gm = (lab && lab.gamemode) || {};
        clear(statusBox);
        if (gm.active && gm.session) {
          const s = gm.session;
          const stop = button({ label: 'Jetzt beenden', icon: 'x', variant: 'secondary', attrs: { 'data-testid': 'lab-gm-stop' }, onClick: async () => { try { await labApi.stopGame(); toast({ type: 'info', title: 'Spielmodus wird beendet', text: 'Alles wird zurückgesetzt.' }); setTimeout(refresh, 800); } catch (e) { toast({ type: 'error', title: 'Nicht möglich', text: e.message }); } } });
          statusBox.append(h('div', { class: 'lab-gm-head is-active' },
            h('span', { class: 'lab-gm-icon' }, icon('gamepad', 22)),
            h('div', { class: 'lab-gm-titles' }, h('span', { class: 'eyebrow', text: s.simulated ? 'Spielmodus aktiv · Testmodus' : 'Spielmodus aktiv' }), h('h2', { class: 'lab-gm-title', text: s.game }), h('p', { class: 'muted', text: 'seit ' + fmtClock(s.since) + (s.purges ? ' · Standby-Liste ' + s.purges + '× geleert' : '') })),
            stop),
          h('ul', { class: 'lab-actions' }, ...(s.actions || []).map(a => h('li', { class: 'lab-action is-' + a.status },
            icon(a.status === 'fail' ? 'alert' : a.status === 'skip' ? 'minus' : 'check', 15),
            h('span', { class: 'lab-action-label', text: a.label }), a.note ? h('span', { class: 'lab-action-note', text: a.note }) : null))));
        } else {
          const txt = gm.watching ? 'Wartet auf ein Spiel – sobald eines deiner Regel-Spiele startet, geht es los.' : 'Noch keine aktive Regel. Leg unten eine an.';
          statusBox.append(h('div', { class: 'lab-gm-head' },
            h('span', { class: 'lab-gm-icon' }, icon('gamepad', 22)),
            h('div', { class: 'lab-gm-titles' }, h('span', { class: 'eyebrow', text: 'Spielmodus' }), h('h2', { class: 'lab-gm-title', text: gm.watching ? 'Bereit' : 'Aus' }), h('p', { class: 'muted', text: txt }))));
          if (gm.lastEnded) {
            const l = gm.lastEnded;
            statusBox.appendChild(h('p', { class: 'lab-last', text: 'Zuletzt: ' + l.game + ' · ' + fmtWhen(l.started) + ' · ' + fmtSec(l.durationSec) + ' · ' + l.reason + (l.problems && l.problems.length ? ' · ' + l.problems.join(', ') : ' · alles zurückgesetzt') }));
          }
        }
        clear(logBox).append(h('summary', { text: 'Protokoll des Spielmodus (' + (gm.log || []).length + ')' }),
          h('div', { class: 'lab-log-list' }, ...((gm.log || []).slice().reverse().map(l => h('div', { class: 'lab-log-line is-' + l.level }, h('span', { class: 'mono', text: l.t }), h('span', { text: l.msg }))))));
        if (!(gm.log || []).length) logBox.appendChild(h('p', { class: 'muted', text: 'Noch nichts passiert.' }));
      }
      function renderX3d() {
        const cpu = (lab && lab.cpu) || {};
        clear(x3dBox);
        x3dBox.append(h('p', { class: 'lab-x3d-name', text: cpu.name || 'Prozessor' }));
        if ((cpu.ccds || []).length) {
          const row = h('div', { class: 'lab-ccds' });
          for (const c of cpu.ccds) {
            row.appendChild(h('div', { class: 'lab-ccd' + (c.vcache ? ' is-vcache' : '') },
              h('span', { class: 'lab-ccd-label', text: (cpu.ccds.length > 1 ? 'Chiplet ' + (c.index + 1) : 'Alle Kerne') }),
              h('span', { class: 'lab-ccd-l3 mono', text: c.l3MB + ' MB L3' }),
              h('span', { class: 'lab-ccd-threads mono', text: 'Threads ' + c.firstThread + '–' + c.lastThread }),
              c.vcache && cpu.x3d !== 'none' ? badge('3D-V-Cache', 'ok', 'star') : null));
          }
          x3dBox.appendChild(row);
        }
        x3dBox.appendChild(noteRow(cpu.dual ? 'info' : 'good', cpu.note || ''));
      }
      async function refresh() {
        if (!alive) return;
        await loadState();
        if (!alive || !root.isConnected) return;
        renderStatus(); renderSim();
      }
      (async () => {
        if (!lab) await loadState();
        if (!alive) return;
        rules = ((lab && lab.rules) || []).map(r => JSON.parse(JSON.stringify(r)));
        renderStatus(); renderRules(); renderX3d(); fillAdd();
        if (!gamesList().length) {
          const job = await ctx.runJob('games-detect', {}, { overlay: false, quiet: true, quietBusy: true });
          if (job && job.status === 'done') { ctx.cache.games = (job.result && job.result.games) || []; if (alive) fillAdd(); }
        }
      })();
      const loop = () => { poll = setTimeout(async () => { if (document.visibilityState === 'visible') await refresh(); if (alive) loop(); }, 2500); };
      loop();
      return () => { alive = false; clearTimeout(poll); if (saveTimer) { clearTimeout(saveTimer); labApi.rules(rules).catch(() => {}); } };
    }

    // ============================================================ Latenz
    function renderLatency(root) {
      const out = h('div', { class: 'lab-lat-out', 'data-testid': 'lab-latency' });
      const runBtn = button({ label: 'Latenz-Check starten', icon: 'play', variant: 'primary', cls: 'btn-brand', onClick: () => run(), attrs: { 'data-testid': 'lab-lat-start' } });
      // ---- mouse polling rate (pointer events in this page)
      const pad = h('div', { class: 'lab-mouse-pad', tabindex: '0', role: 'img', 'aria-label': 'Testfläche für die Maus-Abfragerate', 'data-testid': 'lab-mouse-pad' },
        h('span', { class: 'lab-mouse-hint', text: 'Bewege die Maus hier zügig im Kreis' }));
      const hzNow = h('span', { class: 'lab-hz', 'data-testid': 'lab-hz', text: '–' });
      const hzBest = h('span', { class: 'lab-hz-sub', text: 'noch keine Messung' });
      const reset = button({ label: 'Neu messen', icon: 'refresh', variant: 'ghost', size: 'sm', onClick: () => { times.length = 0; best = []; hzNow.textContent = '–'; hzBest.textContent = 'noch keine Messung'; } });
      root.append(
        card('lab-lat-card', head('Latenz-Check', 'Timer, Taktquelle und wie viel Zeit Treiber dem Prozessor stehlen – in etwa 4 Sekunden, ohne etwas zu ändern.', runBtn), out),
        card('lab-mouse-card', head('Maus-Abfragerate', 'Wie oft meldet deine Maus ihre Position? Gaming-Mäuse schaffen 1000 Hz und mehr.', reset),
          h('div', { class: 'lab-mouse' }, pad, h('div', { class: 'lab-mouse-out' }, hzNow, hzBest,
            h('p', { class: 'lab-fine', text: 'Gemessen über die Zeitstempel der Mausereignisse in diesem Fenster. Über etwa 1000 Hz kann der Browser Ereignisse zusammenfassen – dann zeigt der Test eher zu wenig. Für die Tastatur gibt es hier keinen Test.' })))));
      const times = []; let best = [];
      const STD = [125, 250, 500, 1000, 2000, 4000, 8000];
      const snap = (hz) => { const s = STD.find(x => Math.abs(hz - x) / x < 0.12); return s || null; };
      const take = (e) => {
        const list = typeof e.getCoalescedEvents === 'function' ? e.getCoalescedEvents() : [];
        if (list.length) for (const c of list) times.push(c.timeStamp); else times.push(e.timeStamp);
        if (times.length > 4000) times.splice(0, times.length - 4000);
      };
      const evt = 'onpointerrawupdate' in window ? 'pointerrawupdate' : 'pointermove';
      pad.addEventListener(evt, take);
      let lastCalc = 0;
      pad.addEventListener('pointermove', () => {
        const now = performance.now();
        if (now - lastCalc < 250) return;
        lastCalc = now;
        // the last 250 ms of uninterrupted movement
        const win = times.filter(t => t > now - 260);
        if (win.length < 8) return;
        let gap = 0; for (let i = 1; i < win.length; i++) gap = Math.max(gap, win[i] - win[i - 1]);
        if (gap > 40) return;
        const span = win[win.length - 1] - win[0];
        if (span <= 0) return;
        const hz = (win.length - 1) / span * 1000;
        best.push(hz); best.sort((a, b) => b - a); best = best.slice(0, 5);
        hzNow.textContent = fmtNumber(Math.round(hz)) + ' Hz';
        const top = best.length >= 3 ? (best[0] + best[1] + best[2]) / 3 : best[0];
        const s = snap(top);
        hzBest.textContent = 'Höchste stabile Rate: ' + fmtNumber(Math.round(top)) + ' Hz' + (s ? ' – passt zu ' + fmtNumber(s) + ' Hz' : '');
      });
      async function run() {
        const job = await ctx.runJob('lab-latency', {}, { quiet: true, title: 'Latenz-Check' });
        if (job && job.status === 'done') show(job.result);
      }
      function show(r) {
        clear(out);
        const t = r.timer || {};
        out.append(h('div', { class: 'lab-lat-grid' },
          h('div', { class: 'lab-lat-box' }, h('span', { class: 'eyebrow', text: 'Timer-Auflösung' }),
            h('div', { class: 'lab-stats is-compact' }, stat('Jetzt', nf(t.currentMs, 3) + ' ms'), stat('Feinste', nf(t.finestMs, 3) + ' ms'), stat('Gröbste', nf(t.coarsestMs, 3) + ' ms')),
            h('p', { class: 'lab-fine', text: r.timerNote }),
            r.win11 ? h('p', { class: 'lab-fine', text: 'Systemweite Timer-Anfragen (Windows 11): ' + (r.globalTimerRequests === 1 ? 'an' : 'aus (Standard)') }) : null),
          h('div', { class: 'lab-lat-box' }, h('span', { class: 'eyebrow', text: 'Taktquelle (Boot-Einstellungen)' }),
            h('div', { class: 'lab-bcd' }, ...(r.bcd || []).map(b => h('div', { class: 'lab-bcd-row' },
              h('span', { text: b.label }), h('span', { class: 'mono', text: b.state === 'unknown' ? 'nicht lesbar' : b.value === null || b.value === undefined ? 'Windows-Standard' : String(b.value) }),
              b.state === 'set' ? badge('verändert', 'warn') : b.state === 'default' ? badge('Standard', 'ok') : badge('?', 'info')))),
            ...(r.bcd || []).filter(b => b.hint).map(b => noteRow('warn', b.hint)),
            h('p', { class: 'lab-fine', text: 'HPET-Gerät: ' + (r.hpet && r.hpet.present === false ? 'nicht vorhanden' : r.hpet && r.hpet.enabled === false ? 'im Geräte-Manager deaktiviert' : 'vorhanden und aktiv (Standard)') + '. Zurücksetzen geht über „Detweak“ oder die Latenz-Tweaks.' }))),
        h('div', { class: 'lab-lat-box' }, h('span', { class: 'eyebrow', text: 'Treiber-Last: DPC und Interrupts pro Thread' }),
          noteRow(r.dpcVerdict === 'bad' ? 'bad' : r.dpcVerdict === 'warn' ? 'warn' : 'good', r.dpcText),
          r.dpc ? h('div', { class: 'lab-dpc', 'aria-label': 'DPC und ISR pro Thread' }, ...(r.dpc.cores || []).map(c => {
            const b = h('span', { class: 'lab-dpc-bar', title: 'Thread ' + c.i + ': DPC ' + nf(c.dpc, 2) + ' %, ISR ' + nf(c.isr, 2) + ' %' }, h('i', { class: 'is-dpc' }), h('i', { class: 'is-isr' }));
            const scale = 5; // 5 % = full height
            b.children[0].style.transform = 'scaleY(' + Math.min(1, c.dpc / scale) + ')';
            b.children[1].style.transform = 'scaleY(' + Math.min(1, (c.dpc + c.isr) / scale) + ')';
            return b;
          })) : null,
          r.dpc ? h('p', { class: 'lab-legend' }, h('span', { class: 'lab-key is-main' }), h('span', { text: 'DPC' }), h('span', { class: 'lab-key is-alt' }), h('span', { text: 'Interrupts (ISR)' }), h('span', { text: '· volle Höhe = 5 % der Zeit · Ø ' + nf(r.dpc.avgDpc, 2) + ' % / ' + nf(r.dpc.avgIsr, 2) + ' %' })) : null,
          h('p', { class: 'lab-fine', text: r.dpcNote + (r.simulated ? ' Testmodus: Beispielwerte.' : '') })));
      }
      return () => { pad.removeEventListener(evt, take); };
    }

    // ---------------------------------------------------------------- go
    loadState().then(() => { if (el.isConnected) renderTab(); });
    return {
      destroy() {
        offGm();
        if (tabCleanup) { try { tabCleanup(); } catch { /* ignore */ } tabCleanup = null; }
      }
    };
  }
};
