// The VELOX start sequence as a 2D scene (VELOX 4.2, third take: "Linie und Licht", one blade). Drawn with Canvas 2D in the headless
// browser of brand/tools/render-intro.mjs; encoded to brand/intro-long.webm / intro-short.webm (and one pair per colour theme).
// Nothing here runs in the product.
//
// Pure function of time: window.__renderAt(p, variant) draws the frame at progress p (0..1) of the long or the short clip and returns
// it as a PNG data URL. The picture is flat and graphic: the ground (baked in - the clip is opaque), the wordmark's own shapes
// (brand/intro.js PIECES = brand/wordmark.svg), ONE hairline, ONE soft bloom. No particles, no 3D, no camera.
//
// ONE motif carries the whole film, the brand's own slant (the direction of the cut edge of the tip). Everything travels along its
// normal:
//   1  a hairline draws the contour of the V from its foot, both sides at once (long only)
//   2  the form is flooded with light: an edge crosses the V, behind it the light settles into the flat colour
//   3  the blade: the same edge cuts the tip in with one exact line (the click) and runs on over E L O X, decelerating, each letter
//      standing clear and crisp behind it; a short wash of light trails the edge and is gone
//   4  the bloom goes, the last frame is exactly the flat static wordmark (the page puts its own pieces on top: no seam)
// The colours come from the theme (URL: ground, mark, text; light=1 for a light theme, where nothing glows: the same film in ink).
//
// Coordinates: wordmark units (the path data of wordmark.svg). In the frame 1 unit = K px; the viewBox box (-2 -2 228.52 60) is
// W / VIDEO.scale wide and centred in the 1280 x 720 frame (the page sizes the video at VIDEO.scale x the wordmark and centres it on it).
import { BEATS } from '../sound.js';
import { VIDEO } from '../intro.js';

const W = 1280, H = 720;
const K = W / (VIDEO.scale * 228.52);
const CX = 112.26, CY = 28;
const Q = new URLSearchParams(location.search);
const hexArg = (n, d) => '#' + (Q.get(n) || d).replace('#', '');
const GROUND = hexArg('ground', '09120F'), MARK = hexArg('mark', 'D6F23E'), TEXT = hexArg('text', 'EAF2ED');
const LIGHT = Q.get('light') === '1';
const SCALE = +(Q.get('scale') || 1);
const DITHER = Q.get('dither') !== '0';

// the wordmark (same data as brand/intro.js PIECES and brand/wordmark.svg)
const V_PTS = [[0, 8.96], [22.4, 56], [39.82, 22.51], [23.02, 22.51], [23.14, 22.28], [16.8, 8.96]];
const D_V = 'M0 8.96L22.4 56L39.82 22.51L23.02 22.51L23.14 22.28L16.8 8.96Z';
const D_TIP = 'M42.26 17.81L51.52 0L34.72 0L25.46 17.81Z';
const LETTERS = [
  { x0: 60.52, x1: 88.52, d: 'M60.52 0h11v56h-11zM60.52 0h28v11h-28zM60.52 22.5h24v11h-24zM60.52 45h28v11h-28z' },
  { x0: 96.52, x1: 122.52, d: 'M96.52 0h11v56h-11zM96.52 45h26v11h-26z' },
  { x0: 132.52, x1: 172.52, d: 'M144.52 0h16a12 12 0 0 1 12 12v32a12 12 0 0 1 -12 12h-16a12 12 0 0 1 -12 -12v-32a12 12 0 0 1 12 -12zM147.52 11h10a4 4 0 0 1 4 4v26a4 4 0 0 1 -4 4h-10a4 4 0 0 1 -4 -4v-26a4 4 0 0 1 4 -4z', evenodd: true },
  { x0: 180.52, x1: 224.52, d: 'M180.52 0h13.75L224.52 56h-13.75zM210.77 0h13.75L194.27 56h-13.75z' },
];
const P_V = new Path2D(D_V), P_TIP = new Path2D(D_TIP);
LETTERS.forEach((l) => { l.p = new Path2D(l.d); l.rule = l.evenodd ? 'evenodd' : 'nonzero'; });

// the brand's slant: the direction of the tip's cut edge, and its normal (the way every edge travels)
const DIR = (() => { const x = 34.72 - 25.46, y = 0 - 17.81, l = Math.hypot(x, y); return [x / l, y / l]; })();
const NRM = [-DIR[1], DIR[0]];
const proj = (x, y) => x * NRM[0] + y * NRM[1];
/** point on the slant line n.p = s at height y */
const onSlant = (s, y) => [(s - NRM[1] * y) / NRM[0], y];

const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const lerp = (a, b, t) => a + (b - a) * t;
const seg = (t, a, b) => (b <= a ? (t >= b ? 1 : 0) : clamp((t - a) / (b - a)));
const eInOut = (t) => 0.5 - 0.5 * Math.cos(Math.PI * clamp(t));
const eOut2 = (t) => 1 - Math.pow(1 - clamp(t), 2);
const eOut3 = (t) => 1 - Math.pow(1 - clamp(t), 3);
const smooth = (x, a, b) => eInOut((x - a) / (b - a));
const eBlade = (t) => 1 - Math.pow(1 - clamp(t), 2.6);       // fast out of the cut, long smooth landing
const hex = (c) => [parseInt(c.slice(1, 3), 16), parseInt(c.slice(3, 5), 16), parseInt(c.slice(5, 7), 16)];
const mix = (a, b, t) => { const A = hex(a), B = hex(b); return '#' + A.map((v, i) => Math.round(lerp(v, B[i], t)).toString(16).padStart(2, '0')).join(''); };
const rgba = (c, a) => { const A = hex(c); return `rgba(${A[0]},${A[1]},${A[2]},${a.toFixed(4)})`; };

const FLASH_V = LIGHT ? MARK : mix(MARK, '#FFFFFF', 0.62);       // the light that floods the V, settling into the flat colour
const FLASH_T = LIGHT ? TEXT : '#FFFFFF';                        // the wash on the letters
const EDGE = LIGHT ? MARK : '#FFFFFF';                           // the hairline

const canvas = document.getElementById('c');
canvas.width = Math.round(W * SCALE); canvas.height = Math.round(H * SCALE);
const ctx = canvas.getContext('2d', { willReadFrequently: true });
const lay = document.createElement('canvas'); lay.width = canvas.width; lay.height = canvas.height;
const lc = lay.getContext('2d');
const toWorld = (c) => c.setTransform(K * SCALE, 0, 0, K * SCALE, (W / 2 - CX * K) * SCALE, (H / 2 - CY * K) * SCALE);
const px = (n) => n / K;                                          // frame pixels -> wordmark units

const range = (pts) => { let a = Infinity, b = -Infinity; pts.forEach(([x, y]) => { const s = proj(x, y); a = Math.min(a, s); b = Math.max(b, s); }); return [a, b]; };
const R_TIP = range([[42.26, 17.81], [51.52, 0], [34.72, 0], [25.46, 17.81]]);
const R_V = range(V_PTS);
const R_WORD = range([[0, 0], [224.52, 0], [224.52, 56], [0, 56]]);

// ---- the V's contour as two paths from its foot, one up each side
function walk(points) {
  const L = [0]; for (let i = 1; i < points.length; i++) L.push(L[i - 1] + Math.hypot(points[i][0] - points[i - 1][0], points[i][1] - points[i - 1][1]));
  return { pts: points, L, len: L[L.length - 1] };
}
const SIDE_L = walk([V_PTS[1], V_PTS[0], V_PTS[5], V_PTS[4]]);
const SIDE_R = walk([V_PTS[1], V_PTS[2], V_PTS[3]]);
function pointAt(w, s) {
  s = clamp(s, 0, w.len);
  for (let i = 1; i < w.pts.length; i++) if (s <= w.L[i] + 1e-9) { const t = (s - w.L[i - 1]) / (w.L[i] - w.L[i - 1] || 1); return [lerp(w.pts[i - 1][0], w.pts[i][0], t), lerp(w.pts[i - 1][1], w.pts[i][1], t)]; }
  return w.pts[w.pts.length - 1];
}
function strokeRange(c, w, s0, s1) {
  if (s1 <= s0) return;
  c.beginPath(); let p = pointAt(w, s0); c.moveTo(p[0], p[1]);
  for (let i = 1; i < w.pts.length; i++) if (w.L[i] > s0 && w.L[i] < s1) c.lineTo(w.pts[i][0], w.pts[i][1]);
  p = pointAt(w, s1); c.lineTo(p[0], p[1]); c.stroke();
}

// ---- half planes along the slant: n.p <= e (behind the edge) and n.p >= e (ahead of it)
function halfPlane(c, e, behind) {
  const P0 = onSlant(e, -40), P1 = onSlant(e, 100);
  c.beginPath(); c.moveTo(P0[0], P0[1]); c.lineTo(P1[0], P1[1]);
  if (behind) { c.lineTo(-300, 100); c.lineTo(-300, -40); } else { c.lineTo(400, 100); c.lineTo(400, -40); }
  c.closePath();
}
const BIG = [-300, -100, 800, 400];

/** one shape up to the edge e: its flat colour, hard edge at e, a wash of light trailing the edge (`trail` units, strength `amt`) */
function reveal(c, path, rule, base, flash, e, trail, amt) {
  c.save(); halfPlane(c, e, true); c.clip();
  c.clip(path, rule);
  c.fillStyle = base; c.fillRect(BIG[0], BIG[1], BIG[2], BIG[3]);
  if (amt > 0.004 && !LIGHT) {
    const o = onSlant(e, 28), g = c.createLinearGradient(o[0], o[1], o[0] - NRM[0] * trail, o[1] - NRM[1] * trail);
    for (let i = 0; i <= 8; i++) { const t = i / 8; g.addColorStop(t, rgba(flash, amt * Math.pow(1 - t, 2.2))); }
    c.fillStyle = g; c.fillRect(BIG[0], BIG[1], BIG[2], BIG[3]);
  }
  c.restore();
}

/** the hairline: along the slant at edge position e, tapering to nothing at both ends */
function hairline(c, e, alpha, len = 80, width = 2.1) {
  if (alpha <= 0.003) return;
  const m = onSlant(e, 28), a = [m[0] - DIR[0] * len / 2, m[1] - DIR[1] * len / 2], b = [m[0] + DIR[0] * len / 2, m[1] + DIR[1] * len / 2];
  const g = c.createLinearGradient(a[0], a[1], b[0], b[1]);
  g.addColorStop(0, rgba(EDGE, 0)); g.addColorStop(0.28, rgba(EDGE, alpha)); g.addColorStop(0.72, rgba(EDGE, alpha)); g.addColorStop(1, rgba(EDGE, 0));
  c.save(); c.lineCap = 'butt'; c.lineWidth = px(width); c.strokeStyle = g; c.beginPath(); c.moveTo(a[0], a[1]); c.lineTo(b[0], b[1]); c.stroke(); c.restore();
}

/** the bloom: what is lit, blurred twice (tight and wide), added under the picture; `shapes` draws the lit shapes into the layer */
function bloom(c, amp, shapes) {
  if (amp <= 0.004 || LIGHT) return;
  lc.setTransform(1, 0, 0, 1, 0, 0); lc.globalCompositeOperation = 'source-over'; lc.filter = 'none'; lc.globalAlpha = 1; lc.clearRect(0, 0, lay.width, lay.height);
  toWorld(lc); shapes(lc);
  c.save(); c.setTransform(1, 0, 0, 1, 0, 0);
  for (const [blurU, a] of [[3.2, 0.5], [14, 0.2]]) {
    c.filter = `blur(${(blurU * K * SCALE).toFixed(1)}px)`; c.globalAlpha = clamp(amp * a, 0, 1); c.drawImage(lay, 0, 0);
  }
  c.restore();
}

function scene(c, T, B) {
  const hold = T >= B.hold;
  const [r0, r1] = B.rise, [f0, f1] = B.fill, [b0, b1] = B.blade, click = B.click;
  const uR = seg(T, r0, r1), tr = B.contour ? lerp(uR, eInOut(uR), 0.7) : 0;
  const fu = eInOut(seg(T, f0, f1));
  // the blade: first the cut over the tip (quick, lands), a beat, then the pass over E L O X (decelerating)
  const cutU = eOut3(seg(T, click, click + B.cut)), goU = lerp(eInOut(seg(T, click + B.go, b1)), eBlade(seg(T, click + B.go, b1)), 0.55);
  const bu = T < click ? 0 : 1;
  const TRAIL_V = 26, TRAIL_B = 40;
  const eV = lerp(R_V[0] - 2, R_V[1] + TRAIL_V + 2, fu);                    // the edge that floods the V
  const E_CUT = R_TIP[1] + 2.5;
  const eB = T < click + B.go ? lerp(R_TIP[0] - 1.5, E_CUT, cutU) : lerp(E_CUT, R_WORD[1] + TRAIL_B + 2, goU);   // the blade
  const flashV = 1 - eInOut(seg(T, f1 - 60, f1 + 330));                     // the V's light settles into the flat colour
  const flashB = 1 - eInOut(seg(T, b1 - 260, b1 + 40));

  // the bloom (under everything): grows as the V is flooded, a small pulse at the click, gone by the settle
  const pulse = T >= click ? 0.4 * Math.pow(1 - clamp((T - click) / 520), 2) : 0;
  const amp = (eInOut(seg(T, f0, click)) * 0.45 + pulse) * (1 - eInOut(seg(T, b1 - 220, B.settle[1])));
  if (!hold) bloom(c, amp, (l) => {
    l.save(); halfPlane(l, eV, true); l.clip(); l.fillStyle = MARK; l.fill(P_V); l.restore();
    l.save(); halfPlane(l, eB, true); l.clip(); l.fillStyle = MARK; l.fill(P_TIP); l.globalAlpha = 0.5; l.fillStyle = TEXT; LETTERS.forEach((x) => l.fill(x.p, x.rule)); l.restore();
  });

  // 1 the contour: only where the flood has not been yet
  if (B.contour && tr > 0 && fu < 1) {
    c.save(); halfPlane(c, eV - 0.2, false); c.clip();
    c.lineJoin = 'miter'; c.miterLimit = 6; c.lineWidth = px(2.4); c.strokeStyle = rgba(MARK, 0.95);
    const sl = SIDE_L.len * tr, sr = SIDE_R.len * tr;
    strokeRange(c, SIDE_L, 0, sl); strokeRange(c, SIDE_R, 0, sr);
    if (tr < 1) {   // the head: a short, brighter stretch
      c.strokeStyle = rgba(FLASH_V, 1); c.lineWidth = px(2.6);
      strokeRange(c, SIDE_L, Math.max(0, sl - 5), sl); strokeRange(c, SIDE_R, Math.max(0, sr - 5), sr);
    }
    c.restore();
  }
  // 2 the V, flooded with light
  if (fu > 0) reveal(c, P_V, 'nonzero', MARK, FLASH_V, eV, TRAIL_V, flashV * 0.95);
  if (fu > 0 && fu < 1) hairline(c, eV, (0.7 * Math.sin(Math.PI * Math.pow(fu, 0.8)) + (B.contour ? 0 : 0.2)) * (1 - smooth(eV, R_V[1] - 8, R_V[1] + 3)), 70, 1.8);   // (it goes out as it leaves the V: no line on its own)
  // 3 the blade: the tip, then E L O X
  if (bu > 0) {
    reveal(c, P_TIP, 'nonzero', MARK, FLASH_V, eB, TRAIL_B, flashB * 0.9);
    LETTERS.forEach((l) => reveal(c, l.p, l.rule, TEXT, FLASH_T, eB, TRAIL_B, flashB * 0.7));
    hairline(c, eB, (1 - smooth(eB, R_WORD[1] - 12, R_WORD[1] + 4)) * Math.min(1, (T - b0) / 30 + 0.3), 70, 2.2);
  }
  // 4 the settled picture: the flat colours, nothing else
  if (hold) { c.fillStyle = MARK; c.fill(P_V); c.fill(P_TIP); c.fillStyle = TEXT; LETTERS.forEach((l) => c.fill(l.p, l.rule)); }
}

// fixed-pattern grain on the dark haze only (the same noise in every frame costs the encoder nothing): the bloom's gradient would
// otherwise band, and the codec would show its blocks. Pure ground and the lit shapes are left exactly as drawn.
const GRAIN = (() => { const n = Math.round(W * SCALE) * Math.round(H * SCALE), a = new Int8Array(n); let s = 0x9e3779b1; for (let i = 0; i < n; i++) { s = (Math.imul(s, 1664525) + 1013904223) | 0; const r = (s >>> 24) / 255; a[i] = r < 0.25 ? -1 : r > 0.75 ? 1 : 0; } return a; })();
function grain(T, B) {
  if (!DITHER || LIGHT || T >= B.hold || SCALE < 1) return;
  const g = hex(GROUND), img = ctx.getImageData(0, 0, canvas.width, canvas.height), d = img.data;
  for (let i = 0, n = canvas.width * canvas.height; i < n; i++) {
    const o = i * 4, dr = d[o] - g[0], dg = d[o + 1] - g[1], db = d[o + 2] - g[2];
    if ((dr | dg | db) === 0) continue;
    if (dr > 34 || dg > 34 || db > 34 || dr < -2 || dg < -2 || db < -2) continue;
    const k = GRAIN[i]; if (!k) continue;
    d[o] += k; d[o + 1] += k; d[o + 2] += k;
  }
  ctx.putImageData(img, 0, 0);
}

function draw(p, variant) {
  const B = BEATS[variant] || BEATS.long, T = clamp(p) * B.dur;
  ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.globalCompositeOperation = 'source-over'; ctx.filter = 'none'; ctx.globalAlpha = 1;
  ctx.fillStyle = GROUND; ctx.fillRect(0, 0, canvas.width, canvas.height);
  toWorld(ctx);
  scene(ctx, T, B);
  grain(T, B);
}
window.__renderAt = (p, variant = 'long') => { draw(p, variant); return canvas.toDataURL('image/png'); };
window.__meta = { W, H, K, LIGHT, GROUND, MARK, TEXT };
window.__ready = true;
