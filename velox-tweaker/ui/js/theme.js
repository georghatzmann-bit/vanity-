// VELOX colour themes (2.0, area "Themes & Motion"). The curated combinations live in
// brand/themes.css (ui/brand/themes.css); this module switches them, builds "Eigene Farbe" from a
// picked colour (corrected until it meets the contrast rules) and remembers the choice.
//
//   settings.theme       'signal' (default) | 'cyber' | 'toxic' | 'blutmond' | 'ultraviolett' | 'eis' | 'gold' | 'custom'
//   settings.themeColor  '#rrggbb' - the colour the user picked for 'custom' (the correction is derived)
//
// The backend's settings are the truth (localStorage is per window: the app's origin carries a
// random port, see ARCHITECTURE.md section 11). localStorage 'velox.theme' only lets a reload in the
// same window paint the theme at once: js/theme-boot.js applies it before the first paint.
// Every switch fires the window event "vx-themechange" ({ detail: { theme, color } }): canvas code
// re-reads its colours with getComputedStyle(document.documentElement) then.

export const THEMES = [
  { id: 'signal', name: 'Signal', desc: 'Signalorange und Glut – das VELOX-Original' },
  { id: 'cyber', name: 'Cyber', desc: 'Elektrisches Cyan und heißes Magenta' },
  { id: 'toxic', name: 'Toxic', desc: 'Säuregrün und Türkis' },
  { id: 'blutmond', name: 'Blutmond', desc: 'Karmesinrot und Bernstein' },
  { id: 'ultraviolett', name: 'Ultraviolett', desc: 'Violett und Elektroblau' },
  { id: 'eis', name: 'Eis', desc: 'Gletscherblau und Weiß' },
  { id: 'gold', name: 'Gold', desc: 'Gold auf echtem Schwarz' }
];
export const CUSTOM_THEME = { id: 'custom', name: 'Eigene Farbe', desc: 'Deine Farbe – automatisch gut lesbar gemacht' };
export const DEFAULT_THEME = 'signal';
export const DEFAULT_COLOR = '#3DA9FF';
const IDS = new Set(THEMES.map(t => t.id).concat(CUSTOM_THEME.id));
const STORE = 'velox.theme';
const root = document.documentElement;

/** settings -> { id, color } with every invalid value replaced by its default. */
export function themeOf(settings) {
  const s = settings || {};
  const id = typeof s.theme === 'string' && IDS.has(s.theme) ? s.theme : DEFAULT_THEME;
  const color = normHex(s.themeColor) || DEFAULT_COLOR;
  return { id, color };
}
export function themeName(id) {
  if (id === CUSTOM_THEME.id) return CUSTOM_THEME.name;
  const t = THEMES.find(x => x.id === id);
  return t ? t.name : THEMES[0].name;
}

// ------------------------------------------------------------------ colour math (sRGB, WCAG, OKLCH, CIEDE2000)
export function normHex(v) {
  if (typeof v !== 'string') return null;
  const m = v.trim().match(/^#?([0-9a-f]{6}|[0-9a-f]{3})$/i);
  if (!m) return null;
  let x = m[1].toLowerCase();
  if (x.length === 3) x = x.split('').map(c => c + c).join('');
  return '#' + x;
}
export function hexToRgb(hex) { const h = normHex(hex) || '#000000'; return [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16)); }
export function rgbToHex(rgb) { return '#' + rgb.map(v => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, '0')).join(''); }
/** 'rgb(1, 2, 3)' / 'rgba(...)' / '#hex' / '1, 2, 3' -> [r, g, b] (alpha ignored) or null */
export function parseColor(v) {
  if (!v) return null;
  const s = String(v).trim();
  if (s[0] === '#') return normHex(s) ? hexToRgb(s) : null;
  const m = s.match(/(-?[\d.]+)\s*,\s*(-?[\d.]+)\s*,\s*(-?[\d.]+)/);
  return m ? [Number(m[1]), Number(m[2]), Number(m[3])] : null;
}
const toLin = (v) => { v /= 255; return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); };
const fromLin = (v) => 255 * (v <= 0.0031308 ? 12.92 * v : 1.055 * Math.pow(v, 1 / 2.4) - 0.055);
export function luminance(c) { const [r, g, b] = (Array.isArray(c) ? c : hexToRgb(c)).map(toLin); return 0.2126 * r + 0.7152 * g + 0.0722 * b; }
/** WCAG 2.x contrast ratio of two colours (hex or [r,g,b]). */
export function contrast(a, b) { const x = luminance(a), y = luminance(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05); }
/** a over b with alpha (sRGB, like the browser composites) */
export function mix(a, b, alpha) { const x = Array.isArray(a) ? a : hexToRgb(a), y = Array.isArray(b) ? b : hexToRgb(b); return x.map((v, i) => v * alpha + y[i] * (1 - alpha)); }

function rgbToOklab(rgb) {
  const [r, g, b] = rgb.map(toLin);
  const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return [0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s, 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s];
}
function oklabToLinear([L, a, b]) {
  const l = Math.pow(L + 0.3963377774 * a + 0.2158037573 * b, 3);
  const m = Math.pow(L - 0.1055613458 * a - 0.0638541728 * b, 3);
  const s = Math.pow(L - 0.0894841775 * a - 1.2914855480 * b, 3);
  return [4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s, -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s, -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s];
}
export function toOklch(c) { const [L, a, b] = rgbToOklab(Array.isArray(c) ? c : hexToRgb(c)); let h = Math.atan2(b, a) * 180 / Math.PI; if (h < 0) h += 360; return { L, C: Math.hypot(a, b), h }; }
/** OKLCH -> [r,g,b]; chroma is reduced until the colour fits into sRGB. */
export function fromOklch(L, C, h) {
  L = Math.max(0, Math.min(1, L));
  const rad = h * Math.PI / 180;
  for (let c = Math.max(0, C); ; c -= 0.004) {
    const lin = oklabToLinear([L, Math.max(0, c) * Math.cos(rad), Math.max(0, c) * Math.sin(rad)]);
    if (c <= 0 || lin.every(v => v >= -0.0005 && v <= 1.0005)) return lin.map(v => fromLin(Math.max(0, Math.min(1, v))));
  }
}
function lab(c) {
  const [r, g, b] = (Array.isArray(c) ? c : hexToRgb(c)).map(toLin);
  const f = (t) => (t > 0.008856 ? Math.cbrt(t) : 7.787 * t + 16 / 116);
  const x = f((r * 0.4124 + g * 0.3576 + b * 0.1805) / 0.95047), y = f(r * 0.2126 + g * 0.7152 + b * 0.0722), z = f((r * 0.0193 + g * 0.1192 + b * 0.9505) / 1.08883);
  return [116 * y - 16, 500 * (x - y), 200 * (y - z)];
}
/** CIEDE2000 colour difference (how different two colours look; > ~20 is clearly apart). */
export function deltaE(c1, c2) {
  const [L1, a1, b1] = lab(c1), [L2, a2, b2] = lab(c2), rad = Math.PI / 180;
  const C1 = Math.hypot(a1, b1), C2 = Math.hypot(a2, b2), Cb = (C1 + C2) / 2;
  const G = 0.5 * (1 - Math.sqrt(Math.pow(Cb, 7) / (Math.pow(Cb, 7) + Math.pow(25, 7))));
  const a1p = (1 + G) * a1, a2p = (1 + G) * a2, C1p = Math.hypot(a1p, b1), C2p = Math.hypot(a2p, b2);
  const hue = (a, b) => { if (a === 0 && b === 0) return 0; const x = Math.atan2(b, a) / rad; return x < 0 ? x + 360 : x; };
  const h1p = hue(a1p, b1), h2p = hue(a2p, b2);
  const dL = L2 - L1, dC = C2p - C1p;
  let dh = 0;
  if (C1p * C2p !== 0) { dh = h2p - h1p; if (dh > 180) dh -= 360; else if (dh < -180) dh += 360; }
  const dH = 2 * Math.sqrt(C1p * C2p) * Math.sin(dh * rad / 2);
  const Lb = (L1 + L2) / 2, Cbp = (C1p + C2p) / 2;
  let hb = h1p + h2p;
  if (C1p * C2p !== 0) hb = Math.abs(h1p - h2p) > 180 ? (h1p + h2p < 360 ? (h1p + h2p + 360) / 2 : (h1p + h2p - 360) / 2) : (h1p + h2p) / 2;
  const T = 1 - 0.17 * Math.cos((hb - 30) * rad) + 0.24 * Math.cos(2 * hb * rad) + 0.32 * Math.cos((3 * hb + 6) * rad) - 0.20 * Math.cos((4 * hb - 63) * rad);
  const dT = 30 * Math.exp(-Math.pow((hb - 275) / 25, 2));
  const Rc = 2 * Math.sqrt(Math.pow(Cbp, 7) / (Math.pow(Cbp, 7) + Math.pow(25, 7)));
  const Sl = 1 + (0.015 * Math.pow(Lb - 50, 2)) / Math.sqrt(20 + Math.pow(Lb - 50, 2));
  const Sc = 1 + 0.045 * Cbp, Sh = 1 + 0.015 * Cbp * T, Rt = -Math.sin(2 * dT * rad) * Rc;
  return Math.sqrt(Math.pow(dL / Sl, 2) + Math.pow(dC / Sc, 2) + Math.pow(dH / Sh, 2) + Rt * (dC / Sc) * (dH / Sh));
}

// ------------------------------------------------------------------ "Eigene Farbe"
export const RISK = { ok: '#3FC98A', warn: '#E9C440', err: '#F25A80' };
/** Contrast rules every theme has to meet (tests/ui checks the curated ones with the same numbers). */
export const RULES = { text: 7, muted: 4.5, onAccent: 4.5, accentBg: 3, riskDE: 20 };

// the CSS filter that takes the intro's signal orange (#FF5A1F) closest to `target`
function introFilter(target) {
  const src = [255, 90, 31], goal = lab(target);
  let best = null;
  for (let d = -180; d < 180; d += 4) {
    const a = d * Math.PI / 180, cs = Math.cos(a), sn = Math.sin(a);
    const m = [0.213 + cs * 0.787 - sn * 0.213, 0.715 - cs * 0.715 - sn * 0.715, 0.072 - cs * 0.072 + sn * 0.928,
      0.213 - cs * 0.213 + sn * 0.143, 0.715 + cs * 0.285 + sn * 0.140, 0.072 - cs * 0.072 - sn * 0.283,
      0.213 - cs * 0.213 - sn * 0.787, 0.715 - cs * 0.715 + sn * 0.715, 0.072 + cs * 0.928 + sn * 0.072];
    const rot = [0, 3, 6].map(i => Math.max(0, Math.min(255, m[i] * src[0] + m[i + 1] * src[1] + m[i + 2] * src[2])));
    for (const s of [0.6, 0.8, 1, 1.25, 1.6, 2, 2.5]) {
      const sm = [0.213 + 0.787 * s, 0.715 - 0.715 * s, 0.072 - 0.072 * s, 0.213 - 0.213 * s, 0.715 + 0.285 * s, 0.072 - 0.072 * s, 0.213 - 0.213 * s, 0.715 - 0.715 * s, 0.072 + 0.928 * s];
      const sat = [0, 3, 6].map(i => Math.max(0, Math.min(255, sm[i] * rot[0] + sm[i + 1] * rot[1] + sm[i + 2] * rot[2])));
      for (const b of [0.9, 1, 1.25, 1.5, 1.8, 2.2]) {
        const o = lab(sat.map(v => Math.min(255, v * b)));
        const e = Math.hypot(o[0] - goal[0], o[1] - goal[1], o[2] - goal[2]);
        if (!best || e < best.e) best = { e, f: 'hue-rotate(' + d + 'deg) saturate(' + s + ') brightness(' + b + ')' };
      }
    }
  }
  return best.f;
}

/**
 * Turns any picked colour into a full theme that meets RULES: the hue is moved away from the risk
 * colours when it is too close (dE2000 < 20), the lightness raised until dark text on the accent
 * (normal, hover, pressed) reaches 4.5:1, surfaces are tinted towards the hue.
 * Returns { input, accent, vars (CSS custom properties), changed, notes[] }.
 */
const memo = new Map();
export function customTheme(input) {
  const key = normHex(input) || DEFAULT_COLOR;
  if (!memo.has(key)) { if (memo.size > 64) memo.clear(); memo.set(key, buildCustom(key)); }
  const t = memo.get(key);
  return { input: t.input, accent: t.accent, vars: Object.assign({}, t.vars), changed: t.changed, notes: t.notes.slice() };
}
function buildCustom(pick) {
  const src = toOklch(pick);
  const grey = src.C < 0.035;
  const notes = [];
  const build = (h) => {
    const ct = grey ? 0 : Math.min(0.022, src.C * 0.16);
    const C = grey ? src.C : Math.max(0.09, src.C);
    const ink = fromOklch(0.15, ct * 0.7, h);
    const on = fromOklch(0.17, ct, h);
    // lightness: dark text on the pressed shade (L - 0.06) must reach 4.6:1
    let L = Math.min(0.94, Math.max(src.L, 0.5));
    let acc, lo, hi;
    for (;;) {
      acc = fromOklch(L, C, h); lo = fromOklch(L - 0.06, C, h); hi = fromOklch(Math.min(0.99, L + 0.055), C * 0.92, h);
      if (L >= 0.94 || (contrast(on, lo) >= 4.6 && contrast(on, acc) >= 4.6 && contrast(on, hi) >= 4.6 && contrast(acc, ink) >= 3.2)) break;
      L += 0.005;
    }
    return { h, L, C, ct, ink, on, acc, lo, hi };
  };
  const riskMin = (c) => Math.min(...Object.values(RISK).map(r => deltaE(c, r)));
  let best = build(src.h);
  if (!grey && riskMin(best.acc) < RULES.riskDE) {
    let top = best;
    for (let step = 3; step <= 72; step += 3) {
      let hit = null;
      for (const dir of [1, -1]) {
        const cand = build((src.h + dir * step + 360) % 360);
        if (riskMin(cand.acc) > riskMin(top.acc)) top = cand;
        if (riskMin(cand.acc) >= RULES.riskDE) { hit = cand; break; }
      }
      if (hit) { top = hit; break; }
    }
    best = top;
    const near = Object.entries(RISK).sort((a, b) => deltaE(pick, a[1]) - deltaE(pick, b[1]))[0][0];
    notes.push('Farbton leicht verschoben – zu nah an ' + ({ ok: 'Grün („Sicher“)', warn: 'Gelb („Mittel“)', err: 'Rot („Riskant“)' })[near] + '.');
  }
  const { h, ct, ink, on, acc, lo, hi } = best;
  if (best.L > src.L + 0.02) notes.push('Aufgehellt, damit Schrift darauf gut lesbar bleibt.');
  const ink2 = fromOklch(0.18, ct * 0.8, h), ink3 = fromOklch(0.205, ct * 0.85, h), ink4 = fromOklch(0.235, ct * 0.9, h);
  const line = fromOklch(0.285, ct, h), line2 = fromOklch(0.395, ct, h);
  const bone = fromOklch(0.955, Math.min(0.014, ct * 0.6), h), bone2 = fromOklch(0.85, Math.min(0.018, ct * 0.7), h);
  // muted / faint: as dark as the rules allow (secondary text should not shout)
  let ash, ash2;
  for (let l = 0.64; l < 0.9; l += 0.005) { ash = fromOklch(l, ct * 1.1, h); if (contrast(ash, ink3) >= 4.9 && contrast(ash, ink) >= 5.2) break; }
  for (let l = 0.6; l < 0.9; l += 0.005) { ash2 = fromOklch(l, ct * 1.1, h); if (contrast(ash2, ink2) >= 4.5 && contrast(ash2, ink) >= 4.7) break; }
  const acc2 = grey ? fromOklch(0.86, 0, h) : fromOklch(Math.max(0.74, best.L), Math.min(best.C, 0.17), (h + 150) % 360);
  const hex = (c) => rgbToHex(c).toUpperCase();
  const rgbs = (c) => c.map(v => Math.round(v)).join(', ');
  const accent = hex(acc);
  const vars = {
    '--vx-ink': hex(ink), '--vx-ink-2': hex(ink2), '--vx-ink-3': hex(ink3), '--vx-ink-4': hex(ink4),
    '--vx-line': hex(line), '--vx-line-2': hex(line2),
    '--vx-bone': hex(bone), '--vx-bone-2': hex(bone2), '--vx-ash': hex(ash), '--vx-ash-2': hex(ash2),
    '--vx-signal': accent, '--vx-signal-hi': hex(hi), '--vx-signal-lo': hex(lo), '--vx-on-signal': hex(on),
    '--vx-signal-rgb': rgbs(acc), '--vx-signal-2': hex(acc2), '--vx-signal-2-rgb': rgbs(acc2),
    '--vx-bone-rgb': rgbs(bone), '--vx-ink-rgb': rgbs(ink),
    '--vx-safe': RISK.ok, '--vx-safe-rgb': '63, 201, 138', '--vx-mid': RISK.warn, '--vx-mid-rgb': '233, 196, 64', '--vx-risk': RISK.err, '--vx-risk-rgb': '242, 90, 128',
    '--glow-a': String(Math.max(0.55, Math.min(1, 0.32 / Math.max(0.1, luminance(acc))))),
    '--intro-fx': introFilter(acc)
  };
  return { input: pick, accent, vars, changed: deltaE(pick, acc) > 2.5, notes };
}
export const CUSTOM_VARS = Object.keys(customTheme(DEFAULT_COLOR).vars);

/** The live colours of the current theme (canvas code calls this at draw time and on vx-themechange). */
export function themeColors(el) {
  const cs = getComputedStyle(el || root);
  const get = (n) => cs.getPropertyValue(n).trim();
  const rgb = (n, fb) => parseColor(get(n)) || fb;
  return {
    theme: root.dataset.theme || DEFAULT_THEME,
    accent: rgb('--accent', [255, 90, 31]), accent2: rgb('--accent-2', [255, 165, 58]), bg: rgb('--bg', [12, 13, 15]),
    s1: rgb('--s1', [20, 21, 24]), text: rgb('--text', [236, 233, 226]), muted: rgb('--muted', [142, 139, 133]),
    ok: rgb('--ok', [63, 201, 138]), warn: rgb('--warn', [233, 196, 64]), err: rgb('--err', [242, 90, 128])
  };
}

// ------------------------------------------------------------------ applying a theme
let current = { id: null, color: null };
/** what is on screen now */
export function currentTheme() { return { id: current.id || root.dataset.theme || DEFAULT_THEME, color: current.color }; }

function paint(id, color) {
  if (id === 'custom') {
    const t = customTheme(color);
    for (const [k, v] of Object.entries(t.vars)) root.style.setProperty(k, v);
  } else {
    for (const k of CUSTOM_VARS) root.style.removeProperty(k);
  }
  root.dataset.theme = id;
  current = { id, color: id === 'custom' ? color : null };
  try {
    const vars = id === 'custom' ? customTheme(color).vars : null;
    localStorage.setItem(STORE, JSON.stringify({ id, color: id === 'custom' ? color : null, vars }));
  } catch { /* storage blocked: the backend still has it */ }
  try { window.dispatchEvent(new CustomEvent('vx-themechange', { detail: { theme: id, color: current.color } })); } catch { /* old engine */ }
}

const motionOn = () => root.dataset.motion !== 'reduced' && root.dataset.motion !== 'off';

/**
 * Shows theme `id` (and `color` for 'custom'). opts.origin {x, y}: the switch ripples out from that
 * point (View Transitions API) or cross-fades (fallback); with reduced / no motion it is instant.
 * Returns a promise that resolves when the new colours are fully on screen.
 */
export function applyTheme(id, color, opts = {}) {
  id = IDS.has(id) ? id : DEFAULT_THEME;
  color = normHex(color) || DEFAULT_COLOR;
  if (current.id === id && (id !== 'custom' || current.color === color) && root.dataset.theme === id) return Promise.resolve(false);
  const animate = !!opts.origin && motionOn();
  if (animate && document.startViewTransition && !opts.noRipple) {
    const { x, y } = opts.origin;
    const r = Math.hypot(Math.max(x, innerWidth - x), Math.max(y, innerHeight - y));
    root.classList.add('vt-theme');
    let vt;
    try { vt = document.startViewTransition(() => paint(id, color)); } catch { root.classList.remove('vt-theme'); paint(id, color); return Promise.resolve(true); }
    vt.ready.then(() => {
      root.animate({ clipPath: ['circle(0px at ' + x + 'px ' + y + 'px)', 'circle(' + Math.ceil(r) + 'px at ' + x + 'px ' + y + 'px)'] },
        { duration: root.dataset.fx === 'normal' ? 420 : 620, easing: 'cubic-bezier(.2, .9, .25, 1)', pseudoElement: '::view-transition-new(root)' });
    }).catch(() => {});
    return vt.finished.catch(() => {}).then(() => { root.classList.remove('vt-theme'); return true; });
  }
  if (animate) {
    root.classList.add('theme-fade');
    paint(id, color);
    return new Promise((res) => setTimeout(() => { root.classList.remove('theme-fade'); res(true); }, 520));
  }
  paint(id, color);
  return Promise.resolve(true);
}

/** settings -> screen (no animation): called on boot and after every settings save. */
export function applyThemeSettings(settings, opts) {
  const t = themeOf(settings);
  return applyTheme(t.id, t.color, opts);
}
