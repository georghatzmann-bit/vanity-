// PC-Score 2.0 (VELOX 2.1): the card on the Übersicht. An honest 0-100 score computed by the backend
// (core/Score.ps1) from real signals only - the PC-Doktor grades, how much of the recommended package
// is switched on, the start-up load, disk health, foreign tweaks. Every component is explained, the
// history is a line chart on a canvas (colours read from the CSS variables at draw time, redrawn on
// "vx-themechange"), and "Was hat den Score verändert" names the real cause of the last move.
import { icon } from '../icons.js';
import { h, clear, button, append, fmtRelative, fmtDate, plural, parseDate, emptyState, toast } from '../ui.js';
import { request } from '../api.js';
import { countUp, animating, staggerIn } from '../motion.js';

const WORD = [[80, 'Stark eingestellt'], [60, 'Solide'], [40, 'Ausbaufähig'], [0, 'Viel Luft nach oben']];
const wordOf = (n) => (WORD.find(([min]) => n >= min) || WORD[3])[1];
const stateOf = (n) => (n >= 80 ? 'good' : n >= 50 ? 'warn' : 'bad');
const STATE_WORD = { good: 'gut', warn: 'ausbaufähig', bad: 'schwach', na: 'nicht gemessen' };
const de1 = new Intl.NumberFormat('de-DE', { maximumFractionDigits: 1, minimumFractionDigits: 0 });

/** Where a component sends you to improve (or to measure) it. */
const GO = {
  coverage: { label: 'Pakete öffnen', page: 'presets', icon: 'stack' },
  doctor: { label: 'PC-Doktor öffnen', page: 'doctor', icon: 'hz', opts: {} },
  disks: { label: 'PC-Doktor öffnen', page: 'doctor', icon: 'hz', opts: {} },
  startup: { label: 'Autostart öffnen', page: 'apps', icon: 'power', opts: {} },
  order: { label: 'Fremd-Tweaks prüfen', page: 'detweak', icon: 'undo', opts: {} }
};

function cssColors() {
  const cs = getComputedStyle(document.documentElement);
  const v = (n, d) => (cs.getPropertyValue(n) || '').trim() || d;
  const at = v('--accent-text', '#d6f23e'), hx = /^#([0-9a-f]{6})$/i.exec(at), rgbOf = hx ? [1, 3, 5].map(i => parseInt(hx[1].slice(i - 1, i + 1), 16)).join(',') : v('--accent-rgb', '214, 242, 62').split(/[\s,]+/).filter(Boolean).join(',');
  return { accent: at, accentRgb: rgbOf, text: v('--text', '#ece9e2'), muted: v('--muted', '#8e8b85'), faint: v('--faint', '#807d77'), line: v('--s4', '#2a2c31'), card: v('--s1', '#141518'), ok: v('--ok', '#3fc98a'), err: v('--err', '#f25a80') };
}

/**
 * The history chart. points = [{ at, score, reasonLabel }]. Returns { el, draw, setPoints, destroy }.
 * Own canvas drawing: the line (--accent), a soft area under it, 0/50/100 grid, first/last dates,
 * hover or arrow keys move a marker with a tooltip.
 */
export function scoreChart(points, { height = 188 } = {}) {
  const canvas = h('canvas', { class: 'sc-canvas', tabindex: '0', role: 'img', 'data-testid': 'score-chart' });
  const tip = h('div', { class: 'sc-tip', role: 'status', 'aria-live': 'polite', hidden: true });
  const wrap = h('div', { class: 'sc-chart', style: { '--h': height + 'px' } }, canvas, tip);
  let pts = []; let sel = -1; let progress = 1; let raf = 0; let drawn = false;
  let geo = { x: [], y: [], l: 0, r: 0, t: 0, b: 0 };

  function layout(w, hgt) {
    const l = 34; const r = 14; const t = 12; const b = 26;
    geo = { l, r: w - r, t, b: hgt - b, x: [], y: [] };
    const n = pts.length;
    for (let i = 0; i < n; i++) {
      geo.x.push(n === 1 ? (l + (w - r)) / 2 : l + (i / (n - 1)) * (w - r - l));
      geo.y.push(t + (1 - (pts[i].score === null ? 0 : pts[i].score) / 100) * (hgt - b - t));
    }
  }
  function draw() {
    const w = wrap.clientWidth; const hgt = wrap.clientHeight;
    if (!w || !hgt) return;
    const dpr = window.devicePixelRatio || 1;
    if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(hgt * dpr)) { canvas.width = Math.round(w * dpr); canvas.height = Math.round(hgt * dpr); }
    const g = canvas.getContext('2d');
    g.setTransform(dpr, 0, 0, dpr, 0, 0);
    g.clearRect(0, 0, w, hgt);
    const c = cssColors();
    layout(w, hgt);
    g.font = '11px ' + (getComputedStyle(document.documentElement).getPropertyValue('--mono') || 'monospace');
    g.textBaseline = 'middle';
    // grid + y labels
    for (const v of [0, 50, 100]) {
      const y = geo.t + (1 - v / 100) * (geo.b - geo.t);
      g.strokeStyle = c.line; g.lineWidth = 1; g.globalAlpha = v === 50 ? 0.55 : 1;
      g.beginPath(); g.moveTo(geo.l, Math.round(y) + .5); g.lineTo(geo.r, Math.round(y) + .5); g.stroke();
      g.globalAlpha = 1; g.fillStyle = c.faint; g.textAlign = 'right'; g.fillText(String(v), geo.l - 8, y);
    }
    const n = pts.length;
    if (!n) return;
    // clip for the draw-in
    g.save();
    g.beginPath(); g.rect(0, 0, geo.l + (geo.r - geo.l + 14) * progress, hgt); g.clip();
    if (n > 1) {
      const grad = g.createLinearGradient(0, geo.t, 0, geo.b);
      grad.addColorStop(0, 'rgba(' + c.accentRgb + ',.28)'); grad.addColorStop(1, 'rgba(' + c.accentRgb + ',0)');
      g.beginPath(); g.moveTo(geo.x[0], geo.b);
      for (let i = 0; i < n; i++) g.lineTo(geo.x[i], geo.y[i]);
      g.lineTo(geo.x[n - 1], geo.b); g.closePath(); g.fillStyle = grad; g.fill();
      g.beginPath();
      for (let i = 0; i < n; i++) { if (i) g.lineTo(geo.x[i], geo.y[i]); else g.moveTo(geo.x[i], geo.y[i]); }
      g.strokeStyle = c.accent; g.lineWidth = 2; g.lineJoin = 'round'; g.lineCap = 'round'; g.stroke();
    }
    for (let i = 0; i < n; i++) {
      const big = i === n - 1 || i === sel;
      g.beginPath(); g.arc(geo.x[i], geo.y[i], big ? 4.5 : n > 24 ? 0 : 2.5, 0, Math.PI * 2);
      g.fillStyle = big ? c.accent : c.card; g.fill();
      if (!big && n <= 24) { g.strokeStyle = c.accent; g.lineWidth = 1.5; g.stroke(); }
      if (big) { g.strokeStyle = c.card; g.lineWidth = 2; g.stroke(); }
    }
    g.restore();
    // x labels: first and last
    g.fillStyle = c.faint; g.textBaseline = 'alphabetic';
    const day = (p) => { const d = parseDate(p.at); return d ? d.toLocaleDateString('de-DE', { day: '2-digit', month: '2-digit' }) : ''; };
    g.textAlign = 'left'; g.fillText(day(pts[0]), geo.l, hgt - 7);
    if (n > 1) { g.textAlign = 'right'; g.fillText(day(pts[n - 1]), geo.r, hgt - 7); }
    // marker line for the selected point
    if (sel >= 0 && sel < n) {
      g.strokeStyle = 'rgba(' + c.accentRgb + ',.45)'; g.lineWidth = 1; g.setLineDash([3, 3]);
      g.beginPath(); g.moveTo(geo.x[sel], geo.t); g.lineTo(geo.x[sel], geo.b); g.stroke(); g.setLineDash([]);
    }
  }
  function animateIn() {
    if (!animating() || drawn) { progress = 1; draw(); drawn = true; return; }
    drawn = true; progress = 0;
    const t0 = performance.now();
    const step = (now) => {
      const p = Math.min(1, (now - t0) / 700);
      progress = 1 - Math.pow(1 - p, 3);
      draw();
      raf = p < 1 ? requestAnimationFrame(step) : 0;
    };
    raf = requestAnimationFrame(step);
  }
  function showTip(i) {
    sel = i;
    if (i < 0 || i >= pts.length) { tip.hidden = true; draw(); return; }
    const p = pts[i];
    clear(tip);
    append(tip, h('strong', { class: 'sc-tip-n', text: p.score === null ? '–' : String(p.score) }), h('span', { class: 'sc-tip-t', text: fmtDate(p.at) }), p.reasonLabel ? h('span', { class: 'sc-tip-r', text: p.reasonLabel }) : null);
    tip.hidden = false;
    const w = wrap.clientWidth;
    const tw = tip.offsetWidth;
    const x = Math.max(4, Math.min(w - tw - 4, geo.x[i] - tw / 2));
    tip.style.transform = 'translate(' + Math.round(x) + 'px,' + Math.max(0, Math.round(geo.y[i] - tip.offsetHeight - 12)) + 'px)';
    draw();
  }
  const nearest = (clientX) => {
    const r = canvas.getBoundingClientRect();
    const x = clientX - r.left;
    let best = 0; let bd = Infinity;
    for (let i = 0; i < geo.x.length; i++) { const d = Math.abs(geo.x[i] - x); if (d < bd) { bd = d; best = i; } }
    return best;
  };
  canvas.addEventListener('pointermove', (e) => { if (pts.length) showTip(nearest(e.clientX)); });
  canvas.addEventListener('pointerleave', () => { if (document.activeElement !== canvas) showTip(-1); });
  canvas.addEventListener('focus', () => { if (pts.length) showTip(sel < 0 ? pts.length - 1 : sel); });
  canvas.addEventListener('blur', () => showTip(-1));
  canvas.addEventListener('keydown', (e) => {
    if (!pts.length) return;
    if (e.key === 'ArrowLeft') { showTip(Math.max(0, (sel < 0 ? pts.length - 1 : sel) - 1)); e.preventDefault(); }
    else if (e.key === 'ArrowRight') { showTip(Math.min(pts.length - 1, (sel < 0 ? pts.length - 1 : sel) + 1)); e.preventDefault(); }
    else if (e.key === 'Home') { showTip(0); e.preventDefault(); } else if (e.key === 'End') { showTip(pts.length - 1); e.preventDefault(); }
  });
  const ro = new ResizeObserver(() => { if (wrap.isConnected) draw(); });
  ro.observe(wrap);
  const onTheme = () => { if (wrap.isConnected) draw(); };
  window.addEventListener('vx-themechange', onTheme);
  function setPoints(list) {
    pts = (list || []).filter(p => p && p.score !== null && p.score !== undefined);
    sel = -1; tip.hidden = true;
    const last = pts[pts.length - 1];
    canvas.setAttribute('aria-label', pts.length ? 'Verlauf des PC-Scores: ' + plural(pts.length, 'Messung', 'Messungen') + ', zuletzt ' + last.score + ' von 100. Mit den Pfeiltasten durch die Punkte gehen.' : 'Noch kein Verlauf');
    if (wrap.isConnected && wrap.clientWidth) animateIn(); else requestAnimationFrame(() => { if (wrap.isConnected) animateIn(); });
  }
  function destroy() { ro.disconnect(); window.removeEventListener('vx-themechange', onTheme); if (raf) cancelAnimationFrame(raf); }
  setPoints(points);
  return { el: wrap, draw, setPoints, destroy, count: () => pts.length };
}

function deltaChip(delta) {
  if (delta === null || delta === undefined) return h('span', { class: 'sc-delta is-none', 'data-testid': 'score-delta', text: 'Erster Check – ab jetzt siehst du, was sich ändert' });
  const d = Number(delta);
  const cls = d > 0 ? 'is-up' : d < 0 ? 'is-down' : 'is-same';
  const text = d === 0 ? 'Unverändert seit dem letzten Check' : (d > 0 ? '+' : '−') + Math.abs(d) + (Math.abs(d) === 1 ? ' Punkt' : ' Punkte') + ' seit dem letzten Check';
  return h('span', { class: 'sc-delta ' + cls, 'data-testid': 'score-delta', 'data-delta': String(d) }, icon(d > 0 ? 'trend' : d < 0 ? 'arrowRight' : 'minus', 14, d < 0 ? 'sc-down' : ''), h('span', { text }));
}

function compRow(ctx, c, def) {
  const state = c.measured ? c.state : 'na';
  const go = GO[c.id];
  const pts = c.measured ? de1.format(c.points) : '0';
  const bar = h('span', { class: 'sc-bar', 'aria-hidden': 'true' }, h('span', { class: 'sc-bar-fill' }));
  bar.firstChild.style.setProperty('--p', c.measured ? String(Math.max(0.02, c.score / 100)) : '0');
  const detail = h('div', { class: 'sc-comp-more' },
    h('p', { text: (def && def.desc) || '' }),
    h('dl', { class: 'sc-facts' },
      h('dt', { text: 'Gewicht' }), h('dd', { class: 'mono', text: c.weight + ' von 100' }),
      h('dt', { text: 'Beitrag' }), h('dd', { class: 'mono', text: c.measured ? de1.format(c.points) + ' Punkte' : 'wird nicht mitgezählt' }),
      h('dt', { text: 'Stand' }), h('dd', { text: c.summary })),
    go ? button({ label: c.measured ? go.label : (c.id === 'doctor' || c.id === 'disks' ? 'Zum PC-Doktor' : c.id === 'order' ? 'Suche starten' : go.label), icon: go.icon, size: 'sm', variant: 'ghost', iconRight: 'arrowRight', attrs: { 'data-testid': 'score-go-' + c.id }, onClick: () => {
      const o = !c.measured && c.id === 'order' ? { autostart: true } : undefined;
      ctx.navigate(go.page, o);
    } }) : null);
  return h('li', { class: 'sc-comp is-' + state, 'data-comp': c.id, 'data-state': state },
    h('details', { class: 'sc-comp-d' },
      h('summary', {},
        h('span', { class: 'sc-comp-icon' }, icon((def && def.icon) || 'gauge', 17)),
        h('span', { class: 'sc-comp-text' },
          h('span', { class: 'sc-comp-name', text: c.label }),
          h('span', { class: 'sc-comp-sum', text: c.summary })),
        bar,
        h('span', { class: 'sc-comp-score' }, c.measured ? h('strong', { class: 'mono', text: String(c.score) }) : h('span', { class: 'sc-na', text: 'offen' }),
          h('span', { class: 'sc-comp-pts mono', text: c.measured ? '+' + pts : '' })),
        icon('chevronDown', 15, 'sc-chev')),
      detail));
}

/**
 * The card. ctx is the app context (navigate, runJob, on). Returns { el }. The data is loaded from
 * GET /api/score; "Neu prüfen" runs the score-check job; the card re-reads after every job that
 * changes the system (the backend writes a history point at the end of such a job).
 */
export function mountScoreCard(ctx, opts) {
  const embedded = !!(opts && opts.head);   // VELOX 4 step D: the Doktor's hero shows the number (headEl); this card then holds the details only
  let data = null; let chart = null; let busy = false; let loadedOnce = false;
  const num = h('div', { class: 'sc-num mono', 'data-testid': 'score-value', 'aria-live': 'polite', text: '–' });
  const word = h('div', { class: 'sc-word', 'data-testid': 'score-word' });
  const deltaBox = h('div', { class: 'sc-delta-box' });
  const meta = h('div', { class: 'sc-meta' });
  const chartBox = h('div', { class: 'sc-chart-box' });
  const comps = h('ul', { class: 'sc-comps', 'data-testid': 'score-components' });
  const changesBox = h('div', { class: 'sc-changes', 'data-testid': 'score-changes' });
  const check = button({ label: 'Jetzt prüfen', icon: 'refresh', variant: 'secondary', size: 'sm', attrs: { 'data-testid': 'score-check' }, onClick: () => run() });
  const big = h('div', { class: 'sc-big' + (embedded ? ' sc-big-head' : '') }, h('div', { class: 'sc-num-row' }, num, h('span', { class: 'sc-of', text: 'von 100' })), word, deltaBox, meta);
  const el = h('section', { class: 'card sc-card spot' + (embedded ? ' is-details' : ''), 'data-testid': 'score-card', 'aria-label': 'PC-Score' },
    h('header', { class: 'sc-head' },
      h('div', { class: 'sc-head-text' },
        h('div', { class: 'eyebrow', text: 'PC-Score' }),
        h('h2', { class: 'section-title', text: embedded ? 'Woraus die Zahl besteht' : 'So gut ist dein PC eingestellt' }),
        h('p', { class: 'section-desc', text: 'Aus echten Signalen deines PCs – kein Benchmark, keine erfundenen Zahlen.' })),
      h('div', { class: 'sc-head-actions' }, check)),
    h('div', { class: 'sc-main' },
      embedded ? null : big,
      chartBox),
    h('div', { class: 'sc-lower' },
      h('div', { class: 'sc-col' }, h('h3', { class: 'sc-h3', text: 'Woraus der Score besteht' }), comps),
      h('div', { class: 'sc-col' }, h('h3', { class: 'sc-h3', text: 'Was hat den Score verändert?' }), changesBox)),
    h('p', { class: 'fine sc-honest' }, icon('info', 13), h('span', { text: 'Fehlt ein Bereich (zum Beispiel noch kein PC-Doktor-Befund), zählt er nicht mit – der Rest wird entsprechend gewichtet. Jeder Check bleibt lokal auf deinem PC gespeichert (die letzten 60).' })));

  function fill(first) {
    const last = data && data.last;
    const defs = new Map(((data && data.defs) || []).map(d => [d.id, d]));
    if (!last || last.score === null || last.score === undefined) {
      num.textContent = '–';
      word.textContent = 'Noch nicht berechnet';
      clear(deltaBox); clear(meta);
      meta.appendChild(h('span', { text: 'Ein Klick auf „Jetzt prüfen“ liest deine Signale und rechnet den Score aus.' }));
    } else {
      const to = last.score;
      if (first) countUp(num, to, { from: 0 }); else countUp(num, to);
      if (!animating()) num.textContent = String(to);
      word.textContent = wordOf(to);
      word.dataset.state = stateOf(to);
      clear(deltaBox); deltaBox.appendChild(deltaChip(last.delta));
      clear(meta);
      append(meta,
        h('span', { class: 'sc-meta-row', 'data-testid': 'score-measured' }, icon('gauge', 13), h('span', { text: last.measured + ' von 5 Bereichen gemessen' + (last.confidence === 'low' ? ' – noch wenig Aussagekraft' : '') })),
        h('span', { class: 'sc-meta-row', title: fmtDate(last.at) }, icon('clock', 13), h('span', { text: 'Geprüft ' + fmtRelative(last.at) + (last.reasonLabel ? ' · ' + last.reasonLabel : '') })));
    }
    // chart
    const hist = (data && data.history) || [];
    clear(chartBox);
    if (chart) { chart.destroy(); chart = null; }
    if (hist.length) {
      chart = scoreChart(hist);
      chartBox.appendChild(h('div', { class: 'sc-chart-head' }, h('span', { class: 'sc-chart-title', text: 'Verlauf' }), h('span', { class: 'sc-chart-count mono', 'data-testid': 'score-count', text: plural(hist.length, 'Messung', 'Messungen') })));
      chartBox.appendChild(chart.el);
      if (hist.length === 1) chartBox.appendChild(h('p', { class: 'fine sc-chart-note', text: 'Erst ein Punkt – der Verlauf wächst mit jedem Check und nach jeder Änderung.' }));
    } else chartBox.appendChild(emptyState({ icon: 'trend', title: 'Noch kein Verlauf', text: 'Nach dem ersten Check siehst du hier, wie sich dein Score entwickelt.', cls: 'sc-empty' }));
    // components
    clear(comps);
    if (last) for (const c of last.components || []) comps.appendChild(compRow(ctx, c, defs.get(c.id)));
    else for (const d of defs.values()) comps.appendChild(compRow(ctx, { id: d.id, label: d.label, weight: d.weight, measured: false, summary: 'Noch nicht geprüft', points: 0 }, d));
    if (first) staggerIn(comps, ':scope > li');
    // changes
    clear(changesBox);
    const ch = (last && last.changes) || [];
    if (!last) changesBox.appendChild(h('p', { class: 'fine', text: 'Sobald du zum zweiten Mal prüfst, steht hier, was sich verändert hat.' }));
    else if (!ch.length) changesBox.appendChild(h('p', { class: 'sc-nochange', 'data-testid': 'score-nochange' }, icon('check', 14), h('span', { text: hist.length < 2 ? 'Das ist dein erster Check – es gibt noch nichts zu vergleichen.' : 'Seit dem Check davor hat sich bei den Signalen nichts verändert.' })));
    else {
      const ul = h('ul', { class: 'sc-ch-list' });
      for (const c of ch) {
        const d = Number(c.delta) || 0;
        const dir = c.direction === 'up' ? 'up' : c.direction === 'down' || c.direction === 'lost' ? 'down' : c.direction === 'new' ? 'new' : 'same';
        ul.appendChild(h('li', { class: 'sc-ch is-' + dir, 'data-comp': c.id },
          h('span', { class: 'sc-ch-delta mono' }, c.direction === 'new' ? 'neu' : (d > 0 ? '+' : d < 0 ? '−' : '±') + de1.format(Math.abs(d))),
          h('span', { class: 'sc-ch-text' }, h('span', { class: 'sc-ch-label', text: c.label }), h('span', { class: 'sc-ch-why', text: c.text }))));
      }
      changesBox.appendChild(ul);
      changesBox.appendChild(h('p', { class: 'fine', text: (last.reasonLabel || '') + ' · Punkte sind der Anteil am Gesamt-Score.' }));
    }
  }

  async function load() {
    try {
      const d = await request('GET', '/api/score', undefined, { quietNetwork: true, timeout: 6000 });
      const had = data && data.last ? data.last.at : null;
      data = d;
      if (!(embedded ? big : el).isConnected && loadedOnce) return;
      fill(!loadedOnce);
      loadedOnce = true;
      el.dataset.loaded = '1'; big.dataset.loaded = '1';
      if (had && d.last && d.last.at !== had) el.dispatchEvent(new CustomEvent('vx-score-update', { bubbles: true }));
    } catch { /* the card stays as it is; the rest of the page works without it */ }
  }
  async function run() {
    if (busy) return;
    busy = true; check.disabled = true;
    try {
      const job = await ctx.runJob('score-check', {}, { overlay: false, quiet: true });
      if (job && job.status === 'done') {
        await load();
        const p = job.result && job.result.point;
        if (p && p.score !== null) toast({ type: 'ok', title: 'PC-Score: ' + p.score + ' von 100', text: (p.changes && p.changes.length ? p.changes[0].text : 'Alles ist so, wie beim letzten Check.') });
      }
    } finally { busy = false; check.disabled = false; }
  }
  load();
  ctx.on('backups', () => { if (el.isConnected) setTimeout(load, 300); });
  ctx.on('catalog', () => { if (el.isConnected) setTimeout(load, 300); });
  return { el, headEl: embedded ? big : null, load, run };
}
