// "PC optimieren": the one big click of the Start page. Scan if needed -> pick the package that fits this PC (the same
// logic as the Einrichtungs-Assistent / Pakete: tipKey + composePreset + presetPlan) -> a plain preview (how many
// changes, nothing risky, what gets cleaned) -> ONE confirm -> ONE plan of the source "auto" through the Plan-Motor
// (ctx.plan.run: restore point per settings.restorePoints, apply, verify, report) -> a calm confirmation with the real
// number and "Alles rückgängig" (ctx.plan.undo). Only safe tweaks (risk "safe"); what a bigger package could add is
// counted and linked, never done silently.
import { icon } from './icons.js';
import { h, clear, button, checkbox, dialog, plural, toast, fmtNumber, spinner, countUp } from './ui.js';
import { composePreset, presetPlan, tipKey } from './pages/presets.js';
import { loadGames } from './gamekit.js';
import { rpMode } from './pages/settings.js';
import { runCounts } from './plan.js';

const SCAN_FRESH_MS = 30 * 60 * 1000;

/** What "PC optimieren" would do on this PC right now (null while the PC is not recognised yet). */
export function recommend(ctx) {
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
    reboot: will.some(t => t.needs === 'reboot')
  };
}

const RP_TEXT = {
  first: 'Davor sichert VELOX jeden Wert. Beim allerersten Mal legt es zusätzlich einen Windows-Wiederherstellungspunkt an.',
  presets: 'Davor legt VELOX einen Windows-Wiederherstellungspunkt an und sichert jeden Wert.',
  off: 'Davor sichert VELOX jeden Wert. Zurück geht es jederzeit unter „Rückgängig“.'
};

/** The preview dialog. Resolves { clean } when confirmed, null otherwise. */
function preview(ctx, rec, { openList } = {}) {
  let entry;
  const total = rec.will.length;
  const clean = rec.actions.length ? checkbox({ checked: true, label: 'Auch aufräumen', desc: rec.actions.map(t => t.name).join(' · ') + ' – gelöschte Dateien kommen nicht zurück.', cls: 'opt-clean' }) : null;
  const go = button({ label: total ? 'Optimieren' : 'Aufräumen', icon: 'bolt', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'opt-confirm' }, onClick: () => entry.close({ clean: clean ? clean.input.checked : false }) });
  const cancel = button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-testid': 'opt-cancel' }, onClick: () => entry.close(null) });
  const points = [
    ['shieldCheck', 'Nichts Riskantes dabei.' + (rec.more ? ' ' + plural(rec.more, 'weitere Anpassung', 'weitere Anpassungen') + ' mit mehr Wirkung gibt es unter „Optimieren“ bei den Paketen.' : '')],
    ['undo', RP_TEXT[rpMode(ctx.settings)] || RP_TEXT.first],
    rec.reboot ? ['restart', 'Danach ist ein Neustart empfohlen, damit alles wirkt.'] : ['check', 'Ein Neustart ist nicht nötig.']
  ];
  const list = h('details', { class: 'opt-list', open: !!openList, 'data-testid': 'opt-list' },
    h('summary', {}, icon('chevronRight', 14), h('span', { text: 'Alle Anpassungen ansehen' })),
    h('ul', {}, rec.will.map(t => h('li', {}, h('strong', { text: t.name }), t.desc ? h('span', { text: t.desc }) : null))));
  const body = h('div', { class: 'opt-pv', 'data-testid': 'opt-preview' },
    h('div', { class: 'opt-pv-big' },
      h('strong', { class: 'opt-pv-n mono', 'data-testid': 'opt-count', text: fmtNumber(total) }),
      h('span', { text: total === 1 ? 'sichere Anpassung für deinen PC' : 'sichere Anpassungen für deinen PC' })),
    rec.cats.length ? h('div', { class: 'opt-cats', 'aria-label': 'Bereiche' }, rec.cats.slice(0, 8).map(c => h('span', { class: 'opt-cat' }, h('span', { text: c.name }), h('b', { class: 'mono', text: String(c.count) })))) : null,
    h('ul', { class: 'opt-points' }, points.map(([ic, t]) => h('li', {}, icon(ic, 16), h('span', { text: t })))),
    clean, total ? list : null);
  entry = dialog({
    title: total ? 'Das macht VELOX bei dir' : 'Dein PC ist schon eingestellt',
    text: total ? 'Noch ist nichts passiert. Mit „Optimieren“ wird alles in einem Schritt gesichert und eingestellt.' : 'Es gibt nichts mehr einzustellen. Möchtest du nur aufräumen?',
    icon: 'bolt', body, footer: [cancel, go], wide: true, label: 'PC optimieren'
  });
  return entry.done.then((r) => (r && typeof r === 'object' ? r : null));
}

/**
 * The big card. { el, refresh, run }. onChange() is called after something was applied or undone (the page refreshes
 * its status line).
 */
export function mountOptimizeCard(ctx, { onChange } = {}) {
  const S = { phase: 'idle', result: null };
  const title = h('h2', { class: 'opt-title' });
  const lead = h('p', { class: 'opt-lead' });
  const go = button({ label: 'PC optimieren', icon: 'bolt', variant: 'primary', cls: 'btn-brand opt-go', attrs: { 'data-testid': 'home-optimize' }, onClick: () => run() });
  const meta = h('p', { class: 'opt-meta', 'data-testid': 'opt-meta' });
  const links = h('div', { class: 'opt-links' });
  const body = h('div', { class: 'opt-body' });
  const el = h('section', { class: 'card opt-card', 'data-testid': 'home-optimize-card', 'data-phase': 'idle', 'aria-label': 'PC optimieren' }, body);

  const linkBtn = (label, onClick, testid) => { const b = h('button', { class: 'opt-link', type: 'button', 'data-testid': testid, onClick }, h('span', { text: label })); return b; };

  function paint() {
    el.dataset.phase = S.phase;
    clear(body);
    if (S.phase === 'done' && S.result) return paintDone();
    const rec = recommend(ctx);
    const count = rec ? rec.will.length : null;
    const idle = S.phase === 'idle';
    title.textContent = S.phase === 'nothing' ? 'Alles ist schon eingestellt.' : 'Dein PC, passend eingestellt.';
    lead.textContent = S.phase === 'nothing'
      ? 'Dein PC hat alle empfohlenen Anpassungen. Hier gibt es gerade nichts zu tun.'
      : 'VELOX wählt, was zu deinem PC passt – und zeigt es dir vorher.';
    go.disabled = !idle && S.phase !== 'nothing';
    clear(go).append(S.phase === 'prepare' ? spinner(18) : icon('bolt', 20), h('span', { class: 'btn-label', text: S.phase === 'prepare' ? 'Dein PC wird geprüft …' : 'PC optimieren' }));
    go.setAttribute('aria-busy', S.phase === 'prepare' ? 'true' : 'false');
    meta.textContent = rec
      ? (count ? plural(count, 'sichere Anpassung', 'sichere Anpassungen') : 'Alles Wichtige ist aktiv') + ' · jederzeit rückgängig'
      : 'Wird beim Klick geprüft · jederzeit rückgängig';
    clear(links);
    links.append(linkBtn('Was wird geändert?', () => run({ openList: true }), 'opt-what'));
    if (rec && rec.more) links.append(ctx.moreControlLink('presets', plural(rec.more, 'weitere Anpassung', 'weitere Anpassungen') + ' in den Paketen'));
    body.append(title, lead, go, meta, links);
  }

  function paintDone() {
    const r = S.result;
    const big = h('strong', { class: 'opt-done-n mono', 'data-testid': 'opt-done-count', text: '0' });
    requestAnimationFrame(() => { countUp(big, r.count, { from: 0 }); });
    const undo = button({ label: 'Alles rückgängig', icon: 'undo', variant: 'secondary', attrs: { 'data-testid': 'opt-undo' }, onClick: async () => {
      if (!r.backupIds.length) { toast({ type: 'info', title: 'Nichts zum Zurücknehmen', text: 'Es wurde nichts geändert.' }); return; }
      undo.disabled = true;
      await ctx.undoBackups(r.backupIds);
      S.phase = 'idle'; S.result = null; paint(); onChange && onChange();
    } });
    const reboot = r.needsReboot ? button({ label: 'Jetzt neu starten', icon: 'restart', variant: 'primary', attrs: { 'data-testid': 'opt-reboot' }, onClick: () => { const chip = document.querySelector('.chip-reboot'); if (chip) chip.click(); } }) : null;
    const again = button({ label: 'Fertig', variant: 'ghost', attrs: { 'data-testid': 'opt-close' }, onClick: () => { S.phase = 'idle'; S.result = null; paint(); onChange && onChange(); } });
    body.append(
      h('div', { class: 'opt-done-ring', 'aria-hidden': 'true' }, icon('check', 26)),
      h('h2', { class: 'opt-title', 'data-testid': 'opt-done-title', text: r.failed ? 'Fast geschafft.' : 'Fertig.' }),
      h('div', { class: 'opt-done-line' }, big, h('span', { text: r.count === 1 ? 'Anpassung ist jetzt aktiv' : 'Anpassungen sind jetzt aktiv' })),
      h('p', { class: 'opt-lead', text: [
        r.failed ? plural(r.failed, 'Anpassung ging nicht', 'Anpassungen gingen nicht') + ' – das ist bei dir nicht schlimm, der Rest ist drin.' : 'Dein PC ist passend eingestellt.',
        r.cleaned ? plural(r.cleaned, 'Aufräum-Aufgabe', 'Aufräum-Aufgaben') + ' erledigt.' : '',
        r.needsReboot ? 'Ein Neustart ist empfohlen, damit alles wirkt.' : ''
      ].filter(Boolean).join(' ') }),
      h('div', { class: 'opt-done-actions' }, reboot, undo, again));
  }

  async function run(o = {}) {
    if (S.phase === 'prepare') return;
    if (ctx.busy) { toast({ type: 'warn', title: 'Bitte kurz warten', text: 'Gerade läuft noch etwas.' }); return; }
    S.phase = 'prepare'; paint();
    try {
      const last = Date.parse(ctx.state.lastScan || '');
      const fresh = !!(ctx.state.profile && last && (Date.now() - last) < SCAN_FRESH_MS);
      if (!fresh) {
        const job = await ctx.runJob('scan', {}, { title: 'Dein PC wird geprüft', quiet: true });
        if (!job || job.status !== 'done') { S.phase = 'idle'; paint(); return; }
        await ctx.reloadCatalog();
      }
      await loadGames(ctx);   // FiveM found? then its module is part of the recommendation
      const rec = recommend(ctx);
      if (!rec) { S.phase = 'idle'; paint(); toast({ type: 'warn', title: 'Dein PC ist noch nicht erkannt', text: 'Versuch es in ein paar Sekunden noch einmal.' }); return; }
      if (!rec.will.length && !rec.actions.length) { S.phase = 'nothing'; paint(); return; }
      S.phase = 'idle'; paint();
      const choice = await preview(ctx, rec, o);
      if (!choice) return;
      S.phase = 'prepare'; paint();
      // ONE plan: the safe tweaks of the package that fits + (when ticked) its clean-up actions. One job, one undo.
      const plan = ctx.plan.make({ source: 'auto', label: 'PC optimieren', ref: rec.key, on: rec.will.map(t => t.id), actions: choice.clean ? rec.actions.map(t => t.id) : [] });
      const run = await ctx.plan.run(plan, { title: 'Dein PC wird optimiert', quiet: true, autoClose: true });
      if (!run.ok) { S.phase = 'idle'; paint(); return; }
      const r = run.result;
      const c = runCounts(r);
      const res = { count: c.ok, failed: c.failed, cleaned: c.actions, backupIds: r.undoable ? (r.backupIds || []) : [], needsReboot: !!(r.needs && r.needs.reboot) };
      S.phase = 'done'; S.result = res; paint(); onChange && onChange();
    } finally { if (S.phase === 'prepare') { S.phase = 'idle'; paint(); } }
  }

  paint();
  return { el, refresh: () => { if (S.phase === 'idle' || S.phase === 'nothing') paint(); }, run };
}
