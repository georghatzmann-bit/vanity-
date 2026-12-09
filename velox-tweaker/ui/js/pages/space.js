// Speicher-Analyse: where did the space go? Part of the page "Aufräumen" (VELOX 4 step D: it moved here from the PC-Doktor,
// because whoever wants to free space also wants to see what takes it). Job doctor-space (core/Doctor.ps1, capability health.cleanup)
// measures up to 25 s of the Windows drive, read-only; the last result comes back from GET /api/doctor/last. Junctions are never followed.
// Nothing here deletes anything: "Zur Reinigung" scrolls to the cleanup list of the same page, which owns the deleting.
import { icon } from '../icons.js';
import { h, clear, append, button, toast, emptyState, fmtBytes, fmtNumber, setBar, spinner } from '../ui.js';
import { request, api } from '../api.js';

const SPACE_NOTES = {
  winsxs: 'Windows-Komponentenspeicher. Wirkt größer, als er ist (viele Dateien zählen doppelt). Nie von Hand löschen – „Alte Update-Reste aufräumen (DISM)“ in der Reinigung macht es sicher.',
  installer: 'Installationsdaten deiner Programme. Nicht löschen – sonst lassen sich Programme nicht mehr reparieren oder deinstallieren.',
  'windows-old': 'Die alte Windows-Installation nach einem großen Update. Brauchst du nichts davon zurück, kann die Reinigung sie entfernen.',
  pagefile: 'Auslagerungsdatei. Windows braucht sie, auch mit viel Arbeitsspeicher – nicht abschalten.',
  hiberfil: 'Datei für den Ruhezustand. Nutzt du ihn nie, gibt „Ruhezustand aus“ den Platz frei.',
  swapfile: 'Hilfsdatei für Apps aus dem Store, von Windows verwaltet.',
  recycle: 'Der Papierkorb – erst nach dem Leeren ist der Platz wirklich frei.',
  'wu-cache': 'Downloads von Windows Update. Fertig installierte Updates kann die Reinigung löschen.',
  memorydump: 'Großes Bluescreen-Abbild – nur für die Fehlersuche. Die Reinigung kann es löschen.',
  games: 'Deine Spiele. Was du nicht mehr spielst, deinstallierst du am besten im Launcher.',
  fivem: 'FiveM samt Server-Cache. Der Cache füllt sich bei jedem Server neu – leeren lohnt sich bei Problemen.',
  downloads: 'Dein Download-Ordner – hier liegen oft alte Installer und Archive.',
  temp: 'Temporäre Dateien – die Reinigung leert sie.',
  restore: 'Wiederherstellungspunkte und Schattenkopien.'
};
const NOTE_FIX = { hiberfil: { kind: 'tweak', id: 'power.hibernation-off', label: 'Ruhezustand ausschalten' } };
const fmtWhen = (iso) => { const d = new Date(iso); return isNaN(d) ? '' : d.toLocaleDateString('de-DE') + ', ' + d.toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit' }) + ' Uhr'; };

/** Squarified treemap (Bruls, Huizing, van Wijk): items [{ value }] -> rectangles in a w x h box. */
export function squarify(items, w, h) {
  const out = [];
  const list = items.filter(i => i.value > 0).sort((a, b) => b.value - a.value);
  const total = list.reduce((s, i) => s + i.value, 0);
  if (!total || w <= 0 || h <= 0) return out;
  const scale = (w * h) / total;
  let x = 0; let y = 0; let rw = w; let rh = h;
  let rest = list.map(i => ({ item: i, a: i.value * scale }));
  const worst = (row, side) => {
    const s = row.reduce((t, r) => t + r.a, 0);
    let mx = 0; let mn = Infinity;
    for (const r of row) { mx = Math.max(mx, r.a); mn = Math.min(mn, r.a); }
    return Math.max((side * side * mx) / (s * s), (s * s) / (side * side * mn));
  };
  while (rest.length) {
    const side = Math.min(rw, rh);
    const row = [rest[0]];
    let i = 1;
    while (i < rest.length && worst(row.concat(rest[i]), side) <= worst(row, side)) { row.push(rest[i]); i++; }
    rest = rest.slice(i);
    const s = row.reduce((t, r) => t + r.a, 0);
    if (rw >= rh) {
      const cw = s / rh; let cy = y;
      for (const r of row) { const ch = r.a / cw; out.push({ item: r.item, x, y: cy, w: cw, h: ch }); cy += ch; }
      x += cw; rw -= cw;
    } else {
      const ch = s / rw; let cx = x;
      for (const r of row) { const cw = r.a / ch; out.push({ item: r.item, x: cx, y, w: cw, h: ch }); cx += cw; }
      y += ch; rh -= ch;
    }
  }
  return out;
}

/**
 * The card for the page "Aufräumen". Returns { el, load }. The data of the last analysis is read once from /api/doctor/last.
 */
export function mountSpace(ctx) {
  const cache = ctx.cache.space || (ctx.cache.space = { space: null, node: null, loaded: false });
  let spacing = false;
  const host = h('section', { class: 'card sp-card', 'data-testid': 'space-card', 'aria-label': 'Speicher-Analyse' });
  const box = h('div', { class: 'sp-body', 'data-testid': 'space-body' });
  append(host, h('header', { class: 'sp-head' }, h('div', {}, h('div', { class: 'eyebrow', text: 'Speicher-Analyse' }), h('h2', { class: 'section-title', text: 'Wohin ist der Speicher verschwunden?' }), h('p', { class: 'section-desc', text: 'Zeigt, welche Ordner wie viel Platz brauchen – liest nur, nichts wird gelöscht.' }))), box);
  const toClean = () => { const t = host.closest('.page') || host.parentElement; if (t) t.scrollIntoView({ block: 'start', behavior: 'smooth' }); };
  function noteFix(fx) {
    const t = ctx.byId && ctx.byId.get(fx.id);
    if (!t) return null;
    return button({ label: fx.label, size: 'sm', variant: 'secondary', iconRight: 'arrowRight', attrs: { 'data-fix': 'tweak', 'data-tweak': fx.id, title: t.name }, onClick: () => ctx.navigate('tweaks', { query: t.name }) });
  }
  function section(title, desc, ...kids) { return h('section', { class: 'dr-section' }, h('div', { class: 'dr-sec-head' }, h('h3', { class: 'section-title', text: title }), desc ? h('p', { class: 'section-desc', text: desc }) : null), ...kids); }

  // ---------------------------------------------------------------- render
  function spaceButton() {
    return button({ label: cache.space ? 'Neu analysieren' : 'Jetzt analysieren', icon: 'search', size: 'sm', variant: cache.space ? 'ghost' : 'secondary', disabled: spacing, attrs: { 'data-testid': 'space-run', title: 'Misst bis zu 25 Sekunden lang, welche Ordner wie viel Platz brauchen – liest nur.' }, onClick: () => analyzeSpace() });
  }
  const spaceProg = h('div', { class: 'dr-prog', hidden: true, role: 'status', 'data-testid': 'space-progress' });
  function renderSpace() {
    const sp = cache.space;
    box.appendChild(spaceProg);
    if (!sp) {
      if (!spacing) box.appendChild(h('div', { class: 'card' }, emptyState({ icon: 'layers', title: 'Wohin ist der Speicher verschwunden?', text: 'Die Speicher-Analyse misst bis zu 25 Sekunden lang die größten Ordner und Dateien deines Windows-Laufwerks und zeigt, was die Reinigung sicher leeren kann. Verknüpfte Ordner (Junctions) werden nie verfolgt.', action: spaceButton() })));
      return;
    }
    let node = sp.tree;
    const path = [];
    if (cache.node) {
      const want = cache.node;
      const walk = (n, trail) => { if (n.path === want) { path.push(...trail, n); return true; } for (const c of n.children || []) if (walk(c, trail.concat(n))) return true; return false; };
      if (walk(sp.tree, [])) node = path[path.length - 1]; else { cache.node = null; path.length = 0; }
    }
    if (!path.length) path.push(sp.tree);
    const info = h('p', { class: 'dr-space-info muted' });
    append(info, 'Gemessen ' + fmtBytes(sp.measuredBytes) + ' in ' + fmtNumber(sp.files || 0) + ' Dateien von ' + fmtBytes(sp.usedBytes) + ' belegt', sp.partial ? ' – Zeitlimit erreicht, die Werte sind Mindestgrößen' : '', sp.scanned ? ' · ' + fmtWhen(sp.scanned) : '');
    const cb = sp.cleanable || { bytes: 0, items: [] };
    const cleanCard = cb.bytes > 0 ? h('div', { class: 'card dr-clean-card' },
      h('div', { class: 'dr-clean-text' }, h('strong', { class: 'dr-num', text: fmtBytes(cb.bytes) }), h('span', { text: ' kann die Reinigung sicher freigeben – ' + cb.items.slice(0, 3).map(i => i.name).join(', ') + (cb.items.length > 3 ? ' und mehr' : '') + '.' })),
      button({ label: 'Zur Reinigung', size: 'sm', variant: 'secondary', icon: 'broom', attrs: { 'data-fix': 'clean', 'data-testid': 'space-to-clean' }, onClick: () => toClean() })) : null;
    // breadcrumb
    const crumbs = h('nav', { class: 'dr-crumbs', 'aria-label': 'Ordnerpfad' });
    path.forEach((n, i) => {
      if (i) crumbs.appendChild(h('span', { class: 'dr-crumb-sep', 'aria-hidden': 'true' }, icon('chevronRight', 12)));
      const last = i === path.length - 1;
      crumbs.appendChild(h('button', { class: 'dr-crumb', type: 'button', disabled: last, 'aria-current': last ? 'location' : null, text: i === 0 ? n.name : n.name, onclick: () => { cache.node = i === 0 ? null : n.path; render(); } }));
    });
    // items of this node (+ the unreadable rest at the root)
    const items = (node.children || []).map(c => Object.assign({}, c, { value: c.bytes }));
    if (node === sp.tree && sp.unreadBytes > sp.usedBytes * 0.01) items.push({ name: 'System & nicht lesbar', path: '', bytes: sp.unreadBytes, value: sp.unreadBytes, kind: 'unread', cleanup: [], note: 'restore' });
    const total = items.reduce((s, i) => s + i.value, 0) || 1;
    const map = h('div', { class: 'dr-treemap', role: 'group', 'aria-label': 'Speicher-Karte von ' + node.name, 'data-testid': 'space-treemap' });
    const rects = squarify(items, 100, 100);
    rects.forEach((r, ri) => {
      const it = r.item;
      const canDrill = it.kind === 'dir' && (it.children || []).length > 0;
      const small = r.w * r.h < 40;
      const box = h(canDrill ? 'button' : 'div', { class: ['dr-tm-box', 'is-' + (it.kind || 'dir'), 'tone-' + (ri % 3), (it.cleanup || []).length ? 'is-clean' : null, small ? 'is-small' : null], type: canDrill ? 'button' : null, title: it.name + ' – ' + fmtBytes(it.bytes), 'data-path': it.path || '' },
        small ? null : h('span', { class: 'dr-tm-name', text: it.name }),
        small ? null : h('span', { class: 'dr-tm-size dr-num', text: fmtBytes(it.bytes) }));
      box.style.left = r.x + '%'; box.style.top = r.y + '%'; box.style.width = r.w + '%'; box.style.height = r.h + '%';
      if (canDrill) box.addEventListener('click', () => { cache.node = it.path; render(); });
      map.appendChild(box);
    });
    // list with bars (also the accessible version of the map)
    const rows = h('div', { class: 'dr-space-list', 'data-testid': 'space-list' });
    for (const it of items.slice().sort((a, b) => b.value - a.value)) {
      const fill = h('div', { class: 'pbar-fill' });
      const canDrill = it.kind === 'dir' && (it.children || []).length > 0;
      const name = canDrill ? h('button', { class: 'dr-sl-name is-link', type: 'button', text: it.name, onclick: () => { cache.node = it.path; render(); } }) : h('span', { class: 'dr-sl-name', text: it.name });
      const note = SPACE_NOTES[it.note] || '';
      const nf = NOTE_FIX[it.note];
      const acts = h('div', { class: 'dr-sl-actions' });
      if ((it.cleanup || []).length) acts.appendChild(button({ label: 'Zur Reinigung', size: 'sm', variant: 'secondary', icon: 'broom', attrs: { 'data-fix': 'clean', title: it.cleanup.map(c => c.name).join(', ') }, onClick: () => toClean() }));
      if (nf) { const c = noteFix(nf); if (c) acts.appendChild(c); }
      rows.appendChild(h('div', { class: 'dr-sl-row is-' + (it.kind || 'dir') + ((it.cleanup || []).length ? ' is-clean' : ''), 'data-path': it.path || '' },
        h('div', { class: 'dr-sl-top' }, name, h('span', { class: 'grow' }), h('span', { class: 'dr-num dr-sl-size', text: fmtBytes(it.bytes) }), h('span', { class: 'dr-num dr-sl-pct', text: fmtNumber(it.value / total * 100, 1) + ' %' })),
        h('div', { class: 'pbar dr-sl-bar' }, fill),
        note || (it.cleanup || []).length ? h('p', { class: 'dr-sl-note', text: note || ('Die Reinigung kennt diesen Ordner: ' + it.cleanup.map(c => c.name).join(', ') + '.') }) : null,
        acts.children.length ? acts : null));
      requestAnimationFrame(() => setBar(fill, it.value / total, 0));
    }
    const files = (sp.topFiles || []).slice(0, 10);
    const fileList = files.length ? section('Größte Dateien', 'Oft vergessene Archive, Videos oder alte Installer.', h('div', { class: 'card dr-files' }, files.map(f => h('div', { class: 'dr-file' }, icon('file', 14), h('span', { class: 'dr-file-path', text: f.path, title: f.path }), h('span', { class: 'dr-num', text: fmtBytes(f.bytes) }))))) : null;
    append(box, info, cleanCard, section('Speicher-Karte', 'Klick auf einen Ordner, um hineinzuschauen. Grün umrandet: kann die Reinigung leeren.', crumbs, map, rows), fileList);
  }

  function render() { clear(box); renderSpace(); }

  // ---------------------------------------------------------------- run
  async function analyzeSpace() {
    if (spacing) return;
    spacing = true;
    const fill = h('div', { class: 'pbar-fill' });
    const step = h('span', { class: 'dr-prog-step', text: 'Wird vorbereitet …' });
    const pct = h('span', { class: 'dr-prog-pct' });
    let id = null;
    const stop = button({ label: 'Abbrechen', variant: 'ghost', size: 'sm', onClick: () => { stop.disabled = true; if (id) api.cancelJob(id).catch(() => {}); } });
    clear(spaceProg);
    append(spaceProg, h('div', { class: 'dr-prog-row' }, spinner(12), step, h('span', { class: 'grow' }), pct, stop), h('div', { class: 'pbar' }, fill));
    spaceProg.hidden = false;
    render();
    let job = null;
    try {
      job = await ctx.runJob('doctor-space', { budgetSec: 25 }, { overlay: false, quiet: true, onUpdate: (j) => { id = j.id; const p = Math.round((Number(j.progress) || 0) * 100); pct.textContent = p + ' %'; setBar(fill, p / 100); if (j.step) step.textContent = j.step; } });
    } finally { spacing = false; spaceProg.hidden = true; }
    if (!host.isConnected) return;
    if (job && job.status === 'done' && job.result) {
      cache.space = job.result.space; cache.node = null;
      if (job.result.report && ctx.cache.doctor) ctx.cache.doctor.report = job.result.report;
      const cb = (cache.space.cleanable || {}).bytes || 0;
      toast({ type: 'ok', title: 'Speicher-Analyse fertig', text: (cache.space.partial ? 'Zeitlimit erreicht – die Größen sind Mindestwerte. ' : '') + (cb ? fmtBytes(cb) + ' kann die Reinigung sicher freigeben.' : 'Nichts, was die Reinigung leeren müsste.') });
    }
    render();
  }


  render();
  if (!cache.loaded) {
    request('GET', '/api/doctor/last', undefined, { quietNetwork: true }).then((r) => {
      cache.loaded = true;
      if (r && r.space && !cache.space) cache.space = r.space;
      if (r && r.report && ctx.cache.doctor && !ctx.cache.doctor.report) ctx.cache.doctor.report = r.report;
      if (host.isConnected && !spacing) render();
    }).catch(() => { cache.loaded = true; });
  }
  return { el: host, load: render, run: analyzeSpace };
}
