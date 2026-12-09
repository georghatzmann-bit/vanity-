/* Runs in <head>, before the page paints: applies the remembered colour theme (default: Nacht = "zitrus") so there is
 * no flash. Loaded as a normal blocking script on purpose - it is tiny. The ids are the app's colour themes
 * (brand/themes.css): "zitrus" is Nacht, "tag" is its light twin, the other six are the colour chips. */
(function () {
  var IDS = ['zitrus', 'tag', 'lagune', 'koralle', 'bernstein', 'eis', 'flieder', 'graphit'];
  var t = 'zitrus';
  try {
    var s = localStorage.getItem('velox.site.theme');
    if (s === 'light') s = 'tag'; else if (s === 'dark') s = 'zitrus';   // values of the 2.x site
    if (IDS.indexOf(s) >= 0) t = s;
  } catch (e) { /* storage blocked */ }
  var root = document.documentElement;
  root.setAttribute('data-theme', t);
  root.classList.add('js');
  window.VELOX_THEMES = IDS;
})();
