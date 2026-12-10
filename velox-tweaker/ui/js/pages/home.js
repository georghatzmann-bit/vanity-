// Start: what the owner sees in the first five seconds. One state line (with the last change and "Rückgängig"), one big
// action ("PC optimieren" = the package that fits, ui/js/optimize.js), the two other ways in - ask the KI, or let the KI
// build a plan from a wish in words - and the Spiele-Boost (the first games as tiles: tap, "Boosten", done).
// Start OWNS none of this (docs/V4-ARCHITECTURE.md section 3): it launches the Plan-Motor, links to the pages that own
// the rest and shows summaries. "Erweitert" adds the system cards (overview.js).
import { icon } from '../icons.js';
import { h, clear, button, emptyState, plural, toast, fmtRelative, fmtDate, spinner } from '../ui.js';
import { request } from '../api.js';
import { mountOptimizeCard } from '../optimize.js';
import { mountFirstCard } from '../hints.js';
import { mountRoadmapCard } from '../roadmap.js';
import {
  loadGames, loadTuned, gameState, STATE_LABEL, sortGames, boostGame, explainTweakKeepsBoost, boostDid, BOOST_NOTE, UNBOOST_NOTE, isBoosted,
  banner, coverUrlOf, iconUrlOf, sourceInfo, tuneGame
} from '../gamekit.js';

const pad = (n) => String(n).padStart(2, '0');
/** "heute, 14:02" / "gestern, 09:15" / "03.12.2026, 18:40" */
export function whenWords(iso) {
  const d = new Date(iso);
  if (isNaN(d.getTime())) return '';
  const t = new Date(); const y = new Date(); y.setDate(t.getDate() - 1);
  const same = (a, b) => a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
  const hm = pad(d.getHours()) + ':' + pad(d.getMinutes());
  if (same(d, t)) return 'heute, ' + hm;
  if (same(d, y)) return 'gestern, ' + hm;
  return pad(d.getDate()) + '.' + pad(d.getMonth() + 1) + '.' + d.getFullYear() + ', ' + hm;
}

/** "Preset: PC optimieren" -> "PC optimieren" (the prefix is for the Verlauf of Profi). */
const plainTitle = (t) => String(t || 'Änderung').replace(/^(Preset|Einrichtung|Profil|KI|Smart)[^:]{0,12}:\s*/, '').replace(/^Detweak:\s*fremde Tweaks/i, 'Fremd-Tweaks').replace(/\bDetweak\b/g, 'Fremd-Tweaks');   // older journals still carry the retired word

/** One game tile: art, name, launcher, state, the one button and "Anpassen". */
export function gameTile(ctx, g, { onChange } = {}) {
  const info = sourceInfo(g.source);
  const art = h('div', { class: 'gt-art' }, banner(g, coverUrlOf(g), iconUrlOf(g)));
  const chip = h('span', { class: 'gt-chip', 'data-testid': 'game-state' });
  const did = h('p', { class: 'gt-did' });
  const btn = button({ label: 'Boosten', icon: 'bolt', variant: 'primary', size: 'sm', cls: 'gt-boost', attrs: { 'data-testid': 'game-boost-btn' } });
  const adjust = button({ label: 'Anpassen', icon: 'sliders', variant: 'ghost', size: 'sm', cls: 'gt-adjust', attrs: { 'data-testid': 'game-adjust', title: 'Der KI-Spiel-Tuner stellt ' + g.name + ' im Detail ein' }, onClick: () => tuneGame(ctx, g) });
  const card = h('article', { class: 'gt', 'data-game': g.id || g.exe || g.path, 'data-source': info.label, 'aria-label': g.name },
    art,
    h('div', { class: 'gt-body' },
      h('div', { class: 'gt-top' }, h('h3', { class: 'gt-name', text: g.name, title: g.name }), chip),
      h('div', { class: 'gt-store' }, h('span', { class: 'gc-dot', style: { '--dot': info.dot } }), h('span', { text: info.label }), g.running ? h('span', { class: 'gc-live', text: 'läuft' }) : null),
      did,
      h('div', { class: 'gt-actions' }, btn, adjust)));

  function paint() {
    const st = gameState(ctx, g);
    card.dataset.state = st;
    chip.textContent = STATE_LABEL[st];
    chip.dataset.state = st;
    const boosted = isBoosted(g);
    did.textContent = st === 'tuned' ? 'Vom KI-Spiel-Tuner eingestellt' + (boosted ? ' · ' + boostDid(g) : '') : boosted ? boostDid(g) : 'Ein Klick stellt Priorität, Grafikkarte und Vollbild passend ein.';
    clear(btn).append(icon(boosted ? 'undo' : 'bolt', 15), h('span', { class: 'btn-label', text: boosted ? 'Rückgängig' : 'Boosten' }));
    btn.classList.toggle('btn-primary', !boosted); btn.classList.toggle('btn-brand', !boosted); btn.classList.toggle('btn-secondary', boosted);
    btn.setAttribute('aria-label', (boosted ? 'Boost zurücknehmen: ' : 'Boosten: ') + g.name);
    btn.setAttribute('aria-pressed', String(boosted));
    btn.dataset.boosted = String(boosted);
  }
  async function toggle() {
    if (btn.disabled) return;
    const on = !isBoosted(g);
    btn.disabled = true; btn.setAttribute('aria-busy', 'true');
    let ok = false;
    try { ok = await boostGame(ctx, g, on); } finally { btn.disabled = false; btn.removeAttribute('aria-busy'); }
    if (!ok) return;
    paint();
    ctx.emit('games', g);
    if (!on && explainTweakKeepsBoost(ctx, g)) { onChange && onChange(g, on); return; }
    toast({
      type: 'ok', title: on ? g.name + ' ist geboostet' : g.name + ' ist wieder normal',
      text: on ? boostDid(g) + '. ' + BOOST_NOTE : UNBOOST_NOTE,
      action: on ? { label: 'Rückgängig', onClick: () => { if (isBoosted(g)) toggle(); } } : null
    });
    onChange && onChange(g, on);
  }
  btn.addEventListener('click', toggle);
  paint();
  card.repaint = paint;
  return card;
}

/** The Spiele-Boost card: the detected games as tiles. */
export function mountGameBoost(ctx, { limit = 6 } = {}) {
  const grid = h('div', { class: 'gt-grid', 'data-testid': 'home-games' });
  const all = h('button', { class: 'more-link', type: 'button', 'data-testid': 'home-all-games', hidden: true, onClick: () => ctx.navigate('games') }, h('span', { text: 'Alle Spiele' }), h('span', { class: 'more-arrow', 'aria-hidden': 'true', text: '→' }));
  const el = h('section', { class: 'card gb-card', 'data-testid': 'home-gameboost', 'aria-label': 'Spiele-Boost' },
    h('div', { class: 'gb-head' },
      h('div', {}, h('h2', { class: 'section-title', text: 'Spiele-Boost' }), h('p', { class: 'section-desc', text: 'Spiel wählen, boosten, fertig. Jederzeit mit einem Klick zurück.' })),
      all),
    grid);
  let alive = true;

  function skeleton() {
    clear(grid);
    for (let i = 0; i < 3; i++) grid.appendChild(h('div', { class: 'gt is-loading', 'aria-hidden': 'true' }, h('div', { class: 'gt-art skel' }), h('div', { class: 'gt-body' }, h('div', { class: 'skel', style: { width: '60%', height: '16px' } }), h('div', { class: 'skel', style: { width: '40%', height: '12px' } }))));
  }
  function render() {
    if (!alive || !el.isConnected) return;
    const games = ctx.cache.games;
    clear(grid);
    if (!games) { skeleton(); return; }
    all.hidden = games.length <= limit;
    all.querySelector('span').textContent = 'Alle ' + games.length + ' Spiele';
    if (!games.length) {
      grid.appendChild(h('div', { class: 'gt-empty' }, emptyState({
        icon: 'gamepad', title: 'Noch keine Spiele gefunden',
        text: 'VELOX sucht in Steam, Epic, Xbox, Rockstar, FiveM und weiteren Launchern. Du kannst auch eine .exe selbst hinzufügen.',
        action: h('div', { class: 'gt-empty-actions' },
          button({ label: 'Erneut suchen', icon: 'search', variant: 'secondary', size: 'sm', attrs: { 'data-testid': 'home-games-detect' }, onClick: async () => { ctx.cache.games = null; render(); await loadGames(ctx); render(); } }),
          button({ label: 'Spiel hinzufügen', icon: 'plus', variant: 'primary', size: 'sm', onClick: () => ctx.navigate('games') }))
      })));
      return;
    }
    for (const g of sortGames(games).slice(0, limit)) grid.appendChild(gameTile(ctx, g));
  }
  render();
  const offs = [ctx.on('games', () => { for (const t of grid.querySelectorAll('.gt[data-game]')) if (t.repaint) t.repaint(); })];
  loadGames(ctx).then(() => { render(); return loadTuned(ctx); }).then(() => { for (const t of grid.querySelectorAll('.gt[data-game]')) if (t.repaint) t.repaint(); });
  return { el, destroy() { alive = false; offs.forEach(o => o()); } };
}

/** State line + last change. */
export function mountStatus(ctx) {
  const dot = h('span', { class: 'hs-dot', 'aria-hidden': 'true' });
  const main = h('p', { class: 'hs-main', 'data-testid': 'home-status' });
  const scoreBtn = h('button', { class: 'hs-score', type: 'button', 'data-testid': 'home-score', hidden: true, title: 'PC-Score ansehen', onClick: () => ctx.navigate('doctor') });
  const last = h('div', { class: 'hs-last', 'data-testid': 'home-last' });
  const el = h('section', { class: 'home-status', 'aria-label': 'Zustand deines PCs' }, h('div', { class: 'hs-row' }, dot, main, scoreBtn), last);
  const S = { events: null, score: null };
  let alive = true;

  function paint() {
    if (!alive) return;
    const need = ctx.state.needs || {};
    const opt = S.events && S.events.find(e => e.type === 'preset' && /PC optimieren/.test(e.title || '') && e.restorable !== false);
    const lastOpt = S.events ? (opt ? whenWords(opt.at) : 'nie') : '…';
    const ready = !!ctx.state.profile;
    dot.dataset.tone = need.reboot ? 'warn' : ready ? 'ok' : 'wait';
    clear(main);
    main.append(
      h('strong', { text: ctx.scanning ? 'Dein PC wird gelesen …' : !ready ? 'Dein PC wird erkannt …' : need.reboot ? 'Neustart empfohlen.' : 'Dein PC ist bereit.' }),
      h('span', { text: ' Letzte Optimierung: ' + lastOpt + '.' }));
    if (S.score !== null && S.score !== undefined) {
      scoreBtn.hidden = false;
      clear(scoreBtn).append(h('strong', { class: 'mono', text: String(S.score) }), h('small', { text: '/100' }), h('span', { text: 'PC-Score' }));
    } else scoreBtn.hidden = true;
    clear(last);
    const ch = S.events && S.events.find(e => e.restorable && e.backupId && !e.undone);
    if (ch) {
      const undo = button({ label: 'Rückgängig', icon: 'undo', variant: 'ghost', size: 'sm', attrs: { 'data-testid': 'home-undo', title: 'Nimmt „' + ch.title + '“ zurück' }, onClick: async () => {
        undo.disabled = true;
        // a Plan-Motor run (one event) is taken back as a whole - the same single undo as "Alles rückgängig" on its report
        await ctx.undoBackups(ch.runId && ch.backupIds && ch.backupIds.length ? ch.backupIds.slice().reverse() : [ch.backupId]);
        load();
      } });
      last.append(h('span', { class: 'hs-last-t' }, h('span', { text: 'Letzte Änderung: ' }), h('strong', { text: plainTitle(ch.title) }), h('span', { class: 'muted', text: ' · ' + whenWords(ch.at) })), undo);
    } else if (S.events) last.append(h('span', { class: 'hs-last-t muted', text: 'Noch nichts geändert. VELOX tut nichts, ohne dass du es startest.' }));
  }
  async function load() {
    try { const r = await request('GET', '/api/timeline?limit=60', undefined, { quietNetwork: true, timeout: 6000 }); S.events = r.events || []; } catch { S.events = S.events || []; }
    try { const r = await request('GET', '/api/score', undefined, { quietNetwork: true, timeout: 6000 }); S.score = r && r.last && r.last.score !== undefined ? r.last.score : null; } catch { S.score = null; }
    paint();
  }
  paint();
  load();
  const offs = [ctx.on('state', paint), ctx.on('scanning', paint), ctx.on('backups', load)];
  return { el, refresh: load, destroy() { alive = false; offs.forEach(o => o()); } };
}

/** One quiet line while the KI optimisation of a game waits for the next game start (GET /api/games/state -> pending[]).
 *  Only a door: the page "Spiele" owns the run (resume, undo). Hidden when nothing waits. */
export function mountWaiting(ctx) {
  const txt = h('span', { class: 'hw-text' });
  const go = h('button', { class: 'more-link', type: 'button', 'data-testid': 'home-waiting-go', onClick: () => ctx.navigate('games') }, h('span', { text: 'Zu den Spielen' }), h('span', { class: 'more-arrow', 'aria-hidden': 'true', text: '→' }));
  const el = h('section', { class: 'home-wait', hidden: true, 'data-testid': 'home-waiting', 'aria-live': 'polite', 'aria-label': 'KI wartet' }, h('span', { class: 'hw-ic', 'aria-hidden': 'true' }, icon('clock', 16)), txt, go);
  let alive = true, timer = null;
  function paint(list) {
    if (!alive) return;
    el.hidden = !list.length;
    if (!list.length) return;
    const ready = list.filter(p => p.ready);
    clear(txt);
    if (ready.length) txt.append(h('strong', { text: (list.length === 1 ? list[0].name : ready.length + ' Spiele') + ': ' }), document.createTextNode('Bereit – die KI-Optimierung kann jetzt weitergehen.'));
    else txt.append(h('strong', { text: 'KI wartet auf deinen nächsten Spielstart' }), document.createTextNode(list.length === 1 ? ' (' + list[0].name + ').' : ' (' + list.length + ' Spiele).'));
  }
  async function load() {
    try { const st = await request('GET', '/api/games/state', undefined, { quietNetwork: true, timeout: 8000 }); ctx.cache.gamesState = st; paint((st && st.pending) || []); }
    catch { /* quiet: the line simply stays as it was */ }
  }
  load();
  timer = setInterval(() => { if (!document.hidden && el.isConnected) load(); }, 15000);
  return { el, refresh: load, destroy() { alive = false; clearInterval(timer); } };
}

/** The two other ways in next to "PC optimieren": ask, or say what you want. Doors only - the pages behind them own the work. */
export function mountDoors(ctx) {
  const door = (id, ic, title, text, page, opts) => {
    const b = h('button', { class: 'home-door', type: 'button', 'data-testid': 'home-door-' + id },
      h('span', { class: 'home-door-ic' }, icon(ic, 20)),
      h('span', { class: 'home-door-t' }, h('strong', { text: title }), h('span', { text })),
      icon('arrowRight', 16, 'home-door-go'));
    b.addEventListener('click', () => ctx.navigate(page, opts));
    return b;
  };
  return h('section', { class: 'home-doors', 'data-testid': 'home-doors', 'aria-label': 'Weitere Wege' },
    door('wish', 'brain', 'Sag, was du willst', 'Schreib in deinen Worten, was dich stört – Claude Code analysiert deinen PC und baut den Plan, du entscheidest.', 'advisor', { focus: 'wish' }),
    door('ask', 'sparkles', 'Frag die KI', 'Stell eine Frage zu deinem PC. Die Antwort zeigt dir, was zu tun ist.', 'assistant'));
}

/** The Start page body. */
export function mountHome(el, ctx) {
  const status = mountStatus(ctx);
  const waiting = mountWaiting(ctx);
  const opt = mountOptimizeCard(ctx, { onChange: () => status.refresh() });
  const games = mountGameBoost(ctx, { limit: 6 });
  // VELOX 4.1: "Dein Plan" - the one introduction (ui/js/roadmap.js): there only while there is a plan; its package step opens the preview of the big button
  const plan = mountRoadmapCard(ctx, { runPackage: () => opt.run({ open: true }) });
  // Tempo (step E): the card "Hier zuerst" - only there while a real finding says so (ui/js/hints.js); what an open step of the plan says is left out
  const first = mountFirstCard(ctx);
  const parts = [plan.el, first.el, status.el, waiting.el, opt.el, mountDoors(ctx), games.el];
  for (const p of parts) el.appendChild(p);
  const offs = [ctx.on('state', () => opt.refresh()), ctx.on('catalog', () => opt.refresh()), ctx.on('statuses', () => opt.refresh())];
  return { opt, status, waiting, games, first, plan, destroy() { offs.forEach(o => o()); plan.destroy(); first.destroy(); status.destroy(); waiting.destroy(); games.destroy(); } };
}
