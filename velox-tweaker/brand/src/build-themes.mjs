// Generates brand/themes.css (the eight colour themes of VELOX 3) from one table and checks every theme.
//   node brand/src/build-themes.mjs           write brand/themes.css and print the checks
//   node brand/src/build-themes.mjs --check   exit 1 if themes.css differs from the table (or a check fails)
//
// The table holds what the identity (brand/V3-IDENTITY.md section b) fixes: ground, first surface, text,
// text 2, accent and ink-on-accent. Everything else (three more surfaces, the lines, text 3, hover / pressed
// accent, a second accent) is derived here, the same way for every theme, in sRGB / OKLCH - plain hex in the
// output (no colour-mix at run time). Signal colours (ok / warn / risk / info) are the Nacht set, moved only
// where a theme's accent comes too close to one of them (CIEDE2000 < 22).
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const here = path.dirname(fileURLToPath(import.meta.url));
const brand = path.resolve(here, '..');
const themeJs = fs.readFileSync(path.join(brand, '..', 'ui/js/theme.js'), 'utf8');
// the colour maths of the theme engine (sRGB, WCAG, OKLCH, CIEDE2000): the same code the app and its tests use
const mathSrc = themeJs.slice(themeJs.indexOf('export function normHex'), themeJs.indexOf('// ------------------------------------------------------------------ "Eigene Farbe"'));
const M = await import('data:text/javascript,' + encodeURIComponent(mathSrc));
const { hexToRgb, rgbToHex, contrast, mix, toOklch, fromOklch, deltaE } = M;
const HEX = (c) => rgbToHex(c).toUpperCase();
const rgbs = (c) => (Array.isArray(c) ? c : hexToRgb(c)).map((v) => Math.round(v)).join(', ');

// ---- the table
const NIGHT_SIGNAL = { ok: '#4DDB9A', warn: '#F4B03A', risk: '#FF7468', info: '#5DC8E8' };
const THEMES = [
  { id: 'zitrus', name: 'Zitrus', desc: 'Zitrusgelb auf Tinte – die Standardfarbe', bg: '#09120F', s1: '#0E1A16', s2: '#14231E', s3: '#1B2E28', line: '#223730', line2: '#5C7A6B', text: '#EAF2ED', text2: '#A3B8AE', text3: '#7C9488', accent: '#D6F23E', ink: '#0A130B' },
  { id: 'tag', name: 'Tag', desc: 'Hell: Knochen, Tinte und Zitrus', light: true, bg: '#F3F1E8', s1: '#FBFAF4', s2: '#EAE8DB', s3: '#DFDCCB', line: '#D6D3C3', line2: '#808D7F', text: '#12201A', text2: '#475A50', text3: '#5B6C62', accent: '#D6F23E', accentText: '#3E5A06', ink: '#0A130B', btnBg: '#12201A', btnFg: '#D6F23E',
    signal: { ok: '#0E7C66', warn: '#8A5600', risk: '#B3261E', info: '#0B6B85' } },
  { id: 'lagune', name: 'Lagune', desc: 'Tiefes Petrol mit Türkis', bg: '#071214', s1: '#0C1C1F', text: '#E6F4F3', text2: '#9DBDBB', accent: '#46D6D0', ink: '#041413', signal: { ok: '#8EE06B', info: '#6FA8FF' } },
  { id: 'koralle', name: 'Koralle', desc: 'Warmes Dunkelbraun mit Koralle', bg: '#130E0C', s1: '#1B1411', text: '#F6EDE8', text2: '#BBA79D', accent: '#FF8466', ink: '#1A0A05', signal: { risk: '#F2487A' } },
  { id: 'bernstein', name: 'Bernstein', desc: 'Dunkles Oliv mit Bernstein', bg: '#120F08', s1: '#1A160C', text: '#F5F0E3', text2: '#B8AE93', accent: '#FFB938', ink: '#1A1003', signal: { warn: '#DDEE63', risk: '#FF6B6B' } },
  { id: 'eis', name: 'Eis', desc: 'Kühles Schiefer mit Eisblau', bg: '#0A1118', s1: '#101A24', text: '#E8F1F8', text2: '#9FB3C4', accent: '#8FD0FF', ink: '#051018', signal: { ok: '#8EE06B', info: '#3FD0C0' } },
  { id: 'flieder', name: 'Flieder', desc: 'Violettgrau mit Flieder', bg: '#110F16', s1: '#181621', text: '#EFEBF6', text2: '#ADA5BF', accent: '#C7ACFF', ink: '#120A22' },
  { id: 'graphit', name: 'Graphit', desc: 'Neutrales Graphit, ohne Farbe', bg: '#0D0F0E', s1: '#151817', text: '#ECEFED', text2: '#A2A9A5', accent: '#E9EDEA', ink: '#0B0D0C' },
];

// ---- derive
function derive(t) {
  const o = { ...t };
  const mixHex = (a, b, k) => HEX(mix(b, a, k));   // k of b over a
  if (!o.s2) o.s2 = mixHex(o.s1, o.text, 0.14);
  if (!o.s3) o.s3 = mixHex(o.s1, o.text, 0.28);
  if (!o.line) o.line = mixHex(o.bg, o.text, 0.18);
  if (!o.line2) o.line2 = mixHex(o.bg, o.text, 0.45);
  if (!o.text3) o.text3 = mixHex(o.bg, o.text2, 0.78);
  o.bone2 = o.light ? mixHex(o.text, o.text2, 0.45) : mixHex(o.text2, o.text, 0.6);
  o.accentText = o.accentText || o.accent;
  o.btnBg = o.btnBg || o.accent; o.btnFg = o.btnFg || o.ink;
  // hover / pressed accent: lighter / darker in OKLCH, kept in gamut; the ink text must keep 4.5:1 on both
  const k = toOklch(o.accent);
  const shade = (dl, dc) => HEX(fromOklch(Math.min(0.985, Math.max(0.05, k.L + dl)), k.C * dc, k.h));
  o.hi = shade(+0.04, 0.92); o.lo = shade(-0.06, 1);
  // second accent: the accent turned 150 degrees, a little lighter (charts, theme dots)
  o.accent2 = o.id === 'graphit' ? '#8FA39A' : o.light ? HEX(fromOklch(0.5, 0.12, (k.h + 150) % 360)) : HEX(fromOklch(Math.min(0.86, Math.max(0.74, k.L)), Math.min(k.C, 0.14), (k.h + 150) % 360));
  o.signal = { ...(o.light ? {} : NIGHT_SIGNAL), ...(o.signal || {}) };
  return o;
}
const OUT = THEMES.map(derive);

// Signal colours: keep each at least 22 CIEDE2000 away from the accent (and from each other); nudge only when needed.
function tuneSignals(o) {
  const names = ['ok', 'warn', 'risk', 'info'];
  const accentFill = o.light ? o.btnBg : o.accent;           // what stands next to a status colour: the accent the user sees
  const probes = o.light ? [o.accentText, o.accent] : [o.accent];
  const shifted = [];
  for (const n of names) {
    let c = o.signal[n];
    const bad = (x) => probes.some((p) => deltaE(x, p) < 22);
    if (!bad(c)) continue;
    // try other hues at the same lightness / chroma until clear of the accent and of the other status colours
    const base = toOklch(c);
    let best = null;
    for (let step = 6; step <= 180 && !best; step += 6) for (const dir of [1, -1]) {
      const cand = HEX(fromOklch(base.L, base.C, (base.h + dir * step + 360) % 360));
      if (!probes.some((p) => deltaE(cand, p) < 22) && names.every((m) => m === n || deltaE(cand, o.signal[m]) >= 22)) { best = cand; break; }
    }
    if (best) { shifted.push(n + ' ' + c + ' -> ' + best); o.signal[n] = best; }
  }
  o.shifted = shifted;
}
OUT.forEach(tuneSignals);

// ---- checks (what tests/ui "Farbthemen" asserts too)
const problems = [];
const need = (cond, msg) => { if (!cond) problems.push(msg); };
for (const o of OUT) {
  const c = (a, b) => contrast(a, b);
  need(c(o.text, o.bg) >= 7 && c(o.text, o.s2) >= 7, `${o.id}: text >= 7:1 on ground and surface 2 (${c(o.text, o.bg).toFixed(2)} / ${c(o.text, o.s2).toFixed(2)})`);
  need(c(o.text2, o.bg) >= 4.5 && c(o.text2, o.s2) >= 4.5, `${o.id}: text 2 >= 4.5:1 (${c(o.text2, o.s2).toFixed(2)})`);
  need(c(o.text3, o.bg) >= 4.5 && c(o.text3, o.s1) >= 4.5, `${o.id}: text 3 >= 4.5:1 (${c(o.text3, o.s1).toFixed(2)})`);
  need(c(o.accentText, o.bg) >= 4.5 && c(o.accentText, o.s1) >= 4.5, `${o.id}: accent text >= 4.5:1 (${c(o.accentText, o.s1).toFixed(2)})`);
  need(c(o.btnFg, o.btnBg) >= 4.5, `${o.id}: button text on button >= 4.5:1 (${c(o.btnFg, o.btnBg).toFixed(2)})`);
  need(c(o.ink, o.accent) >= 4.5 && c(o.ink, o.hi) >= 4.5 && c(o.ink, o.lo) >= 4.5, `${o.id}: ink on accent / hover / pressed >= 4.5:1 (${c(o.ink, o.lo).toFixed(2)})`);
  need(c(o.line2, o.bg) >= 3, `${o.id}: input border >= 3:1 on ground (${c(o.line2, o.bg).toFixed(2)})`);
  for (const n of ['ok', 'warn', 'risk', 'info']) need(c(o.signal[n], o.bg) >= 4.5 && c(o.signal[n], o.s1) >= 4.5, `${o.id}: ${n} >= 4.5:1 (${c(o.signal[n], o.s1).toFixed(2)})`);
  const probes = o.light ? [o.accentText, o.accent] : [o.accent];
  for (const n of ['ok', 'warn', 'risk', 'info']) need(probes.every((p) => deltaE(o.signal[n], p) >= 20), `${o.id}: ${n} distinct from the accent (dE ${Math.min(...probes.map((p) => deltaE(o.signal[n], p))).toFixed(1)})`);
  const sn = ['ok', 'warn', 'risk', 'info'];
  for (let i = 0; i < sn.length; i++) for (let j = i + 1; j < sn.length; j++) need(deltaE(o.signal[sn[i]], o.signal[sn[j]]) >= 20, `${o.id}: ${sn[i]} vs ${sn[j]} distinct (dE ${deltaE(o.signal[sn[i]], o.signal[sn[j]]).toFixed(1)})`);
}

// ---- write
function block(o) {
  const sel = o.id === 'zitrus' ? ':root, [data-theme="zitrus"]' : `[data-theme="${o.id}"]`;
  const s = o.signal;
  const L = [
    `${sel} {`,
    `  --vx-ink: ${o.bg}; --vx-ink-2: ${o.s1}; --vx-ink-3: ${o.s2}; --vx-ink-4: ${o.s3};`,
    `  --vx-line: ${o.line}; --vx-line-2: ${o.line2};`,
    `  --vx-bone: ${o.text}; --vx-bone-2: ${o.bone2}; --vx-ash: ${o.text2}; --vx-ash-2: ${o.text3};`,
    `  --vx-signal: ${o.accent}; --vx-signal-hi: ${o.hi}; --vx-signal-lo: ${o.lo}; --vx-on-signal: ${o.ink}; --vx-signal-text: ${o.accentText};`,
    `  --vx-signal-rgb: ${rgbs(o.accent)}; --vx-signal-2: ${o.accent2}; --vx-signal-2-rgb: ${rgbs(o.accent2)};`,
    `  --vx-btn-bg: ${o.btnBg}; --vx-btn-fg: ${o.btnFg}; --vx-mark: ${o.light ? o.text : o.accent};`,
    `  --vx-bone-rgb: ${rgbs(o.text)}; --vx-ink-rgb: ${rgbs(o.bg)};`,
    `  --vx-safe: ${s.ok}; --vx-safe-rgb: ${rgbs(s.ok)}; --vx-mid: ${s.warn}; --vx-mid-rgb: ${rgbs(s.warn)};`,
    `  --vx-risk: ${s.risk}; --vx-risk-rgb: ${rgbs(s.risk)}; --vx-info: ${s.info}; --vx-info-rgb: ${rgbs(s.info)};`,
    `  --vx-scheme: ${o.light ? 'light' : 'dark'};`,
    `}`,
  ];
  return (o.shifted && o.shifted.length ? `/* signal colours moved away from the accent: ${o.shifted.join('; ')} */\n` : '') + L.join('\n');
}
const header = `/* VELOX 3 colour themes - GENERATED by brand/src/build-themes.mjs (edit the table there, not this file).
 * ui/brand/themes.css is a byte-identical copy (node tools/sync-brand.mjs).
 *
 * "Zitrus" (Nacht) is the default and also what tokens.css declares on :root; "Tag" is its light twin; the other six
 * (Lagune, Koralle, Bernstein, Eis, Flieder, Graphit) are derived from the same frame. A theme is: ground + four
 * surfaces (--vx-ink ... -4), two lines (--vx-line, --vx-line-2 = the 3:1 input border), text in three steps
 * (--vx-bone, -bone-2, --vx-ash, --vx-ash-2), the accent (--vx-signal, hover -hi, pressed -lo, --vx-on-signal = ink on
 * it, --vx-signal-text = the accent as text colour: moss on Tag, --vx-mark = the colour of the V and the line: citrus on Nacht, ink on Tag), the button pair (--vx-btn-bg / -fg: on Tag ink with
 * citrus text, never citrus on white) and the four status colours (ok / warn / risk / info).
 * Every value is machine-checked (the generator, and tests/ui "Farbthemen"): text >= 7:1, secondary text >= 4.5:1,
 * ink on the accent (also hover / pressed) >= 4.5:1, status colours >= 4.5:1 and CIEDE2000 >= 20 away from the accent
 * and from each other. "Eigene Farbe" (data-theme="custom") gets its palette as CSSOM properties from ui/js/theme.js.
 * The mapping onto the app's names (--bg, --s1 ...) is tokens-app.css, re-declared on every [data-theme] element so a
 * preview tile in Einstellungen -> Aussehen is the real theme, live. */
`;
const css = header + '\n' + OUT.map(block).join('\n\n') + '\n';
const file = path.join(brand, 'themes.css');
if (process.argv.includes('--check')) {
  const cur = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : '';
  if (cur !== css) { console.log('brand/themes.css is out of date - run: node brand/src/build-themes.mjs'); process.exit(1); }
} else fs.writeFileSync(file, css);
for (const o of OUT) console.log(`${o.id.padEnd(10)} bg ${o.bg} accent ${o.accent} hi ${o.hi} lo ${o.lo} text-on-bg ${contrast(o.text, o.bg).toFixed(1)} accent-on-bg ${contrast(o.accentText, o.bg).toFixed(1)} ink-on-accent ${contrast(o.ink, o.accent).toFixed(1)} ${o.shifted.length ? 'SHIFT ' + o.shifted.join('; ') : ''}`);
if (problems.length) { console.log('\nPROBLEMS:\n ' + problems.join('\n ')); process.exit(1); }
console.log('\nall theme checks pass');
