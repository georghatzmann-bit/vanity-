// VELOX 3 start sound - one short cue, synthesised live (no samples, nothing to download).
//
//   const ctx = Sound.createContext();
//   const cue = Sound.scheduleCue(ctx, ctx.destination, ctx.currentTime + 0.05, 'long');   // 'long' | 'short'
//   cue.stop(60);                                                                           // fade out in 60 ms
//   Sound.scheduleFinale(ctx, ctx.destination, when)                                        // the installer's "Fertig"
//
// It follows the picture of brand/intro.js, event by event ("Einrasten"): a soft airy rise while the citrus line
// crosses the screen, one small click where the V's tip snaps into place, four quiet steps while E, L, O, X rise,
// and a two-note close. Everything is sine / triangle plus one band-passed noise rise - gentle, no bass, peak gain
// about 0.12 (quiet on purpose). The whole cue is about 20 audio nodes, created in one go in well under 2 ms.
//
// Times are milliseconds on the intro's clock. The plan is plain data so tests can read it.
export const PLANS = {
  long: {
    rise: { t: 0, dur: 900, from: 380, to: 3400, gain: 0.05 },
    clicks: [{ t: 320, f: 2400, dur: 55, gain: 0.07 }],
    steps: [{ t: 500, f: 523.25 }, { t: 550, f: 659.25 }, { t: 600, f: 783.99 }, { t: 650, f: 987.77 }],
    close: [{ t: 1000, f: 880, dur: 520, gain: 0.07 }, { t: 1090, f: 1318.51, dur: 640, gain: 0.06 }],
    total: 1700,
  },
  short: {
    rise: { t: 0, dur: 500, from: 600, to: 3000, gain: 0.04 },
    clicks: [{ t: 190, f: 2400, dur: 50, gain: 0.06 }],
    steps: [],
    close: [{ t: 560, f: 880, dur: 380, gain: 0.06 }, { t: 640, f: 1318.51, dur: 460, gain: 0.05 }],
    total: 1100,
  },
};
/** The installer's finale: the tip snaps again, then the two-note close (about 0.8 s). */
export const FINALE = { clicks: [{ t: 0, f: 2400, dur: 55, gain: 0.07 }], close: [{ t: 140, f: 880, dur: 460, gain: 0.07 }, { t: 230, f: 1318.51, dur: 560, gain: 0.06 }], total: 900 };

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
  if (P.rise && live(P.rise.t, P.rise.dur)) {
    const r = P.rise, src = ctx.createBufferSource(), bp = ctx.createBiquadFilter(), g = ctx.createGain();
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
