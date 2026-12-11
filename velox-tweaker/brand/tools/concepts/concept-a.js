// Concept A "Raster" - Swiss kinetic typography. Five columns fill the frame like a poster: each shows a huge, cropped detail of
// one letter (the V's arm, the E's arm, the L's corner, the O's curve, the X's crossing). On the beat the grid contracts: every
// column shrinks to its letter's box while its detail zooms out to the letter, left to right - the poster condenses into the
// word. Last event: the tip of the V snaps one step forward along its arm (the "Schnitt").
import * as C from './common.js';
const { W, H, K, INK, INK2, CITRUS, BONE, clamp, lerp, seg, SNAP, eOut } = C;

const DUR = 2600;
const T_CONTRACT = 1180, CON_DUR = 640, CON_STAG = 46, T_CUT = 1960, CUT_DUR = 95;
const M = 0, GUT = 10;                                  // full bleed, thin gutters
const COLW = (W - 2 * M - 4 * GUT) / 5;
const S0 = 12.5;                                        // px per unit in the poster
const P = C.paths();
// the five columns: which letter, its box, the poster's focal point (units), drift direction, entry direction
const COLS = [
  { id: 'v', box: C.BOX.v, f0: [34, 21], drift: 1 },
  { id: 'e', box: C.BOX.e, f0: [70, 27], drift: -1 },
  { id: 'l', box: C.BOX.l, f0: [104.5, 47], drift: 1 },
  { id: 'o', box: C.BOX.o, f0: [152.5, 28], drift: -1 },
  { id: 'x', box: C.BOX.x, f0: [202.5, 28], drift: 1 },
].map((c, i) => ({ ...c, i, col: [M + i * (COLW + GUT), 0, COLW, H], bc: [(c.box[0] + c.box[2]) / 2, (c.box[1] + c.box[3]) / 2] }));
const PAD = 2;

function state(t) {
  return COLS.map((c) => {
    const tin = 90 + c.i * 78;
    const ein = SNAP(seg(t, tin, tin + 460));
    const tc = T_CONTRACT + c.i * CON_STAG, p = SNAP(seg(t, tc, tc + CON_DUR));
    // poster phase: slow drift and a slow push-in (alive, never still)
    const life = seg(t, 0, T_CONTRACT + 400);
    const f = [c.f0[0], c.f0[1] + c.drift * (lerp(2.2, -1.2, life) + (1 - ein) * 6)];
    const s0 = S0 * lerp(1.06, 0.94, life);
    // the column rect: enters as a mask (grows from top or bottom), contracts to the letter's box
    const bx = [C.fx(c.box[0] - PAD), C.fy(c.box[1] - PAD), (c.box[2] - c.box[0] + 2 * PAD) * K, (c.box[3] - c.box[1] + 2 * PAD) * K];
    const colH = H * ein, colY = c.drift > 0 ? 0 : H - colH;
    const rect = [lerp(c.col[0], bx[0], p), lerp(colY, bx[1], p), lerp(c.col[2], bx[2], p), lerp(colH, bx[3], p)];
    const anchor = [lerp(c.col[0] + c.col[2] / 2, C.fx(c.bc[0]), p), lerp(H / 2, C.fy(c.bc[1]), p)];
    const focal = [lerp(f[0], c.bc[0], p), lerp(f[1], c.bc[1], p)];
    const s = Math.exp(lerp(Math.log(s0), Math.log(K), p));
    return { c, rect, anchor, focal, s, p, ein };
  });
}
const tipOff = (t) => { const u = eOut(seg(t, T_CUT, T_CUT + CUT_DUR), 4); return [C.TIP_BACK[0] * (1 - u), C.TIP_BACK[1] * (1 - u)]; };

function drawAt(ctx, t) {
  ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.fillStyle = INK; ctx.fillRect(0, 0, W, H);
  const st = state(t), to = tipOff(t), landed = t >= T_CUT + CUT_DUR;
  if (landed) { C.drawWordmark(ctx); return; }
  for (const k of st) {
    if (k.ein <= 0) continue;
    const [x, y, w, h] = k.rect;
    ctx.save();
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    const clip = k.p < 0.999;
    if (clip) {
      ctx.beginPath(); ctx.rect(x, y, w, h); ctx.clip();
      // the column ground: a hair lighter than ink while it is a poster, gone as it becomes a letter
      ctx.fillStyle = C.mix(INK2, INK, clamp(k.p * 1.6)); ctx.fillRect(x, y, w, h);
    }
    ctx.setTransform(k.s, 0, 0, k.s, k.anchor[0] - k.s * k.focal[0], k.anchor[1] - k.s * k.focal[1]);
    if (k.c.id === 'v') {
      ctx.fillStyle = CITRUS;
      if (t < T_CUT) ctx.fill(P.uncut);
      else { ctx.fill(P.v); ctx.translate(to[0], to[1]); ctx.fill(P.tip); }
    } else {
      ctx.fillStyle = BONE; ctx.fill(P[k.c.id], k.c.id === 'o' ? 'evenodd' : 'nonzero');
    }
    ctx.restore();
  }
}

// motion blur: how far does anything move in half a frame (180 degree shutter)?
const SHUT = 1000 / 60 * 0.5;
function travel(t) {
  const a = state(t - SHUT / 2), b = state(t + SHUT / 2);
  let m = 0;
  for (let i = 0; i < a.length; i++) {
    const A = a[i], B = b[i];
    for (let j = 0; j < 4; j++) m = Math.max(m, Math.abs(A.rect[j] - B.rect[j]));
    for (const u of [A.c.box[0], A.c.box[2]]) for (const v of [0, 56]) {
      const pa = A.anchor[0] + A.s * (u - A.focal[0]), pb = B.anchor[0] + B.s * (u - B.focal[0]);
      const qa = A.anchor[1] + A.s * (v - A.focal[1]), qb = B.anchor[1] + B.s * (v - B.focal[1]);
      m = Math.max(m, Math.hypot(pa - pb, qa - qb));
    }
  }
  const ta = tipOff(t - SHUT / 2), tb = tipOff(t + SHUT / 2);
  return Math.max(m, Math.hypot(ta[0] - tb[0], ta[1] - tb[1]) * K);
}

const canvas = document.getElementById('c');
const ctx = canvas.getContext('2d', { willReadFrequently: true });
function renderAt(t) {
  const n = Math.min(64, Math.max(1, Math.ceil(travel(t) / 1.5)));
  C.accumulate(ctx, n, (c, u) => drawAt(c, t + (u - 0.5) * SHUT));
  return canvas.toDataURL('image/png');
}

function sound() {
  return C.renderSound(DUR + 900, (S) => {
    // five dry "tok"s as the columns open, left to right, rising (pentatonic), panned with the columns
    const notes = [392, 440, 523.25, 587.33, 659.25];
    COLS.forEach((c, i) => {
      const t = 90 + i * 78, pan = -0.7 + i * 0.35;
      S.noise({ t, dur: 26, f0: 3800, f1: 1800, q: 1.4, env: [[1, 0.16], [26, 0]], pan, rev: 0.12 });
      S.tone({ t, f: notes[i], dur: 150, gain: 0.11, type: 'triangle', attack: 1.5, pan, rev: 0.35 });
      S.tone({ t, f: notes[i] / 2, dur: 90, gain: 0.08, attack: 1.5, pan, rev: 0.1 });
    });
    // the contraction: one fast inhale of air, from wide to the middle
    S.noise({ t: T_CONTRACT - 40, dur: 760, f0: 700, f1: 4200, q: 0.9, env: [[50, 0.11], [180, 0.06], [520, 0.012], [760, 0]], rev: 0.3 });
    S.noise({ t: T_CONTRACT - 20, dur: 420, f0: 160, f1: 90, q: 0.7, type: 'lowpass', env: [[30, 0.22], [420, 0]], rev: 0.05 });
    // the cut: one precise click and a small, low press
    S.click({ t: T_CUT, gain: 0.26, f: 2600, ping: 0.45 });
    S.thump({ t: T_CUT, f: 140, to: 58, dur: 150, gain: 0.32 });
    // the close: the brand's two notes, quiet
    S.tone({ t: T_CUT + 70, f: 880, dur: 700, gain: 0.06, attack: 10, rev: 0.6 });
    S.tone({ t: T_CUT + 130, f: 1318.51, dur: 820, gain: 0.045, attack: 12, rev: 0.6 });
  });
}

window.__scene = {
  ready: true, dur: DUR, title: 'Konzept A · Raster (Schweizer Typo-Choreografie)', renderAt, sound,
  keys: [[60, 'Tinte, Stille'], [230, 'erste Spalten öffnen sich'], [430, 'Raster im Aufbau'], [800, 'Plakat steht: fünf Details'],
    [1150, 'Plakat lebt (langsamer Zug)'], [1215, 'Raster zieht sich zusammen'], [1290, 'Details werden Buchstaben'], [1480, 'Landung, links nach rechts'],
    [1940, 'V noch ungeschnitten'], [2590, 'Ende: statisches Wortzeichen']],
};
