// The VELOX start sequence as a 2D scene (VELOX 4.2, second take: "Linie und Licht"). Drawn with Canvas 2D in the headless browser
// of brand/tools/render-intro.mjs; encoded to brand/intro-long.webm / intro-short.webm. Nothing here runs in the product.
//
// Pure function of time: window.__renderAt(p, variant) draws the frame at progress p (0..1) of the long or the short clip and
// returns it as a PNG data URL (the short clip is the same picture on a shorter clock: p maps onto the long beats). The picture is
// flat and graphic: the ground (the default theme's ink #09120F, baked in - the clip is opaque), the wordmark's own shapes
// (brand/intro.js PIECES = brand/wordmark.svg), one thin hard line, one soft glow. No particles, no 3D, no camera.
//
// Two styles, picked with ?style=a|b (the shipped one is the first):
//   a  "Kontur"  a hairline of light draws the contour of the V from its foot, both sides at once; the form fills with light from the
//                inside; the tip comes in with one exact cut along the brand's own slant; E L O X are wiped clear, one after the other,
//                along the same slant; one light band passes over the whole word and goes.
//   b  "Lichtkante"  a vertical light edge, slanted like the cut, grows in the dark, waits, then sweeps once over the wordmark and
//                clears it; behind the edge a narrow wash of light that settles into the flat colours.
//
// Coordinates: wordmark units (the path data of wordmark.svg); in the final frame 1 unit = K px, the viewBox box (-2 -2 228.52 60) is
// 400 px wide and centred in the 1280 x 720 frame (the video element is 3.2 x the wordmark's width). The last frame is exactly the
// flat static wordmark: Zitrus #D6F23E and Knochen #EAF2ED on the ink.
import { BEATS } from '../sound.js';

const W = 1280, H = 720;
const K = 400 / 228.52;
const CX = 112.26, CY = 28;
const GROUND = '#09120F', CITRUS = '#D6F23E', BONE = '#EAF2ED';
const STYLE = new URLSearchParams(location.search).get('style') === 'b' ? 'b' : 'a';
const SCALE = +(new URLSearchParams(location.search).get('scale') || 1);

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
LETTERS.forEach((l) => { l.p = new Path2D(l.d); });

// the brand's slant: the direction of the tip's cut edge, and its normal (the way every wipe and band travels)
const DIR = (() => { const x = 34.72 - 25.46, y = 0 - 17.81, l = Math.hypot(x, y); return [x / l, y / l]; })();
const NRM = [-DIR[1], DIR[0]];
const proj = (x, y) => x * NRM[0] + y * NRM[1];

const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const lerp = (a, b, t) => a + (b - a) * t;
const seg = (t, a, b) => clamp((t - a) / (b - a));
const eInOut = (t) => 0.5 - 0.5 * Math.cos(Math.PI * clamp(t));
const eOut3 = (t) => 1 - Math.pow(1 - clamp(t), 3);
const eOut2 = (t) => 1 - Math.pow(1 - clamp(t), 2);
const eIn2 = (t) => clamp(t) * clamp(t);
const hex = (c) => [parseInt(c.slice(1, 3), 16), parseInt(c.slice(3, 5), 16), parseInt(c.slice(5, 7), 16)];
const mix = (a, b, t) => { const A = hex(a), B = hex(b); return `rgb(${A.map((v, i) => Math.round(lerp(v, B[i], t))).join(',')})`; };
const rgba = (c, a) => { const A = hex(c); return `rgba(${A[0]},${A[1]},${A[2]},${a})`; };

const canvas = document.getElementById('c');
canvas.width = Math.round(W * SCALE); canvas.height = Math.round(H * SCALE);
const ctx = canvas.getContext('2d');
const lay = document.createElement('canvas'); lay.width = canvas.width; lay.height = canvas.height;
const lc = lay.getContext('2d');
const toWorld = (c) => c.setTransform(K * SCALE, 0, 0, K * SCALE, (W / 2 - CX * K) * SCALE, (H / 2 - CY * K) * SCALE);
const px = (n) => n / K;                       // frame pixels -> wordmark units

// ---- the V's contour as two paths from its foot (vertex 1), one up each side; they end where the notch is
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
function strokeUpTo(c, w, s0, s1) {
  if (s1 <= s0) return;
  c.beginPath(); let p = pointAt(w, s0); c.moveTo(p[0], p[1]);
  for (let i = 1; i < w.pts.length; i++) if (w.L[i] > s0 && w.L[i - 1] < s1) { if (w.L[i] < s1) c.lineTo(w.pts[i][0], w.pts[i][1]); }
  p = pointAt(w, s1); c.lineTo(p[0], p[1]); c.stroke();
}

// ---- the pieces
const V_CENTRE = [20, 34];
function glowLayer(c, alpha, blurPx, extra) {
  if (alpha <= 0.002) return;
  c.save(); c.filter = `blur(${blurPx * SCALE}px)`; c.globalAlpha = alpha;
  c.fillStyle = CITRUS; c.fill(P_V); c.fill(P_TIP);
  if (extra) { c.globalAlpha = alpha * extra; c.fillStyle = BONE; LETTERS.forEach((l) => c.fill(l.p, l.evenodd ? 'evenodd' : 'nonzero')); }
  c.restore();
}

/** a hairline of light along a line segment in the slant's direction, `len` units long, centred on (x, y) */
function edgeLine(c, x, y, len, width, alpha, colour) {
  if (alpha <= 0.002) return;
  c.save(); c.lineCap = 'butt'; c.lineWidth = px(width); c.strokeStyle = rgba(colour, alpha);
  c.beginPath(); c.moveTo(x - DIR[0] * len / 2, y - DIR[1] * len / 2); c.lineTo(x + DIR[0] * len / 2, y + DIR[1] * len / 2); c.stroke(); c.restore();
}
/** point on the line at slant-position s (n . p = s) through height `y` */
const onSlant = (s, y) => [(s - NRM[1] * y) / NRM[0], y];

// the soft-edged wipe of a path along the slant: visible where n.p <= e - soft .. e (alpha 1 -> 0 over `soft`)
function wipePath(c, path, rule, colour, e, soft, centre) {
  lc.setTransform(1, 0, 0, 1, 0, 0); lc.clearRect(0, 0, lay.width, lay.height); lc.globalCompositeOperation = 'source-over'; lc.filter = 'none';
  toWorld(lc); lc.fillStyle = colour; lc.fill(path, rule || 'nonzero');
  lc.globalCompositeOperation = 'destination-in';
  const sc = proj(centre[0], centre[1]);
  const g = lc.createLinearGradient(centre[0] + NRM[0] * (e - soft - sc), centre[1] + NRM[1] * (e - soft - sc), centre[0] + NRM[0] * (e - sc), centre[1] + NRM[1] * (e - sc));
  g.addColorStop(0, 'rgba(0,0,0,1)'); g.addColorStop(1, 'rgba(0,0,0,0)');
  lc.fillStyle = g; lc.fillRect(-100, -100, 400, 300);
  c.save(); c.setTransform(1, 0, 0, 1, 0, 0); c.drawImage(lay, 0, 0); c.restore();
}
const range = (pts) => { let a = Infinity, b = -Infinity; pts.forEach(([x, y]) => { const s = proj(x, y); a = Math.min(a, s); b = Math.max(b, s); }); return [a, b]; };
const boxPts = (x0, x1, y0 = 0, y1 = 56) => [[x0, y0], [x1, y0], [x1, y1], [x0, y1]];
const R_TIP = range([[42.26, 17.81], [51.52, 0], [34.72, 0], [25.46, 17.81]]);
const R_V = range(V_PTS);
const R_ALL = range(boxPts(0, 224.52));

// ---- style a: the contour
function sceneA(c, T, B) {
  const [trA, trB] = B.rise, fillA = trA + 560, fillB = trB + 280, click = B.click;
  const tr = eInOut(seg(T, trA, trB));
  const fillU = eInOut(seg(T, fillA, fillB));
  const tipU = eOut3(seg(T, click - 14, click + 96));
  const glowIn = eInOut(seg(T, fillA + 80, click)) * 0.5;
  const glowOut = 1 - eOut2(seg(T, click, B.settle[1] - 60));
  const g = (T < click ? glowIn : 0.5 + 0.12 * (1 - seg(T, click, click + 60))) * (T < click ? 1 : glowOut);
  glowLayer(c, g * 0.8, 20, 0);
  if (g > 0.002) {   // the halo: a smooth radial falloff (a wide blur would band and show its own edge)
    const hr = c.createRadialGradient(26, 30, 0, 26, 30, 78); for (let i = 0; i <= 8; i++) { const t = i / 8; hr.addColorStop(t, rgba(CITRUS, g * 0.2 * Math.pow(1 - t, 2.4))); }
    c.fillStyle = hr; c.fillRect(-80, -60, 210, 180);
  }

  // the V: outline, then the fill from inside
  if (T >= trA - 1) {
    const outline = 1 - seg(T, fillA + 200, fillB);
    c.save(); c.lineJoin = 'miter'; c.miterLimit = 6; c.lineWidth = px(1.7);
    const sl = SIDE_L.len * tr, sr = SIDE_R.len * tr;
    c.strokeStyle = rgba(CITRUS, 0.92 * (tr >= 1 ? outline : 1));
    strokeUpTo(c, SIDE_L, 0, sl); strokeUpTo(c, SIDE_R, 0, sr);
    // the head: a short brighter stretch and a small point of light
    if (tr > 0 && tr < 1) {
      c.strokeStyle = rgba('#F7FFC2', 0.95); c.lineWidth = px(2.2);
      strokeUpTo(c, SIDE_L, Math.max(0, sl - 7), sl); strokeUpTo(c, SIDE_R, Math.max(0, sr - 7), sr);
      [pointAt(SIDE_L, sl), pointAt(SIDE_R, sr)].forEach((p) => {
        const r = px(11), gr = c.createRadialGradient(p[0], p[1], 0, p[0], p[1], r);
        gr.addColorStop(0, 'rgba(247,255,194,0.8)'); gr.addColorStop(0.4, 'rgba(214,242,62,0.22)'); gr.addColorStop(1, 'rgba(214,242,62,0)');
        c.fillStyle = gr; c.beginPath(); c.arc(p[0], p[1], r, 0, 7); c.fill();
      });
    }
    c.restore();
  }
  if (fillU > 0) {
    c.save(); c.clip(P_V);
    const R = lerp(2, 96, fillU), soft = lerp(2, 46, Math.min(1, fillU * 1.4));
    const core = mix('#F7FFC2', CITRUS, eInOut(seg(fillU, 0.25, 0.95)));
    const gr = c.createRadialGradient(V_CENTRE[0], V_CENTRE[1], 0, V_CENTRE[0], V_CENTRE[1], R);
    const k = clamp((R - soft) / R, 0, 0.999);
    gr.addColorStop(0, core); gr.addColorStop(k, mix(CITRUS, '#F7FFC2', 0.12 * (1 - fillU))); gr.addColorStop(1, rgba(CITRUS, 0));
    c.fillStyle = gr; c.fillRect(-10, -10, 80, 80);
    c.restore();
  }
  // the tip: one exact cut along the slant
  if (tipU > 0) {
    const e = lerp(R_TIP[0] - 1, R_TIP[1] + 1, tipU);
    c.save(); c.beginPath();
    // half-plane n.p <= e as a polygon
    const P0 = onSlant(e, -30), P1 = onSlant(e, 80);
    c.moveTo(P0[0], P0[1]); c.lineTo(P1[0], P1[1]); c.lineTo(-200, 80); c.lineTo(-200, -30); c.closePath(); c.clip();
    c.fillStyle = tipU < 1 ? mix(CITRUS, '#F7FFC2', 0.5 * (1 - tipU)) : CITRUS; c.fill(P_TIP); c.restore();
    const mid = onSlant(e, 9);
    edgeLine(c, mid[0], mid[1], 34, 1.6, 1 - eOut2(seg(T, click + 10, click + 190)), '#FFFFFF');
  }
  // E L O X: wiped clear along the slant, one after the other, with a hard hairline at the front
  LETTERS.forEach((l, i) => {
    const t0 = B.letters[i], u = eOut3(seg(T, t0, t0 + B.letterDur));
    if (u <= 0) return;
    const r = range(boxPts(l.x0, l.x1)), soft = 11, e = r[0] + u * (r[1] - r[0] + soft + 2);
    wipePath(c, l.p, l.evenodd ? 'evenodd' : 'nonzero', BONE, e, soft, [(l.x0 + l.x1) / 2, 28]);
    if (u < 1) { const m = onSlant(e - soft * 0.2, 28); edgeLine(c, m[0], m[1], 62, 1.2, 0.85 * (1 - eIn2(u)), '#FFFFFF'); }
  });
  // one band of light over the whole word, then gone
  const bandU = seg(T, B.sweep[0] + 60, B.sweep[1]);
  if (bandU > 0 && bandU < 1) {
    const e = lerp(R_ALL[0] - 40, R_ALL[1] + 40, eInOut(bandU)), half = 34, a = Math.sin(Math.PI * bandU) * 0.5;
    const paint = (path, rule) => {
      c.save(); c.clip(path, rule || 'nonzero');
      const o = onSlant(e, 28);
      const g2 = c.createLinearGradient(o[0] - NRM[0] * half, o[1] - NRM[1] * half, o[0] + NRM[0] * half, o[1] + NRM[1] * half);
      g2.addColorStop(0, 'rgba(214,242,62,0)'); g2.addColorStop(0.5, rgba('#F4FFB8', a)); g2.addColorStop(1, 'rgba(234,242,237,0)');
      c.fillStyle = g2; c.fillRect(-10, -10, 260, 80); c.restore();
    };
    paint(P_V); paint(P_TIP); LETTERS.forEach((l) => paint(l.p, l.evenodd ? 'evenodd' : 'nonzero'));
  }
  // the settled picture: flat colours, nothing else (the fill above is exactly the flat Zitrus by now)
  if (T >= B.hold) { c.fillStyle = CITRUS; c.fill(P_V); c.fill(P_TIP); c.fillStyle = BONE; LETTERS.forEach((l) => c.fill(l.p, l.evenodd ? 'evenodd' : 'nonzero')); }
}

// ---- style b: the light edge
function sceneB(c, T, B) {
  const [gA, gB] = B.rise, sweepA = B.click - 190, sweepB = B.sweep[1] - 120;
  const grow = eOut3(seg(T, gA - 80, gB));
  const U = seg(T, sweepA, sweepB), sweepU = lerp(U, eInOut(U), 0.45);
  const s0 = R_ALL[0] - 22, s1 = R_ALL[1] + 22;
  const e = T < sweepA ? s0 : lerp(s0, s1, sweepU);
  const edgeA = T < sweepB ? 1 : 1 - eOut2(seg(T, sweepB, sweepB + 200));
  const wash = 52;
  // one glow, riding the edge
  if (T >= gA - 80 && T < sweepB + 360) {
    const m = onSlant(e, 28), fade = (T < sweepA ? 0.5 * grow : 0.6) * (T > sweepB ? 1 - eOut2(seg(T, sweepB, sweepB + 360)) : 1);
    c.save(); c.filter = `blur(${30 * SCALE}px)`; c.globalAlpha = fade * 0.55; c.strokeStyle = CITRUS; c.lineWidth = px(14);
    c.beginPath(); c.moveTo(m[0] - DIR[0] * 40 * grow, m[1] - DIR[1] * 40 * grow); c.lineTo(m[0] + DIR[0] * 40 * grow, m[1] + DIR[1] * 40 * grow); c.stroke(); c.restore();
  }
  // the revealed shapes, flat colours, hard edge at the light edge
  const reveal = (path, rule, colour) => {
    c.save(); c.beginPath(); const P0 = onSlant(e, -40), P1 = onSlant(e, 100);
    c.moveTo(P0[0], P0[1]); c.lineTo(P1[0], P1[1]); c.lineTo(-300, 100); c.lineTo(-300, -40); c.closePath(); c.clip();
    c.fillStyle = colour; c.fill(path, rule || 'nonzero');
    // the wash just behind the edge: light that settles into the flat colour
    const o = onSlant(e, 28), g2 = c.createLinearGradient(o[0], o[1], o[0] - NRM[0] * wash, o[1] - NRM[1] * wash);
    g2.addColorStop(0, 'rgba(250,255,225,0.85)'); g2.addColorStop(0.35, 'rgba(236,250,150,0.34)'); g2.addColorStop(1, 'rgba(214,242,62,0)');
    c.clip(path, rule || 'nonzero'); c.fillStyle = g2; c.fillRect(-10, -10, 260, 80); c.restore();
  };
  if (T >= sweepA) { reveal(P_V, 'nonzero', CITRUS); reveal(P_TIP, 'nonzero', CITRUS); LETTERS.forEach((l) => reveal(l.p, l.evenodd ? 'evenodd' : 'nonzero', BONE)); }
  // the edge: a hairline, taller while it grows, one bright centre
  if (T >= gA - 80 && edgeA > 0) {
    const m = onSlant(e, 28), h = lerp(4, 96, grow);
    const lg = c.createLinearGradient(m[0] - DIR[0] * h / 2, m[1] - DIR[1] * h / 2, m[0] + DIR[0] * h / 2, m[1] + DIR[1] * h / 2);
    lg.addColorStop(0, 'rgba(214,242,62,0)'); lg.addColorStop(0.5, rgba('#FFFFFF', 0.95 * edgeA)); lg.addColorStop(1, 'rgba(214,242,62,0)');
    c.save(); c.lineWidth = px(1.7); c.strokeStyle = lg; c.beginPath(); c.moveTo(m[0] - DIR[0] * h / 2, m[1] - DIR[1] * h / 2); c.lineTo(m[0] + DIR[0] * h / 2, m[1] + DIR[1] * h / 2); c.stroke(); c.restore();
  }
  if (T >= B.hold) { c.fillStyle = CITRUS; c.fill(P_V); c.fill(P_TIP); c.fillStyle = BONE; LETTERS.forEach((l) => c.fill(l.p, l.evenodd ? 'evenodd' : 'nonzero')); }
}

function draw(p) {
  const B = BEATS.long, T = clamp(p) * B.dur;
  ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.globalCompositeOperation = 'source-over'; ctx.filter = 'none'; ctx.globalAlpha = 1;
  ctx.fillStyle = GROUND; ctx.fillRect(0, 0, canvas.width, canvas.height);
  toWorld(ctx);
  (STYLE === 'b' ? sceneB : sceneA)(ctx, T, B);
}
window.__renderAt = (p) => { draw(p); return canvas.toDataURL('image/png'); };
window.__meta = { W, H, K, STYLE };
window.__ready = true;
