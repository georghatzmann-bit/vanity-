// KI-Vorschlag: "Sag, was du willst" - the wish in your own words plus an optional goal, then Claude Code ANALYSES the PC first (VELOX reads the
// facts, read-only; Claude Code decides what fits this system: Windows tweaks, BIOS goals with their way, game profiles, the order and the
// reasons; VELOX checks every entry) and the result is ONE preview with a reason per step and ONE confirmation (ui/js/pages/analysis.js,
// core/AiAnalyze.ps1). VELOX 4.1: this needs Claude Code installed and logged in (Claude-Code-Freischaltung, core/AiGate.ps1) - without it the
// page shows the calm card "Mit Claude Code freischalten" and says what stays free (single switches, packages, "Dein Plan" step by step).
// The other KI providers (Claude API, Groq, Smart-Analyse) stay for "Frag VELOX" and "Dein Plan" wording; they do not plan here.
import { icon } from '../icons.js';
import { h, clear, button, checkbox, scoreRing, toast, plural, stagger, reducedMotion, emptyState, append, radioKeys, setBar } from '../ui.js';
import { api } from '../api.js';
import { loadAiStatus, ccReady, modelName } from '../ai.js';
import { ccGuard } from './settings-ai.js';
import { analysisSummary, honestLine, loadAnalysis, runAnalysis, openAnalysisPlan } from './analysis.js';

export const GOALS = [
  { id: 'gaming', label: 'Gaming', icon: 'gamepad', desc: 'Mehr FPS, weniger Ruckler' },
  { id: 'competitive', label: 'Esport', icon: 'target', desc: 'Niedrigste Latenz' },
  { id: 'balanced', label: 'Ausgewogen', icon: 'scale', desc: 'Schneller ohne Nachteile' },
  { id: 'privacy', label: 'Datenschutz', icon: 'eye-off', desc: 'Weniger Daten an Microsoft' },
  { id: 'laptop', label: 'Laptop', icon: 'battery', desc: 'Leistung und Akku' },
  { id: 'streaming', label: 'Streaming', icon: 'broadcast', desc: 'Spielen und streamen' },
  { id: 'fivem', label: 'FiveM', icon: 'car', desc: 'FiveM und GTA V' }
];

const WISH_EXAMPLES = ['Mehr FPS in FiveM', 'Weniger Ruckler beim Streamen', 'Mein PC soll leiser und kühler sein', 'Schneller starten und weniger Hintergrund-Programme'];

const SEV = { good: ['Gut', 'ok', 'checkCircle'], info: ['Hinweis', 'info', 'info'], warn: ['Warnung', 'warn', 'warn'], bad: ['Problem', 'error', 'xCircle'] };
export function severityBadge(sev) {
  const [label, tone, ic] = SEV[sev] || SEV.info;
  return h('span', { class: 'badge badge-' + tone + ' sev-badge', 'data-sev': sev }, icon(ic, 12), h('span', { text: label }));
}

export default {
  id: 'advisor', title: 'KI-Vorschlag', icon: 'brain', desc: 'Sag, was du willst – Claude Code analysiert deinen PC und plant, du entscheidest', keywords: 'ki ai claude code analyse optimieren optimierer wunsch vorschlag plan bios automatisch',
  mount(el, ctx, opts) {
    const formFactor = ctx.state.profile && ctx.state.profile.formFactor;
    let goal = ctx.cache.goal || (formFactor === 'laptop' ? 'laptop' : 'gaming');
    let allowRisky = false;
    let running = false;
    const stage = h('div', { class: 'ai-stage' });

    // ---------- setup card (only reachable with Claude Code, see ccGuard below)
    const goalBox = h('div', { class: 'goal-grid', role: 'radiogroup', 'aria-label': 'Ziel' });
    for (const g of GOALS) {
      const b = h('button', { class: 'goal ripple-host', type: 'button', role: 'radio', 'aria-checked': String(g.id === goal), 'data-goal': g.id },
        h('span', { class: 'goal-icon' }, icon(g.icon, 18)), h('span', { class: 'goal-text' }, h('span', { class: 'goal-label', text: g.label }), h('span', { class: 'goal-desc', text: g.desc })));
      b.addEventListener('click', () => { goal = g.id; for (const x of goalBox.children) x.setAttribute('aria-checked', String(x.dataset.goal === goal)); });
      goalBox.appendChild(b);
    }
    radioKeys(goalBox, (b) => b.click());
    const text = h('textarea', { class: 'textarea wish-text', rows: 3, maxLength: 600, placeholder: 'z. B. „Mehr FPS in FiveM“, „Mein PC soll leiser und kühler sein“ oder „Weniger Ruckler beim Streamen“', 'aria-label': 'Dein Wunsch in Worten', 'data-testid': 'advisor-wish', value: ctx.cache.advisorText || '' });
    const wishChips = h('div', { class: 'wish-chips', 'aria-label': 'Beispiele' }, WISH_EXAMPLES.map(w => h('button', { class: 'wish-chip', type: 'button', 'data-testid': 'wish-example', onClick: () => { text.value = w; text.focus(); } }, h('span', { text: w }))));
    const startBtn = button({ label: 'Mit Claude Code analysieren', icon: 'sparkles', variant: 'primary', cls: 'btn-brand btn-lg', onClick: () => start(), attrs: { 'data-testid': 'advisor-start' } });
    const setupCard = () => h('section', { class: 'card ai-setup pad-24', 'data-testid': 'advisor-setup' },
      h('div', { class: 'ai-setup-grid' },
        h('div', { class: 'ai-field ai-wish' }, h('div', { class: 'field-label', text: 'Sag, was du willst' }), text, wishChips),
        h('div', { class: 'ai-field' }, h('div', { class: 'field-label', text: 'Worauf soll optimiert werden?' }), goalBox),
        h('div', { class: 'ai-field' }, h('div', { class: 'field-label', text: 'Wer analysiert?' }),
          h('p', { class: 'fine prov-desc', text: 'Claude Code auf deinem PC, mit deinem Claude-Konto. VELOX liest zuerst nur lesend (Hardware, BIOS, Spiele, Tweak-Status) – Claude Code bekommt keine Werkzeuge, keine Befehle und keine Dateien.' }),
          checkbox({ label: 'Riskante Tweaks erlauben', desc: 'Sonst schlägt Claude Code nur sichere und mittlere Tweaks vor. Riskantes ist nie vorausgewählt.', onChange: (v) => { allowRisky = v; } }))),
      h('div', { class: 'ai-setup-foot' }, h('p', { class: 'fine', text: 'Claude Code schlägt vor, VELOX prüft jeden Schritt – es verändert sich nichts, bevor du den Plan siehst und bestätigst.' }), startBtn));

    const free = 'Frei: einzelne Schalter, Pakete, Rückgängig, Aufräumen, PC-Doktor, Netzwerk und der BIOS-Plan – und „Dein Plan“ führt dich Schritt für Schritt durch.';
    const locked = () => h('section', { class: 'card pad-24 an-free', 'data-testid': 'advisor-free' },
      h('div', { class: 'an-card-head' }, h('span', { class: 'an-card-icon' }, icon('sliders', 18)), h('div', { class: 'an-card-titles' }, h('span', { class: 'eyebrow', text: 'Ohne Claude Code' }), h('h2', { class: 'section-title', text: 'Du entscheidest Schritt für Schritt' }))),
      h('p', { class: 'an-text', text: 'Wähl Pakete oder einzelne Anpassungen selbst – VELOX erklärt jede und sichert alles vorher. Auf Start führt dich „Dein Plan“ der Reihe nach durch das, was bei deinem PC offen ist.' }),
      h('div', { class: 'an-actions' }, button({ label: 'Zu den Paketen', icon: 'package', variant: 'secondary', attrs: { 'data-testid': 'advisor-free-packages' }, onClick: () => ctx.navigate('presets') }), button({ label: 'Zu Start', icon: 'home', variant: 'ghost', onClick: () => ctx.navigate('overview') })));
    el.appendChild(ccGuard(ctx, {
      feature: 'analyze', title: 'Mit Claude Code freischalten',
      why: 'Claude Code analysiert zuerst deinen PC und plant dann individuell: welche Windows-Anpassungen, welche BIOS-Einstellungen auf welchem Weg und welche Spiel-Profile zu deinem System passen. Danach macht VELOX fast alles mit einer einzigen Bestätigung.',
      free, locked, unlocked: () => {
        // the stored analysis (if any) shows right away, the backend decides elsewhere whether it still fits this PC
        const box = h('div', { class: 'ai-unlocked' }, setupCard(), stage);
        idle();
        loadAnalysis(ctx).then(() => { if (stage.isConnected && !running && !stage.querySelector('[data-testid="advisor-result"]')) idle(); });
        return box;
      }
    }));
    loadAiStatus(ctx).catch(() => {});

    function idle() {
      clear(stage);
      const st = ctx.cache.analysis;
      if (st && st.result) { showResult(st.result, false); return; }
      stage.appendChild(h('section', { class: 'card pad-24' }, emptyState({ icon: 'radar', title: 'Bereit für die Analyse', text: 'Wähl oben dein Ziel und starte die Analyse. VELOX liest deinen PC nur lesend, Claude Code legt fest, was zu deinem System passt – du siehst danach jeden Schritt mit seiner Begründung.' })));
    }

    // ---------- radar
    function radar() {
      const blips = h('div', { class: 'radar-blips' });
      const stepTxt = h('div', { class: 'radar-step', text: 'Wird gestartet …' });
      const pctTxt = h('div', { class: 'radar-pct', text: '0 %' });
      const bar = h('div', { class: 'pbar' }, h('div', { class: 'pbar-fill' }));
      const steps = h('ol', { class: 'radar-steps' });
      const cancel = button({ label: 'Abbrechen', variant: 'ghost', size: 'sm', onClick: () => { if (ctx.busy && ctx.busy.id) api.cancelJob(ctx.busy.id).catch(() => {}); cancel.disabled = true; } });
      const box = h('section', { class: 'card ai-radar pad-24', 'data-testid': 'advisor-radar' },
        h('div', { class: 'radar' }, h('div', { class: 'radar-grid' }), h('div', { class: 'radar-sweep' }), blips, h('div', { class: 'radar-core' }, icon('brain', 26))),
        h('div', { class: 'radar-side' },
          h('div', { class: 'eyebrow', text: 'Claude Code analysiert' }),
          stepTxt, h('div', { class: 'radar-progress' }, bar, pctTxt), steps, h('div', { class: 'radar-foot' }, cancel)));
      let seen = 0;
      box.update = (job) => {
        const p = Math.round((job.progress || 0) * 100);
        pctTxt.textContent = p + ' %';
        setBar(bar.firstChild, p / 100, 0.03);
        if (job.step) stepTxt.textContent = job.step;
        const log = job.log || [];
        for (; seen < log.length; seen++) {
          const l = log[seen];
          for (const prev of steps.querySelectorAll('.is-current')) prev.classList.remove('is-current');
          const tag = l.level === 'warn' ? 'Auffällig' : l.level === 'error' ? 'Fehler' : l.level === 'ok' ? 'Fertig' : '';
          steps.appendChild(h('li', { class: 'radar-li lv-' + l.level + ' is-current' }, icon(l.level === 'warn' ? 'warn' : l.level === 'error' ? 'xCircle' : 'check', 14), h('span', { text: l.msg }), tag ? h('span', { class: 'log-tag', text: tag }) : null));
          while (steps.children.length > 7) steps.firstElementChild.remove();
          const ang = (seen * 137.5) % 360; const rad = 22 + (seen * 29) % 58;
          const bx = 50 + Math.cos(ang * Math.PI / 180) * rad * 0.5; const by = 50 + Math.sin(ang * Math.PI / 180) * rad * 0.5;
          blips.appendChild(h('span', { class: 'blip' + (l.level === 'warn' ? ' blip-warn' : ''), style: { left: bx + '%', top: by + '%' } }));
        }
      };
      return box;
    }

    async function start() {
      if (running) return;
      if (!ccReady(ctx)) return;
      running = true;
      ctx.cache.goal = goal; ctx.cache.advisorText = text.value.trim();
      startBtn.disabled = true;
      const r = radar();
      clear(stage).appendChild(r);
      r.scrollIntoView({ block: 'nearest', behavior: reducedMotion() ? 'auto' : 'smooth' });
      const t0 = Date.now();
      const job = await runAnalysis(ctx, { goal, text: text.value.trim(), allowRisky, force: true }, { overlay: false, quietError: () => el.isConnected, onUpdate: (j) => r.update(j) });
      const minShow = reducedMotion() ? 0 : 1400 - (Date.now() - t0);
      if (minShow > 0 && el.isConnected) await new Promise(res => setTimeout(res, minShow));   // left the page meanwhile: no waiting, the toast comes at once
      running = false;
      startBtn.disabled = false;
      const okJob = job && job.status === 'done' && job.result;
      if (!el.isConnected) {
        if (okJob) toast({ type: 'ok', title: 'Analyse fertig', text: 'Claude Code hat einen Plan für dich.', action: { label: 'Ansehen', onClick: () => ctx.navigate('advisor') } });
        return;
      }
      if (okJob) {
        showResult(job.result, true);
        requestAnimationFrame(() => stage.scrollIntoView({ block: 'start', behavior: reducedMotion() ? 'auto' : 'smooth' }));
        toast({ type: 'ok', title: 'Analyse fertig', text: 'Du siehst unten jeden Schritt mit seiner Begründung.' });
      } else {
        idle();
        if (job && job.status === 'error') {
          const fix = button({ label: 'Einstellungen öffnen', icon: 'cog', size: 'sm', variant: 'ghost', onClick: () => ctx.navigate('settings', { focus: 'claude-code' }) });
          stage.prepend(h('div', { class: 'note note-warn ai-error', 'data-testid': 'advisor-error' }, icon('alert', 15),
            h('div', {}, h('strong', { text: 'Die Analyse mit Claude Code hat nicht geklappt' }), h('p', { text: job.error || '' }), h('div', { class: 'prov-note-act' }, fix))));
          // a setup problem (logged out meanwhile) shows on the card too
          loadAiStatus(ctx, { force: true }).catch(() => {});
        }
      }
    }

    // ---------- result
    function showResult(r, animate) {
      clear(stage);
      const before = scoreRing({ size: 132, stroke: 11, value: null, label: 'Jetzt' });
      const after = scoreRing({ size: 132, stroke: 11, value: null, label: 'Mit Plan', cls: 'ring-after' });
      requestAnimationFrame(() => { before.set(r.score); setTimeout(() => after.set(r.scoreAfter), animate && !reducedMotion() ? 450 : 0); });
      const gain = Math.max(0, (r.scoreAfter || 0) - (r.score || 0));
      const sm = analysisSummary(ctx, r);
      const head = h('section', { class: 'card ai-score pad-24', 'data-testid': 'advisor-result' },
        h('div', { class: 'ai-rings' }, before, h('div', { class: 'ai-arrow' }, icon('arrowRight', 22), h('span', { class: 'ai-gain', text: '+' + gain })), after),
        h('div', { class: 'ai-summary' },
          h('div', { class: 'eyebrow', text: 'Claude Code' + (r.model ? ' · ' + modelName(r.model) : '') + ' · Ziel: ' + ((GOALS.find(g => g.id === (r.goal || goal)) || {}).label || '') }),
          h('h2', { class: 'hero-title', text: 'VELOX hat deinen PC analysiert – das passt zu deinem System' }),
          h('p', { class: 'hero-text', text: r.summary || '' }),
          r.simulated ? h('p', { class: 'fine', text: 'Testmodus: die Analyse ist nur simuliert.' }) : h('p', { class: 'fine', text: 'Lief über dein Claude-Abo mit Claude Code – keine Extrakosten, zählt zu deinem normalen Nutzungslimit.' })));

      // findings
      const order = { bad: 0, warn: 1, info: 2, good: 3 };
      const findings = (r.findings || []).slice().sort((a, b) => (order[a.severity] ?? 9) - (order[b.severity] ?? 9));
      const fGrid = h('div', { class: 'finding-grid' });
      for (const f of findings) {
        fGrid.appendChild(h('article', { class: 'card finding sev-' + f.severity },
          h('div', { class: 'finding-top' }, severityBadge(f.severity)),
          h('h3', { class: 'finding-title', text: f.title }),
          h('p', { class: 'finding-detail', text: f.detail })));
      }

      // the plan: what Claude Code decided, in its order, with the reason of every step - the confirmation is the ONE preview
      const tw = (r.tweaks || []).filter(t => ctx.byId.get(t.id));
      const steps = ((r.bios || {}).steps || []);
      const planRows = [];
      const orderKeys = (r.order || []).map(o => o.step);
      const whyOf = new Map((r.order || []).map(o => [o.step, o.why]));
      const add = (key, title, items) => { if (!items.length) return; planRows.push(h('div', { class: 'an-group', 'data-testid': 'an-group-' + key },
        h('div', { class: 'an-group-head' }, h('strong', { text: (planRows.length + 1) + '. ' + title }), whyOf.get(key) ? h('span', { class: 'fine', text: whyOf.get(key) }) : null),
        h('ul', { class: 'an-group-list' }, items.map(t => h('li', {}, h('span', { class: 'an-li-name', text: t[0] }), h('span', { class: 'an-li-why', text: t[1] })))))); };
      const groups = {
        tweaks: () => add('tweaks', 'Windows-Anpassungen', tw.slice().sort((a, b) => (a.priority || 2) - (b.priority || 2)).slice(0, 12).map(t => [ctx.byId.get(t.id).name + (ctx.isApplied(t.id) ? ' (schon aktiv)' : ''), t.reason])),
        games: () => add('games', 'Spiel-Profile', (r.games || []).map(g => [g.name, g.reason])),
        'bios-settings': () => add('bios-settings', 'BIOS – VELOX setzt es selbst', steps.filter(s => s.way === 'wmi').map(s => [s.title, s.reason])),
        'bios-menu': () => add('bios-menu', 'BIOS – mit deiner Liste, den letzten Druck machst du', steps.filter(s => s.way === 'menu').map(s => [s.title, s.reason])),
        'bios-update': () => add('bios-update', 'BIOS-Update', (r.bios || {}).update ? [['Version ' + (r.bios.update.latest || '') + ' – ' + r.bios.update.wayLabel, r.bios.update.reason]] : [])
      };
      for (const k of orderKeys) if (groups[k]) groups[k]();
      const apply = button({ label: sm.total ? 'Ein Klick: Plan ansehen und anwenden (' + sm.total + ')' : 'Alles schon passend', icon: 'bolt', variant: 'primary', cls: 'btn-brand', disabled: !sm.total, attrs: { 'data-testid': 'plan-apply' }, onClick: async () => {
        apply.disabled = true;
        try { await openAnalysisPlan(ctx, r, { onDone: () => { ctx.emit('pending'); ctx.emit('advisor'); if (stage.isConnected) showResult(r, false); } }); }
        finally { if (apply.isConnected) apply.disabled = !sm.total; }
      } });
      const again = button({ label: 'Neu analysieren', icon: 'refresh', variant: 'ghost', attrs: { 'data-testid': 'advisor-rerun' }, onClick: () => start() });
      const planCard = h('section', { class: 'card pad-24', 'data-testid': 'advisor-plan' },
        h('div', { class: 'card-head' }, h('div', {}, h('h2', { class: 'section-title', text: 'Dein Plan von Claude Code' }),
          h('p', { class: 'section-desc', text: planRows.length ? 'In dieser Reihenfolge, mit der Begründung zu jedem Schritt. In der Vorschau kannst du einzelne Schritte abwählen – alles wird vorher gesichert.' : 'Keine Vorschläge – dein PC ist für dieses Ziel schon gut eingestellt.' })),
          h('div', { class: 'card-actions' }, again, apply)),
        planRows.length ? h('div', { class: 'an-groups' }, planRows) : emptyState({ icon: 'checkCircle', title: 'Nichts zu tun', text: 'Claude Code sieht bei deinem System gerade nichts, was sich lohnt.' }),
        h('p', { class: 'fine an-honest', text: honestLine(r) }),
        (r.dropped || []).length ? h('p', { class: 'fine', 'data-testid': 'an-dropped-note', text: plural(r.dropped.length, 'Vorschlag', 'Vorschläge') + ' von Claude Code hat VELOX nicht übernommen (passt nicht zu deinem PC oder verstößt gegen eine Sicherheitsregel).' }) : null);

      append(stage, head,
        findings.length ? h('div', { class: 'section-head' }, h('div', {}, h('h2', { class: 'section-title', text: 'Befunde' }), h('p', { class: 'section-desc', text: plural(findings.length, 'Punkt', 'Punkte') + ', sortiert nach Wichtigkeit.' }))) : null,
        findings.length ? fGrid : null,
        planCard);
      if (animate) { stagger(stage, ':scope > *'); stagger(fGrid); }
    }

    ctx.on('analysis', () => { if (stage.isConnected && !running && !stage.querySelector('[data-testid="advisor-result"]') && ctx.cache.analysis && ctx.cache.analysis.result) idle(); });
    if (opts && opts.autostart) requestAnimationFrame(() => { if (ccReady(ctx)) start(); });
    else if (opts && opts.focus === 'wish') requestAnimationFrame(() => text.focus());
  }
};
