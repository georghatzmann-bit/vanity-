// KI providers (docs/ARCHITECTURE.md section 9): shared by the KI-Optimierer, the settings page and
// the Übersicht. The backend reports which provider is ready through the "ai-status" job; the
// result is kept in ctx.cache.aiStatus (rows merged by id) and announced with the "ai-status" event.

import { toast } from './ui.js';

export const PROVIDERS = [
  { id: 'claude-code', name: 'Claude Code', icon: 'sparkles', recommended: true,
    desc: 'Nutzt dein Claude-Abo (Pro oder Max) über Claude Code auf deinem PC. Kein API-Key, keine Extrakosten.' },
  { id: 'claude-api', name: 'Claude API', icon: 'key',
    desc: 'Mit deinem Anthropic-API-Key. Sehr gründlich, kostet ein paar Cent pro Analyse.' },
  { id: 'groq', name: 'Groq', icon: 'zap',
    desc: 'Kostenloser API-Key, antwortet in Sekunden. Die Vorschläge sind etwas einfacher.' },
  { id: 'offline', name: 'Smart-Analyse', icon: 'cpu',
    desc: 'Läuft komplett offline auf deinem PC, kostenlos und in Sekunden.' }
];
export const PROVIDER_BY_ID = new Map(PROVIDERS.map(p => [p.id, p]));

export const CLAUDE_CODE_MODELS = [
  { id: 'sonnet', label: 'Sonnet – schnell und sehr gut (Standard)', desc: 'Meist in 30–90 Sekunden fertig. Schont dein Nutzungslimit.' },
  { id: 'opus', label: 'Opus – gründlichste Analyse', desc: 'Dauert länger und verbraucht mehr von deinem Limit.' },
  { id: 'haiku', label: 'Haiku – am schnellsten', desc: 'Kurze, einfachere Analyse in wenigen Sekunden.' }
];

// Fallback list until "Verbindung testen" read the models the key can really use.
export const GROQ_MODELS = [
  { id: 'openai/gpt-oss-120b', label: 'GPT-OSS 120B – beste Qualität' },
  { id: 'openai/gpt-oss-20b', label: 'GPT-OSS 20B – sehr schnell' },
  { id: 'qwen/qwen3.8-27b', label: 'Qwen 3.8 27B – gut und schnell' },
  { id: 'llama-3.3-70b-versatile', label: 'Llama 3.3 70B' }
];

export const PRIVACY_TEXT = 'Was gesendet wird: nur Hardware-Daten (z. B. Prozessor, Grafikkarte, RAM) und welche Tweaks an oder aus sind. Keine Namen, keine Dateien, keine Passwörter.';

/** The known status row of a provider (from the last ai-status job), merged with the settings. */
export function providerStatus(ctx, id) {
  const s = ctx.settings || {};
  const rows = (ctx.cache.aiStatus && ctx.cache.aiStatus.rows) || {};
  const row = rows[id] || null;
  if (id === 'offline') return { id, ready: true, state: 'ready', known: true, message: 'Läuft immer, komplett offline.' };
  if (id === 'claude-api') {
    const hasKey = !!(s.claude && s.claude.hasKey);
    const failed = row && row.tested && row.ok === false && hasKey;
    return Object.assign({ id, known: true }, row || {}, { ready: hasKey, hasKey, state: !hasKey ? 'no-key' : failed ? 'error' : 'ready' });
  }
  if (id === 'groq') {
    const hasKey = !!(s.ai && s.ai.groq && s.ai.groq.hasKey);
    const failed = row && row.tested && row.ok === false && hasKey;
    return Object.assign({ id, known: true }, row || {}, { ready: hasKey, hasKey, state: !hasKey ? 'no-key' : failed ? 'error' : 'ready' });
  }
  const checking = !!ctx.cache.aiStatusLoading || ctx.cache.aiTesting === id;
  if (!row) return { id, ready: false, state: checking ? 'checking' : 'unknown', known: false, message: '' };
  return Object.assign({ known: true }, row, checking ? { state: 'checking', checking: true } : {});
}

// ------------------------------------------------------------------ Claude-Code-Freischaltung (core/AiGate.ps1)
// Everything automatic or individual needs Claude Code INSTALLED and LOGGED IN. The backend enforces it (a locked job ends as an error
// with job.gate = { needsClaudeCode, state, feature }); the pages only show the calm card "Mit Claude Code freischalten" instead of the
// button. The table of what is locked comes from the backend inside the ai-status result (cache.aiStatus.gate).

/** true when Claude Code is installed and logged in (as far as the last ai-status job knows). */
export function ccReady(ctx) { return !!providerStatus(ctx, 'claude-code').ready; }
/** true until the first ai-status answer is in (a page shows nothing locked or unlocked meanwhile). */
export function ccKnown(ctx) { const st = providerStatus(ctx, 'claude-code'); return !!st.known && st.state !== 'checking'; }
/** { account, subscription, version } of a ready Claude Code, else null. */
export function ccAccount(ctx) { const st = providerStatus(ctx, 'claude-code'); return st.ready ? { account: st.account || null, subscription: st.subscription || null, version: st.version || null } : null; }
/** One entry of the gate table: { id, label, why, jobs, planSources, phases }. */
export function ccFeature(ctx, id) { const g = ctx.cache.aiStatus && ctx.cache.aiStatus.gate; return (g && (g.features || []).find(f => f.id === id)) || null; }
/** "Claude Code: angemeldet als name@mail (Max)" - the one status line (settings, cards). */
export function ccStatusLine(ctx) {
  const st = providerStatus(ctx, 'claude-code');
  if (st.ready) return 'Claude Code: angemeldet' + (st.account ? ' als ' + st.account : '') + (st.subscription ? ' (' + st.subscription.charAt(0).toUpperCase() + st.subscription.slice(1) + ')' : '');
  if (st.state === 'checking' || st.state === 'unknown') return 'Claude Code: wird geprüft …';
  if (st.state === 'logged-out') return 'Claude Code: installiert, aber nicht angemeldet';
  if (st.state === 'missing') return 'Claude Code: nicht installiert';
  return 'Claude Code: ' + (st.message || 'Problem');
}

/** Short German status text for a provider chip / card. */
export function statusText(st) {
  switch (st.state) {
    case 'ready': return 'Bereit';
    case 'checking': return 'Wird geprüft …';
    case 'logged-out': return 'Nicht angemeldet';
    case 'missing': return 'Nicht installiert';
    case 'no-key': return 'Kein Key';
    case 'error': return 'Problem';
    case 'unknown': return 'Noch nicht geprüft';
    default: return st.ready ? 'Bereit' : 'Nicht bereit';
  }
}
export function statusTone(st) {
  return st.state === 'ready' ? 'ok' : st.state === 'checking' || st.state === 'unknown' ? 'neutral' : st.state === 'error' ? 'error' : 'warn';
}

/** The provider a fresh KI-Optimierer starts with: the user's choice if ready, else the best ready one. */
export function defaultProvider(ctx) {
  const pick = [ctx.cache.engine, ctx.settings.ai && ctx.settings.ai.provider].filter(Boolean);
  for (const id of pick) if (PROVIDER_BY_ID.has(id) && providerStatus(ctx, id).ready) return id;
  for (const p of PROVIDERS) if (providerStatus(ctx, p.id).ready) return p.id;
  return 'offline';
}

/**
 * Runs the ai-status job. test = 'claude-code' | 'claude-api' | 'groq' runs that provider's free
 * connection test. Background runs never block a job the user starts. Resolves with the result or null.
 */
export async function loadAiStatus(ctx, { test = '', force = false, background = false } = {}) {
  const c = ctx.cache;
  if (!test && !force && c.aiStatus && c.aiStatus.at && Date.now() - c.aiStatus.at < 5 * 60 * 1000) return c.aiStatus;
  if (!test && c.aiStatusLoading) return c.aiStatusLoading;
  let done;
  const promise = new Promise(r => { done = r; });
  if (test) c.aiTesting = test; else c.aiStatusLoading = promise;
  ctx.emit('ai-status');
  let res = null;
  try {
    // another job (the first scan, an apply …) runs: check right after it instead of giving up
    for (let i = 0; i < 300 && ctx.busy && !ctx.busy.background; i++) await new Promise(r => setTimeout(r, 400));
    const job = await ctx.runJob('ai-status', test ? { test } : {}, { overlay: false, quiet: true, background: !test || background, quietBusy: !test || background });
    res = job && job.status === 'done' ? job.result : null;
    if (res) {
      const rows = Object.assign({}, (c.aiStatus && c.aiStatus.rows) || {});
      for (const r of res.providers || []) rows[r.id] = r;
      const fresh = !test || test === 'claude-code';
      c.aiStatus = { at: fresh ? Date.now() : ((c.aiStatus && c.aiStatus.at) || 0), rows, gate: res.gate || (c.aiStatus && c.aiStatus.gate) || null };
    }
  } finally {
    if (test) c.aiTesting = null; else c.aiStatusLoading = null;
    done(res);
    ctx.emit('ai-status');
  }
  return res;
}

const CC_MODEL_NAMES = { sonnet: 'Sonnet', opus: 'Opus', haiku: 'Haiku' };
/** "Claude Opus 5.5", "Sonnet", "openai/gpt-oss-120b" -> a readable model name. */
export function modelName(m) {
  if (!m) return '';
  if (CC_MODEL_NAMES[m]) return CC_MODEL_NAMES[m];
  const c = /^claude-(opus|sonnet|haiku|fable)-(\d+)-(\d+)/.exec(m);
  if (c) return 'Claude ' + c[1][0].toUpperCase() + c[1].slice(1) + ' ' + c[2] + '.' + c[3];
  const g = GROQ_MODELS.find(x => x.id === m);
  if (g) return g.label.split(' – ')[0];
  return m;
}

/** Provider id of an advisorResult (engine 'claude' = the Claude API, 'local' = Smart-Analyse). */
export function resultProvider(r) {
  if (!r) return 'offline';
  if (r.provider) return r.provider;
  return r.engine === 'claude' ? 'claude-api' : r.engine === 'local' ? 'offline' : (r.engine || 'offline');
}
/** "Claude Code · Claude Sonnet 5.5", "Smart-Analyse (offline)" */
export function engineLabel(r) {
  const id = resultProvider(r);
  if (id === 'offline') return 'Smart-Analyse (offline)';
  const p = PROVIDER_BY_ID.get(id);
  return (p ? p.name : id) + (r && r.model ? ' · ' + modelName(r.model) : '');
}
export function engineShort(r) {
  const id = resultProvider(r);
  return id === 'offline' ? 'Smart-Analyse' : (PROVIDER_BY_ID.get(id) || { name: 'KI' }).name;
}

// ------------------------------------------------------------------ Presets & KI: Claude Code one-click setup
// "Claude Code für mich installieren" (job cc-install: the official installer as the desktop user,
// live output, cancel) and "Jetzt anmelden" (job cc-login: a visible PowerShell window runs
// "claude auth login"; then "claude auth status" is polled until the login is there).

/** Installs Claude Code. Resolves true when it is installed afterwards. */
export async function installClaudeCode(ctx) {
  const job = await ctx.runJob('cc-install', {}, { title: 'Claude Code wird installiert', subtitle: 'Offizielles Installationsprogramm von Anthropic – ohne Adminrechte, nur für dein Windows-Konto.', keepOpen: true, quiet: true });
  if (!job || job.status !== 'done' || !job.result) return false;
  const st = job.result.status;
  if (st) {
    const rows = Object.assign({}, (ctx.cache.aiStatus && ctx.cache.aiStatus.rows) || {}, { 'claude-code': st });
    ctx.cache.aiStatus = { at: Date.now(), rows };
    ctx.emit('ai-status');
  }
  toast({ type: 'ok', title: job.result.alreadyInstalled ? 'Claude Code ist schon da' : 'Claude Code ist installiert', text: st && st.ready ? 'Du kannst es sofort nutzen.' : 'Jetzt noch anmelden – dafür gibt es den Knopf „Jetzt anmelden“.' });
  return !!(st && st.installed);
}

/** Opens the login window and polls "claude auth status" (every 4 s, at most 5 min). */
export async function loginClaudeCode(ctx) {
  const c = ctx.cache;
  const job = await ctx.runJob('cc-login', {}, { overlay: false, quiet: true });
  if (!job || job.status !== 'done' || !job.result) return false;
  c.ccLogin = { active: true, startedAt: Date.now(), steps: job.result.steps || [], opened: !!job.result.opened, simulated: !!job.result.simulated };
  ctx.emit('ai-status');
  pollLogin(ctx);
  return true;
}

/** One manual check ("Fertig, prüfen"). Resolves true when logged in. */
export async function checkClaudeLogin(ctx) {
  await loadAiStatus(ctx, { test: 'claude-code' });
  const ok = providerStatus(ctx, 'claude-code').ready;
  if (ok && ctx.cache.ccLogin) { ctx.cache.ccLogin = null; ctx.emit('ai-status'); }
  return ok;
}

export function stopLoginPoll(ctx) { if (ctx.cache.ccLogin) { ctx.cache.ccLogin = null; ctx.emit('ai-status'); } }

async function pollLogin(ctx) {
  const c = ctx.cache;
  const me = c.ccLogin;
  while (c.ccLogin === me && me && me.active && Date.now() - me.startedAt < 5 * 60 * 1000) {
    await new Promise(r => setTimeout(r, 4000));
    if (c.ccLogin !== me) return;
    if (ctx.busy && !ctx.busy.background) continue;
    await loadAiStatus(ctx, { test: 'claude-code', background: true });
    if (providerStatus(ctx, 'claude-code').ready) {
      c.ccLogin = null;
      ctx.emit('ai-status');
      toast({ type: 'ok', title: 'Claude Code ist angemeldet', text: 'Du kannst es jetzt beim KI-Vorschlag und bei „Frag VELOX“ nutzen.' });
      return;
    }
  }
  if (c.ccLogin === me) { me.active = false; me.timedOut = true; ctx.emit('ai-status'); }
}
