// Spiele: the game library - one card per game with its real art (cover from the launcher, else the icon, else
// gradient initials), its name/family/variant, one-click boost (profile level Auto), the KI optimisation and a
// profile drawer (levels Auto | Angepasst | KI, every effect with why / effect / price, risk and sources,
// Vorher messen -> Anwenden -> Nachher messen). Launcher chips + search, add / edit by hand, the waiting banner of
// a running KI optimisation, the Spielmodus-Automatik switch and the "games" category tweaks.
// Art: GET /api/game-art/<id>?kind=cover|icon&v=<v>&t=<token> (core/Server.ps1) - requested only
// when games-detect said that image exists (game.art.cover / game.art.icon).
// The pieces: games-profile.js (drawer), games-ki.js (KI sheet, timeline, waiting banner), games-edit.js (edit / add).
import { icon } from '../icons.js';
import { h, clear, button, toggle, emptyState, stagger, toast, append, plural, countUp, radioKeys, dialog } from '../ui.js';

import {
  SOURCES, SOURCE_ORDER as ORDER, srcKey, sourceInfo, norm, banner, iconSlot, coverUrlOf, iconUrlOf, STATE_LABEL, LEVEL_LABEL,
  gameState, loadTuned, boostGame, explainTweakKeepsBoost, boostDid, isBoosted, BOOST_NOTE, UNBOOST_NOTE, sortGames, displayName, variantMeta, applyLine, applyProfileTo
} from '../gamekit.js';
import { request } from '../api.js';
import { openProfile } from './games-profile.js';
import { startKi, loadGamesState, pendingBanner, pendingOf, resumeRun, requireClaudeCode } from './games-ki.js';
import { openEdit, openAdd } from './games-edit.js';

// filter + search survive page changes (per window)
const view = { q: '', src: 'all', dismissed: new Set() };

export default {
  id: 'games', title: 'Spiele', icon: 'gamepad', desc: 'Jedes Spiel einzeln boosten', keywords: 'games fivem gta booster priorität steam epic xbox fortnite ki optimieren logo variante',
  mount(el, ctx) {
    const advanced = !ctx.isSimple();   // VELOX 4: Erweitert of this area = the profile drawer shows every effect on its own, the goal and the technical lines
    const grid = h('div', { class: 'game-grid', 'data-testid': 'game-grid' });
    const detectBtn = button({ label: 'Spiele erkennen', icon: 'search', variant: 'secondary', onClick: () => detect(true), attrs: { 'data-testid': 'game-detect' } });
    const addBtn = button({ label: 'Spiel hinzufügen', icon: 'plus', variant: 'primary', onClick: () => addGame(), attrs: { 'data-testid': 'game-add' } });

    // found-games counter (counts up after every detection)
    const countNum = h('span', { class: 'games-stat-num', text: '–' });
    const countLabel = h('span', { class: 'games-stat-label', text: 'Spiele gefunden' });
    const countSub = h('span', { class: 'games-stat-sub', text: '' });
    const stat = h('div', { class: 'games-stat', 'data-testid': 'games-count', 'aria-live': 'polite' }, countNum, h('div', { class: 'games-stat-text' }, countLabel, countSub));

    // search + launcher chips
    const search = h('input', { class: 'search-input', type: 'search', placeholder: 'Spiel suchen …', 'aria-label': 'Spiele durchsuchen', value: view.q, 'data-testid': 'game-search', spellcheck: 'false' });
    const clearBtn = h('button', { class: 'icon-btn search-clear', type: 'button', 'aria-label': 'Suche leeren', hidden: !view.q }, icon('x', 15));
    let deb = 0;
    search.addEventListener('input', () => { clearTimeout(deb); deb = setTimeout(() => { view.q = search.value.trim(); clearBtn.hidden = !view.q; applyFilter(); }, 90); });
    search.addEventListener('keydown', (e) => { if (e.key === 'Escape' && search.value) { e.stopPropagation(); clearBtn.click(); } });
    clearBtn.addEventListener('click', () => { search.value = ''; view.q = ''; clearBtn.hidden = true; applyFilter(); search.focus(); });
    const chips = h('div', { class: 'chip-row games-chips', role: 'radiogroup', 'aria-label': 'Nach Launcher filtern', 'data-testid': 'game-filter' });
    radioKeys(chips, (b) => setSource(b.dataset.src));
    const hiddenBtn = h('button', { class: 'chip games-hidden-chip', type: 'button', hidden: true, 'data-testid': 'game-hidden-btn', onClick: () => openHidden() }, icon('eye', 14), h('span', { class: 'games-hidden-text', text: '' }));
    const toolbar = h('div', { class: 'games-toolbar', hidden: true }, h('div', { class: 'search games-search' }, icon('search', 17), search, clearBtn), chips, hiddenBtn);
    const noMatch = h('div', { class: 'card pad-24 games-nomatch', hidden: true });

    // the KI optimisation waits for the game to start or close: banner + poll (GET /api/games/state)
    const pending = pendingBanner(ctx, { onResume: (p) => resume(p, false) });
    const suggestBox = h('div', { class: 'games-suggest', hidden: true, 'data-testid': 'games-suggestions' });

    const gm = gameModeCard();
    append(el,
      h('section', { class: 'card pad-24 games-head' },
        h('div', { class: 'games-head-text' }, h('h2', { class: 'section-title', text: 'Deine Spiele' }),
          h('p', { class: 'section-desc', text: advanced
            ? 'VELOX findet Spiele aus Steam, Epic, GOG, Ubisoft, EA, Battle.net, Riot, Xbox/Game Pass, Rockstar, FiveM, Minecraft und Roblox – und aus eigenen Ordnern, auch Varianten wie alte Clients. Jede Karte hat ein Profil mit Stufen Auto, Angepasst und KI.'
            : 'VELOX findet deine Spiele selbst, auch alte Clients und Varianten. „Boosten“ passt ein Spiel an deinen PC an, „KI optimieren“ sucht bessere Einstellungen und misst nach. Alles geht mit einem Klick zurück.' })),
        stat,
        h('div', { class: 'games-head-actions' }, detectBtn, addBtn)),
      pending.el,
      suggestBox,
      gm.el,
      toolbar,
      grid,
      noMatch,
      // Erweitert: the deeper pages of this area, and the switches of the catalog category "Spiele-spezifisch" (they exist once: on Optimieren > Anpassungen)
      advanced ? deeperLinks() : null,
      advanced ? ownerLink() : null);

    const sorted = sortGames;

    // ------------------------------------------------------------------ Spielmodus-Automatik (core/Lab.ps1 game mode rules)
    // One switch: for every detected game VELOX starts the Spielmodus when it starts and puts everything back when it ends.
    // The rules themselves belong to the page Spielmodus (same area, behind Erweitert); here they are created with its defaults.
    function gameModeCard() {
      const S = { rules: [], cpu: {}, gm: {}, ready: false };
      const state = h('span', { class: 'gm-state', 'data-testid': 'gm-state', 'aria-live': 'polite' });
      const sw = toggle({ checked: false, label: 'Spielmodus-Automatik', cls: 'gm-switch', onChange: (v) => setAuto(v) });
      sw.setAttribute('data-testid', 'gm-switch');
      sw.disabled = true;
      const sub = h('span', { class: 'gm-sub', text: 'Startet eines deiner Spiele, schaltet VELOX von selbst in den Spielmodus – und danach alles zurück.' });
      const lab = h('button', { class: 'more-link', type: 'button', 'data-testid': 'gm-lab', title: 'Öffnet „Erweitert“ in diesem Bereich', onClick: () => ctx.openAdvanced('gamemode') }, h('span', { text: 'Regeln pro Spiel' }), h('span', { class: 'more-arrow', 'aria-hidden': 'true', text: '→' }));
      const card = h('section', { class: 'card gm-card', 'data-testid': 'gm-card', 'aria-label': 'Spielmodus-Automatik' },
        h('span', { class: 'gm-ic' }, icon('bolt', 20)),
        h('div', { class: 'gm-text' }, h('span', { class: 'gm-title', text: 'Spielmodus-Automatik' }), sub),
        h('div', { class: 'gm-right' }, state, sw, lab));
      const anyOn = () => S.rules.some(r => r.enabled !== false);
      function paint() {
        const on = anyOn();
        sw.setChecked(on);
        sw.disabled = !S.ready;
        state.dataset.on = String(on);
        const g = S.gm || {};
        state.textContent = !S.ready ? '…' : g.active ? 'Läuft: ' + (g.game || (g.session && g.session.game) || 'Spiel') : on ? 'Wartet auf ein Spiel' : 'Aus';
      }
      async function load() {
        try { const r = await request('GET', '/api/lab/state', undefined, { quietNetwork: true, timeout: 6000 }); S.rules = r.rules || []; S.cpu = r.cpu || {}; S.gm = r.gamemode || {}; S.ready = true; }
        catch { S.ready = false; }
        paint();
      }
      /** A rule with the Spielmodus defaults (power plan unless dual X3D, high priority, quiet mode). */
      const newRule = (g) => ({ exe: g.exe, name: g.name, enabled: true, power: S.cpu.x3d !== 'dual', priority: 'high', quiet: true, apps: [], timer: false, purge: false, purgeMB: 1024, x3d: !!S.cpu.dual });
      async function setAuto(v) {
        const games = (ctx.cache.games || []).filter(g => g && g.exe);
        let rules = S.rules.map(r => Object.assign({}, r, { enabled: v ? true : false }));
        if (v) {
          const have = new Set(rules.map(r => String(r.exe).toLowerCase()));
          for (const g of games) if (!have.has(String(g.exe).toLowerCase())) { rules.push(newRule(g)); have.add(String(g.exe).toLowerCase()); }
          if (!rules.length) { toast({ type: 'info', title: 'Noch kein Spiel erkannt', text: 'Lass VELOX erst deine Spiele suchen – dann geht die Automatik an.' }); return false; }
        }
        try {
          const r = await request('POST', '/api/lab/rules', { rules });
          S.rules = r.rules || rules; S.gm = r.gamemode || S.gm; paint();
          toast(v ? { type: 'ok', title: 'Spielmodus-Automatik ist an', text: plural(S.rules.filter(x => x.enabled !== false).length, 'Spiel', 'Spiele') + ' beobachtet. Beim Spielstart schaltet VELOX um und danach alles zurück.' } : { type: 'ok', title: 'Spielmodus-Automatik ist aus', text: 'VELOX schaltet beim Spielstart nichts mehr um.' });
          ctx.emit('lab-gamemode', S.gm);
          return true;
        } catch (e) { toast({ type: 'error', title: 'Nicht gespeichert', text: e.message }); return false; }
      }
      ctx.on('lab-gamemode', (g) => { if (g && S.ready) { S.gm = Object.assign({}, S.gm, g); paint(); } });
      paint(); load();
      return { el: card, reload: load };
    }

    function setCount(n, animate) {
      const sources = new Set((ctx.cache.games || []).map(g => srcKey(g.source)));
      countLabel.textContent = n === 1 ? 'Spiel gefunden' : 'Spiele gefunden';
      countSub.textContent = n ? 'aus ' + plural(sources.size, 'Quelle', 'Quellen') : 'Noch nichts gefunden';
      if (animate) countUp(countNum, n, { from: Number(countNum.dataset.value || 0), duration: 900 });
      else { countNum.textContent = String(n); countNum.dataset.value = String(n); }
    }

    function buildChips() {
      clear(chips);
      const games = ctx.cache.games || [];
      const counts = new Map();
      for (const g of games) counts.set(srcKey(g.source), (counts.get(srcKey(g.source)) || 0) + 1);
      if (view.src !== 'all' && !counts.has(view.src)) view.src = 'all';
      const keys = Array.from(counts.keys()).sort((a, b) => (ORDER.indexOf(a) + 1 || 99) - (ORDER.indexOf(b) + 1 || 99));
      const chip = (key, label, n, dot) => h('button', { class: 'chip games-chip', type: 'button', role: 'radio', 'aria-checked': String(view.src === key), 'data-src': key, onClick: () => setSource(key) },
        dot ? h('span', { class: 'gc-dot', style: { '--dot': dot } }) : null, h('span', { text: label }), h('span', { class: 'games-chip-n', text: String(n) }));
      chips.appendChild(chip('all', 'Alle', games.length, null));
      for (const k of keys) chips.appendChild(chip(k, sourceInfo(k).label, counts.get(k), sourceInfo(k).dot));
      chips.syncRadios();
      const hid = (ctx.cache.gameMeta && ctx.cache.gameMeta.hiddenGames) || [];
      hiddenBtn.hidden = !hid.length;
      hiddenBtn.querySelector('.games-hidden-text').textContent = hid.length + ' ausgeblendet';
      toolbar.hidden = games.length < 2 && !hid.length;
    }
    function setSource(key) {
      view.src = key;
      for (const c of chips.querySelectorAll('[role="radio"]')) c.setAttribute('aria-checked', String(c.dataset.src === key));
      chips.syncRadios();
      applyFilter();
    }

    function applyFilter() {
      const q = norm(view.q);
      let shown = 0;
      for (const card of grid.querySelectorAll('.game-card[data-game]')) {
        const okSrc = view.src === 'all' || card.dataset.source === view.src;
        const okQ = !q || card.dataset.search.includes(q);
        card.hidden = !(okSrc && okQ);
        if (!card.hidden) shown++;
      }
      const games = ctx.cache.games || [];
      const filtering = games.length > 0 && (q || view.src !== 'all');
      noMatch.hidden = !(filtering && shown === 0);
      if (!noMatch.hidden) {
        clear(noMatch).appendChild(emptyState({ icon: 'search', title: 'Kein Spiel passt', text: q ? 'Nichts gefunden für „' + view.q + '“.' : 'Für diesen Launcher ist nichts da.',
          action: button({ label: 'Suche und Filter zurücksetzen', variant: 'secondary', size: 'sm', onClick: () => { search.value = ''; view.q = ''; clearBtn.hidden = true; setSource('all'); } }) }));
      }
    }

    function fill(animate) {
      clear(grid);
      const games = ctx.cache.games;
      if (!games) {
        toolbar.hidden = true;
        for (let i = 0; i < 3; i++) {
          grid.appendChild(h('div', { class: 'card game-card is-loading', 'aria-hidden': 'true' },
            h('div', { class: 'gc-art is-loading' }),
            h('div', { class: 'gc-body' }, h('div', { class: 'game-top' }, h('div', { class: 'skel gc-skel-icon' }), h('div', { class: 'skel-block grow' }, h('div', { class: 'skel', style: { width: '60%' } }), h('div', { class: 'skel', style: { width: '90%', height: '10px' } }))),
              h('div', { class: 'skel-block' }, h('div', { class: 'skel' }), h('div', { class: 'skel' }), h('div', { class: 'skel', style: { width: '70%' } })))));
        }
        return;
      }
      buildChips();
      setCount(games.length, animate);
      paintSuggestions();
      if (!games.length) {
        grid.appendChild(h('div', { class: 'card pad-24 span-all' }, emptyState({ icon: 'gamepad', title: 'Keine Spiele gefunden', text: 'Füge ein Spiel über „Spiel hinzufügen“ hinzu – VELOX braucht nur die .exe-Datei.',
          action: button({ label: 'Spiel hinzufügen', icon: 'plus', variant: 'primary', size: 'sm', onClick: () => addGame() }) })));
        noMatch.hidden = true;
        return;
      }
      for (const g of sorted(games)) grid.appendChild(gameCard(g));
      applyFilter();
      // "Getunt": the games the KI-Spiel-Tuner changed (GET /api/tuner/state) - the chips follow when it has answered
      loadTuned(ctx).then(() => { if (el.isConnected) syncCards(); });
      if (animate) stagger(grid);
    }
    const syncCards = () => { for (const c of grid.querySelectorAll('.game-card[data-game]')) if (c.syncState) c.syncState(); };

    function gameCard(g) {
      const coverUrl = coverUrlOf(g);
      const iconUrl = iconUrlOf(g);
      const info = sourceInfo(g.source);
      const name = displayName(g);
      const meta = variantMeta(g);
      const chip = h('span', { class: 'gt-chip', 'data-testid': 'game-state' });
      const levelChip = h('span', { class: 'gc-level', 'data-testid': 'game-level', hidden: true });
      const kiChip = h('span', { class: 'gc-kichip', 'data-testid': 'game-ki-state', hidden: true }, icon('clock', 12), h('span', { text: 'KI wartet' }));
      const did = h('p', { class: 'gc-did' });
      const boostedPill = h('span', { class: 'gc-boosted', hidden: true }, icon('bolt', 12), h('span', { text: 'Boost aktiv' }));
      // the one-click boost: level Auto of the game's profile (what fits its family and this PC), or everything VELOX applied taken back
      const oneBtn = button({ label: 'Boosten', icon: 'bolt', variant: 'primary', cls: 'gt-boost btn-brand', attrs: { 'data-testid': 'game-boost-btn' } });
      oneBtn.addEventListener('click', async () => {
        if (oneBtn.disabled) return;
        const on = !isBoosted(g);
        oneBtn.disabled = true; oneBtn.setAttribute('aria-busy', 'true');
        let ok = false;
        try { ok = await boostGame(ctx, g, on); } finally { oneBtn.disabled = false; oneBtn.removeAttribute('aria-busy'); }
        if (!ok) return;
        syncState();
        ctx.emit('games', g);
        if (!on && explainTweakKeepsBoost(ctx, g)) return;
        const r = g.lastApply;
        const failed = r && (r.failed || []).length;
        toast({ type: failed ? 'warn' : 'ok', title: on ? name + ' ist geboostet' : name + ' ist wieder normal',
          text: r ? applyLine(r) + (on ? '. ' + BOOST_NOTE : '. ' + UNBOOST_NOTE) : (on ? boostDid(g) + '. ' + BOOST_NOTE : UNBOOST_NOTE),
          action: on && r ? { label: 'Was wurde geändert?', onClick: () => openDrawer(g) } : undefined });
      });
      const kiBtn = button({ label: 'KI optimieren', icon: 'brain', variant: 'secondary', cls: 'gc-ki-btn', attrs: { 'data-testid': 'game-ki-card-btn', title: 'Die KI recherchiert Einstellungen für ' + name + ', VELOX prüft, wendet an, misst und nimmt zurück, was nicht hilft' } });
      kiBtn.addEventListener('click', async () => {
        if (kiBtn.disabled) return;
        if (!(await requireClaudeCode(ctx))) return;   // Claude-Code-Freischaltung: not ready -> the card in a dialog, then it goes on
        kiBtn.disabled = true; kiBtn.setAttribute('aria-busy', 'true');
        try { const run = await startKi(ctx, g, { onChange: () => afterKi(g) }); if (run) await afterKi(g); } finally { kiBtn.disabled = false; kiBtn.removeAttribute('aria-busy'); }
      });
      const settingsBtn = button({ label: 'Einstellungen', icon: 'sliders', variant: 'ghost', size: 'sm', cls: 'gc-link', attrs: { 'data-testid': 'game-profile-btn', title: 'Profil von ' + name + ': Was wird geändert, warum, mit welchem Risiko' }, onClick: () => openDrawer(g) });
      const editBtn = button({ label: 'Bearbeiten', icon: 'cog', variant: 'ghost', size: 'sm', cls: 'gc-link', attrs: { 'data-testid': 'game-edit-btn', title: 'Name, Logo und Engine-Familie ändern' }, onClick: () => editGame(g) });

      // everything that shows the state of this game, from the one place that knows it (g.boost / g.profile + the tuner state)
      function syncState() {
        const st = gameState(ctx, g);
        const boosted = isBoosted(g);
        card.dataset.state = st;
        chip.textContent = STATE_LABEL[st]; chip.dataset.state = st;
        const lv = g.profile && g.profile.applied > 0 ? LEVEL_LABEL[g.profile.level] : '';
        levelChip.hidden = !lv; levelChip.textContent = lv; card.dataset.level = lv ? g.profile.level : 'off';
        const pend = pendingOf(ctx, g.id);
        kiChip.hidden = !pend; kiChip.title = pend ? pend.text : '';
        did.textContent = boosted ? boostDid(g) + '. ' + BOOST_NOTE : 'Auto passt es an deinen PC an.';
        card.classList.toggle('is-boosted', boosted);
        boostedPill.hidden = !boosted;
        clear(oneBtn).append(icon(boosted ? 'undo' : 'bolt', 16), h('span', { class: 'btn-label', text: boosted ? 'Rückgängig' : 'Boosten' }));
        oneBtn.classList.toggle('btn-primary', !boosted); oneBtn.classList.toggle('btn-brand', !boosted); oneBtn.classList.toggle('btn-secondary', boosted);
        oneBtn.setAttribute('aria-pressed', String(boosted)); oneBtn.dataset.boosted = String(boosted);
        oneBtn.setAttribute('aria-label', (boosted ? 'Boost zurücknehmen: ' : 'Boosten: ') + name);
      }
      const chipsRow = h('div', { class: 'gc-tags' },
        g.familyName && g.family !== 'generic' ? h('span', { class: 'gc-tag gc-family', 'data-testid': 'game-family', title: 'Engine-Familie', text: g.familyName }) : null,
        g.variant ? h('span', { class: 'gc-tag gc-variant', 'data-testid': 'game-variant', title: meta ? 'Variante – ' + meta : 'Variante' }, h('span', { text: g.variant.label })) : null,
        meta && g.variant ? h('span', { class: 'gc-meta', text: meta }) : null);
      const card = h('article', { class: ['card game-card spot'], 'data-game': g.id || g.exe || g.path, 'data-source': srcKey(g.source), 'data-family': g.family || '',
        'data-search': norm([g.name, name, g.exe, info.label, g.familyName, g.variant && g.variant.label].join(' ')), 'aria-label': g.name },
        h('div', { class: 'gc-media' }, banner(Object.assign({}, g, { name }), coverUrl, iconUrl),
          h('span', { class: 'gc-launcher', style: { '--dot': info.dot } }, h('span', { class: 'gc-dot' }), h('span', { text: info.label }),
            g.running ? h('span', { class: 'gc-live', text: 'läuft', title: 'Dieses Spiel lief bei der Suche gerade' }) : null),
          boostedPill),
        h('div', { class: 'gc-body' },
          h('div', { class: 'game-top' }, iconSlot(Object.assign({}, g, { name }), iconUrl),
            h('div', { class: 'game-titles' }, h('div', { class: 'game-name', text: name, title: g.name }),
              advanced ? h('div', { class: 'game-path mono', text: g.path, title: g.path }) : null)),
          chipsRow.children.length ? chipsRow : null,
          h('div', { class: 'gc-state' }, chip, levelChip, kiChip),
          did,
          h('div', { class: 'gc-boost-all' }, oneBtn, kiBtn),
          h('div', { class: 'gc-links' }, settingsBtn, editBtn)));
      syncState();
      card.syncState = syncState;
      return card;
    }
    /** the one card of this game is drawn again (after an edit or a profile change) */
    function redraw(g) {
      const old = Array.from(grid.querySelectorAll('.game-card[data-game]')).find(c => c.dataset.game === String(g.id));
      if (!old) return;
      const fresh = gameCard(g);
      old.replaceWith(fresh);
      applyFilter();
    }
    function openDrawer(g, level) {
      return openProfile(ctx, g, { level, onChange: (game) => { const c = grid.querySelector('.game-card[data-game="' + CSS.escape(String(game.id)) + '"]'); if (c && c.syncState) c.syncState(); ctx.emit('games', game); pollState(); } });
    }
    function editGame(g) {
      openEdit(ctx, g, {
        onChange: (ng) => { replaceGame(g, ng); },
        onRemove: (old) => { ctx.cache.games = (ctx.cache.games || []).filter(x => x.id !== old.id); detect(false, true); }
      });
    }
    /** keeps what only this window knows (profile, art version) when the backend sends the edited game */
    function replaceGame(old, ng) {
      const list = ctx.cache.games || [];
      const i = list.findIndex(x => x.id === old.id);
      const merged = Object.assign({}, old, ng, { profile: ng.profile || old.profile });
      if (i >= 0) list[i] = merged; else list.unshift(merged);
      redraw(merged);
      buildChips();
      ctx.emit('games', merged);
    }

    // ------------------------------------------------------------------ KI optimisation: waiting runs
    const tried = new Set();
    async function pollState() {
      if (!el.isConnected) return;
      await loadGamesState(ctx);
      pending.paint();
      syncCards();
      const st = ctx.cache.gamesState;
      // the pipeline is automatic: a run whose game has started (or closed) is continued by itself
      for (const p of (st && st.pending) || []) {
        const key = p.runId + ':' + p.status;
        if (p.ready && !tried.has(key) && !ctx.busy) { tried.add(key); resume(p, true); break; }
      }
    }
    async function resume(p, auto) {
      const full = await resumeRun(ctx, p, { overlay: true, quiet: false });
      await pollState();
      const g = (ctx.cache.games || []).find(x => x.id === p.gameId);
      if (g) await afterKi(g, true);
      return full;
    }
    /** after a KI run changed something: the card's numbers come from the profile again */
    async function afterKi(g, quiet) {
      await loadGamesState(ctx);
      pending.paint();
      const j = await ctx.runJob('game-profile', { id: g.id, level: 'ki' }, { overlay: false, quiet: true, quietBusy: true });
      if (j && j.status === 'done' && j.result && j.result.profile) applyProfileTo(g, j.result.profile);
      const c = grid.querySelector('.game-card[data-game="' + CSS.escape(String(g.id)) + '"]');
      if (c && c.syncState) c.syncState();
      ctx.emit('games', g);
    }
    let pollTimer = setInterval(() => { const st = ctx.cache.gamesState; if (st && (st.pending || []).length && !document.hidden) pollState(); }, 6000);

    // ------------------------------------------------------------------ hints from the detection
    function paintSuggestions() {
      clear(suggestBox);
      const list = ((ctx.cache.gameMeta && ctx.cache.gameMeta.suggestions) || []).filter(s => !view.dismissed.has(s.project || s.path));
      suggestBox.hidden = !list.length;
      for (const s of list.slice(0, 3)) {
        const key = s.project || s.path;
        suggestBox.appendChild(h('div', { class: 'card games-suggest-row', 'data-testid': 'games-suggestion' }, icon('info', 18),
          h('p', { text: s.text }),
          button({ label: 'Von Hand hinzufügen', icon: 'plus', variant: 'secondary', size: 'sm', onClick: () => addGame() }),
          button({ label: 'Ausblenden', variant: 'ghost', size: 'sm', onClick: () => { view.dismissed.add(key); paintSuggestions(); } })));
      }
    }
    function openHidden() {
      const hid = ((ctx.cache.gameMeta && ctx.cache.gameMeta.hiddenGames) || []).slice();
      const list = h('ul', { class: 'games-hidden-list', 'data-testid': 'games-hidden-list' });
      let entry;
      const row = (x) => {
        const li = h('li', {}, h('div', { class: 'games-hidden-t' }, h('strong', { text: x.name }), h('span', { class: 'mono', text: x.path, title: x.path })),
          button({ label: 'Wieder einblenden', variant: 'secondary', size: 'sm', attrs: { 'data-testid': 'game-unhide' }, onClick: async (e) => {
            e.currentTarget.disabled = true;
            const j = await ctx.runJob('game-edit', { op: 'reset', id: x.id }, { overlay: false, quiet: true });
            if (!j || j.status !== 'done') { e.currentTarget.disabled = false; return; }
            ctx.cache.gameMeta.hiddenGames = (ctx.cache.gameMeta.hiddenGames || []).filter(y => y.id !== x.id);
            li.remove();
            if (!list.children.length) entry.close(true);
            await detect(false, true);
            toast({ type: 'ok', title: x.name + ' ist wieder da' });
          } }));
        return li;
      };
      for (const x of hid) list.appendChild(row(x));
      entry = dialog({ title: 'Ausgeblendete Spiele', text: 'Diese Spiele hast du ausgeblendet. VELOX zeigt sie erst wieder, wenn du sie zurückholst.', icon: 'eye', body: list, footer: [button({ label: 'Schließen', variant: 'ghost', onClick: () => entry.close(false) })] });
    }

    // one detection at a time: a click while the automatic one runs waits for it (no "busy" hint)
    let inFlight = null;
    let wantToast = false;
    async function detect(manual, silent) {
      if (manual) wantToast = true;
      if (inFlight) { if (manual) busyBtn(true); return inFlight; }
      inFlight = runDetect(manual, silent).finally(() => { inFlight = null; });
      return inFlight;
    }
    function busyBtn(on) {
      detectBtn.disabled = on; detectBtn.classList.toggle('is-busy', on);
      if (on) detectBtn.setAttribute('aria-busy', 'true'); else detectBtn.removeAttribute('aria-busy');
    }
    async function runDetect(manual, silent) {
      const before = (ctx.cache.games || []).length;
      if (manual) busyBtn(true);
      let job;
      try { job = await ctx.runJob('games-detect', {}, { overlay: false, quiet: true, quietBusy: !manual }); }
      finally { busyBtn(false); }
      manual = wantToast;
      wantToast = false;
      if (!el.isConnected) return;
      if (job && job.status === 'done') {
        ctx.cache.games = (job.result && job.result.games) || [];
        ctx.cache.gameMeta = { families: (job.result && job.result.families) || [], hiddenGames: (job.result && job.result.hiddenGames) || [], suggestions: (job.result && job.result.suggestions) || [] };
        ctx.cache.gameFamilies = ctx.cache.gameMeta.families;
        countNum.dataset.value = String(manual ? before : 0);
        fill(!silent);
        if (manual) toast(ctx.cache.games.length ? { type: 'ok', title: plural(ctx.cache.games.length, 'Spiel', 'Spiele') + ' gefunden' } : { type: 'info', title: 'Keine Spiele gefunden', text: 'Füge dein Spiel über „Spiel hinzufügen“ hinzu.' });
      } else if (!job && ctx.busy && !manual) {
        ctx.whenIdle(() => { if (el.isConnected && !ctx.cache.games) detect(false); });
      } else if (!ctx.cache.games) { ctx.cache.games = (ctx.settings.games || []).slice(); fill(true); }
    }
    function addGame() {
      openAdd(ctx, { onAdded: (g) => {
        const list = ctx.cache.games || (ctx.cache.games = []);
        const old = list.find(x => x.id === g.id || String(x.path).toLowerCase() === String(g.path).toLowerCase());
        if (old) list.splice(list.indexOf(old), 1);
        list.unshift(g);
        // the new game must be visible even when a filter or search hides the rest
        view.q = ''; search.value = ''; clearBtn.hidden = true; view.src = 'all';
        fill(false);
      } });
    }

    /** Summary + link: the game-specific catalog tweaks are switched on the page that owns every catalog switch. */
    function ownerLink() {
      const list = ctx.countable(t => t.category === 'games');
      const text = h('span', {});
      const paint = () => { text.textContent = list.length ? list.filter(t => ctx.isApplied(t.id)).length + ' von ' + list.length + ' sind an. Feinschliff für bestimmte Spiele – wird wie jede Anpassung vorgemerkt und angewendet.' : 'Der Katalog enthält noch keine spielspezifischen Tweaks.'; };
      paint();
      ctx.on('statuses', paint);
      return h('section', { class: 'card owner-link', 'data-testid': 'games-tweaks-link' },
        h('div', { class: 'owner-link-t' }, h('strong', { text: 'Spiele-Tweaks' }), text),
        button({ label: 'In „Anpassungen“ öffnen', variant: 'secondary', size: 'sm', iconRight: 'arrowRight', attrs: { 'data-testid': 'games-tweaks-go' }, onClick: () => ctx.navigate('tweaks', { category: 'games' }) }));
    }

    /** Erweitert: the deeper pages of this area, one click away (they are also the tabs above) */
    function deeperLinks() {
      const link = (id, label, desc, tid) => h('button', { class: 'gl-link', type: 'button', 'data-testid': tid, onClick: () => ctx.openAdvanced(id) },
        h('span', { class: 'gl-link-t' }, h('strong', { text: label }), h('span', { text: desc })), icon('arrowRight', 16));
      return h('section', { class: 'card games-deeper', 'data-testid': 'games-deeper' },
        h('h3', { class: 'section-title', text: 'Tiefer einstellen' }),
        h('div', { class: 'gl-links' },
          link('tuner', 'KI-Spiel-Tuner', 'Grafik-Einstellungen eines Spiels lesen, ändern und messen', 'games-open-tuner'),
          link('gamemode', 'Spielmodus-Regeln', 'Energieplan, Priorität und Ruhemodus pro Spiel', 'games-open-mode'),
          link('lab', 'Messen', 'FPS, Live-Monitor und Latenz', 'games-open-lab')));
    }

    // automatic detection: one tick later, so the app's start-up scan (started right after the first
    // page mounts) goes first instead of being refused with "Bitte kurz warten"
    let offScan = null;
    function autoDetect() {
      if (!el.isConnected || ctx.cache.games) { if (ctx.cache.games && !ctx.cache.gameMeta) detect(false, true); return; }
      if (ctx.scanning) { if (!offScan) offScan = ctx.on('scanning', (on) => { if (!on) { offScan(); offScan = null; autoDetect(); } }); return; }
      detect(false);
    }
    fill(false);
    pollState();
    const autoTimer = setTimeout(autoDetect, 0);
    return { destroy() { clearTimeout(deb); clearTimeout(autoTimer); clearInterval(pollTimer); if (offScan) offScan(); } };
  }
};
