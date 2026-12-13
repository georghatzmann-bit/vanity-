// BIOS-Plan (VELOX 4.1, tidied in 4.2.3) - a component of the page "bios" (data/register.json ui.components): for boards VELOX cannot write to
// (ASUS / MSI / Gigabyte / ASRock) the goals in ONE list, each with the exact menu path of THIS vendor. VELOX changes nothing in the BIOS here -
// it shows where to click; "Neustart ins BIOS" (the button at the top of the page, bios.js) restarts with the ticked goals as "watch", and
// bios-recheck says afterwards what is on now. Risky fine-tuning (Curve Optimizer, timings, power limits) is only an OPTIONAL hint with a risk chip,
// never preselected, and only behind "Erweitert".
// 4.2.3: one list, sorted fehlt -> im BIOS prüfen -> optional; the menu path folds open per item; what "Alles vorbereiten" (Claude Code) already
// covers is not repeated (helpers.exclude); tips go to the page's "Alles andere" row (tips()); phone / print / restart exist once, at the top of the page.
// Backend: job bios-plan (core/BiosPlan.ps1).
import { icon } from '../icons.js';
import { h, clear, append, badge, riskBadge, checkbox, skeleton, button } from '../ui.js';

const arr = (x) => Array.isArray(x) ? x : (x === null || x === undefined ? [] : [x]);
const STATUS = { todo: { text: 'fehlt', tone: 'warn', icon: 'alert' }, unknown: { text: 'im BIOS prüfen', tone: 'neutral', icon: 'info' }, ok: { text: 'passt', tone: 'ok', icon: 'check' } };
const RANK = { todo: 0, unknown: 1, ok: 3 };

/**
 * helpers: { quiet(type, params) -> job, alive() -> bool, exclude() -> Set of goal ids shown elsewhere (Alles vorbereiten), onChange(),
 *            canUpdate() -> bool (VELOX runs the BIOS update here), openUpdate() }
 */
export function mountBiosPlan(ctx, helpers) {
  const S = ctx.cache.biosPlan || (ctx.cache.biosPlan = { plan: null, reboot: null, sel: null, loading: false, watching: null });
  const el = h('section', { class: 'card ba-card bp-plan', 'data-testid': 'bios-plan', 'aria-label': 'Dein BIOS-Plan', hidden: true });
  const done = (job) => !!job && job.status === 'done' && !!job.result;
  const excluded = () => (helpers.exclude ? helpers.exclude() : null) || new Set();

  function selection() {
    if (!S.sel) { S.sel = new Set(); for (const g of arr(S.plan && S.plan.groups)) for (const i of arr(g.items)) if (i.selected) S.sel.add(i.id); }
    return S.sel;
  }
  /** The setting goals the user keeps on the list (ticked) - the page's "Neustart ins BIOS" remembers them for the re-check. */
  function watchIds() {
    if (!S.plan) return [];
    const sel = selection();
    const simple = ctx.isSimple();
    return arr(S.plan.groups).filter(g => g.kind === 'setting' && !(g.advancedOnly && simple)).flatMap(g => arr(g.items)).filter(i => sel.has(i.id)).map(i => i.id);
  }
  /** The hints of the plan (no switch to set): the page shows them in its "Alles andere" row. */
  function tips() {
    if (!S.plan) return [];
    const simple = ctx.isSimple();
    return arr(S.plan.groups).filter(g => g.kind === 'tip' && !(g.advancedOnly && simple)).flatMap(g => arr(g.items));
  }

  function render() {
    clear(el);
    const p = S.plan;
    if (!p) { el.hidden = true; return; }
    const simple = ctx.isSimple();
    const sel = selection();
    const ex = excluded();
    const covered = ex.size > 0;
    const groups = arr(p.groups).filter(g => !(g.advancedOnly && simple) && !(simple && g.kind === 'tip'));
    // simple: ONE flat list, sorted fehlt -> im BIOS prüfen -> optional; nothing that "Alles vorbereiten" already lists
    const flat = [];
    for (const g of groups) if (g.kind === 'setting') for (const i of arr(g.items)) if (!ex.has(i.id)) flat.push({ i, g });
    const rank = (x) => (Object.prototype.hasOwnProperty.call(RANK, x.i.status) ? RANK[x.i.status] : 2);
    const late = (x) => (x.i.aiPick && x.g.id === 'ai' ? 1 : 0);
    flat.sort((a, b) => (late(a) - late(b)) || (rank(a) - rank(b)));
    const risky = groups.filter(g => g.kind === 'risky' && arr(g.items).length);
    if (simple && !flat.length && covered) { el.hidden = true; return; }
    el.hidden = false;
    const count = h('span', { class: 'bp-count', 'data-testid': 'bios-plan-count' });
    const nSel = () => flat.filter(x => sel.has(x.i.id)).length + (simple ? 0 : groups.filter(g => g.kind !== 'setting').reduce((n, g) => n + arr(g.items).filter(i => sel.has(i.id)).length, 0));
    const refreshCount = () => { const n = nSel(); count.textContent = n === 1 ? '1 Punkt auf deiner Liste' : n + ' Punkte auf deiner Liste'; helpers.onChange && helpers.onChange(); };
    refreshCount();
    append(el,
      h('div', { class: 'ba-head' },
        h('span', { class: 'ba-head-icon' }, icon('board', 18)),
        h('div', { class: 'ba-head-text' },
          h('h3', { class: 'ba-title', text: covered ? 'Außerdem im BIOS prüfen' : 'Dein BIOS-Plan' }),
          h('p', { class: 'ba-desc', text: covered ? 'Das gehört nicht zu den Punkten von Claude Code oben – mit dem Menüpfad für ' + (p.vendorName || 'dein Mainboard') + '.' : 'Mit dem Menüpfad für ' + (p.vendorName || 'dein Mainboard') + (p.model ? ' (' + p.model + ')' : '') + '. „Neustart ins BIOS“ oben merkt sich, was du angehakt lässt.' }))),
      covered ? null : h('div', { class: 'bp-keys', 'data-testid': 'bios-plan-keys' },
        h('span', {}, icon('keyboard', 15), h('strong', { text: ' BIOS öffnen: ' }), h('span', { text: p.biosKey })),
        h('span', {}, icon('check', 15), h('strong', { text: ' Speichern: ' }), h('span', { text: p.saveKey })),
        count),
      arr(p.warnings).map(w => h('div', { class: 'ba-note is-info bp-warn', 'data-warning': w.id }, icon('alert', 16), h('div', {}, h('strong', { text: w.title }), h('p', { text: w.text })))));
    if (S.reboot && !S.reboot.available) el.appendChild(h('p', { class: 'ba-fine', 'data-testid': 'bios-plan-noreboot' }, icon('info', 13), h('span', { text: S.reboot.reason })));
    if (S.watching && S.watching.length) {
      el.appendChild(h('div', { class: 'ba-note is-ok', 'data-testid': 'bios-plan-watching' }, icon('checkCircle', 16), h('p', { text: 'Gemerkt: ' + S.watching.length + (S.watching.length === 1 ? ' Punkt' : ' Punkte') + '. Nach dem nächsten Windows-Start liest VELOX das BIOS neu und sagt dir, was jetzt gilt.' })));
    }
    if (!groups.some(g => arr(g.items).length)) {
      el.appendChild(h('div', { class: 'ba-note is-ok', 'data-testid': 'bios-plan-empty' }, icon('checkCircle', 16), h('p', { text: 'Hier ist nichts offen – alles, was VELOX prüfen kann, passt schon.' })));
      return;
    }
    if (simple) {
      el.appendChild(h('div', { class: 'bp-items bp-flat', 'data-kind': 'setting', 'data-testid': 'bios-plan-list' }, flat.map(x => item(x.i, x.g, sel, refreshCount, true))));
    } else {
      for (const g of groups) {
        const items = arr(g.items).filter(i => !ex.has(i.id));
        if (!items.length || g.kind === 'risky') continue;
        const list = h('div', { class: 'bp-items', 'data-kind': g.kind }, items.map(i => item(i, g, sel, refreshCount, false)));
        el.appendChild(h('div', { class: 'bp-group', 'data-group': g.id, 'data-testid': 'bios-plan-' + g.id }, h('div', { class: 'bp-group-head' }, h('h4', { class: 'ba-h4', text: g.title }), h('p', { class: 'muted', text: g.text })), list));
      }
    }
    for (const g of risky) {
      const items = arr(g.items);
      el.appendChild(h('details', { class: 'bp-group bp-risky', 'data-group': g.id, 'data-testid': 'bios-plan-' + g.id },
        h('summary', {}, icon('alert', 15), h('span', { text: g.title + ' – ' + items.length }), badge('Risiko', 'warn')),
        h('p', { class: 'muted', text: g.text }),
        h('div', { class: 'bp-items', 'data-kind': g.kind }, items.map(i => item(i, g, sel, refreshCount, false)))));
    }
    el.appendChild(h('p', { class: 'ba-fine' }, icon('info', 13), h('span', { text: p.pathNote + (covered ? '' : ' ' + p.honest) })));
  }

  function item(i, g, sel, refreshCount, compact) {
    const isSetting = g.kind === 'setting' || g.kind === 'risky';
    const st = STATUS[i.status] || STATUS.unknown;
    const steps = arr(i.steps);
    const on = sel.has(i.id) || !isSetting;
    const row = h('div', { class: 'bp-item' + (on ? '' : ' is-off') + (compact ? ' is-compact' : ''), 'data-id': i.id, 'data-status': i.status, 'data-risk': i.risk, 'data-selected': String(sel.has(i.id)) });
    const meta = h('div', { class: 'bp-meta' },
      i.aiPick ? badge('Claude Code', 'neutral', 'brain') : null,
      i.risk && i.risk !== 'safe' ? riskBadge(i.risk) : null,
      isSetting ? badge(st.text, st.tone, st.icon) : (i.status === 'todo' ? badge('Hinweis', 'neutral', 'info') : null));
    // the short reason: what Claude Code said for this PC, else what VELOX measured, else the plain why - one line, never twice
    const reason = (i.aiPick && i.aiReason) || (compact && i.note) || i.why;
    if (isSetting) {
      const cb = checkbox({ checked: sel.has(i.id), label: i.title, desc: reason, cls: 'bp-cb', onChange: (v) => {
        if (v) sel.add(i.id); else sel.delete(i.id);
        row.classList.toggle('is-off', !v); row.setAttribute('data-selected', String(v)); refreshCount();
      } });
      cb.input.setAttribute('data-testid', 'bios-plan-cb-' + i.id);
      row.appendChild(h('div', { class: 'bp-item-head' }, cb, meta));
    } else {
      row.appendChild(h('div', { class: 'bp-item-head' }, h('div', { class: 'bp-tip' }, h('strong', { text: i.title }), h('span', { class: 'muted', text: i.why })), meta));
    }
    if (!compact) {
      if (i.aiPick && i.aiReason) row.appendChild(h('p', { class: 'bp-note bp-ai', 'data-testid': 'bios-plan-ai-' + i.id }, icon('brain', 13), h('span', { text: ' Von Claude Code ausgewählt.' })));
      if (i.note && i.note !== reason) row.appendChild(h('p', { class: 'bp-note', text: i.note }));
    } else if (i.levelText) row.appendChild(h('p', { class: 'bp-note bp-level', text: 'Stufe: ' + i.levelText }));
    if (i.neededBy && arr(i.neededBy).length) row.appendChild(h('p', { class: 'bp-note', text: 'Gebraucht von: ' + arr(i.neededBy).join(', ') }));
    // the fTPM hint: the update is a flow of its own (BIOS › BIOS-Update) - point there instead of listing manual steps
    if (!isSetting && /ftpm/.test(i.id) && helpers.canUpdate && helpers.canUpdate()) {
      row.appendChild(h('p', { class: 'bp-note', text: 'Das BIOS-Update übernimmt VELOX für dich – im Reiter „BIOS-Update“.' }));
      if (helpers.openUpdate) row.appendChild(button({ label: 'Zum BIOS-Update', size: 'sm', variant: 'ghost', iconRight: 'arrowRight', attrs: { 'data-testid': 'bios-plan-update-' + i.id }, onClick: () => helpers.openUpdate() }));
      return row;
    }
    if (steps.length) {
      const ol = h('ol', { class: 'bp-steps', 'data-testid': 'bios-plan-steps-' + i.id }, steps.map(s => h('li', { text: s })));
      const note = !i.ownSteps ? h('p', { class: 'bp-note muted', text: 'Allgemeiner Weg – bei deinem Board anders benannt: such nach den Begriffen.' }) : null;
      if (compact) row.appendChild(h('details', { class: 'bp-path' }, h('summary', { text: 'So geht’s bei ' + ((S.plan && S.plan.vendorName) || 'deinem Board') }), ol, note));
      else { row.appendChild(ol); if (note) row.appendChild(note); }
    }
    return row;
  }

  async function start() {
    if (S.loading) return;
    S.loading = true;
    if (!S.plan) { el.hidden = false; clear(el); el.appendChild(skeleton(3)); }
    const job = await helpers.quiet('bios-plan', {});
    S.loading = false;
    if (!helpers.alive()) return;
    if (done(job)) { S.plan = job.result.plan; S.reboot = job.result.reboot; S.sel = null; }
    render();
    helpers.onChange && helpers.onChange();
  }
  function reset() { S.plan = null; S.sel = null; S.watching = null; el.hidden = true; }
  function watched(ids) { S.watching = ids; render(); }
  return { el, start, render, reset, watchIds, tips, watched, state: S };
}
