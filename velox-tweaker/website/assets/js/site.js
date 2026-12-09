/* VELOX website - shared behaviour for every page (classic script, deferred): the values from config.js (version,
 * download link, size), the Nacht/Tag switch, the colour chips (home), the stats numbers, the year and the page-progress
 * hairline under the header. No tracking, no requests except assets/data/stats.json on pages that show numbers. */
(function () {
  'use strict';
  var doc = document, root = doc.documentElement;
  var cfg = window.VELOX_SITE || {};
  var IDS = window.VELOX_THEMES || ['zitrus', 'tag'];

  function store(k, v) { try { localStorage.setItem(k, v); } catch (e) { /* storage blocked */ } }
  function load(k) { try { return localStorage.getItem(k); } catch (e) { return null; } }
  function all(sel, el) { return Array.prototype.slice.call((el || doc).querySelectorAll(sel)); }

  // ---- values from config.js (version, download link, size, optional checksum)
  all('[data-velox]').forEach(function (el) {
    var key = el.getAttribute('data-velox');
    if (key === 'download' && cfg.download) el.setAttribute('href', cfg.download);
    else if (key === 'source' && cfg.source) el.setAttribute('href', cfg.source);
    else if (key === 'version' && cfg.version) el.textContent = cfg.version;
    else if (key === 'major' && cfg.version) el.textContent = String(cfg.version).split('.')[0];
    else if (key === 'size' && cfg.size) el.textContent = cfg.size;
    else if (key === 'sha256') { if (cfg.sha256) { el.textContent = cfg.sha256; el.hidden = false; var w = el.closest('[data-sha-wrap]'); if (w) w.hidden = false; } }
  });
  all('[data-year]').forEach(function (el) { el.textContent = String(new Date().getFullYear()); });

  // ---- theme: Nacht/Tag switch + colour chips. data-theme on <html> is the app's theme id.
  var lastDark = load('velox.site.accent');
  if (IDS.indexOf(lastDark) < 0 || lastDark === 'tag') lastDark = 'zitrus';
  function current() { return root.getAttribute('data-theme') || 'zitrus'; }
  function applyTheme(id) {
    if (IDS.indexOf(id) < 0) return;
    root.setAttribute('data-theme', id);
    store('velox.site.theme', id);
    if (id !== 'tag') { lastDark = id; store('velox.site.accent', id); }
    sync();
    try { window.dispatchEvent(new CustomEvent('velox-theme', { detail: { id: id } })); } catch (e) { /* old browser */ }
  }
  function sync() {
    var id = current(), light = id === 'tag';
    all('[data-theme-toggle]').forEach(function (b) {
      b.setAttribute('aria-checked', light ? 'true' : 'false');
      b.setAttribute('title', light ? 'Tag – zu Nacht wechseln' : 'Nacht – zu Tag wechseln');
    });
    all('[data-theme-chip]').forEach(function (b) {
      var on = b.getAttribute('data-theme-chip') === id;
      b.setAttribute('aria-checked', on ? 'true' : 'false');
      b.tabIndex = on || (id === 'tag' && b.getAttribute('data-theme-chip') === 'zitrus') ? 0 : -1;
    });
    var meta = doc.querySelector('meta[name="theme-color"]');
    if (meta) meta.setAttribute('content', getComputedStyle(root).getPropertyValue('--bg').trim() || '#09120F');
  }
  all('[data-theme-toggle]').forEach(function (b) {
    b.addEventListener('click', function () { applyTheme(current() === 'tag' ? lastDark : 'tag'); });
  });
  var chips = all('[data-theme-chip]');
  chips.forEach(function (b, i) {
    b.addEventListener('click', function () { applyTheme(b.getAttribute('data-theme-chip')); });
    b.addEventListener('keydown', function (e) {   // radiogroup: arrows move and select
      var d = e.key === 'ArrowRight' || e.key === 'ArrowDown' ? 1 : e.key === 'ArrowLeft' || e.key === 'ArrowUp' ? -1 : 0;
      if (!d) return;
      e.preventDefault();
      var n = chips[(i + d + chips.length) % chips.length];
      n.focus(); applyTheme(n.getAttribute('data-theme-chip'));
    });
  });
  sync();

  // ---- page progress: a 2 px line under the header that fills while you read (the brand's "Linie")
  var prog = doc.querySelector('.site-header .prog');
  if (prog) {
    var tick = false;
    var upd = function () {
      tick = false;
      var max = doc.documentElement.scrollHeight - window.innerHeight;
      prog.style.setProperty('--prog', max > 0 ? Math.min(1, Math.max(0, window.scrollY / max)).toFixed(4) : '0');
    };
    window.addEventListener('scroll', function () { if (!tick) { tick = true; requestAnimationFrame(upd); } }, { passive: true });
    window.addEventListener('resize', upd);
    upd();
  }

  // ---- numbers from the catalog (elements with data-count="tweaks" ...; the HTML carries the same values as fallback)
  var counts = all('[data-count]');
  if (counts.length && window.fetch) {
    fetch('assets/data/stats.json').then(function (r) { return r.ok ? r.json() : null; }).then(function (s) {
      if (!s) return;
      var c = s.catalog || {}, map = {
        tweaks: c.tweaks, presets: (c.bases || 0) + (c.addons || 0), games: s.tuner && s.tuner.games, detweak: c.detweak,
        cleanup: c.cleanup, repair: c.repair, themes: s.themes && s.themes.length, safe: c.risk && c.risk.safe,
        moderate: c.risk && c.risk.moderate, risky: c.risk && c.risk.risky, categories: c.categories
      };
      counts.forEach(function (el) { var v = map[el.getAttribute('data-count')]; if (v != null) el.textContent = String(v); });
    }).catch(function () { /* the fallback numbers in the HTML stay */ });
  }
})();
