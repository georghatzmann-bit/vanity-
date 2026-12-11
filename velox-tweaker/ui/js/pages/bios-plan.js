// BIOS-Plan (VELOX 4.1) - a component of the page "bios" (data/register.json ui.components): for boards VELOX cannot write to
// (ASUS / MSI / Gigabyte / ASRock) ALL goals in ONE list, each with the exact menu path of THIS vendor, and one button that restarts
// straight into the BIOS (job bios-reboot, with the ticked goals as "watch"). After the restart bios-recheck says what is on now.
// VELOX changes nothing in the BIOS here - it shows where to click. Risky fine-tuning (Curve Optimizer, timings, power limits) is only
// an OPTIONAL hint with a risk chip, never preselected, and only behind "Erweitert". The list prints (every step open) and goes to the phone.
// Backend: job bios-plan (core/BiosPlan.ps1). Phone / print / restart come from the page (bios.js), so there is one of each.
import { icon } from '../icons.js';
import { h, clear, append, button, badge, riskBadge, checkbox, skeleton } from '../ui.js';

const arr = (x) => Array.isArray(x) ? x : (x === null || x === undefined ? [] : [x]);
const STATUS = { todo: { text: 'fehlt', tone: 'warn', icon: 'alert' }, unknown: { text: 'im BIOS prüfen', tone: 'neutral', icon: 'info' }, ok: { text: 'passt', tone: 'ok', icon: 'check' } };

/**
 * helpers: { quiet(type, params) -> job, alive() -> bool, reboot(watchIds) -> Promise<bool>, print(), phone(), onWatching(ids) }
 */
export function mountBiosPlan(ctx, helpers) {
  const S = ctx.cache.biosPlan || (ctx.cache.biosPlan = { plan: null, reboot: null, sel: null, loading: false, watching: null });
  const el = h('section', { class: 'card ba-card bp-plan', 'data-testid': 'bios-plan', 'aria-label': 'Dein BIOS-Plan', hidden: true });
  const done = (job) => !!job && job.status === 'done' && !!job.result;

  function selection() {
    if (!S.sel) { S.sel = new Set(); for (const g of arr(S.plan && S.plan.groups)) for (const i of arr(g.items)) if (i.selected) S.sel.add(i.id); }
    return S.sel;
  }

  function render() {
    clear(el);
    const p = S.plan;
    if (!p) { el.hidden = true; return; }
    el.hidden = false;
    const simple = ctx.isSimple();
    const sel = selection();
    const groups = arr(p.groups).filter(g => !(g.advancedOnly && simple));
    const nSel = () => groups.reduce((n, g) => n + arr(g.items).filter(i => sel.has(i.id)).length, 0);
    const rebootBtn = button({ label: 'Neustart ins BIOS', icon: 'restart', variant: 'primary', cls: 'btn-brand', disabled: !(S.reboot && S.reboot.available), attrs: { 'data-testid': 'bios-plan-reboot' }, onClick: async () => {
      const watch = groups.filter(g => g.kind === 'setting').flatMap(g => arr(g.items)).filter(i => sel.has(i.id)).map(i => i.id);
      const ok = await helpers.reboot(watch);
      if (ok) { S.watching = watch; helpers.onWatching && helpers.onWatching(watch); render(); }
    } });
    const count = h('span', { class: 'bp-count', 'data-testid': 'bios-plan-count' });
    const refreshCount = () => { const n = nSel(); count.textContent = n === 1 ? '1 Punkt auf deiner Liste' : n + ' Punkte auf deiner Liste'; };
    refreshCount();
    append(el,
      h('div', { class: 'ba-head' },
        h('span', { class: 'ba-head-icon' }, icon('board', 18)),
        h('div', { class: 'ba-head-text' },
          h('h3', { class: 'ba-title', text: 'Dein BIOS-Plan' }),
          h('p', { class: 'ba-desc', text: 'Alles auf einer Liste – mit dem Menüpfad für ' + (p.vendorName || 'dein Mainboard') + (p.model ? ' (' + p.model + ')' : '') + '.' })),
        h('div', { class: 'ba-head-actions bp-actions' },
          rebootBtn,
          button({ label: 'Aufs Handy', icon: 'qr', variant: 'secondary', size: 'sm', attrs: { 'data-testid': 'bios-plan-phone' }, onClick: () => helpers.phone() }),
          button({ label: 'Drucken', icon: 'printer', variant: 'secondary', size: 'sm', attrs: { 'data-testid': 'bios-plan-print' }, onClick: () => helpers.print() }))),
      h('div', { class: 'bp-keys', 'data-testid': 'bios-plan-keys' },
        h('span', {}, icon('keyboard', 15), h('strong', { text: ' BIOS öffnen: ' }), h('span', { text: p.biosKey })),
        h('span', {}, icon('check', 15), h('strong', { text: ' Speichern: ' }), h('span', { text: p.saveKey })),
        count),
      arr(p.warnings).map(w => h('div', { class: 'ba-note is-info bp-warn', 'data-warning': w.id }, icon('alert', 16), h('div', {}, h('strong', { text: w.title }), h('p', { text: w.text })))),
      h('p', { class: 'ba-fine' }, icon('info', 13), h('span', { text: p.pathNote + ' ' + p.honest })));
    if (S.reboot && !S.reboot.available) el.appendChild(h('p', { class: 'ba-fine', 'data-testid': 'bios-plan-noreboot' }, icon('info', 13), h('span', { text: S.reboot.reason })));
    if (S.watching && S.watching.length) {
      el.appendChild(h('div', { class: 'ba-note is-ok', 'data-testid': 'bios-plan-watching' }, icon('checkCircle', 16), h('p', { text: 'Gemerkt: ' + S.watching.length + (S.watching.length === 1 ? ' Punkt' : ' Punkte') + '. Nach dem nächsten Windows-Start liest VELOX das BIOS neu und sagt dir, was jetzt gilt.' })));
    }
    if (!groups.some(g => arr(g.items).length)) {
      el.appendChild(h('div', { class: 'ba-note is-ok', 'data-testid': 'bios-plan-empty' }, icon('checkCircle', 16), h('p', { text: 'Hier ist nichts offen – alles, was VELOX prüfen kann, passt schon.' })));
      return;
    }
    for (const g of groups) {
      const items = arr(g.items);
      if (!items.length) continue;
      const risky = g.kind === 'risky';
      const list = h('div', { class: 'bp-items', 'data-kind': g.kind }, items.map(i => item(i, g, sel, refreshCount)));
      const head = h('div', { class: 'bp-group-head' }, h('h4', { class: 'ba-h4', text: g.title }), h('p', { class: 'muted', text: g.text }));
      if (risky) {
        el.appendChild(h('details', { class: 'bp-group bp-risky', 'data-group': g.id, 'data-testid': 'bios-plan-' + g.id },
          h('summary', {}, icon('alert', 15), h('span', { text: g.title + ' – ' + items.length }), badge('Risiko', 'warn')),
          head.lastChild, list));
      } else el.appendChild(h('div', { class: 'bp-group', 'data-group': g.id, 'data-testid': 'bios-plan-' + g.id }, head, list));
    }
  }

  function item(i, g, sel, refreshCount) {
    const isSetting = g.kind === 'setting' || g.kind === 'risky';
    const st = STATUS[i.status] || STATUS.unknown;
    const steps = arr(i.steps);
    const open = sel.has(i.id) || !isSetting;
    const row = h('div', { class: 'bp-item' + (open ? '' : ' is-off'), 'data-id': i.id, 'data-status': i.status, 'data-risk': i.risk, 'data-selected': String(sel.has(i.id)) });
    const meta = h('div', { class: 'bp-meta' },
      i.risk && i.risk !== 'safe' ? riskBadge(i.risk) : null,
      isSetting ? badge(st.text, st.tone, st.icon) : (i.status === 'todo' ? badge('Hinweis', 'neutral', 'info') : null));
    if (isSetting) {
      const cb = checkbox({ checked: sel.has(i.id), label: i.title, desc: i.why, cls: 'bp-cb', onChange: (v) => {
        if (v) sel.add(i.id); else sel.delete(i.id);
        row.classList.toggle('is-off', !v); row.setAttribute('data-selected', String(v)); refreshCount();
      } });
      cb.input.setAttribute('data-testid', 'bios-plan-cb-' + i.id);
      row.appendChild(h('div', { class: 'bp-item-head' }, cb, meta));
    } else {
      row.appendChild(h('div', { class: 'bp-item-head' }, h('div', { class: 'bp-tip' }, h('strong', { text: i.title }), h('span', { class: 'muted', text: i.why })), meta));
    }
    if (i.aiPick) row.appendChild(h('p', { class: 'bp-note bp-ai', 'data-testid': 'bios-plan-ai-' + i.id }, icon('brain', 13), h('span', { text: ' Von Claude Code ausgewählt: ' + (i.aiReason || '') + (i.levelText ? ' (Stufe: ' + i.levelText + ')' : '') })));
    if (i.note) row.appendChild(h('p', { class: 'bp-note', text: i.note }));
    if (i.neededBy && arr(i.neededBy).length) row.appendChild(h('p', { class: 'bp-note', text: 'Gebraucht von: ' + arr(i.neededBy).join(', ') }));
    if (steps.length) row.appendChild(h('ol', { class: 'bp-steps', 'data-testid': 'bios-plan-steps-' + i.id }, steps.map(s => h('li', { text: s }))));
    if (!i.ownSteps && steps.length) row.appendChild(h('p', { class: 'bp-note muted', text: 'Allgemeiner Weg – bei deinem Board anders benannt: such nach den Begriffen.' }));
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
  }
  function reset() { S.plan = null; S.sel = null; S.watching = null; el.hidden = true; }
  return { el, start, render, reset, state: S };
}
