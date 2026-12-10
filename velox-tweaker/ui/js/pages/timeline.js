// Verlauf (VELOX 2.1): the change timeline. Everything VELOX did to this PC in one list, newest first -
// tweaks applied / reverted, presets, KI plans, profile imports, clean-ups, game tuning, game-mode sessions,
// Detweak, restores - plus the moments around them (baseline restore point, PC-Doktor, PC-Score checks).
// Journal events can be taken back with one click. VELOX 4: this is the ONE place with the list and the undo (the former
// Sicherungen page listed the same journals a second time; it is gone, its restore points are the page restorepoints).
// Data: GET /api/timeline (core/Timeline.ps1).
import { icon } from '../icons.js';
import { h, clear, button, badge, confirmDialog, emptyState, plural, toast, skeleton, parseDate, fmtDate, fmtRelative, append } from '../ui.js';
import { request, api } from '../api.js';
import { staggerIn } from '../motion.js';
import { describeEntry } from '../journal.js';

const GROUP_FALLBACK = [{ id: 'tweaks', label: 'Tweaks', icon: 'sliders' }, { id: 'presets', label: 'Pakete & Profile', icon: 'stack' }, { id: 'cleanup', label: 'Reinigung', icon: 'broom' }, { id: 'tuner', label: 'Spiel-Tuning', icon: 'gamepad' }, { id: 'gamemode', label: 'Spielmodus', icon: 'bolt' }, { id: 'checks', label: 'Prüfungen', icon: 'gauge' }, { id: 'maintenance', label: 'Wartung', icon: 'calendar' }, { id: 'other', label: 'Sonstiges', icon: 'archive' }];
const TYPE_WORD = {
  'tweak-on': 'Angewendet', 'tweak-off': 'Zurückgesetzt', preset: 'Paket', plan: 'KI-Plan', profile: 'Profil', setup: 'Einrichtung', cleanup: 'Aufgeräumt', tuner: 'Spiel-Tuning', gamemode: 'Spielmodus',
  detweak: 'Fremd-Tweaks', restore: 'Wiederhergestellt', game: 'Spiel-Boost', startup: 'Autostart', restorepoint: 'Wiederherstellungspunkt', 'setup-done': 'Einrichtung', doctor: 'PC-Doktor', score: 'PC-Score', maintenance: 'Wartung', 'maintenance-plan': 'Wartung', other: 'Änderung'
};

/** The journal keeps its stored words ("Preset: …"); the Verlauf says them the VELOX 4 way. */
const say = (t) => String(t == null ? '' : t).replace(/\bPresets\b/g, 'Pakete').replace(/\bPreset\b/g, 'Paket').replace(/\bDetweak\b/g, 'Fremd-Tweaks').replace(/\bSicherungen\b/g, 'Rückgängig').replace(/Gaming Lab · /g, '');

const plainTitle = (t) => { const r = t.replace(/^(Paket|Profil|Einrichtung|KI-Plan)[^:]{0,24}:\s*/, ''); return r || t; };
const pad = (n) => String(n).padStart(2, '0');
function dayKey(d) { return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()); }
function dayLabel(d) {
  const t = new Date(); const y = new Date(); y.setDate(t.getDate() - 1);
  if (dayKey(d) === dayKey(t)) return 'Heute';
  if (dayKey(d) === dayKey(y)) return 'Gestern';
  return d.toLocaleDateString('de-DE', { weekday: 'long', day: '2-digit', month: 'long', year: 'numeric' });
}
const timeOf = (d) => pad(d.getHours()) + ':' + pad(d.getMinutes());

export default {
  id: 'timeline', title: 'Verlauf', icon: 'timeline', desc: 'Alles, was VELOX an deinem PC geändert hat – mit Rückgängig', keywords: 'zeitleiste timeline änderungen historie log chronik verlauf rückgängig undo journal sicherung sicherungen backup wiederherstellen zurück',
  mount(el, ctx, opts) {
    let events = []; let types = GROUP_FALLBACK; let group = (opts && opts.group) || 'all'; let query = ''; let loading = true; let failed = null;
    const list = h('div', { class: 'tl-list', 'data-testid': 'tl-list' });
    const count = h('span', { class: 'tl-count mono', 'data-testid': 'tl-count' });
    const chips = h('div', { class: 'tl-chips', role: 'radiogroup', 'aria-label': 'Nach Art filtern', 'data-testid': 'tl-chips' });
    const search = h('input', { class: 'tl-search-input', type: 'search', placeholder: 'Suchen: Anpassung, Paket, Spiel …', 'aria-label': 'Verlauf durchsuchen', autocomplete: 'off', spellcheck: 'false', 'data-testid': 'tl-search' });
    const clearBtn = h('button', { class: 'icon-btn tl-search-clear', type: 'button', 'aria-label': 'Suche leeren', hidden: true }, icon('x', 14));
    const reload = button({ label: 'Aktualisieren', icon: 'refresh', size: 'sm', variant: 'ghost', onClick: () => load(true) });

    append(el,
      h('section', { class: 'card pad-24 tl-head' },
        h('div', { class: 'tl-head-icon' }, icon('timeline', 24)),
        h('div', { class: 'tl-head-text' }, h('h2', { class: 'section-title', text: 'Dein Änderungsverlauf' }),
          h('p', { class: 'section-desc', text: 'Alles, was VELOX an deinem PC geändert hat. Mit „Rückgängig“ nimmst du es mit einem Klick zurück.' })),
        h('div', { class: 'tl-head-actions' }, count, reload)),
      h('div', { class: 'tl-tools' },
        h('div', { class: 'tl-search' }, icon('search', 16), search, clearBtn),
        chips),
      list);

    const groupOf = (id) => types.find(t => t.id === id) || { id, label: id, icon: 'archive' };
    const names = (e) => (e.tweakIds || []).map(id => (ctx.byId.get(id) || {}).name || id).join(' ');
    const hay = (e) => (e.title + ' ' + say(e.title) + ' ' + (e.detail || '') + ' ' + (e.source || '') + ' ' + (TYPE_WORD[e.type] || '') + ' ' + names(e)).toLowerCase();
    function visible() {
      const q = query.trim().toLowerCase().split(/\s+/).filter(Boolean);
      return events.filter(e => (group === 'all' || e.group === group) && q.every(t => hay(e).includes(t)));
    }

    function renderChips() {
      clear(chips);
      const total = events.length;
      const mk = (id, label, ic, n) => {
        const on = group === id;
        const b = h('button', { class: ['tl-chip', on && 'is-on'], type: 'button', role: 'radio', 'aria-checked': String(on), 'data-group': id, tabindex: on ? '0' : '-1' }, ic && icon(ic, 14), h('span', { text: label }), h('span', { class: 'tl-chip-n mono', text: String(n) }));
        b.addEventListener('click', () => { group = id; render(); });
        b.addEventListener('keydown', (e) => {
          if (!['ArrowRight', 'ArrowLeft'].includes(e.key)) return;
          const all = Array.from(chips.children); const i = all.indexOf(b);
          const nx = all[(i + (e.key === 'ArrowRight' ? 1 : all.length - 1)) % all.length];
          nx.click(); nx.focus(); e.preventDefault();
        });
        return b;
      };
      chips.appendChild(mk('all', 'Alles', null, total));
      for (const t of types) { const n = events.filter(e => e.group === t.id).length; if (n || group === t.id) chips.appendChild(mk(t.id, say(t.label), t.icon, n)); }
    }

    function eventRow(e) {
      const g = groupOf(e.group);
      const d = parseDate(e.at) || new Date();
      const details = h('div', { class: 'tl-details', hidden: true });
      const expand = e.backupId ? h('button', { class: 'tl-more', type: 'button', 'aria-expanded': 'false', 'data-tip': 'Was genau geändert wurde' }, icon('chevronDown', 14), h('span', { text: 'Details' })) : null;
      const undo = e.backupId && e.restorable && !e.undone ? button({ label: 'Rückgängig', icon: 'undo', size: 'sm', variant: 'secondary', attrs: { 'data-testid': 'tl-undo', 'data-backup': e.backupId, title: 'Setzt genau die Werte dieser Änderung auf den Stand davor zurück' }, onClick: () => undoEvent(e) }) : null;
      const names3 = e.type === 'tweak-on' || e.type === 'tweak-off' || e.type === 'plan' || e.type === 'preset' || e.type === 'profile' ? e.detail : '';
      const minor = e.group === 'checks';
      const row = h('article', { class: ['tl-event', 'tl-' + e.type, e.simulate && 'is-sim', minor && 'is-minor'], 'data-event': e.id, 'data-type': e.type, 'data-group': e.group },
        h('time', { class: 'tl-time mono', datetime: e.at, title: fmtDate(e.at), text: timeOf(d) }),
        h('div', { class: 'tl-rail', 'aria-hidden': 'true' }, h('span', { class: 'tl-dot' }, icon(e.icon || g.icon, 14))),
        h('div', { class: 'tl-card' },
          h('div', { class: 'tl-main' },
            h('div', { class: 'tl-top' }, h('span', { class: 'tl-kind', text: TYPE_WORD[e.type] || 'Änderung' }), say(e.source) && !say(e.source).startsWith(TYPE_WORD[e.type] || '\u0000') && say(e.source) !== say(e.title) ? h('span', { class: 'tl-source', text: say(e.source) }) : null,
              e.simulate && !(ctx.mode && ctx.mode.simulate) ? badge('Testmodus', 'neutral', 'flask') : null),
            h('h3', { class: 'tl-title', text: plainTitle(say(e.title)), dataset: minor ? { sub: e.detail || '' } : null }),
            (names3 || e.detail) ? h('p', { class: 'tl-detail', text: e.detail }) : null,
            h('div', { class: 'tl-chipsline' },
              e.tweakCount ? h('span', { class: 'tl-fact', text: plural(e.tweakCount, 'Tweak', 'Tweaks') }) : null,
              e.count ? h('span', { class: 'tl-fact', text: plural(e.count, 'Wert', 'Werte') }) : null,
              e.undone ? h('span', { class: 'tl-fact is-lock', 'data-testid': 'tl-undone' }, icon('undo', 12), h('span', { text: 'zurückgenommen' })) : e.backupId && !e.restorable ? h('span', { class: 'tl-fact is-lock' }, icon('lock', 12), h('span', { text: 'nicht umkehrbar' })) : null,
              e.journals > 1 ? h('span', { class: 'tl-fact', 'data-testid': 'tl-run-parts', title: 'Alle Schritte dieses Laufs sind hier zusammengefasst und werden mit EINEM Klick zurückgenommen', text: e.journals + ' Schritte' }) : null,
              h('span', { class: 'tl-fact is-rel', text: fmtRelative(e.at) }))),
          h('div', { class: 'tl-actions' }, undo, expand)),
        details);
      if (expand) expand.addEventListener('click', async () => {
        const open = details.hidden;
        details.hidden = !open;
        expand.setAttribute('aria-expanded', String(open));
        row.classList.toggle('open', open);
        if (open && !details.dataset.loaded) {
          details.dataset.loaded = '1';
          details.appendChild(skeleton(3));
          try {
            // one event per Plan-Motor run: the entries of all its journals, in the order they were written
            const parts = await Promise.all((e.runId && e.backupIds && e.backupIds.length ? e.backupIds : [e.backupId]).map(id => api.backup(id).catch(() => ({ entries: [] }))));
            clear(details);
            const entries = parts.flatMap(f => f.entries || []);
            if (!entries.length) { details.appendChild(h('p', { class: 'fine', text: 'Dazu wurden keine Einzelwerte gespeichert.' })); return; }
            const ul = h('ul', { class: 'tl-entries' });
            for (const x of entries.slice(0, 200)) {
              const dd = describeEntry(x); const tw = x.tweakId && ctx.byId.get(x.tweakId);
              ul.appendChild(h('li', { class: 'tl-entry' },
                h('span', { class: 'tl-entry-what', text: tw ? tw.name : dd.what }),
                h('span', { class: 'tl-entry-target mono', text: dd.target || '' }),
                (dd.from !== null || dd.to !== null) ? h('span', { class: 'tl-entry-change mono' }, dd.from !== null ? h('span', { text: dd.from }) : null, dd.from !== null ? icon('arrowRight', 12) : null, h('span', { text: dd.to })) : null));
            }
            if (entries.length > 200) ul.appendChild(h('li', { class: 'fine', text: '… und ' + (entries.length - 200) + ' weitere.' }));
            details.appendChild(ul);
          } catch (err) { clear(details).appendChild(h('p', { class: 'fine', text: 'Konnte nicht geladen werden: ' + err.message })); details.dataset.loaded = ''; }
        }
      });
      return row;
    }

    function render(animate) {
      renderChips();
      const vis = visible();
      count.textContent = vis.length === events.length ? plural(events.length, 'Ereignis', 'Ereignisse') : vis.length + ' von ' + events.length;
      clearBtn.hidden = !query;
      clear(list);
      if (loading) { for (let i = 0; i < 3; i++) list.appendChild(h('div', { class: 'card tl-skel' }, skeleton(2))); return; }
      if (failed) { list.appendChild(h('div', { class: 'card pad-24' }, emptyState({ icon: 'alert', title: 'Verlauf nicht lesbar', text: failed, action: button({ label: 'Erneut versuchen', size: 'sm', variant: 'secondary', onClick: () => load(true) }) }))); return; }
      if (!events.length) { list.appendChild(h('div', { class: 'card pad-24' }, emptyState({ icon: 'timeline', title: 'Noch nichts passiert', text: 'Sobald VELOX etwas an deinem PC ändert, steht es hier – mit Zeit, Quelle und Rückgängig.', action: button({ label: 'Zu Optimieren', icon: 'bolt', size: 'sm', variant: 'secondary', onClick: () => ctx.navigate('tweaks') }) }))); return; }
      if (!vis.length) { list.appendChild(h('div', { class: 'card pad-24' }, emptyState({ icon: 'search', title: 'Nichts gefunden', text: 'Zu deiner Suche und dem Filter gibt es keine Einträge.', action: button({ label: 'Filter zurücksetzen', size: 'sm', variant: 'secondary', onClick: () => { group = 'all'; query = ''; search.value = ''; render(); } }) }))); return; }
      let day = ''; let wrap = null;
      for (const e of vis) {
        const d = parseDate(e.at) || new Date();
        const k = dayKey(d);
        if (k !== day) {
          day = k;
          list.appendChild(h('h2', { class: 'tl-day', text: dayLabel(d) }));
          wrap = h('div', { class: 'tl-day-list' });
          list.appendChild(wrap);
        }
        wrap.appendChild(eventRow(e));
      }
      if (animate) staggerIn(list, '.tl-event');
    }

    async function undoEvent(e) {
      const ok = await confirmDialog({
        title: '„' + say(e.title) + '“ zurücknehmen?', icon: 'undo',
        text: plural(e.count || 0, 'Wert wird', 'Werte werden') + ' auf den Stand vor dieser Änderung zurückgesetzt. Auch das wird wieder gesichert und steht danach hier im Verlauf.', confirmLabel: 'Zurücknehmen'
      });
      if (!ok) return;
      // a Plan-Motor run is taken back as a whole (newest journal first) - the same single undo as "Alles rückgängig" on its report
      await ctx.undoBackups(e.runId && e.backupIds && e.backupIds.length ? e.backupIds.slice().reverse() : [e.backupId]);
      load(false);
    }

    async function load(animate) {
      loading = !events.length; failed = null;
      if (loading) render();
      try {
        const r = await request('GET', '/api/timeline', undefined, { timeout: 15000 });
        events = r.events || []; types = (r.types && r.types.length ? r.types : GROUP_FALLBACK);
        if (group !== 'all' && !types.some(t => t.id === group)) group = 'all';
      } catch (err) { failed = err.message; }
      loading = false;
      if (el.isConnected) render(animate !== false);
    }

    search.addEventListener('input', () => { query = search.value; render(); });
    clearBtn.addEventListener('click', () => { query = ''; search.value = ''; render(); search.focus(); });
    search.addEventListener('keydown', (e) => { if (e.key === 'Escape' && query) { query = ''; search.value = ''; render(); e.stopPropagation(); } });
    ctx.on('backups', () => { if (el.isConnected) load(false); });
    render();
    load(true);
  }
};
