// PC-Doktor: Reparaturen (VELOX 4.2) - "Alles beheben", the result before / after, the automatic repairs.
// A component of the page "doctor" (data/register.json ui.components). The Doktor never repairs on its own: the backend
// (core/Doctor.ps1 Get-VxDoctorFixPlan, GET /api/doctor/fixplan) turns the repairs of its findings into ONE plan of the Plan-Motor
// (source 'doctor'); this file shows it in the ONE preview (ctx.plan.review, groups = one card per repair), runs it through
// ctx.plan.run (restore point, journal, verify - nobody starts a job of its own), asks the Doktor to look again with the fixes
// that ran ({ verify: { fixIds } }) and shows what is fixed, what only shows its effect later and what needs the user - with the
// exact next step. "Alles rückgängig" is the Plan-Motor's undo of that run. The switch "Doktor behebt Sicheres automatisch" only
// turns the autofix flag of the Doktor's Wartungsaufgabe (POST /api/maintenance/schedule) - the schedule itself is the Wartung's.
// Colours only through CSS variables (doctor.css .dr-fix* / .dr-result* / .dr-auto*, presets.css .pvg*).
import { icon } from '../icons.js';
import { request } from '../api.js';
import { h, clear, button, badge, toast, toggle, plural } from '../ui.js';

const SEV_WORD = { bad: 'Kritisch', warn: 'Prüfen', info: 'Hinweis' };

/** The problems of a report (Prüfen / Kritisch) - the same set the backend counts (core/Doctor.ps1 Get-VxDoctorProblemFindings). */
export function problemsOf(report) {
  const out = [];
  for (const a of (report && report.areas) || []) for (const f of a.findings || []) {
    if (/^probe-/.test(f.id)) continue;
    const rep = (f.fixes || []).some(x => x.kind === 'repair');
    if (f.severity === 'warn' || f.severity === 'bad' || rep) out.push({ area: a.id, id: f.id, severity: f.severity, title: f.title, repairable: rep });
  }
  return out;
}

export function mountDoctorFix(ctx, o) {
  const cache = o.cache;
  const S = { busy: false, auto: null };
  const put = (el, ...kids) => { for (const k of kids) if (k) el.appendChild(k); };
  const names = (pv) => {
    const n = {};
    for (const w of (pv && pv.will) || []) n['tweak:' + w.id] = w.name;
    for (const x of (pv && pv.extras) || []) n[x.kind + ':' + x.id] = x.name;
    for (const a of (pv && pv.actions) || []) n['action:' + a.id] = a.name;
    return n;
  };

  // ---------------------------------------------------------------- the plan
  async function loadPlan() {
    if (!cache.report) { cache.fixplan = null; return null; }
    try { const r = await request('GET', '/api/doctor/fixplan'); cache.fixplan = (r && r.fixplan) || null; } catch (e) { cache.fixplan = null; }
    return cache.fixplan;
  }

  /** Preview -> restore point + repairs (Plan-Motor) -> the Doktor looks again -> the result card. only = one repair (its own "Beheben"). */
  async function run(only) {
    if (S.busy) return;
    S.busy = true; paintBusy();
    try {
      const fp = await loadPlan();
      let entries = (fp && fp.entries) || [];
      if (only) entries = entries.filter(e => only.includes(e.fix));
      if (!entries.length) {
        toast({ type: 'info', title: only ? 'Hier gibt es nichts Sicheres zu tun' : 'Nichts zu beheben', text: only ? 'VELOX hat nichts gefunden, was es hier sicher selbst erledigen kann – schau dir die Hinweise beim Befund an.' : 'VELOX findet gerade nichts, was es sicher selbst beheben kann.' });
        return;
      }
      const seen = new Set(); const items = [];
      for (const e of entries) for (const it of e.items) { const k = it.kind + ':' + it.id; if (!seen.has(k)) { seen.add(k); items.push(it); } }
      const plan = Object.assign({}, fp.plan, { items, label: only ? entries[0].label : fp.plan.label });
      const groups = entries.map(e => ({ id: e.fix, title: e.label, why: e.why, risk: e.risk, duration: e.duration, reboot: e.reboot, reversible: e.reversible, deletes: e.deletes, long: e.long, checked: only ? true : e.preselect,
        findings: e.findings.map(f => f.title), items: e.items.map(i => ({ kind: i.kind, id: i.id })) }));
      const manual = only ? [] : (fp.manual || []).map(m => ({ id: m.id, title: m.title, text: m.next && m.next.text ? m.next.text : '' }));
      const conf = await ctx.plan.review(plan, {
        selectable: true, groups, manual, categories: false, unit: ['Reparatur', 'Reparaturen'], icon: 'wrench', confirmIcon: 'wrench',
        title: only ? entries[0].label : 'PC-Doktor: Alles beheben', confirmLabel: 'Beheben',
        subtitle: 'Noch ist nichts passiert. Erst mit „Beheben“ legt VELOX los – nur, was du angehakt hast.',
        lead: only ? 'So behebt VELOX diesen Befund:' : 'Das kann VELOX für dich beheben. Sichere Punkte sind angehakt, alles Längere oder Heikle machst du von Hand dazu.'
      });
      if (!conf) return;
      const fixIds = conf.groups || [];
      const scoreBefore = o.readScore ? o.readScore() : null;
      const res = await ctx.plan.run(conf.plan, { title: 'Der PC-Doktor repariert deinen PC', quiet: true, autoClose: true });
      if (!res.ok) { toast({ type: 'error', title: 'Das Beheben wurde nicht fertig', text: 'Es steht im Verlauf, was schon passiert ist.' }); return; }
      ctx.emit('backups');
      // look again - with the fixes that ran, so the Doktor can say what changed
      const report = await o.scan(true, { mode: 'full', verify: { fixIds } }, true);
      await new Promise(r => setTimeout(r, 1000));   // the PC-Score card re-reads after a scan and counts up
      let scoreAfter = null;
      for (let i = 0; i < 10 && scoreAfter === null; i++) { scoreAfter = o.readScore ? o.readScore() : null; if (scoreAfter === null) await new Promise(r => setTimeout(r, 200)); }
      cache.fixResult = { score: { before: scoreBefore, after: scoreAfter }, verify: (report && report.verify) || null, run: res.result, fixIds, names: names(conf.pv), plan: conf.plan, undone: false, at: Date.now() };
      cache.fixplan = null;
      await loadPlan();
      o.showOverview();
      requestAnimationFrame(() => { const c = o.panel.querySelector('[data-testid="doctor-result"]'); if (c) c.scrollIntoView({ block: 'start', behavior: 'smooth' }); });
    } finally { S.busy = false; paintBusy(); o.rerender(); }
  }

  // ---------------------------------------------------------------- the buttons
  const fixAll = button({ label: 'Alles beheben', icon: 'wrench', variant: 'primary', cls: 'btn-brand dr-fixall', attrs: { 'data-testid': 'doctor-fix-all', title: 'Alle Probleme beheben, die VELOX sicher selbst lösen kann – du siehst vorher genau, was passiert.' }, onClick: () => run(null) });
  fixAll.hidden = true;
  const fixAllN = h('span', { class: 'dr-fixall-n', 'data-testid': 'doctor-fix-count', text: '0' });
  fixAll.appendChild(fixAllN);
  const sum = h('p', { class: 'dr-fixsum', 'data-testid': 'doctor-fix-sum', hidden: true });

  function paintBusy() { fixAll.disabled = S.busy || !!ctx.busy || !cache.fixplan || !(cache.fixplan.entries || []).length; }

  /** Hero: the button and the one line "x Probleme kann VELOX selbst beheben, y brauchen dich". */
  function paintHero() {
    const fp = cache.fixplan;
    const n = fp ? (fp.entries || []).length : 0;
    fixAll.hidden = !n;
    fixAllN.textContent = String(n);
    clear(sum);
    if (!fp || !n) {
      const manual = fp ? (fp.manual || []).length : 0;
      sum.hidden = !manual;
      if (manual) sum.append(icon('info', 15), h('span', { text: 'VELOX findet nichts, was es sicher selbst beheben kann. ' + plural(manual, 'Punkt braucht', 'Punkte brauchen') + ' dich.' }));
    } else {
      const manual = (fp.manual || []).length;
      sum.hidden = false;
      sum.append(icon('wrench', 15), h('span', { text: plural(fp.counts.findings, 'Problem', 'Probleme') + ' kann VELOX für dich beheben' + (manual ? ', ' + plural(manual, 'weiteres braucht', 'weitere brauchen') + ' dich.' : '.') }));
    }
    paintBusy();
  }

  /** The "Beheben" button of one finding (fix.kind === 'repair'). */
  function repairControl(fx, count) {
    const lbl = count > 1 ? 'Beheben: ' + fx.label : 'Beheben';
    const tip = fx.label + ' – ' + (fx.duration || '') + (fx.reboot ? ' · Neustart nötig' : '') + (fx.reversible ? ' · rückgängig möglich' : ' · nicht rückgängig') + '. ' + (fx.why || '');
    return button({ label: lbl, size: 'sm', variant: 'primary', icon: 'wrench', attrs: { 'data-fix': 'repair', 'data-fixid': fx.fix, title: tip }, onClick: () => run([fx.fix]) });
  }

  // ---------------------------------------------------------------- the overview cards
  function planCard() {
    const fp = cache.fixplan;
    if (!fp || !(fp.entries || []).length) return null;
    const card = h('section', { class: 'card dr-fixcard', 'aria-label': 'Das kann VELOX beheben', 'data-testid': 'doctor-fixcard' },
      h('div', { class: 'dr-sec-head' }, h('h3', { class: 'section-title', text: 'Das kann VELOX für dich beheben' }),
        h('p', { class: 'section-desc', text: 'Ein Klick, eine Vorschau, dann legt VELOX los – danach untersucht der PC-Doktor noch einmal und zeigt dir, was sich geändert hat.' })),
      h('ul', { class: 'dr-fixcard-list' }, fp.entries.map(e => h('li', { 'data-fix': e.fix },
        icon('wrench', 15),
        h('span', {}, h('strong', { text: e.label }), h('span', { class: 'muted', text: ' – ' + e.findings.map(f => f.title).slice(0, 2).join(' · ') + (e.preselect ? '' : ' (nicht vorausgewählt)') }))))),
      h('div', { class: 'dr-fixcard-actions' }, button({ label: 'Alles beheben', icon: 'wrench', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'doctor-fixcard-go' }, disabled: S.busy || !!ctx.busy, onClick: () => run(null) })));
    return card;
  }

  function resultCard() {
    const r = cache.fixResult;
    if (!r) return null;
    const v = r.verify; const runRes = r.run || {};
    const c = (v && v.counts) || { total: 0, fixed: 0, done: 0, open: 0 };
    const failed = [];
    for (const x of (runRes.results || [])) if (!x.ok) failed.push({ name: r.names['tweak:' + x.id] || x.id, error: x.error });
    for (const x of ((runRes.extras || {}).results || [])) if (!x.ok) failed.push({ name: r.names[x.kind + ':' + x.id] || x.id, error: x.error });
    for (const x of ((runRes.actions || {}).results || [])) if (x.ok === false && !x.skipped) failed.push({ name: r.names['action:' + x.id] || x.id, error: x.message });
    const skipped = ((runRes.actions || {}).results || []).filter(x => x.skipped).map(x => ({ name: r.names['action:' + x.id] || x.id, error: x.message }));
    const allGood = v && c.open === 0 && !failed.length;
    const state = r.undone ? 'undone' : allGood ? 'ok' : 'partial';
    // "7 von 9 Problemen behoben, 2 brauchen dich" as the headline; what they are and what only shows its effect later below it
    const part = [];
    if (v && c.total) { part.push(c.fixed === c.total ? 'Alles behoben – ' + c.fixed + ' von ' + c.total + ' Problemen' : c.fixed + ' von ' + c.total + ' Problemen behoben'); if (c.done) part.push(c.done + ' erledigt'); if (c.open) part.push(c.open + (c.open === 1 ? ' braucht' : ' brauchen') + ' dich'); }
    const head = r.undone ? 'Alles zurückgenommen.' : (v ? (part.length ? part.join(', ') : v.headline) : 'Fertig.');
    const names3 = v ? (v.open || []).slice(0, 3).map(x => x.title) : [];
    const ring = h('div', { class: 'dr-result-ring', 'aria-hidden': 'true' }, icon(r.undone ? 'undo' : allGood ? 'check' : 'alert', 22));
    const card = h('section', { class: 'card dr-result', 'data-testid': 'doctor-result', 'data-state': state, 'aria-label': 'Ergebnis' });
    const sub = r.undone ? 'Das Umkehrbare ist wieder wie vorher. Gelöschte Dateien und Windows-Werkzeuge bleiben getan.' : ((names3.length ? 'Als Nächstes: ' + names3.join(' · ') + (v.open.length > 3 ? ' · … ' : '. ') : '') + (runRes.durationMs ? 'Das Beheben dauerte ' + Math.max(1, Math.round(runRes.durationMs / 1000)) + ' s.' : ''));
    card.append(h('div', { class: 'dr-result-head' }, ring, h('div', {}, h('h3', { class: 'dr-result-title', 'data-testid': 'doctor-result-headline', text: head }), sub ? h('p', { class: 'dr-result-sub', 'data-testid': 'doctor-result-sub', text: sub }) : null)));

    // vorher / nachher
    if (r.score && r.score.before !== null && r.score.after !== null && !r.undone) {
      card.appendChild(h('p', { class: 'dr-fixsum', 'data-testid': 'doctor-result-score' }, icon('gauge', 15), h('span', { text: 'PC-Score: ' + r.score.before + ' → ' + r.score.after + (r.score.after > r.score.before ? ' (+' + (r.score.after - r.score.before) + ')' : r.score.after < r.score.before ? ' (−' + (r.score.before - r.score.after) + ')' : ' (unverändert)') + ' – er zählt Befunde und Einrichtung, keine FPS.' })));
    }
    if (v && v.before && v.after && !r.undone) {
      // the findings are counted (an area keeps its grade until its last finding is gone), the areas stay as the small line
      const col = (title, f, a, tid) => h('div', { class: 'dr-ba-col', 'data-testid': tid }, h('h4', { text: title }),
        h('div', { class: 'dr-ba-chips' }, [
          badge((f && f.bad || 0) + ' kritisch', f && f.bad ? 'error' : 'neutral', 'alert'), badge((f && f.warn || 0) + ' zum Prüfen', f && f.warn ? 'warn' : 'neutral', 'warn')]),
        a ? h('p', { class: 'fine muted', text: 'Bereiche: ' + (a.bad || 0) + ' kritisch · ' + (a.warn || 0) + ' zum Prüfen · ' + (a.good || 0) + ' gut' }) : null);
      card.appendChild(h('div', { class: 'dr-ba' }, col('Vorher', v.before.findings || v.before.counts, v.before.counts, 'doctor-before'), col('Nachher', v.after.findings || v.after.counts, v.after.counts, 'doctor-after')));
    }
    const sec = (title, tid, rows) => rows.length ? h('div', { class: 'dr-res-sec', 'data-testid': tid }, h('h4', { text: title }), h('ul', { class: 'dr-res-list' }, rows)) : null;
    if (v && !r.undone) {
      const fixed = (v.fixed || []).map(x => h('li', { class: 'dr-res-item is-fixed', 'data-finding': x.id }, icon('checkCircle', 16), h('div', { class: 'dr-res-text' }, h('strong', { text: x.title }), h('p', { class: 'muted', text: 'Behoben – Windows meldet es nicht mehr.' }))));
      const done = (v.done || []).map(x => h('li', { class: 'dr-res-item is-done', 'data-finding': x.id }, icon('check', 16), h('div', { class: 'dr-res-text' }, h('strong', { text: x.title }), h('p', { class: 'muted', text: x.note || '' }))));
      put(card, sec('Behoben (' + fixed.length + ')', 'doctor-result-fixed', fixed), sec('Erledigt – Wirkung zeigt sich später (' + done.length + ')', 'doctor-result-done', done));
      const open = (v.open || []).map(x => {
        const host = h('div', { class: 'dr-res-text' });
        put(host, h('strong', { text: x.title }), x.reason ? h('p', { class: 'muted', text: x.reason }) : null, h('p', { 'data-testid': 'doctor-next', text: x.next && x.next.text || '' }));
        if (x.next && x.next.fix) { const acts = h('div', { class: 'dr-f-actions' }); const ctl = o.fixControl(x.next.fix, host); if (ctl) acts.appendChild(ctl); if (acts.children.length) host.appendChild(acts); }
        return h('li', { class: 'dr-res-item is-open', 'data-finding': x.id, 'data-state': x.state }, icon('alert', 16), host);
      });
      put(card, sec('Das kannst nur du (' + open.length + ')', 'doctor-result-open', open));
      const nw = (v.new || []).map(x => h('li', { class: 'dr-res-item is-open', 'data-finding': x.id }, icon('info', 16), h('div', { class: 'dr-res-text' }, h('strong', { text: x.title }), h('p', { text: x.next && x.next.text || '' }))));
      put(card, sec('Neu aufgetaucht (' + nw.length + ')', 'doctor-result-new', nw));
    }
    if (failed.length) put(card, sec('Das ging nicht (' + failed.length + ')', 'doctor-result-failed', failed.map(f => h('li', { class: 'dr-res-item is-open' }, icon('alert', 16), h('div', { class: 'dr-res-text' }, h('strong', { text: f.name }), h('p', { class: 'muted', text: String(f.error || '').split(/\s\|\s|\r?\n\s*at\s/)[0] }))))));
    if (skipped.length) put(card, sec('Übersprungen (' + skipped.length + ')', 'doctor-result-skipped', skipped.map(f => h('li', { class: 'dr-res-item' }, icon('info', 16), h('div', { class: 'dr-res-text' }, h('strong', { text: f.name }), h('p', { class: 'muted', text: f.error || '' }))))));

    const actions = h('div', { class: 'dr-result-actions' });
    if (!r.undone && runRes.needs && runRes.needs.reboot) actions.appendChild(button({ label: 'Jetzt neu starten', icon: 'restart', variant: 'primary', attrs: { 'data-testid': 'doctor-result-reboot' }, onClick: () => o.reboot() }));
    if (!r.undone && runRes.undoable && runRes.runId) {
      const undo = button({ label: 'Alles rückgängig', icon: 'undo', variant: 'secondary', attrs: { 'data-testid': 'doctor-result-undo', title: 'Nimmt alles zurück, was sich zurücknehmen lässt (Einstellungen, Autostart). Gelöschte Dateien kommen nicht zurück.' }, onClick: async () => {
        undo.disabled = true;
        const u = await ctx.plan.undo({ runId: runRes.runId });
        if (!u.ok) { undo.disabled = false; return; }
        r.undone = true;
        toast({ type: u.failed ? 'warn' : 'ok', title: 'Rückgängig gemacht', text: u.failed ? 'Ein Teil ließ sich nicht zurücknehmen. Details unter „Rückgängig“.' : 'Alles Umkehrbare ist wieder wie vorher.' });
        ctx.emit('backups');
        o.rerender();
        o.scan(false, { mode: 'quick' }, true).then(() => o.rerender());
      } });
      actions.appendChild(undo);
    }
    actions.append(
      button({ label: 'Noch einmal untersuchen', icon: 'search', variant: 'ghost', attrs: { 'data-testid': 'doctor-result-rescan' }, onClick: () => o.scan(true) }),
      button({ label: 'Schließen', variant: 'ghost', attrs: { 'data-testid': 'doctor-result-close' }, onClick: () => { cache.fixResult = null; o.rerender(); } }));
    card.appendChild(actions);
    return card;
  }

  // ---------------------------------------------------------------- automatic repairs (the Doktor's Wartungsaufgabe)
  function autoCard() {
    const card = h('section', { class: 'card dr-auto', 'aria-label': 'Automatisch beheben', 'data-testid': 'doctor-auto' });
    const sw = toggle({ checked: false, disabled: true, label: 'Doktor prüft regelmäßig und behebt Sicheres automatisch', onChange: (next) => setAuto(next) });
    sw.dataset.testid = 'doctor-auto-switch';
    const status = h('p', { class: 'muted', 'data-testid': 'doctor-auto-status', text: 'Wird gelesen …' });
    // "Jetzt einmal": the Wartung's own run of this item (like the button on the Wartung page) - only what the switch allows
    const runNow = button({ label: 'Jetzt einmal ausführen', icon: 'play', size: 'sm', variant: 'secondary', attrs: { 'data-testid': 'doctor-auto-run', title: 'Führt den PC-Doktor sofort so aus, wie die Wartung es getan hätte.' }, onClick: async () => {
      runNow.disabled = true;
      const job = await ctx.runJob('maintenance-run', { items: ['doctor'], source: 'manual' }, { title: 'Der PC-Doktor prüft und behebt Sicheres', quiet: true, autoClose: true });
      runNow.disabled = false;
      if (job && job.status === 'done' && job.result && (job.result.items || [])[0]) {
        const it = job.result.items[0];
        toast({ type: it.status === 'failed' ? 'error' : it.status === 'warn' || it.status === 'admin' ? 'warn' : 'ok', title: 'Doktor-Lauf fertig', text: it.summary + ((it.detail || []).length ? ' – ' + it.detail[0] : '') });
        ctx.emit('backups');
        await o.scan(false, { mode: 'quick' }, true);
        o.rerender();
      }
    } });
    runNow.hidden = true;
    const last = h('p', { class: 'muted', 'data-testid': 'doctor-auto-last', hidden: true });
    card.append(h('div', { class: 'dr-auto-row' },
      h('div', { class: 'dr-auto-text' },
        h('h3', { class: 'section-title', text: 'Regelmäßig prüfen und Sicheres automatisch beheben' }),
        h('p', { text: 'Standardmäßig aus. Eingeschaltet untersucht der PC-Doktor deinen PC wöchentlich im Hintergrund – ohne VELOX zu öffnen – und behebt nur, was klein, sicher und ohne Administratorrechte geht.' }),
        h('ul', { class: 'dr-auto-list' }, [
          h('li', { text: 'Macht: überflüssige Updater beim Start abschalten (jederzeit im Verlauf rückgängig). Mit „Jetzt ausführen“ in der Wartung zusätzlich: TRIM, Virendefinitionen aktualisieren.' }),
          h('li', { text: 'Macht nie: Dateien löschen, Treiber installieren, neu starten, BIOS ändern oder etwas, das Administratorrechte braucht – das wartet, bis du VELOX öffnest.' }),
          h('li', { text: 'Das Ergebnis steht im Verlauf (Wartung) und in den Punkten am Menü.' })]),
        status, last, runNow),
      sw));
    async function read() {
      let d = null;
      try { d = await request('GET', '/api/maintenance'); } catch (e) { d = null; }
      if (!card.isConnected && !d) return;
      const it = d && (d.items || []).find(i => i.id === 'doctor');
      S.auto = it || null;
      if (!it) { status.textContent = 'Die Wartung ist hier nicht erreichbar.'; sw.disabled = true; return; }
      const on = !!(it.schedule && it.schedule.enabled && it.schedule.autofix);
      sw.setChecked(on);
      runNow.hidden = !on;
      sw.disabled = !d.canSchedule;
      status.textContent = !d.canSchedule ? (d.reason || 'Geplante Wartung ist auf diesem PC nicht möglich.') : on ? 'An – ' + (it.whenText || 'wöchentlich') + (it.task && it.task.nextRun ? ' · nächster Lauf ' + new Date(it.task.nextRun).toLocaleDateString('de-DE') + ', ' + new Date(it.task.nextRun).toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit' }) + ' Uhr' : '') : 'Aus.';
      const l = it.last;
      last.hidden = !(on && l);
      if (l) last.textContent = 'Letzter Lauf: ' + l.summary + (l.detail && l.detail.length ? ' – ' + l.detail[0] : '');
    }
    async function setAuto(next) {
      const cur = (S.auto && S.auto.schedule) || {};
      // switching it ON turns the Doktor's weekly check on (if it was off); switching it OFF keeps a plain weekly check that was there before
      // OFF puts it back the way it was: when the switch itself turned the weekly check on, it turns it off again; a check that was there before stays
      let mine = false; try { mine = localStorage.getItem('velox.doctorAuto.schedule') === '1'; } catch (e) { mine = false; }
      const enable = next ? true : (!!cur.enabled && !mine);
      const body = { item: 'doctor', enabled: enable, freq: next && !cur.enabled ? 'weekly' : (cur.freq || 'weekly'), day: cur.day || 7, dom: cur.dom || 1, time: cur.time || '19:15', autofix: next };
      try { if (next && !cur.enabled) localStorage.setItem('velox.doctorAuto.schedule', '1'); else if (!next) localStorage.removeItem('velox.doctorAuto.schedule'); } catch (e) { /* storage may be blocked */ }
      // the Wartung refuses a change while VELOX is busy (409): wait for the running job a moment instead of failing
      let saved = false;
      for (let i = 0; i < 8 && !saved; i++) {
        try { await request('POST', '/api/maintenance/schedule', body, { timeout: 40000 }); saved = true; }
        catch (e) {
          if (i < 7 && /arbeitet gerade|409/.test(String(e.message))) { await new Promise(r => setTimeout(r, 900)); continue; }
          toast({ type: 'error', title: 'Konnte nicht umgestellt werden', text: e.message }); return false;
        }
      }
      toast({ type: 'ok', title: next ? 'Automatik ist an' : 'Automatik ist aus', text: next ? 'Der PC-Doktor prüft jetzt wöchentlich und behebt nur Sicheres. Das Ergebnis siehst du im Verlauf.' : 'Der PC-Doktor behebt nichts mehr von selbst.' });
      ctx.emit('backups');
      await read();
      return true;
    }
    read();
    return card;
  }

  return { fixAll, sum, paintHero, loadPlan, run, repairControl, planCard, resultCard, autoCard, paintBusy, isBusy: () => S.busy, setPanel: (p) => { o.panel = p; } };
}
