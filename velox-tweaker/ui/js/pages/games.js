// Spiele: the game library - every detected game as a card with its real art (cover from the
// launcher, else the game's icon, else gradient initials), launcher filter chips + search, three
// boost switches per game, add by file dialog or path, plus the "games" category tweaks.
// Art: GET /api/game-art/<id>?kind=cover|icon&v=<v>&t=<token> (core/Server.ps1) - requested only
// when games-detect said that image exists (game.art.cover / game.art.icon).
import { icon } from '../icons.js';
import { h, clear, button, toggle, emptyState, stagger, toast, append, plural, countUp, radioKeys } from '../ui.js';
import { renderList } from '../tweakrow.js';

import {
  SOURCES, SOURCE_ORDER as ORDER, srcKey, sourceInfo, norm, BOOSTS, banner, iconSlot, coverUrlOf, iconUrlOf, STATE_LABEL,
  gameState, loadTuned, boostGame, boostDid, isBoosted, BOOST_NOTE, UNBOOST_NOTE, tuneGame, sortGames
} from '../gamekit.js';
import { request } from '../api.js';

// filter + search survive page changes (per window)
const view = { q: '', src: 'all' };

export default {
  id: 'games', title: 'Spiele', icon: 'gamepad', desc: 'Jedes Spiel einzeln boosten', keywords: 'games fivem gta booster priorität steam epic xbox',
  mount(el, ctx) {
    const einfach = ctx.isEinfach();   // VELOX 3: Einfach = one button per game, Profi = the three single switches, the path field and the tweaks too
    const grid = h('div', { class: 'game-grid', 'data-testid': 'game-grid' });
    const detectBtn = button({ label: 'Spiele erkennen', icon: 'search', variant: 'secondary', onClick: () => detect(true), attrs: { 'data-testid': 'game-detect' } });
    const pickBtn = button({ label: 'Spiel hinzufügen', icon: 'plus', variant: 'primary', onClick: () => pick() });
    const pathInput = h('input', { class: 'input mono', type: 'text', placeholder: 'C:\\Spiele\\MeinSpiel\\spiel.exe', 'aria-label': 'Pfad zur .exe-Datei', spellcheck: 'false', 'data-testid': 'game-path' });
    const addBtn = button({ label: 'Hinzufügen', icon: 'plus', variant: 'secondary', onClick: () => addPath(pathInput.value) });
    pathInput.addEventListener('keydown', (e) => { if (e.key === 'Enter') addPath(pathInput.value); });
    const tweakList = h('div', { class: 'tw-list' });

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
    const toolbar = h('div', { class: 'games-toolbar', hidden: true }, h('div', { class: 'search games-search' }, icon('search', 17), search, clearBtn), chips);
    const noMatch = h('div', { class: 'card pad-24 games-nomatch', hidden: true });

    const gm = gameModeCard();
    append(el,
      h('section', { class: 'card pad-24 games-head' },
        h('div', { class: 'games-head-text' }, h('h2', { class: 'section-title', text: 'Deine Spiele' }),
          h('p', { class: 'section-desc', text: einfach
            ? 'VELOX findet deine Spiele selbst. Tipp auf „Boosten“ – das gilt nur für dieses Spiel und lässt sich mit einem Klick zurücknehmen.'
            : 'VELOX findet Spiele aus Steam, Epic, GOG, Ubisoft, EA, Battle.net, Riot, Xbox/Game Pass, Rockstar, FiveM, Minecraft und Roblox. Jeder Schalter wirkt sofort und nur für dieses Spiel.' })),
        stat,
        h('div', { class: 'games-head-actions' }, detectBtn, pickBtn),
        einfach ? null : h('div', { class: 'path-row' }, h('div', { class: 'field-label', text: 'Oder Pfad zur .exe eingeben' }), h('div', { class: 'path-input' }, icon('file', 16), pathInput, addBtn))),
      gm.el,
      toolbar,
      grid,
      noMatch,
      einfach
        ? h('section', { class: 'card pad-24 gl-head' }, h('div', {}, h('h2', { class: 'section-title', text: 'Mehr herausholen?' }), h('p', { class: 'section-desc', text: 'Einzelne Boosts, der KI-Spiel-Tuner und die Spiele-Anpassungen gibt es in Profi.' })), ctx.moreControlLink('games', 'Mehr Kontrolle'))
        : h('div', { class: 'section-head' }, h('div', {}, h('h2', { class: 'section-title', text: 'Spiele-Tweaks' }), h('p', { class: 'section-desc', text: 'Feinschliff für bestimmte Spiele. Wird wie alle Tweaks vorgemerkt und mit „Anwenden“ übernommen.' }))),
      einfach ? null : tweakList);

    const sorted = sortGames;

    // ------------------------------------------------------------------ Spielmodus-Automatik (core/Lab.ps1 game mode rules)
    // One switch: for every detected game VELOX starts the Spielmodus when it starts and puts everything back when it ends.
    // The rules live in the Gaming Lab (Profi: every option per game); here they are created with its defaults.
    function gameModeCard() {
      const S = { rules: [], cpu: {}, gm: {}, ready: false };
      const state = h('span', { class: 'gm-state', 'data-testid': 'gm-state', 'aria-live': 'polite' });
      const sw = toggle({ checked: false, label: 'Spielmodus-Automatik', cls: 'gm-switch', onChange: (v) => setAuto(v) });
      sw.setAttribute('data-testid', 'gm-switch');
      sw.disabled = true;
      const sub = h('span', { class: 'gm-sub', text: 'Startet eines deiner Spiele, schaltet VELOX von selbst in den Spielmodus – und danach alles zurück.' });
      const lab = einfach ? ctx.moreControlLink('lab', 'Mehr Kontrolle') : h('button', { class: 'more-link', type: 'button', 'data-testid': 'gm-lab', onClick: () => ctx.navigate('lab') }, h('span', { text: 'Regeln im Gaming Lab' }), h('span', { class: 'more-arrow', 'aria-hidden': 'true', text: '→' }));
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
      /** A rule with the Gaming Lab's own defaults (power plan unless dual X3D, high priority, quiet mode). */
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
      toolbar.hidden = games.length < 2;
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
      if (!games.length) {
        grid.appendChild(h('div', { class: 'card pad-24 span-all' }, emptyState({ icon: 'gamepad', title: 'Keine Spiele gefunden', text: 'Füge ein Spiel über „Spiel hinzufügen“ hinzu oder gib den Pfad zur .exe-Datei oben ein.' })));
        noMatch.hidden = true;
        return;
      }
      for (const g of sorted(games)) grid.appendChild(gameCard(g));
      applyFilter();
      // "Getunt": the games the KI-Spiel-Tuner changed (GET /api/tuner/state) - the chips follow when it has answered
      loadTuned(ctx).then(() => { if (el.isConnected) for (const c of grid.querySelectorAll('.game-card[data-game]')) if (c.syncState) c.syncState(); });
      if (animate) stagger(grid);
    }

    function gameCard(g) {
      const boost = Object.assign({ priority: false, gpu: false, fso: false }, g.boost || {});
      const coverUrl = coverUrlOf(g);
      const iconUrl = iconUrlOf(g);
      const info = sourceInfo(g.source);
      const switches = {};
      // everything that shows the state of this game, from the one place that knows it (g.boost + the tuner state)
      function syncState() {
        Object.assign(boost, g.boost || {});
        const n = BOOSTS.filter(x => boost[x.key]).length;
        const st = gameState(ctx, g);
        card.dataset.state = st;
        chip.textContent = STATE_LABEL[st]; chip.dataset.state = st;
        did.textContent = n ? boostDid(g) : 'Ein Klick stellt Priorität, Grafikkarte und Vollbild passend ein.';
        if (countEl) countEl.textContent = n + ' von 3 Boosts aktiv';
        card.classList.toggle('is-boosted', n > 0);
        boostedPill.hidden = n === 0;
        const boosted = n > 0;
        clear(oneBtn).append(icon(boosted ? 'undo' : 'bolt', 16), h('span', { class: 'btn-label', text: boosted ? 'Rückgängig' : 'Boosten' }));
        oneBtn.classList.toggle('btn-primary', !boosted); oneBtn.classList.toggle('btn-brand', !boosted); oneBtn.classList.toggle('btn-secondary', boosted);
        oneBtn.setAttribute('aria-pressed', String(boosted)); oneBtn.dataset.boosted = String(boosted);
        oneBtn.setAttribute('aria-label', (boosted ? 'Boost zurücknehmen: ' : 'Boosten: ') + g.name);
        for (const x of BOOSTS) if (switches[x.key]) switches[x.key].setChecked(!!boost[x.key]);
      }
      const rows = einfach ? [] : BOOSTS.map(b => {
        const sw = toggle({ checked: boost[b.key], label: b.label + ' für ' + g.name, onChange: async (next) => {
          const nb = Object.assign({}, boost, { [b.key]: next });
          // busy state on the switch itself: the job has no overlay, so the switch shows it is saving
          sw.setAttribute('aria-busy', 'true'); sw.disabled = true;
          let job;
          try { job = await ctx.runJob('game-boost', { path: g.path, name: g.name, source: g.source, priority: !!nb.priority, gpu: !!nb.gpu, fso: !!nb.fso }, { overlay: false, quiet: true }); }
          finally { sw.removeAttribute('aria-busy'); sw.disabled = false; }
          if (job && job.status === 'done') {
            const ng = (job.result && job.result.game) || Object.assign({}, g, { boost: nb });
            Object.assign(g, ng, { boost: Object.assign({}, nb, ng.boost || {}), art: g.art || ng.art });
            toast({ type: 'ok', title: g.name + ': ' + b.label + (next ? ' an' : ' aus'), text: next ? 'Gilt ab dem nächsten Start des Spiels.' : 'Zurück auf Windows-Standard.' });
            syncState();
            ctx.emit('games', g);
            return true;
          }
          return false;
        } });
        switches[b.key] = sw;
        return h('div', { class: 'boost-row' }, h('span', { class: 'boost-icon' }, icon(b.icon, 16)), h('div', { class: 'boost-text' }, h('div', { class: 'boost-label', text: b.label }), h('div', { class: 'boost-desc', text: b.desc })), sw);
      });
      const countEl = einfach ? null : h('span', { class: 'game-count', text: '' });
      const boostedPill = h('span', { class: 'gc-boosted', hidden: true }, icon('bolt', 12), h('span', { text: 'Boost aktiv' }));
      const chip = h('span', { class: 'gt-chip', 'data-testid': 'game-state' });
      const did = h('p', { class: 'gc-did' });
      // the one-click boost: all three on = the safe profile of core/Extras.ps1 game-boost, all off = Windows default
      const oneBtn = button({ label: 'Boosten', icon: 'bolt', variant: 'primary', cls: 'gt-boost btn-brand', attrs: { 'data-testid': 'game-boost-btn' } });
      oneBtn.addEventListener('click', async () => {
        if (oneBtn.disabled) return;
        const on = !BOOSTS.some(x => g.boost && g.boost[x.key]);
        oneBtn.disabled = true; oneBtn.setAttribute('aria-busy', 'true');
        let ok = false;
        try { ok = await boostGame(ctx, g, on); } finally { oneBtn.disabled = false; oneBtn.removeAttribute('aria-busy'); }
        if (!ok) return;
        syncState();
        ctx.emit('games', g);
        toast({ type: 'ok', title: on ? g.name + ' ist geboostet' : g.name + ' ist wieder normal', text: on ? boostDid(g) + '. ' + BOOST_NOTE : UNBOOST_NOTE });
      });
      const card = h('article', { class: ['card game-card spot'], 'data-game': g.id || g.exe || g.path, 'data-source': srcKey(g.source),
        'data-search': norm([g.name, g.exe, info.label].join(' ')), 'aria-label': g.name },
        h('div', { class: 'gc-media' }, banner(g, coverUrl, iconUrl),
          h('span', { class: 'gc-launcher', style: { '--dot': info.dot } }, h('span', { class: 'gc-dot' }), h('span', { text: info.label }),
            g.running ? h('span', { class: 'gc-live', text: 'läuft', title: 'Dieses Spiel lief bei der Suche gerade' }) : null),
          boostedPill),
        h('div', { class: 'gc-body' },
          h('div', { class: 'game-top' }, iconSlot(g, iconUrl),
            h('div', { class: 'game-titles' }, h('div', { class: 'game-name', text: g.name, title: g.name }), einfach ? null : h('div', { class: 'game-path mono', text: g.path, title: g.path }))),
          h('div', { class: 'gc-state' }, chip),
          did,
          h('div', { class: 'gc-boost-all' }, oneBtn,
            // ---- KI-Spiel-Tuner: this game, tuned by the AI (ui/js/pages/tuner.js); in Einfach this is "Mehr Kontrolle" (switches to Profi)
            button({ label: 'Anpassen', icon: 'sliders', variant: 'ghost', cls: 'gt-adjust game-tune', attrs: { 'data-testid': 'game-tune', title: einfach ? 'Mehr Kontrolle: der KI-Spiel-Tuner für ' + g.name + ' (wechselt auf Profi)' : 'Der KI-Spiel-Tuner recherchiert die besten Einstellungen für ' + g.name + ' und misst das Ergebnis' }, onClick: () => tuneGame(ctx, g) })),
          einfach ? null : h('div', { class: 'boost-list' }, rows),
          einfach ? null : h('div', { class: 'game-foot' }, countEl)));
      syncState();
      card.syncState = syncState;
      return card;
    }

    // one detection at a time: a click while the automatic one runs waits for it (no "busy" hint)
    let inFlight = null;
    let wantToast = false;
    async function detect(manual) {
      if (manual) wantToast = true;
      if (inFlight) { if (manual) busyBtn(true); return inFlight; }
      inFlight = runDetect(manual).finally(() => { inFlight = null; });
      return inFlight;
    }
    function busyBtn(on) {
      detectBtn.disabled = on; detectBtn.classList.toggle('is-busy', on);
      if (on) detectBtn.setAttribute('aria-busy', 'true'); else detectBtn.removeAttribute('aria-busy');
    }
    async function runDetect(manual) {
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
        countNum.dataset.value = String(manual ? before : 0);
        fill(true);
        if (manual) toast(ctx.cache.games.length ? { type: 'ok', title: plural(ctx.cache.games.length, 'Spiel', 'Spiele') + ' gefunden' } : { type: 'info', title: 'Keine Spiele gefunden', text: 'Füge dein Spiel über „Spiel hinzufügen“ oder den Pfad zur .exe hinzu.' });
      } else if (!job && ctx.busy && !manual) {
        ctx.whenIdle(() => { if (el.isConnected && !ctx.cache.games) detect(false); });
      } else if (!ctx.cache.games) { ctx.cache.games = (ctx.settings.games || []).slice(); fill(true); }
    }
    async function pick() {
      const job = await ctx.runJob('pick-file', {}, { overlay: false, quiet: true });
      if (!job || job.status !== 'done') return;
      const p = job.result && job.result.path;
      if (!p) { toast({ type: 'info', title: 'Keine Datei gewählt', text: ctx.mode.simulate ? 'Im Testmodus gibt es keinen Dateidialog. Gib den Pfad einfach unten ein.' : 'Du kannst den Pfad auch unten eingeben.' }); pathInput.focus(); return; }
      addPath(p);
    }
    async function addPath(p) {
      p = String(p || '').trim().replace(/^"(.*)"$/, '$1');
      if (!p) { toast({ type: 'warn', title: 'Kein Pfad', text: 'Gib den vollständigen Pfad zur .exe-Datei ein.' }); pathInput.focus(); return; }
      if (!/\.exe$/i.test(p)) { toast({ type: 'warn', title: 'Keine .exe-Datei', text: 'Der Pfad muss auf eine .exe-Datei zeigen.' }); return; }
      const job = await ctx.runJob('game-boost', { path: p, priority: true, gpu: true, fso: true }, { overlay: false, quiet: true });
      if (job && job.status === 'done' && job.result && job.result.game) {
        const g = job.result.game;
        const old = (ctx.cache.games || []).find(x => String(x.path).toLowerCase() === String(g.path).toLowerCase());
        if (old && !g.art) g.art = old.art;
        if (old && (!g.source || g.source === 'manual')) { g.source = old.source; g.name = old.name; }
        ctx.cache.games = (ctx.cache.games || []).filter(x => x !== old);
        ctx.cache.games.unshift(g);
        pathInput.value = '';
        // the new game must be visible even when a filter or search hides the rest
        view.q = ''; search.value = ''; clearBtn.hidden = true; view.src = 'all';
        fill(false);
        toast({ type: 'ok', title: g.name + ' hinzugefügt', text: 'Alle drei Boosts sind an. Du kannst sie einzeln ausschalten.' });
      }
    }

    const gameTweaks = ctx.tweaks.filter(t => t.category === 'games');
    let renderer = null;
    if (gameTweaks.length) renderer = renderList(ctx, tweakList, gameTweaks, { groupBy: (t) => t.group || null });
    else tweakList.appendChild(emptyState({ icon: 'target', title: 'Keine Spiele-Tweaks', text: 'Der Katalog enthält noch keine spielspezifischen Tweaks.' }));
    ctx.on('statuses', () => renderer && renderer.update());
    ctx.on('pending', () => renderer && renderer.update());

    // automatic detection: one tick later, so the app's start-up scan (started right after the first
    // page mounts) goes first instead of being refused with "Bitte kurz warten"
    let offScan = null;
    function autoDetect() {
      if (!el.isConnected || ctx.cache.games) return;
      if (ctx.scanning) { if (!offScan) offScan = ctx.on('scanning', (on) => { if (!on) { offScan(); offScan = null; autoDetect(); } }); return; }
      detect(false);
    }
    fill(false);
    const autoTimer = setTimeout(autoDetect, 0);
    return { destroy() { clearTimeout(deb); clearTimeout(autoTimer); if (offScan) offScan(); if (renderer) renderer.cancel(); } };
  }
};
