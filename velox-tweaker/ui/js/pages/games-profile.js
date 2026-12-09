// Spiele › Profil (Teil der Seite "games", register: ui.components): everything about ONE game in a drawer.
// Levels: Auto (VELOX picks what fits this game's family and this PC) | Angepasst (every effect on its own, Erweitert) | KI (games-ki.js).
// Every effect says why it exists, what it does and what it costs; it carries a risk chip, "messbar" or not, and its sources.
// Vorher messen -> Anwenden -> Nachher messen is the honest way to find out what it did on this PC.
// Reads: job game-profile (no change). Writes: job game-profile-apply (journalled, undone through Rückgängig).
import { icon } from '../icons.js';
import { h, clear, button, badge, toggle, segmented, drawer, toast, plural } from '../ui.js';
import { displayName, variantMeta, applyProfileTo, applyLine, fmtBytes, tuneGame, revertLegacySwitches } from '../gamekit.js';
import { riskChip, sourceLinks, kiPanel, loadGamesState } from './games-ki.js';

const STATE_WORD = { on: 'Aktiv', 'will-apply': 'Wird angewendet', 'will-revert': 'Wird zurückgenommen', waiting: 'Wartet aufs Spiel', off: 'Aus', na: 'Passt nicht', advice: 'Hinweis' };
const fps = (n) => (Number(n) || 0).toFixed(1).replace('.', ',');

export function openProfile(ctx, g, opts = {}) {
  const advanced = !ctx.isSimple();
  const S = { prof: null, level: opts.level || null, toggles: {}, goal: '', open: new Set(), result: null, loading: true, error: '', seconds: 30 };
  const body = h('div', { class: 'gp', 'data-testid': 'game-profile' });
  const applyBtn = button({ label: 'Anwenden', icon: 'bolt', variant: 'primary', attrs: { 'data-testid': 'game-profile-apply' }, onClick: () => apply('go') });
  const offBtn = button({ label: 'Alles zurücknehmen', icon: 'undo', variant: 'secondary', attrs: { 'data-testid': 'game-profile-off' }, onClick: () => apply('off') });
  const closeBtn = button({ label: 'Schließen', variant: 'ghost', attrs: { 'data-testid': 'game-profile-close' }, onClick: () => entry.close(false) });
  const entry = drawer({ title: displayName(g), subtitle: subtitle(), icon: 'gamepad', body, footer: [closeBtn, offBtn, applyBtn], label: 'Spiele-Profil: ' + displayName(g) });
  const panel = entry.el.querySelector('.drawer');
  panel.classList.add('drawer-games');
  panel.dataset.testid = 'game-profile-drawer';

  function subtitle() {
    const bits = [g.familyName || '', g.variant ? g.variant.label : '', g.running ? 'läuft gerade' : ''].filter(Boolean);
    return bits.join(' · ') || 'Boost-Profil';
  }

  // ------------------------------------------------------------------ data
  async function load(level, goal) {
    S.loading = true; S.error = ''; paint();
    const params = { id: g.id };
    if (level) params.level = level;
    if (goal) params.goal = goal;
    const j = await ctx.runJob('game-profile', params, { overlay: false, quiet: true, quietBusy: true });
    S.loading = false;
    if (!j || j.status !== 'done' || !j.result || !j.result.profile) { S.error = j && j.error ? j.error : 'Das Profil konnte nicht gelesen werden. Versuch es gleich noch einmal.'; paint(); return; }
    setProfile(j.result.profile);
    paint();
  }
  function setProfile(p) {
    S.prof = p; S.level = p.level === 'off' ? 'auto' : p.level; S.goal = p.goal;
    S.toggles = {};
    for (const e of p.effects) if (!e.na && e.kind !== 'advise') S.toggles[e.id] = !!e.selected;
  }
  const sel = (e) => (S.level === 'custom' ? (e.id in S.toggles ? S.toggles[e.id] : !!e.selected) : !!e.selected);
  function stateOf(e) {
    const on = sel(e);
    if (e.na) return 'na';
    if (e.kind === 'advise') return 'advice';
    if (on && e.applied) return 'on';
    if (on && e.waiting) return 'waiting';
    if (on) return 'will-apply';
    if (e.byVelox) return 'will-revert';
    return 'off';
  }
  const changes = () => (S.prof ? S.prof.effects.filter(e => { const s = stateOf(e); return s === 'will-apply' || s === 'will-revert' || s === 'waiting'; }) : []);

  // ------------------------------------------------------------------ actions
  async function apply(mode) {
    if (!S.prof) return;
    const btn = mode === 'off' ? offBtn : applyBtn;
    const payload = { id: g.id, goal: S.goal };
    if (mode === 'off') payload.level = 'off';
    else if (S.level === 'custom') { payload.level = 'custom'; payload.effects = {}; for (const e of S.prof.effects) if (!e.na && e.kind !== 'advise') payload.effects[e.id] = sel(e); }
    else payload.level = 'auto';
    btn.disabled = true; btn.setAttribute('aria-busy', 'true');
    let j;
    try { j = await ctx.runJob('game-profile-apply', payload, { overlay: false, quiet: true }); }
    finally { btn.removeAttribute('aria-busy'); }
    if (!j || j.status !== 'done') { sync(); return; }
    const r = j.result || {};
    S.result = r;
    if (r.profile) { setProfile(r.profile); applyProfileTo(g, r.profile); }
    if (mode === 'off' && ['priority', 'gpu', 'fso'].some(k => g.boost && g.boost[k])) {
      // switches VELOX 3 set outside the profile go back to the Windows default too; the profile is read again afterwards
      await revertLegacySwitches(ctx, g);
      const rj = await ctx.runJob('game-profile', { id: g.id, level: 'auto' }, { overlay: false, quiet: true, quietBusy: true });
      if (rj && rj.status === 'done' && rj.result && rj.result.profile) { setProfile(rj.result.profile); applyProfileTo(g, rj.result.profile); }
    }
    if (opts.onChange) opts.onChange(g, r);
    toast({ type: (r.failed || []).length ? 'warn' : 'ok', title: mode === 'off' ? displayName(g) + ': zurückgenommen' : displayName(g) + ': Profil angewendet', text: applyLine(r) });
    paint();
  }

  async function bench(phase) {
    const j = await ctx.runJob('game-bench', { id: g.id, phase, seconds: S.seconds, delay: advanced ? 5 : 8 },
      { title: phase === 'before' ? 'Vorher-Messung' : 'Nachher-Messung', subtitle: 'Bleib in einer typischen Szene des Spiels – VELOX misst ' + S.seconds + ' Sekunden.', icon: 'gauge', quiet: true, quietError: false });
    if (!j || j.status !== 'done' || !j.result) return;
    const b = S.prof.bench || {};
    if (phase === 'before') S.prof.bench = { before: j.result.run, at: new Date().toISOString() };
    else { b.after = j.result.run; b.compare = j.result.compare; S.prof.bench = b; }
    paint();
  }

  // ------------------------------------------------------------------ drawing
  function paint() {
    const keepScroll = body.parentElement ? body.parentElement.scrollTop : 0;
    clear(body);
    const p = S.prof;
    if (S.loading && !p) {
      body.append(h('div', { class: 'gp-loading', role: 'status' }, h('div', { class: 'skel', style: { width: '40%' } }), h('div', { class: 'skel', style: { width: '90%' } }), h('div', { class: 'skel', style: { width: '75%' } }), h('div', { class: 'skel', style: { width: '85%' } })));
      sync(); return;
    }
    if (S.error && !p) {
      body.append(h('div', { class: 'gp-error', role: 'alert' }, icon('alert', 18), h('p', { text: S.error }), button({ label: 'Nochmal versuchen', variant: 'secondary', size: 'sm', onClick: () => load(S.level) })));
      sync(); return;
    }
    body.classList.toggle('is-loading', S.loading);
    body.append(headBlock(p), levelBlock(p));
    if (S.result) body.append(resultBlock(S.result));
    if (S.level === 'ki') body.append(kiPanel(ctx, g, { goal: S.goal, onChange: () => { refreshGame(); } }));
    else {
      body.append(summaryBlock(p));
      for (const grp of p.groups) {
        const list = p.effects.filter(e => e.group === grp.id && !e.na);
        if (list.length) body.append(groupBlock(grp, list));
      }
      const na = p.effects.filter(e => e.na);
      if (na.length) body.append(naBlock(na));
      if (p.summary && p.summary.measurable > 0) body.append(measureBlock(p));
    }
    if (advanced) body.append(techBlock(p));
    body.append(h('p', { class: 'gp-fine gp-honest', text: p.honesty }));
    if (body.parentElement) body.parentElement.scrollTop = keepScroll;
    sync();
  }
  /** footer buttons follow the state */
  function sync() {
    const p = S.prof;
    const showApply = !!p && S.level !== 'ki';
    applyBtn.hidden = !showApply;
    offBtn.hidden = !p || !(p.summary && p.summary.applied > 0);
    if (showApply) {
      const n = changes().length;
      applyBtn.disabled = n === 0;
      const lbl = applyBtn.querySelector('.btn-label');
      if (lbl) lbl.textContent = n ? 'Anwenden (' + n + ')' : 'Alles angewendet';
    }
    offBtn.disabled = false;
  }
  async function refreshGame() {
    // a KI run changed things on the PC: re-read the profile so the effects show what is applied now
    const j = await ctx.runJob('game-profile', { id: g.id, level: 'ki' }, { overlay: false, quiet: true, quietBusy: true });
    if (j && j.status === 'done' && j.result && j.result.profile) { applyProfileTo(g, j.result.profile); S.prof.summary = j.result.profile.summary; S.prof.effects = j.result.profile.effects; sync(); }
    if (opts.onChange) opts.onChange(g, null);
  }

  function headBlock(p) {
    const chips = h('div', { class: 'gp-chips' });
    if (g.familyName && g.family !== 'generic') chips.appendChild(badge(g.familyName, 'info', 'cpu'));
    if (g.variant) chips.appendChild(h('span', { class: 'badge badge-accent', title: 'Variante: ' + variantMeta(g) }, h('span', { text: g.variant.label })));
    if (g.variant && variantMeta(g)) chips.appendChild(h('span', { class: 'gp-meta', text: variantMeta(g) }));
    if (p.game && p.game.running) chips.appendChild(badge('läuft gerade', 'ok'));
    const hw = p.hardware || {};
    return h('div', { class: 'gp-head' }, chips,
      advanced && hw.gpu ? h('p', { class: 'gp-fine', text: [hw.cpu, hw.gpu, hw.ramGB ? hw.ramGB + ' GB RAM' : '', hw.monitorHz ? hw.monitorHz + ' Hz' : ''].filter(Boolean).join(' · ') }) : null);
  }

  function levelBlock(p) {
    const opts2 = [{ value: 'auto', label: 'Auto' }];
    if (advanced || S.level === 'custom') opts2.push({ value: 'custom', label: 'Angepasst' });
    opts2.push({ value: 'ki', label: 'KI', icon: 'brain' });
    const seg = segmented({ options: opts2, value: S.level, label: 'Stufe', cls: 'gp-levels', onChange: (v) => { if (v === 'ki') { S.level = 'ki'; paint(); } else load(v); } });
    seg.dataset.testid = 'game-levels';
    const lv = (p.levels || []).find(l => l.id === S.level);
    const goal = advanced && S.level !== 'ki' && (p.goals || []).length ? h('div', { class: 'gp-goal' }, h('span', { class: 'gp-label', text: 'Ziel' }),
      segmented({ options: p.goals.map(x => ({ value: x.id, label: x.label, title: x.desc })), value: S.goal, label: 'Ziel', cls: 'gp-goals', onChange: (v) => { S.goal = v; load(S.level, v); } })) : null;
    return h('div', { class: 'gp-level-block' }, seg, lv ? h('p', { class: 'gp-lede', 'data-testid': 'game-level-desc', text: lv.desc }) : null, goal);
  }

  function summaryBlock(p) {
    const n = changes().length;
    const s = p.summary || {};
    const bits = [];
    bits.push(plural(p.effects.filter(e => !e.na && e.kind !== 'advise' && sel(e)).length, 'Wirkung', 'Wirkungen') + ' vorgesehen');
    if (s.applied) bits.push(s.applied + ' schon aktiv');
    if (n) bits.push(plural(n, 'Änderung', 'Änderungen') + ' beim Anwenden');
    if (s.needsGameClosed && !(p.game && p.game.running)) bits.push('Spiel-Einstellungen brauchen das Spiel geschlossen');
    if (s.needsGameClosed && p.game && p.game.running) bits.push('das Spiel läuft – Grafik-Einstellungen warten, bis du es schließt');
    return h('p', { class: 'gp-summary', 'data-testid': 'game-profile-summary', text: bits.join(' · ') });
  }

  function groupBlock(grp, list) {
    return h('section', { class: 'gp-group', 'data-group': grp.id },
      h('h3', { class: 'gp-group-h', text: grp.label }),
      h('ul', { class: 'gp-effects' }, list.map(effectRow)));
  }

  function effectRow(e) {
    const st = stateOf(e);
    const open = S.open.has(e.id) || (advanced && e.kind === 'advise');
    const custom = S.level === 'custom' && e.kind !== 'advise';
    const li = h('li', { class: 'gp-eff', 'data-effect': e.id, 'data-state': st, 'data-open': String(open) });
    let ctl;
    if (custom) {
      ctl = toggle({ checked: sel(e), label: e.label, onChange: (v) => { S.toggles[e.id] = !!v; li.dataset.state = stateOf(e); stateChip.textContent = STATE_WORD[stateOf(e)]; stateChip.dataset.state = stateOf(e); sync(); const sm = body.querySelector('[data-testid="game-profile-summary"]'); if (sm) sm.replaceWith(summaryBlock(S.prof)); return true; } });
      ctl.dataset.testid = 'game-effect-switch';
    } else ctl = h('span', { class: 'gp-eff-dot', 'aria-hidden': 'true' });
    const stateChip = h('span', { class: 'gp-state', 'data-state': st, text: STATE_WORD[st] });
    const more = h('button', { class: 'gp-more-btn', type: 'button', 'aria-expanded': String(open), 'aria-label': 'Details zu ' + e.label, onClick: () => {
      const now = li.dataset.open !== 'true';
      li.dataset.open = String(now); more.setAttribute('aria-expanded', String(now));
      if (now) S.open.add(e.id); else S.open.delete(e.id);
    } }, icon('chevronDown', 16));
    li.append(
      h('div', { class: 'gp-eff-main' }, ctl,
        h('div', { class: 'gp-eff-text' }, h('span', { class: 'gp-eff-label', text: e.label }), h('span', { class: 'gp-eff-why', text: e.kind === 'advise' ? '' : firstSentence(e.why) })),
        h('div', { class: 'gp-eff-meta' }, riskChip(e.risk), e.measurable ? h('span', { class: 'gp-tag gp-tag-meas', text: 'messbar', title: 'Das siehst du in einer Vorher/Nachher-Messung.' }) : (e.kind === 'advise' ? null : h('span', { class: 'gp-tag', text: 'nicht messbar', title: 'Wirkt, lässt sich aber mit FPS-Messung nicht belegen.' })),
          e.reversible ? null : h('span', { class: 'gp-tag gp-tag-warn', text: 'nicht rückgängig', title: 'Einmalige Aktion – VELOX kann sie nicht zurücknehmen.' }), stateChip),
        more),
      h('div', { class: 'gp-eff-detail' }, h('div', { class: 'gp-eff-detail-in' }, details(e))));
    return li;
  }
  const firstSentence = (t) => { const s = String(t || ''); const m = s.match(/^.*?[.!?](\s|$)/); return m ? m[0].trim() : s; };

  function details(e) {
    const dl = h('dl', { class: 'gp-dl' });
    const row = (k, v) => { if (!v) return; dl.append(h('dt', { text: k }), h('dd', { text: v })); };
    row('Warum', e.why); row('Wirkung', e.effect); row('Preis', e.tradeoff);
    if (e.na) row('Passt nicht', e.na);
    if (e.waiting) row('Wartet', e.waiting);
    const out = [dl];
    if (e.preview && (e.preview.changes || []).length) {
      out.push(h('div', { class: 'gp-preview' }, h('span', { class: 'gp-label', text: 'Änderungen an der Einstellungsdatei' + (e.preview.goalLabel ? ' (Ziel: ' + e.preview.goalLabel + ')' : '') }),
        h('ul', { class: 'gp-changes' }, e.preview.changes.map(c => h('li', {}, h('span', { class: 'gp-ch-label', text: c.label }), h('span', { class: 'gk-fromto' }, h('span', { class: 'gk-from', text: c.fromLabel || '–' }), icon('arrowRight', 13), h('span', { class: 'gk-to', text: c.toLabel || '–' })), c.lowersQuality ? h('span', { class: 'gp-tag', text: 'weniger Grafik' }) : null)))));
    }
    if (e.kind === 'cache' && (e.items || []).length) {
      out.push(h('div', { class: 'gp-preview' }, h('span', { class: 'gp-label', text: 'Gefundene Zwischenspeicher' }),
        h('ul', { class: 'gp-changes' }, e.items.map(i => h('li', {}, h('span', { class: 'gp-ch-label', text: i.label }), h('span', { class: 'gp-meta', text: i.found ? fmtBytes(i.bytes) + ' · ' + plural(i.files || 0, 'Datei', 'Dateien') : 'nichts gefunden' }))))));
    }
    if (e.kind === 'advise' && (e.items || []).length) {
      out.push(h('ul', { class: 'gp-advice' }, e.items.map(i => h('li', {}, i.vendor ? h('strong', { text: i.vendor + ': ' }) : null, h('span', { text: i.text }), i.why ? h('em', { text: ' ' + i.why }) : null))));
    }
    if (e.kind === 'launch' && (e.items || []).length) {
      out.push(h('ul', { class: 'gp-advice' }, e.items.map(i => h('li', {}, h('code', { class: 'mono', text: i.text }), i.why ? h('em', { text: ' ' + i.why }) : null))));
    }
    const src = sourceLinks(e.sources);
    if (src) out.push(src);
    return out;
  }

  function naBlock(list) {
    return h('details', { class: 'gk-fold gp-na' }, h('summary', {}, h('span', { text: plural(list.length, 'Wirkung', 'Wirkungen') + ' passen nicht zu diesem PC' }), icon('chevronDown', 14)),
      h('ul', { class: 'gp-na-list' }, list.map(e => h('li', {}, h('strong', { text: e.label }), h('span', { text: e.na })))));
  }

  function resultBlock(r) {
    const waiting = r.waiting || [], failed = r.failed || [], notes = r.notes || [];
    if (!waiting.length && !failed.length && !notes.length) return h('div', { class: 'gp-result gp-result-ok', 'data-testid': 'game-profile-result' }, icon('checkCircle', 16), h('span', { text: applyLine(r) }));
    return h('div', { class: 'gp-result' + (failed.length ? ' gp-result-warn' : ''), 'data-testid': 'game-profile-result' }, icon(failed.length ? 'alert' : 'info', 16),
      h('div', {}, h('strong', { text: applyLine(r) }),
        waiting.length ? h('ul', { class: 'gk-list' }, waiting.map(x => h('li', { text: labelOf(x.id) + ': ' + x.why }))) : null,
        failed.length ? h('ul', { class: 'gk-list' }, failed.map(x => h('li', { text: labelOf(x.id || x) + (x.error ? ': ' + x.error : '') }))) : null,
        notes.length ? h('ul', { class: 'gk-list' }, notes.map(x => h('li', { text: String(x) }))) : null));
  }
  const labelOf = (id) => { const e = S.prof && S.prof.effects.find(x => x.id === id); return e ? e.label : String(id); };

  // ------------------------------------------------------------------ Vorher messen -> Anwenden -> Nachher messen
  function measureBlock(p) {
    const b = p.bench || {};
    const pm = ctx.cache.gamesState && ctx.cache.gamesState.presentMon;
    const pmOk = !pm || pm.ready;
    const stat = (r) => r ? h('span', { class: 'gp-m-val' }, h('strong', { text: fps(r.avgFps) + ' FPS' }), h('span', { text: ' Ø · 1 % Low ' + fps(r.low1) + (r.stutters ? ' · ' + plural(r.stutters, 'Ruckler', 'Ruckler') : '') })) : null;
    const applied = p.summary && p.summary.applied > 0;
    const mkBtn = (phase, label) => button({ label, icon: 'gauge', variant: 'secondary', size: 'sm', disabled: !pmOk || (phase === 'after' && !b.before), attrs: { 'data-testid': 'game-bench-' + phase, title: !pmOk ? 'PresentMon fehlt – installiere es unter Messen.' : (phase === 'after' && !b.before ? 'Erst vorher messen.' : '') }, onClick: () => bench(phase) });
    const steps = h('ol', { class: 'gp-msteps' },
      h('li', { 'data-done': String(!!b.before) }, h('span', { class: 'gp-m-n', text: '1' }), h('div', { class: 'gp-m-text' }, h('strong', { text: 'Vorher messen' }), stat(b.before) || h('span', { class: 'gp-m-hint', text: 'Starte das Spiel und bleib in einer typischen Szene.' })), mkBtn('before', b.before ? 'Neu messen' : 'Messen')),
      h('li', { 'data-done': String(applied) }, h('span', { class: 'gp-m-n', text: '2' }), h('div', { class: 'gp-m-text' }, h('strong', { text: 'Anwenden' }), h('span', { class: 'gp-m-hint', text: applied ? plural(p.summary.applied, 'Wirkung', 'Wirkungen') + ' aktiv' : 'Mit „Anwenden“ unten.' }))),
      h('li', { 'data-done': String(!!b.after) }, h('span', { class: 'gp-m-n', text: '3' }), h('div', { class: 'gp-m-text' }, h('strong', { text: 'Nachher messen' }), stat(b.after) || h('span', { class: 'gp-m-hint', text: 'Gleiche Szene noch einmal – dann vergleicht VELOX.' })), mkBtn('after', b.after ? 'Neu messen' : 'Messen')));
    return h('section', { class: 'gp-measure', 'data-testid': 'game-measure' },
      h('h3', { class: 'gp-group-h', text: 'Wirkt es bei dir? Vorher – nachher messen' }),
      steps,
      b.compare ? h('p', { class: 'gp-compare', 'data-testid': 'game-compare', 'data-verdict': b.compare.verdict || '', text: b.compare.text }) : null,
      !pmOk ? h('p', { class: 'gp-fine', text: 'Zum Messen braucht VELOX PresentMon (offizielles Microsoft-Werkzeug). Du findest es unter „Messen“.' }) : null,
      advanced ? h('div', { class: 'gp-seconds' }, h('span', { class: 'gp-label', text: 'Messdauer' }),
        segmented({ options: [15, 30, 60].map(n => ({ value: String(n), label: n + ' s' })), value: String(S.seconds), label: 'Messdauer', onChange: (v) => { S.seconds = Number(v); } })) : null);
  }

  function techBlock(p) {
    const gm = p.game || {};
    const rows = [['Engine-Familie', g.familyName || gm.familyName], ['Behandelt wie', gm.familyGame || g.familyGame], ['Tuner-Schema', gm.tunerKey || g.tunerKey], ['Erkannt durch', (g.detectedBy || []).join(', ')],
      ['Einstellungsdatei', g.config && g.config.found ? g.config.path : ''], ['Version', g.version && (g.version.game || g.version.engine) ? [g.version.game && 'Spiel ' + g.version.game, g.version.engine && 'Engine ' + g.version.engine].filter(Boolean).join(' · ') : ''], ['Pfad', g.path]].filter(r => r[1]);
    const hist = p.history || [];
    return h('section', { class: 'gp-tech', 'data-testid': 'game-profile-tech' },
      h('h3', { class: 'gp-group-h', text: 'Erweitert' }),
      h('dl', { class: 'gp-dl gp-dl-tech' }, rows.flatMap(([k, v]) => [h('dt', { text: k }), h('dd', { class: 'mono', text: String(v) })])),
      hist.length ? h('details', { class: 'gk-fold' }, h('summary', {}, h('span', { text: 'Verlauf (' + hist.length + ')' }), icon('chevronDown', 14)), h('ul', { class: 'gp-history' }, hist.slice(0, 12).map(x => h('li', {}, h('span', { class: 'gp-meta', text: String(x.t || '').replace('T', ' ').slice(0, 16) }), h('span', { text: x.text }))))) : null,
      h('div', { class: 'gp-links' },
        button({ label: 'KI-Spiel-Tuner für dieses Spiel', icon: 'sliders', variant: 'secondary', size: 'sm', attrs: { 'data-testid': 'game-tune', title: 'Der KI-Spiel-Tuner liest die Grafik-Einstellungen dieses Spiels, ändert sie mit Sicherung und misst das Ergebnis' }, onClick: () => { entry.close(false); tuneGame(ctx, g); } }),
        button({ label: 'Spielmodus-Regel', icon: 'bolt', variant: 'secondary', size: 'sm', attrs: { 'data-testid': 'game-open-mode' }, onClick: () => { entry.close(false); ctx.openAdvanced('gamemode'); } }),
        button({ label: 'Messen (FPS, Live-Monitor)', icon: 'gauge', variant: 'secondary', size: 'sm', attrs: { 'data-testid': 'game-open-lab' }, onClick: () => { entry.close(false); ctx.openAdvanced('lab'); } })));
  }

  // ------------------------------------------------------------------ go
  paint();
  loadGamesState(ctx).then(() => { if (S.prof && entry.el.isConnected) paint(); });
  load(S.level && S.level !== 'ki' ? S.level : undefined).then(() => { if (opts.level === 'ki' && S.prof) { S.level = 'ki'; paint(); } });
  return entry;
}

