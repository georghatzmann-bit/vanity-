// VELOX start sound - one short cue, synthesised live (no samples, nothing to download).
//
//   const ctx = Sound.createContext();
//   const cue = Sound.scheduleCue(ctx, ctx.destination, ctx.currentTime + 0.05, plan, fromMs);   // plan: PLANS.long | PLANS.short
//   cue.stop(60);                                                                                // fade out in 60 ms
//   Sound.scheduleFinale(ctx, ctx.destination, when)                                             // the installer's "Fertig"
//
// It follows the picture of brand/intro.js, beat by beat (SEQ there; "Einrasten", VELOX 4.1): a soft airy rise while the
// V stands up, a small click with a short low thump at the moment the tip locks in (the "press"), a bright breath that
// runs with the light edge over the letters, four quiet steps on the beat of E, L, O, X (55 ms apart), and a two-note
// close. Sine / triangle plus two band-passed noise rises - gentle, no bass to speak of, peak gain about 0.12 (quiet on
// purpose). The whole cue is about 25 audio nodes, created in one go in well under 2 ms.
//
// Times are milliseconds on the intro's clock. The plan is plain data so tests can read it.
const LONG = {
  rise: { t: 80, dur: 640, from: 380, to: 3200, gain: 0.05 },
  shimmer: { t: 1100, dur: 700, from: 2600, to: 7200, gain: 0.022 },
  clicks: [{ t: 700, f: 2400, dur: 55, gain: 0.07 }],
  thumps: [{ t: 700, f: 150, dur: 120, gain: 0.085 }],
  steps: [{ t: 700, f: 523.25 }, { t: 755, f: 659.25 }, { t: 810, f: 783.99 }, { t: 865, f: 987.77 }],
  close: [{ t: 1330, f: 880, dur: 520, gain: 0.07 }, { t: 1420, f: 1318.51, dur: 640, gain: 0.06 }],
  total: 2100,
};
/** The short intro (0.7 s) is the same picture on 0.39 of the clock: fewer steps, shorter tones. */
function squeeze(P, k) {
  const t = (x) => Math.round(x.t * k);
  return {
    rise: { ...P.rise, t: t(P.rise), dur: Math.round(P.rise.dur * k) },
    shimmer: { ...P.shimmer, t: t(P.shimmer), dur: Math.round(P.shimmer.dur * k), gain: P.shimmer.gain * 0.8 },
    clicks: P.clicks.map((c) => ({ ...c, t: t(c), gain: c.gain * 0.9 })),
    thumps: P.thumps.map((c) => ({ ...c, t: t(c), gain: c.gain * 0.9 })),
    steps: [],
    close: P.close.map((c) => ({ ...c, t: Math.round(c.t * k * 0.9), dur: Math.round(c.dur * 0.7), gain: c.gain * 0.85 })),
    total: Math.round(P.total * k * 1.15),
  };
}
/**
 * VELOX 4.2: the rendered intro (brand/intro-long.webm / intro-short.webm, made by brand/tools/render-intro.mjs). The beats
 * are in ms on the video's own clock; the renderer, the player (intro.js) and this sound plan read the same numbers.
 *   rise    the hairline draws the V's contour (long)      fill    an edge floods the V with light
 *   click   the blade cuts the tip in (one exact edge)     cut/go  the cut takes `cut` ms, the pass over E L O X starts `go` ms after the click
 *   blade   the blade's whole run (it lands at its end)    settle  the bloom goes, the picture becomes exactly the static wordmark
 *   hold    nothing moves any more (the rest of the clip is that last frame)
 */
export const BEATS = {
  // long (first start, installer): the line draws the contour, the form floods with light, the blade cuts the tip in and runs over E L O X
  long: { dur: 2150, contour: true, rise: [200, 940], fill: [740, 1120], click: 1230, cut: 130, go: 200, blade: [1230, 1890], settle: [1680, 1990], hold: 1990 },
  // short (every later start): its own, shorter picture - no contour, the form is flooded with light at once, one cut, one pass
  short: { dur: 880, contour: false, rise: [0, 0], fill: [40, 290], click: 330, cut: 90, go: 130, blade: [330, 640], settle: [560, 760], hold: 760 },
};

function videoPlan(B, short) {
  // "Linie und Licht": a whisper while the line draws the contour (short: while the form is flooded), ONE precise click when the blade cuts the
  // tip in, a breath while it runs over E L O X, a quiet two-note close as the last letter lands. No steps, no burst, no low thump to speak of.
  const g = short ? 0.85 : 1, pass = B.click + B.go;
  return {
    rise: B.contour ? { t: B.rise[0], dur: B.rise[1] - B.rise[0] + 240, from: 2200, to: 6200, gain: 0.022 * g } : { t: B.fill[0], dur: B.fill[1] - B.fill[0] + 160, from: 2200, to: 6200, gain: 0.02 * g },
    shimmer: { t: pass, dur: B.blade[1] - pass + 80, from: 3200, to: 7800, gain: 0.02 * g },
    clicks: [{ t: B.click, f: 2600, dur: 45, gain: 0.07 * g }],
    thumps: [{ t: B.click, f: 140, dur: short ? 80 : 110, gain: 0.05 * g }],
    steps: [],
    close: [{ t: B.blade[1] - (short ? 60 : 130), f: 880, dur: short ? 340 : 520, gain: 0.05 * g }, { t: B.blade[1] - (short ? 30 : 40), f: 1318.51, dur: short ? 420 : 640, gain: 0.04 * g }],
    total: B.dur + 400,
  };
}
export const PLANS = { long: LONG, short: squeeze(LONG, 0.39), vlong: videoPlan(BEATS.long, false), vshort: videoPlan(BEATS.short, true) };
/** The installer's finale: the tip locks in again, a breath for the light edge, then the two-note close (about 0.9 s). */
export const FINALE = {
  shimmer: { t: 200, dur: 700, from: 2600, to: 7200, gain: 0.018 },
  clicks: [{ t: 0, f: 2400, dur: 55, gain: 0.07 }], thumps: [{ t: 0, f: 150, dur: 120, gain: 0.08 }],
  close: [{ t: 160, f: 880, dur: 460, gain: 0.07 }, { t: 250, f: 1318.51, dur: 560, gain: 0.06 }], total: 950,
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

/** Schedules `plan` (an entry of PLANS, or the FINALE) starting at ctx time `when`, from plan time fromMs on. */
export function scheduleCue(ctx, dest, when, plan, fromMs = 0) {
  const P = typeof plan === 'string' ? PLANS[plan] || PLANS.long : plan;
  const master = ctx.createGain();
  master.gain.value = 1;
  master.connect(dest);
  const nodes = [];
  const at = (ms) => when + Math.max(0, (ms - fromMs) / 1000);
  const live = (ms, dur = 0) => ms + dur > fromMs;
  const tone = (type, f, t, dur, gain, attack = 0.006) => {
    if (!live(t, dur)) return;
    const o = ctx.createOscillator(), g = ctx.createGain();
    o.type = type; o.frequency.value = f;
    const t0 = at(t), t1 = t0 + dur / 1000;
    g.gain.setValueAtTime(0.0001, t0);
    g.gain.linearRampToValueAtTime(gain, t0 + attack);
    g.gain.exponentialRampToValueAtTime(0.0001, t1);
    o.connect(g); g.connect(master);
    o.start(t0); o.stop(t1 + 0.03);
    nodes.push(o);
  };
  const rises = [P.rise, P.shimmer, P.burst].filter((r) => r && live(r.t, r.dur));
  for (const r of rises) {
    const src = ctx.createBufferSource(), bp = ctx.createBiquadFilter(), g = ctx.createGain();
    src.buffer = noiseBuffer(ctx, r.dur / 1000 + 0.1);
    bp.type = 'bandpass'; bp.Q.value = 1.2;
    const t0 = at(r.t), t1 = t0 + r.dur / 1000;
    bp.frequency.setValueAtTime(r.from, t0); bp.frequency.exponentialRampToValueAtTime(r.to, t1);
    g.gain.setValueAtTime(0.0001, t0); g.gain.linearRampToValueAtTime(r.gain, t0 + r.dur * 0.0006); g.gain.exponentialRampToValueAtTime(0.0001, t1);
    src.connect(bp); bp.connect(g); g.connect(master);
    src.start(t0); src.stop(t1 + 0.05);
    nodes.push(src);
  }
  for (const c of P.clicks || []) tone('sine', c.f, c.t, c.dur, c.gain, 0.002);
  for (const c of P.thumps || []) tone('sine', c.f, c.t, c.dur, c.gain, 0.004);
  for (const s of P.steps || []) tone('triangle', s.f, s.t, 140, 0.028, 0.004);
  for (const c of P.close || []) tone('sine', c.f, c.t, c.dur, c.gain, 0.012);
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
