// VELOX intro concepts (phase 1, look development only - nothing here ships). Shared pieces for the four concept scenes:
// the wordmark geometry (same data as brand/wordmark.svg), the final frame placement (identical to brand/tools/intro-scene.js:
// the viewBox box is 1.75 x narrower than the 1280 x 720 frame and centred, 1 unit = K px), easing, a linear-light motion-blur
// accumulator for Canvas 2D, and a small offline synthesiser (OfflineAudioContext -> 16-bit WAV) for the preview sound.

export const W = 1280, H = 720;
export const K = W / (1.75 * 228.52);            // 3.2007 px per wordmark unit in the final frame
export const CX = 112.26, CY = 28;               // centre of the viewBox box (-2 -2 228.52 60)
export const INK = '#09120F', CITRUS = '#D6F23E', BONE = '#EAF2ED';
export const INK2 = '#0E1A16', INK3 = '#14231E', INK4 = '#1B2E28';

// ---- the wordmark (brand/wordmark.svg)
export const D_V = 'M0 8.96L22.4 56L39.82 22.51L23.02 22.51L23.14 22.28L16.8 8.96Z';
export const D_TIP = 'M42.26 17.81L51.52 0L34.72 0L25.46 17.81Z';
export const V_PTS = [[0, 8.96], [22.4, 56], [39.82, 22.51], [23.02, 22.51], [23.14, 22.28], [16.8, 8.96]];
export const TIP_PTS = [[42.26, 17.81], [51.52, 0], [34.72, 0], [25.46, 17.81]];
export const LETTERS = [
  { id: 'e', x0: 60.52, x1: 88.52, d: 'M60.52 0h11v56h-11zM60.52 0h28v11h-28zM60.52 22.5h24v11h-24zM60.52 45h28v11h-28z' },
  { id: 'l', x0: 96.52, x1: 122.52, d: 'M96.52 0h11v56h-11zM96.52 45h26v11h-26z' },
  { id: 'o', x0: 132.52, x1: 172.52, evenodd: true, d: 'M144.52 0h16a12 12 0 0 1 12 12v32a12 12 0 0 1 -12 12h-16a12 12 0 0 1 -12 -12v-32a12 12 0 0 1 12 -12zM147.52 11h10a4 4 0 0 1 4 4v26a4 4 0 0 1 -4 4h-10a4 4 0 0 1 -4 -4v-26a4 4 0 0 1 4 -4z' },
  { id: 'x', x0: 180.52, x1: 224.52, d: 'M180.52 0h13.75L224.52 56h-13.75zM210.77 0h13.75L194.27 56h-13.75z' },
];
// merged single outlines (for 3D extrusion: the SVG draws overlapping bars)
export const OUTLINES = {
  v: V_PTS, tip: TIP_PTS,
  e: [[60.52, 0], [88.52, 0], [88.52, 11], [71.52, 11], [71.52, 22.5], [84.52, 22.5], [84.52, 33.5], [71.52, 33.5], [71.52, 45], [88.52, 45], [88.52, 56], [60.52, 56]],
  l: [[96.52, 0], [107.52, 0], [107.52, 45], [122.52, 45], [122.52, 56], [96.52, 56]],
  x: [[180.52, 0], [194.27, 0], [202.52, 15.27], [210.77, 0], [224.52, 0], [209.395, 28], [224.52, 56], [210.77, 56], [202.52, 40.73], [194.27, 56], [180.52, 56], [195.645, 28]],
};
// The tip sits exactly on the line of the V's right arm, pushed up along it: this is the "Schnitt". TIP_BACK is the offset that
// puts it back onto the arm (the uncut V), ARM the unit direction of the arm (upwards).
export const ARM = (() => { const x = 39.82 - 22.4, y = 22.51 - 56, l = Math.hypot(x, y); return [x / l, y / l]; })();
export const CUT_LEN = (22.51 - 17.81) / -ARM[1];   // 5.30 units along the arm
export const TIP_BACK = [-ARM[0] * CUT_LEN, -ARM[1] * CUT_LEN];

// the uncut V (tip back on its arm) as ONE outline: no seam where the two pieces would touch
export const UNCUT_PTS = [[0, 8.96], [22.4, 56], [39.82, 22.51], [51.52 + TIP_BACK[0], 0 + TIP_BACK[1]], [34.72 + TIP_BACK[0], 0 + TIP_BACK[1]], [23.08, 22.4], [16.8, 8.96]];
export const P = {};
export function paths() {
  if (P.v) return P;
  P.v = new Path2D(D_V); P.tip = new Path2D(D_TIP);
  P.uncut = new Path2D('M' + UNCUT_PTS.map((p) => p.join(' ')).join('L') + 'Z');
  for (const l of LETTERS) P[l.id] = new Path2D(l.d);
  return P;
}
export const BOX = { v: [0, 0, 51.52, 56], e: [60.52, 0, 88.52, 56], l: [96.52, 0, 122.52, 56], o: [132.52, 0, 172.52, 56], x: [180.52, 0, 224.52, 56] };

/** frame transform for the final pose: unit -> px */
export function finalXform(ctx, s = 1) { ctx.setTransform(K * s, 0, 0, K * s, (W / 2 - CX * K) * s, (H / 2 - CY * K) * s); }
export const fx = (x) => W / 2 + (x - CX) * K, fy = (y) => H / 2 + (y - CY) * K;

/** the static wordmark, flat (exactly what the page shows) */
export function drawWordmark(ctx, s = 1) {
  paths(); finalXform(ctx, s);
  ctx.fillStyle = CITRUS; ctx.fill(P.v); ctx.fill(P.tip);
  ctx.fillStyle = BONE; for (const l of LETTERS) ctx.fill(P[l.id], l.evenodd ? 'evenodd' : 'nonzero');
  ctx.setTransform(1, 0, 0, 1, 0, 0);
}

// ---- maths
export const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
export const lerp = (a, b, t) => a + (b - a) * t;
export const seg = (t, a, b) => clamp((t - a) / (b - a));
export const eOut = (t, p = 3) => 1 - Math.pow(1 - clamp(t), p);
export const eIn = (t, p = 3) => Math.pow(clamp(t), p);
export const eInOut = (t) => 0.5 - 0.5 * Math.cos(Math.PI * clamp(t));
/** cubic-bezier(x1,y1,x2,y2) like CSS */
export function bezier(x1, y1, x2, y2) {
  const cx = 3 * x1, bx = 3 * (x2 - x1) - cx, ax = 1 - cx - bx, cy = 3 * y1, by = 3 * (y2 - y1) - cy, ay = 1 - cy - by;
  const sx = (t) => ((ax * t + bx) * t + cx) * t, sy = (t) => ((ay * t + by) * t + cy) * t, dx = (t) => (3 * ax * t + 2 * bx) * t + cx;
  return (x) => {
    x = clamp(x); let t = x;
    for (let i = 0; i < 8; i++) { const e = sx(t) - x, d = dx(t); if (Math.abs(e) < 1e-6 || Math.abs(d) < 1e-6) break; t -= e / d; }
    t = clamp(t); return sy(t);
  };
}
export const SNAP = bezier(0.2, 0.9, 0.1, 1);       // the brand's --ease-snap
export const SOFT = bezier(0.3, 0, 0.1, 1);         // --ease-soft
export const FLY = bezier(0.55, 0, 0.1, 1);         // the landing curve of intro.js
export const hex = (c) => [parseInt(c.slice(1, 3), 16), parseInt(c.slice(3, 5), 16), parseInt(c.slice(5, 7), 16)];
export const mix = (a, b, t) => { const A = hex(a), B = hex(b); return '#' + A.map((v, i) => Math.round(lerp(v, B[i], t)).toString(16).padStart(2, '0')).join(''); };
export const rgba = (c, a) => { const A = hex(c); return `rgba(${A[0]},${A[1]},${A[2]},${clamp(a).toFixed(4)})`; };
export function rng(seed) { let s = seed | 0 || 1; return () => { s = (Math.imul(s, 1664525) + 1013904223) | 0; return ((s >>> 8) & 0xffffff) / 0x1000000; }; }

// ---- motion blur: average n sub-frame samples in linear light (a real shutter), dithered back to 8 bit
const TO_LIN = new Float32Array(256); for (let i = 0; i < 256; i++) { const c = i / 255; TO_LIN[i] = c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4); }
const LUTN = 65536, TO_SRGB = new Float32Array(LUTN + 2);
for (let i = 0; i <= LUTN + 1; i++) { const l = Math.min(1, i / LUTN); TO_SRGB[i] = 255 * (l <= 0.0031308 ? 12.92 * l : 1.055 * Math.pow(l, 1 / 2.4) - 0.055); }
let ACC = null;
/** draws the frame `n` times through drawSample(ctx, u) with u in (0,1) over the open shutter, and averages */
export function accumulate(ctx, n, drawSample) {
  const w = ctx.canvas.width, h = ctx.canvas.height;
  if (n <= 1) { drawSample(ctx, 0.5); return; }
  if (!ACC || ACC.length !== w * h * 3) ACC = new Float32Array(w * h * 3);
  ACC.fill(0);
  for (let i = 0; i < n; i++) {
    drawSample(ctx, (i + 0.5) / n);
    const d = ctx.getImageData(0, 0, w, h).data;
    for (let p = 0, q = 0; p < d.length; p += 4, q += 3) { ACC[q] += TO_LIN[d[p]]; ACC[q + 1] += TO_LIN[d[p + 1]]; ACC[q + 2] += TO_LIN[d[p + 2]]; }
  }
  const img = ctx.createImageData(w, h), o = img.data, inv = LUTN / n;
  let s = 0x1234567;
  for (let p = 0, q = 0; p < o.length; p += 4, q += 3) {
    for (let c = 0; c < 3; c++) {
      const x = ACC[q + c] * inv, i = Math.min(LUTN, Math.floor(x)), f = x - i;
      const v = TO_SRGB[i] + (TO_SRGB[i + 1] - TO_SRGB[i]) * f;
      // dither below half an 8-bit level: a flat colour (all samples equal) rounds back to itself, gradients do not band
      s = (Math.imul(s, 1664525) + 1013904223) | 0;
      o[p + c] = Math.round(v + (((s >>> 8) & 0xffff) / 65535 - 0.5) * 0.8);
    }
    o[p + 3] = 255;
  }
  ctx.putImageData(img, 0, 0);
}

// ---- sound: an offline synthesiser. Times in ms on the film's clock.
export function makeSynth(ctx, out, send) {
  const at = (ms) => Math.max(0, ms / 1000);
  const route = (node, pan = 0, rev = 0.25) => {
    const p = ctx.createStereoPanner(); p.pan.value = pan; node.connect(p); p.connect(out);
    if (rev > 0) { const g = ctx.createGain(); g.gain.value = rev; p.connect(g); g.connect(send); }
  };
  let seed = 0x2f6e2b1;
  const noiseBuf = (sec) => {
    const n = Math.ceil(ctx.sampleRate * sec), b = ctx.createBuffer(1, n, ctx.sampleRate), d = b.getChannelData(0);
    for (let i = 0; i < n; i++) { seed = (Math.imul(seed, 1664525) + 1013904223) | 0; d[i] = ((seed >>> 8) / 8388608 - 1); }
    return b;
  };
  const S = {
    ctx,
    /** a tone: sine/triangle, optional glide, attack (ms), exponential decay to dur */
    tone({ t, f, dur, gain, type = 'sine', attack = 4, glideTo, glideMs, pan = 0, rev = 0.25, hold = 0 }) {
      const o = ctx.createOscillator(), g = ctx.createGain(); o.type = type;
      const t0 = at(t), t1 = t0 + dur / 1000;
      o.frequency.setValueAtTime(f, t0);
      if (glideTo) o.frequency.exponentialRampToValueAtTime(glideTo, t0 + (glideMs || dur) / 1000);
      g.gain.setValueAtTime(0.00001, t0); g.gain.linearRampToValueAtTime(gain, t0 + attack / 1000);
      if (hold) g.gain.setValueAtTime(gain, t0 + (attack + hold) / 1000);
      g.gain.exponentialRampToValueAtTime(0.00001, t1);
      o.connect(g); route(g, pan, rev); o.start(t0); o.stop(t1 + 0.02);
    },
    /** filtered noise with a frequency sweep and a gain envelope: env = [[ms, gain], ...] relative to t */
    noise({ t, dur, f0, f1 = f0, q = 1, type = 'bandpass', env, pan = 0, rev = 0.25, panTo }) {
      const src = ctx.createBufferSource(), fl = ctx.createBiquadFilter(), g = ctx.createGain();
      src.buffer = noiseBuf(dur / 1000 + 0.05); fl.type = type; fl.Q.value = q;
      const t0 = at(t);
      fl.frequency.setValueAtTime(f0, t0); fl.frequency.exponentialRampToValueAtTime(f1, t0 + dur / 1000);
      g.gain.setValueAtTime(0.00001, t0);
      for (const [ms, v] of env) g.gain.linearRampToValueAtTime(Math.max(0.00001, v), t0 + ms / 1000);
      src.connect(fl); fl.connect(g);
      if (panTo !== undefined) {
        const p = ctx.createStereoPanner(); p.pan.setValueAtTime(pan, t0); p.pan.linearRampToValueAtTime(panTo, t0 + dur / 1000);
        g.connect(p); p.connect(out); if (rev > 0) { const r = ctx.createGain(); r.gain.value = rev; p.connect(r); r.connect(send); }
      } else route(g, pan, rev);
      src.start(t0); src.stop(t0 + dur / 1000 + 0.04);
    },
    /** a crisp click: a 4 ms high noise tick plus a short ping */
    click({ t, gain = 0.2, f = 2600, pan = 0, rev = 0.2, ping = 0.5 }) {
      S.noise({ t, dur: 14, f0: 6000, f1: 4000, q: 0.7, type: 'highpass', env: [[0.6, gain], [14, 0]], pan, rev });
      if (ping) S.tone({ t, f, dur: 38, gain: gain * ping, attack: 0.8, pan, rev });
    },
    /** a soft low thump with a pitch drop */
    thump({ t, f = 130, to = 52, dur = 170, gain = 0.3, pan = 0, rev = 0.12 }) { S.tone({ t, f, glideTo: to, glideMs: dur * 0.7, dur, gain, attack: 3, pan, rev }); },
    /** a small machined "klack": inharmonic partials, very short */
    klack({ t, f = 1900, gain = 0.12, pan = 0, rev = 0.25, dur = 90 }) {
      [[1, 1], [2.32, 0.55], [4.07, 0.3], [6.13, 0.16]].forEach(([r, a], i) => S.tone({ t, f: f * r, dur: dur / (1 + i * 0.5), gain: gain * a, attack: 0.6, pan, rev }));
      S.noise({ t, dur: 10, f0: 5000, q: 0.8, type: 'highpass', env: [[0.5, gain * 0.9], [10, 0]], pan, rev });
    },
  };
  return S;
}
function impulse(ctx, sec, decay) {
  const n = Math.ceil(ctx.sampleRate * sec), b = ctx.createBuffer(2, n, ctx.sampleRate);
  let s = 0x51f15e;
  for (let c = 0; c < 2; c++) {
    const d = b.getChannelData(c);
    for (let i = 0; i < n; i++) { s = (Math.imul(s, 1664525) + 1013904223) | 0; const r = (s >>> 8) / 8388608 - 1; d[i] = r * Math.pow(1 - i / n, decay) * (i < 240 ? i / 240 : 1); }
  }
  return b;
}
/** renders the sound of a film: build(S) schedules the events; returns a base64 WAV (48 kHz, 16 bit, stereo) */
export async function renderSound(durMs, build, { revSec = 1.6, revDecay = 3.2, wet = 0.5 } = {}) {
  const sr = 48000, ctx = new OfflineAudioContext(2, Math.ceil(sr * (durMs / 1000)), sr);
  const bus = ctx.createGain();
  const hp = ctx.createBiquadFilter(); hp.type = 'highpass'; hp.frequency.value = 28;
  const comp = ctx.createDynamicsCompressor(); comp.threshold.value = -16; comp.knee.value = 8; comp.ratio.value = 3; comp.attack.value = 0.004; comp.release.value = 0.15;
  const lim = ctx.createDynamicsCompressor(); lim.threshold.value = -2; lim.knee.value = 0; lim.ratio.value = 20; lim.attack.value = 0.001; lim.release.value = 0.05;
  bus.connect(hp); hp.connect(comp); comp.connect(lim); lim.connect(ctx.destination);
  const conv = ctx.createConvolver(); conv.normalize = true; conv.buffer = impulse(ctx, revSec, revDecay);
  const wetG = ctx.createGain(); wetG.gain.value = wet; conv.connect(wetG); wetG.connect(bus);
  build(makeSynth(ctx, bus, conv));
  const buf = await ctx.startRendering();
  // fade the last 40 ms, 16-bit with TPDF dither
  const n = buf.length, L = buf.getChannelData(0), R = buf.getChannelData(1), out = new DataView(new ArrayBuffer(44 + n * 4));
  const str = (o, s) => { for (let i = 0; i < s.length; i++) out.setUint8(o + i, s.charCodeAt(i)); };
  str(0, 'RIFF'); out.setUint32(4, 36 + n * 4, true); str(8, 'WAVE'); str(12, 'fmt '); out.setUint32(16, 16, true); out.setUint16(20, 1, true); out.setUint16(22, 2, true);
  out.setUint32(24, sr, true); out.setUint32(28, sr * 4, true); out.setUint16(32, 4, true); out.setUint16(34, 16, true); str(36, 'data'); out.setUint32(40, n * 4, true);
  const fade = Math.round(sr * 0.04); let s = 99, peak = 0;
  for (let i = 0; i < n; i++) peak = Math.max(peak, Math.abs(L[i]), Math.abs(R[i]));
  for (let i = 0; i < n; i++) {
    const f = i > n - fade ? (n - i) / fade : 1;
    for (let c = 0; c < 2; c++) {
      s = (Math.imul(s, 1664525) + 1013904223) | 0; const d1 = (s >>> 8) / 16777216; s = (Math.imul(s, 1664525) + 1013904223) | 0; const d2 = (s >>> 8) / 16777216;
      const v = (c ? R[i] : L[i]) * f * 32767 + (d1 - d2);
      out.setInt16(44 + i * 4 + c * 2, Math.max(-32768, Math.min(32767, Math.round(v))), true);
    }
  }
  let bin = ''; const u8 = new Uint8Array(out.buffer);
  for (let i = 0; i < u8.length; i += 0x8000) bin += String.fromCharCode.apply(null, u8.subarray(i, i + 0x8000));
  return { wav: btoa(bin), peak };
}
