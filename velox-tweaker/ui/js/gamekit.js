// Game helpers shared by the Spiele page and the Start page (Spiele-Boost): launcher names, the real art of a game
// (cover from the launcher, else its icon, else initials), the three-state "Nicht geboostet / Geboostet / Getunt",
// and the one-click boost (the existing game-boost job with all three switches on, or all off to undo).
// Nothing here has its own logic for changing the PC: boosting is core/Extras.ps1 (game-boost), tuning is core/Tuner.ps1.
import { h, avatar, plural, toast } from './ui.js';
import { request } from './api.js';
import { preBlur } from './perf.js';

// launcher id -> label + a small colour dot (text badges only, no launcher logos)
export const SOURCES = {
  steam: { label: 'Steam', dot: '#66C0F4' }, epic: { label: 'Epic Games', dot: '#D9DEE7' }, gog: { label: 'GOG', dot: '#B98CFF' },
  ubisoft: { label: 'Ubisoft', dot: '#3D8BFF' }, ea: { label: 'EA', dot: '#FF5A5F' }, battlenet: { label: 'Battle.net', dot: '#36A3FF' },
  riot: { label: 'Riot', dot: '#FF5864' }, xbox: { label: 'Xbox', dot: '#5DC21E' }, rockstar: { label: 'Rockstar', dot: '#FCAF17' },
  fivem: { label: 'FiveM & Co.', dot: '#F7567C' }, minecraft: { label: 'Minecraft', dot: '#7BC24F' }, roblox: { label: 'Roblox', dot: '#E8EAF0' },
  other: { label: 'Weitere', dot: '#9AA3B2' }, manual: { label: 'Manuell', dot: '#9AA3B2' }
};
export const SOURCE_ORDER = Object.keys(SOURCES);
// older backends sent source "running" for a game found only as a running process
export const srcKey = (s) => { const k = String(s || '').toLowerCase(); return k === 'manuell' ? 'manual' : k === 'running' ? 'other' : (k || 'other'); };
export const sourceInfo = (s) => SOURCES[srcKey(s)] || { label: String(s), dot: '#9AA3B2' };
export const norm = (s) => String(s || '').toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '');
export function initials(name) {
  return String(name).replace(/[^A-Za-z0-9ÄÖÜäöü ]/g, '').split(/\s+/).filter(Boolean).slice(0, 2).map(w => w[0]).join('').toUpperCase() || '?';
}

export const BOOSTS = [
  { key: 'priority', label: 'Hohe CPU-Priorität', short: 'Vorrang für das Spiel', desc: 'Vorrang vor Hintergrund-Programmen', icon: 'cpu' },
  { key: 'gpu', label: 'Grafikkarte: Höchstleistung', short: 'Schnellste Grafikkarte', desc: 'Immer die schnellste Grafikkarte nutzen', icon: 'gpu' },
  { key: 'fso', label: 'Vollbild-Optimierung aus', short: 'Echtes Vollbild', desc: 'Echtes Vollbild, weniger Verzögerung', icon: 'monitor' }
];
// VELOX 4: boosted = one of the three Windows switches is on, or the game's profile has effects VELOX applied (game list: g.profile)
export const isBoosted = (g) => BOOSTS.some(b => g.boost && g.boost[b.key]) || !!(g.profile && g.profile.applied > 0 && g.profile.level !== 'off');
export const boostCount = (g) => BOOSTS.filter(b => g.boost && g.boost[b.key]).length;

// ------------------------------------------------------------------ VELOX 4: names, families, variants (core/Games.ps1)
/** What the card calls the game: the user's own name, else the base game's name for a variant (the variant gets its own chip), else the detected name. */
export function displayName(g) {
  if (g.own && g.own.name) return g.name;
  return (g.variant && g.variant.baseName) || g.name;
}
/** "Kapitel 2 · Season 2 · Version 12.41" of a variant (empty without any). */
export function variantMeta(g) {
  const v = g.variant;
  if (!v) return '';
  return [v.season, v.version ? 'Version ' + v.version : ''].filter(Boolean).join(' · ');
}
export const LEVEL_LABEL = { auto: 'Auto', custom: 'Angepasst', ki: 'KI', off: '' };
/** Risk of an effect in the backend's words (safe | low | moderate | risky) -> label + tone of a .badge */
export const EFFECT_RISK = { safe: { label: 'Sicher', tone: 'ok' }, low: { label: 'Gering', tone: 'neutral' }, moderate: { label: 'Mittel', tone: 'warn' }, risky: { label: 'Riskant', tone: 'error' } };
export function fmtBytes(n) {
  n = Number(n) || 0;
  if (n >= 1073741824) return (n / 1073741824).toFixed(1).replace('.', ',') + ' GB';
  if (n >= 1048576) return Math.round(n / 1048576) + ' MB';
  return Math.max(1, Math.round(n / 1024)) + ' KB';
}
/** Copies what a profile answer says about this game into the game entry (boost switches, level, count). */
export function applyProfileTo(g, prof) {
  if (!prof) return g;
  const eff = (id) => (prof.effects || []).find(e => e.id === id);
  g.boost = Object.assign({}, g.boost, { priority: !!(eff('priority') || {}).applied, gpu: !!(eff('gpu') || {}).applied, fso: !!(eff('fso') || {}).applied });
  const n = prof.summary ? Number(prof.summary.applied) || 0 : 0;
  g.profile = { level: n > 0 ? prof.level : 'off', applied: n, ki: !!prof.ki };
  return g;
}
/** One plain sentence about the outcome of game-profile-apply. */
export function applyLine(r) {
  const parts = [];
  const a = (r.applied || []).length, b = (r.reverted || []).length, w = (r.waiting || []).length, f = (r.failed || []).length;
  if (a) parts.push(plural(a, 'Wirkung', 'Wirkungen') + ' angewendet');
  if (b) parts.push(plural(b, 'Wirkung', 'Wirkungen') + ' zurückgenommen');
  if (w) parts.push(w + ' wartet (' + (r.waiting[0].why || 'Spiel schließen') + ')');
  if (f) parts.push(f + ' nicht möglich');
  return parts.join(' · ') || 'Es gab nichts zu ändern';
}

// ------------------------------------------------------------------ art
// <img> cannot send the X-Velox-Token header; the art endpoint takes the token as ?t= instead.
function token() { try { return sessionStorage.getItem('velox.token') || ''; } catch { return ''; } }
export function artUrl(g, kind) {
  const t = token();
  if (!t || !g.id) return null;
  return '/api/game-art/' + encodeURIComponent(g.id) + '?kind=' + kind + '&v=' + encodeURIComponent((g.art && g.art.v) || '') + '&t=' + encodeURIComponent(t);
}
export const coverUrlOf = (g) => (g.art && g.art.cover ? artUrl(g, 'cover') : null);
export const iconUrlOf = (g) => (g.art && g.art.icon ? artUrl(g, 'icon') : null);

/** <img> that tells its banner/slot when it loaded or failed. */
function img(src, cls, onLoad, onError) {
  const el = h('img', { class: cls, alt: '', decoding: 'async', loading: 'lazy', attrs: { draggable: 'false' } });
  el.addEventListener('load', () => onLoad && onLoad(el), { once: true });
  el.addEventListener('error', () => onError && onError(el), { once: true });
  el.src = src;
  return el;
}

/**
 * Banner of a card: cover art (wide header, or a tall capsule as poster on its own blurred copy),
 * else the game icon big and blurred, else a gradient with the initials. Shimmer while loading;
 * a failed image falls back one step.
 */
export function banner(g, coverUrl, iconUrl) {
  const el = h('div', { class: 'gc-art', 'aria-hidden': 'true' },
    h('div', { class: 'gc-fallback' }, h('span', { class: 'gc-initials', text: initials(g.name) }), h('span', { class: 'gc-title', text: g.name })));
  const done = () => { el.classList.remove('is-loading'); el.classList.add('is-loaded'); };
  const iconStage = () => {
    if (!iconUrl) { el.dataset.art = 'none'; done(); return; }
    el.dataset.art = 'icon';
    el.classList.add('is-loading');
    const glow = img(iconUrl, 'gc-icon-glow', null, null);
    const big = img(iconUrl, 'gc-icon-big', done, () => { glow.remove(); big.remove(); el.dataset.art = 'none'; done(); });
    el.append(glow, big);
  };
  if (coverUrl) {
    el.dataset.art = 'cover';
    el.classList.add('is-loading');
    const tall = g.art && g.art.shape === 'tall';
    el.classList.toggle('is-tall', tall);
    const parts = [];
    const fail = () => { for (const p of parts) p.remove(); el.classList.remove('is-tall'); iconStage(); };
    if (tall) parts.push(img(coverUrl, 'gc-cover-blur', preBlur, null));   // Tempo: blurred once on a small canvas, no CSS blur per paint
    parts.push(img(coverUrl, tall ? 'gc-poster' : 'gc-cover', done, fail));
    el.append(...parts);
  } else iconStage();
  el.appendChild(h('div', { class: 'gc-shade' }));
  return el;
}

/** Small icon next to the name: the game icon, or the gradient avatar when there is none. */
export function iconSlot(g, iconUrl) {
  const slot = h('div', { class: 'gc-icon' });
  if (!iconUrl) { slot.appendChild(avatar(g.name, 48)); slot.classList.add('is-avatar'); return slot; }
  slot.classList.add('is-loading');
  slot.appendChild(img(iconUrl, 'gc-icon-img', () => slot.classList.remove('is-loading'), (el) => {
    el.remove(); slot.classList.remove('is-loading'); slot.classList.add('is-avatar'); slot.appendChild(avatar(g.name, 48));
  }));
  return slot;
}

// ------------------------------------------------------------------ state: Nicht geboostet / Geboostet / Getunt
export const STATE_LABEL = { off: 'Nicht geboostet', boosted: 'Geboostet', tuned: 'Getunt' };

/** Games the KI-Spiel-Tuner changed and did not take back: a Set of game ids (and lower-case names as fallback). */
export function tunedSet(ctx) {
  const set = new Set();
  const st = ctx.cache.tunerState;
  for (const r of (st && st.recent) || []) {
    if (r && (r.status === 'applied' || r.status === 'measured')) { if (r.gameId) set.add(String(r.gameId)); if (r.name) set.add('name:' + norm(r.name)); }
  }
  return set;
}
export async function loadTuned(ctx, { force } = {}) {
  if (ctx.cache.tunerState && !force) return ctx.cache.tunerState;
  try { ctx.cache.tunerState = await request('GET', '/api/tuner/state', undefined, { quietNetwork: true, timeout: 5000 }); } catch { ctx.cache.tunerState = ctx.cache.tunerState || { recent: [] }; }
  return ctx.cache.tunerState;
}
export function gameState(ctx, g) {
  const t = tunedSet(ctx);
  if (t.has(String(g.id)) || t.has('name:' + norm(g.name))) return 'tuned';
  return isBoosted(g) ? 'boosted' : 'off';
}

/**
 * After "Rückgängig" the CPU priority can still be on because an Anpassung owns it (core/Extras.ps1: "Hohe CPU-Priorität bleibt an: sie kommt
 * vom Tweak ..."; set by a Paket or the KI-Vorschlag). VELOX does not undo another owner's switch from here: say so honestly and show the
 * way instead of "wieder normal". Returns true when it said so (the caller shows no success toast).
 */
export function explainTweakKeepsBoost(ctx, g) {
  const tw = isBoosted(g) && g.boost && g.boost.priorityTweak ? ctx.byId.get(String(g.boost.priorityTweak)) : null;
  if (!tw) return false;
  toast({ type: 'info', title: g.name + ' bleibt geboostet', text: 'Der Vorrang kommt von der Anpassung „' + tw.name + '“. Setz sie dort zurück, wenn du ihn nicht mehr willst.',
    action: { label: 'Anpassung öffnen', onClick: () => ctx.navigate('tweaks', { query: tw.name }) } });
  return true;
}

/** Boosted games first, then by name. */
export function sortGames(list) {
  return list.slice().sort((a, b) => (Number(isBoosted(b)) - Number(isBoosted(a))) || String(a.name).localeCompare(String(b.name), 'de', { sensitivity: 'base' }));
}

// ------------------------------------------------------------------ detection (one at a time, shared)
/** The detected games (cached in ctx.cache.games). Resolves with the list; never throws. */
export function loadGames(ctx) {
  if (ctx.cache.games) return Promise.resolve(ctx.cache.games);
  if (ctx.cache._gamesLoad) return ctx.cache._gamesLoad;
  const run = async () => {
    // the start-up scan goes first (a second job would be refused with "Bitte kurz warten")
    if (ctx.scanning) await new Promise((resolve) => { const off = ctx.on('scanning', (on) => { if (!on) { off(); resolve(); } }); });
    if (ctx.cache.games) return ctx.cache.games;
    let job = null;
    for (let i = 0; i < 3 && !job; i++) {
      job = await ctx.runJob('games-detect', {}, { overlay: false, quiet: true, quietBusy: true, background: true });
      if (!job && ctx.busy) await new Promise((resolve) => ctx.whenIdle(resolve));
      else if (!job) break;
    }
    if (ctx.cache.games) return ctx.cache.games;
    ctx.cache.games = job && job.status === 'done' ? ((job.result && job.result.games) || []) : (ctx.settings.games || []).slice();
    // VELOX 4: what else the detection found (engine families, hidden games, hints) - the Spiele page reads it
    if (job && job.status === 'done' && job.result) {
      ctx.cache.gameMeta = { families: job.result.families || [], hiddenGames: job.result.hiddenGames || [], suggestions: job.result.suggestions || [] };
      ctx.cache.gameFamilies = ctx.cache.gameMeta.families;
    }
    return ctx.cache.games;
  };
  ctx.cache._gamesLoad = run().finally(() => { ctx.cache._gamesLoad = null; });
  return ctx.cache._gamesLoad;
}

// ------------------------------------------------------------------ boosting
/**
 * One click: all three boosts on (the safe profile of core/Extras.ps1 game-boost: CPU priority, fastest GPU,
 * real fullscreen) or all off = back to the Windows default. Updates g.boost; resolves true when the job worked.
 */
export async function boostGame(ctx, g, on) {
  // VELOX 4: the game's own profile (level Auto: what fits this game's family and this PC) - or all off = back to Windows default
  if (g.id) {
    const pj = await ctx.runJob('game-profile-apply', { id: g.id, level: on ? 'auto' : 'off' }, { overlay: false, quiet: true });
    if (!pj || pj.status !== 'done') return false;
    const r = pj.result || {};
    applyProfileTo(g, r.profile);
    g.lastApply = r;
    if (!on) await revertLegacySwitches(ctx, g);
    return r.ok !== false;
  }
  const nb = { priority: !!on, gpu: !!on, fso: !!on };
  const job = await ctx.runJob('game-boost', { path: g.path, name: g.name, source: g.source, priority: nb.priority, gpu: nb.gpu, fso: nb.fso }, { overlay: false, quiet: true });
  if (!job || job.status !== 'done') return false;
  const ng = (job.result && job.result.game) || {};
  g.boost = Object.assign({}, nb, ng.boost || {});
  if (ng.name && !g.name) g.name = ng.name;
  return true;
}

/**
 * The three Windows switches may be on although VELOX's profile did not set them (VELOX 3 boosted with them alone, or Windows had them):
 * "Rückgängig" puts them back to the Windows default like before. Resolves true when nothing is left on.
 */
export async function revertLegacySwitches(ctx, g) {
  if (!g.path || !BOOSTS.some(b => g.boost && g.boost[b.key])) return true;
  const job = await ctx.runJob('game-boost', { path: g.path, name: g.name, source: g.source, priority: false, gpu: false, fso: false }, { overlay: false, quiet: true });
  if (!job || job.status !== 'done') return false;
  g.boost = Object.assign({}, g.boost, { priority: false, gpu: false, fso: false }, ((job.result && job.result.game) || {}).boost || {});
  return !BOOSTS.some(b => g.boost[b.key]);
}

/** Plain sentence: what the boost changed for this game. */
export function boostDid(g) {
  if (g.profile && g.profile.applied > 0 && g.profile.level !== 'off') return plural(g.profile.applied, 'Wirkung', 'Wirkungen') + ' aktiv' + (LEVEL_LABEL[g.profile.level] ? ' (' + LEVEL_LABEL[g.profile.level] + ')' : '');
  const on = BOOSTS.filter(b => g.boost && g.boost[b.key]).map(b => b.short);
  return on.length ? on.join(' · ') : '';
}
export const BOOST_NOTE = 'Gilt ab dem nächsten Start des Spiels.';
export const UNBOOST_NOTE = 'Zurück auf Windows-Standard.';

/** Opens the KI-Spiel-Tuner for this game (a tab behind "Erweitert" of the area Spiele). */
export function tuneGame(ctx, g) {
  const game = { id: g.id, name: g.name, path: g.path, source: g.source };
  return ctx.openAdvanced('tuner', { game });
}
