// Plan-Motor, UI part 2 (VELOX 4 step B, docs/V4-ARCHITECTURE.md section 4): the ONE preview and the ONE report for every source -
// a package, the Start button, a KI suggestion or a wish in words, the profile import, a single switch. They all hand a plan to
// ctx.plan.go() and get the same two things back: what VELOX is about to do on THIS PC (ctx.plan.preview(), job plan-preview:
// will / extras / done / n.a. / rejected, conflicts, risk, restart, restore point) and what it did (the run report: counts,
// failures, what Windows read back differently, the measuring step, "Alles rückgängig" by runId).
//
//   ctx.plan.review(plan, opts)   preview in a drawer -> { plan, choices } (what the user confirmed) or null
//   ctx.plan.go(plan, opts)       review -> restore point + apply (ctx.plan.run) -> report; resolves { ok, run, el } or null
//   ctx.plan.report(run, opts)    the report card as an element (opts: names, lines, host, onUndone, onClose)
//   opts: title, subtitle, icon, confirmLabel, selectable (a tick per change), cleanOptional (the one-shot clean-up is a tick), beforeRun(confirmed) (false = stop),
//         choices [{ id, label, desc, checked }], runTitle, host (render the report inside this element instead of a dialog)
//         optional { id, name, tagline, desc, ids } (VELOX 4.1): the row "Noch mehr, mit Risiko" of a package (Maximum). Its changes are in the plan
//         (source 'maximum', allowRisky) so the preview can show them, but OFF: one switch adds them, each can be ticked off again, protection
//         switches (tag security-off) stay off until ticked on their own. plan() hands back source 'package' and allowRisky false when none is ticked.
//         groups [{ id, title, why, risk, duration, reboot, reversible, deletes, long, checked, findings:[text], items:[{ kind, id }] }] (VELOX 4.2, PC-Doktor):
//         the changes come as cards - one tick per card, the single changes below it - with risk, duration, restart and "nicht rückgängig" on every card;
//         the count is the number of ticked cards. manual [{ id, title, text }]: the section "Das kannst nur du" (what VELOX cannot repair, with the next step).
// No job is started here: everything goes through ctx.plan (ui/js/plan.js). Colours only from the theme (presets.css .pvw-* / .rp-*).
import { icon } from './icons.js';
import { h, clear, button, checkbox, drawer, openLayer, badge, riskBadge, needsBadge, plural, fmtNumber, fmtBytes, countUp, toast } from './ui.js';

const KIND_NAME = { startup: 'Autostart', netcfg: 'Netzwerk', gameboost: 'Spiele-Boost', gamecfg: 'Spiel-Profil', maintask: 'Wartung', tweak: 'Anpassung', action: 'Aufräumen' };
const KIND_ICON = { startup: 'power', netcfg: 'wifi', gameboost: 'gamepad', gamecfg: 'gamepad', maintask: 'calendar' };

/** "startup|Discord" -> "Discord" - what the user knows the entry by. */
function plainId(kind, id) {
  const s = String(id || '');
  return kind === 'startup' && s.includes('|') ? s.slice(s.indexOf('|') + 1) : s;
}
const keyOf = (kind, id) => kind + ':' + id;

/** The numbers of a preview that the header shows (one place, so the report and the preview say the same). */
export function previewTotals(pv, { withActions = true } = {}) {
  const c = (pv && pv.counts) || {};
  const will = (pv && pv.will) || []; const extras = (pv && pv.extras) || []; const actions = (pv && pv.actions) || [];
  return { changes: will.length + extras.length, actions: withActions ? actions.length : 0, total: will.length + extras.length + (withActions ? actions.length : 0), done: c.done || 0, na: c.na || 0, rejected: c.rejected || 0, conflicts: c.conflicts || 0 };
}

const RISK_LINE = {
  safe: ['shieldCheck', 'Nichts Riskantes dabei.'],
  moderate: ['info', 'Höchstens mittleres Risiko – alles lässt sich zurücknehmen.'],
  risky: ['alert', 'Enthält Riskantes – das hast du ausdrücklich erlaubt.']
};

function restartLine(needs) {
  if (needs && needs.reboot) return ['restart', 'Danach ist ein Neustart empfohlen, damit alles wirkt.'];
  if (needs && needs.logoff) return ['user', 'Danach ist ein Abmelden empfohlen, damit alles wirkt.'];
  if (needs && needs.explorer) return ['refresh', 'Der Explorer wird kurz neu geladen.'];
  return ['check', 'Ein Neustart ist nicht nötig.'];
}

function safetyLine(pv) {
  const rp = pv.restorePoint || {};
  if (!pv.undoable && (pv.counts.will || pv.counts.actions)) return ['info', pv.counts.will ? 'Entfernte Apps kommen nur über den Microsoft Store zurück.' : 'Gelöschte Dateien kommen nicht zurück – Aufräumen ist nicht umkehrbar.'];
  if (rp.willCreate) return ['undo', 'Davor legt VELOX einen Windows-Wiederherstellungspunkt an und sichert jeden Wert.'];
  return ['undo', 'Davor sichert VELOX jeden Wert. Zurück geht es jederzeit – mit einem Klick.'];
}

/**
 * The preview body for a preview result. Returns { el, plan(), choices(), count() }: plan() is the plan as ticked now (only the
 * changes still ticked), count() what it would change.
 */
export function previewBody(ctx, pv, o = {}) {
  const sel = new Set();   // keys of the ticked changes
  const opt = o.optional && Array.isArray(o.optional.ids) && o.optional.ids.length ? o.optional : null;
  const optIds = new Set(opt ? opt.ids : []);
  const optWill = opt ? pv.will.filter(w => optIds.has(w.id) && w.op === 'on') : [];
  const optKeys = new Set(optWill.map(w => keyOf('tweak', w.id)));
  const optOn = { on: false };
  const groups = Array.isArray(o.groups) && o.groups.length ? o.groups : null;   // VELOX 4.2: the changes as cards (PC-Doktor)
  for (const w of pv.will) if (!optKeys.has(keyOf('tweak', w.id))) sel.add(keyOf('tweak', w.id));
  for (const x of pv.extras || []) sel.add(keyOf(x.kind, x.id));
  if (groups) for (const a of pv.actions || []) sel.add(keyOf('action', a.id));
  const clean = { on: true };
  const chosen = {};
  for (const c of o.choices || []) chosen[c.id] = !!c.checked;
  const listeners = [];
  const bump = () => listeners.forEach(f => f());
  const tw = (id) => ctx.byId.get(id) || {};
  const conflictOf = new Map();
  for (const c of pv.conflicts || []) if (c.rule === 'replaces') conflictOf.set(c.id, c);

  const row = (r, { checked, onToggle, badges, desc, state } = {}) => {
    const cb = onToggle ? checkbox({ checked, onChange: onToggle, cls: 'pvw-cb' }) : null;
    if (cb) cb.input.setAttribute('aria-label', r.name || r.id);
    return h('li', { class: 'pv-item' + (state ? ' pv-' + state : ''), 'data-id': r.id, 'data-kind': r.kind || 'tweak' },
      cb,
      h('div', { class: 'pv-text' }, h('div', { class: 'pv-name', text: r.name || tw(r.id).name || r.id }), desc ? h('div', { class: 'pv-desc', text: desc }) : null),
      h('div', { class: 'pv-badges' }, badges));
  };
  const sect = (title, count, list, { open = true, testid, note } = {}) => !count ? null : h('details', { class: 'pv-sect', open, 'data-testid': testid },
    h('summary', {}, icon('chevronRight', 14), h('span', { text: title }), h('span', { class: 'pv-count', text: String(count) })),
    note ? h('p', { class: 'fine pvw-note', text: note }) : null, list);

  // ---- the changes (tweaks) - a tick each when selectable
  const willRows = pv.will.filter(w => !optKeys.has(keyOf('tweak', w.id))).map(w => {
    const rep = conflictOf.get(w.id);
    const desc = rep ? rep.reason : (w.reason || tw(w.id).desc || '');
    return row(w, {
      desc, checked: true, onToggle: o.selectable ? (v) => { if (v) sel.add(keyOf('tweak', w.id)); else sel.delete(keyOf('tweak', w.id)); bump(); } : null,
      badges: [w.op === 'off' ? badge('Wird zurückgesetzt', 'neutral', 'undo') : riskBadge(w.risk), needsBadge(w.needs)]
    });
  });
  const byCat = new Map();
  for (const w of pv.will) { if (optKeys.has(keyOf('tweak', w.id))) continue; const n = ctx.catName ? ctx.catName(w.category) : w.category; byCat.set(n, (byCat.get(n) || 0) + 1); }
  const cats = Array.from(byCat, ([name, count]) => ({ name, count })).sort((a, b) => b.count - a.count);
  const willList = h('ul', { class: 'pv-list pvw-scroll' }, willRows);
  // ---- the other kinds (Autostart, Netzwerk, Spiele, Wartung)
  const extraRows = (pv.extras || []).map(x => row(Object.assign({}, x, { name: x.name }), {
    desc: x.reason || x.detail, checked: true, onToggle: o.selectable ? (v) => { if (v) sel.add(keyOf(x.kind, x.id)); else sel.delete(keyOf(x.kind, x.id)); bump(); } : null,
    badges: [badge(KIND_NAME[x.kind] || x.kind, 'neutral', KIND_ICON[x.kind] || 'sliders'), x.op === 'off' ? badge('aus', 'neutral') : null, riskBadge(x.risk)]
  }));
  // ---- one-shot clean-up
  const actionRows = (pv.actions || []).map(a => row(a, { desc: a.reason || a.warning || tw(a.id).desc || '', badges: [badge('Einmalig', 'neutral', 'play'), a.duration ? badge(a.duration, 'neutral', 'clock') : null] }));
  const cleanBox = (pv.actions || []).length && o.cleanOptional ? checkbox({ checked: true, label: 'Auch aufräumen', desc: plural(pv.actions.length, 'Aufräum-Aufgabe', 'Aufräum-Aufgaben') + ' (' + pv.actions.slice(0, 3).map(a => a.name).join(' · ') + (pv.actions.length > 3 ? ' · …' : '') + ') – gelöschte Dateien kommen nicht zurück.', cls: 'pvw-clean', onChange: (v) => { clean.on = v; bump(); } }) : null;
  if (cleanBox) cleanBox.querySelector('input').dataset.testid = 'pvw-clean';
  // ---- what did not make it, and why
  const conflicts = (pv.conflicts || []).filter(c => c.rule !== 'replaces');
  const conflictRows = conflicts.map(c => row({ id: c.id, name: c.name || tw(c.id).name || c.id }, { state: 'na', desc: c.reason, badges: [badge(c.rule === 'x3d' ? 'Ryzen X3D' : 'Schließt sich aus', 'neutral', c.rule === 'x3d' ? 'cpu' : 'minus')] }));
  const conflictIds = new Set(conflicts.map(c => c.id));
  const naRows = pv.na.filter(x => !conflictIds.has(x.id)).map(x => row({ id: x.id, kind: x.kind, name: x.kind ? KIND_NAME[x.kind] + ': ' + plainId(x.kind, x.id) : undefined }, { state: 'na', desc: x.reason, badges: [badge('Nicht verfügbar', 'neutral', 'lock')] }));
  const rejRows = pv.rejected.filter(x => !conflictIds.has(x.id)).map(x => row({ id: x.id, kind: x.kind, name: x.kind ? KIND_NAME[x.kind] + ': ' + plainId(x.kind, x.id) : undefined }, { state: 'na', desc: x.reason, badges: [badge('Nicht übernommen', 'neutral', 'lock')] }));
  const doneRows = pv.done.map(x => row({ id: x.id, kind: x.kind, name: x.kind ? KIND_NAME[x.kind] + ': ' + plainId(x.kind, x.id) : undefined }, { state: 'done', badges: [badge('Schon so', 'ok', 'check')] }));

  // ---- header: the number, the plain facts
  const big = h('strong', { class: 'pvw-n mono', 'data-testid': 'pvw-count', text: '0' });
  const bigText = h('span');
  const chipsEl = cats.length && o.categories !== false ? h('div', { class: 'pvw-cats', 'aria-label': 'Bereiche' }, cats.slice(0, 8).map(c => h('span', { class: 'pvw-cat' }, h('span', { text: c.name }), h('b', { class: 'mono', text: String(c.count) })))) : null;
  // the risk line follows what is ticked: the package without its risk row never says "Riskant"
  const RANK = { safe: 0, moderate: 1, risky: 2 };
  const groupSel = () => !groups ? [] : groups.filter(g => g._keys && g._keys.some(k => sel.has(k)));
  const riskNow = () => {
    if (groups) { let r = 'safe'; for (const g of groupSel()) if (RANK[g.risk] > RANK[r]) r = g.risk; return r; }
    let m = opt ? 'safe' : (pv.maxRisk || 'safe');
    if (opt) for (const w of pv.will) if (sel.has(keyOf('tweak', w.id)) && RANK[w.risk] > RANK[m]) m = w.risk;
    return m;
  };
  // group mode (PC-Doktor): the plain facts follow what is ticked - restart, files that are deleted, what cannot be taken back
  const groupFacts = () => {
    const t = groupSel();
    let out;
    const rk = riskNow();
    out = [rk === 'safe' ? RISK_LINE.safe : ['info', 'Höchstens mittleres Risiko – bei jedem Punkt steht, was er tut und ob er sich zurücknehmen lässt.']];
    out.push(t.some(g => g.reboot) ? ['restart', 'Danach ist ein Neustart empfohlen: ' + t.filter(g => g.reboot).map(g => g.title).join(', ') + '.'] : ['check', 'Ein Neustart ist nicht nötig.']);
    const del = t.filter(g => g.deletes); const irr = t.filter(g => !g.reversible && !g.deletes);
    if (del.length) out.push(['trash', 'Gelöschte Dateien kommen nicht zurück – nur Zwischenspeicher und Temp-Dateien, nie deine eigenen: ' + del.map(g => g.title).join(', ') + '.']);
    if (irr.length) out.push(['info', 'Nicht rückgängig zu machen (Windows-Werkzeuge, nichts davon löscht deine Dateien): ' + irr.map(g => g.title).join(', ') + '.']);
    out.push(t.some(g => g.reversible) ? ['undo', 'Das Umkehrbare sichert VELOX vorher – mit „Alles rückgängig“ ist es mit einem Klick zurück.'] : ['undo', 'Davor legt VELOX – wenn die Einstellung es vorsieht – einen Windows-Wiederherstellungspunkt an.']);
    return out;
  };
  const facts = groups ? groupFacts() : [RISK_LINE[riskNow()] || RISK_LINE.safe, restartLine(pv.needs), safetyLine(pv)];
  if (pv.autopilot || pv.measure) facts.push(['gauge', 'VELOX misst danach den PC-Score (vorher und nachher) und zeigt dir den Unterschied.']);
  const factList = h('ul', { class: 'pvw-facts' }, facts.map(([ic, t], i) => h('li', i === 0 ? { 'data-testid': 'pvw-risk-line' } : {}, icon(ic, 16), h('span', { text: t }))));
  const paintRisk = () => {
    if (groups) { const f = groupFacts(); clear(factList); f.forEach(([ic, t], i) => factList.appendChild(h('li', i === 0 ? { 'data-testid': 'pvw-risk-line', 'data-risk': riskNow() } : { 'data-testid': 'pvw-fact' }, icon(ic, 16), h('span', { text: t })))); return; }
    const li = factList.firstChild; if (!li) return; const [ic, t] = RISK_LINE[riskNow()] || RISK_LINE.safe; li.replaceChildren(icon(ic, 16), h('span', { text: t })); li.dataset.risk = riskNow();
  };

  // ---- "Noch mehr, mit Risiko": off by default, one switch adds the trade-off tweaks, each stays untickable
  let optBox = null;
  if (opt && optWill.length) {
    const optRows = new Map();
    let optList = { open: false };
    const protectOf = (w) => ((tw(w.id).tags) || []).includes('security-off');
    const setRowEnabled = () => { for (const [id, r] of optRows) { r.cb.input.disabled = !optOn.on; } };
    const master = checkbox({ checked: false, label: 'Dazunehmen', desc: opt.desc, cls: 'pvw-opt-master', onChange: (v) => {
      optOn.on = v;
      for (const w of optWill) {
        const k = keyOf('tweak', w.id); const r = optRows.get(w.id);
        const on = v && !protectOf(w);   // protection switches are never ticked by the group switch
        if (on) sel.add(k); else sel.delete(k);
        if (r) { r.cb.input.checked = on; r.li.classList.toggle('is-off', !(v)); }
      }
      setRowEnabled(); paintRisk(); bump();
      if (v) optList.open = true;   // switching it on shows what was added
    } });
    master.input.dataset.testid = 'pvw-optional-switch';
    const lis = optWill.map(w => {
      const cb = checkbox({ checked: false, onChange: (v) => { const k = keyOf('tweak', w.id); if (v) sel.add(k); else sel.delete(k); paintRisk(); bump(); }, cls: 'pvw-cb' });
      cb.input.disabled = true; cb.input.setAttribute('aria-label', w.name); cb.input.dataset.testid = 'pvw-optional-' + w.id;
      const prot = protectOf(w);
      const li = h('li', { class: 'pv-item is-off', 'data-id': w.id, 'data-kind': 'tweak', 'data-optional': '1' }, cb,
        h('div', { class: 'pv-text' }, h('div', { class: 'pv-name', text: w.name }), h('div', { class: 'pv-desc', text: (tw(w.id).warning ? 'Preis: ' + tw(w.id).warning : tw(w.id).desc || '') })),
        h('div', { class: 'pv-badges' }, riskBadge(w.risk), prot ? badge('Schutz sinkt', 'warn', 'alert') : null, needsBadge(w.needs)));
      optRows.set(w.id, { cb, li });
      return li;
    });
    optBox = h('section', { class: 'pvw-opt', 'data-testid': 'pvw-optional' },
      h('div', { class: 'pvw-opt-head' }, icon('alert', 16), h('strong', { text: opt.name }), h('span', { class: 'pv-count', text: String(optWill.length) }), h('span', { class: 'fine', text: opt.tagline || '' })),
      master,
      optList = h('details', { class: 'pv-sect pvw-opt-list', 'data-testid': 'pvw-optional-list' }, h('summary', {}, icon('chevronRight', 14), h('span', { text: 'Das käme dazu (' + optWill.length + ')' })), h('ul', { class: 'pv-list' }, lis)));
    listeners.push(setRowEnabled);
  }

  // ---- VELOX 4.2: the changes as cards (one tick per card)
  const keyRow = new Map();
  for (const w of pv.will) keyRow.set(keyOf('tweak', w.id), w);
  for (const x of pv.extras || []) keyRow.set(keyOf(x.kind, x.id), x);
  for (const a of pv.actions || []) keyRow.set(keyOf('action', a.id), a);
  const groupCards = [];
  const grouped = new Set();
  if (groups) {
    for (const g of groups) {
      g._keys = (g.items || []).map(i => keyOf(i.kind || 'tweak', i.id)).filter(k => keyRow.has(k));
      if (!g._keys.length) continue;
      for (const k of g._keys) { grouped.add(k); if (g.checked === false) sel.delete(k); }
      const cb = checkbox({ checked: g.checked !== false, onChange: (v) => { for (const k of g._keys) { if (v) sel.add(k); else sel.delete(k); } paintRisk(); bump(); }, cls: 'pvw-cb' });
      cb.input.dataset.testid = 'pvg-tick-' + g.id; cb.input.setAttribute('aria-label', g.title);
      const rows = g._keys.map(k => keyRow.get(k));
      const badges = [riskBadge(g.risk), g.duration ? badge(g.duration, 'neutral', 'clock') : null, g.reboot ? badge('Neustart nötig', 'warn', 'restart') : badge('Kein Neustart', 'neutral', 'check'),
        g.reversible ? badge('Rückgängig möglich', 'ok', 'undo') : badge('Nicht rückgängig', 'warn', 'alert'), g.deletes ? badge('Löscht Dateien', 'warn', 'trash') : null, g.long ? badge('Dauert länger', 'neutral', 'clock') : null];
      groupCards.push(h('li', { class: 'pvg', 'data-fix': g.id, 'data-testid': 'pvg-card' }, cb,
        h('div', { class: 'pvg-body' },
          h('div', { class: 'pvg-head' }, h('strong', { class: 'pvg-title', text: g.title }), h('span', { class: 'pvg-badges' }, badges)),
          g.why ? h('p', { class: 'pvg-why', text: g.why }) : null,
          (g.findings || []).length ? h('p', { class: 'fine pvg-for', text: 'Behebt: ' + g.findings.join(' · ') }) : null,
          h('details', { class: 'pvg-items' }, h('summary', {}, icon('chevronRight', 13), h('span', { text: 'Das passiert im Einzelnen (' + rows.length + ')' })),
            h('ul', { class: 'pvg-list' }, rows.map(r => h('li', { 'data-id': r.id, 'data-kind': r.kind || 'tweak' }, h('span', { class: 'pvg-n', text: r.name || tw(r.id).name || r.id }), r.duration ? h('span', { class: 'muted', text: ' · ' + r.duration }) : null)))))));
    }
  }
  if (groups) paintRisk();
  const loose = (k) => groups && !grouped.has(k);   // changes of the plan that no card claims stay ticked and are counted one by one
  const manualSect = (o.manual || []).length ? sect('Das kannst nur du', o.manual.length, h('ul', { class: 'pv-list' }, o.manual.map(m => h('li', { class: 'pv-item pv-na', 'data-id': m.id, 'data-testid': 'pvg-manual-item' },
    h('div', { class: 'pv-text' }, h('div', { class: 'pv-name', text: m.title }), h('div', { class: 'pv-desc', text: m.text })), h('div', { class: 'pv-badges' }, badge('Braucht dich', 'neutral', 'user'))))),
    { open: true, testid: 'pvw-manual', note: o.manualNote || 'Das kann VELOX nicht sicher für dich erledigen – hier steht, was der nächste Schritt ist. Treiber installiert VELOX nie von selbst.' }) : null;
  const countNow = () => groups ? groupSel().length + Array.from(sel).filter(k => loose(k)).length : sel.size + ((pv.actions || []).length && (!o.cleanOptional || clean.on) ? pv.actions.length : 0);
  const sync = () => {
    const n = countNow();
    big.textContent = fmtNumber(n);
    bigText.textContent = n === 1 ? (o.unit ? o.unit[0] : 'Änderung für deinen PC') : (o.unit ? o.unit[1] : 'Änderungen für deinen PC');
  };
  listeners.push(sync);
  sync();

  const total = willRows.length + (pv.extras || []).length;
  const el = h('div', { class: 'pvw', 'data-testid': 'plan-preview' },
    o.lead ? h('p', { class: 'pvw-lead', text: o.lead }) : null,
    h('div', { class: 'pvw-big' }, big, bigText),
    chipsEl, factList,
    cleanBox,
    groups ? h('ul', { class: 'pvg-cards', 'data-testid': 'pvg-cards' }, groupCards) : null,
    groups ? null : sect('Wird geändert', willRows.length, willList, { open: total <= 12 || !!o.open, testid: 'pvw-will' }),
    optBox,
    groups ? null : sect('Weitere Änderungen', extraRows.length, h('ul', { class: 'pv-list' }, extraRows), { open: true, testid: 'pvw-extras' }),
    groups || cleanBox || !actionRows.length ? null : sect('Einmalige Aufräum-Aktionen', actionRows.length, h('ul', { class: 'pv-list' }, actionRows), { open: true, testid: 'pvw-actions' }),
    manualSect,
    sect('Das passt nicht zusammen', conflictRows.length, h('ul', { class: 'pv-list' }, conflictRows), { open: true, testid: 'pvw-conflicts', note: 'Diese Anpassungen lässt VELOX weg – für dein System ist das die sichere Wahl.' }),
    sect('Schon eingestellt', doneRows.length, h('ul', { class: 'pv-list' }, doneRows), { open: false, testid: 'pvw-done' }),
    sect('Passt nicht zu deinem PC', naRows.length, h('ul', { class: 'pv-list' }, naRows), { open: false, testid: 'pvw-na' }),
    sect('Nicht übernommen', rejRows.length, h('ul', { class: 'pv-list' }, rejRows), { open: false, testid: 'pvw-rejected' }),
    (o.choices || []).length ? h('div', { class: 'pvw-choices' }, o.choices.map(c => { const cb = checkbox({ checked: !!c.checked, label: c.label, desc: c.desc, onChange: (v) => { chosen[c.id] = v; } }); cb.input.dataset.testid = 'pvw-choice-' + c.id; return cb; })) : null);

  return {
    el, count: countNow,
    onChange(fn) { listeners.push(fn); },
    choices: () => Object.assign({}, chosen),
    /** The ids of the ticked cards (group mode). */
    groups: () => groupSel().map(g => g.id),
    /** The plan as ticked now. Items that were never in the preview stay out; the run checks everything again. */
    plan() {
      const items = (pv.plan.items || []).filter(i => {
        const kind = i.kind || 'tweak';
        if (kind === 'action' && !groups) return !o.cleanOptional || clean.on;
        return sel.has(keyOf(kind, i.id));
      });
      const out = Object.assign({}, pv.plan, { items, options: Object.assign({}, pv.plan.options, o.planOptions || {}) });
      if (opt) {
        // the risk row decides: nothing ticked from it = a plain package that can never carry a risky tweak
        const picked = items.filter(i => (i.kind || 'tweak') === 'tweak' && optIds.has(i.id));
        const risky = picked.some(i => (tw(i.id).risk === 'risky'));
        out.source = picked.length ? 'maximum' : 'package';
        out.options = Object.assign({}, out.options, { allowRisky: risky });
      }
      return out;
    }
  };
}

/**
 * The preview in a drawer. Resolves { plan, choices, pv } when confirmed, null when cancelled or there was nothing to preview.
 * Everything that has nothing to do shows the same calm "nothing to do" text.
 */
export async function reviewPlan(ctx, plan, o = {}) {
  const pv = await ctx.plan.preview(plan);
  if (!pv) return null;
  const body = previewBody(ctx, pv, o);
  const n0 = body.count();
  let entry;
  const confirm = button({ label: '', icon: o.confirmIcon || 'bolt', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'pvw-confirm' }, onClick: () => entry.close({ plan: body.plan(), choices: body.choices(), groups: body.groups(), pv }) });
  const cancel = button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-testid': 'pvw-cancel' }, onClick: () => entry.close(null) });
  const paintConfirm = () => {
    const n = body.count();
    confirm.disabled = n === 0;
    const base = o.confirmLabel || 'Anwenden';
    confirm.querySelector('.btn-label').textContent = n ? base + ' (' + fmtNumber(n) + ')' : (n0 ? 'Nichts ausgewählt' : 'Nichts zu tun');
  };
  body.onChange(paintConfirm);
  paintConfirm();
  const nothing = n0 === 0;
  entry = drawer({
    title: o.title || 'Das macht VELOX bei dir', subtitle: o.subtitle || (nothing ? 'Hier gibt es nichts mehr einzustellen.' : 'Noch ist nichts passiert. Erst mit „' + (o.confirmLabel || 'Anwenden') + '“ wird es gesichert und eingestellt.'),
    icon: o.icon || 'bolt', body: body.el, footer: [cancel, confirm], label: o.title || 'Vorschau'
  });
  const r = await entry.done;
  return r && typeof r === 'object' ? r : null;
}

// ------------------------------------------------------------------ the report

const dur = (ms) => ms >= 1000 ? fmtNumber(ms / 1000, 1) + ' s' : ms + ' ms';

/**
 * The report card of a run (the job result of plan-apply). opts: names (kind:id -> name), lines (extra lines [{ icon, text, tone }]),
 * onUndone(result), onClose(), embedded (no own heading ring), title.
 */
export function planReport(ctx, run, o = {}) {
  const c = run.counts || {};
  const results = run.results || [];
  const exRes = (run.extras && run.extras.results) || [];
  const actRes = (run.actions && run.actions.results) || [];
  const names = o.names || {};
  const nameOf = (kind, id) => names[keyOf(kind, id)] || (kind === 'tweak' ? (ctx.byId.get(id) || {}).name : '') || plainId(kind, id);
  const changed = (c.ok || 0) + (c.extras || 0);
  const failedRows = results.filter(x => !x.ok).map(x => ({ name: nameOf('tweak', x.id), error: x.error })).concat(exRes.filter(x => !x.ok).map(x => ({ name: KIND_NAME[x.kind] + ': ' + nameOf(x.kind, x.id), error: x.error })));
  const mism = (run.verify && run.verify.mismatches) || [];
  const cleaned = actRes.filter(x => x.ok !== false).length;
  const freed = (run.actions && run.actions.freedBytes) || 0;
  const nothing = !changed && !cleaned && !failedRows.length;
  const undoable = !!run.undoable && !!run.runId;
  const S = { undone: false };

  const ring = h('div', { class: 'rp-ring' + (failedRows.length ? ' is-warn' : ''), 'aria-hidden': 'true' }, icon(failedRows.length ? 'alert' : 'check', 26));
  const big = h('strong', { class: 'rp-n mono', 'data-testid': 'rp-count', text: '0' });
  const title = h('h2', { class: 'rp-title', 'data-testid': 'rp-title', text: nothing ? 'Nichts zu tun.' : failedRows.length ? 'Fast geschafft.' : 'Fertig.' });
  const off = c.off || 0;
  const shown = changed || cleaned;
  const bigLabel = !changed ? (cleaned === 1 ? 'Aufräum-Aufgabe erledigt' : 'Aufräum-Aufgaben erledigt') : changed === 1 ? 'Änderung ist jetzt aktiv' : 'Änderungen sind jetzt aktiv';

  const lines = [];
  const add = (ic, text, tone, testid) => lines.push(h('li', { class: 'rp-line' + (tone ? ' is-' + tone : ''), 'data-testid': testid }, icon(ic, 16), h('span', { text })));
  if (nothing) add('check', 'Alles war schon so eingestellt. VELOX hat nichts verändert.', 'ok');
  const kinds = new Map();
  for (const x of exRes.filter(x => x.ok)) kinds.set(x.kind, (kinds.get(x.kind) || 0) + 1);
  if ((c.on || 0) && (off || kinds.size)) add('sliders', plural(c.on, 'Anpassung', 'Anpassungen') + ' eingeschaltet' + (off ? ', ' + off + ' zurückgesetzt' : ''));
  else if (off && !(c.on || 0)) add('undo', plural(off, 'Anpassung', 'Anpassungen') + ' zurückgesetzt');
  for (const [k, n] of kinds) add(KIND_ICON[k] || 'sliders', KIND_NAME[k] + ': ' + plural(n, 'Einstellung', 'Einstellungen') + ' gesetzt');
  if (cleaned) add('broom', plural(cleaned, 'Aufräum-Aufgabe', 'Aufräum-Aufgaben') + ' erledigt' + (freed > 0 ? ' – ' + fmtBytes(freed) + ' frei' : ''));
  for (const x of o.lines || []) add(x.icon || 'info', x.text, x.tone, x.testid);
  const m = run.measure;
  if (m && m.after) {
    const b = m.before; const a = m.after;
    const sc = (a.score === null || a.score === undefined) ? null : a.score;
    if (sc !== null) {
      const d = m.delta;
      const txt = b && b.score !== null && b.score !== undefined ? 'PC-Score: ' + b.score + ' → ' + sc + (d ? ' (' + (d > 0 ? '+' : '−') + Math.abs(d) + ')' : ' (unverändert)') : 'PC-Score jetzt: ' + sc;
      add('gauge', txt, d > 0 ? 'ok' : '', 'rp-measure');
    } else add('gauge', 'Für einen PC-Score ist noch zu wenig gemessen – starte den PC-Doktor.', '', 'rp-measure');
  }
  const rp = run.restorePoint || {};
  if (!nothing) add('undo', rp.created ? 'Windows-Wiederherstellungspunkt angelegt, jeder Wert gesichert.' : undoable ? 'Jeder Wert ist gesichert – zurück geht es jederzeit.' : 'Hier gibt es nichts zurückzunehmen.');
  const warn = [];
  if (failedRows.length) warn.push(h('div', { class: 'note note-warn rp-warn', 'data-testid': 'rp-failed' }, icon('alert', 15), h('div', {}, h('strong', { text: plural(failedRows.length, 'Anpassung ging', 'Anpassungen gingen') + ' nicht' }),
    h('ul', { class: 'rp-fl' }, failedRows.slice(0, 4).map(f => h('li', {}, h('span', { text: f.name }), f.error ? h('span', { class: 'muted', text: ' – ' + friendly(f.error) }) : null))), failedRows.length > 4 ? h('span', { class: 'fine', text: 'und ' + (failedRows.length - 4) + ' weitere' }) : null)));
  if (mism.length) warn.push(h('div', { class: 'note note-warn rp-warn', 'data-testid': 'rp-mismatch' }, icon('info', 15), h('span', { text: plural(mism.length, 'Wert liest', 'Werte lesen') + ' Windows anders zurück, als VELOX ihn gesetzt hat: ' + mism.slice(0, 3).map(x => nameOf('tweak', x.id)).join(', ') + (mism.length > 3 ? ' …' : '') + '. Oft wirkt das erst nach einem Neustart.' })));
  const skipped = (run.skipped ? (run.skipped.done || []).length + (run.skipped.na || []).length + (run.skipped.rejected || []).length : 0);
  const skipDetails = skipped ? h('details', { class: 'rp-skip', 'data-testid': 'rp-skipped' }, h('summary', {}, icon('chevronRight', 13), h('span', { text: plural(skipped, 'Eintrag', 'Einträge') + ' nicht angefasst' })),
    h('ul', {}, [].concat((run.skipped.rejected || []).map(x => [x, 'abgelehnt']), (run.skipped.na || []).map(x => [x, 'passt nicht']), (run.skipped.done || []).map(x => [x, 'schon so'])).slice(0, 40).map(([x, why]) =>
      h('li', {}, h('strong', { text: nameOf(x.kind || 'tweak', x.id) }), h('span', { text: ' – ' + (x.reason || why) }))))) : null;

  const undo = undoable ? button({ label: 'Alles rückgängig', icon: 'undo', variant: 'secondary', attrs: { 'data-testid': 'rp-undo' }, onClick: async () => {
    undo.disabled = true;
    const r = await ctx.plan.undo({ runId: run.runId });
    if (!r.ok) { undo.disabled = false; return; }
    S.undone = true;
    toast({ type: r.failed ? 'warn' : 'ok', title: 'Rückgängig gemacht', text: r.failed ? 'Ein Teil ließ sich nicht zurücknehmen. Details unter „Rückgängig“.' : 'Alles ist wieder wie vorher.' });
    ctx.emit('backups');
    paintUndone();
    o.onUndone && o.onUndone(r);
  } }) : null;
  const reboot = run.needs && run.needs.reboot ? button({ label: 'Jetzt neu starten', icon: 'restart', variant: 'primary', attrs: { 'data-testid': 'rp-reboot' }, onClick: () => { const chip = document.querySelector('.chip-reboot'); if (chip) chip.click(); } }) : null;
  const history = button({ label: 'Im Verlauf ansehen', icon: 'timeline', variant: 'ghost', attrs: { 'data-testid': 'rp-history' }, onClick: () => { o.onClose && o.onClose(); ctx.navigate('timeline'); } });
  const close = button({ label: 'Fertig', variant: reboot ? 'ghost' : 'primary', cls: reboot ? '' : 'btn-brand', attrs: { 'data-testid': 'rp-close' }, onClick: () => o.onClose && o.onClose() });
  const sub = h('p', { class: 'rp-sub', text: (run.label || '') + (run.durationMs ? (run.label ? ' · ' : '') + dur(run.durationMs) : '') });
  const el = h('section', { class: 'rp' + (o.embedded ? ' is-embedded' : ''), 'data-testid': 'plan-report', 'data-run': run.runId || '', 'data-state': nothing ? 'nothing' : failedRows.length ? 'partial' : 'ok', 'aria-label': 'Bericht' },
    ring, title,
    shown ? h('div', { class: 'rp-line-big' }, big, h('span', { text: bigLabel })) : null,
    nothing ? null : sub,
    h('ul', { class: 'rp-lines' }, lines), ...warn, skipDetails,
    h('div', { class: 'rp-actions' }, reboot, undo, history, close));
  if (shown) requestAnimationFrame(() => { countUp(big, shown, { from: 0 }); });

  function paintUndone() {
    el.dataset.state = 'undone';
    ring.classList.remove('is-warn'); clear(ring).appendChild(icon('undo', 24));
    title.textContent = 'Zurückgenommen.';
    for (const x of el.querySelectorAll('.rp-line-big, .rp-sub, .rp-lines, .rp-warn, .rp-skip')) x.hidden = true;
    if (reboot) reboot.hidden = true;
    el.insertBefore(h('p', { class: 'rp-lead', 'data-testid': 'rp-undone', text: 'Dein PC ist wieder auf dem Stand von vorher.' }), el.querySelector('.rp-actions'));
    close.classList.add('btn-primary', 'btn-brand');
  }
  return { el, undone: () => S.undone };
}

function friendly(msg) { return String(msg || '').split(/\s\|\s|\r?\n\s*at\s/)[0].trim(); }

/** Opens the report card as a dialog; resolves when it is closed. */
export function showReport(ctx, run, o = {}) {
  let entry;
  const view = planReport(ctx, run, Object.assign({}, o, { onClose: () => entry.close(true) }));
  const panel = h('div', { class: 'dialog dialog-wide rp-dialog', tabindex: '-1' }, view.el);
  entry = openLayer({ kind: 'dialog', panel, label: 'Bericht' });
  return Object.assign(entry.done.then(() => view), { view });
}

/** Names of everything a preview announced, for the report (kind:id -> name). */
function namesOf(pv) {
  const n = {};
  for (const w of pv.will || []) n[keyOf('tweak', w.id)] = w.name;
  for (const x of pv.extras || []) n[keyOf(x.kind, x.id)] = x.name;
  for (const a of pv.actions || []) n[keyOf('action', a.id)] = a.name;
  return n;
}

/**
 * The whole flow in one call: preview -> confirm -> run -> report. Returns null when cancelled, { ok:false } when the job did
 * not finish, else { ok:true, run, el, view }.
 */
export async function goPlan(ctx, plan, o = {}) {
  let confirmed = { plan, choices: {}, pv: null };
  if (!o.skipPreview) { confirmed = await reviewPlan(ctx, plan, o); if (!confirmed) return null; }
  if (o.beforeRun && (await o.beforeRun(confirmed)) === false) return null;   // e.g. "Vorher Detweak ausführen" leaves for that page
  const run = await ctx.plan.run(confirmed.plan, { title: o.runTitle || 'Dein PC wird eingestellt', quiet: true, autoClose: true });
  if (run.empty) return { ok: false, run, empty: true, choices: confirmed.choices };
  if (!run.ok) return { ok: false, run, choices: confirmed.choices };
  const ropts = Object.assign({}, o.report || {}, { names: confirmed.pv ? namesOf(confirmed.pv) : undefined });
  ctx.emit('backups');
  if (o.host) {
    const view = planReport(ctx, run.result, Object.assign({}, ropts, { embedded: true, onClose: () => { o.onClosed && o.onClosed(); }, onUndone: (r) => { o.onUndone && o.onUndone(r); } }));
    clear(o.host).appendChild(view.el);
    return { ok: true, run, el: view.el, view, choices: confirmed.choices };
  }
  const shown = showReport(ctx, run.result, Object.assign({}, ropts, { onUndone: o.onUndone }));
  shown.then(() => o.onClosed && o.onClosed());
  return { ok: true, run, el: shown.view.el, view: shown.view, choices: confirmed.choices, closed: shown };
}
