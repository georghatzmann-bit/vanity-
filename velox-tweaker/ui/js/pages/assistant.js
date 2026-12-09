// "Frag VELOX" + "Problem-Doktor" (+ the "Genauer erklären" drawer of every tweak row): questions about
// THIS PC answered by the chosen KI provider (Claude Code / Claude API / Groq) or offline by the
// Smart-Analyse, ALWAYS ending in one-click action cards - stage tweaks (validated like KI-Optimierer
// plans), open a page (Gaming Lab, PC-Doktor, KI-Spiel-Tuner, Reinigung …), open a preset of the
// construction kit, run a read-only check. Backend: job "assistant" (core/Assistant.ps1). The
// conversation lives in memory for this session only (ctx.cache.assistant), it is never saved.
import { icon } from '../icons.js';
import { h, clear, button, badge, riskBadge, toast, plural, append, spinner, segmented, drawer, reducedMotion, emptyState } from '../ui.js';
import { api } from '../api.js';
import { PROVIDERS, PROVIDER_BY_ID, providerStatus, statusText, statusTone, defaultProvider, loadAiStatus, engineShort, modelName } from '../ai.js';
import { claudeCodeSetup } from './settings-ai.js';
import { composePreset } from './presets.js';

const PAGE_META = {
  lab: ['Messen', 'gauge'], doctor: ['PC-Doktor', 'shieldCheck'], tuner: ['KI-Spiel-Tuner', 'sliders'], cleanup: ['Aufräumen', 'broom'], network: ['Netzwerk', 'wifi'], gamemode: ['Spielmodus', 'bolt'],
  detweak: ['Fremd-Tweaks', 'undo'], bios: ['BIOS-Check', 'chip'], games: ['Spiele', 'gamepad'], presets: ['Pakete', 'stack'], backups: ['Verlauf', 'timeline'], timeline: ['Verlauf', 'timeline'],
  apps: ['Autostart & Apps', 'package'], tweaks: ['Anpassungen', 'sliders'], advisor: ['KI-Vorschlag', 'brain'], settings: ['Einstellungen', 'cog']
};
const CHECKS = {
  scan: ['System neu einlesen', 'refresh'], detweak: ['Fremd-Tweaks suchen', 'search'], cleanup: ['Speicherplatz messen', 'broom'], bios: ['BIOS-Check', 'chip'],
  doctor: ['PC-Doktor-Check', 'shieldCheck'], 'lab-net': ['Netz-Check', 'wifi'], 'lab-bench': ['FPS messen', 'gauge'], 'lab-monitor': ['Live-Monitor', 'hz']
};
const VERDICT = { empfohlen: ['Für deinen PC empfohlen', 'ok', 'checkCircle'], neutral: ['Kann man machen – kein Muss', 'neutral', 'info'], 'eher-nicht': ['Eher nicht', 'warn', 'alert'], 'passt-nicht': ['Passt nicht zu deinem PC', 'error', 'xCircle'] };
const LIKELY = { hoch: 3, mittel: 2, gering: 1 };
const SUGGEST_CHAT = ['Warum ruckelt FiveM bei mir?', 'Lohnt sich XMP bei mir?', 'Was bringt mir am meisten FPS?', 'Ist mein PC gut eingestellt?', 'Wie bekomme ich einen ruhigeren Ping?'];
const SUGGEST_DOC = ['Mein Spiel ruckelt alle paar Sekunden kurz', 'Der PC stürzt beim Zocken ab', 'Discord stockt, wenn ich spiele', 'Der PC braucht ewig zum Hochfahren'];

const hasPage = (id) => !!document.querySelector('#nav .nav-item[data-page="' + id + '"]');

/** Plain text with paragraphs and "- " bullets -> DOM (textContent only, no HTML). */
function richText(text) {
  const box = h('div', { class: 'ki-text' });
  let list = null;
  for (const raw of String(text || '').split(/\n/)) {
    const line = raw.trim();
    if (!line) { list = null; continue; }
    const m = /^[-•*]\s+(.*)$/.exec(line);
    if (m) { if (!list) { list = h('ul', {}); box.appendChild(list); } list.appendChild(h('li', { text: m[1] })); }
    else { list = null; box.appendChild(h('p', { text: line })); }
  }
  return box;
}

/** Runs a check action (read-only). */
function runCheck(ctx, target) {
  switch (target) {
    case 'scan': ctx.rescan(); break;
    case 'detweak': ctx.navigate('detweak', { autostart: true }); break;
    case 'cleanup': ctx.navigate('cleanup', { autostart: true }); break;
    case 'bios': ctx.navigate('bios', { autostart: true }); break;
    case 'doctor': ctx.navigate('doctor', { autostart: true }); break;
    // the network checks of the former Gaming Lab live on the Netzwerk page (VELOX 4)
    default: if (/^lab-(net|bufferbloat|dns)/.test(target)) ctx.navigate('network', { autostart: true }); else if (/^lab-/.test(target)) ctx.openAdvanced('lab', { tab: target.slice(4), autostart: true });
  }
}

/** One action card. */
export function actionCard(ctx, a) {
  const card = h('article', { class: 'ki-act', 'data-kind': a.kind, 'data-target': a.target || '' });
  const head = (ic, title) => h('div', { class: 'ki-act-head' }, h('span', { class: 'ki-act-icon' }, icon(ic, 16)), h('strong', { class: 'ki-act-title', text: title }));
  if (a.kind === 'tweaks') {
    const ts = (a.ids || []).map(id => ctx.byId.get(id)).filter(Boolean);
    const open = ts.filter(t => ctx.applicable(t) && !ctx.isApplied(t.id));
    const list = h('ul', { class: 'ki-act-list' });
    let all = false;
    const fill = () => {
      clear(list);
      (all ? ts : ts.slice(0, 4)).forEach(t => list.appendChild(h('li', {}, h('span', { class: 'ki-act-tw', text: t.name }), ctx.isApplied(t.id) ? badge('Aktiv', 'ok', 'check') : riskBadge(t.risk))));
      if (!all && ts.length > 4) { const more = h('button', { class: 'ki-more', type: 'button', text: '+ ' + (ts.length - 4) + ' weitere' }); more.addEventListener('click', () => { all = true; fill(); }); list.appendChild(h('li', {}, more)); }
    };
    fill();
    const stage = button({ label: open.length ? (open.length === 1 ? 'Vormerken' : open.length + ' vormerken') : 'Schon aktiv', icon: open.length ? 'plus' : 'check', variant: 'secondary', size: 'sm', disabled: !open.length, attrs: { 'data-testid': 'ki-stage' }, onClick: async () => {
      const n = await ctx.stageMany(open.map(t => t.id), true);
      if (!n) { toast({ type: 'info', title: 'Schon vorgemerkt', text: 'Diese Tweaks warten schon unten auf „Anwenden“.' }); return; }
      stage.disabled = true; stage.querySelector('.btn-label').textContent = 'Vorgemerkt';
      toast({ type: 'ok', title: plural(n, 'Tweak', 'Tweaks') + ' vorgemerkt', text: 'Unten in der Leiste – „Anwenden“ übernimmt sie, alles wird gesichert.', action: { label: 'Jetzt anwenden', onClick: () => ctx.applyPending() } });
    } });
    append(card, head('bolt', a.label || 'Tweaks vormerken'), a.reason ? h('p', { class: 'ki-act-why', text: a.reason }) : null, list, h('div', { class: 'ki-act-foot' }, stage));
    return card;
  }
  if (a.kind === 'page') {
    const meta = PAGE_META[a.target] || [a.target, 'arrowRight'];
    const there = hasPage(a.target);
    const go = button({ label: there ? 'Öffnen' : 'Bald verfügbar', icon: there ? 'arrowRight' : 'clock', variant: 'secondary', size: 'sm', disabled: !there, attrs: { 'data-testid': 'ki-open-' + a.target }, onClick: () => ctx.navigate(a.target, a.game ? { game: a.game } : {}) });
    append(card, head(meta[1], a.label || meta[0] + ' öffnen'), h('p', { class: 'ki-act-why', text: a.reason || '' }), a.game ? h('span', { class: 'ki-act-tag', text: a.game }) : null, h('div', { class: 'ki-act-foot' }, go));
    return card;
  }
  if (a.kind === 'preset') {
    const c = composePreset(ctx, a.target);
    const go = button({ label: 'Im Baukasten ansehen', icon: 'stack', variant: 'secondary', size: 'sm', disabled: !c, attrs: { 'data-testid': 'ki-preset' }, onClick: () => ctx.navigate('presets', { key: a.target }) });
    append(card, head('stack', a.label || 'Preset ansehen'), h('p', { class: 'ki-act-why', text: a.reason || '' }), c ? h('span', { class: 'ki-act-tag', text: c.name }) : null, h('div', { class: 'ki-act-foot' }, go));
    return card;
  }
  const meta = CHECKS[a.target] || ['Prüfen', 'search'];
  const there = /^lab-/.test(a.target) ? hasPage('lab') : ['doctor'].includes(a.target) ? hasPage('doctor') : true;
  const go = button({ label: there ? 'Prüfen' : 'Bald verfügbar', icon: there ? 'play' : 'clock', variant: 'secondary', size: 'sm', disabled: !there, attrs: { 'data-testid': 'ki-check-' + a.target }, onClick: () => runCheck(ctx, a.target) });
  append(card, head(meta[1], a.label || meta[0]), h('p', { class: 'ki-act-why', text: a.reason || '' }), h('span', { class: 'ki-act-tag', text: 'Nur lesen – ändert nichts' }), h('div', { class: 'ki-act-foot' }, go));
  return card;
}

function actionGrid(ctx, actions) {
  if (!actions || !actions.length) return null;
  return h('div', { class: 'ki-acts', 'data-testid': 'ki-actions' }, actions.map(a => actionCard(ctx, a)));
}

/** "Smart-Analyse (offline)" / "Claude Code · Sonnet" + the fallback note. */
function sourceLine(r) {
  const name = r.offline ? 'Smart-Analyse (offline)' : ((PROVIDER_BY_ID.get(r.provider) || { name: 'KI' }).name + (r.model ? ' · ' + modelName(r.model) : ''));
  return h('div', { class: 'ki-source' }, icon(r.offline ? 'cpu' : 'sparkles', 13), h('span', { text: name }));
}
function fallbackNote(r) {
  if (!r.fallback) return null;
  const n = (PROVIDER_BY_ID.get(r.fallback.provider) || { name: 'Die KI' }).name;
  return h('div', { class: 'note note-warn ki-fallback', 'data-testid': 'ki-fallback' }, icon('alert', 15),
    h('div', {}, h('strong', { text: n + ' hat nicht geantwortet' }), h('p', { text: r.fallback.error || '' }), h('p', { class: 'fine', text: 'Unten steht stattdessen die Antwort der lokalen Smart-Analyse.' })));
}

/** Provider chips (compact) - shared by the page and the explain drawer. */
function providerRow(ctx, get, set) {
  const row = h('div', { class: 'ki-provs', role: 'radiogroup', 'aria-label': 'KI auswählen', 'data-testid': 'ki-providers' });
  const render = () => {
    clear(row);
    for (const p of PROVIDERS) {
      const st = providerStatus(ctx, p.id);
      const b = h('button', { class: ['ki-prov', 'is-' + st.state], type: 'button', role: 'radio', 'aria-checked': String(get() === p.id), 'data-provider': p.id, title: p.desc },
        icon(p.icon, 14), h('span', { text: p.name }), h('span', { class: 'ki-prov-dot pst-' + statusTone(st), title: statusText(st) }));
      b.addEventListener('click', () => { set(p.id); render(); });
      row.appendChild(b);
    }
  };
  render();
  row.render = render;
  return row;
}

/** Runs the assistant job; updates the "thinking" element; resolves with the job. */
async function ask(ctx, params, thinking) {
  return ctx.runJob('assistant', params, { overlay: false, quiet: true, quietError: true, onUpdate: (j) => { if (thinking && j.step) thinking.step(j.step); } });
}

function thinkingEl(label) {
  const step = h('span', { class: 'ki-think-step', text: label });
  const cancel = button({ label: 'Abbrechen', variant: 'ghost', size: 'sm', onClick: (e) => { if (window.__velox && window.__velox.busy && window.__velox.busy.id) api.cancelJob(window.__velox.busy.id).catch(() => {}); e.currentTarget.disabled = true; } });
  const el = h('div', { class: 'ki-think', role: 'status', 'data-testid': 'ki-thinking' }, h('span', { class: 'ki-dots', 'aria-hidden': 'true' }, h('i'), h('i'), h('i')), step, cancel);
  el.step = (t) => { step.textContent = t; };
  return el;
}

export default {
  id: 'assistant', title: 'Frag VELOX', icon: 'sparkles', desc: 'Frag nach deinem PC – Antworten mit Ein-Klick-Aktionen', keywords: 'ki fragen chat assistent problem doktor hilfe warum ruckelt xmp erklären',
  mount(el, ctx, opts) {
    opts = opts || {};
    const mem = ctx.cache.assistant || (ctx.cache.assistant = { mode: 'chat', chat: [], doctor: null, doctorText: '', provider: null });
    if (opts.mode) mem.mode = opts.mode;
    let provider = mem.provider && providerStatus(ctx, mem.provider).ready ? mem.provider : defaultProvider(ctx);
    let busy = false;

    // ---------------- head: mode, provider, what the KI sees
    const mode = segmented({ label: 'Modus', value: mem.mode, cls: 'ki-mode', options: [{ value: 'chat', label: 'Frag VELOX', icon: 'sparkles' }, { value: 'doctor', label: 'Problem-Doktor', icon: 'wrench' }], onChange: (v) => { mem.mode = v; renderBody(); } });
    const provHint = h('div', { class: 'ki-prov-hint' });
    const provs = providerRow(ctx, () => provider, (id) => { provider = id; mem.provider = id; syncProv(); });
    function syncProv() {
      clear(provHint);
      const st = providerStatus(ctx, provider);
      if (!st.ready && st.state !== 'checking') {
        const cc = provider === 'claude-code' ? claudeCodeSetup(ctx, { compact: true }) : null;
        provHint.appendChild(h('div', { class: 'note note-warn' }, icon('alert', 15), h('div', {},
          h('span', { text: provider === 'claude-code' ? (st.state === 'logged-out' ? 'Claude Code ist installiert, aber nicht angemeldet.' : 'Claude Code ist noch nicht installiert.') : 'Dafür brauchst du einen API-Key' + (provider === 'groq' ? ' – bei Groq ist er kostenlos.' : '.') }),
          cc || h('div', { class: 'prov-note-act' }, button({ label: 'Key eintragen', icon: 'arrowRight', size: 'sm', variant: 'secondary', onClick: () => ctx.navigate('settings', { focus: provider }) })),
          h('p', { class: 'fine', text: 'Bis dahin antwortet die Smart-Analyse – offline und sofort.' }))));
      }
      provs.render();
    }
    const sees = h('p', { class: 'fine ki-sees', 'data-testid': 'ki-sees' });
    const fillSees = () => {
      const active = ctx.toggles().filter(t => ctx.isApplied(t.id)).length;
      sees.textContent = 'Die KI sieht nur: deine Hardware (ohne Namen), ' + plural(active, 'aktiven Tweak', 'aktive Tweaks') + ' und die Befunde der Smart-Analyse – keine Dateien, keine Passwörter. Das Gespräch wird nicht gespeichert.';
    };
    fillSees();
    const head = h('section', { class: 'card ki-head' },
      h('div', { class: 'ki-head-row' }, mode, provs), provHint, sees);
    const body = h('div', { class: 'ki-body' });
    append(el, head, body);

    // ---------------- chat
    const thread = h('div', { class: 'ki-thread', 'data-testid': 'ki-thread', 'aria-live': 'polite' });
    const input = h('textarea', { class: 'textarea ki-input', rows: 2, maxLength: 1500, placeholder: 'Frag etwas über deinen PC, z. B. „Warum ruckelt FiveM bei mir?“', 'aria-label': 'Deine Frage', 'data-testid': 'ki-input' });
    const send = button({ label: 'Fragen', icon: 'send', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'ki-send' }, onClick: () => sendChat() });
    const reset = button({ label: 'Neues Gespräch', icon: 'refresh', variant: 'ghost', size: 'sm', onClick: () => { mem.chat = []; renderBody(); input.focus(); } });
    input.addEventListener('keydown', (e) => { if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); sendChat(); } });

    function bubble(turn, animate) {
      if (turn.role === 'user') return h('div', { class: 'ki-msg ki-user' }, h('p', { text: turn.text }));
      const r = turn.result;
      const m = h('div', { class: ['ki-msg ki-bot', animate && !reducedMotion() && 'is-new'], 'data-testid': 'ki-answer' },
        h('div', { class: 'ki-bot-mark', 'aria-hidden': 'true' }, icon('sparkles', 14)),
        h('div', { class: 'ki-bot-body' }, sourceLine(r), fallbackNote(r), richText(r.answer), actionGrid(ctx, r.actions)));
      return m;
    }
    function renderThread(animateLast) {
      clear(thread);
      if (!mem.chat.length) {
        const chips = h('div', { class: 'ki-suggest' }, SUGGEST_CHAT.map(q => { const b = h('button', { class: 'ki-chip', type: 'button', text: q }); b.addEventListener('click', () => { input.value = q; sendChat(); }); return b; }));
        thread.appendChild(h('div', { class: 'ki-empty' }, emptyState({ icon: 'sparkles', title: 'Frag VELOX', text: 'Stell eine Frage zu deinem PC. Jede Antwort endet mit Aktionen, die du mit einem Klick ausführen kannst – Tweaks vormerken, messen, die passende Seite öffnen.' }), chips));
        return;
      }
      mem.chat.forEach((t, i) => thread.appendChild(bubble(t, animateLast && i === mem.chat.length - 1)));
    }
    async function sendChat() {
      const q = input.value.trim();
      if (!q || busy) { if (!q) input.focus(); return; }
      busy = true; send.disabled = true;
      const history = mem.chat.slice(-8).map(t => ({ role: t.role, text: t.role === 'user' ? t.text : t.result.answer }));
      mem.chat.push({ role: 'user', text: q });
      input.value = '';
      renderThread(false);
      const used = providerStatus(ctx, provider).ready ? provider : 'offline';
      const think = thinkingEl(used === 'offline' ? 'Die Smart-Analyse sucht eine Antwort …' : (PROVIDER_BY_ID.get(used).name + ' denkt nach …'));
      thread.appendChild(think);
      think.scrollIntoView({ block: 'nearest', behavior: reducedMotion() ? 'auto' : 'smooth' });
      const job = await ask(ctx, { mode: 'chat', provider: used, question: q, history }, think);
      busy = false; send.disabled = false;
      if (job && job.status === 'done' && job.result) mem.chat.push({ role: 'assistant', result: job.result });
      else { mem.chat.pop(); input.value = q; if (job && job.status === 'error') toast({ type: 'error', title: 'Keine Antwort', text: ctx.friendlyError(job.error) }); }
      if (!el.isConnected) return;
      renderThread(true);
      const last = thread.lastElementChild; if (last) last.scrollIntoView({ block: 'nearest', behavior: reducedMotion() ? 'auto' : 'smooth' });
    }

    // ---------------- Problem-Doktor
    const docInput = h('textarea', { class: 'textarea ki-input', rows: 4, maxLength: 1500, placeholder: 'Beschreib dein Problem in deinen Worten – wann passiert es, in welchem Spiel, was hast du schon probiert?', 'aria-label': 'Dein Problem', 'data-testid': 'doc-input', value: mem.doctorText || '' });
    const docBtn = button({ label: 'Diagnose starten', icon: 'wrench', variant: 'primary', cls: 'btn-brand', attrs: { 'data-testid': 'doc-start' }, onClick: () => diagnose() });
    const docOut = h('div', { class: 'ki-doc-out' });
    function renderDoctor(animate) {
      clear(docOut);
      const r = mem.doctor;
      if (!r) return;
      const causes = h('ol', { class: 'ki-causes', 'data-testid': 'doc-causes' }, (r.causes || []).map(c => h('li', { class: 'ki-cause' },
        h('div', { class: 'ki-cause-head' }, h('strong', { text: c.title }), h('span', { class: 'ki-likely', 'data-level': LIKELY[c.likelihood] || 2, title: 'Wahrscheinlichkeit: ' + c.likelihood }, h('i'), h('i'), h('i'), h('span', { text: c.likelihood }))),
        c.detail ? h('p', { text: c.detail }) : null)));
      const steps = h('ol', { class: 'ki-steps', 'data-testid': 'doc-steps' }, (r.steps || []).map((s, i) => h('li', { class: 'ki-step' }, h('span', { class: 'ki-step-n', text: String(i + 1) }), h('div', {}, h('strong', { text: s.title }), s.detail ? h('p', { text: s.detail }) : null))));
      append(docOut,
        h('section', { class: ['card ki-diag pad-24', animate && !reducedMotion() && 'is-new'], 'data-testid': 'doc-result' },
          sourceLine(r), fallbackNote(r),
          h('h2', { class: 'section-title', text: 'Diagnose' }), richText(r.answer),
          (r.causes || []).length ? [h('h3', { class: 'ki-sub', text: 'Wahrscheinliche Ursachen' }), causes] : null,
          (r.steps || []).length ? [h('h3', { class: 'ki-sub', text: 'Dein Plan – Schritt für Schritt' }), steps] : null),
        (r.actions || []).length ? h('div', { class: 'ki-doc-acts' }, h('h3', { class: 'ki-sub', text: 'Mit einem Klick erledigen' }), actionGrid(ctx, r.actions)) : null);
    }
    async function diagnose() {
      const q = docInput.value.trim();
      if (!q || busy) { if (!q) docInput.focus(); return; }
      busy = true; docBtn.disabled = true; mem.doctorText = q;
      const used = providerStatus(ctx, provider).ready ? provider : 'offline';
      clear(docOut);
      const think = thinkingEl(used === 'offline' ? 'Die Smart-Analyse prüft deinen PC …' : (PROVIDER_BY_ID.get(used).name + ' sucht die Ursache …'));
      docOut.appendChild(think);
      const job = await ask(ctx, { mode: 'doctor', provider: used, text: q }, think);
      busy = false; docBtn.disabled = false;
      if (job && job.status === 'done' && job.result) mem.doctor = job.result;
      else if (job && job.status === 'error') toast({ type: 'error', title: 'Keine Diagnose', text: ctx.friendlyError(job.error) });
      if (el.isConnected) renderDoctor(true);
    }

    function renderBody() {
      clear(body);
      if (mem.mode === 'doctor') {
        const chips = h('div', { class: 'ki-suggest' }, SUGGEST_DOC.map(q => { const b = h('button', { class: 'ki-chip', type: 'button', text: q }); b.addEventListener('click', () => { docInput.value = q; docInput.focus(); }); return b; }));
        append(body, h('section', { class: 'card ki-doc pad-24' },
          h('div', { class: 'ki-doc-head' }, h('span', { class: 'ki-doc-icon' }, icon('wrench', 20)), h('div', {}, h('h2', { class: 'section-title', text: 'Problem-Doktor' }), h('p', { class: 'section-desc', text: 'Sag in deinen Worten, was nicht stimmt. Du bekommst die wahrscheinlichsten Ursachen und einen Plan, den VELOX zum Großteil selbst erledigt.' }))),
          docInput, chips, h('div', { class: 'ki-doc-foot' }, h('p', { class: 'fine', text: 'Die Diagnose verändert nichts. Du entscheidest danach jeden Schritt.' }), docBtn)), docOut);
        renderDoctor(false);
      } else {
        append(body, thread, h('div', { class: 'card ki-composer' }, input, h('div', { class: 'ki-composer-foot' }, reset, h('span', { class: 'fine', text: 'Enter sendet · Umschalt+Enter neue Zeile' }), send)));
        renderThread(false);
      }
    }
    renderBody();
    syncProv();
    ctx.on('ai-status', () => { if (!el.isConnected) return; if (!mem.provider && !busy) provider = defaultProvider(ctx); syncProv(); });
    ctx.on('statuses', () => { if (el.isConnected) fillSees(); });
    loadAiStatus(ctx).catch(() => {});
    if (opts.question) { input.value = opts.question; requestAnimationFrame(() => sendChat()); }
  }
};

/** "Genauer erklären": the KI explains one tweak for THIS PC (drawer). */
export async function openExplain(ctx, tweakId) {
  const t = ctx.byId.get(tweakId);
  if (!t) return;
  let provider = (ctx.cache.assistant && ctx.cache.assistant.provider) || defaultProvider(ctx);
  if (!providerStatus(ctx, provider).ready) provider = 'offline';
  const out = h('div', { class: 'ki-explain', 'data-testid': 'explain-body' });
  const provs = providerRow(ctx, () => provider, (id) => { provider = id; run(); });
  const body = h('div', { class: 'pv' }, provs, out);
  const close = button({ label: 'Schließen', variant: 'ghost', onClick: () => d.close(false) });
  const d = drawer({ title: t.name, subtitle: 'Genauer erklärt – für deinen PC', icon: 'sparkles', body, footer: [close] });
  async function run() {
    if (!providerStatus(ctx, provider).ready) provider = 'offline';
    provs.render();
    clear(out);
    const think = thinkingEl(provider === 'offline' ? 'Die Smart-Analyse schaut sich deinen PC an …' : (PROVIDER_BY_ID.get(provider).name + ' denkt nach …'));
    out.appendChild(think);
    const job = await ask(ctx, { mode: 'explain', provider, tweakId }, think);
    clear(out);
    if (!job || job.status !== 'done' || !job.result) {
      out.appendChild(h('div', { class: 'note note-warn' }, icon('alert', 15), h('span', { text: job && job.error ? ctx.friendlyError(job.error) : 'Gerade läuft eine andere Aufgabe. Versuch es gleich noch einmal.' })));
      return;
    }
    const r = job.result;
    const v = VERDICT[r.verdict];
    append(out, sourceLine(r), fallbackNote(r),
      v ? h('div', { class: 'ki-verdict', 'data-verdict': r.verdict, 'data-testid': 'explain-verdict' }, badge(v[0], v[1], v[2])) : null,
      richText(r.answer), actionGrid(ctx, r.actions));
  }
  run();
}
