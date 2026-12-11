// Concept B "Tempo" - a speed ramp. The uncut V shoots in from the right, a smear of citrus (real motion blur: a 180 degree shutter,
// up to 96 sub-frames averaged in linear light). Time drops into slow motion: the V hangs big in the frame, almost still, and in that
// stretched moment its tip separates - slowly, precisely - along its arm: the "Schnitt" as the one thing you see in slow motion.
// Then time snaps back: the V whips into its place in the word, E L O X shoot in behind it from the right and brake hard. Stop.
import * as C from './common.js';
const { W, H, K, INK, CITRUS, BONE, clamp, lerp, seg, eOut, bezier } = C;

const DUR = 2500;
const T_IN = 170, T_SLOW = 470, T_CUT0 = 760, T_CUT1 = 1230, T_SNAP = 1290, SNAP_DUR = 150, LET_DUR = 230, LET_STAG = 28;
const P = C.paths();
const VC = [24.6, 28];                         // the V's centre (units)
const BIG = 2.45;                              // the V's size in slow motion (x the final size)
const SLOW_X = 700, SLOW_DRIFT = -0.055;       // px, px per ms (slow motion keeps moving, just barely)
const FINAL_X = C.fx(VC[0]), FINAL_Y = C.fy(VC[1]);
const WHIP = bezier(0.55, 0, 0.18, 1);         // gathers speed, brakes hard
const BRAKE = bezier(0.25, 0.7, 0.12, 1);      // the letters: already fast when they appear, hard stop

function vState(t) {
  let x, s, y = H / 2;
  if (t < T_SNAP) {
    const q = seg(t, T_IN, T_SLOW);
    x = SLOW_X + SLOW_DRIFT * (t - T_SLOW) + 1700 * Math.pow(1 - q, 4.2);          // speed ramp: ~25 000 px/s into slow motion
    s = BIG * lerp(1.04, 1, seg(t, T_IN, T_SNAP));
  } else {
    const p = WHIP(seg(t, T_SNAP, T_SNAP + SNAP_DUR));
    const x0 = SLOW_X + SLOW_DRIFT * (T_SNAP - T_SLOW);
    x = lerp(x0, FINAL_X, p); y = lerp(H / 2, FINAL_Y, p); s = Math.exp(lerp(Math.log(BIG), 0, p));
  }
  const cut = C.SOFT(seg(t, T_CUT0, T_CUT1));
  return { x, y, s, cut };
}
const letterOff = (t, i) => (1 - BRAKE(seg(t, T_SNAP + 40 + i * LET_STAG, T_SNAP + 40 + i * LET_STAG + LET_DUR))) * 1150;

function drawAt(ctx, t) {
  ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.fillStyle = INK; ctx.fillRect(0, 0, W, H);
  if (t >= T_SNAP + 40 + 3 * LET_STAG + LET_DUR + 20) { C.drawWordmark(ctx); return; }
  const v = vState(t);
  if (t >= T_IN - 40) {
    const k = K * v.s;
    ctx.setTransform(k, 0, 0, k, v.x - k * VC[0], v.y - k * VC[1]);
    ctx.fillStyle = CITRUS;
    if (v.cut <= 0) ctx.fill(P.uncut);
    else { ctx.fill(P.v); ctx.translate(C.TIP_BACK[0] * (1 - v.cut), C.TIP_BACK[1] * (1 - v.cut)); ctx.fill(P.tip); }
  }
  C.LETTERS.forEach((l, i) => {
    const o = letterOff(t, i); if (o >= 1149) return;
    C.finalXform(ctx); ctx.translate(o / K, 0);
    ctx.fillStyle = BONE; ctx.fill(P[l.id], l.evenodd ? 'evenodd' : 'nonzero');
  });
  ctx.setTransform(1, 0, 0, 1, 0, 0);
}

const SHUT = 1000 / 60 * 0.5;
function travel(t) {
  const a = vState(t - SHUT / 2), b = vState(t + SHUT / 2);
  let m = Math.hypot(a.x - b.x, a.y - b.y) + Math.abs(a.s - b.s) * K * 30;
  for (let i = 0; i < 4; i++) m = Math.max(m, Math.abs(letterOff(t - SHUT / 2, i) - letterOff(t + SHUT / 2, i)));
  return m;
}
const canvas = document.getElementById('c');
const ctx = canvas.getContext('2d', { willReadFrequently: true });
function renderAt(t) {
  const n = Math.min(96, Math.max(1, Math.ceil(travel(t) / 2)));
  C.accumulate(ctx, n, (c, u) => drawAt(c, t + (u - 0.5) * SHUT));
  return canvas.toDataURL('image/png');
}

function sound() {
  return C.renderSound(DUR + 900, (S) => {
    // anticipation: a low swell
    S.tone({ t: 0, f: 46, glideTo: 62, glideMs: 200, dur: 420, gain: 0.16, attack: 150, rev: 0 });
    S.noise({ t: 0, dur: 260, f0: 120, f1: 380, q: 0.7, type: 'lowpass', env: [[170, 0.12], [260, 0]], rev: 0.1 });
    // the pass: a fast whoosh right -> left
    S.noise({ t: T_IN - 60, dur: 360, f0: 900, f1: 2600, q: 0.8, env: [[60, 0.0], [150, 0.24], [300, 0.05], [360, 0]], pan: 0.8, panTo: -0.1, rev: 0.25 });
    // time drops: the tail falls in pitch, a low hum and a high air tone hang while it is slow
    S.noise({ t: T_SLOW - 60, dur: 900, f0: 1800, f1: 160, q: 0.9, env: [[40, 0.09], [500, 0.04], [900, 0]], pan: -0.1, rev: 0.6 });
    S.tone({ t: T_SLOW - 20, f: 55, glideTo: 49, dur: 900, gain: 0.12, attack: 60, rev: 0.2 });
    S.tone({ t: T_SLOW + 60, f: 2217, dur: 760, gain: 0.012, attack: 260, hold: 300, rev: 0.7 });
    // the slow cut: a rising, glassy tone as the tip slides away
    S.tone({ t: T_CUT0, f: 1046.5, glideTo: 1174.7, glideMs: 470, dur: 620, gain: 0.03, attack: 300, hold: 120, rev: 0.7 });
    // time snaps back: a sucked-in breath, then the stop
    S.noise({ t: T_SNAP - 120, dur: 280, f0: 400, f1: 5200, q: 0.8, env: [[230, 0.2], [270, 0.02], [280, 0]], rev: 0.15 });
    S.click({ t: T_SNAP + SNAP_DUR - 20, gain: 0.25, f: 2400, ping: 0.4 });
    S.thump({ t: T_SNAP + SNAP_DUR - 20, f: 150, to: 50, dur: 180, gain: 0.36 });
    // E L O X brake: four tight, dry ticks from the right
    for (let i = 0; i < 4; i++) S.noise({ t: T_SNAP + 40 + i * LET_STAG + LET_DUR * 0.55, dur: 22, f0: 3200, f1: 2200, q: 1.6, env: [[1, 0.12 - i * 0.015], [22, 0]], pan: 0.1 + i * 0.18, rev: 0.12 });
    const end = T_SNAP + 40 + 3 * LET_STAG + LET_DUR;
    S.tone({ t: end - 40, f: 880, dur: 700, gain: 0.055, attack: 10, rev: 0.6 });
    S.tone({ t: end + 20, f: 1318.51, dur: 820, gain: 0.04, attack: 12, rev: 0.6 });
  });
}

window.__scene = {
  ready: true, dur: DUR, title: 'Konzept B · Tempo (Speed-Ramp, Zeitlupe, harter Stopp)', renderAt, sound,
  keys: [[100, 'Tinte, tiefes Anschwellen'], [230, 'das V schießt herein'], [330, 'Bremsen in die Zeitlupe'], [520, 'Zeitlupe: V groß, fast still'],
    [900, 'in der Zeitlupe löst sich die Spitze'], [1200, 'der Schnitt ist offen'], [1340, 'Zeit springt zurück'], [1420, 'E L O X schießen nach'],
    [1600, 'harter Stopp'], [2490, 'Ende: statisches Wortzeichen']],
};
