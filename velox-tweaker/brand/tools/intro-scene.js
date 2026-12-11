// The VELOX start sequence as a 2D scene (VELOX 4.2.2, "Raster"). Drawn with Canvas 2D in the headless browser of
// brand/tools/render-intro.mjs; encoded to brand/intro-long.webm / intro-short.webm (and one pair per colour theme). Nothing here
// runs in the product.
//
// Pure function of time: window.__renderAt(p, variant) draws the frame at progress p (0..1) of the long or the short clip and returns it
// as a PNG data URL. Flat and graphic, Swiss: only the wordmark's own shapes in the theme's colours, no light, no glow, no particles.
//
// long - the original concept A (the owner's choice over a later polish):
//   1  the poster: five columns open one after another (masks from the top or the bottom); each shows a giant, cropped detail of one
//      letter, so the frame reads VELOX before the word exists. The poster lives: a slow drift and push-in.
//   2  the grid contracts, V first, left to right: each column shrinks to its letter's box while its detail zooms out to the letter.
//   3  the cut: the V's tip is cut off and snaps one step up its arm. The last frame is exactly the flat static wordmark.
// short - its own film, no poster: each letter's window opens at its final place in a quick sweep from left to right, the letter slides
//   into it at its final size (alternately from below and from above), then the quick cut of the tip.
// Motion blur is a real shutter (180 degrees: up to 64 sub-frames averaged in linear light, dithered below half a level so flat colours
// stay exact). The beats are brand/sound.js BEATS, the numbers the player (intro.js) and the sound read.
//
// Coordinates: wordmark units (the path data of wordmark.svg). In the final frame 1 unit = K px; the viewBox box (-2 -2 228.52 60) is
// W / VIDEO.scale wide and centred in the 1280 x 720 frame (the page sizes the video at VIDEO.scale x the wordmark and centres it on it).
import { BEATS } from '../sound.js';
import { VIDEO } from '../intro.js';

const W = 1280, H = 720;
const K = W / (VIDEO.scale * 228.52);
const CX = 112.26, CY = 28;
const Q = new URLSearchParams(location.search);
const hexArg = (n, d) => '#' + (Q.get(n) || d).replace('#', '');
const GROUND = hexArg('ground', '09120F'), MARK = hexArg('mark', 'D6F23E'), TEXT = hexArg('text', 'EAF2ED'), PANEL = hexArg('panel', '0E1A16');
const SCALE = +(Q.get('scale') || 1);
const MAXN = +(Q.get('samples') || 64);
const DITHER = Q.get('dither') !== '0';

// ---- the wordmark (same data as brand/intro.js PIECES and brand/wordmark.svg)
const D_V = 'M0 8.96L22.4 56L39.82 22.51L23.02 22.51L23.14 22.28L16.8 8.96Z';
const D_TIP = 'M42.26 17.81L51.52 0L34.72 0L25.46 17.81Z';
const LETTERS = {
  e: { d: 'M60.52 0h11v56h-11zM60.52 0h28v11h-28zM60.52 22.5h24v11h-24zM60.52 45h28v11h-28z', box: [60.52, 0, 88.52, 56] },
  l: { d: 'M96.52 0h11v56h-11zM96.52 45h26v11h-26z', box: [96.52, 0, 122.52, 56] },
  o: { d: 'M144.52 0h16a12 12 0 0 1 12 12v32a12 12 0 0 1 -12 12h-16a12 12 0 0 1 -12 -12v-32a12 12 0 0 1 12 -12zM147.52 11h10a4 4 0 0 1 4 4v26a4 4 0 0 1 -4 4h-10a4 4 0 0 1 -4 -4v-26a4 4 0 0 1 4 -4z', box: [132.52, 0, 172.52, 56], evenodd: true },
  x: { d: 'M180.52 0h13.75L224.52 56h-13.75zM210.77 0h13.75L194.27 56h-13.75z', box: [180.52, 0, 224.52, 56] },
};
const P_V = new Path2D(D_V), P_TIP = new Path2D(D_TIP);
for (const l of Object.values(LETTERS)) { l.p = new Path2D(l.d); l.rule = l.evenodd ? 'evenodd' : 'nonzero'; }
// The tip lies exactly on the line of the V's right arm, pushed up along it: that is the cut. TIP_BACK puts it back onto the arm.
const ARM = (() => { const x = 39.82 - 22.4, y = 22.51 - 56, l = Math.hypot(x, y); return [x / l, y / l]; })();
const CUT_LEN = (22.51 - 17.81) / -ARM[1];
const TIP_BACK = [-ARM[0] * CUT_LEN, -ARM[1] * CUT_LEN];
// the uncut V as ONE outline (no seam where the two pieces would touch): the V with the tip back on its arm
const UNCUT = [[0, 8.96], [22.4, 56], [39.82, 22.51], [51.52 + TIP_BACK[0], TIP_BACK[1]], [34.72 + TIP_BACK[0], TIP_BACK[1]], [25.46 + TIP_BACK[0], 17.81 + TIP_BACK[1]], [23.02, 22.51], [23.14, 22.28], [16.8, 8.96]];
const P_UNCUT = new Path2D('M' + UNCUT.map((p) => p.join(' ')).join('L') + 'Z');

const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const lerp = (a, b, t) => a + (b - a) * t;
const seg = (t, a, b) => (b <= a ? (t >= b ? 1 : 0) : clamp((t - a) / (b - a)));
const eOut = (t, p) => 1 - Math.pow(1 - clamp(t), p);
function bezier(x1, y1, x2, y2) {
  const cx = 3 * x1, bx = 3 * (x2 - x1) - cx, ax = 1 - cx - bx, cy = 3 * y1, by = 3 * (y2 - y1) - cy, ay = 1 - cy - by;
  const sx = (t) => ((ax * t + bx) * t + cx) * t, sy = (t) => ((ay * t + by) * t + cy) * t, dx = (t) => (3 * ax * t + 2 * bx) * t + cx;
  return (x) => { x = clamp(x); let t = x; for (let i = 0; i < 10; i++) { const e = sx(t) - x, d = dx(t); if (Math.abs(e) < 1e-7 || Math.abs(d) < 1e-7) break; t -= e / d; } return sy(clamp(t)); };
}
const SNAP = bezier(0.2, 0.9, 0.1, 1);        // the brand's --ease-snap: fast in, long soft landing, never overshoots
const SOFT = bezier(0.3, 0, 0.1, 1);          // --ease-soft
const fx = (x) => W / 2 + (x - CX) * K, fy = (y) => H / 2 + (y - CY) * K;

// ---- the long film (the original concept A, VELOX 4.2.2): the poster - five full-height columns with thin gutters
const GUT = 10, COLW = (W - 4 * GUT) / 5;
const PAD = 2;                                 // a column ends 2 units around its letter (never clips it)
const COLS = [
  { id: 'v', box: [0, 0, 51.52, 56], f0: [34, 21], drift: 1 },
  { id: 'e', box: LETTERS.e.box, f0: [70, 27], drift: -1 },
  { id: 'l', box: LETTERS.l.box, f0: [104.5, 47], drift: 1 },
  { id: 'o', box: LETTERS.o.box, f0: [152.52, 28], drift: -1 },
  { id: 'x', box: LETTERS.x.box, f0: [202.52, 28], drift: 1 },
].map((c, i) => ({ ...c, i, col: [i * (COLW + GUT), 0, COLW, H], bc: [(c.box[0] + c.box[2]) / 2, (c.box[1] + c.box[3]) / 2],
  bx: [fx(c.box[0] - PAD), fy(c.box[1] - PAD), (c.box[2] - c.box[0] + 2 * PAD) * K, (c.box[3] - c.box[1] + 2 * PAD) * K] }));

function longState(T, B) {
  return COLS.map((c) => {
    const o = B.open, tin = o.t + c.i * o.gap;
    const ein = SNAP(seg(T, tin, tin + o.dur));
    const tc = B.contract.t + c.i * B.contract.gap, p = SNAP(seg(T, tc, tc + B.contract.dur));
    // the poster lives: a slow drift and a slow push-in, never still, until it contracts
    const life = seg(T, 0, B.life);
    const f = [c.f0[0], c.f0[1] + c.drift * (lerp(2.2, -1.2, life) + (1 - ein) * 6)];
    const s0 = B.poster * lerp(1.06, 0.94, life);
    // the column: enters as a mask (grows from the top or the bottom), contracts to the letter's box
    const colH = H * ein, colY = c.drift > 0 ? 0 : H - colH;
    const rect = [lerp(c.col[0], c.bx[0], p), lerp(colY, c.bx[1], p), lerp(c.col[2], c.bx[2], p), lerp(colH, c.bx[3], p)];
    const anchor = [lerp(c.col[0] + c.col[2] / 2, fx(c.bc[0]), p), lerp(H / 2, fy(c.bc[1]), p)];
    const focal = [lerp(f[0], c.bc[0], p), lerp(f[1], c.bc[1], p)];
    const s = Math.exp(lerp(Math.log(s0), Math.log(K), p));
    return { c, rect, anchor, focal, s, p, ein, panel: 1 - clamp(p * 1.6) };
  });
}
// ---- the short film (its own, VELOX 4.2.2): no poster. Each letter's window opens at its final place, one after another in a quick
// sweep from left to right, and the letter slides into it at its final size - alternately from below and from above, like the long
// film's columns; then the quick cut of the V's tip.
function shortState(T, B) {
  const r = B.rise;
  return COLS.map((c) => {
    const tin = r.t + c.i * r.gap, u = seg(T, tin, tin + r.dur), e = SNAP(u);
    const dir = c.i % 2 ? -1 : 1;                // V, L, X from below; E, O from above
    const open = SNAP(seg(T, tin, tin + r.dur * 0.45));
    const h = c.bx[3] * open, y = dir > 0 ? c.bx[1] + c.bx[3] - h : c.bx[1];
    return { c, rect: [c.bx[0], y, c.bx[2], h], anchor: [fx(c.bc[0]), fy(c.bc[1]) + dir * r.dist * K * (1 - e)], focal: c.bc, s: K,
      p: u >= 1 ? 1 : 0, ein: u > 0 ? 1 : 0, panel: 1 - SNAP(seg(T, tin + r.dur * 0.35, tin + r.dur)) };
  });
}
const state = (T, B) => (B.rise ? shortState(T, B) : longState(T, B));
const cutOf = (T, B) => (T < B.cut ? -1 : eOut(seg(T, B.cut, B.cut + B.cutDur), 4));

const canvas = document.getElementById('c');
canvas.width = Math.round(W * SCALE); canvas.height = Math.round(H * SCALE);
const ctx = canvas.getContext('2d', { willReadFrequently: true });
const base = (c) => c.setTransform(SCALE, 0, 0, SCALE, 0, 0);

function drawWordmark(c) {
  c.setTransform(K * SCALE, 0, 0, K * SCALE, (W / 2 - CX * K) * SCALE, (H / 2 - CY * K) * SCALE);
  c.fillStyle = MARK; c.fill(P_V); c.fill(P_TIP);
  c.fillStyle = TEXT; for (const l of Object.values(LETTERS)) c.fill(l.p, l.rule);
}
function drawAt(c, T, B) {
  c.setTransform(1, 0, 0, 1, 0, 0); c.fillStyle = GROUND; c.fillRect(0, 0, c.canvas.width, c.canvas.height);
  if (T >= B.hold) { drawWordmark(c); return; }
  const cut = cutOf(T, B);
  for (const k of state(T, B)) {
    if (k.ein <= 0) continue;
    const [x, y, w, h] = k.rect;
    c.save();
    base(c);
    if (k.p < 1) {
      c.beginPath(); c.rect(x, y, w, h); c.clip();
      // the column's ground: a hair lighter than the ink while it is a poster (a window), gone as it becomes a letter
      if (k.panel > 0) { c.globalAlpha = k.panel; c.fillStyle = PANEL; c.fillRect(x, y, w, h); c.globalAlpha = 1; }
    }
    c.transform(k.s, 0, 0, k.s, k.anchor[0] - k.s * k.focal[0], k.anchor[1] - k.s * k.focal[1]);
    if (k.c.id === 'v') {
      c.fillStyle = MARK;
      if (cut < 0) c.fill(P_UNCUT);
      else { c.fill(P_V); c.translate(TIP_BACK[0] * (1 - cut), TIP_BACK[1] * (1 - cut)); c.fill(P_TIP); }
    } else { c.fillStyle = TEXT; const l = LETTERS[k.c.id]; c.fill(l.p, l.rule); }
    c.restore();
  }
}

// ---- motion blur: how far does anything move while the shutter is open (half a frame at 60 fps)?
const SHUT = 1000 / 60 * 0.5;
function travel(T, B) {
  const a = state(T - SHUT / 2, B), b = state(T + SHUT / 2, B);
  let m = 0;
  for (let i = 0; i < a.length; i++) {
    const A = a[i], Bq = b[i];
    for (let j = 0; j < 4; j++) m = Math.max(m, Math.abs(A.rect[j] - Bq.rect[j]));
    for (const u of [A.c.box[0], A.c.box[2]]) for (const v of [0, 56]) {
      m = Math.max(m, Math.hypot((A.anchor[0] + A.s * (u - A.focal[0])) - (Bq.anchor[0] + Bq.s * (u - Bq.focal[0])), (A.anchor[1] + A.s * (v - A.focal[1])) - (Bq.anchor[1] + Bq.s * (v - Bq.focal[1]))));
    }
  }
  const ca = Math.max(0, cutOf(T - SHUT / 2, B)), cb = Math.max(0, cutOf(T + SHUT / 2, B)), sv = a[0].s;
  return Math.max(m, Math.abs(ca - cb) * CUT_LEN * sv) * SCALE;
}
const TO_LIN = new Float32Array(256); for (let i = 0; i < 256; i++) { const c = i / 255; TO_LIN[i] = c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4); }
const LUTN = 65536, TO_SRGB = new Float32Array(LUTN + 2);
for (let i = 0; i <= LUTN + 1; i++) { const l = Math.min(1, i / LUTN); TO_SRGB[i] = 255 * (l <= 0.0031308 ? 12.92 * l : 1.055 * Math.pow(l, 1 / 2.4) - 0.055); }
let ACC = null;
function accumulate(n, draw) {
  const w = canvas.width, h = canvas.height;
  if (n <= 1) { draw(0.5); return; }
  if (!ACC || ACC.length !== w * h * 3) ACC = new Float32Array(w * h * 3);
  ACC.fill(0);
  for (let i = 0; i < n; i++) {
    draw((i + 0.5) / n);
    const d = ctx.getImageData(0, 0, w, h).data;
    for (let p = 0, q = 0; p < d.length; p += 4, q += 3) { ACC[q] += TO_LIN[d[p]]; ACC[q + 1] += TO_LIN[d[p + 1]]; ACC[q + 2] += TO_LIN[d[p + 2]]; }
  }
  const img = ctx.createImageData(w, h), o = img.data, inv = LUTN / n;
  let s = 0x1234567;                              // the same dither pattern in every frame: it costs the encoder nothing
  for (let p = 0, q = 0; p < o.length; p += 4, q += 3) {
    for (let c = 0; c < 3; c++) {
      const x = ACC[q + c] * inv, i = Math.min(LUTN, Math.floor(x)), f = x - i;
      s = (Math.imul(s, 1664525) + 1013904223) | 0;
      o[p + c] = Math.round(TO_SRGB[i] + (TO_SRGB[i + 1] - TO_SRGB[i]) * f + (DITHER ? (((s >>> 8) & 0xffff) / 65535 - 0.5) * 0.8 : 0));
    }
    o[p + 3] = 255;
  }
  ctx.putImageData(img, 0, 0);
}

function draw(p, variant) {
  const B = BEATS[variant] || BEATS.long, T = clamp(p) * B.dur;
  ctx.globalAlpha = 1; ctx.filter = 'none'; ctx.globalCompositeOperation = 'source-over';
  const n = T >= B.hold ? 1 : Math.min(MAXN, Math.max(1, Math.ceil(travel(T, B) / 1.5)));
  accumulate(n, (u) => drawAt(ctx, T + (u - 0.5) * SHUT, B));
}
window.__renderAt = (p, variant = 'long') => { draw(p, variant); return canvas.toDataURL('image/png'); };
window.__renderAtMs = (ms, variant = 'long') => { const B = BEATS[variant] || BEATS.long; draw(ms / B.dur, variant); return canvas.toDataURL('image/png'); };
window.__meta = { W, H, K, GROUND, MARK, TEXT, PANEL, beats: BEATS };
window.__ready = true;
