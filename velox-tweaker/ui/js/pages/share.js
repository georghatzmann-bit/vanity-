// Profil teilen (VELOX 2.1): export the current setup as a small .veloxprofile file or a share code, and
// import one from a friend with a full, validated diff BEFORE anything is applied.
// Backend: core/Profile.ps1 (GET /api/profile/current, jobs profile-export / profile-preview / profile-apply).
// A profile holds the Grundpaket + Module, extra tweak ids, the colour theme and the KI-Spiel-Tuner game
// settings - never names, paths, hardware or keys. Unknown or risky entries are rejected and listed.
import { icon } from '../icons.js';
import { h, clear, button, badge, riskBadge, needsBadge, checkbox, confirmDialog, plural, toast, append, fmtNumber, spinner } from '../ui.js';
import { request } from '../api.js';
import { themeName } from '../theme.js';

const MAX_BYTES = 262144;
const fmt = (n) => fmtNumber(n);

async function copyText(text) {
  try { await navigator.clipboard.writeText(text); return true; } catch { /* fall through */ }
  const ta = h('textarea', { style: { position: 'fixed', left: '-9999px', top: '0' }, 'aria-hidden': 'true' });
  ta.value = text; document.body.appendChild(ta); ta.select();
  let ok = false;
  try { ok = document.execCommand('copy'); } catch { ok = false; }
  ta.remove();
  return ok;
}

export default {
  id: 'share', title: 'Profil', icon: 'share', desc: 'Dein Setup als Datei oder Code – und das von Freunden sicher übernehmen', keywords: 'profil teilen export import veloxprofile code freunde setup sichern übertragen',
  mount(el, ctx) {
    // ------------------------------------------------------------------ export
    let current = null; let nameVal = 'Mein VELOX-Profil'; let loadSeq = 0;
    const nameInput = h('input', { class: 'sh-input', type: 'text', maxlength: '40', value: nameVal, 'aria-label': 'Name des Profils', 'data-testid': 'share-name', spellcheck: 'false', autocomplete: 'off' });
    const sumBox = h('div', { class: 'sh-sum', 'data-testid': 'share-summary' });
    const codeBox = h('textarea', { class: 'sh-code mono', readonly: true, rows: '3', 'aria-label': 'Profilcode', 'data-testid': 'share-code', spellcheck: 'false' });
    const fileBtn = button({ label: 'Als Datei speichern', icon: 'download', variant: 'primary', attrs: { 'data-testid': 'share-save' }, onClick: saveFile });
    const copyBtn = button({ label: 'Code kopieren', icon: 'copy', variant: 'secondary', attrs: { 'data-testid': 'share-copy' }, onClick: copyCode });
    const savedNote = h('div', { class: 'sh-saved', 'data-testid': 'share-saved', hidden: true });

    function renderSummary() {
      clear(sumBox);
      if (!current) { append(sumBox, h('div', { class: 'sh-sum-load' }, spinner(14), h('span', { text: 'Lese dein Setup …' }))); return; }
      const s = current.summary || {};
      const baseName = (ctx.presets.find(p => p.id === s.base) || {}).name;
      const addons = (s.addons || []).map(id => (ctx.presets.find(p => p.id === id) || {}).name || id);
      const row = (ic, label, value, testid) => h('li', { class: 'sh-sum-row', 'data-testid': testid }, h('span', { class: 'sh-sum-ic' }, icon(ic, 16)), h('span', { class: 'sh-sum-l', text: label }), h('span', { class: 'sh-sum-v', text: value }));
      append(sumBox, h('ul', { class: 'sh-sum-list' },
        row('stack', 'Grundpaket', baseName ? baseName + (addons.length ? ' + ' + addons.join(', ') : '') : 'Kein passendes Paket – nur einzelne Tweaks', 'share-sum-base'),
        row('sliders', 'Einzelne Tweaks dazu', s.extras ? plural(s.extras, 'Tweak', 'Tweaks') : 'keine', 'share-sum-extras'),
        row('palette', 'Farbthema', themeName(s.theme || 'signal'), 'share-sum-theme'),
        row('gamepad', 'Spiel-Einstellungen', s.games ? plural(s.games, 'Spiel', 'Spiele') + ' · ' + plural(s.settings || 0, 'Wert', 'Werte') : 'keine getunten Spiele', 'share-sum-games')));
    }
    async function loadCurrent() {
      const seq = ++loadSeq;
      try {
        const r = await request('GET', '/api/profile/current?name=' + encodeURIComponent(nameVal), undefined, { quietNetwork: true, timeout: 15000 });
        if (seq !== loadSeq) return;
        current = r; codeBox.value = r.code || '';
        renderSummary();
      } catch (e) { if (seq === loadSeq) { current = null; clear(sumBox).appendChild(h('p', { class: 'fine', text: 'Dein Setup konnte nicht gelesen werden: ' + e.message })); } }
    }
    let nameTimer = 0;
    nameInput.addEventListener('input', () => { nameVal = nameInput.value; clearTimeout(nameTimer); nameTimer = setTimeout(loadCurrent, 350); });

    async function saveFile() {
      fileBtn.disabled = true;
      try {
        const job = await ctx.runJob('profile-export', { name: nameInput.value }, { overlay: false, quiet: true });
        if (job && job.status === 'done' && job.result) {
          const r = job.result;
          clear(savedNote);
          append(savedNote, icon('checkCircle', 16), h('div', { class: 'sh-saved-text' }, h('strong', { text: r.fileName }), h('span', { text: 'liegt in deinem Download-Ordner (' + fmt(r.bytes) + ' Byte). Schick die Datei an deine Freunde.' })),
            button({ label: 'Ordner zeigen', icon: 'folder', size: 'sm', variant: 'ghost', onClick: async () => { try { await request('POST', '/api/doctor/open', { target: 'downloads' }); } catch (e) { toast({ type: 'error', title: 'Konnte den Ordner nicht öffnen', text: e.message }); } } }));
          savedNote.hidden = false;
          toast({ type: 'ok', title: 'Profil gespeichert', text: r.fileName + ' im Download-Ordner.' });
        }
      } finally { fileBtn.disabled = false; }
    }
    async function copyCode() {
      if (!current || !current.code) { await loadCurrent(); if (!current) return; }
      const ok = await copyText(current.code);
      toast({ type: ok ? 'ok' : 'warn', title: ok ? 'Code kopiert' : 'Kopieren hat nicht geklappt', text: ok ? 'Füg ihn in einen Chat ein – dein Freund importiert ihn hier unter „Profil importieren“.' : 'Markiere den Code unten von Hand und kopiere ihn mit Strg+C.' });
      if (!ok) { codeBox.focus(); codeBox.select(); }
    }

    const exportCard = h('section', { class: 'card pad-24 sh-card', 'data-testid': 'share-export' },
      h('div', { class: 'set-head' }, h('span', { class: 'set-icon' }, icon('upload', 18)), h('div', {}, h('h2', { class: 'section-title', text: 'Mein Setup teilen' }), h('p', { class: 'section-desc', text: 'Dein aktuelles Setup als kleine Datei oder als Text zum Einfügen in einen Chat.' }))),
      h('label', { class: 'sh-field' }, h('span', { class: 'field-label', text: 'Name des Profils' }), nameInput),
      sumBox,
      h('div', { class: 'sh-actions' }, fileBtn, copyBtn),
      savedNote,
      h('details', { class: 'sh-details' }, h('summary', {}, icon('chevronRight', 13), h('span', { text: 'Code anzeigen' })), codeBox),
      h('div', { class: 'sh-priv' }, icon('shieldCheck', 15), h('p', { class: 'fine', text: 'Enthalten: Grundpaket, Module, einzelne Tweaks, Farbthema, Spiel-Einstellungen. Nicht enthalten: dein Name, Pfade, Hardware, Programme, Schlüssel. Die Datei hat eine Prüfsumme – wer sie ändert, kann sie nicht mehr importieren.' })));

    // ------------------------------------------------------------------ import
    let text = ''; let preview = null; let checking = false;
    const area = h('textarea', { class: 'sh-paste mono', rows: '4', placeholder: 'Profilcode (VXP1:…) oder den Inhalt einer .veloxprofile-Datei hier einfügen', 'aria-label': 'Profil einfügen', 'data-testid': 'share-paste', spellcheck: 'false' });
    const fileInput = h('input', { type: 'file', accept: '.veloxprofile,application/json,.json,text/plain', class: 'sh-file', 'aria-label': 'Profildatei wählen', 'data-testid': 'share-file', tabindex: '-1' });
    const checkBtn = button({ label: 'Prüfen', icon: 'search', variant: 'primary', attrs: { 'data-testid': 'share-check' }, onClick: () => runPreview(area.value) });
    const pickBtn = button({ label: 'Datei wählen', icon: 'file', variant: 'secondary', attrs: { 'data-testid': 'share-pick' }, onClick: () => fileInput.click() });
    const dropHint = h('div', { class: 'sh-drop' }, icon('upload', 20), h('div', {}, h('strong', { text: 'Profil hierher ziehen' }), h('span', { text: ' oder Datei wählen' })));
    const result = h('div', { class: 'sh-result', 'data-testid': 'share-result', 'aria-live': 'polite' });
    const errBox = h('div', { class: 'sh-errbox', 'aria-live': 'assertive' });

    async function readFile(file) {
      if (!file) return;
      if (file.size > MAX_BYTES) { showError('Die Datei ist zu groß für ein VELOX-Profil (höchstens 256 KB).'); return; }
      let t = '';
      try { t = await file.text(); } catch { showError('Die Datei konnte nicht gelesen werden.'); return; }
      area.value = t;
      runPreview(t);
    }
    fileInput.addEventListener('change', () => { readFile(fileInput.files && fileInput.files[0]); fileInput.value = ''; });
    const importCard = h('section', { class: 'card pad-24 sh-card sh-import', 'data-testid': 'share-import' },
      h('div', { class: 'set-head' }, h('span', { class: 'set-icon' }, icon('download', 18)), h('div', {}, h('h2', { class: 'section-title', text: 'Profil importieren' }), h('p', { class: 'section-desc', text: 'Du siehst jede einzelne Änderung, bevor etwas passiert. Alles Unbekannte oder Riskante wird aussortiert.' }))),
      h('div', { class: 'sh-dropzone', 'data-testid': 'share-drop' }, dropHint, pickBtn, fileInput),
      h('label', { class: 'sh-field' }, h('span', { class: 'field-label', text: 'Oder Code einfügen' }), area),
      h('div', { class: 'sh-actions' }, checkBtn),
      errBox);
    const dz = importCard.querySelector('.sh-dropzone');
    for (const ev of ['dragenter', 'dragover']) dz.addEventListener(ev, (e) => { e.preventDefault(); dz.classList.add('is-over'); });
    for (const ev of ['dragleave', 'drop']) dz.addEventListener(ev, (e) => { e.preventDefault(); dz.classList.remove('is-over'); });
    dz.addEventListener('drop', (e) => { const f = e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0]; if (f) readFile(f); });
    area.addEventListener('keydown', (e) => { if ((e.ctrlKey || e.metaKey) && e.key === 'Enter') runPreview(area.value); });

    function showError(msg) {
      preview = null;
      clear(result);
      clear(errBox).appendChild(h('div', { class: 'note note-warn sh-error', role: 'alert', 'data-testid': 'share-error' }, icon('alert', 15), h('span', { text: msg })));
    }

    async function runPreview(t) {
      t = String(t || '').trim();
      if (!t) { showError('Es wurde nichts eingefügt – wähle eine Datei oder füge einen Profilcode ein.'); return; }
      if (checking) return;
      checking = true; checkBtn.disabled = true;
      clear(errBox);
      clear(result).appendChild(h('div', { class: 'sh-sum-load' }, spinner(14), h('span', { text: 'Prüfe das Profil …' })));
      try {
        const job = await ctx.runJob('profile-preview', { text: t }, { overlay: false, quiet: true, quietError: true });
        if (!job || job.status !== 'done') { clear(result); return; }
        const r = job.result;
        if (!r.ok) { showError(r.error || 'Das Profil ist ungültig.'); return; }
        text = t; preview = r.plan;
        renderPreview();
      } finally { checking = false; checkBtn.disabled = false; }
    }

    // ------------------------------------------------------------------ the diff
    function renderPreview() {
      const pl = preview; const c = pl.counts;
      const parts = { tweaks: true, theme: !!(pl.theme && pl.theme.changed), tuner: c.tuner > 0 };
      const total = () => (parts.tweaks ? c.will + c.revert : 0) + (parts.theme && pl.theme ? (pl.theme.changed ? 1 : 0) : 0) + (parts.tuner ? c.tuner : 0);
      const applyBtn = button({ label: 'Anwenden', icon: 'bolt', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'share-apply' }, onClick: apply });
      const sync = () => { const n = total(); applyBtn.disabled = n === 0; applyBtn.querySelector('.btn-label').textContent = n ? 'Anwenden (' + fmt(n) + ')' : 'Nichts zu tun'; };
      const stat = (n, label, tone) => h('div', { class: ['sh-stat', tone && 'is-' + tone], 'data-stat': label }, h('strong', { class: 'mono', text: fmt(n) }), h('span', { text: label }));
      const item = (t, tag) => h('li', { class: 'pv-item', 'data-id': t.id },
        h('div', { class: 'pv-text' }, h('div', { class: 'pv-name', text: t.name }), h('div', { class: 'pv-desc', text: t.why || t.desc || '' })),
        h('div', { class: 'pv-badges' }, riskBadge(t.risk), needsBadge(t.needs), tag ? badge(tag, 'neutral') : null));
      const sect = (title, items, open, testid, render) => !items.length ? null : h('details', { class: 'pv-sect', open: !!open, 'data-testid': testid },
        h('summary', {}, icon('chevronRight', 14), h('span', { text: title }), h('span', { class: 'pv-count', text: String(items.length) })), h('ul', { class: 'pv-list' }, items.map(render)));
      const sec = (children) => children.filter(Boolean);

      const themeBox = pl.theme ? h('div', { class: ['sh-theme', pl.theme.changed && 'is-change'], 'data-testid': 'share-theme' },
        icon('palette', 16),
        h('span', { text: pl.theme.changed ? 'Farbthema: ' + themeName(pl.theme.current.theme) + ' → ' + themeName(pl.theme.theme) : 'Farbthema „' + themeName(pl.theme.theme) + '“ ist schon eingestellt' })) : null;

      const tunerBox = (pl.tuner || []).map(g => h('div', { class: ['sh-game', !g.ok && 'is-bad'], 'data-game': g.schemaId },
        h('div', { class: 'sh-game-head' }, icon('gamepad', 16), h('strong', { text: g.name }),
          g.ok ? h('span', { class: 'fine', text: g.found ? plural(g.changes.length, 'Änderung', 'Änderungen') + (g.same ? ' · ' + g.same + ' schon so' : '') : 'Einstellungsdatei auf diesem PC nicht gefunden' }) : badge('Wird nicht übernommen', 'neutral', 'lock')),
        g.changes.length ? h('ul', { class: 'sh-game-list' }, g.changes.map(x => h('li', { class: 'sh-game-row' }, h('span', { class: 'sh-game-key', text: x.label }), h('span', { class: 'sh-game-chg mono' }, h('span', { text: x.fromLabel || x.from }), icon('arrowRight', 12), h('span', { text: x.toLabel || x.to }))))) : null,
        g.rejected.length ? h('ul', { class: 'sh-rej-list' }, g.rejected.map(x => h('li', {}, h('strong', { text: x.what }), h('span', { text: ' – ' + x.reason })))) : null));

      const rejected = pl.rejected || [];
      const head = h('div', { class: 'sh-result-head' },
        h('div', {}, h('div', { class: 'eyebrow', text: 'Vorschau' }), h('h2', { class: 'section-title', 'data-testid': 'share-pname', text: pl.name || 'Profil' }),
          h('p', { class: 'section-desc', text: [pl.presetName ? 'Paket: ' + pl.presetName : 'Ohne Grundpaket', pl.appVersion ? 'erstellt mit VELOX ' + pl.appVersion : ''].filter(Boolean).join(' · ') })),
        badge('Prüfsumme stimmt', 'ok', 'shieldCheck'));
      const stats = h('div', { class: 'sh-stats' },
        stat(c.will, 'werden eingeschaltet'), stat(c.revert, 'werden zurückgesetzt'), stat(c.done, 'schon aktiv', 'muted'), stat(c.na, 'passen nicht zu deinem PC', 'muted'),
        stat(c.tuner, 'Spiel-Einstellungen'), stat(c.rejected, 'abgelehnt', c.rejected ? 'warn' : 'muted'));
      const partsBox = h('div', { class: 'sh-parts' },
        checkbox({ label: 'Tweaks übernehmen', checked: true, desc: plural(c.will + c.revert, 'Änderung', 'Änderungen'), onChange: (v) => { parts.tweaks = v; sync(); } }),
        pl.theme && pl.theme.changed ? checkbox({ label: 'Farbthema übernehmen', checked: true, desc: themeName(pl.theme.theme), onChange: (v) => { parts.theme = v; sync(); } }) : null,
        c.tuner ? checkbox({ label: 'Spiel-Einstellungen übernehmen', checked: true, desc: plural(c.tuner, 'Wert', 'Werte') + ' – das Spiel muss geschlossen sein', onChange: (v) => { parts.tuner = v; sync(); } }) : null);
      const x3 = pl.tweaks.actionsSkipped ? h('p', { class: 'fine', text: plural(pl.tweaks.actionsSkipped, 'einmalige Aufräum-Aktion wird', 'einmalige Aufräum-Aktionen werden') + ' nie aus einem Profil übernommen.' }) : null;
      clear(result);
      append(result, h('div', { class: 'card pad-24 sh-preview', 'data-testid': 'share-preview' },
        head, stats,
        c.rejected ? h('div', { class: 'note note-warn sh-rej-note' }, icon('alert', 15), h('span', { text: plural(c.rejected, 'Eintrag wurde', 'Einträge wurden') + ' aussortiert, weil VELOX sie nicht kennt oder sie nicht sicher sind – sie stehen unten.' })) : null,
        themeBox,
        sect('Wird eingeschaltet', pl.tweaks.will, true, 'share-will', (t) => item(t, t.from === 'extra' ? 'Einzeln' : 'Paket')),
        sect('Wird zurückgesetzt – passt nicht zum Streamer-Modul', pl.tweaks.revert, true, 'share-revert', (t) => item(t, 'Zurücksetzen')),
        pl.tuner && pl.tuner.length ? h('div', { class: 'sh-games', 'data-testid': 'share-games' }, h('h3', { class: 'sh-h3', text: 'Spiel-Einstellungen' }), tunerBox) : null,
        sect('Schon aktiv', pl.tweaks.done, false, 'share-done', (t) => item(t, 'Schon aktiv')),
        sect('Passt nicht zu deinem PC', pl.tweaks.na, false, 'share-na', (t) => item(t, 'Nicht verfügbar')),
        sect('Abgelehnt', rejected, true, 'share-rejected', (r) => h('li', { class: 'pv-item sh-rej', 'data-what': r.what }, h('div', { class: 'pv-text' }, h('div', { class: 'pv-name', text: r.what }), h('div', { class: 'pv-desc', text: r.reason })), h('div', { class: 'pv-badges' }, badge('Nicht übernommen', 'neutral', 'lock')))),
        x3,
        h('div', { class: 'sh-apply' }, partsBox, h('div', { class: 'sh-apply-btns' }, button({ label: 'Verwerfen', variant: 'ghost', onClick: () => { preview = null; clear(result); } }), applyBtn)),
        h('p', { class: 'fine', text: 'Alles wird vor dem Anwenden gesichert und steht danach im Verlauf – mit „Rückgängig“.' })));
      sync();
      result.querySelector('[data-testid="share-preview"]').scrollIntoView({ block: 'nearest', behavior: 'smooth' });

      async function apply() {
        const n = total();
        if (!n) return;
        const tunerN = parts.tuner ? c.tuner : 0;
        const ok = await confirmDialog({
          title: '„' + (pl.name || 'Profil') + '“ anwenden?', icon: 'bolt',
          text: plural(n, 'Änderung wird', 'Änderungen werden') + ' angewendet.' + (tunerN ? ' Für die Spiel-Einstellungen müssen die Spiele geschlossen sein.' : '') + ' Alles ist danach im Verlauf zurücknehmbar.', confirmLabel: 'Anwenden'
        });
        if (!ok) return;
        const job = await ctx.runJob('profile-apply', { text, parts }, { title: 'Profil „' + (pl.name || '') + '“ wird angewendet', quiet: true });
        if (!job || job.status !== 'done') return;
        const r = job.result || {};
        await ctx.saveSettings({}, { silent: true });   // the theme may have changed: re-read and apply it
        const tn = (r.tuner || []).reduce((s, x) => s + (x.applied || 0), 0);
        const tErr = (r.tuner || []).filter(x => x.error);
        // the profile's tweaks ran as ONE plan of the source "profile" (r.report); the theme and the game values hang on the same run,
        // so the ONE report and its "Alles rückgängig" cover the whole profile
        const base = r.report || { runId: r.runId, journalLabel: 'Profil: ' + (pl.name || ''), counts: { ok: 0, failed: 0, on: 0, off: 0, actions: 0, extras: 0 }, results: [], verify: { mismatches: [] }, skipped: {}, needs: r.needs || {} };
        const run = Object.assign({}, base, { runId: r.runId || base.runId, undoable: !!r.runId, counts: Object.assign({}, base.counts, { extras: (base.counts.extras || 0) + tn + (r.theme ? 1 : 0) }) });
        const lines = [];
        if (r.theme) lines.push({ icon: 'palette', text: 'Farbthema „' + themeName(pl.theme.theme) + '“ übernommen' });
        if (tn) lines.push({ icon: 'gamepad', text: plural(tn, 'Spiel-Wert', 'Spiel-Werte') + ' in den Einstellungsdateien gesetzt' });
        for (const x of tErr) lines.push({ icon: 'alert', tone: 'warn', text: x.name + ': ' + x.error });
        preview = null;
        const view = ctx.plan.report(run, { embedded: true, lines, onClose: () => { clear(result); }, onUndone: () => { ctx.saveSettings({}, { silent: true }); } });
        clear(result).appendChild(h('div', { class: 'card pad-24', 'data-testid': 'share-done' }, view.el));
        result.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
      }
    }

    append(el,
      h('div', { class: 'sh-grid' }, exportCard, importCard),
      result);
    renderSummary();
    loadCurrent();
    const refresh = () => { if (el.isConnected) loadCurrent(); };
    ctx.on('statuses', refresh);
    ctx.on('settings', refresh);
  }
};
