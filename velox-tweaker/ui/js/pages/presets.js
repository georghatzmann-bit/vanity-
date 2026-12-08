// Presets: the construction kit of data/presets.json (schema 2, docs/ARCHITECTURE.md section 4).
// Pick ONE base (Sicherer Boost, Gaming Max, Esport, Laptop & Akku - each a strict superset of the
// one it extends) and tick add-on modules (Datenschutz, Streamer-Modus, FiveM / GTA V, Feinschliff,
// Aufräumen). The summary shows live what really changes on THIS PC ("N Änderungen bei dir"), what
// stays and what falls away; "Änderungen ansehen" opens the full diff before anything is applied.
// composePreset() resolves exactly like core/Presets.ps1 Resolve-VxPreset.
import { icon } from '../icons.js';
import { h, clear, button, drawer, badge, riskBadge, needsBadge, checkbox, emptyState, stagger, plural, toast, RISK, append, viewTransition } from '../ui.js';

const ORDER = { safe: 0, moderate: 1, risky: 2 };

/** Bases, add-ons and the kit (features, goals, legacy) from the bootstrap. */
export function presetKit(ctx) {
  const all = ctx.presets || [];
  const kit = ctx.presetKit || {};
  return {
    bases: all.filter(p => (p.type || 'base') === 'base'),
    addons: all.filter(p => p.type === 'addon'),
    features: kit.features || {},
    goals: kit.goals || {},
    legacy: kit.legacy || {}
  };
}

const byId = (ctx, id) => (ctx.presets || []).find(p => p.id === id) || null;

/** "competitive+privacy" | legacy id ("ultimate") | KI goal (goal=true) -> { key, base, addons } or null. */
export function parsePresetKey(ctx, key, goal = false) {
  const k = presetKit(ctx);
  let s = String(key || '').trim().replace(/^preset:/, '');
  if (goal) s = k.goals[s] || (s === 'balanced' ? 'safe' : s);
  let tok = s.split('+').filter(Boolean);
  if (!tok.length) return null;
  let first = byId(ctx, tok[0]);
  if (!first || (first.type || 'base') !== 'base') {
    const m = k.legacy[s];
    if (!m) return null;
    tok = String(m).split('+').filter(Boolean);
    first = byId(ctx, tok[0]);
    if (!first || (first.type || 'base') !== 'base') return null;
  }
  const want = new Set(tok.slice(1));
  const addons = k.addons.filter(a => want.has(a.id)).map(a => a.id);
  return { key: [first.id].concat(addons).join('+'), base: first.id, addons };
}

/** Ryzen X3D with two chiplets (7900X3D, 7950X3D, 9900X3D, 9950X3D) - same rule as core/Advisor.ps1. */
export function isDualX3d(ctx) {
  const cpu = ctx.state.profile && ctx.state.profile.cpu;
  return !!cpu && /\b(7900|7950|9900|9950)X3D\b/i.test(cpu.name || '');
}
/** Tweaks that fight AMD's chiplet scheduling: power plans, core parking, text naming X3D. */
export function isX3dHostile(t) {
  for (const a of t.actions || []) {
    if (a.type === 'powerplan') return true;
    if (a.type === 'powersetting' && ['0cc5b647-c1df-4637-891a-dec35c318583', 'ea062031-0e34-4ff1-9b6d-eb1059334028'].includes(String(a.setting || '').toLowerCase())) return true;
  }
  return /X3D/.test((t.warning || '') + ' ' + (t.info || ''));
}

/** Resolves a preset key: { key, name, base, addons, ids, removes:[{id,why,by}], x3dSkipped } (null when unknown). */
export function composePreset(ctx, key, { goal = false } = {}) {
  const k = parsePresetKey(ctx, key, goal);
  if (!k) return null;
  const list = []; const have = new Set();
  for (const id of [k.base].concat(k.addons).flatMap(x => (byId(ctx, x) || {}).ids || [])) if (!have.has(id)) { have.add(id); list.push(id); }
  const removes = []; const rm = new Set();
  for (const a of k.addons) for (const r of (byId(ctx, a) || {}).removes || []) if (!rm.has(r.id)) { rm.add(r.id); removes.push({ id: r.id, why: r.why, by: a }); }
  const dual = isDualX3d(ctx);
  const ids = []; const x3dSkipped = [];
  for (const id of list) {
    if (rm.has(id)) continue;
    const t = ctx.byId.get(id);
    if (!t) continue;
    if (dual && isX3dHostile(t)) { x3dSkipped.push(id); continue; }
    ids.push(id);
  }
  const name = [k.base].concat(k.addons).map(x => (byId(ctx, x) || { name: x }).name).join(' + ');
  return Object.assign(k, { name, ids, removes, x3dSkipped });
}

/** What a composition changes on this PC. */
export function presetPlan(ctx, comp) {
  if (!comp) return { all: [], will: [], revert: [], actions: [], done: [], na: [], x3d: [], missing: 0 };
  // accept a schema-1 preset object too ({ ids }) for older callers
  if (!comp.removes) comp = { ids: comp.ids || [], removes: [], x3dSkipped: [] };
  const ts = comp.ids.map(id => ctx.byId.get(id)).filter(Boolean);
  const toggles = ts.filter(t => t.kind !== 'action');
  const will = toggles.filter(t => ctx.applicable(t) && (t.kind === 'remove' ? ctx.status(t.id) !== 'applied' : !ctx.isApplied(t.id)));
  const done = toggles.filter(t => ctx.applicable(t) && ctx.isApplied(t.id));
  const na = ts.filter(t => !ctx.applicable(t));
  const actions = ts.filter(t => t.kind === 'action' && ctx.applicable(t));
  // the Streamer-Modus resets what it takes away when it is active already
  const revert = comp.removes.map(r => Object.assign({ t: ctx.byId.get(r.id) }, r)).filter(r => r.t && ctx.applicable(r.t) && ctx.isApplied(r.id));
  const x3d = comp.x3dSkipped.map(id => ctx.byId.get(id)).filter(Boolean);
  return { all: ts, will, revert, actions, done, na, x3d, missing: comp.ids.length - ts.length };
}

/** Number of changes on this PC (switched on + reset + one-shot actions). */
export const changeCount = (plan) => plan.will.length + plan.revert.length + plan.actions.length;

/** Features this composition keeps / loses (data "features"; a breaker inside = lost). */
export function presetFeatures(ctx, comp) {
  const k = presetKit(ctx);
  const ids = new Set(comp.ids);
  const declared = new Set();
  for (const x of [comp.base].concat(comp.addons)) for (const f of (byId(ctx, x) || {}).keeps || []) declared.add(f);
  const lost = []; const kept = [];
  for (const [fid, f] of Object.entries(k.features)) {
    const hit = (f.breakers || []).some(id => ids.has(id));
    if (hit && f.lose) lost.push({ id: fid, text: f.lose });
    else if (!hit && declared.has(fid) && f.keep) kept.push({ id: fid, text: f.keep });
  }
  return { kept, lost };
}

export function recommendedFor(ctx, p) {
  const ff = ctx.state.profile && ctx.state.profile.formFactor;
  return !!ff && Array.isArray(p.recommendedFor) && p.recommendedFor.includes(ff);
}

/** The tip for this PC: the preset of the last KI goal when it suits the form factor, else by form factor (+ FiveM when found). */
export function tipKey(ctx) {
  const ff = ctx.state.profile && ctx.state.profile.formFactor;
  const goal = (ctx.cache.advisor && ctx.cache.advisor.goal) || ctx.cache.goal;
  if (goal) {
    const c = parsePresetKey(ctx, goal, true);
    const b = c && byId(ctx, c.base);
    if (b && (!ff || !b.recommendedFor || !b.recommendedFor.length || b.recommendedFor.includes(ff))) return c.key;
  }
  const { bases } = presetKit(ctx);
  const base = bases.find(p => recommendedFor(ctx, p)) || bases[0];
  if (!base) return '';
  const games = (ctx.cache.games && ctx.cache.games.games) || ctx.cache.games || [];
  const fivem = Array.isArray(games) && games.some(g => g.source === 'fivem' || /fivem/i.test(g.name || ''));
  return base.id + (fivem && byId(ctx, 'fivem') && ff !== 'laptop' ? '+fivem' : '');
}
/** Schema-1 compatible: the base preset object of the tip. */
export function tipPreset(ctx) { const k = parsePresetKey(ctx, tipKey(ctx)); return k ? byId(ctx, k.base) : null; }

/** Choices for "danach anwenden" (Detweak): every base, the composition built here, a given key. */
export function presetChoices(ctx, extraKey) {
  const out = presetKit(ctx).bases.map(p => ({ key: p.id, name: p.name }));
  for (const k of [ctx.cache.presetBuild && ctx.cache.presetBuild.key, extraKey]) {
    const c = k && composePreset(ctx, k);
    if (c && !out.some(o => o.key === c.key)) out.push({ key: c.key, name: c.name });
  }
  return out;
}

/**
 * Applies a composition: toggles in one apply job (label "Preset: …" -> restore point policy
 * "preset"), what the Streamer-Modus takes away in one revert job, cleanup actions via run-action.
 * Also accepts (ctx, presetObject, ids) of the schema-1 API.
 */
export async function applyPreset(ctx, comp, ids, opts) {
  const name = comp.name;
  // ---- Einrichtungs-Assistent: its apply job is labelled "Einrichtung: …" (opts.label) - the Verlauf tells it apart
  const label = (opts && opts.label) || ('Preset: ' + name);
  const what = (opts && opts.label) ? 'Einrichtung „' + name + '“' : 'Preset „' + name + '“';
  const plan = presetPlan(ctx, comp);
  const toggles = ids ? ids.filter(id => (ctx.byId.get(id) || {}).kind !== 'action') : plan.will.map(t => t.id);
  const actions = ids ? ids.filter(id => (ctx.byId.get(id) || {}).kind === 'action') : plan.actions.map(t => t.id);
  const reverts = ids ? [] : plan.revert.map(r => r.id);
  let ok = true;
  if (toggles.length) {
    const job = await ctx.runJob('apply', { ids: toggles, label, purpose: 'preset' }, { title: what + ' wird angewendet' });
    ok = !!job && job.status === 'done';
  }
  if (ok && reverts.length) {
    const job = await ctx.runJob('revert', { ids: reverts, label: label + ' – Streamer-Modus' }, { title: 'Streamer-Modus: ' + plural(reverts.length, 'Tweak wird', 'Tweaks werden') + ' zurückgesetzt', quiet: !!toggles.length });
    ok = !!job && job.status === 'done';
  }
  if (ok && actions.length) {
    const job = await ctx.runJob('run-action', { ids: actions }, { title: what + ': Aufräumen', quiet: true });
    ok = !!job && job.status === 'done';
    if (ok) toast({ type: 'ok', title: 'Aufgeräumt', text: plural(actions.length, 'Aktion', 'Aktionen') + ' ausgeführt.' });
  }
  return ok;
}

const fmt = (n) => new Intl.NumberFormat('de-DE').format(n);

export default {
  id: 'presets', title: 'Presets', icon: 'stack', desc: 'Grundpaket wählen, Module dazu – du siehst genau, was sich bei dir ändert', keywords: 'profile pakete gaming esport laptop baukasten module streamer fivem datenschutz',
  mount(el, ctx, opts) {
    opts = opts || {};
    const kit = presetKit(ctx);
    if (!kit.bases.length) {
      el.appendChild(h('div', { class: 'card pad-24' }, emptyState({ icon: 'stack', title: 'Noch keine Presets', text: 'Die Preset-Liste ist leer. Du kannst Tweaks trotzdem einzeln unter „Tweaks“ vormerken.', action: button({ label: 'Zu den Tweaks', variant: 'secondary', size: 'sm', onClick: () => ctx.navigate('tweaks') }) })));
      return;
    }
    const start = parsePresetKey(ctx, opts.key || (ctx.cache.presetBuild && ctx.cache.presetBuild.key) || tipKey(ctx)) || parsePresetKey(ctx, kit.bases[0].id);
    let base = start.base;
    const addons = new Set(start.addons);
    let first = true;

    const baseGrid = h('div', { class: 'pk-bases', role: 'radiogroup', 'aria-label': 'Grundpaket', 'data-testid': 'pk-bases' });
    const addonGrid = h('div', { class: 'pk-addons', 'data-testid': 'pk-addons' });
    const summary = h('aside', { class: 'card pk-summary', 'aria-live': 'polite', 'data-testid': 'pk-summary' });
    const keyOf = () => [base].concat(kit.addons.filter(a => addons.has(a.id)).map(a => a.id)).join('+');

    function render() {
      const key = keyOf();
      ctx.cache.presetBuild = { key };
      const comp = composePreset(ctx, key);
      const plan = presetPlan(ctx, comp);
      const tip = parsePresetKey(ctx, tipKey(ctx));
      // ---- bases
      clear(baseGrid);
      for (const p of kit.bases) {
        const c = composePreset(ctx, [p.id].concat(Array.from(addons)).join('+'));
        const n = changeCount(presetPlan(ctx, c));
        const parent = p.extends ? byId(ctx, p.extends) : null;
        const extra = parent ? (p.ids || []).filter(id => !(parent.ids || []).includes(id)).length : 0;
        const on = p.id === base;
        const isTip = tip && tip.base === p.id;
        const card = h('button', { class: ['pk-base', 'ripple-host', on && 'is-on'], type: 'button', role: 'radio', 'aria-checked': String(on), 'data-base': p.id, 'data-preset': p.id },
          h('span', { class: 'pk-base-top' },
            h('span', { class: 'pk-icon' }, icon(p.icon || 'stack', 20)),
            isTip ? h('span', { class: 'badge badge-accent pk-tip' }, icon('star', 11), h('span', { text: 'Tipp für dich' })) : h('span', { class: 'pk-radio', 'aria-hidden': 'true' })),
          h('span', { class: 'pk-name', text: p.name }),
          h('span', { class: 'pk-tagline', text: p.tagline || '' }),
          h('span', { class: 'pk-rel', text: parent ? '= ' + parent.name + ' + ' + fmt(extra) : 'Die Grundlage' }),
          h('span', { class: 'pk-count' }, h('strong', { text: fmt(n) }), h('span', { text: n === 1 ? ' Änderung bei dir' : ' Änderungen bei dir' })));
        card.addEventListener('click', () => { if (base === p.id) return; base = p.id; render(); });
        card.addEventListener('keydown', (e) => {
          if (!['ArrowRight', 'ArrowLeft', 'ArrowDown', 'ArrowUp'].includes(e.key)) return;
          const i = kit.bases.findIndex(b => b.id === base); const d = (e.key === 'ArrowRight' || e.key === 'ArrowDown') ? 1 : -1;
          base = kit.bases[(i + d + kit.bases.length) % kit.bases.length].id; render();
          const nb = baseGrid.querySelector('[data-base="' + base + '"]'); if (nb) nb.focus(); e.preventDefault();
        });
        card.tabIndex = on ? 0 : -1;
        baseGrid.appendChild(card);
      }
      // ---- add-ons
      clear(addonGrid);
      const baseIds = new Set((composePreset(ctx, base) || { ids: [] }).ids);
      for (const a of kit.addons) {
        const on = addons.has(a.id);
        const others = Array.from(addons).filter(x => x !== a.id);
        const without = presetPlan(ctx, composePreset(ctx, [base].concat(others).join('+')));
        const withIt = presetPlan(ctx, composePreset(ctx, [base].concat(others, [a.id]).join('+')));
        const delta = changeCount(withIt) - changeCount(without);
        const adds = (a.ids || []).filter(id => !baseIds.has(id)).length;
        const takes = (a.removes || []).length;
        let effect;
        if (takes && !(a.ids || []).length) effect = 'lässt ' + fmt((a.removes || []).filter(r => comp.ids.includes(r.id) || baseIds.has(r.id) || withIt.revert.some(x => x.id === r.id)).length) + ' weg';
        else effect = (delta >= 0 ? '+' : '−') + fmt(Math.abs(delta)) + ' bei dir';
        // an add-on that the Streamer-Modus cancels out says so
        const cancelled = on && a.id !== 'streaming' && addons.has('streaming') && (a.ids || []).length > 0 && (a.ids || []).every(id => ((byId(ctx, 'streaming') || {}).removes || []).some(r => r.id === id));
        const sw = h('span', { class: 'pk-switch', 'aria-hidden': 'true' }, h('span', { class: 'pk-switch-knob' }));
        const card = h('button', { class: ['pk-addon', 'ripple-host', on && 'is-on'], type: 'button', role: 'switch', 'aria-checked': String(on), 'data-addon': a.id },
          h('span', { class: 'pk-icon' }, icon(a.icon || 'plus', 18)),
          h('span', { class: 'pk-addon-text' },
            h('span', { class: 'pk-name', text: a.name }),
            h('span', { class: 'pk-tagline', text: cancelled ? 'Mit Streamer-Modus ohne Wirkung – OBS hat Vorrang' : (a.tagline || '') })),
          h('span', { class: 'pk-effect', text: effect, title: adds ? plural(adds, 'Tweak', 'Tweaks') + ' kommen zu „' + (byId(ctx, base) || {}).name + '“ dazu' : '' }),
          sw);
        card.addEventListener('click', () => { if (addons.has(a.id)) addons.delete(a.id); else addons.add(a.id); render(); });
        addonGrid.appendChild(card);
      }
      renderSummary(comp, plan);
      if (first) { stagger(baseGrid); stagger(addonGrid); first = false; }
    }

    function renderSummary(comp, plan) {
      clear(summary);
      const n = changeCount(plan);
      const feats = presetFeatures(ctx, comp);
      const maxRisk = plan.all.reduce((m, t) => ORDER[t.risk] > ORDER[m] ? t.risk : m, 'safe');
      const r = RISK[maxRisk];
      const row = (num, text, tone) => h('li', { class: 'pk-row' + (tone ? ' is-' + tone : '') }, h('strong', { text: fmt(num) }), h('span', { text }));
      const view = button({ label: n ? 'Änderungen ansehen (' + fmt(n) + ')' : 'Alles schon aktiv', icon: n ? 'eye' : 'check', variant: 'primary', cls: 'btn-brand pk-go', disabled: !n, attrs: { 'data-testid': 'pk-review' }, onClick: () => openPreview(ctx, comp) });
      const stageBtn = button({ label: 'Nur vormerken', icon: 'plus', variant: 'secondary', size: 'sm', disabled: !(plan.will.length + plan.revert.length), attrs: { 'data-testid': 'pk-stage' }, onClick: async () => {
        const a = await ctx.stageMany(plan.will.map(t => t.id), true, { confirmed: true });
        const b = plan.revert.length ? await ctx.stageMany(plan.revert.map(x => x.id), false, { confirmed: true }) : 0;
        toast({ type: 'ok', title: plural(a + b, 'Änderung', 'Änderungen') + ' vorgemerkt', text: (plan.actions.length ? 'Aufräum-Aktionen laufen nur über „Anwenden“. ' : '') + 'Du findest alles unten in der Leiste.' });
      } });
      append(summary,
        h('div', { class: 'eyebrow', text: 'Dein Preset' }),
        h('h2', { class: 'pk-sum-name', 'data-testid': 'pk-name', text: comp.name }),
        h('div', { class: 'pk-big' }, h('strong', { class: 'pk-big-n', 'data-testid': 'pk-count', text: fmt(n) }), h('span', { text: n === 1 ? 'Änderung bei dir' : 'Änderungen bei dir' })),
        h('ul', { class: 'pk-rows' },
          plan.will.length ? row(plan.will.length, plan.will.length === 1 ? 'wird eingeschaltet' : 'werden eingeschaltet') : null,
          plan.revert.length ? row(plan.revert.length, 'zurückgesetzt (Streamer-Modus)', 'rev') : null,
          plan.actions.length ? row(plan.actions.length, plan.actions.length === 1 ? 'einmalige Aufräum-Aktion' : 'einmalige Aufräum-Aktionen') : null,
          plan.done.length ? row(plan.done.length, 'schon aktiv', 'muted') : null,
          plan.na.length ? row(plan.na.length, 'passen nicht zu deinem PC', 'muted') : null),
        plan.x3d.length ? h('div', { class: 'note note-info pk-x3d', 'data-testid': 'pk-x3d' }, icon('cpu', 15), h('span', { text: 'Deine Ryzen-X3D-CPU mit zwei Chiplets braucht „Ausbalanciert“: ' + plan.x3d.map(t => t.name).join(', ') + ' lässt VELOX weg.' })) : null,
        feats.lost.length ? h('div', { class: 'pk-feat' }, h('div', { class: 'pk-feat-head', text: 'Fällt weg' }), h('div', { class: 'pk-chips', 'data-testid': 'pk-lost' }, feats.lost.map(f => h('span', { class: 'pk-chip is-lost', text: f.text })))) : null,
        feats.kept.length ? h('div', { class: 'pk-feat' }, h('div', { class: 'pk-feat-head', text: 'Bleibt' }), h('div', { class: 'pk-chips', 'data-testid': 'pk-kept' }, feats.kept.map(f => h('span', { class: 'pk-chip', text: f.text })))) : null,
        h('div', { class: 'pk-risk' }, h('span', { class: 'fine', text: 'Höchstes Risiko' }), h('span', { class: 'badge badge-' + r.tone }, icon(r.icon, 12), h('span', { text: r.label }))),
        h('div', { class: 'pk-actions' }, view, stageBtn),
        h('p', { class: 'fine', text: 'Vor dem Anwenden siehst du jede einzelne Änderung. Riskante Tweaks sind nie dabei, alles wird gesichert.' }));
    }

    append(el,
      h('div', { class: 'pk' },
        h('div', { class: 'pk-main' },
          h('section', { class: 'pk-step' },
            h('div', { class: 'pk-step-head' }, h('span', { class: 'pk-step-n', text: '1' }), h('div', {}, h('h2', { class: 'section-title', text: 'Grundpaket' }), h('p', { class: 'section-desc', text: 'Jedes Paket enthält alles aus dem davor – nichts doppelt, nichts versteckt.' }))),
            baseGrid),
          h('section', { class: 'pk-step' },
            h('div', { class: 'pk-step-head' }, h('span', { class: 'pk-step-n', text: '2' }), h('div', {}, h('h2', { class: 'section-title', text: 'Module dazu' }), h('p', { class: 'section-desc', text: 'Kreuz an, was du zusätzlich willst. Der Streamer-Modus nimmt weg, was beim Streamen stört.' }))),
            addonGrid)),
        summary));
    render();
    const rerender = () => { if (el.isConnected) render(); };
    ctx.on('statuses', rerender);
    ctx.on('catalog', rerender);
    ctx.on('state', rerender);
  }
};

/** The full diff before anything happens (drawer). */
export function openPreview(ctx, comp) {
  const plan = presetPlan(ctx, comp);
  let detweakFirst = false;
  const n = changeCount(plan);
  const listItem = (t, state, why) => h('li', { class: 'pv-item pv-' + state, 'data-id': t.id },
    h('div', { class: 'pv-text' }, h('div', { class: 'pv-name', text: t.name }), h('div', { class: 'pv-desc', text: why || (state === 'na' ? (t.naReason || 'Passt nicht zu deinem PC') : t.desc) })),
    h('div', { class: 'pv-badges' }, state === 'will' ? riskBadge(t.risk) : null, state === 'will' || state === 'rev' ? needsBadge(t.needs) : null, state === 'done' ? badge('Schon aktiv', 'ok', 'check') : null,
      state === 'rev' ? badge('Wird zurückgesetzt', 'neutral', 'undo') : null, state === 'na' ? badge('Nicht verfügbar', 'neutral', 'lock') : null, state === 'x3d' ? badge('Bei deiner CPU weggelassen', 'neutral', 'cpu') : null,
      t.kind === 'action' ? badge('Einmalig', 'neutral', 'play') : null));
  const sect = (title, items, state, open, testid) => {
    if (!items.length) return null;
    return h('details', { class: 'pv-sect', open: !!open, 'data-testid': testid }, h('summary', {}, icon('chevronRight', 14), h('span', { text: title }), h('span', { class: 'pv-count', text: String(items.length) })),
      h('ul', { class: 'pv-list' }, items.map(x => x.t ? listItem(x.t, state, x.why) : listItem(x, state))));
  };
  const needsReboot = plan.will.concat(plan.revert.map(r => r.t)).some(t => t.needs === 'reboot');
  const summary = h('div', { class: 'pv-summary' },
    h('div', { class: 'pv-stat' }, h('strong', { text: fmt(plan.will.length + plan.actions.length) }), h('span', { text: 'werden geändert' })),
    h('div', { class: 'pv-stat' }, h('strong', { text: fmt(plan.revert.length) }), h('span', { text: 'zurückgesetzt' })),
    h('div', { class: 'pv-stat' }, h('strong', { text: fmt(plan.done.length) }), h('span', { text: 'schon aktiv' })));
  const label = () => detweakFirst ? 'Weiter zu Detweak' : (n ? 'Anwenden (' + fmt(n) + ')' : 'Alles schon aktiv');
  const applyBtn = button({ label: label(), icon: n ? 'bolt' : 'check', variant: 'primary', disabled: !n, attrs: { 'data-testid': 'preset-apply' } });
  const dtBox = checkbox({
    label: 'Vorher Detweak ausführen', desc: 'Setzt zuerst Tweaks anderer Tools auf Windows-Standard zurück und wendet danach dieses Preset an.',
    onChange: (v) => { detweakFirst = v; applyBtn.querySelector('.btn-label').textContent = label(); applyBtn.disabled = !v && !n; }
  });
  const descs = [comp.base].concat(comp.addons).map(id => (ctx.presets.find(p => p.id === id) || {}));
  const body = h('div', { class: 'pv' },
    h('div', { class: 'pv-parts' }, descs.map(p => h('p', { class: 'pv-desc-main' }, h('strong', { text: p.name + ': ' }), h('span', { text: p.desc || '' })))),
    summary,
    needsReboot ? h('div', { class: 'note note-info' }, icon('restart', 15), h('span', { text: 'Einige Änderungen wirken erst nach einem Neustart.' })) : null,
    n ? null : h('div', { class: 'note note-ok' }, icon('checkCircle', 15), h('span', { text: 'Alles aus diesem Preset ist bei dir schon eingestellt.' })),
    sect('Wird eingeschaltet', plan.will, 'will', true, 'pv-will'),
    sect('Wird zurückgesetzt – passt nicht zum Streamer-Modus', plan.revert, 'rev', true, 'pv-rev'),
    sect('Einmalige Aufräum-Aktionen', plan.actions, 'will', true, 'pv-actions'),
    sect('Schon aktiv', plan.done, 'done', false, 'pv-done'),
    sect('Bei deiner CPU weggelassen (Ryzen X3D)', plan.x3d, 'x3d', false, 'pv-x3d'),
    sect('Passt nicht zu deinem PC', plan.na, 'na', false, 'pv-na'),
    dtBox);
  let d;
  const cancel = button({ label: 'Abbrechen', variant: 'ghost', onClick: () => d.close(false) });
  const base = ctx.presets.find(p => p.id === comp.base) || {};
  viewTransition(() => { d = drawer({ title: comp.name, subtitle: base.tagline, icon: base.icon || 'stack', body, footer: [cancel, applyBtn] }); }, 'vt-shared');
  applyBtn.addEventListener('click', async () => {
    d.close(true);
    if (detweakFirst) { ctx.navigate('detweak', { thenApply: comp.key }); return; }
    await applyPreset(ctx, comp);
  });
}
