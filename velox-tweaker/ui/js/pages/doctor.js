// PC-Doktor: a read-only health centre (core/Doctor.ps1 + core/DoctorReport.ps1). The backend reads
// disks, crashes, drivers, start-up, security, battery and the VELOX version (job doctor-scan), measures
// where the space went (doctor-space) and writes a shareable HTML report (doctor-export). This page
// shows one grade per area, "Das solltest du zuerst machen" and every finding in simple German with a
// way to the fix: a VELOX page or tweak, a Windows settings page (POST /api/doctor/open), the vendor's
// website or a step list. Nothing here changes the PC. Colours only through CSS variables (themes).
import { icon } from '../icons.js';
import { request, api } from '../api.js';
import { h, clear, append, button, badge, toast, confirmDialog, emptyState, skeleton, stagger, fmtBytes, fmtNumber, plural, setBar, spinner, edgeFade } from '../ui.js';
import { staggerIn } from '../motion.js';
import { mountScoreCard } from './score.js';

export const AREAS = [
  { id: 'overview', title: 'Befund', icon: 'hz' },
  { id: 'disks', title: 'Datenträger', icon: 'drive' },
  { id: 'space', title: 'Speicher-Analyse', icon: 'layers' },
  { id: 'crashes', title: 'Abstürze', icon: 'alert' },
  { id: 'drivers', title: 'Treiber & Geräte', icon: 'chip' },
  { id: 'startup', title: 'Start & Laufzeit', icon: 'clock' },
  { id: 'security', title: 'Windows & Sicherheit', icon: 'shieldCheck' },
  { id: 'battery', title: 'Akku', icon: 'battery' },
  { id: 'velox', title: 'VELOX-Update', icon: 'download' }
];
const GRADE = {
  good: { word: 'Gut', icon: 'checkCircle' },
  warn: { word: 'Prüfen', icon: 'warn' },
  bad: { word: 'Kritisch', icon: 'alert' },
  unknown: { word: 'Unklar', icon: 'info' },
  na: { word: 'Nicht nötig', icon: 'minus' }
};
const SEV_ICON = { bad: 'alert', warn: 'warn', info: 'info', good: 'checkCircle' };
const STATE_ICON = { ok: 'checkCircle', warn: 'warn', bad: 'alert', info: 'info', unknown: 'info' };
const STATE_WORD = { ok: 'In Ordnung', warn: 'Prüfen', bad: 'Kritisch', info: 'Hinweis', unknown: 'Unklar' };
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

const areaMeta = (id) => AREAS.find(a => a.id === id) || { id, title: id, icon: 'info' };
const fmtDe = (iso) => { const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(iso || '')); return m ? m[3] + '.' + m[2] + '.' + m[1] : '–'; };
const fmtWhen = (iso) => { const d = new Date(iso); return isNaN(d) ? '' : d.toLocaleDateString('de-DE') + ', ' + d.toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit' }) + ' Uhr'; };
const sec = (s) => s === null || s === undefined ? '–' : (s < 10 ? fmtNumber(s, 1) : fmtNumber(Math.round(s))) + ' s';
const gb = (v) => v >= 100 ? fmtNumber(Math.round(v)) + ' GB' : fmtNumber(v, 1) + ' GB';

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

export default {
  id: 'doctor', title: 'PC-Doktor', icon: 'hz', desc: 'Gesundheit deines PCs – einfach erklärt',
  keywords: 'pc doktor gesundheit health smart ssd festplatte verschleiß temperatur bluescreen absturz whea treiber geräte start bootzeit neustart sicherheit defender firewall uac smartscreen bitlocker akku batterie speicher platz analyse update version bericht teilen',
  mount(el, ctx, opts) {
    const cache = ctx.cache.doctor || (ctx.cache.doctor = { report: null, space: null, export: '', area: 'overview', node: null });
    let tab = (opts && opts.area) || cache.area || 'overview';
    let scanning = false; let spacing = false; let exporting = false;
    let scanJob = null;
    const openSteps = new Set();

    // ---------------------------------------------------------------- hero
    const eyebrow = h('span', { class: 'eyebrow', text: 'Gesamtbefund' });
    const head = h('h2', { class: 'dr-headline', 'data-testid': 'doctor-headline', text: '–' });
    const sub = h('p', { class: 'dr-sub' });
    const scanBtn = button({ label: 'Jetzt untersuchen', icon: 'search', variant: 'primary', cls: 'btn-brand', onClick: () => scan(true), attrs: { 'data-testid': 'doctor-scan' } });
    const shareBtn = button({ label: 'Bericht teilen', icon: 'file', variant: 'secondary', onClick: () => exportReport(), attrs: { 'data-testid': 'doctor-export', title: 'Den ganzen Befund als HTML-Datei in deinen Download-Ordner speichern – ohne Benutzer- und PC-Namen' } });
    const progFill = h('div', { class: 'pbar-fill' });
    const progStep = h('span', { class: 'dr-prog-step', text: '' });
    const progPct = h('span', { class: 'dr-prog-pct', text: '' });
    const stopBtn = button({ label: 'Abbrechen', variant: 'ghost', size: 'sm', onClick: () => { stopBtn.disabled = true; if (scanJob) api.cancelJob(scanJob).catch(() => {}); } });
    const prog = h('div', { class: 'dr-prog', hidden: true, role: 'status', 'data-testid': 'doctor-progress' },
      h('div', { class: 'dr-prog-row' }, spinner(12), progStep, h('span', { class: 'grow' }), progPct, stopBtn),
      h('div', { class: 'pbar', role: 'progressbar', 'aria-label': 'Fortschritt der Untersuchung' }, progFill));
    const strip = h('div', { class: 'dr-strip', 'aria-hidden': 'true' });
    const hero = h('section', { class: 'card dr-hero', 'aria-label': 'Gesamtbefund' },
      h('div', { class: 'dr-hero-main' },
        h('div', { class: 'dr-hero-text' }, eyebrow, head, sub),
        h('div', { class: 'dr-hero-side' },
          h('div', { class: 'dr-actions' }, scanBtn, shareBtn),
          h('p', { class: 'dr-readonly' }, icon('lock', 13), h('span', { text: 'Der PC-Doktor liest nur – er ändert nichts an deinem PC.' })))),
      strip, prog);

    // ---------------------------------------------------------------- rail + panel
    const rail = h('div', { class: 'dr-rail', role: 'tablist', 'aria-label': 'Bereiche', 'aria-orientation': 'vertical', 'data-testid': 'doctor-rail' });
    const panel = h('div', { class: 'dr-panel', role: 'tabpanel', 'data-testid': 'doctor-panel' });
    edgeFade(rail);
    // VELOX 4: the PC-Score card lives here (it was on Start): the one number over everything the Doktor looks at.
    const scoreCard = mountScoreCard(ctx);
    append(el, hero, scoreCard.el, h('div', { class: 'dr-layout' }, rail, panel));
    stagger(el, ':scope > *');

    function areaOf(id) { return ((cache.report && cache.report.areas) || []).find(a => a.id === id) || null; }
    function gradeOf(id) {
      if (id === 'overview') return null;
      const a = areaOf(id);
      return a ? a.grade : null;
    }

    function gradeChip(g, small) {
      const m = GRADE[g] || GRADE.unknown;
      return h('span', { class: 'dr-grade is-' + (g || 'unknown') + (small ? ' is-small' : ''), 'data-grade': g || 'unknown' }, icon(m.icon, small ? 12 : 13), h('span', { text: m.word }));
    }

    function renderRail() {
      clear(rail);
      for (const a of AREAS) {
        const g = gradeOf(a.id);
        const b = h('button', { class: 'rail-item dr-tab', type: 'button', role: 'tab', id: 'dr-tab-' + a.id, 'aria-selected': String(a.id === tab), 'aria-controls': 'dr-panel', tabindex: a.id === tab ? '0' : '-1', 'data-area': a.id },
          h('span', { class: 'rail-icon' }, icon(a.icon, 17)),
          h('span', { class: 'rail-name', text: a.title }),
          g ? h('span', { class: 'dr-dot is-' + g, title: (GRADE[g] || GRADE.unknown).word, 'aria-label': (GRADE[g] || GRADE.unknown).word }) : null);
        b.addEventListener('click', () => select(a.id, false));
        rail.appendChild(b);
      }
      panel.id = 'dr-panel';
      panel.setAttribute('aria-labelledby', 'dr-tab-' + tab);
    }
    rail.addEventListener('keydown', (e) => {
      const keys = ['ArrowDown', 'ArrowUp', 'ArrowLeft', 'ArrowRight', 'Home', 'End'];
      if (!keys.includes(e.key)) return;
      e.preventDefault();
      const i = AREAS.findIndex(a => a.id === tab);
      let n = i;
      if (e.key === 'ArrowDown' || e.key === 'ArrowRight') n = (i + 1) % AREAS.length;
      else if (e.key === 'ArrowUp' || e.key === 'ArrowLeft') n = (i - 1 + AREAS.length) % AREAS.length;
      else if (e.key === 'Home') n = 0; else n = AREAS.length - 1;
      select(AREAS[n].id, true);
    });

    function select(id, focus) {
      tab = id; cache.area = id;
      renderRail();
      renderPanel();
      const b = rail.querySelector('[data-area="' + id + '"]');
      if (b) { if (focus) b.focus(); b.scrollIntoView({ block: 'nearest', inline: 'nearest' }); }
    }

    // ---------------------------------------------------------------- hero render
    function renderHero() {
      const r = cache.report;
      clear(strip);
      if (!r) {
        head.textContent = scanning ? 'Untersuchung läuft …' : 'Noch nicht untersucht';
        sub.textContent = 'Der PC-Doktor prüft Laufwerke, Abstürze, Treiber, Start, Sicherheit und Akku – und erklärt alles in einfachen Worten.';
        shareBtn.disabled = true;
        return;
      }
      const c = r.counts || {};
      if (c.bad) head.textContent = plural(c.bad, 'Bereich ist kritisch', 'Bereiche sind kritisch');
      else if (c.warn) head.textContent = plural(c.warn, 'Bereich solltest du prüfen', 'Bereiche solltest du prüfen');
      else head.textContent = 'Dein PC ist gesund';
      head.dataset.state = c.bad ? 'bad' : c.warn ? 'warn' : 'good';
      sub.textContent = 'Untersucht ' + fmtWhen(r.scanned) + (r.fixture ? ' · Testdaten „' + r.fixture + '“' : '') + (r.admin === false ? ' · ohne Adminrechte (manches bleibt unklar)' : '');
      shareBtn.disabled = exporting;
      for (const a of AREAS.slice(1)) {
        const g = gradeOf(a.id) || 'unknown';
        strip.appendChild(h('span', { class: 'dr-strip-seg is-' + g, title: a.title + ': ' + (GRADE[g] || GRADE.unknown).word }));
      }
    }

    function setProgress(on, job) {
      prog.hidden = !on;
      scanBtn.disabled = on || spacing;
      if (!on) { stopBtn.disabled = false; return; }
      if (job) {
        const p = Math.round((Number(job.progress) || 0) * 100);
        progPct.textContent = p + ' %';
        setBar(progFill, p / 100);
        if (job.step) progStep.textContent = job.step;
      } else { progStep.textContent = 'Wird vorbereitet …'; progPct.textContent = ''; setBar(progFill, 0.02); }
    }

    // ---------------------------------------------------------------- fixes
    function fixControl(fx, host) {
      const lbl = fx.label || 'Öffnen';
      switch (fx.kind) {
        case 'url':
          return h('a', { class: 'btn btn-secondary btn-sm', href: fx.url, target: '_blank', rel: 'noopener noreferrer', 'data-fix': 'url' }, icon('external', 15), h('span', { class: 'btn-label', text: lbl }));
        case 'page':
          return button({ label: lbl, size: 'sm', variant: 'secondary', iconRight: 'arrowRight', attrs: { 'data-fix': 'page', 'data-page': fx.page }, onClick: () => ctx.navigate(fx.page, fx.opts || {}) });
        case 'area':
          return button({ label: lbl, size: 'sm', variant: 'ghost', iconRight: 'arrowRight', attrs: { 'data-fix': 'area', 'data-area': fx.area }, onClick: () => { select(fx.area, false); el.scrollIntoView({ block: 'start' }); } });
        case 'tweak': {
          const t = ctx.byId.get(fx.id);
          if (!t) return null;
          return button({ label: lbl, size: 'sm', variant: 'secondary', iconRight: 'arrowRight', attrs: { 'data-fix': 'tweak', 'data-tweak': fx.id, title: t.name }, onClick: () => ctx.navigate(t.category === 'cleanup' || t.category === 'repair' ? 'cleanup' : 'tweaks', t.category === 'cleanup' || t.category === 'repair' ? {} : { query: t.name }) });
        }
        case 'open':
          return button({ label: lbl, size: 'sm', variant: 'secondary', icon: 'external', attrs: { 'data-fix': 'open', 'data-target': fx.target }, onClick: () => openTarget(fx.target, lbl) });
        case 'reboot':
          return button({ label: lbl, size: 'sm', variant: 'secondary', icon: 'restart', attrs: { 'data-fix': 'reboot' }, onClick: () => reboot() });
        case 'steps': {
          const key = (host && host.dataset.key ? host.dataset.key : '') + '|' + (fx.title || lbl);
          const b = button({ label: lbl, size: 'sm', variant: 'ghost', icon: 'log', attrs: { 'data-fix': 'steps', 'aria-expanded': String(openSteps.has(key)) } });
          b.addEventListener('click', () => {
            const box = host && host.querySelector('.dr-steps[data-key="' + CSS.escape(key) + '"]');
            const now = b.getAttribute('aria-expanded') !== 'true';
            b.setAttribute('aria-expanded', String(now));
            if (now) openSteps.add(key); else openSteps.delete(key);
            if (box) box.hidden = !now;
          });
          if (host) {
            const box = h('div', { class: 'dr-steps', 'data-key': key, hidden: !openSteps.has(key) },
              h('div', { class: 'dr-steps-title', text: fx.title || lbl }),
              fx.note ? h('p', { class: 'dr-steps-note', text: fx.note }) : null,
              h('ol', {}, (fx.steps || []).map(s => h('li', { text: s }))),
              fx.url ? h('a', { class: 'btn btn-secondary btn-sm', href: fx.url, target: '_blank', rel: 'noopener noreferrer' }, icon('external', 15), h('span', { class: 'btn-label', text: 'Offizielle Seite öffnen' })) : null);
            host.appendChild(box);
          }
          return b;
        }
        default: return null;
      }
    }

    function findingRow(f, areaId) {
      const row = h('article', { class: 'dr-finding is-' + f.severity, 'data-finding': f.id, 'data-severity': f.severity, dataset: { key: areaId + ':' + f.id } },
        h('span', { class: 'dr-f-icon' }, icon(SEV_ICON[f.severity] || 'info', 17)),
        h('div', { class: 'dr-f-text' }, h('strong', { text: f.title }), f.detail ? h('p', { text: f.detail }) : null));
      const acts = h('div', { class: 'dr-f-actions' });
      const body = row.querySelector('.dr-f-text');
      for (const fx of f.fixes || []) { const c = fixControl(fx, body); if (c) acts.appendChild(c); }
      if (acts.children.length) body.insertBefore(acts, body.querySelector('.dr-steps'));
      return row;
    }

    async function openTarget(target, label) {
      try {
        const r = await request('POST', '/api/doctor/open', { target });
        if (r && r.simulated) toast({ type: 'info', title: 'Testmodus', text: '„' + label + '“ würde jetzt geöffnet.' });
      } catch (e) { toast({ type: 'error', title: 'Konnte nicht geöffnet werden', text: e.message }); }
    }

    async function reboot() {
      const ok = await confirmDialog({ title: 'PC jetzt neu starten?', icon: 'restart', text: 'Speichere vorher alles, was offen ist. Windows startet 10 Sekunden nach dem Bestätigen neu.' + (ctx.mode.simulate ? ' Im Testmodus wird der Neustart nur protokolliert.' : ''), confirmLabel: 'Jetzt neu starten' });
      if (ok) await ctx.runJob('reboot', {}, {});
    }

    // ---------------------------------------------------------------- panel
    function renderPanel() {
      clear(panel);
      panel.setAttribute('aria-labelledby', 'dr-tab-' + tab);
      panel.dataset.area = tab;
      if (!cache.report) { renderEmpty(); return; }
      if (tab === 'overview') { renderOverview(); return; }
      const a = areaOf(tab);
      if (!a) { panel.appendChild(emptyState({ icon: 'info', title: 'Keine Daten', text: 'Für diesen Bereich gibt es noch keinen Befund.' })); return; }
      const m = areaMeta(tab);
      const headActions = h('div', { class: 'dr-area-actions' });
      if (tab === 'space') headActions.appendChild(spaceButton());
      if (tab === 'velox') headActions.appendChild(button({ label: 'Erneut prüfen', icon: 'refresh', size: 'sm', variant: 'ghost', attrs: { 'data-testid': 'doctor-velox-recheck' }, onClick: () => scan(true, { only: 'velox' }) }));
      panel.appendChild(h('header', { class: 'dr-area-head' },
        h('span', { class: 'dr-area-icon' }, icon(m.icon, 20)),
        h('div', { class: 'dr-area-titles' }, h('h2', { class: 'dr-area-title', text: m.title }), h('p', { class: 'dr-area-sum', text: a.summary || '' })),
        gradeChip(a.grade), headActions));
      const list = (a.findings || []).filter(f => f.severity !== 'good');
      if (list.length) panel.appendChild(h('section', { class: 'card dr-findings', 'aria-label': 'Befunde' }, list.map(f => findingRow(f, tab))));
      else if (a.grade === 'good') panel.appendChild(h('div', { class: 'card dr-allgood' }, icon('checkCircle', 18), h('span', { text: 'Hier ist alles in Ordnung.' })));
      const d = a.data || {};
      const render = { disks: renderDisks, space: renderSpace, crashes: renderCrashes, drivers: renderDrivers, startup: renderStartup, security: renderSecurity, battery: renderBattery, velox: renderVelox }[tab];
      if (render) render(d, a);
    }

    function renderEmpty() {
      if (scanning) {
        panel.appendChild(h('div', { class: 'dr-skel-grid' }, Array.from({ length: 6 }, () => h('div', { class: 'card dr-skel' }, skeleton(3)))));
        return;
      }
      panel.appendChild(h('div', { class: 'card' }, emptyState({ icon: 'hz', title: 'Noch kein Befund', text: 'Der PC-Doktor liest Laufwerke, Abstürze, Treiber, Start, Sicherheit und Akku aus – das dauert meist 10 bis 40 Sekunden.', action: button({ label: 'Jetzt untersuchen', icon: 'search', variant: 'secondary', size: 'sm', onClick: () => scan(true) }) })));
    }

    function renderOverview() {
      const r = cache.report;
      const top = r.top || [];
      const topBox = h('section', { class: 'card dr-top', 'aria-label': 'Das solltest du zuerst machen', 'data-testid': 'doctor-top' });
      topBox.appendChild(h('div', { class: 'dr-sec-head' }, h('h3', { class: 'section-title', text: 'Das solltest du zuerst machen' }), h('p', { class: 'section-desc', text: top.length ? 'Die wichtigsten Punkte, das dringendste zuerst.' : '' })));
      if (!top.length) topBox.appendChild(h('div', { class: 'dr-allgood' }, icon('checkCircle', 18), h('span', { text: 'Nichts Dringendes – dein PC ist in gutem Zustand.' })));
      top.forEach((t, i) => {
        const row = findingRow(t, t.area);
        row.classList.add('dr-top-item');
        row.insertBefore(h('span', { class: 'dr-top-num', text: String(i + 1) }), row.firstChild);
        const txt = row.querySelector('.dr-f-text');
        txt.insertBefore(h('button', { class: 'dr-top-area', type: 'button', text: t.areaTitle || areaMeta(t.area).title, onclick: () => select(t.area, false) }), txt.firstChild);
        topBox.appendChild(row);
      });
      const grid = h('div', { class: 'dr-area-grid', 'data-testid': 'doctor-areas' });
      for (const m of AREAS.slice(1)) {
        const a = areaOf(m.id);
        const g = a ? a.grade : 'unknown';
        const card = h('button', { class: 'card clickable dr-area-card is-' + g, type: 'button', 'data-area': m.id },
          h('div', { class: 'dr-ac-top' }, h('span', { class: 'dr-ac-icon' }, icon(m.icon, 18)), gradeChip(g, true)),
          h('div', { class: 'dr-ac-title', text: m.title }),
          h('div', { class: 'dr-ac-sum', text: a ? a.summary : '' }));
        card.addEventListener('click', () => select(m.id, false));
        grid.appendChild(card);
      }
      append(panel, topBox, h('div', { class: 'dr-sec-head' }, h('h3', { class: 'section-title', text: 'Alle Bereiche' })), grid);
      staggerIn(grid, '.dr-area-card');
    }

    // ---------------------------------------------------------------- areas
    function meter(label, value, max, text, state) {
      const fill = h('div', { class: 'pbar-fill' });
      const bar = h('div', { class: 'pbar dr-meter' + (state ? ' is-' + state : ''), role: 'meter', 'aria-label': label, 'aria-valuemin': '0', 'aria-valuemax': String(max), 'aria-valuenow': String(value || 0) }, fill);
      requestAnimationFrame(() => setBar(fill, max ? (value || 0) / max : 0, 0));
      return h('div', { class: 'dr-meter-row' }, h('div', { class: 'dr-meter-label' }, h('span', { text: label }), h('span', { class: 'dr-num', text })), bar);
    }
    function stat(label, value, extra) { return h('div', { class: 'dr-stat' }, h('span', { class: 'dr-stat-label', text: label }), h('span', { class: 'dr-stat-value dr-num', text: value }), extra ? h('span', { class: 'dr-stat-extra', text: extra }) : null); }
    function section(title, desc, ...kids) { return h('section', { class: 'dr-section' }, h('div', { class: 'dr-sec-head' }, h('h3', { class: 'section-title', text: title }), desc ? h('p', { class: 'section-desc', text: desc }) : null), ...kids); }

    function renderDisks(d) {
      const cards = h('div', { class: 'dr-disk-grid' });
      for (const k of d.disks || []) {
        const st = k.state || 'good';
        const tempState = k.temperature >= (k.media === 'hdd' ? 55 : 80) ? 'bad' : k.temperature >= (k.media === 'hdd' ? 50 : 70) ? 'warn' : '';
        cards.appendChild(h('article', { class: 'card dr-disk is-' + st, 'data-disk': k.model },
          h('div', { class: 'dr-disk-head' }, icon('drive', 18), h('div', { class: 'dr-disk-name' }, h('strong', { text: k.model, title: k.model }), h('span', { class: 'muted', text: [k.kind, k.sizeGB ? fmtNumber(k.sizeGB) + ' GB' : null, k.system ? 'Windows-Laufwerk' : null].filter(Boolean).join(' · ') })),
            h('span', { class: 'dr-state is-' + (st === 'good' ? 'ok' : st) }, icon(st === 'good' ? 'checkCircle' : SEV_ICON[st] || 'info', 13), h('span', { text: k.healthText }))),
          k.hasRel && k.media !== 'hdd' && k.wear !== null && k.wear !== undefined ? meter('Verschleiß', k.wear, 100, k.wear + ' %', k.wear >= 90 ? 'bad' : k.wear >= 70 ? 'warn' : '') : null,
          h('div', { class: 'dr-stats' },
            stat('Temperatur', k.temperature ? k.temperature + ' °C' : '–', k.temperatureMax ? 'max. ' + k.temperatureMax + ' °C' : null),
            stat('Betriebsstunden', k.powerOnHours !== null && k.powerOnHours !== undefined ? fmtNumber(k.powerOnHours) : '–', k.powerOnHours ? '≈ ' + fmtNumber(k.powerOnHours / 24 / 365, 1) + ' Jahre an' : null),
            stat('Lesefehler', k.hasRel ? String(k.readErrors + k.writeErrors) : '–', k.hasRel ? (k.readErrors + k.writeErrors ? 'nicht behebbar' : 'keine') : 'braucht Adminrechte')),
          tempState ? h('p', { class: 'dr-disk-note is-' + tempState, text: 'Wird heiß – mehr Luftstrom oder ein Kühlkörper hilft.' }) : null));
      }
      if (!cards.children.length) cards.appendChild(h('p', { class: 'muted', text: 'Keine Laufwerke gelesen.' }));
      const vols = h('div', { class: 'card dr-vols' });
      for (const v of d.volumes || []) {
        vols.appendChild(h('div', { class: 'dr-vol', 'data-volume': v.letter },
          h('span', { class: 'dr-vol-letter dr-num', text: v.letter + ':' }),
          h('div', { class: 'dr-vol-bar' }, meter(v.system ? 'Windows-Laufwerk' : 'Laufwerk ' + v.letter + ':', v.usedPct, 100, gb(v.freeGB) + ' frei von ' + gb(v.sizeGB), v.state === 'good' ? '' : v.state))));
      }
      append(panel,
        section('Laufwerke', 'Zustand, Verschleiß und Temperatur, wie die Laufwerke sie selbst melden.', cards),
        section('Freier Platz', d.trim === 'on' ? 'TRIM ist an – SSDs bleiben schnell.' : d.trim === 'off' ? 'TRIM ist aus.' : '', vols));
    }

    // ---------------------------------------------------------------- space
    function spaceButton() {
      return button({ label: cache.space ? 'Neu analysieren' : 'Jetzt analysieren', icon: 'search', size: 'sm', variant: cache.space ? 'ghost' : 'secondary', disabled: spacing || scanning, attrs: { 'data-testid': 'doctor-space-run', title: 'Misst bis zu 25 Sekunden lang, welche Ordner wie viel Platz brauchen – liest nur.' }, onClick: () => analyzeSpace() });
    }
    const spaceProg = h('div', { class: 'dr-prog', hidden: true, role: 'status', 'data-testid': 'doctor-space-progress' });
    function renderSpace() {
      const sp = cache.space;
      panel.appendChild(spaceProg);
      if (!sp) {
        if (!spacing) panel.appendChild(h('div', { class: 'card' }, emptyState({ icon: 'layers', title: 'Wohin ist der Speicher verschwunden?', text: 'Die Speicher-Analyse misst bis zu 25 Sekunden lang die größten Ordner und Dateien deines Windows-Laufwerks und zeigt, was die Reinigung sicher leeren kann. Verknüpfte Ordner (Junctions) werden nie verfolgt.', action: spaceButton() })));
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
      const hasFinding = ((areaOf('space') || {}).findings || []).some(f => f.id === 'space-cleanable');
      const cleanCard = cb.bytes > 0 && !hasFinding ? h('div', { class: 'card dr-clean-card' },
        h('div', { class: 'dr-clean-text' }, h('strong', { class: 'dr-num', text: fmtBytes(cb.bytes) }), h('span', { text: ' kann die Reinigung sicher freigeben – ' + cb.items.slice(0, 3).map(i => i.name).join(', ') + (cb.items.length > 3 ? ' und mehr' : '') + '.' })),
        button({ label: 'In „Aufräumen“ bereinigen', size: 'sm', variant: 'secondary', iconRight: 'arrowRight', attrs: { 'data-fix': 'page', 'data-page': 'cleanup' }, onClick: () => ctx.navigate('cleanup') })) : null;
      // breadcrumb
      const crumbs = h('nav', { class: 'dr-crumbs', 'aria-label': 'Ordnerpfad' });
      path.forEach((n, i) => {
        if (i) crumbs.appendChild(h('span', { class: 'dr-crumb-sep', 'aria-hidden': 'true' }, icon('chevronRight', 12)));
        const last = i === path.length - 1;
        crumbs.appendChild(h('button', { class: 'dr-crumb', type: 'button', disabled: last, 'aria-current': last ? 'location' : null, text: i === 0 ? n.name : n.name, onclick: () => { cache.node = i === 0 ? null : n.path; renderPanel(); } }));
      });
      // items of this node (+ the unreadable rest at the root)
      const items = (node.children || []).map(c => Object.assign({}, c, { value: c.bytes }));
      if (node === sp.tree && sp.unreadBytes > sp.usedBytes * 0.01) items.push({ name: 'System & nicht lesbar', path: '', bytes: sp.unreadBytes, value: sp.unreadBytes, kind: 'unread', cleanup: [], note: 'restore' });
      const total = items.reduce((s, i) => s + i.value, 0) || 1;
      const map = h('div', { class: 'dr-treemap', role: 'group', 'aria-label': 'Speicher-Karte von ' + node.name, 'data-testid': 'doctor-treemap' });
      const rects = squarify(items, 100, 100);
      rects.forEach((r, ri) => {
        const it = r.item;
        const canDrill = it.kind === 'dir' && (it.children || []).length > 0;
        const small = r.w * r.h < 40;
        const box = h(canDrill ? 'button' : 'div', { class: ['dr-tm-box', 'is-' + (it.kind || 'dir'), 'tone-' + (ri % 3), (it.cleanup || []).length ? 'is-clean' : null, small ? 'is-small' : null], type: canDrill ? 'button' : null, title: it.name + ' – ' + fmtBytes(it.bytes), 'data-path': it.path || '' },
          small ? null : h('span', { class: 'dr-tm-name', text: it.name }),
          small ? null : h('span', { class: 'dr-tm-size dr-num', text: fmtBytes(it.bytes) }));
        box.style.left = r.x + '%'; box.style.top = r.y + '%'; box.style.width = r.w + '%'; box.style.height = r.h + '%';
        if (canDrill) box.addEventListener('click', () => { cache.node = it.path; renderPanel(); });
        map.appendChild(box);
      });
      // list with bars (also the accessible version of the map)
      const rows = h('div', { class: 'dr-space-list', 'data-testid': 'doctor-space-list' });
      for (const it of items.slice().sort((a, b) => b.value - a.value)) {
        const fill = h('div', { class: 'pbar-fill' });
        const canDrill = it.kind === 'dir' && (it.children || []).length > 0;
        const name = canDrill ? h('button', { class: 'dr-sl-name is-link', type: 'button', text: it.name, onclick: () => { cache.node = it.path; renderPanel(); } }) : h('span', { class: 'dr-sl-name', text: it.name });
        const note = SPACE_NOTES[it.note] || '';
        const nf = NOTE_FIX[it.note];
        const acts = h('div', { class: 'dr-sl-actions' });
        if ((it.cleanup || []).length) acts.appendChild(button({ label: 'In „Aufräumen“ bereinigen', size: 'sm', variant: 'secondary', iconRight: 'arrowRight', attrs: { 'data-fix': 'page', 'data-page': 'cleanup', title: it.cleanup.map(c => c.name).join(', ') }, onClick: () => ctx.navigate('cleanup') }));
        if (nf) { const c = fixControl(nf, null); if (c) acts.appendChild(c); }
        rows.appendChild(h('div', { class: 'dr-sl-row is-' + (it.kind || 'dir') + ((it.cleanup || []).length ? ' is-clean' : ''), 'data-path': it.path || '' },
          h('div', { class: 'dr-sl-top' }, name, h('span', { class: 'grow' }), h('span', { class: 'dr-num dr-sl-size', text: fmtBytes(it.bytes) }), h('span', { class: 'dr-num dr-sl-pct', text: fmtNumber(it.value / total * 100, 1) + ' %' })),
          h('div', { class: 'pbar dr-sl-bar' }, fill),
          note || (it.cleanup || []).length ? h('p', { class: 'dr-sl-note', text: note || ('Die Reinigung kennt diesen Ordner: ' + it.cleanup.map(c => c.name).join(', ') + '.') }) : null,
          acts.children.length ? acts : null));
        requestAnimationFrame(() => setBar(fill, it.value / total, 0));
      }
      const files = (sp.topFiles || []).slice(0, 10);
      const fileList = files.length ? section('Größte Dateien', 'Oft vergessene Archive, Videos oder alte Installer.', h('div', { class: 'card dr-files' }, files.map(f => h('div', { class: 'dr-file' }, icon('file', 14), h('span', { class: 'dr-file-path', text: f.path, title: f.path }), h('span', { class: 'dr-num', text: fmtBytes(f.bytes) }))))) : null;
      append(panel, info, cleanCard, section('Speicher-Karte', 'Klick auf einen Ordner, um hineinzuschauen. Grün umrandet: kann die Reinigung leeren.', crumbs, map, rows), fileList);
    }

    // ---------------------------------------------------------------- crashes
    function renderCrashes(d) {
      const bs = d.bsods || [];
      const list = h('div', { class: 'card dr-list' });
      for (const b of bs) {
        const key = 'bsod|' + b.time;
        const det = h('div', { class: 'dr-bsod-detail', hidden: !openSteps.has(key) },
          h('p', { text: b.text }),
          (b.causes || []).length ? h('ul', { class: 'dr-causes' }, b.causes.map(c => h('li', {}, h('strong', { text: c.title + ': ' }), h('span', { text: c.text + ' ' }), h('span', { class: 'muted', text: c.action })))) : null);
        const headBtn = h('button', { class: 'dr-bsod-head', type: 'button', 'aria-expanded': String(openSteps.has(key)) },
          h('span', { class: 'dr-num dr-date', text: fmtDe(b.time) }),
          h('span', { class: 'dr-code dr-num', text: b.code }),
          h('span', { class: 'dr-bsod-title' }, h('strong', { text: b.title }), b.name ? h('span', { class: 'muted dr-num', text: b.name }) : null),
          icon('chevronDown', 15, 'dr-chev'));
        headBtn.addEventListener('click', () => { const now = det.hidden; det.hidden = !now; headBtn.setAttribute('aria-expanded', String(now)); if (now) openSteps.add(key); else openSteps.delete(key); });
        list.appendChild(h('article', { class: 'dr-bsod', 'data-code': b.code }, headBtn, det));
      }
      if (!bs.length) list.appendChild(h('div', { class: 'dr-allgood' }, icon('checkCircle', 18), h('span', { text: 'Kein Bluescreen in den letzten ' + d.days + ' Tagen.' })));
      const wg = (d.whea && d.whea.groups) || [];
      const maxW = Math.max(1, ...wg.map(x => x.count));
      const whea = h('div', { class: 'card dr-list' }, wg.length ? wg.map(x => {
        const fill = h('div', { class: 'pbar-fill' });
        requestAnimationFrame(() => setBar(fill, x.count / maxW, 0));
        return h('div', { class: 'dr-whea', 'data-whea': x.id },
          h('div', { class: 'dr-sl-top' }, h('strong', { text: x.title }), h('span', { class: 'muted dr-num', text: ' Ereignis ' + x.id }), h('span', { class: 'grow' }), h('span', { class: 'dr-num', text: x.count + '×' })),
          h('div', { class: 'pbar dr-sl-bar' }, fill), h('p', { class: 'dr-sl-note', text: x.text }));
      }) : h('div', { class: 'dr-allgood' }, icon('checkCircle', 18), h('span', { text: 'Keine Hardware-Fehler (WHEA) gemeldet.' })));
      const apps = h('div', { class: 'card dr-table-card' });
      if ((d.apps || []).length) {
        apps.appendChild(h('table', { class: 'dr-table' },
          h('thead', {}, h('tr', {}, h('th', { text: 'Programm' }), h('th', { text: 'Abstürze' }), h('th', { text: 'Zuletzt' }), h('th', { text: 'Modul' }))),
          h('tbody', {}, d.apps.map(a => h('tr', { 'data-app': a.app }, h('td', { text: a.app }), h('td', { class: 'dr-num', text: String(a.count) + (a.hangs ? ' (' + a.hangs + '× hängen)' : '') }), h('td', { class: 'dr-num', text: fmtDe(a.last) }), h('td', { class: 'dr-num muted', text: a.module || '–' }))))));
      } else apps.appendChild(h('div', { class: 'dr-allgood' }, icon('checkCircle', 18), h('span', { text: 'Keine Programme abgestürzt.' })));
      const p = d.power || {};
      const dumps = d.dumps || {};
      append(panel,
        h('div', { class: 'dr-stats dr-stats-row' }, stat('Bluescreens', String(bs.length), 'in ' + d.days + ' Tagen'), stat('Plötzlich aus', String(p.count || 0), p.last ? 'zuletzt ' + fmtDe(p.last) : null), stat('WHEA-Fehler', String((d.whea || {}).total || 0), null), stat('Absturz-Abbilder', dumps.readable === false ? '–' : String(dumps.count || 0), dumps.memoryDumpMB ? 'plus MEMORY.DMP ' + fmtNumber(dumps.memoryDumpMB) + ' MB' : null)),
        section('Bluescreens', 'Klick auf einen Eintrag: was der Stoppcode bedeutet und was meistens dahintersteckt.', list),
        section('Hardware-Fehler (WHEA)', 'Fehler, die Prozessor, Speicher oder PCIe selbst melden – oft instabiler RAM oder eine Übertaktung.', whea),
        section('Abgestürzte Programme', 'Aus der Zuverlässigkeitsüberwachung von Windows, letzte ' + d.days + ' Tage.', apps));
    }

    // ---------------------------------------------------------------- drivers
    function renderDrivers(d) {
      const gpus = h('div', { class: 'dr-gpu-grid' }, (d.gpus || []).map(g => h('article', { class: 'card dr-gpu', 'data-gpu': g.name },
        h('div', { class: 'dr-disk-head' }, icon('gpu', 18), h('div', { class: 'dr-disk-name' }, h('strong', { text: g.name }), h('span', { class: 'muted', text: g.integrated ? 'Im Prozessor eingebaut' : 'Grafikkarte' }))),
        h('div', { class: 'dr-stats' }, stat('Treiber', g.vendorVersion || g.version || '–', g.vendorVersion ? g.version : null), stat('Vom', fmtDe(g.date), g.ageDays !== null && g.ageDays !== undefined ? (g.ageDays >= 365 ? 'über ' + Math.floor(g.ageDays / 365) + ' Jahr' + (g.ageDays >= 730 ? 'e' : '') + ' alt' : 'vor ' + g.ageDays + ' Tagen') : null)),
        g.link && !g.integrated ? h('a', { class: 'btn btn-secondary btn-sm', href: g.link.url, target: '_blank', rel: 'noopener noreferrer', 'data-fix': 'url' }, icon('external', 15), h('span', { class: 'btn-label', text: g.link.label })) : null)));
      const ddu = d.ddu || {};
      const dduBox = h('details', { class: 'card dr-ddu', 'data-testid': 'doctor-ddu' },
        h('summary', {}, icon('wrench', 16), h('span', { text: 'Grafiktreiber sauber neu installieren (DDU)' })),
        h('div', { class: 'dr-ddu-body' },
          h('p', { text: ddu.note || '' }),
          h('ol', { class: 'dr-ol' }, (ddu.steps || []).map(s => h('li', { text: s }))),
          h('p', { class: 'muted', text: (ddu.name || 'DDU') + ' – ' + (ddu.license || '') + '. VELOX lädt nichts herunter.' }),
          ddu.url ? h('a', { class: 'btn btn-secondary btn-sm', href: ddu.url, target: '_blank', rel: 'noopener noreferrer' }, icon('external', 15), h('span', { class: 'btn-label', text: 'Offizielle DDU-Seite' })) : null));
      const probs = h('div', { class: 'card dr-list' }, (d.problems || []).length ? d.problems.map(p => h('div', { class: 'dr-dev is-' + p.severity, 'data-code': String(p.code) },
        h('span', { class: 'dr-f-icon' }, icon(p.severity === 'warn' ? 'warn' : 'info', 16)),
        h('div', { class: 'dr-f-text' }, h('strong', { text: p.name }), h('p', {}, h('span', { class: 'dr-num', text: 'Code ' + p.code + ' · ' }), h('span', { text: p.title + ' – ' + p.text }))))) : h('div', { class: 'dr-allgood' }, icon('checkCircle', 18), h('span', { text: 'Alle Geräte laufen ohne Fehler.' })));
      const kindName = { net: 'Netzwerk', chipset: 'Chipsatz', audio: 'Sound' };
      const drv = h('div', { class: 'card dr-table-card' }, (d.drivers || []).length ? h('table', { class: 'dr-table' },
        h('thead', {}, h('tr', {}, h('th', { text: 'Gerät' }), h('th', { text: 'Art' }), h('th', { text: 'Version' }), h('th', { text: 'Datum' }))),
        h('tbody', {}, d.drivers.map(x => h('tr', {}, h('td', { text: x.name }), h('td', { text: kindName[x.kind] || x.kind }), h('td', { class: 'dr-num', text: x.version }), h('td', { class: 'dr-num' }, h('span', { text: fmtDe(x.date) }), x.old ? badge('alt', 'neutral') : null))))) : h('p', { class: 'muted pad-16', text: 'Keine weiteren Treiber gelesen.' }));
      append(panel, section('Grafik', 'Version im Format des Herstellers (bei NVIDIA z. B. 566.36) und das Datum des Treibers.', gpus, dduBox),
        section('Geräte mit Problem', 'Was der Geräte-Manager meldet, in einfachen Worten.', probs),
        section('Weitere Treiber', 'Netzwerk, Chipsatz und Sound – alte Windows-Standardtreiber sind hier nicht aufgeführt.', drv));
    }

    // ---------------------------------------------------------------- startup
    function renderStartup(d) {
      const boots = (d.boots || []).slice().reverse();
      const max = Math.max(1, ...boots.map(b => b.bootSec || b.mainSec));
      const chart = h('div', { class: 'dr-bars', role: 'img', 'aria-label': 'Startzeiten der letzten ' + boots.length + ' Starts', 'data-testid': 'doctor-boot-chart' });
      for (const b of boots) {
        const col = h('div', { class: 'dr-bar-col', title: fmtDe(b.time) + ': ' + sec(b.mainSec) + ' bis zum Desktop, ' + sec(b.bootSec) + ' bis alles geladen ist' });
        const post = h('span', { class: 'dr-bar is-post' }); const main = h('span', { class: 'dr-bar is-main' });
        post.style.height = (Math.max(0, (b.bootSec || b.mainSec) - b.mainSec) / max * 100) + '%';
        main.style.height = (b.mainSec / max * 100) + '%';
        col.append(h('span', { class: 'dr-bar-val dr-num', text: sec(b.mainSec) }), h('span', { class: 'dr-bar-stack' }, post, main), h('span', { class: 'dr-bar-date dr-num', text: fmtDe(b.time).slice(0, 5) }));
        chart.appendChild(col);
      }
      const legend = h('p', { class: 'dr-legend muted' }, h('i', { class: 'dr-key is-main' }), ' bis zum Desktop ', h('i', { class: 'dr-key is-post' }), ' bis alles im Hintergrund geladen ist');
      const kind = { app: 'Programm', driver: 'Treiber', service: 'Dienst', device: 'Gerät', other: 'Sonstiges' };
      const slow = h('div', { class: 'card dr-list' }, (d.slow || []).length ? d.slow.map(s => h('div', { class: 'dr-slow' }, h('strong', { text: s.name }), h('span', { class: 'muted', text: kind[s.kind] || '' }), h('span', { class: 'grow' }), h('span', { class: 'dr-num', text: 'bis +' + sec(s.maxSec) }), h('span', { class: 'dr-num muted', text: s.count + '×' }))) : h('div', { class: 'dr-allgood' }, icon('checkCircle', 18), h('span', { text: 'Nichts hat den Start auffällig gebremst.' })));
      const up = d.uptimeHours;
      append(panel,
        h('div', { class: 'dr-stats dr-stats-row' },
          stat('Start im Schnitt', sec(d.avgSec), d.trend === 'slower' ? 'wird langsamer' : d.trend === 'faster' ? 'wird schneller' : d.trend === 'same' ? 'gleichbleibend' : null),
          stat('Läuft seit', up === null || up === undefined ? '–' : up >= 48 ? Math.floor(up / 24) + ' Tagen' : Math.round(up) + ' h', d.fastStartup ? 'Schnellstart an' : d.fastStartup === false ? 'Schnellstart aus' : null),
          stat('Neustart', d.pending && d.pending.any ? 'ausstehend' : 'nicht nötig', d.pending && d.pending.files && !d.pending.any ? 'ein Programm wartet' : null),
          stat('Autostart', d.startupCount === null || d.startupCount === undefined ? '–' : String(d.startupCount), 'Programme')),
        boots.length ? section('Startzeiten', 'Die letzten Starts, der neueste rechts. Gemessen von Windows selbst.', h('div', { class: 'card dr-chart-card' }, chart, legend)) : null,
        section('Bremst den Start', 'Was Windows beim Start als langsam gemeldet hat (letzte 90 Tage).', slow),
        h('div', { class: 'dr-inline-actions' }, button({ label: 'Autostart verwalten', size: 'sm', variant: 'secondary', iconRight: 'arrowRight', onClick: () => ctx.navigate('apps', { tab: 'startup' }) })));
    }

    // ---------------------------------------------------------------- security
    function renderSecurity(d) {
      const w = d.windows || {};
      const wcard = h('div', { class: 'card dr-win' },
        h('div', { class: 'dr-disk-head' }, icon('windows', 18), h('div', { class: 'dr-disk-name' }, h('strong', { text: w.name || 'Windows' }), h('span', { class: 'muted dr-num', text: 'Build ' + (w.build || '?') + (w.ubr ? '.' + w.ubr : '') + (w.edition ? ' · ' + w.edition : '') }))),
        h('div', { class: 'dr-stats' }, stat('Sicherheitsupdates', w.newer ? 'aktuell' : w.supported === false ? 'keine mehr' : w.end ? 'bis ' + fmtDe(w.end) : 'unbekannt', w.supported && w.daysLeft !== null && w.daysLeft !== undefined ? 'noch ' + fmtNumber(w.daysLeft) + ' Tage' : w.supported === false && w.end ? 'seit ' + fmtDe(w.end) : null)));
      const list = h('div', { class: 'card dr-checks', 'data-testid': 'doctor-checks' });
      for (const c of d.checks || []) {
        const row = h('div', { class: 'dr-check is-' + c.state, 'data-check': c.id, dataset: { key: 'sec:' + c.id } },
          h('span', { class: 'dr-state is-' + c.state }, icon(STATE_ICON[c.state] || 'info', 13), h('span', { text: STATE_WORD[c.state] || c.state })),
          h('div', { class: 'dr-f-text' }, h('div', { class: 'dr-check-top' }, h('strong', { text: c.label }), h('span', { class: 'dr-num muted', text: c.value })), h('p', { text: c.detail })));
        const acts = h('div', { class: 'dr-f-actions' });
        const body = row.querySelector('.dr-f-text');
        if (c.state !== 'ok') for (const fx of c.fixes || []) { const x = fixControl(fx, body); if (x) acts.appendChild(x); }
        if (acts.children.length) body.insertBefore(acts, body.querySelector('.dr-steps'));
        list.appendChild(row);
      }
      append(panel, wcard, section('Schutz', 'Der PC-Doktor schaltet nichts ab und nichts an – er zeigt nur, wo du selbst nachschauen solltest.', list));
    }

    // ---------------------------------------------------------------- battery
    function renderBattery(d) {
      if (!d.present) { panel.appendChild(h('div', { class: 'card' }, emptyState({ icon: 'battery', title: 'Kein Akku', text: d.formFactor === 'laptop' ? 'Windows meldet keinen Akku.' : 'Das ist ein Desktop-PC – hier gibt es nichts zu prüfen.' }))); return; }
      const rep = d.report || {};
      const b = (rep.batteries || [])[0];
      if (!b) { panel.appendChild(h('p', { class: 'muted', text: 'Der Akkubericht von Windows hatte keine Werte.' })); return; }
      const des = (b.designMWh || 0) / 1000; const full = (b.fullMWh || 0) / 1000;
      const wear = b.wearPct || 0;
      const card = h('div', { class: 'card dr-battery', 'data-testid': 'doctor-battery' },
        meter('Kapazität heute', full, des || 1, fmtNumber(full) + ' von ' + fmtNumber(des) + ' Wh', wear >= 40 ? 'bad' : wear >= 20 ? 'warn' : ''),
        h('div', { class: 'dr-stats' },
          stat('Verschleiß', fmtNumber(wear) + ' %', wear >= 40 ? 'Tausch lohnt sich' : wear >= 20 ? 'merkbar kürzer' : 'noch gut'),
          stat('Ladezyklen', b.cycles ? fmtNumber(b.cycles) : 'nicht gemeldet', null),
          stat('Laufzeit voll geladen', rep.runtimeSec ? Math.floor(rep.runtimeSec / 3600) + ':' + String(Math.round(rep.runtimeSec % 3600 / 60)).padStart(2, '0') + ' h' : '–', rep.runtimeDesignSec ? 'neu: ' + Math.floor(rep.runtimeDesignSec / 3600) + ':' + String(Math.round(rep.runtimeDesignSec % 3600 / 60)).padStart(2, '0') + ' h' : 'Schätzung von Windows'),
          stat('Zelltyp', b.chemistry || '–', null)));
      const hist = rep.history || [];
      let chart = null;
      if (hist.length > 1) {
        chart = h('div', { class: 'dr-bars is-thin', role: 'img', 'aria-label': 'Kapazität im Verlauf' });
        const top = Math.max(...hist.map(x => x.designMWh));
        for (const x of hist) {
          const col = h('div', { class: 'dr-bar-col', title: fmtDe(x.date) + ': ' + fmtNumber(x.fullMWh / 1000) + ' Wh' });
          const bar = h('span', { class: 'dr-bar is-main' });
          bar.style.height = (x.fullMWh / top * 100) + '%';
          col.append(h('span', { class: 'dr-bar-val dr-num', text: fmtNumber(x.fullMWh / 1000) }), h('span', { class: 'dr-bar-stack' }, bar), h('span', { class: 'dr-bar-date dr-num', text: fmtDe(x.date).slice(3) }));
          chart.appendChild(col);
        }
      }
      append(panel, card, chart ? section('Verlauf', 'Wie viel der Akku voll geladen fasste, Monat für Monat (Wh).', h('div', { class: 'card dr-chart-card' }, chart)) : null);
    }

    // ---------------------------------------------------------------- VELOX update
    function renderVelox(d) {
      const card = h('div', { class: 'card dr-velox', 'data-testid': 'doctor-velox' },
        h('div', { class: 'dr-stats' }, stat('Installiert', d.local || '–', null), stat('Neueste', d.latest || '–', d.checked ? 'geprüft ' + fmtWhen(d.checked) : null)),
        d.error ? h('p', { class: 'muted', text: d.error }) : null,
        d.newer ? h('div', { class: 'dr-inline-actions' }, h('a', { class: 'btn btn-secondary', href: d.downloadUrl, target: '_blank', rel: 'noopener noreferrer', 'data-testid': 'doctor-velox-download' }, icon('download', 16), h('span', { class: 'btn-label', text: 'Setup herunterladen' })), h('span', { class: 'muted', text: 'Danach VeloxSetup.exe starten und „Aktualisieren“ wählen.' })) : null,
        h('p', { class: 'muted dr-velox-note', text: 'VELOX installiert nichts von selbst. Der Check fragt nur die Versionsnummer bei GitHub ab – ohne Daten über deinen PC.' }));
      panel.appendChild(card);
    }

    // ---------------------------------------------------------------- actions
    async function scan(manual, params) {
      if (scanning) return;
      scanning = true;
      setProgress(true, null);
      renderHero();
      if (!cache.report) renderPanel();
      let job = null;
      try {
        job = await ctx.runJob('doctor-scan', params || {}, { overlay: false, quiet: true, quietBusy: !manual, onUpdate: (j) => { scanJob = j.id; setProgress(true, j); } });
      } finally { scanning = false; scanJob = null; setProgress(false); }
      if (!el.isConnected) return;
      if (job && job.status === 'done' && job.result) {
        cache.report = job.result;
        // the PC-Score card on this page counts the Doktor's grades: re-read it once the backend has left its point
        setTimeout(() => { if (el.isConnected) scoreCard.load(); }, 300);
        if (manual) {
          const c = job.result.counts || {};
          toast({ type: c.bad ? 'warn' : 'ok', title: params && params.only ? 'Update-Check fertig' : 'Untersuchung fertig', text: params && params.only ? (areaOf('velox') || {}).summary : (c.bad ? plural(c.bad, 'Bereich ist kritisch', 'Bereiche sind kritisch') : c.warn ? plural(c.warn, 'Bereich zum Prüfen', 'Bereiche zum Prüfen') : 'Alles gesund.') });
        }
      }
      renderAll();
    }

    async function analyzeSpace() {
      if (spacing) return;
      spacing = true; scanBtn.disabled = true;
      const fill = h('div', { class: 'pbar-fill' });
      const step = h('span', { class: 'dr-prog-step', text: 'Wird vorbereitet …' });
      const pct = h('span', { class: 'dr-prog-pct' });
      let id = null;
      const stop = button({ label: 'Abbrechen', variant: 'ghost', size: 'sm', onClick: () => { stop.disabled = true; if (id) api.cancelJob(id).catch(() => {}); } });
      clear(spaceProg);
      append(spaceProg, h('div', { class: 'dr-prog-row' }, spinner(12), step, h('span', { class: 'grow' }), pct, stop), h('div', { class: 'pbar' }, fill));
      spaceProg.hidden = false;
      if (tab === 'space') renderPanel();
      let job = null;
      try {
        job = await ctx.runJob('doctor-space', { budgetSec: 25 }, { overlay: false, quiet: true, onUpdate: (j) => { id = j.id; const p = Math.round((Number(j.progress) || 0) * 100); pct.textContent = p + ' %'; setBar(fill, p / 100); if (j.step) step.textContent = j.step; } });
      } finally { spacing = false; spaceProg.hidden = true; scanBtn.disabled = scanning; }
      if (!el.isConnected) return;
      if (job && job.status === 'done' && job.result) {
        cache.space = job.result.space; cache.node = null;
        if (job.result.report) cache.report = job.result.report;
        const cb = (cache.space.cleanable || {}).bytes || 0;
        toast({ type: 'ok', title: 'Speicher-Analyse fertig', text: (cache.space.partial ? 'Zeitlimit erreicht – die Größen sind Mindestwerte. ' : '') + (cb ? fmtBytes(cb) + ' kann die Reinigung sicher freigeben.' : 'Nichts, was die Reinigung leeren müsste.') });
      }
      renderAll();
    }

    async function exportReport() {
      if (exporting || !cache.report) return;
      exporting = true; shareBtn.disabled = true;
      let job = null;
      try { job = await ctx.runJob('doctor-export', {}, { overlay: false, quiet: true }); } finally { exporting = false; shareBtn.disabled = !cache.report; }
      if (!job || job.status !== 'done' || !job.result) return;
      cache.export = job.result.path;
      toast({ type: 'ok', title: 'Bericht gespeichert', text: job.result.fileName + ' liegt in deinem Download-Ordner. Ohne Benutzer- und PC-Namen – du kannst ihn gefahrlos weitergeben.', action: { label: 'Im Ordner zeigen', onClick: () => openTarget('report', 'Bericht im Ordner') } });
    }

    function renderAll() { renderHero(); renderRail(); renderPanel(); }

    // ---------------------------------------------------------------- start
    renderAll();
    if (!cache.loaded) {
      request('GET', '/api/doctor/last').then((r) => {
        cache.loaded = true;
        if (r && r.report && !cache.report) cache.report = r.report;
        if (r && r.space && !cache.space) cache.space = r.space;
        if (r && r.export) cache.export = r.export;
        if (!el.isConnected) return;
        renderAll();
        if (!cache.report) ctx.whenIdle(() => { if (el.isConnected && !cache.report && !scanning) scan(false); });
      }).catch(() => { cache.loaded = true; if (el.isConnected && !cache.report) ctx.whenIdle(() => { if (el.isConnected && !cache.report && !scanning) scan(false); }); });
    }
    ctx.on('busy', () => { if (el.isConnected && !scanning && !spacing) { scanBtn.disabled = !!ctx.busy; } });
  }
};
