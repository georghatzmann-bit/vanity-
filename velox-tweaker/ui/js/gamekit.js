// Game helpers shared by the Spiele page and the Start page (Spiele-Boost): launcher names, the real art of a game
// (cover from the launcher, else its icon, else initials), the three-state "Nicht geboostet / Geboostet / Getunt",
// and the one-click boost (the existing game-boost job with all three switches on, or all off to undo).
// Nothing here has its own logic for changing the PC: boosting is core/Extras.ps1 (game-boost), tuning is core/Tuner.ps1.
import { h, avatar } from './ui.js';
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
export const isBoosted = (g) => BOOSTS.some(b => g.boost && g.boost[b.key]);
export const boostCount = (g) => BOOSTS.filter(b => g.boost && g.boost[b.key]).length;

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
  const nb = { priority: !!on, gpu: !!on, fso: !!on };
  const job = await ctx.runJob('game-boost', { path: g.path, name: g.name, source: g.source, priority: nb.priority, gpu: nb.gpu, fso: nb.fso }, { overlay: false, quiet: true });
  if (!job || job.status !== 'done') return false;
  const ng = (job.result && job.result.game) || {};
  g.boost = Object.assign({}, nb, ng.boost || {});
  if (ng.name && !g.name) g.name = ng.name;
  return true;
}

/** Plain sentence: what the boost changed for this game. */
export function boostDid(g) {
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
