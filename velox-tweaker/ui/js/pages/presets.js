// Pakete: the first and simplest tab of Optimieren (VELOX 4 step B). Pick "Automatisch passend" (VELOX chooses for this PC - the
// same package the Start button applies) or ONE base of data/presets.json (schema 2: Sicherer Boost, Gaming Max, Esport, Laptop &
// Akku - each a strict superset of the one it extends) and tick add-on modules (Datenschutz, Streamer-Modus, FiveM / GTA V,
// Feinschliff, Aufräumen). Every card says what it does, how risky it is and whether it needs a restart; the summary shows live what
// really changes on THIS PC. "Prüfen und anwenden" hands the plan to the Plan-Motor (ctx.plan.go): ONE preview, ONE report, ONE undo.
// composePreset() resolves exactly like core/Presets.ps1 Resolve-VxPreset.
import { icon } from '../icons.js';
import { h, clear, button, emptyState, stagger, plural, toast, RISK, append } from '../ui.js';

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
 * Applies a composition as ONE plan through the Plan-Motor (ctx.plan.run): what it switches on, what the Streamer-Modus
 * takes away and its clean-up actions - one job, one journal ("Preset: …" / "Einrichtung: …"), one undo.
 * opts.source: 'package' (default) | 'setup' (the Einrichtungs-Assistent). Also accepts (ctx, presetObject, ids).
 */
export async function applyPreset(ctx, comp, ids, opts) {
  const name = comp.name;
  const source = (opts && opts.source) || 'package';
  const what = source === 'setup' ? 'Einrichtung „' + name + '“' : 'Preset „' + name + '“';
  const plan = presetPlan(ctx, comp);
  const isAction = (id) => (ctx.byId.get(id) || {}).kind === 'action';
  const toggles = ids ? ids.filter(id => !isAction(id)) : plan.will.map(t => t.id);
  const actions = ids ? ids.filter(isAction) : plan.actions.map(t => t.id);
  const reverts = ids ? [] : plan.revert.map(r => r.id);
  if (!toggles.length && !actions.length && !reverts.length) return true;
  const run = await ctx.plan.run(ctx.plan.make({ source, label: name, ref: comp.key || '', on: toggles, off: reverts, actions }), { title: what + ' wird angewendet' });
  return run.ok;
}

const fmt = (n) => new Intl.NumberFormat('de-DE').format(n);

/**
 * "Automatisch passend" - what the Start button applies: the package that fits this PC (tipKey + the Aufräumen module), only
 * safe tweaks, as a plan of the source "auto" with the autopilot's measuring step. null while the PC is not recognised yet.
 * { key, comp, plan (presetPlan), will, actions, done, more, cats, reboot, planObject() }
 */
export function autoPackage(ctx) {
  if (!ctx.state.profile) return null;
  const key = tipKey(ctx);
  if (!key) return null;
  const full = composePreset(ctx, key + '+clean');
  if (!full) return null;
  const safeIds = full.ids.filter(id => { const t = ctx.byId.get(id); return t && (t.risk === 'safe' || t.kind === 'action'); });
  const comp = Object.assign({}, full, { ids: safeIds });
  const plan = presetPlan(ctx, comp);
  const bigPlan = presetPlan(ctx, full);
  const will = plan.will.filter(t => t.risk === 'safe');
  const byCat = new Map();
  for (const t of will) { const n = ctx.catName(t.category); byCat.set(n, (byCat.get(n) || 0) + 1); }
  return {
    key, comp, plan, will, actions: plan.actions, done: plan.done.length,
    more: Math.max(0, bigPlan.will.filter(t => !will.includes(t)).length),
    cats: Array.from(byCat, ([name, count]) => ({ name, count })).sort((a, b) => b.count - a.count),
    reboot: will.some(t => t.needs === 'reboot'),
    name: 'Automatisch passend',
    /** The plan of the source "auto". The one-shot clean-up is part of it; the preview lets the user untick it. */
    planObject: () => ctx.plan.make({ source: 'auto', label: 'PC optimieren', ref: key, on: will.map(t => t.id), actions: plan.actions.map(t => t.id), options: { autopilot: true } })
  };
}

/**
 * The optional row of a base ("Noch mehr, mit Risiko", data/presets.json base.optional, VELOX 4.1): the trade-off tweaks that are NOT part of
 * the package. null when the base has none. Only a package the user chose by hand ever offers it - never "Automatisch passend".
 */
export function optionalOf(ctx, comp) {
  const b = comp && comp.base ? byId(ctx, comp.base) : null;
  const o = b && b.optional;
  if (!o || !Array.isArray(o.ids) || !o.ids.length) return null;
  const inPack = new Set(comp.ids);
  const ids = o.ids.filter(id => ctx.byId.has(id) && !inPack.has(id));
  return ids.length ? Object.assign({}, o, { ids }) : null;
}

/**
 * A composition as a plan of the source "package": what it switches on, what the Streamer-Modus takes away and its clean-up actions.
 * With `optional` (optionalOf) the plan is of the source "maximum" and carries the risk row too, so the preview can list it - off by
 * default there; the preview hands back a plain "package" plan when nothing of it is ticked (ui/js/planview.js).
 */
export function packagePlanObject(ctx, comp, source = 'package', optional = null) {
  const isAction = (id) => (ctx.byId.get(id) || {}).kind === 'action';
  const p = presetPlan(ctx, comp);
  const on = comp.ids.filter(id => !isAction(id)).concat(optional ? optional.ids : []);
  return ctx.plan.make({ source: optional ? 'maximum' : source, label: comp.name, ref: comp.key || '', on, off: p.revert.map(r => r.id), actions: comp.ids.filter(isAction), options: optional ? { allowRisky: true } : {} });
}

/** The option set the preview gets for every package: a tick per change, the clean-up as one tick, Detweak first as a choice. */
export function packageReviewOptions(ctx, comp, extra = {}) {
  return Object.assign({
    title: comp.name, subtitle: 'Noch ist nichts passiert. Du siehst jede Änderung und kannst einzelne abwählen.', icon: (byId(ctx, comp.base) || {}).icon || 'stack',
    selectable: true, cleanOptional: true, confirmLabel: 'Anwenden', runTitle: 'Dein PC wird eingestellt',
    choices: comp.key ? [{ id: 'detweak', label: 'Vorher Fremd-Tweaks zurücksetzen', desc: 'Setzt zuerst Tweaks anderer Tools auf Windows-Standard zurück und wendet danach dieses Paket an.', checked: false }] : []
  }, extra);
}

const RISK_ORDER = ORDER;

export default {
  id: 'presets', title: 'Pakete', icon: 'stack', desc: 'Ein Paket wählen, Module dazu – du siehst genau, was sich bei dir ändert', keywords: 'profile pakete paket gaming esport laptop baukasten module streamer fivem datenschutz automatisch optimieren',
  mount(el, ctx, opts) {
    opts = opts || {};
    const kit = presetKit(ctx);
    if (!kit.bases.length) {
      el.appendChild(h('div', { class: 'card pad-24' }, emptyState({ icon: 'stack', title: 'Noch keine Pakete', text: 'Die Paket-Liste ist leer. Du kannst Anpassungen trotzdem einzeln unter „Anpassungen“ vormerken.', action: button({ label: 'Zu den Anpassungen', variant: 'secondary', size: 'sm', onClick: () => ctx.navigate('tweaks') }) })));
      return;
    }
    const tipStart = parsePresetKey(ctx, tipKey(ctx)) || parsePresetKey(ctx, kit.bases[0].id);
    const given = opts.key ? parsePresetKey(ctx, opts.key) : (ctx.cache.presetBuild && ctx.cache.presetBuild.key ? parsePresetKey(ctx, ctx.cache.presetBuild.key) : null);
    // "Automatisch passend" is the starting point (and what Start applies); a given key or an earlier choice of this visit wins
    let auto = !given && !(ctx.cache.presetBuild && ctx.cache.presetBuild.custom);
    const start = given || tipStart;
    let base = start.base;
    const addons = new Set(start.addons);
    let first = true;
    let running = false;

    const autoCard = h('div', { class: 'pk-auto-wrap', 'data-testid': 'pk-auto-wrap' });
    const baseGrid = h('div', { class: 'pk-bases', role: 'radiogroup', 'aria-label': 'Grundpaket', 'data-testid': 'pk-bases' });
    const addonGrid = h('div', { class: 'pk-addons', 'data-testid': 'pk-addons' });
    const summary = h('aside', { class: 'card pk-summary', 'aria-live': 'polite', 'data-testid': 'pk-summary' });
    const keyOf = () => [base].concat(kit.addons.filter(a => addons.has(a.id)).map(a => a.id)).join('+');
    const choose = (fn) => { if (auto) { auto = false; const t = tipStart; base = t.base; addons.clear(); for (const a of t.addons) addons.add(a); } fn(); ctx.cache.presetBuild = { key: keyOf(), custom: true }; render(); };
    const rebootCount = (pl) => pl.will.filter(t => t.needs === 'reboot').length;
    const riskBadgeOf = (r) => { const x = RISK[r] || RISK.safe; return h('span', { class: 'badge badge-' + x.tone + ' pk-risk-b', 'data-risk': r, title: 'Höchstes Risiko: ' + x.label }, icon(x.icon, 12), h('span', { text: x.label })); };

    function render() {
      const key = keyOf();
      if (!auto) ctx.cache.presetBuild = { key, custom: true };
      else ctx.cache.presetBuild = null;
      const a = autoPackage(ctx);
      const comp = auto && a ? a.comp : composePreset(ctx, key);
      const plan = auto && a ? a.plan : presetPlan(ctx, comp);
      const tip = parsePresetKey(ctx, tipKey(ctx));
      // ---- "Automatisch passend"
      clear(autoCard);
      if (a) {
        const tipName = a.comp.name.replace(/ \+ Aufräumen$/, '');
        const c = h('button', { class: ['pk-auto', 'ripple-host', auto && 'is-on'], type: 'button', role: 'radio', 'aria-checked': String(auto), 'data-testid': 'pk-auto', 'data-base': 'auto', 'data-preset': 'auto' },
          h('span', { class: 'pk-icon' }, icon('sparkles', 20)),
          h('span', { class: 'pk-auto-text' },
            h('span', { class: 'pk-auto-top' }, h('span', { class: 'pk-name', text: 'Automatisch passend' }), h('span', { class: 'badge badge-accent pk-tip' }, icon('star', 11), h('span', { text: 'Empfohlen' }))),
            h('span', { class: 'pk-tagline', text: 'VELOX wählt für deinen PC: ' + tipName + '. Nur sichere Anpassungen – nichts Riskantes.' })),
          h('span', { class: 'pk-auto-meta' },
            h('span', { class: 'pk-count' }, h('strong', { text: fmt(a.will.length + a.actions.length) }), h('span', { text: ' Änderungen bei dir' })),
            h('span', { class: 'pk-auto-badges' }, riskBadgeOf('safe'), a.reboot ? h('span', { class: 'badge badge-neutral' }, icon('restart', 12), h('span', { text: 'Neustart empfohlen' })) : null)));
        c.addEventListener('click', () => { if (auto) return; auto = true; render(); });
        autoCard.appendChild(c);
      }
      // ---- bases
      clear(baseGrid);
      for (const p of kit.bases) {
        const c = composePreset(ctx, [p.id].concat(Array.from(addons)).join('+'));
        const pl = presetPlan(ctx, c);
        const n = changeCount(pl);
        const rb = rebootCount(pl);
        const parent = p.extends ? byId(ctx, p.extends) : null;
        const extra = parent ? (p.ids || []).filter(id => !(parent.ids || []).includes(id)).length : 0;
        const on = !auto && p.id === base;
        const isTip = tip && tip.base === p.id;
        const card = h('button', { class: ['pk-base', 'ripple-host', on && 'is-on'], type: 'button', role: 'radio', 'aria-checked': String(on), 'data-base': p.id, 'data-preset': p.id, title: p.desc || '' },
          h('span', { class: 'pk-base-top' },
            h('span', { class: 'pk-icon' }, icon(p.icon || 'stack', 20)),
            isTip ? h('span', { class: 'badge badge-accent pk-tip' }, icon('star', 11), h('span', { text: 'Tipp für dich' })) : h('span', { class: 'pk-radio', 'aria-hidden': 'true' })),
          h('span', { class: 'pk-name', text: p.name }),
          h('span', { class: 'pk-tagline', text: p.tagline || '' }),
          h('span', { class: 'pk-rel', text: parent ? '= ' + parent.name + ' + ' + fmt(extra) : 'Die Grundlage' }),
          h('span', { class: 'pk-count' }, h('strong', { text: fmt(n) }), h('span', { text: n === 1 ? ' Änderung bei dir' : ' Änderungen bei dir' })),
          h('span', { class: 'pk-card-badges' }, riskBadgeOf(p.maxRisk || 'safe'), rb ? h('span', { class: 'badge badge-neutral', title: plural(rb, 'Anpassung wirkt', 'Anpassungen wirken') + ' erst nach einem Neustart' }, icon('restart', 12), h('span', { text: 'Neustart' })) : null));
        card.addEventListener('click', () => { if (!auto && base === p.id) return; choose(() => { base = p.id; }); });
        card.addEventListener('keydown', (e) => {
          if (!['ArrowRight', 'ArrowLeft', 'ArrowDown', 'ArrowUp'].includes(e.key)) return;
          const i = kit.bases.findIndex(b => b.id === base); const d = (e.key === 'ArrowRight' || e.key === 'ArrowDown') ? 1 : -1;
          const nb = kit.bases[(i + d + kit.bases.length) % kit.bases.length].id;
          choose(() => { base = nb; });
          const f = baseGrid.querySelector('[data-base="' + nb + '"]'); if (f) f.focus(); e.preventDefault();
        });
        card.tabIndex = on || (auto && p === kit.bases[0]) ? 0 : -1;
        baseGrid.appendChild(card);
      }
      // ---- add-ons
      clear(addonGrid);
      const baseIds = new Set((composePreset(ctx, base) || { ids: [] }).ids);
      for (const ad of kit.addons) {
        const on = addons.has(ad.id) && !auto;
        const others = Array.from(addons).filter(x => x !== ad.id);
        const without = presetPlan(ctx, composePreset(ctx, [base].concat(others).join('+')));
        const withIt = presetPlan(ctx, composePreset(ctx, [base].concat(others, [ad.id]).join('+')));
        const delta = changeCount(withIt) - changeCount(without);
        const adds = (ad.ids || []).filter(id => !baseIds.has(id)).length;
        const takes = (ad.removes || []).length;
        let effect;
        if (takes && !(ad.ids || []).length) effect = 'lässt ' + fmt((ad.removes || []).filter(r => comp.ids.includes(r.id) || baseIds.has(r.id) || withIt.revert.some(x => x.id === r.id)).length) + ' weg';
        else effect = (delta >= 0 ? '+' : '−') + fmt(Math.abs(delta)) + ' bei dir';
        // an add-on that the Streamer-Modus cancels out says so
        const cancelled = on && ad.id !== 'streaming' && addons.has('streaming') && (ad.ids || []).length > 0 && (ad.ids || []).every(id => ((byId(ctx, 'streaming') || {}).removes || []).some(r => r.id === id));
        const sw = h('span', { class: 'pk-switch', 'aria-hidden': 'true' }, h('span', { class: 'pk-switch-knob' }));
        const card = h('button', { class: ['pk-addon', 'ripple-host', on && 'is-on'], type: 'button', role: 'switch', 'aria-checked': String(on), 'data-addon': ad.id },
          h('span', { class: 'pk-icon' }, icon(ad.icon || 'plus', 18)),
          h('span', { class: 'pk-addon-text' },
            h('span', { class: 'pk-name', text: ad.name }),
            h('span', { class: 'pk-tagline', text: cancelled ? 'Mit Streamer-Modus ohne Wirkung – OBS hat Vorrang' : (ad.tagline || '') })),
          h('span', { class: 'pk-effect', text: effect, title: adds ? plural(adds, 'Anpassung', 'Anpassungen') + ' kommen zu „' + (byId(ctx, base) || {}).name + '“ dazu' : '' }),
          sw);
        card.addEventListener('click', () => choose(() => { if (addons.has(ad.id)) addons.delete(ad.id); else addons.add(ad.id); }));
        addonGrid.appendChild(card);
      }
      renderSummary(comp, plan, a);
      if (first) { stagger(baseGrid); stagger(addonGrid); first = false; }
    }

    function renderSummary(comp, plan, a) {
      clear(summary);
      const n = auto && a ? a.will.length + a.actions.length : changeCount(plan);
      const feats = presetFeatures(ctx, comp);
      const maxRisk = auto ? 'safe' : plan.all.reduce((m, t) => RISK_ORDER[t.risk] > RISK_ORDER[m] ? t.risk : m, 'safe');
      const rb = rebootCount(plan);
      const row = (num, text, tone) => h('li', { class: 'pk-row' + (tone ? ' is-' + tone : '') }, h('strong', { text: fmt(num) }), h('span', { text }));
      const go = button({ label: n ? 'Prüfen und anwenden (' + fmt(n) + ')' : 'Alles schon aktiv', icon: n ? 'eye' : 'check', variant: 'primary', cls: 'btn-brand pk-go', disabled: !n || running, attrs: { 'data-testid': 'pk-review' }, onClick: () => review(comp, a) });
      const stageBtn = button({ label: 'Nur vormerken', icon: 'plus', variant: 'secondary', size: 'sm', disabled: !(plan.will.length + plan.revert.length), attrs: { 'data-testid': 'pk-stage' }, onClick: async () => {
        const x = await ctx.stageMany(plan.will.map(t => t.id), true, { confirmed: true });
        const y = plan.revert.length ? await ctx.stageMany(plan.revert.map(r => r.id), false, { confirmed: true }) : 0;
        toast({ type: 'ok', title: plural(x + y, 'Änderung', 'Änderungen') + ' vorgemerkt', text: (plan.actions.length ? 'Aufräum-Aktionen laufen nur über „Anwenden“. ' : '') + 'Du findest alles unten in der Leiste.' });
      } });
      const r = RISK[maxRisk];
      append(summary,
        h('div', { class: 'eyebrow', text: 'Dein Paket' }),
        h('h2', { class: 'pk-sum-name', 'data-testid': 'pk-name', text: auto ? 'Automatisch passend' : comp.name }),
        auto && a ? h('p', { class: 'fine pk-sum-sub', text: 'Gewählt für deinen PC: ' + a.comp.name.replace(/ \+ Aufräumen$/, '') + '.' }) : null,
        h('div', { class: 'pk-big' }, h('strong', { class: 'pk-big-n', 'data-testid': 'pk-count', text: fmt(n) }), h('span', { text: n === 1 ? 'Änderung bei dir' : 'Änderungen bei dir' })),
        h('ul', { class: 'pk-rows' },
          (auto && a ? a.will.length : plan.will.length) ? row(auto && a ? a.will.length : plan.will.length, (auto && a ? a.will.length : plan.will.length) === 1 ? 'wird eingeschaltet' : 'werden eingeschaltet') : null,
          !auto && plan.revert.length ? row(plan.revert.length, 'zurückgesetzt (Streamer-Modus)', 'rev') : null,
          plan.actions.length ? row(plan.actions.length, plan.actions.length === 1 ? 'einmalige Aufräum-Aktion' : 'einmalige Aufräum-Aktionen') : null,
          plan.done.length ? row(plan.done.length, 'schon aktiv', 'muted') : null,
          plan.na.length ? row(plan.na.length, 'passen nicht zu deinem PC', 'muted') : null),
        !auto && optionalOf(ctx, comp) ? h('div', { class: 'note note-warn pk-opt', 'data-testid': 'pk-optional' }, icon('alert', 15), h('span', { text: 'In der Vorschau wartet „' + optionalOf(ctx, comp).name + '“ (' + optionalOf(ctx, comp).ids.length + ' Schalter): aus, bis du sie selbst ansteckst. Nicht Teil dieses Pakets, nicht in den Zahlen oben.' })) : null,
        plan.x3d.length ? h('div', { class: 'note note-info pk-x3d', 'data-testid': 'pk-x3d' }, icon('cpu', 15), h('span', { text: 'Deine Ryzen-X3D-CPU mit zwei Chiplets braucht „Ausbalanciert“: ' + plan.x3d.map(t => t.name).join(', ') + ' lässt VELOX weg.' })) : null,
        feats.lost.length && !auto ? h('div', { class: 'pk-feat' }, h('div', { class: 'pk-feat-head', text: 'Fällt weg' }), h('div', { class: 'pk-chips', 'data-testid': 'pk-lost' }, feats.lost.map(f => h('span', { class: 'pk-chip is-lost', text: f.text })))) : null,
        feats.kept.length && !auto ? h('div', { class: 'pk-feat' }, h('div', { class: 'pk-feat-head', text: 'Bleibt' }), h('div', { class: 'pk-chips', 'data-testid': 'pk-kept' }, feats.kept.map(f => h('span', { class: 'pk-chip', text: f.text })))) : null,
        h('div', { class: 'pk-risk' }, h('span', { class: 'fine', text: 'Höchstes Risiko' }), h('span', { class: 'badge badge-' + r.tone }, icon(r.icon, 12), h('span', { text: r.label }))),
        h('div', { class: 'pk-risk' }, h('span', { class: 'fine', text: 'Neustart' }), h('span', { class: 'fine pk-restart', 'data-testid': 'pk-restart', text: (auto && a ? a.reboot : rb > 0) ? 'empfohlen' : 'nicht nötig' })),
        h('div', { class: 'pk-actions' }, go, stageBtn),
        h('p', { class: 'fine', text: 'Vor dem Anwenden siehst du jede einzelne Änderung. Alles wird gesichert – „Alles rückgängig“ gibt es danach mit einem Klick.' }));
    }

    async function review(comp, a) {
      if (running) return;
      running = true; render();
      try {
        const optional = auto ? null : optionalOf(ctx, comp);
        const plan = auto && a ? a.planObject() : packagePlanObject(ctx, comp, 'package', optional);
        const o = auto && a
          ? { title: 'Automatisch passend', subtitle: 'Noch ist nichts passiert. Du siehst jede Änderung und kannst einzelne abwählen.', icon: 'sparkles', selectable: true, cleanOptional: true, confirmLabel: 'Optimieren', runTitle: 'Dein PC wird optimiert' }
          : packageReviewOptions(ctx, comp, optional ? { optional } : {});
        o.beforeRun = (c) => { if (c.choices && c.choices.detweak) { ctx.navigate('detweak', { thenApply: comp.key }); return false; } return true; };
        await ctx.plan.go(plan, o);
      } finally { running = false; if (el.isConnected) render(); }
    }

    append(el,
      h('div', { class: 'pk' },
        h('div', { class: 'pk-main' },
          h('section', { class: 'pk-step' },
            h('div', { class: 'pk-step-head' }, h('span', { class: 'pk-step-n', text: '1' }), h('div', {}, h('h2', { class: 'section-title', text: 'Dein Paket' }), h('p', { class: 'section-desc', text: 'Lass VELOX wählen – oder nimm ein Grundpaket. Jedes enthält alles aus dem davor, nichts doppelt, nichts versteckt.' }))),
            autoCard, baseGrid),
          h('section', { class: 'pk-step' },
            h('div', { class: 'pk-step-head' }, h('span', { class: 'pk-step-n', text: '2' }), h('div', {}, h('h2', { class: 'section-title', text: 'Module dazu' }), h('p', { class: 'section-desc', text: 'Kreuz an, was du zusätzlich willst – Pakete lassen sich kombinieren. Der Streamer-Modus nimmt weg, was beim Streamen stört.' }))),
            addonGrid)),
        summary));
    render();
    const rerender = () => { if (el.isConnected && !running) render(); };
    ctx.on('statuses', rerender);
    ctx.on('catalog', rerender);
    ctx.on('state', rerender);
  }
};
