// Empfehlungen (the Tweaks page in Einfach): the safe, recommended list for THIS PC as simple on/off cards - what it does in one
// sentence and how risky it is in one plain word. A switch applies at once (with the usual "Rückgängig" toast). Everything else -
// all categories, search, filters, the risky ones - is the Profi page behind "Mehr Kontrolle".
import { icon } from '../icons.js';
import { h, clear, button, toggle, emptyState, plural, fmtNumber, append } from '../ui.js';
import { recommend } from '../optimize.js';

const PAGE = 24;
const riskWord = (t) => (t.risk === 'moderate' ? 'Mit Vorsicht' : 'Sicher') + (t.needs === 'reboot' ? ' · Neustart nötig' : '');
const oneSentence = (t) => { const d = String(t.desc || t.info || '').replace(/\s+/g, ' ').trim(); const m = d.match(/^.*?[.!?](\s|$)/); return (m ? m[0].trim() : d) || 'Stellt Windows für dein System passend ein.'; };

export function mountTweaksEinfach(el, ctx) {
  let shown = PAGE;
  const list = h('div', { class: 'ez-list', 'data-testid': 'ez-list' });
  const num = h('strong', { 'data-testid': 'ez-active', text: '0' });
  const numOf = h('span', {});
  const more = button({ label: 'Mehr anzeigen', variant: 'secondary', attrs: { 'data-testid': 'ez-more' }, onClick: () => { shown += PAGE; paint(); } });
  const sw = new Map();

  append(el,
    h('section', { class: 'card ez-head' },
      h('div', { class: 'ez-head-row' },
        h('div', { class: 'ez-num' }, num, numOf),
        h('div', { class: 'ez-head-actions' }, button({ label: 'Alles auf einmal: PC optimieren', icon: 'bolt', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'ez-optimize' }, onClick: () => { ctx.navigate('overview'); } }))),
      h('p', { class: 'section-desc', text: 'Das sind die Anpassungen, die zu deinem PC passen und sicher sind. Jede lässt sich einzeln an- und ausschalten – alles ist rückgängig zu machen.' })),
    list,
    h('div', { class: 'ez-foot' }, more, ctx.moreControlLink('tweaks', 'Alle Tweaks mit Suche und Filtern')));

  function items() {
    const rec = recommend(ctx);
    if (!rec) return null;
    const all = rec.will.concat(rec.plan.done.filter(t => t.risk === 'safe'));
    return all.sort((a, b) => (Number(b.impact || 1) - Number(a.impact || 1)) || a.name.localeCompare(b.name, 'de'));
  }
  function paint() {
    const arr = items();
    clear(list); sw.clear();
    if (!arr) {
      num.textContent = '–'; numOf.textContent = ' wird noch erkannt';
      list.appendChild(emptyState({ icon: 'cpu', title: 'Dein PC wird noch erkannt', text: 'Gleich sind die Empfehlungen hier.' }));
      more.hidden = true; return;
    }
    const on = arr.filter(t => ctx.isApplied(t.id)).length;
    num.textContent = fmtNumber(on); numOf.textContent = ' von ' + plural(arr.length, 'empfohlenen Anpassung', 'empfohlenen Anpassungen') + ' sind an';
    for (const t of arr.slice(0, shown)) {
      const active = ctx.isApplied(t.id);
      const s = toggle({ checked: active, label: t.name, onChange: async (next) => {
        if (ctx.busy) { return false; }
        const ok = await ctx.stage(t.id, next);
        if (!ok) return false;
        await ctx.applyPending();
        return ctx.isApplied(t.id) === next;
      } });
      s.dataset.id = t.id;
      sw.set(t.id, s);
      list.appendChild(h('div', { class: 'ez-card', 'data-id': t.id, 'data-on': String(active) },
        h('div', { class: 'ez-t' }, h('span', { class: 'ez-name', text: t.name }), h('span', { class: 'ez-effect', text: oneSentence(t) })),
        h('span', { class: 'ez-risk', 'data-risk': t.risk }, icon(t.risk === 'moderate' ? 'info' : 'shieldCheck', 12), h('span', { text: riskWord(t) })),
        s));
    }
    more.hidden = arr.length <= shown;
  }
  function sync() {
    const arr = items();
    if (!arr) { paint(); return; }
    let on = 0;
    for (const t of arr) { if (ctx.isApplied(t.id)) on++; const s = sw.get(t.id); if (s) { s.setChecked(ctx.isApplied(t.id)); const c = s.closest('.ez-card'); if (c) c.dataset.on = String(ctx.isApplied(t.id)); } }
    num.textContent = fmtNumber(on);
  }
  paint();
  ctx.on('statuses', sync);
  ctx.on('catalog', paint);
  ctx.on('state', () => { if (!sw.size) paint(); });
}
