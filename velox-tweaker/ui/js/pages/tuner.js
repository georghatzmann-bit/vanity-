// KI-Spiel-Tuner: a guided wizard that sets ONE game up for THIS PC. Backend: core/Tuner.ps1 (game
// config files, journal, measuring) + core/TunerAi.ps1 (web research through Claude Code / Claude API /
// Groq or the offline knowledge base, plan filter, decision). Steps: Spiel & Ziel -> Analyse ->
// KI-Recherche (live log "Was die KI gerade macht", sources as links) -> Plan prüfen & anwenden ->
// Messen (VORHER/NACHHER with the Gaming Lab) -> Ergebnis (honest chart, keep / take back / round 2,
// up to three rounds). Everything VELOX writes is a settings file the game itself writes, always with a
// byte-exact backup and a clear "Alles zurück". Colours only through CSS variables (themes); the chart
// reads them at draw time and redraws on "vx-themechange".
import { icon } from '../icons.js';
import { request } from '../api.js';
import { h, clear, button, badge, toast, plural, confirmDialog, segmented, checkbox, emptyState, fmtNumber, spinner, setBar, reducedMotion } from '../ui.js';
import { countUp, staggerIn } from '../motion.js';
import { ccGuard } from './settings-ai.js';   // VELOX 4.1: research and apply of the KI-Tuner need Claude Code (core/AiGate.ps1)

const TUNER_GATE = { feature: 'tuner', title: 'Mit Claude Code freischalten', why: 'Claude Code recherchiert die Einstellungen deines Spiels und plant sie für deinen PC. VELOX prüft jeden Vorschlag gegen die Freigabeliste, sichert die Originaldatei vorher und nimmt es auf Wunsch zurück.', free: 'Frei: Spiele-Boost mit „Auto“ und „Angepasst“, das Messen und das Zurücknehmen schon gemachter Änderungen.' };

const api = {
  state: () => request('GET', '/api/tuner/state'),
  session: (id) => request('GET', '/api/tuner/session/' + encodeURIComponent(id)),
  rename: (key, name) => request('POST', '/api/tuner/profile', { key, name })
};

const GOAL_ICON = { fps: 'bolt', balanced: 'sliders', quality: 'sparkles', esport: 'target' };
const PROVIDERS = [
  { value: 'claude-code', label: 'Claude Code', icon: 'sparkles', title: 'Dein Claude-Abo, mit Websuche – meist 1 bis 4 Minuten' },
  { value: 'claude-api', label: 'Claude API', icon: 'brain', title: 'Mit API-Key; Anthropic berechnet die Websuche (10 $ pro 1000 Suchen) plus Tokens' },
  { value: 'groq', label: 'Groq', icon: 'bolt', title: 'Kostenloser Key, eingebaute Websuche' },
  { value: 'offline', label: 'Wissensbasis', icon: 'log', title: 'Ohne Internet: von uns geprüfte Empfehlungen aus offiziellen Guides' }
];
const STEPS = [
  { id: 'game', label: 'Spiel & Ziel' }, { id: 'analyze', label: 'Analyse' }, { id: 'research', label: 'KI-Recherche' },
  { id: 'plan', label: 'Plan' }, { id: 'measure', label: 'Messen' }, { id: 'result', label: 'Ergebnis' }
];
const RISK = { safe: ['Sicher', 'ok'], low: ['Gering', 'ok'], medium: ['Mittel', 'warn'] };
const LOG_ICON = { Suche: 'search', Lese: 'file', Gefunden: 'external', Verworfen: 'x', Prüfe: 'shieldCheck', Wissensbasis: 'log', Recherche: 'checkCircle', Plan: 'checkCircle', Starte: 'play' };

const nf = (v, d = 0) => (v === null || v === undefined || !isFinite(Number(v))) ? '–' : fmtNumber(Number(v), d);
const fmtWhen = (iso) => { const m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})/.exec(String(iso || '')); return m ? m[3] + '.' + m[2] + '. ' + m[4] + ':' + m[5] : ''; };
const host = (u) => { try { return new URL(u).hostname.replace(/^www\./, ''); } catch { return u; } };
const norm = (s) => String(s || '').toLowerCase().replace(/[^a-z0-9äöüß]+/g, ' ').trim();

// ------------------------------------------------------------------ chart (theme-aware canvas)
function palette() {
  const cs = getComputedStyle(document.documentElement);
  const g = (n, f) => cs.getPropertyValue(n).trim() || f || '';
  return { text: g('--text'), muted: g('--muted'), faint: g('--faint'), line: g('--s4'), ok: g('--ok'), err: g('--err'), warn: g('--warn'), accent: g('--accent-text'), alt: g('--accent-2') || g('--muted'), mono: g('--mono'), font: g('--font') };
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
/** Before/after bars for Ø FPS, 1 % Low and 0,1 % Low. Animates the bars up once (not with reduced motion). */
function beforeAfterChart(round) {
  const a = round.beforeRun; const b = round.afterRun;
  const canvas = h('canvas', { class: 'tn-chart-canvas', role: 'img', 'aria-label': 'Vorher-nachher-Vergleich der FPS' });
  const wrap = h('div', { class: 'tn-chart' }, canvas);
  let t = reducedMotion() ? 1 : 0;
  const rows = [['Ø FPS', 'avgFps'], ['1 % Low', 'low1'], ['0,1 % Low', 'low01']].map(([label, k]) => ({ label, before: Number(a[k]) || 0, after: Number(b[k]) || 0 }));
  const sig = {};
  for (const m of (round.compare && round.compare.metrics) || []) sig[m.id] = m;
  const metricOf = ['avgFps', 'low1', 'low01'];
  function draw() {
    if (!canvas.isConnected) return;
    const p = palette();
    const { g, w, h: hh } = fitCanvas(canvas);
    if (w < 40) return;
    const top = Math.max(1, ...rows.flatMap(r => [r.before, r.after])) * 1.18;
    const L = 8; const R = 8; const T = 28; const B = 34;
    const gw = (w - L - R) / rows.length;
    const bw = Math.min(46, gw * 0.28);
    g.font = '600 11px ' + (p.mono || 'monospace');
    g.textBaseline = 'alphabetic';
    // grid
    g.strokeStyle = p.line; g.lineWidth = 1; g.globalAlpha = 0.6;
    for (let i = 0; i <= 3; i++) { const y = T + (hh - T - B) * (i / 3); g.beginPath(); g.moveTo(L, y + 0.5); g.lineTo(w - R, y + 0.5); g.stroke(); }
    g.globalAlpha = 1;
    rows.forEach((r, i) => {
      const cx = L + gw * (i + 0.5);
      const m = sig[metricOf[i]];
      const ease = 1 - Math.pow(1 - Math.min(1, t), 3);
      [[r.before, cx - bw - 3, p.muted, 'vorher'], [r.after, cx + 3, (m && m.significant) ? (m.better ? p.ok : p.err) : p.accent, 'nachher']].forEach(([v, x, col, tag]) => {
        const bh = (hh - T - B) * (v / top) * ease;
        const y = hh - B - bh;
        g.fillStyle = col; g.globalAlpha = tag === 'vorher' ? 0.55 : 1;
        g.beginPath();
        const rad = 4;
        g.moveTo(x, hh - B); g.lineTo(x, y + rad); g.quadraticCurveTo(x, y, x + rad, y); g.lineTo(x + bw - rad, y); g.quadraticCurveTo(x + bw, y, x + bw, y + rad); g.lineTo(x + bw, hh - B); g.closePath(); g.fill();
        g.globalAlpha = 1;
        g.fillStyle = p.text; g.textAlign = 'center';
        if (ease > 0.85) g.fillText(nf(v, 1), x + bw / 2, y - 6);
      });
      g.fillStyle = p.muted; g.textAlign = 'center'; g.font = '500 12px ' + (p.font || 'sans-serif');
      g.fillText(r.label, cx, hh - 12);
      g.font = '600 11px ' + (p.mono || 'monospace');
    });
  }
  const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(() => draw()) : null;
  if (ro) ro.observe(wrap);
  const onTheme = () => draw();
  window.addEventListener('vx-themechange', onTheme);
  wrap.dispose = () => { if (ro) ro.disconnect(); window.removeEventListener('vx-themechange', onTheme); };
  requestAnimationFrame(() => {
    draw();
    if (t >= 1) return;
    const t0 = performance.now();
    const step = (now) => { t = Math.min(1, (now - t0) / 700); draw(); if (t < 1 && canvas.isConnected) requestAnimationFrame(step); };
    requestAnimationFrame(step);
  });
  return wrap;
}

// ------------------------------------------------------------------ page
export default {
  id: 'tuner', title: 'KI-Tuner', icon: 'sliders', desc: 'Die KI recherchiert, stellt ein und misst – für jedes Spiel',
  keywords: 'ki spiel tuner game tuning einstellungen grafik optimieren fps recherche online websuche claude groq quellen messen vorher nachher profil zurück fivem gta fortnite valorant cs2 minecraft apex rocket league rainbow six league of legends overwatch call of duty rust roblox',
  mount(el, ctx, opts) {
    const cache = ctx.cache.tuner || (ctx.cache.tuner = { scan: null, state: null, session: null, goal: 'balanced', provider: '', target: 0 });
    let session = cache.session;
    let view = session ? viewFor(session) : 'game';
    let selected = null;              // key of the game picked on the pick screen
    let busyKind = '';                // '' | analyze | research | apply | revert | before | after
    let logLines = [];
    let jobId = null;
    let startedAt = 0;
    let tick = null;
    const checked = new Set();
    let readOnly = new Set();
    const charts = [];
    let alive = true;

    const content = h('div', { class: 'tn-content' });
    const stepper = h('ol', { class: 'tn-steps', 'aria-label': 'Schritte' });
    const hero = h('section', { class: 'card tn-hero' });
    el.append(hero, stepper, content);

    function viewFor(s) {
      if (!s) return 'game';
      if (!s.plan) return 'analyze';
      const r = (s.rounds || [])[(s.rounds || []).length - 1];
      if (r && r.after) return 'result';
      if (Object.keys(s.applied || {}).length) return 'measure';
      return 'plan';
    }
    const stepIndex = () => STEPS.findIndex(s => s.id === view);
    const reach = () => {
      if (!session) return 0;
      if (!session.plan) return 1;
      const r = (session.rounds || [])[(session.rounds || []).length - 1];
      if (r && r.after) return 5;
      if (Object.keys(session.applied || {}).length) return 4;
      return 3;
    };
    const dispose = () => { charts.splice(0).forEach(c => c.dispose && c.dispose()); };

    // ---------------------------------------------------------------- hero + stepper
    function renderHero() {
      clear(hero);
      hero.append(
        h('div', { class: 'tn-hero-main' },
          h('div', { class: 'tn-hero-text' },
            h('span', { class: 'eyebrow', text: 'KI-Spiel-Tuner' }),
            h('h2', { class: 'tn-title', 'data-testid': 'tuner-title', text: session ? session.game.name + ' – ' + session.goalLabel : 'Für jedes Spiel das Beste herausholen' }),
            h('p', { class: 'tn-sub', text: session
              ? 'Die KI recherchiert online, du prüfst jeden Vorschlag, VELOX misst vorher und nachher – und nimmt alles auf Knopfdruck zurück.'
              : 'Die KI sucht im Web nach den besten Einstellungen für genau dein Spiel auf genau deinem PC. Du prüfst jeden Vorschlag, VELOX misst vorher und nachher – ehrlich, mit Quellen und jederzeit rückgängig.' })),
          session ? h('div', { class: 'tn-hero-actions' },
            button({ label: 'Anderes Spiel', icon: 'gamepad', variant: 'secondary', onClick: () => leave(), attrs: { 'data-testid': 'tuner-other' } })) : null),
        h('div', { class: 'tn-trust' },
          h('span', { class: 'tn-trust-item' }, icon('shieldCheck', 14), h('span', { text: 'Nur die Einstellungsdatei, die das Spiel selbst schreibt – wie im Grafikmenü. Nie Spieldateien, nie Anti-Cheat-Bereiche.' })),
          h('span', { class: 'tn-trust-item' }, icon('lock', 14), h('span', { text: 'An die KI gehen nur Hardware, Spielname und Einstellungswerte – keine Namen, keine Pfade.' }))));
    }
    function renderSteps() {
      clear(stepper);
      const cur = stepIndex(); const max = reach();
      STEPS.forEach((s, i) => {
        const done = i < max || (i === max && view !== s.id && i < cur);
        const can = i <= max && i !== cur && !busyKind;
        const li = h('li', { class: ['tn-step', i === cur && 'is-current', i < cur && 'is-done', i > max && 'is-locked'], 'aria-current': i === cur ? 'step' : null, 'data-step': s.id },
          h('button', { type: 'button', class: 'tn-step-btn', disabled: !can && i !== cur, onClick: () => { if (can) goto(s.id); } },
            h('span', { class: 'tn-step-dot' }, done && i < cur ? icon('check', 12) : h('span', { text: String(i + 1) })),
            h('span', { class: 'tn-step-label', text: s.label })));
        stepper.appendChild(li);
      });
    }
    function goto(id) { view = id; renderAll(); }
    function renderAll() { dispose(); renderHero(); renderSteps(); renderView(); }
    function renderView() {
      clear(content);
      const builders = { game: viewGame, analyze: viewAnalyze, research: viewResearch, plan: viewPlan, measure: viewMeasure, result: viewResult };
      const node = (builders[view] || viewGame)();
      content.appendChild(node);
      staggerIn && staggerIn(node, ':scope > .card, :scope > section');
    }
    function leave() {
      session = null; cache.session = null; view = 'game'; selected = null; checked.clear();
      renderAll();
      loadState().then(() => { if (alive && view === 'game' && !busyKind) renderAll(); });
    }

    // ---------------------------------------------------------------- job helpers
    function startTimer() { startedAt = Date.now(); clearInterval(tick); tick = setInterval(() => { const e = content.querySelector('[data-elapsed]'); if (e) e.textContent = clockText(); }, 1000); }
    function stopTimer() { clearInterval(tick); tick = null; }
    const clockText = () => { const s = Math.floor((Date.now() - startedAt) / 1000); return Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0'); };
    function onJob(j) {
      jobId = j.id;
      logLines = j.log || [];
      const box = content.querySelector('[data-log]');
      if (box) paintLog(box);
      const fill = content.querySelector('[data-fill]');
      if (fill) setBar(fill, Number(j.progress) || 0);
      const st = content.querySelector('[data-step-text]');
      if (st && j.step) st.textContent = j.step;
    }
    async function job(type, params, kind, extra = {}) {
      busyKind = kind; logLines = []; jobId = null; startTimer();
      if (extra.rerender !== false) { renderSteps(); renderView(); }
      let j = null;
      try { j = await ctx.runJob(type, params, Object.assign({ overlay: false, quiet: true, quietCancel: true, onUpdate: onJob, quietError: true }, extra.opts || {})); }
      finally { busyKind = ''; stopTimer(); }
      if (!alive) return null;
      if (j && j.status === 'error') { toast({ type: 'error', title: extra.failTitle || 'Das hat nicht geklappt', text: ctx.friendlyError(j.error) }); }
      return j;
    }
    function takeSession(j) {
      if (j && j.status === 'done' && j.result && j.result.session) { session = j.result.session; cache.session = session; return true; }
      return false;
    }
    function paintLog(box) {
      const atEnd = box.scrollTop + box.clientHeight >= box.scrollHeight - 24;
      clear(box);
      for (const l of logLines) {
        const m = /^([A-Za-zÄÖÜäöüß]+)[:\s]/.exec(l.msg || '');
        const ic = LOG_ICON[m ? m[1] : ''] || (l.level === 'warn' ? 'warn' : l.level === 'error' ? 'alert' : l.level === 'ok' ? 'checkCircle' : 'minus');
        box.appendChild(h('div', { class: ['tn-log-line', 'is-' + l.level, m && 'k-' + m[1].toLowerCase()] },
          h('span', { class: 'tn-log-ic' }, icon(ic, 13)), h('span', { class: 'tn-log-t mono', text: String(l.t || '').slice(-8) }), h('span', { class: 'tn-log-msg', text: l.msg })));
      }
      if (atEnd || !box.dataset.touched) box.scrollTop = box.scrollHeight;
    }
    function livePanel(title, sub, cancelable) {
      const fill = h('div', { class: 'pbar-fill' });
      const box = h('div', { class: 'tn-log', 'data-log': '', role: 'log', 'aria-live': 'polite', 'aria-label': 'Was die KI gerade macht', tabindex: 0 });
      box.addEventListener('scroll', () => { box.dataset.touched = '1'; }, { passive: true });
      paintLog(box);
      return h('section', { class: 'card tn-live', 'data-testid': 'tuner-live' },
        h('div', { class: 'tn-live-head' },
          h('span', { class: 'tn-pulse', 'aria-hidden': 'true' }),
          h('div', { class: 'grow' }, h('h3', { class: 'tn-h3', text: title }), h('p', { class: 'tn-muted', 'data-step-text': '', text: sub })),
          h('span', { class: 'tn-clock mono', 'data-elapsed': '', text: clockText() }),
          cancelable ? button({ label: 'Abbrechen', variant: 'secondary', size: 'sm', icon: 'x', onClick: () => { if (jobId) request('POST', '/api/jobs/' + encodeURIComponent(jobId) + '/cancel').catch(() => {}); }, attrs: { 'data-testid': 'tuner-cancel' } }) : null),
        h('div', { class: 'pbar', role: 'progressbar', 'aria-label': 'Fortschritt' }, fill),
        h('div', { class: 'tn-live-label', text: 'Was die KI gerade macht' }), box);
    }

    // ---------------------------------------------------------------- 1) game + goal
    function viewGame() {
      const wrap = h('div', { class: 'tn-view' });
      const scan = cache.scan;
      if (!scan) {
        wrap.append(h('section', { class: 'card pad-24 tn-skel', 'aria-busy': 'true' }, spinner(16), h('span', { text: 'Suche deine Spiele …' })));
        return wrap;
      }
      const games = scan.games || [];
      const profiles = (cache.state && cache.state.profiles) || [];
      if (!selected && games.length) {
        const want = opts && opts.game ? matchGame(games, opts.game) : null;
        selected = (want || games.find(g => g.configFound) || games[0]).key;
      }
      const goals = (cache.state && cache.state.goals) || [];
      const grid = h('div', { class: 'tn-games', role: 'radiogroup', 'aria-label': 'Spiel wählen' });
      for (const g of games) {
        const on = g.key === selected;
        const mode = g.mode === 'files' ? (g.configFound ? ['Einstellungen gefunden', 'ok'] : ['Datei noch nicht da', 'warn']) : g.mode === 'guide' ? ['Checkliste', 'neutral'] : ['Unbekanntes Spiel', 'neutral'];
        const card = h('button', { type: 'button', class: ['tn-game', on && 'is-on'], role: 'radio', 'aria-checked': String(on), 'data-key': g.key, 'data-testid': 'tuner-game-' + g.key,
          onClick: () => { selected = g.key; for (const c of grid.children) { const k = c.dataset.key === selected; c.classList.toggle('is-on', k); c.setAttribute('aria-checked', String(k)); } syncGoal(); } },
          h('span', { class: 'tn-game-art' }, gameArt(g)),
          h('span', { class: 'tn-game-text' },
            h('span', { class: 'tn-game-name', text: g.name }),
            h('span', { class: 'tn-game-meta' }, badge(mode[0], mode[1]), g.profile ? h('span', { class: 'tn-profile-tag', text: g.profile.name }) : null)));
        grid.appendChild(card);
      }
      const goalBox = h('div', { class: 'tn-goals', role: 'radiogroup', 'aria-label': 'Ziel' });
      const target = h('input', { type: 'number', class: 'input tn-target', min: 30, max: 1000, step: 1, value: String(cache.target || (cache.state && cache.state.hz) || ''), placeholder: 'Monitor-Hz', 'aria-label': 'Ziel-FPS', 'data-testid': 'tuner-target' });
      target.addEventListener('input', () => { cache.target = Number(target.value) || 0; });
      function syncGoal() {
        const sel = games.find(g => g.key === selected) || {};
        for (const b of goalBox.children) {
          const esport = b.dataset.goal === 'esport';
          b.disabled = esport && !sel.competitive;
          b.title = b.disabled ? 'Nur bei Wettkampf-Shootern' : '';
          if (b.disabled && cache.goal === 'esport') { cache.goal = 'fps'; }
          b.classList.toggle('is-on', b.dataset.goal === cache.goal);
          b.setAttribute('aria-checked', String(b.dataset.goal === cache.goal));
        }
        targetRow.hidden = cache.goal !== 'quality';
        note.textContent = sel.antiCheat ? 'Anti-Cheat bei diesem Spiel: ' + sel.antiCheat + '. VELOX ändert nur die Einstellungsdatei – wie im Grafikmenü.' : '';
        startBtn.disabled = !selected || !!busyKind;
      }
      for (const gl of goals) {
        goalBox.appendChild(h('button', { type: 'button', class: 'tn-goal', role: 'radio', dataset: { goal: gl.id }, 'data-testid': 'tuner-goal-' + gl.id,
          onClick: () => { cache.goal = gl.id; syncGoal(); } },
          h('span', { class: 'tn-goal-ic' }, icon(GOAL_ICON[gl.id] || 'sliders', 18)),
          h('span', { class: 'tn-goal-text' }, h('span', { class: 'tn-goal-label', text: gl.label }), h('span', { class: 'tn-goal-desc', text: gl.desc }))));
      }
      const targetRow = h('label', { class: 'tn-target-row', hidden: true }, h('span', { text: 'Ziel-FPS' }), target, h('span', { class: 'tn-muted', text: 'Standard: die Hz deines Monitors' }));
      const note = h('p', { class: 'tn-muted tn-ac' });
      const provider = providerPickerOnce();
      const startBtn = button({ label: 'Analyse starten', icon: 'search', variant: 'primary', cls: 'btn-brand btn-lg', onClick: () => analyze(games.find(g => g.key === selected)), attrs: { 'data-testid': 'tuner-start' } });
      const rescan = button({ label: 'Spiele neu suchen', icon: 'refresh', variant: 'ghost', size: 'sm', onClick: () => loadScan(true) });

      wrap.append(
        h('section', { class: 'card pad-24 tn-block' },
          h('div', { class: 'tn-block-head' }, h('div', {}, h('h3', { class: 'tn-h3', text: '1 · Welches Spiel?' }), h('p', { class: 'tn-muted', text: 'Gefunden auf deinem PC (Seite „Spiele“) und alle, die VELOX kennt.' })), rescan),
          games.length ? grid : emptyState({ icon: 'gamepad', title: 'Noch keine Spiele gefunden', text: 'Füge ein Spiel auf der Seite „Spiele“ hinzu – oder starte die Suche neu.' })),
        h('section', { class: 'card pad-24 tn-block' },
          h('div', { class: 'tn-block-head' }, h('div', {}, h('h3', { class: 'tn-h3', text: '2 · Was willst du?' }), h('p', { class: 'tn-muted', text: 'Das Ziel bestimmt, wie die KI zwischen Tempo und Optik abwägt.' }))),
          goalBox, targetRow, note),
        h('section', { class: 'card pad-24 tn-block' },
          h('div', { class: 'tn-block-head' }, h('div', {}, h('h3', { class: 'tn-h3', text: '3 · Wer recherchiert?' }), h('p', { class: 'tn-muted', text: 'Die KI sucht live im Web. Ohne KI nimmt VELOX die geprüfte Wissensbasis.' }))),
          provider,
          h('div', { class: 'tn-start-row' }, startBtn)),
        ...(profiles.length ? [profilesCard(profiles)] : []));
      syncGoal();
      return wrap;
    }
    function gameArt(g) {
      const ini = String(g.name || '?').split(/\s+/).map(w => w[0]).join('').slice(0, 2).toUpperCase();
      return h('span', { class: 'tn-art', 'aria-hidden': 'true' }, h('span', { text: ini }));
    }
    function matchGame(games, want) {
      const w = typeof want === 'string' ? { name: want } : want;
      if (w.id) { const hit = games.find(g => g.detected && g.detected.id === w.id); if (hit) return hit; }
      const n = norm(w.name);
      return games.find(g => norm(g.name) === n) || games.find(g => n && (norm(g.name).includes(n) || n.includes(norm(g.name)))) || null;
    }
    function providerPicker() {
      const def = cache.provider || (ctx.settings && ctx.settings.ai && ctx.settings.ai.provider) || 'claude-code';
      cache.provider = PROVIDERS.some(p => p.value === def) ? def : 'claude-code';
      return h('div', { class: 'tn-provider' },
        segmented({ options: PROVIDERS, value: cache.provider, label: 'KI wählen', onChange: (v) => { cache.provider = v; hint.textContent = PROVIDERS.find(p => p.value === v).title; } }),
        h('span', { class: 'tn-muted tn-hint', 'data-hint': '' }));
      // (hint text is set below)
    }
    function profilesCard(profiles) {
      const list = h('div', { class: 'tn-profiles' });
      for (const p of profiles.slice(0, 6)) {
        const name = h('span', { class: 'tn-profile-name', text: p.name });
        list.appendChild(h('div', { class: 'tn-profile', 'data-testid': 'tuner-profile' },
          h('span', { class: 'tn-profile-ic' }, icon('sliders', 16)),
          h('div', { class: 'grow' }, name, h('span', { class: 'tn-muted', text: ' ' + (p.active ? plural(p.active, 'Änderung aktiv', 'Änderungen aktiv') : 'nichts aktiv') + ' · zuletzt ' + fmtWhen(p.lastTuned) })),
          p.lastSession ? button({ label: 'Öffnen', variant: 'ghost', size: 'sm', iconRight: 'arrowRight', onClick: () => openSession(p.lastSession) }) : null,
          button({ label: 'Umbenennen', variant: 'ghost', size: 'sm', onClick: async () => {
            const v = window.prompt('Name des Profils', p.name);
            if (!v || !v.trim()) return;
            try { const st = await api.rename(p.key, v.trim().slice(0, 40)); cache.state = st; renderAll(); } catch (e) { toast({ type: 'error', title: 'Nicht umbenannt', text: e.message }); }
          } })));
      }
      return h('section', { class: 'card pad-24 tn-block' }, h('div', { class: 'tn-block-head' }, h('div', {}, h('h3', { class: 'tn-h3', text: 'Deine Profile' }), h('p', { class: 'tn-muted', text: 'Jedes Spiel merkt sich, was du zuletzt eingestellt hast – mit Verlauf.' }))), list);
    }
    async function openSession(id) {
      try { session = (await api.session(id)); cache.session = session; view = viewFor(session); renderAll(); } catch (e) { toast({ type: 'error', title: 'Sitzung nicht geladen', text: e.message }); }
    }
    let hint = null;

    // ---------------------------------------------------------------- 2) analyse
    async function analyze(g) {
      if (!g) return;
      const params = { key: g.key, goal: cache.goal, targetFps: cache.goal === 'quality' ? (Number(cache.target) || 0) : 0, game: g.detected ? { id: g.detected.id, name: g.detected.name, path: g.detected.path, source: g.detected.source } : undefined };
      view = 'analyze';
      const j = await job('tuner-analyze', params, 'analyze', { failTitle: 'Analyse fehlgeschlagen' });
      if (takeSession(j)) { checked.clear(); view = 'analyze'; renderAll(); }
      else { view = 'game'; renderAll(); }
    }
    function viewAnalyze() {
      const wrap = h('div', { class: 'tn-view' });
      if (busyKind === 'analyze') { wrap.append(livePanel('VELOX analysiert dein Spiel', 'Hardware, Einstellungsdatei und Windows-Werte werden gelesen …', true)); return wrap; }
      if (busyKind === 'research') { wrap.append(viewResearch()); return wrap; }
      const s = session;
      const hw = s.hardware;
      const tier = ((cache.state && cache.state.tiers) || []).find(t => t.id === hw.tier) || {};
      const chips = h('div', { class: 'tn-chips' },
        chip('cpu', hw.cpu || 'Prozessor'), chip('gpu', hw.gpu ? hw.gpu + (hw.vramGB ? ' · ' + nf(hw.vramGB) + ' GB' : '') : 'Grafikkarte'),
        chip('ram', nf(hw.ramGB) + ' GB RAM'), chip('monitor', hw.monitorHz + ' Hz' + (hw.width ? ' · ' + hw.width + '×' + hw.height : '')),
        chip('target', 'Ziel: ' + s.goalLabel + (s.goal === 'quality' ? ' · ' + s.targetFps + ' FPS' : '')));
      const cfgs = (s.analysis.configs || []).map(c => {
        const rows = Object.entries(c.values || {});
        const body = !c.found ? h('p', { class: 'tn-note is-warn' }, icon('warn', 14), h('span', { text: 'Diese Datei gibt es noch nicht. Starte das Spiel einmal und ändere im Grafikmenü irgendeine Einstellung – dann legt es sie an.' }))
          : c.note ? h('p', { class: 'tn-note is-warn' }, icon('warn', 14), h('span', { text: c.note }))
          : h('div', { class: 'tn-values' }, rows.slice(0, 40).map(([k, v]) => h('div', { class: 'tn-value' }, h('span', { class: 'tn-value-k', text: v.keyLabel || labelOf(s, c.id, k) }), h('span', { class: 'tn-value-v mono', text: v.label }))));
        return h('div', { class: 'tn-cfg' }, h('div', { class: 'tn-cfg-head' }, icon('file', 14), h('strong', { text: c.label }), h('span', { class: 'tn-muted mono', text: c.found ? '…\\' + String(c.path || '').split('\\').slice(-2).join('\\') : '' }), badge(c.found ? plural(rows.length, 'Wert gelesen', 'Werte gelesen') : 'nicht gefunden', c.found ? 'ok' : 'warn')), body);
      });
      const running = (s.analysis.running || []).length ? h('p', { class: 'tn-note is-warn' }, icon('warn', 14), h('span', { text: 'Das Spiel läuft gerade (' + s.analysis.running.join(', ') + '). Schließ es, bevor du Änderungen anwendest.' })) : null;
      const infoNote = s.info && s.info.note ? h('p', { class: 'tn-note' }, icon('info', 14), h('span', { text: s.info.note })) : null;
      const prov = providerPickerOnce();
      const go = button({ label: 'KI recherchiert jetzt', icon: 'sparkles', variant: 'primary', cls: 'btn-brand btn-lg', onClick: () => research(), attrs: { 'data-testid': 'tuner-research' } });
      wrap.append(
        h('section', { class: 'card pad-24 tn-block' },
          h('div', { class: 'tn-block-head' }, h('div', {}, h('h3', { class: 'tn-h3', text: 'Das hat VELOX gefunden' }), h('p', { class: 'tn-muted', text: (tier.label ? tier.label + ' – ' : '') + 'Diese Daten (und nur diese) gehen an die KI.' }))),
          chips, running, infoNote, cfgs),
        h('section', { class: 'card pad-24 tn-block' },
          h('div', { class: 'tn-block-head' }, h('div', {}, h('h3', { class: 'tn-h3', text: 'Jetzt recherchieren' }), h('p', { class: 'tn-muted', text: s.mode === 'files' ? 'Die KI sucht Empfehlungen und VELOX prüft jede gegen die Freigabeliste dieses Spiels.' : 'Bei diesem Spiel gibt es keine Einstellungsdatei, die VELOX sicher ändern darf: Du bekommst Windows-Einstellungen und eine Checkliste für das Spielmenü.' }))),
          ccGuard(ctx, Object.assign({ unlocked: () => h('div', {}, prov, h('div', { class: 'tn-start-row' }, go)) }, TUNER_GATE))));
      return wrap;
    }
    const chip = (ic, text) => h('span', { class: 'tn-chip' }, icon(ic, 14), h('span', { text }));
    function labelOf(s, cfgId, key) {
      const st = cache.state && cache.state.keyLabels;
      return (st && st[key]) || String(key).split(/[\/|]/).pop().replace(/^setting\./, '');
    }
    function providerPickerOnce() {
      const wrap = providerPicker();
      hint = wrap.querySelector('[data-hint]');
      hint.textContent = (PROVIDERS.find(p => p.value === cache.provider) || PROVIDERS[0]).title;
      return wrap;
    }

    // ---------------------------------------------------------------- 3) research
    async function research() {
      view = 'research';
      const j = await job('tuner-research', { sessionId: session.id, provider: cache.provider }, 'research', { failTitle: 'Recherche fehlgeschlagen', opts: { quietCancel: true } });
      if (takeSession(j)) { checked.clear(); preselect(); view = 'plan'; renderAll(); toast({ type: 'ok', title: 'Plan fertig', text: plural((session.plan.changes || []).length, 'Änderung', 'Änderungen') + ' – prüf sie unten und wende nur an, was du willst.' }); }
      else { view = 'analyze'; renderAll(); }
    }
    function viewResearch() {
      const wrap = h('div', { class: 'tn-view' });
      const name = (PROVIDERS.find(p => p.value === cache.provider) || {}).label || 'KI';
      wrap.append(livePanel(cache.provider === 'offline' ? 'VELOX liest die Wissensbasis' : name + ' recherchiert im Web', 'Das dauert bei der Websuche meist 1 bis 4 Minuten. Du siehst unten live, was passiert.', true));
      return wrap;
    }
    function preselect() { checked.clear(); for (const c of (session.plan.changes || [])) checked.add(c.id); }

    // ---------------------------------------------------------------- 4) plan
    function sourceLinks(list) {
      if (!list || !list.length) return null;
      return h('div', { class: 'tn-sources' }, list.map(s => h('a', { class: ['tn-source', 'k-' + s.kind], href: s.url, target: '_blank', rel: 'noopener noreferrer', title: s.title + (s.verified ? ' – von der KI geöffnet oder in den Suchergebnissen gesehen' : ' – von der KI genannt, nicht bestätigt') },
        icon(s.kind === 'official' ? 'shieldCheck' : s.kind === 'community' ? 'user' : 'external', 12), h('span', { text: host(s.url) }), s.verified ? h('span', { class: 'tn-src-ok', title: 'bestätigt' }, icon('check', 11)) : null)));
    }
    function changeRow(c, locked) {
      const cb = checkbox({ checked: checked.has(c.id) && !locked, disabled: !!locked, label: c.label, onChange: (v) => { v ? checked.add(c.id) : checked.delete(c.id); syncApply(); } });
      const [rl, rt] = RISK[c.risk] || RISK.safe;
      const applied = !!(session.applied || {})[c.id];
      return h('li', { class: ['tn-change', applied && 'is-applied'], 'data-id': c.id, 'data-testid': 'tuner-change' },
        h('div', { class: 'tn-change-main' }, cb,
          h('span', { class: 'tn-change-vals' }, h('span', { class: 'tn-from mono', text: c.fromLabel }), icon('arrowRight', 14), h('span', { class: 'tn-to mono', text: c.toLabel })),
          h('span', { class: 'grow' }), applied ? badge('aktiv', 'ok', 'check') : null, badge(rl, rt)),
        h('p', { class: 'tn-why', text: c.why }),
        h('div', { class: 'tn-effects' },
          h('span', { class: 'tn-eff' }, h('b', { text: 'Wirkung ' }), c.effect),
          h('span', { class: 'tn-eff is-trade' }, h('b', { text: 'Preis ' }), c.tradeoff)),
        sourceLinks(c.sources));
    }
    let applyBtn = null; let countEl = null;
    function syncApply() {
      if (!applyBtn) return;
      const n = (session.plan.changes || []).filter(c => checked.has(c.id) && !(session.applied || {})[c.id]).length;
      applyBtn.disabled = !n || !!busyKind;
      const l = applyBtn.querySelector('.btn-label'); if (l) l.textContent = n ? plural(n, 'Änderung', 'Änderungen') + ' anwenden' : 'Nichts ausgewählt';
      if (countEl) countEl.textContent = n + ' von ' + (session.plan.changes || []).length + ' ausgewählt';
    }
    function viewPlan() {
      const wrap = h('div', { class: 'tn-view' });
      if (busyKind === 'apply' || busyKind === 'revert') { wrap.append(livePanel(busyKind === 'apply' ? 'VELOX schreibt die Änderungen' : 'VELOX nimmt zurück', 'Mit Sicherung der Originaldatei …', false)); return wrap; }
      if (busyKind === 'before') { wrap.append(measurePanel('VORHER')); return wrap; }
      const s = session; const p = s.plan;
      const by = new Map();
      for (const c of p.changes || []) { if (!by.has(c.group)) by.set(c.group, []); by.get(c.group).push(c); }
      const fromWho = p.offline ? (p.fallback ? 'Wissensbasis (Rückfall)' : 'Wissensbasis (ohne Websuche)') : (PROVIDERS.find(x => x.value === p.provider) || { label: p.provider }).label + (p.model && p.model !== 'Testmodus' ? ' · ' + p.model : '');
      const head = h('section', { class: 'card pad-24 tn-block tn-plan-head', 'data-testid': 'tuner-plan' },
        h('div', { class: 'tn-block-head' }, h('div', {},
          h('h3', { class: 'tn-h3', text: 'Der Plan' }),
          h('p', { class: 'tn-summary', text: p.summary })),
          h('div', { class: 'tn-plan-meta' }, badge(fromWho, p.offline ? 'neutral' : 'accent', p.offline ? 'log' : 'sparkles'), badge(plural((p.sources || []).length, 'Quelle', 'Quellen'), 'neutral', 'external'), p.simulated ? badge('Testmodus', 'warn') : null)),
        p.fallback ? h('p', { class: 'tn-note is-warn' }, icon('warn', 14), h('span', { text: (PROVIDERS.find(x => x.value === p.fallback.provider) || {}).label + ' ging nicht: ' + p.fallback.error + ' Darum nimmt VELOX die Wissensbasis.' })) : null,
        p.usage && p.usage.web_searches ? h('p', { class: 'tn-muted', text: 'Websuchen dieser Recherche: ' + p.usage.web_searches + ' (Anthropic berechnet 10 $ pro 1000).' }) : null,
        (p.alreadySet ? h('p', { class: 'tn-muted', text: plural(p.alreadySet, 'Empfehlung steht', 'Empfehlungen stehen') + ' bei dir schon so – die tauchen unten nicht auf.' }) : null));
      wrap.append(head);

      if (!(p.changes || []).length) {
        wrap.append(h('section', { class: 'card pad-24' }, emptyState({ icon: 'checkCircle', title: s.mode === 'guide' ? 'Hier hilft nur das Spielmenü' : 'Hier gibt es nichts zu ändern', text: s.mode === 'guide' ? 'Die Checkliste unten zeigt dir, was du im Spiel selbst einstellst.' : 'Deine Einstellungen passen schon zum Ziel.' })));
      } else {
        const bar = h('div', { class: 'tn-bulk' },
          button({ label: 'Alle', variant: 'ghost', size: 'sm', onClick: () => { for (const c of p.changes) if (!(s.applied || {})[c.id]) checked.add(c.id); renderView(); } }),
          button({ label: 'Keine', variant: 'ghost', size: 'sm', onClick: () => { checked.clear(); renderView(); } }),
          countEl = h('span', { class: 'tn-muted', 'data-count': '' }));
        const groups = [...by.entries()].map(([g, list]) => h('section', { class: 'card pad-24 tn-block' }, h('h3', { class: 'tn-h3 tn-group', text: g }), h('ul', { class: 'tn-changes' }, list.map(c => changeRow(c, false)))));
        const before = measureCard();
        wrap.append(bar, ...groups);
        const roBox = [];
        for (const c of s.analysis.configs || []) if (c.readOnlyAllowed && c.found) {
          roBox.push(checkbox({ checked: readOnly.has(c.id), label: 'Datei danach schreibgeschützt lassen (' + c.label + ')', desc: c.readOnlyWhy, onChange: (v) => { v ? readOnly.add(c.id) : readOnly.delete(c.id); } }));
        }
        applyBtn = button({ label: 'Anwenden', icon: 'bolt', variant: 'primary', cls: 'btn-brand btn-lg', onClick: () => applySelected(), attrs: { 'data-testid': 'tuner-apply' } });
        wrap.append(before, h('section', { class: 'card pad-24 tn-applybar' },
          roBox.length ? h('div', { class: 'tn-ro' }, roBox) : null,
          h('div', { class: 'tn-apply-row' }, h('div', { class: 'grow tn-muted', text: 'Das Spiel muss dafür geschlossen sein. VELOX sichert die Originaldatei vorher exakt – „Alles zurück“ stellt sie wieder her.' }), ccGuard(ctx, Object.assign({ compact: true, unlocked: () => applyBtn }, TUNER_GATE)))));
        syncApply();
      }
      wrap.append(...extraCards(p));
      return wrap;
    }
    function extraCards(p) {
      const out = [];
      if ((p.manual || []).length) {
        out.push(h('section', { class: 'card pad-24 tn-block', 'data-testid': 'tuner-manual' },
          h('h3', { class: 'tn-h3', text: 'Manuell im Spiel einstellen' }),
          h('p', { class: 'tn-muted', text: 'Das kann nur das Spielmenü – oder VELOX darf es bei diesem Spiel nicht ändern. Hak es für dich ab.' }),
          h('ul', { class: 'tn-manual' }, p.manual.map(m => h('li', { class: 'tn-man' }, checkbox({ label: m.text, desc: m.why || null }), m.origin === 'ki' ? badge('von der KI', 'accent', 'sparkles') : null, sourceLinks(m.sources))))));
      }
      if ((p.launch || []).length) {
        out.push(h('section', { class: 'card pad-24 tn-block', 'data-testid': 'tuner-launch' },
          h('h3', { class: 'tn-h3', text: 'Startoptionen zum Kopieren' }),
          h('p', { class: 'tn-muted', text: 'VELOX trägt sie nirgends ein – du setzt sie selbst im Launcher.' }),
          h('ul', { class: 'tn-launch' }, p.launch.map(l => h('li', { class: 'tn-lo' }, h('code', { class: 'mono tn-code', text: l.text }), h('span', { class: 'grow tn-muted', text: l.why + (l.where ? ' ' + l.where : '') }),
            button({ label: 'Kopieren', variant: 'ghost', size: 'sm', icon: 'file', onClick: () => { try { navigator.clipboard.writeText(l.text); toast({ type: 'ok', title: 'Kopiert', text: l.text }); } catch { toast({ type: 'info', title: l.text }); } } }))))));
      }
      if ((p.rejected || []).length) {
        out.push(h('details', { class: 'card pad-24 tn-block tn-details', 'data-testid': 'tuner-rejected' },
          h('summary', {}, icon('shieldCheck', 16), h('span', { text: plural(p.rejected.length, 'Vorschlag', 'Vorschläge') + ' hat VELOX verworfen' }), h('span', { class: 'tn-muted', text: 'Weil sie nicht auf der Freigabeliste dieses Spiels stehen' })),
          h('ul', { class: 'tn-rej' }, p.rejected.map(r => h('li', {}, h('b', { text: r.what }), h('span', { class: 'tn-muted', text: ' – ' + r.reason }))))));
      }
      if ((p.sources || []).length) {
        out.push(h('section', { class: 'card pad-24 tn-block', 'data-testid': 'tuner-sources' }, h('h3', { class: 'tn-h3', text: 'Quellen' }),
          h('p', { class: 'tn-muted', text: 'Mit Haken: von der KI geöffnet oder in den Suchergebnissen gesehen. Prüf sie selbst – die KI kann sich irren.' }),
          h('ul', { class: 'tn-srclist' }, p.sources.map(s => h('li', {}, h('a', { href: s.url, target: '_blank', rel: 'noopener noreferrer', class: 'tn-srclink' }, icon('external', 13), h('span', { text: s.title })), h('span', { class: 'tn-muted mono', text: host(s.url) }), s.verified ? badge('bestätigt', 'ok', 'check') : badge('genannt', 'neutral'), s.kind === 'official' ? badge('offiziell', 'accent') : null)))));
      }
      if ((p.log || []).length) {
        out.push(h('details', { class: 'card pad-24 tn-block tn-details', 'data-testid': 'tuner-log' },
          h('summary', {}, icon('log', 16), h('span', { text: 'Protokoll der Recherche' }), h('span', { class: 'tn-muted', text: 'Was die KI gesucht und gelesen hat' })),
          h('div', { class: 'tn-log tn-log-static' }, p.log.map(l => h('div', { class: ['tn-log-line', 'is-' + l.level] }, h('span', { class: 'tn-log-ic' }, icon(LOG_ICON[(/^([A-Za-zÄÖÜäöüß]+)[:\s]/.exec(l.msg) || [])[1]] || 'minus', 13)), h('span', { class: 'tn-log-t mono', text: '' }), h('span', { class: 'tn-log-msg', text: l.msg }))))));
      }
      if (p.sent) {
        out.push(h('details', { class: 'card pad-24 tn-block tn-details' }, h('summary', {}, icon('lock', 16), h('span', { text: 'Was genau an die KI gegangen ist' }), h('span', { class: 'tn-muted', text: 'Nur Hardware, Spielname, Ziel und Einstellungswerte' })), h('pre', { class: 'tn-pre mono', text: prettyJson(p.sent) })));
      }
      return out;
    }
    const prettyJson = (t) => { try { return JSON.stringify(JSON.parse(t), null, 2); } catch { return String(t); } };

    // ---------------------------------------------------------------- measuring
    function measureCard() {
      const r = (session.rounds || [])[(session.rounds || []).length - 1];
      const have = (session.pendingBeforeRun) || (r && r.beforeRun && !r.after ? r.beforeRun : null);
      return h('section', { class: 'card pad-24 tn-block tn-measure-card', 'data-testid': 'tuner-before' },
        h('div', { class: 'tn-block-head' }, h('div', {}, h('h3', { class: 'tn-h3', text: 'VORHER messen (empfohlen)' }), h('p', { class: 'tn-muted', text: 'Nur damit VELOX nachher ehrlich vergleichen kann. Du kannst auch ohne anwenden.' }))),
        have ? h('p', { class: 'tn-note is-ok' }, icon('checkCircle', 14), h('span', { text: 'VORHER gemessen: Ø ' + nf(have.avgFps, 1) + ' FPS · 1 % Low ' + nf(have.low1, 1) })) : null,
        guide('VORHER'),
        button({ label: have ? 'VORHER neu messen' : 'VORHER messen (30 s)', icon: 'gauge', variant: 'secondary', onClick: () => bench('before'), attrs: { 'data-testid': 'tuner-bench-before' } }));
    }
    function guide(phase) {
      return h('ol', { class: 'tn-guide' },
        h('li', {}, phase === 'NACHHER' ? 'Starte das Spiel neu (die Änderungen wirken erst dann).' : 'Starte das Spiel.'),
        h('li', {}, 'Geh an dieselbe Stelle wie bei der anderen Messung – am besten eine, wo es sonst ruckelt.'),
        h('li', {}, 'Klick unten auf Messen und wechsle ins Spiel. VELOX wartet 10 Sekunden, misst dann 30 Sekunden und sagt dir Bescheid.'));
    }
    function measurePanel(phase) {
      return livePanel('Messung ' + phase + ' läuft', 'Wechsle jetzt ins Spiel und bleib an deiner Stelle.', true);
    }
    async function bench(phase) {
      const sim = !!(cache.state && cache.state.simulate && (ctx.mode || {}).simulate);   // Testmodus: a short made-up run
      const j = await job('tuner-bench', { sessionId: session.id, phase, seconds: sim ? 8 : 30, delay: sim ? 0 : 10 }, phase, { failTitle: 'Messung fehlgeschlagen', opts: { quietCancel: true } });
      if (!j || j.status !== 'done') { renderAll(); return; }
      session = j.result.session; cache.session = session;
      if (phase === 'after') { view = 'result'; renderAll(); if (j.result.compare && j.result.compare.verdict === 'better') toast({ type: 'ok', title: 'Besser als vorher', text: j.result.compare.text }); }
      else { renderAll(); toast({ type: 'ok', title: 'VORHER gemessen', text: 'Ø ' + nf(j.result.run.avgFps, 1) + ' FPS. Jetzt kannst du den Plan anwenden.' }); }
    }
    function viewMeasure() {
      const wrap = h('div', { class: 'tn-view' });
      if (busyKind === 'after') { wrap.append(measurePanel('NACHHER')); return wrap; }
      if (busyKind === 'revert') { wrap.append(livePanel('VELOX nimmt zurück', 'Mit exakter Wiederherstellung …', false)); return wrap; }
      const s = session; const r = s.rounds[s.rounds.length - 1];
      const have = r && r.beforeRun;
      wrap.append(
        h('section', { class: 'card pad-24 tn-block tn-done', 'data-testid': 'tuner-measure' },
          h('div', { class: 'tn-block-head' }, h('div', {}, h('h3', { class: 'tn-h3', text: 'Angewendet – jetzt nachmessen' }), h('p', { class: 'tn-muted', text: plural(Object.keys(s.applied).length, 'Änderung ist', 'Änderungen sind') + ' aktiv. Sie wirken erst, wenn du das Spiel neu startest.' }))),
          have ? h('p', { class: 'tn-note is-ok' }, icon('checkCircle', 14), h('span', { text: 'VORHER: Ø ' + nf(have.avgFps, 1) + ' FPS · 1 % Low ' + nf(have.low1, 1) })) : h('p', { class: 'tn-note is-warn' }, icon('warn', 14), h('span', { text: 'Es gibt keine VORHER-Messung – VELOX kann nur NACHHER messen, aber nicht vergleichen. Du kannst ' }), h('span', { text: 'alles zurücknehmen, vorher messen und neu anwenden.' })),
          guide('NACHHER'),
          h('div', { class: 'tn-row' }, button({ label: 'NACHHER messen (30 s)', icon: 'gauge', variant: 'primary', cls: 'btn-brand', onClick: () => bench('after'), attrs: { 'data-testid': 'tuner-bench-after' } }), revertAllBtn())),
        h('section', { class: 'card pad-24 tn-block' }, h('h3', { class: 'tn-h3', text: 'Was aktiv ist' }), h('ul', { class: 'tn-changes' }, (s.plan.changes || []).filter(c => s.applied[c.id]).map(c => changeRow(c, true)))));
      wrap.append(...extraCards(s.plan).slice(0, 2));
      return wrap;
    }
    function revertAllBtn() {
      return button({ label: 'Alles zurück auf das Original', icon: 'undo', variant: 'secondary', onClick: () => revert({ all: true }, 'Alles zurück auf den Stand vor dem Tuning?', 'Die Spiel-Einstellungsdatei wird Byte für Byte wiederhergestellt, Windows-Einstellungen gehen zurück.'), attrs: { 'data-testid': 'tuner-revert-all' } });
    }

    // ---------------------------------------------------------------- apply / revert
    async function applySelected() {
      const ids = (session.plan.changes || []).filter(c => checked.has(c.id) && !session.applied[c.id]).map(c => c.id);
      if (!ids.length) return;
      const files = (session.plan.changes || []).some(c => ids.includes(c.id) && c.kind === 'file');
      const ok = await confirmDialog({ title: plural(ids.length, 'Änderung', 'Änderungen') + ' anwenden?', text: (files ? 'Das Spiel muss geschlossen sein. ' : '') + 'VELOX sichert die Originaldatei exakt und kann alles jederzeit zurücknehmen. Anti-Cheat ist nicht betroffen – es ändert sich nur, was du auch im Spielmenü ändern würdest.', confirmLabel: 'Anwenden', icon: 'bolt' });
      if (!ok) return;
      const j = await job('tuner-apply', { sessionId: session.id, changeIds: ids, readOnly: [...readOnly] }, 'apply', { failTitle: 'Anwenden fehlgeschlagen', opts: { quietError: true } });
      if (j && j.status === 'error') {
        const closed = /Schließ das Spiel/.test(j.error || '');
        toast({ type: closed ? 'warn' : 'error', title: closed ? 'Das Spiel läuft noch' : 'Anwenden fehlgeschlagen', text: ctx.friendlyError(j.error) });
        renderAll(); return;
      }
      if (!takeSession(j)) { renderAll(); return; }
      const r = j.result;
      if ((r.failed || []).length) toast({ type: 'warn', title: plural(r.failed.length, 'Änderung', 'Änderungen') + ' nicht angewendet', text: r.failed.map(f => f.error).join(' ') });
      view = (r.applied || []).length ? 'measure' : 'plan';
      renderAll();
      if ((r.applied || []).length) toast({ type: 'ok', title: plural(r.applied.length, 'Änderung', 'Änderungen') + ' angewendet', text: 'Starte das Spiel neu und miss NACHHER.' });
    }
    async function revert(params, title, text, nextRound) {
      const ok = await confirmDialog({ title, text, confirmLabel: 'Zurücknehmen', icon: 'undo' });
      if (!ok) return;
      const j = await job('tuner-revert', Object.assign({ sessionId: session.id }, params, nextRound ? { nextRound: true } : {}), 'revert', { failTitle: 'Zurücknehmen fehlgeschlagen', opts: { quietError: true } });
      if (j && j.status === 'error') { toast({ type: /Schließ das Spiel/.test(j.error || '') ? 'warn' : 'error', title: 'Nicht zurückgenommen', text: ctx.friendlyError(j.error) }); renderAll(); return; }
      if (!takeSession(j)) { renderAll(); return; }
      view = viewFor(session);
      if (nextRound) view = 'measure';
      if (session.status === 'reverted') view = 'plan';
      renderAll();
      toast({ type: 'ok', title: 'Zurückgenommen', text: nextRound ? 'Runde ' + session.rounds.length + ' läuft: Spiel neu starten und NACHHER messen.' : 'Dein Spiel ist wieder so wie vorher.' });
    }

    // ---------------------------------------------------------------- 6) result
    function viewResult() {
      const wrap = h('div', { class: 'tn-view' });
      if (busyKind === 'revert') { wrap.append(livePanel('VELOX nimmt zurück', 'Mit exakter Wiederherstellung …', false)); return wrap; }
      const s = session;
      const rounds = (s.rounds || []);
      const last = rounds[rounds.length - 1];
      const done = rounds.filter(r => r.after);
      const cur = [...done].pop() || last;
      const cmp = cur.compare; const dec = cur.decision;
      const verdict = cmp ? cmp.verdict : 'none';
      const big = cmp ? (cmp.metrics.find(m => m.id === 'avgFps') || {}) : {};
      const pctEl = h('span', { class: 'tn-big-num mono', text: '0' });
      const head = h('section', { class: ['card', 'pad-24', 'tn-verdict', 'is-' + verdict], 'data-testid': 'tuner-result', 'data-verdict': verdict },
        h('div', { class: 'tn-verdict-num' }, h('span', { class: 'tn-big-sign mono', text: big.diffPct > 0 ? '+' : big.diffPct < 0 ? '−' : '±' }), pctEl, h('span', { class: 'tn-big-unit', text: '%' }), h('span', { class: 'tn-muted', text: 'Ø FPS' })),
        h('div', { class: 'tn-verdict-text' }, h('h3', { class: 'tn-h3', text: verdict === 'better' ? 'Messbar besser' : verdict === 'worse' ? 'Messbar schlechter' : verdict === 'same' ? 'Kein messbarer Unterschied' : 'Kein Vergleich möglich' }), h('p', { text: cmp ? cmp.text : 'Es fehlt eine VORHER-Messung.' }), ...(cmp ? (cmp.notes || []).map(n => h('p', { class: 'tn-muted', text: n })) : [])));
      wrap.append(head);
      const target = Math.abs(Number(big.diffPct) || 0);
      if (reducedMotion()) pctEl.textContent = nf(target, 1); else countUp(pctEl, target, { from: 0, duration: 900, format: (v) => nf(v, 1) });
      if (cur.beforeRun && cur.afterRun) {
        const chart = beforeAfterChart(cur); charts.push(chart);
        const rows = (cmp ? cmp.metrics : []).map(m => h('tr', {}, h('td', { text: m.label }), h('td', { class: 'mono', text: nf(m.before, 1) }), h('td', { class: 'mono', text: nf(m.after, 1) }),
          h('td', { class: ['mono', m.significant ? (m.better ? 'tn-good' : 'tn-bad') : 'tn-muted'], text: (m.diffPct > 0 ? '+' : '') + nf(m.diffPct, 1) + ' %' }), h('td', { class: 'tn-muted', text: m.significant ? 'echt (Schwankung ± ' + nf(m.noisePct, 1) + ' %)' : 'innerhalb der Messschwankung (± ' + nf(m.noisePct, 1) + ' %)' })));
        wrap.append(h('section', { class: 'card pad-24 tn-block' },
          h('div', { class: 'tn-block-head' }, h('div', {}, h('h3', { class: 'tn-h3', text: 'Vorher – nachher' }), h('p', { class: 'tn-muted', text: 'Runde ' + cur.n + ' · ' + (cur.afterRun.simulated ? 'Testmodus: Beispieldaten' : cur.afterRun.seconds + ' Sekunden gemessen') })),
            h('div', { class: 'tn-legend' }, h('span', { class: 'tn-leg is-before', text: 'vorher' }), h('span', { class: 'tn-leg is-after', text: 'nachher' }))),
          chart,
          h('table', { class: 'tn-table' }, h('thead', {}, h('tr', {}, ['Wert', 'Vorher', 'Nachher', 'Unterschied', 'Bewertung'].map(t => h('th', { text: t })))), h('tbody', {}, rows)),
          cur.afterRun && cur.beforeRun ? h('p', { class: 'tn-muted', text: 'Ruckler: ' + cur.beforeRun.stutters + ' vorher, ' + cur.afterRun.stutters + ' nachher.' }) : null));
      }
      if (cur.valuesCheck && (cur.valuesCheck.reset || []).length) {
        wrap.append(h('p', { class: 'tn-note is-warn card pad-16' }, icon('warn', 14), h('span', { text: 'Das Spiel hat diese Werte beim Start wieder zurückgesetzt: ' + cur.valuesCheck.reset.map(x => x.label).join(', ') + '. Die Messung zeigt darum nur einen Teil. Bei GTA V hilft „Datei schreibgeschützt“ – siehe Plan.' })));
      }
      if (dec) wrap.append(decisionCard(dec, cur));
      wrap.append(roundsCard(rounds));
      wrap.append(h('section', { class: 'card pad-24 tn-block tn-final' },
        h('div', { class: 'tn-row' }, h('div', { class: 'grow' }, h('h3', { class: 'tn-h3', text: 'Dein Profil' }), h('p', { class: 'tn-muted', text: 'Gespeichert als „Mein ' + s.game.name + '-Profil“ – ' + plural(Object.keys(s.applied).length, 'Änderung', 'Änderungen') + ' aktiv.' })),
          button({ label: 'Fertig', icon: 'check', variant: 'secondary', onClick: () => leave(), attrs: { 'data-testid': 'tuner-done' } }), revertAllBtn())));
      return wrap;
    }
    function decisionCard(dec, round) {
      const s = session;
      const labels = (dec.revertIds || []).map(id => (s.plan.changes.find(c => c.id === id) || {}).label).filter(Boolean);
      const act = h('div', { class: 'tn-row' });
      if (dec.action === 'revert-some' && dec.revertIds.length) {
        act.append(button({ label: dec.canNextRound ? 'Empfehlung umsetzen & Runde ' + (s.rounds.length + 1) + ' messen' : 'Empfehlung umsetzen', icon: 'undo', variant: 'primary', cls: 'btn-brand', onClick: () => revert({ changeIds: dec.revertIds }, 'Diese ' + dec.revertIds.length + ' zurücknehmen?', labels.join(', ') + ' gehen auf den alten Wert zurück.', dec.canNextRound), attrs: { 'data-testid': 'tuner-decision-apply' } }));
        act.append(button({ label: 'Alles behalten', variant: 'secondary', onClick: () => toast({ type: 'info', title: 'Alles bleibt', text: 'Du kannst jederzeit zurücknehmen.' }), attrs: { 'data-testid': 'tuner-decision-keep' } }));
      } else if (dec.action === 'revert-all') {
        act.append(button({ label: 'Alles zurück', icon: 'undo', variant: 'primary', cls: 'btn-brand', onClick: () => revert({ all: true }, 'Alles zurück auf den Stand vor dem Tuning?', 'Das Original wird wiederhergestellt.'), attrs: { 'data-testid': 'tuner-decision-apply' } }));
      } else if (dec.action === 'keep') {
        act.append(badge('Behalten', 'ok', 'check'));
      }
      return h('section', { class: ['card', 'pad-24', 'tn-decision', 'is-' + dec.action], 'data-testid': 'tuner-decision', 'data-action': dec.action },
        h('div', { class: 'tn-decision-ic' }, icon(dec.action === 'keep' ? 'checkCircle' : dec.action === 'none' ? 'info' : 'sparkles', 20)),
        h('div', { class: 'grow' }, h('h3', { class: 'tn-h3', text: 'Was VELOX jetzt empfiehlt' }), h('p', { text: dec.text }), act));
    }
    function roundsCard(rounds) {
      const list = h('ol', { class: 'tn-rounds' });
      for (const r of rounds) {
        const c = r.compare;
        list.appendChild(h('li', { class: ['tn-round', r.after && 'is-done'], 'data-testid': 'tuner-round' },
          h('span', { class: 'tn-round-n', text: 'Runde ' + r.n }),
          h('span', { class: 'grow', text: r.after ? (c ? c.text : 'gemessen') : 'wartet auf die NACHHER-Messung' }),
          c ? badge(c.verdict === 'better' ? 'besser' : c.verdict === 'worse' ? 'schlechter' : 'gleich', c.verdict === 'better' ? 'ok' : c.verdict === 'worse' ? 'error' : 'neutral') : null,
          h('span', { class: 'tn-muted', text: plural((r.changeIds || []).length, 'angewendet', 'angewendet') + (r.reverted && r.reverted.length ? ' · ' + r.reverted.length + ' zurückgenommen' : '') })));
      }
      const hist = (session.history || []).slice().reverse().slice(0, 8);
      return h('section', { class: 'card pad-24 tn-block', 'data-testid': 'tuner-rounds' }, h('h3', { class: 'tn-h3', text: 'Runden (höchstens drei)' }), list,
        h('details', { class: 'tn-details tn-hist' }, h('summary', {}, icon('history', 14), h('span', { text: 'Verlauf' })), h('ul', { class: 'tn-histlist' }, hist.map(x => h('li', {}, h('span', { class: 'mono tn-muted', text: fmtWhen(x.t) }), h('span', { text: ' ' + x.text }))))));
    }

    // ---------------------------------------------------------------- load
    async function loadState() {
      try { cache.state = await api.state(); } catch { return; /* the page works without the profile list */ }
      // the game cards show "Mein X-Profil": keep them in step without scanning again
      const by = new Map((cache.state.profiles || []).map(p => [p.key, p]));
      if (cache.scan) for (const g of cache.scan.games || []) { const p = by.get(g.key); g.profile = p ? { name: p.name, lastTuned: p.lastTuned, lastSession: p.lastSession, active: p.active, goal: p.goal } : null; }
    }
    async function loadScan(force, tries = 0) {
      if (cache.scan && !force) return;
      cache.scan = null; if (view === 'game') renderAll();
      // the first-run scan of the app may still be busy: wait for it instead of asking for a second job
      await new Promise((resolve) => (ctx.whenIdle ? ctx.whenIdle(resolve) : resolve()));
      if (!alive) return;
      const j = await ctx.runJob('tuner-scan', {}, { overlay: false, quiet: true, quietError: true, quietBusy: true, background: true });
      if (!alive) return;
      if (j && j.status === 'done' && j.result) { cache.scan = j.result; cache.state = j.result.state || cache.state; }
      else if (!j && tries < 8) { setTimeout(() => { if (alive && !cache.scan) loadScan(false, tries + 1); }, 1200); return; }
      else cache.scan = { games: [] };
      if (view === 'game') renderAll();
    }

    renderAll();
    (async () => {
      await loadState();
      if (alive && view === 'game') renderAll();
      await loadScan(false);
      if (opts && opts.game && view === 'game') { const sel = content.querySelector('.tn-game.is-on'); if (sel && sel.scrollIntoView) sel.scrollIntoView({ block: 'nearest' }); }
    })();
    return { destroy() { alive = false; stopTimer(); dispose(); } };
  }
};
