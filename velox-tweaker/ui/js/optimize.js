// "PC optimieren": the one big click of the Start page - and since VELOX 4 step B only a LAUNCHER of the Plan-Motor. Scan if needed ->
// "Automatisch passend" (the package that fits this PC: presets.js autoPackage, the same card as on Pakete) -> the ONE preview of the
// Plan-Motor (ctx.plan.go: what changes, nothing risky, restart, restore point; the clean-up is one tick) -> ONE plan of the source
// "auto" as an autopilot run (restore point per settings.restorePoints, apply, verify, measure, report) -> the ONE report card with
// "Alles rückgängig" by run. Only safe tweaks (risk "safe"); what a bigger package could add is counted and linked, never done silently.
import { icon } from './icons.js';
import { h, clear, button, plural, toast, spinner } from './ui.js';
import { autoPackage } from './pages/presets.js';
import { loadGames } from './gamekit.js';

const SCAN_FRESH_MS = 30 * 60 * 1000;

/** What "PC optimieren" would do on this PC right now (null while the PC is not recognised yet) - the package "Automatisch passend". */
export const recommend = autoPackage;

/**
 * The big card. { el, refresh, run }. onChange() is called after something was applied or undone (the page refreshes
 * its status line).
 */
export function mountOptimizeCard(ctx, { onChange } = {}) {
  const S = { phase: 'idle' };   // idle | prepare | review | nothing | done
  const title = h('h2', { class: 'opt-title' });
  const lead = h('p', { class: 'opt-lead' });
  const go = button({ label: 'PC optimieren', icon: 'bolt', variant: 'primary', cls: 'btn-brand opt-go', attrs: { 'data-testid': 'home-optimize' }, onClick: () => run() });
  const meta = h('p', { class: 'opt-meta', 'data-testid': 'opt-meta' });
  const links = h('div', { class: 'opt-links' });
  const body = h('div', { class: 'opt-body' });
  const el = h('section', { class: 'card opt-card', 'data-testid': 'home-optimize-card', 'data-phase': 'idle', 'aria-label': 'PC optimieren' }, body);

  const linkBtn = (label, onClick, testid) => h('button', { class: 'opt-link', type: 'button', 'data-testid': testid, onClick }, h('span', { text: label }));

  function paint() {
    el.dataset.phase = S.phase;
    if (S.phase === 'done') return;   // the report card is in there - it stays until the user closes it
    clear(body);
    const rec = recommend(ctx);
    const count = rec ? rec.will.length : null;
    const idle = S.phase === 'idle';
    title.textContent = S.phase === 'nothing' ? 'Alles ist schon eingestellt.' : 'Dein PC, passend eingestellt.';
    lead.textContent = S.phase === 'nothing'
      ? 'Dein PC hat alle empfohlenen Anpassungen. Hier gibt es gerade nichts zu tun.'
      : 'VELOX wählt, was zu deinem PC passt – und zeigt es dir vorher.';
    go.disabled = !idle && S.phase !== 'nothing';
    const busy = S.phase === 'prepare';
    clear(go).append(busy ? spinner(18) : icon('bolt', 20), h('span', { class: 'btn-label', text: busy ? 'Dein PC wird geprüft …' : 'PC optimieren' }));
    go.setAttribute('aria-busy', busy ? 'true' : 'false');
    meta.textContent = rec
      ? (count ? plural(count, 'sichere Anpassung', 'sichere Anpassungen') : 'Alles Wichtige ist aktiv') + ' · jederzeit rückgängig'
      : 'Wird beim Klick geprüft · jederzeit rückgängig';
    clear(links);
    links.append(linkBtn('Was wird geändert?', () => run({ open: true }), 'opt-what'));
    links.append(linkBtn('Paket wählen', () => ctx.navigate('presets'), 'opt-packages'));
    if (rec && rec.more) links.append(ctx.moreControlLink('presets', plural(rec.more, 'weitere Anpassung', 'weitere Anpassungen') + ' in den Paketen'));
    body.append(title, lead, go, meta, links);
  }

  function finish() { S.phase = 'idle'; paint(); onChange && onChange(); }

  async function run(o = {}) {
    if (S.phase === 'prepare' || S.phase === 'review') return;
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
      S.phase = 'review'; paint();
      // ONE plan of the source "auto" - the autopilot run. The preview, the run and the report are the Plan-Motor's (ctx.plan.go)
      const res = await ctx.plan.go(rec.planObject(), {
        title: 'Das macht VELOX bei dir', subtitle: 'Noch ist nichts passiert. Mit „Optimieren“ wird alles in einem Schritt gesichert und eingestellt.', icon: 'bolt',
        confirmLabel: 'Optimieren', selectable: false, cleanOptional: true, open: !!o.open, runTitle: 'Dein PC wird optimiert',
        host: body, onClosed: finish, onUndone: () => onChange && onChange()
      });
      if (!res) { S.phase = 'idle'; paint(); return; }
      if (!res.ok) { S.phase = 'idle'; paint(); return; }
      S.phase = 'done'; el.dataset.phase = 'done';
      onChange && onChange();
    } finally { if (S.phase === 'prepare' || S.phase === 'review') { S.phase = 'idle'; paint(); } }
  }

  paint();
  return { el, refresh: () => { if (S.phase === 'idle' || S.phase === 'nothing') paint(); }, run };
}
