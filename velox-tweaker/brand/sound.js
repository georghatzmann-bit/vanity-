// VELOX start sound - one short cue, synthesised live (no samples, nothing to download).
//
//   const ctx = Sound.createContext();
//   const cue = Sound.scheduleCue(ctx, ctx.destination, ctx.currentTime + 0.05, plan, fromMs);   // plan: PLANS.long | PLANS.short
//   cue.stop(60);                                                                                // fade out in 60 ms
//   Sound.scheduleFinale(ctx, ctx.destination, when)                                             // the installer's "Fertig"
//
// VELOX 4.2.1 "Raster": it follows the picture beat by beat - a dry, rising tok for each column / letter that opens, a quick inhale of air
// while the grid contracts, ONE clear click with a small low press at the cut of the V's tip, a soft settle as the V lands, and the brand's
// two-note close. Sine / triangle, band-passed noise and a small seeded room (one convolver) - gentle, peak gain about 0.15-0.2 (quiet on
// purpose). The whole cue is about 40 audio nodes, created in one go in a few ms.
//
// Times are milliseconds on the intro's clock. The plan is plain data so tests can read it.

/** The CSS intro's long clock (intro.js SEQ; the fallback for "Eigene Farbe", a missing codec or a late file). The short CSS intro is
 *  its own choreography on the rendered short's clock (BEATS.short: the letters slide into their windows, then the cut). */
export const CSS_SEQ = {
  letters: 80, letterGap: 70, letterDur: 560,   // E L O X come down from 2.4 x, one after another
  v: 360, vDur: 560,                            // the V, its tip still on its arm
  cut: 820, cutDur: 110,                        // the cut: the tip snaps one step up its arm, the word gives (the press)
  loader: 1250, loaderDur: 250,
};
/** The five columns' notes (rising, pentatonic): the rendered intro opens them one by one, the CSS intro brings its letters on them. */
export const COLUMN_NOTES = [392, 440, 523.25, 587.33, 659.25];

function cssPlan(k) {
  const S = CSS_SEQ, g = 0.45 * (k < 1 ? 0.85 : 1), at = (ms) => Math.round(ms * k);
  const order = [S.letters, S.letters + S.letterGap, S.letters + 2 * S.letterGap, S.letters + 3 * S.letterGap, S.v];
  const pans = [-0.35, 0, 0.35, 0.7, -0.7];
  return {
    ticks: order.map((t, i) => ({ t: at(t), dur: 24, from: 3800, to: 1800, q: 1.4, gain: 0.14 * g, pan: pans[i] })),
    tones: order.map((t, i) => ({ t: at(t), f: COLUMN_NOTES[i], dur: k < 1 ? 110 : 150, gain: 0.09 * g, type: 'triangle', attack: 1.5, pan: pans[i], rev: 0.35 })),
    airs: [{ t: at(S.letters), dur: at(S.v + S.vDur * 0.6 - S.letters), from: 700, to: 3600, q: 0.9, env: [[60, 0.06 * g], [at(S.v + S.vDur * 0.6 - S.letters), 0]], rev: 0.3 }],
    clicks: [{ t: at(S.cut), f: 2600, dur: 40, gain: 0.13 * g, noise: 0.24 * g }],
    thumps: [{ t: at(S.cut), f: 140, to: 56, dur: k < 1 ? 120 : 160, gain: 0.3 * g }],
    steps: [],
    close: [{ t: at(S.cut) + 70, f: 880, dur: k < 1 ? 520 : 700, gain: 0.055 * g, rev: 0.6 }, { t: at(S.cut) + 130, f: 1318.51, dur: k < 1 ? 620 : 820, gain: 0.042 * g, rev: 0.6 }],
    reverb: { sec: 1.6, wet: 0.5 },
    total: at(S.cut) + 1000,
  };
}
/**
 * VELOX 4.2.2: the rendered intro "Raster" (brand/intro-long.webm / intro-short.webm, made by brand/tools/render-intro.mjs from
 * brand/tools/intro-scene.js). The beats are in ms on the video's own clock; the renderer, the player (intro.js) and this sound plan
 * read the same numbers.
 * long (the original concept A, the owner's choice):
 *   open      the five columns of the poster open one after another (t, gap, duration of one); each shows a giant detail of one letter
 *   life      until then the poster lives: a slow drift and push-in (poster = its scale in px per unit)
 *   contract  all five columns, V first, left to right, shrink to their letters' boxes while their details zoom out to the letters
 *   cut       the V's tip is cut off and snaps one step up its arm (cutDur)
 * short (its own film, no poster):
 *   rise      each letter's window opens at its final place, one after another, and the letter slides in at its final size (dist units)
 *   cut       the quick cut of the V's tip
 * both: settle - the last motion ends (the loader may come in from settle[1]); hold - from here the picture is the static wordmark
 */
export const BEATS = {
  long: { dur: 2600, open: { t: 90, gap: 78, dur: 460 }, poster: 12.5, life: 1580, contract: { t: 1180, gap: 46, dur: 640 }, cut: 1960, cutDur: 95, settle: [1960, 2055], hold: 2055 },
  short: { dur: 860, rise: { t: 30, gap: 50, dur: 330, dist: 64 }, cut: 590, cutDur: 90, settle: [590, 680], hold: 680 },
};

function videoPlan(B, short) {
  // long: a dry, rising tok as each column opens, an inhale of air as the grid contracts, ONE click with a small low press at the cut, the
  // brand's two notes. short: the same family, tighter - a quick run of toks as the letters slide in, the click at the cut, the two notes.
  const g = 0.45, pans = [-0.7, -0.35, 0, 0.35, 0.7];   // (0.45: as quiet as the earlier intros; peaks around 0.15-0.2)
  const ticks = [], tones = [];
  const starts = short ? [0, 1, 2, 3, 4].map((i) => B.rise.t + i * B.rise.gap) : [0, 1, 2, 3, 4].map((i) => B.open.t + i * B.open.gap);
  starts.forEach((t, i) => {
    ticks.push({ t, dur: short ? 20 : 26, from: 3800, to: 1800, q: 1.4, gain: (short ? 0.13 : 0.16) * g, pan: pans[i] });
    tones.push({ t, f: COLUMN_NOTES[i], dur: short ? 110 : 150, gain: (short ? 0.09 : 0.11) * g, type: 'triangle', attack: 1.5, pan: pans[i], rev: 0.35 });
    tones.push({ t, f: COLUMN_NOTES[i] / 2, dur: short ? 70 : 90, gain: 0.08 * g, attack: 1.5, pan: pans[i], rev: 0.1 });
  });
  const airs = short
    ? [{ t: B.rise.t, dur: 4 * B.rise.gap + B.rise.dur, from: 900, to: 3600, q: 0.9, env: [[60, 0.05 * g], [4 * B.rise.gap + B.rise.dur, 0]], rev: 0.3 }]
    : [{ t: B.contract.t - 40, dur: 760, from: 700, to: 4200, q: 0.9, env: [[50, 0.11 * g], [180, 0.06 * g], [520, 0.012 * g], [760, 0]], rev: 0.3 },
      { t: B.contract.t - 20, dur: 420, from: 160, to: 90, q: 0.7, type: 'lowpass', env: [[30, 0.22 * g], [420, 0]], rev: 0.05 }];
  return {
    ticks, tones, airs,
    clicks: [{ t: B.cut, f: 2600, dur: 38, gain: 0.26 * 0.45 * g, noise: 0.26 * g }],
    thumps: [{ t: B.cut, f: 140, to: 58, dur: short ? 120 : 150, gain: 0.32 * g }],
    steps: [],
    close: [{ t: B.cut + 70, f: 880, dur: short ? 560 : 700, gain: 0.06 * g, rev: 0.6 }, { t: B.cut + 130, f: 1318.51, dur: short ? 640 : 820, gain: 0.045 * g, rev: 0.6 }],
    reverb: { sec: 1.6, wet: 0.5 },
    total: B.dur + 900,
  };
}
export const PLANS = { long: cssPlan(1), short: videoPlan(BEATS.short, true), vlong: videoPlan(BEATS.long, false), vshort: videoPlan(BEATS.short, true) };
/** The installer's finale (intro.celebrate(), ~0.7 s): the tip glides back onto its arm with a soft breath, at FINALE_CUT it is cut off
 *  again - the click and the small press - and the two-note close rings out (about 1.3 s of sound). */
export const FINALE_CUT = 410;
export const FINALE = {
  airs: [{ t: 0, dur: 380, from: 2600, to: 900, q: 0.8, env: [[120, 0.02], [380, 0]], rev: 0.3 }],
  clicks: [{ t: FINALE_CUT, f: 2600, dur: 40, gain: 0.06, noise: 0.11 }], thumps: [{ t: FINALE_CUT, f: 140, to: 56, dur: 150, gain: 0.13 }],
  close: [{ t: FINALE_CUT + 70, f: 880, dur: 700, gain: 0.03, rev: 0.6 }, { t: FINALE_CUT + 130, f: 1318.51, dur: 820, gain: 0.024, rev: 0.6 }],
  reverb: { sec: 1.6, wet: 0.5 }, total: FINALE_CUT + 1000,
};

export function createContext() {
  try {
    const C = window.AudioContext || window.webkitAudioContext;
    return C ? new C({ latencyHint: 'interactive' }) : null;
  } catch (e) { return null; }
}

function noiseBuffer(ctx, seconds) {
  const n = Math.ceil(ctx.sampleRate * seconds), buf = ctx.createBuffer(1, n, ctx.sampleRate), d = buf.getChannelData(0);
  let s = 0x2f6e2b1;   // seeded: the same breath every time
  for (let i = 0; i < n; i++) { s = (Math.imul(s, 1664525) + 1013904223) | 0; d[i] = ((s >>> 8) / 8388608 - 1) * 0.5; }
  return buf;
}

function impulse(ctx, sec) {
  const n = Math.max(1, Math.round(ctx.sampleRate * sec)), b = ctx.createBuffer(2, n, ctx.sampleRate);
  let s = 0x51f15e;   // seeded: the same room every time
  for (let c = 0; c < 2; c++) {
    const d = b.getChannelData(c);
    for (let i = 0; i < n; i++) { s = (Math.imul(s, 1664525) + 1013904223) | 0; d[i] = ((s >>> 8) / 8388608 - 1) * Math.pow(1 - i / n, 3.2) * (i < 240 ? i / 240 : 1); }
  }
  return b;
}

/** Schedules `plan` (an entry of PLANS, or the FINALE) starting at ctx time `when`, from plan time fromMs on. */
export function scheduleCue(ctx, dest, when, plan, fromMs = 0) {
  const P = typeof plan === 'string' ? PLANS[plan] || PLANS.long : plan;
  const master = ctx.createGain();
  master.gain.value = 1;
  master.connect(dest);
  const nodes = [];
  const at = (ms) => when + Math.max(0, (ms - fromMs) / 1000);
  const live = (ms, dur = 0) => ms + dur > fromMs;
  // a small room for the tones that ask for it (plan.reverb): one convolver per cue, a seeded impulse
  let send = null;
  if (P.reverb && ctx.createConvolver) {
    try {
      const cv = ctx.createConvolver(), wet = ctx.createGain();
      cv.normalize = true; cv.buffer = impulse(ctx, P.reverb.sec || 1.4); wet.gain.value = P.reverb.wet || 0.4;
      cv.connect(wet); wet.connect(master); send = cv;
    } catch (e) { send = null; }
  }
  const out = (node, pan, rev) => {
    let last = node;
    if (pan && ctx.createStereoPanner) { const p = ctx.createStereoPanner(); p.pan.value = pan; node.connect(p); last = p; }
    last.connect(master);
    if (send && rev) { const r = ctx.createGain(); r.gain.value = rev; last.connect(r); r.connect(send); }
  };
  const tone = (type, f, t, dur, gain, attack = 0.006, x = {}) => {
    if (!live(t, dur)) return;
    const o = ctx.createOscillator(), g = ctx.createGain();
    o.type = type;
    const t0 = at(t), t1 = t0 + dur / 1000;
    o.frequency.setValueAtTime(f, t0);
    if (x.to) o.frequency.exponentialRampToValueAtTime(x.to, t0 + dur * 0.7 / 1000);
    g.gain.setValueAtTime(0.0001, t0);
    g.gain.linearRampToValueAtTime(gain, t0 + attack);
    g.gain.exponentialRampToValueAtTime(0.0001, t1);
    o.connect(g); out(g, x.pan, x.rev);
    o.start(t0); o.stop(t1 + 0.03);
    nodes.push(o);
  };
  /** filtered noise: a frequency sweep `from` -> `to` and a gain envelope env = [[ms, gain], ...] (default: rise to `gain` over 60 %, then fade) */
  const noise = (r, type = 'bandpass', q = 1.2) => {
    if (!live(r.t, r.dur)) return;
    const src = ctx.createBufferSource(), bp = ctx.createBiquadFilter(), g = ctx.createGain();
    src.buffer = noiseBuffer(ctx, r.dur / 1000 + 0.1);
    bp.type = r.type || type; bp.Q.value = r.q || q;
    const t0 = at(r.t), t1 = t0 + r.dur / 1000;
    bp.frequency.setValueAtTime(r.from, t0); bp.frequency.exponentialRampToValueAtTime(r.to, t1);
    g.gain.setValueAtTime(0.0001, t0);
    if (r.env) { for (const [ms, v] of r.env) g.gain.linearRampToValueAtTime(Math.max(0.0001, v), t0 + ms / 1000); }
    else { g.gain.linearRampToValueAtTime(r.gain, t0 + r.dur * 0.0006); g.gain.exponentialRampToValueAtTime(0.0001, t1); }
    src.connect(bp); bp.connect(g); out(g, r.pan, r.rev);
    src.start(t0); src.stop(t1 + 0.05);
    nodes.push(src);
  };
  for (const r of [P.rise, P.shimmer, P.burst]) if (r) noise(r);
  for (const r of P.airs || []) noise(r);
  // ticks: a short, dry burst of noise (a column opening, a knock)
  for (const k of P.ticks || []) noise({ ...k, env: [[1, k.gain], [k.dur, 0]] }, 'bandpass', k.q || 1.4);
  for (const c of P.clicks || []) {
    tone('sine', c.f, c.t, c.dur, c.gain, 0.002, c);
    if (c.noise) noise({ t: c.t, dur: 14, from: 6000, to: 4000, q: 0.7, type: 'highpass', env: [[0.6, c.noise], [14, 0]], pan: c.pan, rev: 0.2 });
  }
  for (const c of P.thumps || []) tone('sine', c.f, c.t, c.dur, c.gain, 0.004, c);
  for (const s of P.steps || []) tone('triangle', s.f, s.t, 140, 0.028, 0.004);
  for (const c of P.tones || []) tone(c.type || 'sine', c.f, c.t, c.dur, c.gain, (c.attack || 4) / 1000, c);
  for (const c of P.close || []) tone('sine', c.f, c.t, c.dur, c.gain, 0.012, c);
  return {
    plan: P,
    stop(ms = 60) {
      const t = ctx.currentTime;
      try { master.gain.cancelScheduledValues(t); master.gain.setValueAtTime(master.gain.value, t); master.gain.linearRampToValueAtTime(0, t + ms / 1000); } catch (e) { /* closed */ }
      setTimeout(() => { for (const n of nodes) { try { n.stop(); } catch (e) { /* already stopped */ } } try { master.disconnect(); } catch (e) { /* closed */ } }, ms + 30);
    },
  };
}
export function scheduleFinale(ctx, dest, when) { return scheduleCue(ctx, dest, when, FINALE, 0); }
export const Sound = { createContext, scheduleCue, scheduleFinale, PLANS, FINALE };
export default Sound;
