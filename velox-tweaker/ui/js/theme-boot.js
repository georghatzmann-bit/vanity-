// Runs synchronously in <head> (a classic script - CSP script-src 'self'), before the first paint:
// the colour theme and the motion level this window showed last (localStorage, written by
// js/theme.js and js/motion.js). The backend's settings stay the truth and replace this as soon as
// /api/bootstrap answers; without anything stored, index.html's defaults (Signal, motion full) stay.
(function () {
  var root = document.documentElement;
  try {
    var t = JSON.parse(localStorage.getItem('velox.theme') || 'null');
    if (t && typeof t.id === 'string' && /^[a-z]{2,16}$/.test(t.id)) {
      if (t.id === 'custom' && t.vars && typeof t.vars === 'object') {
        for (var k in t.vars) {
          if (Object.prototype.hasOwnProperty.call(t.vars, k) && /^--[a-z0-9-]{2,40}$/.test(k) && typeof t.vars[k] === 'string' && t.vars[k].length < 120) root.style.setProperty(k, t.vars[k]);
        }
      }
      root.setAttribute('data-theme', t.id);
    }
  } catch (e) { /* storage blocked or garbage: the default theme */ }
  try {
    var m = JSON.parse(localStorage.getItem('velox.motion') || 'null');
    if (m && typeof m === 'object') {
      if (m.motion === 'full' || m.motion === 'reduced' || m.motion === 'off') root.setAttribute('data-motion', m.motion);
      if (m.fx === 'max' || m.fx === 'normal') root.setAttribute('data-fx', m.fx);
      if (m.bg === 'on' || m.bg === 'off') root.setAttribute('data-bg', m.bg);
      if (m.set === true) root.setAttribute('data-motion-set', '');
    }
  } catch (e) { /* defaults */ }
})();
