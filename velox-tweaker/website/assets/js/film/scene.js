// VELOX film - the WebGL world (three.js r170, vendored in assets/vendor/three).
//
// ONE world for the whole film. It never "ends" and never cuts to another scene:
//   - the VELOX wordmark as 3D letters, every one cut once and struck into its "Versatz" (the ignition),
//   - ONE particle system that morphs from chapter to chapter (field -> network -> ridge -> radar -> plinth ->
//     orbit -> dial -> core) while the camera flies the path from station to station,
//   - a few crisp line pieces per chapter (network, ridge rows, radar rings, 3D blocks, colour orbs, dial, pulses),
//   - sparks and shock rings that answer taps and holds.
// Nothing here is a measurement or a promise: it is scenery. All colours come from the page's CSS variables, so the
// colour themes recolour the scene (with a short tween); nothing is loaded except the wordmark SVG from brand-v2/.
//
// The engine (film.js) calls frame(state) once per animation frame; this module never reads the scroll position.
import * as THREE from '../../vendor/three/three.module.min.js';

const WS = 0.1;                       // wordmark: SVG unit -> world unit
const SVG_W = 424.84;
const DZ = 60;                        // distance between two stations along -z
const NCH = 8;                        // chapters
const clamp01 = (x) => Math.min(1, Math.max(0, x));
const smooth = (x) => { x = clamp01(x); return x * x * (3 - 2 * x); };
const lerp = (a, b, t) => a + (b - a) * t;
const easeSnap = (x) => { x = clamp01(x); return x * x * x * x; };
const easeOut = (x) => 1 - Math.pow(1 - clamp01(x), 3);
const rnd = (() => { let s = 1337; return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; }; })();
const gauss = () => (rnd() + rnd() + rnd() + rnd() - 2) / 2;
const cdist = (a, b) => Math.abs(a.r - b.r) + Math.abs(a.g - b.g) + Math.abs(a.b - b.b);
const station = (k) => new THREE.Vector3(0, 0, -DZ * k);

// ---------------------------------------------------------------- colours from the page
function readColors() {
  const cs = getComputedStyle(document.documentElement);
  const v = (n) => cs.getPropertyValue(n).trim();
  const rgb = (n, fb) => { const m = v(n).match(/[\d.]+/g); return m && m.length >= 3 ? new THREE.Color(+m[0] / 255, +m[1] / 255, +m[2] / 255) : new THREE.Color(...fb); };
  const light = document.documentElement.getAttribute('data-theme') === 'light';
  return {
    accent: rgb('--vx-signal-rgb', [1, 0.353, 0.122]),
    accent2: rgb('--vx-signal-2-rgb', [1, 0.647, 0.227]),
    ink: new THREE.Color(light ? (v('--bg') || '#F2F0EB') : (v('--vx-ink') || '#0C0D0F')),
    bone: new THREE.Color(v('--vx-bone') || '#ECE9E2'),
    fg: new THREE.Color(light ? '#0C0D0F' : (v('--vx-bone') || '#ECE9E2')),
    light,
  };
}

// ---------------------------------------------------------------- the particle formations (one set of targets per chapter)
function makeForms(N, mobile) {
  const forms = [];
  const put = (a, i, x, y, z) => { a[i * 3] = x; a[i * 3 + 1] = y; a[i * 3 + 2] = z; };
  const tiltX = (a, ang) => { const c = Math.cos(ang), s = Math.sin(ang); for (let i = 0; i < N; i++) { const y = a[i * 3 + 1], z = a[i * 3 + 2]; a[i * 3 + 1] = y * c - z * s; a[i * 3 + 2] = y * s + z * c; } };
  const move = (a, k) => { const dz = -DZ * k; for (let i = 0; i < N; i++) a[i * 3 + 2] += dz; return a; };

  // 0 Zündung: a field around the wordmark (kept clear of the letters)
  { const a = new Float32Array(N * 3);
    for (let i = 0; i < N; i++) {
      let x, y, z, tries = 0;
      do { x = (rnd() - 0.5) * 140; y = (rnd() - 0.5) * 80; z = (rnd() - 0.5) * 110; tries++; }
      while (tries < 8 && Math.abs(x) < 26 && Math.abs(y) < 8 && Math.abs(z) < 12);
      put(a, i, x, y, z);
    }
    forms.push(move(a, 0)); }

  // 1 KI-Tuner: a network sphere (clusters on a shell)
  { const a = new Float32Array(N * 3), nodes = [], M = 64;
    for (let i = 0; i < M; i++) { const y = 1 - (i / (M - 1)) * 2, r = Math.sqrt(1 - y * y), th = i * 2.399963; nodes.push([Math.cos(th) * r * 7.5, y * 7.5, Math.sin(th) * r * 7.5]); }
    for (let i = 0; i < N; i++) {
      if (i < N * 0.42) { const n = nodes[(rnd() * M) | 0]; put(a, i, n[0] + gauss() * 0.55, n[1] + gauss() * 0.55, n[2] + gauss() * 0.55); }
      else if (i < N * 0.9) { const y = 1 - rnd() * 2, r = Math.sqrt(1 - y * y), th = rnd() * 6.2832, R = 7.5 + gauss() * 0.3; put(a, i, Math.cos(th) * r * R, y * R, Math.sin(th) * r * R); }
      else { const y = 1 - rnd() * 2, r = Math.sqrt(1 - y * y), th = rnd() * 6.2832, R = rnd() * 6; put(a, i, Math.cos(th) * r * R, y * R, Math.sin(th) * r * R); }
    }
    forms.push(move(a, 1)); forms.nodes = nodes; }

  // 2 Gaming Lab: a ridge (a grid, the height is made in the shader)
  { const a = new Float32Array(N * 3), cols = Math.ceil(Math.sqrt(N * 1.7)), rows = Math.ceil(N / cols);
    for (let i = 0; i < N; i++) { const cx = i % cols, cz = Math.floor(i / cols); put(a, i, (cx / (cols - 1) - 0.5) * 32 + (rnd() - 0.5) * 0.2, 0, (cz / Math.max(1, rows - 1) - 0.5) * 20 + (rnd() - 0.5) * 0.2); }
    forms.push(move(a, 2)); }

  // 3 PC-Doktor: radar rings, spokes and blips on a flat disc
  { const a = new Float32Array(N * 3), R = [2, 3.6, 5.2, 6.8, 8.4, 10];
    for (let i = 0; i < N; i++) {
      const u = rnd();
      if (u < 0.66) { const r = R[(rnd() * R.length) | 0], th = rnd() * 6.2832; put(a, i, Math.cos(th) * r, 0, Math.sin(th) * r); }
      else if (u < 0.86) { const th = ((rnd() * 8) | 0) / 8 * 6.2832 + 0.2, r = 2 + rnd() * 8; put(a, i, Math.cos(th) * r, 0, Math.sin(th) * r); }
      else { const th = rnd() * 6.2832, r = Math.sqrt(rnd()) * 10; put(a, i, Math.cos(th) * r, (rnd() - 0.5) * 0.6, Math.sin(th) * r); }
    }
    forms.push(move(a, 3)); }

  // 4 Pakete: the surface of a slab and dust above it
  { const a = new Float32Array(N * 3), W = 12.4, D = 8.4, H = 1.5, y0 = -3.0;
    const area = [W * D, W * D, W * H, W * H, D * H, D * H], tot = area.reduce((p, q) => p + q, 0);
    for (let i = 0; i < N; i++) {
      if (i < N * 0.72) {
        let u = rnd() * tot, f = 0; while (f < 5 && u > area[f]) { u -= area[f]; f++; }
        const p = [(rnd() - 0.5) * W, (rnd() - 0.5) * H, (rnd() - 0.5) * D];
        if (f === 0) p[1] = H / 2; else if (f === 1) p[1] = -H / 2; else if (f === 2) p[2] = D / 2; else if (f === 3) p[2] = -D / 2; else if (f === 4) p[0] = W / 2; else p[0] = -W / 2;
        put(a, i, p[0], p[1] + y0, p[2]);
      } else put(a, i, (rnd() - 0.5) * 18, -2 + rnd() * 7, (rnd() - 0.5) * 12);
    }
    forms.push(move(a, 4)); }

  // 5 Farben: a torus with a swirl of dust (the colour orbs sit on it)
  { const a = new Float32Array(N * 3);
    for (let i = 0; i < N; i++) {
      if (i < N * 0.78) { const th = rnd() * 6.2832, ph = rnd() * 6.2832, R = 8, r = 0.5 + rnd() * 1.4; put(a, i, (R + r * Math.cos(ph)) * Math.cos(th), r * Math.sin(ph) * 0.8, (R + r * Math.cos(ph)) * Math.sin(th)); }
      else { const th = rnd() * 6.2832, R = 2 + rnd() * 12; put(a, i, Math.cos(th) * R, (rnd() - 0.5) * 3, Math.sin(th) * R); }
    }
    forms.push(move(a, 5)); }

  // 6 Alles rückgängig: a dial facing the camera (tick clusters, spiral arms, hub)
  { const a = new Float32Array(N * 3);
    for (let i = 0; i < N; i++) {
      const u = rnd();
      if (u < 0.3) { const t = ((rnd() * 96) | 0) / 96 * 6.2832, r = 7.4 + rnd() * (((i % 8) === 0) ? 1.6 : 0.8); put(a, i, Math.cos(t) * r, Math.sin(t) * r, (rnd() - 0.5) * 0.4); }
      else if (u < 0.8) { const arm = (rnd() * 3) | 0, t = rnd(), r = 1 + t * 6.2, ang = arm * 2.0944 + t * 5.2 ; put(a, i, Math.cos(ang) * r + gauss() * 0.25, Math.sin(ang) * r + gauss() * 0.25, gauss() * 0.4); }
      else { const t = rnd() * 6.2832, r = Math.sqrt(rnd()) * 1.4; put(a, i, Math.cos(t) * r, Math.sin(t) * r, gauss() * 0.5); }
    }
    forms.push(move(a, 6)); }

  // 7 Download: a dense core with wisps
  { const a = new Float32Array(N * 3);
    for (let i = 0; i < N; i++) {
      const y = 1 - rnd() * 2, r = Math.sqrt(1 - y * y), th = rnd() * 6.2832;
      const R = i < N * 0.55 ? 1.2 + Math.pow(rnd(), 1.6) * 2.4 : 3.5 + Math.pow(rnd(), 0.7) * 6.5;
      put(a, i, Math.cos(th) * r * R, y * R, Math.sin(th) * r * R);
    }
    forms.push(move(a, 7)); }
  return forms;
}

// ---------------------------------------------------------------- shaders
const HEIGHT = /* glsl */`
float ridgeH(float x, float z, float t, float sc){
  float h = 0.95*sin(x*0.42 + z*0.55 + t*0.7) + 0.5*sin(x*1.5 - t*1.1 + z*1.1) + 0.18*sin(x*3.1 + z*2.3 + t*1.9);
  float spk = pow(max(0.0, sin(x*0.62 + 1.3 + floor(t*0.25)*2.1)), 14.0) * 3.4 * (0.55 + 0.45*sin(z*0.7 + 2.0));
  float s = (sc - 0.5) * 32.0;
  float sc2 = 4.3 * exp(-pow((x - s) * 0.34, 2.0)) * (0.5 + 0.5*sin(z*0.9 + 1.0));
  return h + spk + sc2 - 1.4;
}`;

function makeParticleMaterial(mobile) {
  return new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
    uniforms: {
      uTime: { value: 0 }, uMix: { value: 0 }, uPx: { value: 1 }, uSize: { value: 1 }, uOpacity: { value: 1 },
      uFormA: { value: 0 }, uFormB: { value: 1 }, uCenA: { value: new THREE.Vector3() }, uCenB: { value: new THREE.Vector3(0, 0, -DZ) },
      uCharge: { value: 0 }, uScrub: { value: 0.5 }, uRewind: { value: 0 }, uLight: { value: 0 },
      uColor: { value: new THREE.Color(1, 0.35, 0.12) }, uColor2: { value: new THREE.Color(1, 0.65, 0.23) }, uBone: { value: new THREE.Color(0.9, 0.9, 0.88) },
    },
    vertexShader: /* glsl */`
      uniform float uTime, uMix, uPx, uSize, uFormA, uFormB, uCharge, uScrub, uRewind, uLight;
      uniform vec3 uCenA, uCenB, uColor, uColor2, uBone;
      attribute vec3 aTo; attribute vec4 aR; varying vec3 vC; varying float vAlpha;
      ${HEIGHT}
      mat2 rot(float a){ float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
      vec3 dyn(vec3 p, vec3 cen, float form, float t, float rn, out float glow){
        vec3 l = p - cen; glow = 0.0;
        if (form < 0.5) { l.x += sin(t*0.2 + rn*6.283)*0.9; l.y += cos(t*0.17 + rn*9.0)*0.9; }
        else if (form < 1.5) { l.xz = rot(t*0.12) * l.xz; l *= 1.0 + 0.025*sin(t*1.3 + rn*30.0); }
        else if (form < 2.5) { l.y = ridgeH(l.x, l.z, t, uScrub) + (rn - 0.5)*0.12; }
        else if (form < 3.5) { float th = atan(l.z, l.x); float d = mod(t*0.9 - th, 6.2832); glow = exp(-d*2.2); l.y += glow*0.45; }
        else if (form < 4.5) { l.y += sin(t*0.8 + rn*20.0)*0.07; }
        else if (form < 5.5) { l.xz = rot(t*0.15) * l.xz; l.y += sin(t*0.9 + l.x*0.4)*0.22; }
        else if (form < 6.5) { l.xy = rot(-t*(0.28 + uRewind*5.0)) * l.xy; glow = uRewind*0.6; }
        else { l *= 1.0 - uCharge*0.72; l += vec3(sin(rn*91.0 + t*30.0), cos(rn*57.0 + t*27.0), sin(rn*33.0 + t*23.0)) * uCharge * 0.2; l.xz = rot(t*0.1) * l.xz; glow = uCharge; }
        return cen + l;
      }
      void main(){
        float gA, gB;
        vec3 pa = dyn(position, uCenA, uFormA, uTime, aR.z, gA);
        vec3 pb = dyn(aTo, uCenB, uFormB, uTime, aR.z, gB);
        float e = smoothstep(0.0, 1.0, clamp(uMix*1.4 - aR.w*0.4, 0.0, 1.0));
        vec3 p = mix(pa, pb, e);
        p += vec3(sin(aR.z*40.0 + uTime*0.5), cos(aR.z*31.0), sin(aR.z*17.0)) * 6.0 * e * (1.0 - e);
        float glow = mix(gA, gB, e);
        vec4 mv = modelViewMatrix * vec4(p, 1.0); float d = max(-mv.z, 0.5);
        gl_Position = projectionMatrix * mv;
        gl_PointSize = clamp(aR.x * uSize * uPx * 46.0 * (1.0 + glow*0.9) / d, 1.0, 9.0 * uPx);
        float tw = 0.7 + 0.3*sin(uTime*(0.7 + aR.z*2.0) + aR.z*40.0);
        vAlpha = aR.y * tw * (0.55 + glow*1.3) * smoothstep(520.0, 90.0, d) * smoothstep(1.0, 6.0, d) * (1.0 + uLight*0.5);
        vec3 base = mix(uColor, uColor2, fract(aR.z*7.0)*0.8);
        vC = mix(base, uBone, step(0.88, aR.z)*0.8*(1.0 - uLight) + glow*0.35);
      }`,
    fragmentShader: /* glsl */`
      uniform float uOpacity; varying vec3 vC; varying float vAlpha;
      void main(){ float r = length(gl_PointCoord - 0.5)*2.0; float a = clamp(1.0 - r, 0.0, 1.0); a *= a; gl_FragColor = vec4(vC, a*vAlpha*uOpacity); }`,
  });
}

function makeLineMaterial(color, opacity = 1) {
  return new THREE.LineBasicMaterial({ color, transparent: true, opacity, depthWrite: false, blending: THREE.AdditiveBlending });
}
function segs(pairs) {                 // [[x1,y1,z1,x2,y2,z2], ...] -> LineSegments geometry
  const pos = new Float32Array(pairs.length * 6);
  pairs.forEach((p, i) => pos.set(p, i * 6));
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); return g;
}
function circle(r, n, y = 0, plane = 'xz') {
  const out = [];
  for (let i = 0; i < n; i++) {
    const a0 = (i / n) * 6.2832, a1 = ((i + 1) / n) * 6.2832, c0 = Math.cos(a0) * r, s0 = Math.sin(a0) * r, c1 = Math.cos(a1) * r, s1 = Math.sin(a1) * r;
    out.push(plane === 'xz' ? [c0, y, s0, c1, y, s1] : [c0, s0, y, c1, s1, y]);
  }
  return out;
}

// ---------------------------------------------------------------- the wordmark
function parseWordmark(svgText) {
  const out = [];
  for (const m of svgText.matchAll(/<path fill="(#[0-9A-Fa-f]{6})" d="([^"]+)"/g)) {
    for (const sub of m[2].split('M').filter(Boolean)) {
      const pts = [...sub.matchAll(/(-?[\d.]+)[ ,](-?[\d.]+)/g)].map((q) => [+q[1], +q[2]]);
      if (pts.length >= 3) out.push({ fill: m[1].toUpperCase(), pts });
    }
  }
  return out;
}
function buildWordmark(parts, colors) {
  const group = new THREE.Group();
  const boneMat = new THREE.MeshStandardMaterial({ color: colors.fg.clone().multiplyScalar(1.05), roughness: 0.78, metalness: 0.0, transparent: true, emissive: colors.fg.clone(), emissiveIntensity: 0.3 });
  const footMat = new THREE.MeshStandardMaterial({ color: colors.accent.clone(), roughness: 0.45, metalness: 0.0, emissive: colors.accent.clone(), emissiveIntensity: 0, transparent: true });
  const pieces = [];
  for (const part of parts) {
    const shape = new THREE.Shape();
    part.pts.forEach(([x, y], i) => { const X = (x - SVG_W / 2) * WS, Y = (50 - y) * WS; if (i === 0) shape.moveTo(X, Y); else shape.lineTo(X, Y); });
    const geo = new THREE.ExtrudeGeometry(shape, { depth: 2.6, bevelEnabled: true, bevelThickness: 0.06, bevelSize: 0.05, bevelSegments: 1, curveSegments: 1 });
    geo.translate(0, 0, -1.3);
    const isFoot = part.fill === '#FF5A1F';
    const upper = Math.max(...part.pts.map((p) => p[1])) <= 44.5;
    const mesh = new THREE.Mesh(geo, isFoot ? footMat : boneMat);
    const cx = part.pts.reduce((a, p) => a + p[0], 0) / part.pts.length;
    mesh.userData = { upper, foot: isFoot, seed: rnd(), cx: (cx - SVG_W / 2) * WS };
    group.add(mesh); pieces.push(mesh);
  }
  return { group, pieces, boneMat, footMat };
}

// ---------------------------------------------------------------- the scene
export async function createScene({ canvas, mobile, themes = [], still = false }) {
  // The page colours are sRGB numbers and every shader here writes them as they are: no colour conversion anywhere,
  // so the accent on the canvas is exactly the accent of the page (the lit letters are tuned by eye instead).
  THREE.ColorManagement.enabled = false;
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: !mobile, alpha: false, powerPreference: 'high-performance', preserveDrawingBuffer: still });
  renderer.outputColorSpace = THREE.LinearSRGBColorSpace;
  const colors = readColors();
  const target = { accent: colors.accent.clone(), accent2: colors.accent2.clone(), ink: colors.ink.clone(), bone: colors.bone.clone(), fg: colors.fg.clone(), light: colors.light ? 1 : 0, k: 1 };
  renderer.setClearColor(colors.ink, 1);
  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(36, 1, 0.08, 1200);
  scene.add(camera);
  const stats = { bursts: 0, shocks: 0, charges: 0, blocks: 0, pair: [0, 1], f: 0, tilt: 0, quality: 1 };

  // lights (the wordmark and nothing else is lit)
  scene.add(new THREE.AmbientLight(0xffffff, 0.62));
  const key = new THREE.DirectionalLight(0xffffff, 0.7); key.position.set(-14, 18, 26); scene.add(key);
  const rim = new THREE.DirectionalLight(0x9fb4ff, 0.7); rim.position.set(18, -6, -16); scene.add(rim);
  const cutLight = new THREE.PointLight(0xff5a1f, 0, 60, 1.4); cutLight.position.set(0, 0.2, 5.5); scene.add(cutLight);
  const cutLight2 = new THREE.PointLight(0xff5a1f, 0, 30, 1.5); cutLight2.position.set(0, 0.2, 0); scene.add(cutLight2);

  // ---- wordmark
  let word = null; const wordGroup = new THREE.Group(); scene.add(wordGroup);
  try {
    const svg = await (await fetch(new URL('../../../brand-v2/wordmark.svg', import.meta.url))).text();
    word = buildWordmark(parseWordmark(svg), colors); wordGroup.add(word.group);
  } catch (e) { console.warn('VELOX scene: wordmark not available', e); }

  const glowMat = new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
    uniforms: { uColor: { value: colors.accent.clone() }, uColor2: { value: colors.accent2.clone() }, uI: { value: 0 } },
    vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = projectionMatrix*modelViewMatrix*vec4(position,1.0); }',
    fragmentShader: 'varying vec2 vUv; uniform vec3 uColor, uColor2; uniform float uI; void main(){ float x = abs(vUv.x-0.5)*2.0; float y = abs(vUv.y-0.5)*2.0; float core = pow(max(0.0,1.0-y),5.0); float halo = pow(max(0.0,1.0-y),1.6)*0.22; float ends = smoothstep(1.0,0.55,x); vec3 c = mix(uColor, uColor2, core*0.3); gl_FragColor = vec4(c*(core*1.4+halo)*ends*uI, 1.0); }',
  });
  const glow = new THREE.Mesh(new THREE.PlaneGeometry(SVG_W * WS + 14, 3.6), glowMat); glow.position.set(0, 0.22, -1.2); wordGroup.add(glow);

  // strike sparks (the ignition, one-shot, shader driven)
  const SP = mobile ? 360 : 900, spPos = new Float32Array(SP * 3), spVel = new Float32Array(SP * 4), spA = new Float32Array(SP * 4);
  for (let i = 0; i < SP; i++) {
    const burst = i < SP * 0.7;
    spPos.set([(rnd() - 0.5) * SVG_W * WS * 0.96, 0.2, (rnd() - 0.5) * 4], i * 3);
    const a = rnd() * 6.2832, sp = burst ? 8 + rnd() * 26 : 2 + rnd() * 6;
    spVel.set([Math.cos(a) * sp * 1.4, (rnd() - 0.35) * sp * 0.8, Math.sin(a) * sp * 0.6, burst ? 0 : 1], i * 4);
    spA.set([1.1 + rnd() * 1.8, 0.4 + rnd() * 0.6, rnd(), burst ? rnd() * 0.12 : rnd() * 7], i * 4);
  }
  const sparkMat = new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
    uniforms: { uTime: { value: 0 }, uStrike: { value: 99 }, uPx: { value: 1 }, uColor: { value: colors.accent.clone() }, uColor2: { value: colors.accent2.clone() } },
    vertexShader: /* glsl */`
      uniform float uTime, uStrike, uPx; uniform vec3 uColor, uColor2; attribute vec4 aV; attribute vec4 aA; varying vec3 vC; varying float vAlpha;
      void main(){
        float life = 0.9 + aA.z*1.6; float age = uTime - uStrike - aA.w;
        if (aV.w > 0.5) { float cyc = life + 1.4; age = mod(uTime - uStrike - aA.w, cyc); if (uTime - uStrike < aA.w) age = -1.0; }
        float k = 2.2; float f = (1.0 - exp(-k*max(age,0.0)))/k;
        vec3 p = position + aV.xyz * f; p.y -= 0.35*age*age;
        float on = step(0.0, age) * step(age, life); float a = 1.0 - age/life;
        vAlpha = on * a * a * aA.y; vC = mix(uColor2*1.4, uColor, clamp(age/life*1.6,0.0,1.0));
        vec4 mv = modelViewMatrix*vec4(p,1.0); gl_Position = projectionMatrix*mv;
        gl_PointSize = clamp(aA.x * uPx * 34.0 / max(-mv.z,1.0), 1.0, 7.0*uPx);
      }`,
    fragmentShader: 'varying vec3 vC; varying float vAlpha; void main(){ float r = length(gl_PointCoord-0.5)*2.0; float a = clamp(1.0-r,0.0,1.0); gl_FragColor = vec4(vC, a*a*vAlpha); }',
  });
  const sg = new THREE.BufferGeometry();
  sg.setAttribute('position', new THREE.BufferAttribute(spPos, 3)); sg.setAttribute('aV', new THREE.BufferAttribute(spVel, 4)); sg.setAttribute('aA', new THREE.BufferAttribute(spA, 4));
  const sparks = new THREE.Points(sg, sparkMat); sparks.frustumCulled = false; wordGroup.add(sparks);

  // ---- tap sparks: a pool the taps write into (world space, ring buffer)
  const BP = mobile ? 320 : 640, bPos = new Float32Array(BP * 3), bVel = new Float32Array(BP * 3), bT = new Float32Array(BP * 4);
  for (let i = 0; i < BP; i++) bT[i * 4] = -999;
  const burstMat = new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
    uniforms: { uTime: { value: 0 }, uPx: { value: 1 }, uColor: { value: colors.accent.clone() }, uColor2: { value: colors.accent2.clone() } },
    vertexShader: /* glsl */`
      uniform float uTime, uPx; uniform vec3 uColor, uColor2; attribute vec3 aVel; attribute vec4 aT; varying vec3 vC; varying float vAlpha;
      void main(){
        float age = uTime - aT.x; float on = step(0.0, age) * step(age, aT.y);
        float f = (1.0 - exp(-2.4*max(age,0.0)))/2.4; vec3 p = position + aVel * f; p.y -= 0.12*age*age*aT.w;
        float a = 1.0 - clamp(age/aT.y, 0.0, 1.0); vAlpha = on*a*a; vC = mix(uColor2*1.3, uColor, clamp(age/aT.y*1.5, 0.0, 1.0));
        vec4 mv = modelViewMatrix*vec4(p,1.0); gl_Position = projectionMatrix*mv;
        gl_PointSize = clamp(aT.z * uPx * 46.0 / max(-mv.z,1.0), 1.0, 11.0*uPx);
      }`,
    fragmentShader: 'varying vec3 vC; varying float vAlpha; void main(){ float r = length(gl_PointCoord-0.5)*2.0; float a = clamp(1.0-r,0.0,1.0); gl_FragColor = vec4(vC, a*a*vAlpha); }',
  });
  const bg = new THREE.BufferGeometry();
  bg.setAttribute('position', new THREE.BufferAttribute(bPos, 3)); bg.setAttribute('aVel', new THREE.BufferAttribute(bVel, 3)); bg.setAttribute('aT', new THREE.BufferAttribute(bT, 4));
  const burstPts = new THREE.Points(bg, burstMat); burstPts.frustumCulled = false; scene.add(burstPts);
  let bCur = 0, clockNow = 0;
  function spawn(origin, n, speed, size, life) {
    for (let j = 0; j < n; j++) {
      const i = bCur; bCur = (bCur + 1) % BP;
      const a = rnd() * 6.2832, b = Math.acos(2 * rnd() - 1), sp = speed * (0.25 + rnd() * 0.9);
      bPos.set([origin.x, origin.y, origin.z], i * 3);
      bVel.set([Math.sin(b) * Math.cos(a) * sp, Math.sin(b) * Math.sin(a) * sp, Math.cos(b) * sp * 0.5], i * 3);
      bT.set([clockNow, life * (0.6 + rnd() * 0.6), size * (0.6 + rnd() * 0.9), 0.5 + rnd()], i * 4);
    }
    bg.attributes.position.needsUpdate = bg.attributes.aVel.needsUpdate = bg.attributes.aT.needsUpdate = true;
  }

  // ---- shock rings (a pool of camera-facing planes)
  const ringShader = () => new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide,
    uniforms: { uColor: { value: colors.accent.clone() }, uP: { value: 2 }, uA: { value: 1 } },
    vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = projectionMatrix*modelViewMatrix*vec4(position,1.0); }',
    fragmentShader: 'varying vec2 vUv; uniform vec3 uColor; uniform float uP, uA; void main(){ float r = length(vUv-0.5)*2.0; float w = smoothstep(0.05,0.0,abs(r-uP)); gl_FragColor = vec4(uColor, w*(1.0-uP)*0.7*uA); }',
  });
  const rings = [];
  for (let i = 0; i < 4; i++) { const m = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), ringShader()); m.visible = false; scene.add(m); rings.push({ m, t0: -99, dur: 1, size: 1 }); }
  let ringCur = 0;
  // the strike ring of the ignition (in the wordmark group)
  const strikeRing = new THREE.Mesh(new THREE.PlaneGeometry(90, 90), ringShader()); strikeRing.position.set(0, 0.2, 0.5); wordGroup.add(strikeRing);
  const haloMat = new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
    uniforms: { uOpacity: { value: 0.1 }, uPx: { value: 1 }, uColor: { value: colors.accent.clone() } },
    vertexShader: 'uniform float uPx; void main(){ vec4 mv = modelViewMatrix*vec4(position,1.0); gl_Position = projectionMatrix*mv; gl_PointSize = clamp(210.0*uPx*46.0/max(-mv.z,1.0)*0.12, 1.0, 1200.0); }',
    fragmentShader: 'uniform float uOpacity; uniform vec3 uColor; void main(){ float r = length(gl_PointCoord-0.5)*2.0; float a = clamp(1.0-r,0.0,1.0); gl_FragColor = vec4(uColor, a*a*uOpacity*0.5); }',
  });
  const haloPlaneMat = new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
    uniforms: { uOpacity: { value: 0.1 }, uColor: { value: colors.accent.clone() } },
    vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = projectionMatrix*modelViewMatrix*vec4(position,1.0); }',
    fragmentShader: 'varying vec2 vUv; uniform float uOpacity; uniform vec3 uColor; void main(){ vec2 q = (vUv-0.5)*2.0; float r = length(q*vec2(1.0,1.5)); float a = pow(max(0.0,1.0-r),2.4); gl_FragColor = vec4(uColor, a*uOpacity*0.35); }',
  });
  const halo = new THREE.Mesh(new THREE.PlaneGeometry(SVG_W * WS * 1.5, 22), haloPlaneMat); halo.position.set(0, 0.2, -2.4); wordGroup.add(halo);

  // ---- ambient dust (always around the camera: depth, parallax, speed)
  const DUST = mobile ? 1800 : 4200, DEPTH = 300;
  const dPos = new Float32Array(DUST * 3), dA = new Float32Array(DUST * 4);
  for (let i = 0; i < DUST; i++) { dPos.set([(rnd() - 0.5) * 110, (rnd() - 0.5) * 60, rnd() * DEPTH], i * 3); dA.set([0.7 + rnd() * 1.2, 0.3 + rnd() * 0.5, rnd(), 0], i * 4); }
  const dustMat = new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
    uniforms: { uTime: { value: 0 }, uCamZ: { value: 0 }, uDepth: { value: DEPTH }, uSpeed: { value: 0 }, uPx: { value: 1 }, uOpacity: { value: 0 }, uLight: { value: 0 }, uColor: { value: colors.accent.clone() }, uBone: { value: colors.bone.clone() } },
    vertexShader: /* glsl */`
      uniform float uTime, uCamZ, uDepth, uSpeed, uPx, uLight; uniform vec3 uColor, uBone; attribute vec4 aA; varying vec3 vC; varying float vAlpha;
      void main(){
        vec3 p = position; p.z = uCamZ - mod(position.z - uCamZ, uDepth);
        p.x += sin(uTime*0.13 + aA.z*6.28)*0.7; p.y += cos(uTime*0.11 + aA.z*9.0)*0.7;
        float dz = uCamZ - p.z; float al = smoothstep(uDepth, uDepth*0.35, dz) * smoothstep(1.0, 9.0, dz);
        vec4 mv = modelViewMatrix*vec4(p,1.0); gl_Position = projectionMatrix*mv;
        gl_PointSize = clamp(aA.x*(1.0 + uSpeed*0.8)*uPx*46.0/max(-mv.z,0.5), 1.0, 8.0*uPx);
        vAlpha = al*aA.y*(0.7 + 0.3*sin(uTime*(0.7+aA.z*2.0) + aA.z*40.0))*(1.0 + uLight*0.6);
        vC = mix(uBone*0.9, uColor, step(0.86, aA.z));
      }`,
    fragmentShader: 'uniform float uOpacity; varying vec3 vC; varying float vAlpha; void main(){ float r = length(gl_PointCoord-0.5)*2.0; float a = clamp(1.0-r,0.0,1.0); a*=a; gl_FragColor = vec4(vC, a*vAlpha*uOpacity); }',
  });
  const dustGeo = new THREE.BufferGeometry(); dustGeo.setAttribute('position', new THREE.BufferAttribute(dPos, 3)); dustGeo.setAttribute('aA', new THREE.BufferAttribute(dA, 4));
  const dust = new THREE.Points(dustGeo, dustMat); dust.frustumCulled = false; scene.add(dust);

  // ---- the morphing particle world
  const N = mobile ? 3600 : 8000, forms = makeForms(N, mobile);
  const pGeo = new THREE.BufferGeometry();
  const fromArr = new Float32Array(forms[0]), toArr = new Float32Array(forms[1]), aR = new Float32Array(N * 4);
  for (let i = 0; i < N; i++) aR.set([1.0 + rnd() * 1.7, 0.4 + rnd() * 0.6, rnd(), rnd()], i * 4);
  pGeo.setAttribute('position', new THREE.BufferAttribute(fromArr, 3)); pGeo.setAttribute('aTo', new THREE.BufferAttribute(toArr, 3)); pGeo.setAttribute('aR', new THREE.BufferAttribute(aR, 4));
  const pMat = makeParticleMaterial(mobile);
  const world = new THREE.Points(pGeo, pMat); world.frustumCulled = false; scene.add(world);
  let pairA = 0;
  function setPair(a) {
    if (a === pairA && stats.pair[0] === a) return;
    pairA = a; fromArr.set(forms[a]); toArr.set(forms[Math.min(a + 1, NCH - 1)]);
    pGeo.attributes.position.needsUpdate = true; pGeo.attributes.aTo.needsUpdate = true;
    pMat.uniforms.uFormA.value = a; pMat.uniforms.uFormB.value = Math.min(a + 1, NCH - 1);
    pMat.uniforms.uCenA.value.copy(station(a)); pMat.uniforms.uCenB.value.copy(station(Math.min(a + 1, NCH - 1)));
    stats.pair = [a, Math.min(a + 1, NCH - 1)];
  }

  // ---- crisp pieces per chapter (everything is positioned at its station)
  const lineMats = [], fillMats = [], extras = [];
  const addLines = (pairs, op = 1) => { const m = makeLineMaterial(colors.accent.clone(), op); m.userData.base = op; lineMats.push(m); return new THREE.LineSegments(segs(pairs), m); };
  const groupAt = (k) => { const g = new THREE.Group(); g.position.copy(station(k)); g.visible = false; scene.add(g); return g; };

  // 1: the network lines
  const net = groupAt(1);
  { const nodes = forms.nodes, pairs = [];
    nodes.forEach((p, i) => { nodes.map((q, j) => [j, Math.hypot(p[0] - q[0], p[1] - q[1], p[2] - q[2])]).filter((x) => x[0] !== i).sort((a, b) => a[1] - b[1]).slice(0, 3).forEach(([j]) => pairs.push([...p, ...nodes[j]])); });
    net.add(addLines(pairs, 0.4)); }
  // 2: the ridge rows (shader: same height function as the particles)
  const ridge = groupAt(2);
  const ridgeMat = new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
    uniforms: { uTime: { value: 0 }, uScrub: { value: 0.5 }, uOpacity: { value: 0 }, uColor: { value: colors.accent.clone() } },
    vertexShader: `uniform float uTime, uScrub; varying float vK; ${HEIGHT} void main(){ vec3 p = position; vK = p.z; p.y = ridgeH(p.x, p.z, uTime, uScrub); gl_Position = projectionMatrix*modelViewMatrix*vec4(p,1.0); }`,
    fragmentShader: 'uniform float uOpacity; uniform vec3 uColor; varying float vK; void main(){ gl_FragColor = vec4(uColor, uOpacity*(0.25 + 0.5*smoothstep(10.0,-10.0,vK))); }',
  });
  { const pairs = [], rows = mobile ? 14 : 22, cols = 90;
    for (let r = 0; r < rows; r++) { const z = (r / (rows - 1) - 0.5) * 20; for (let c = 0; c < cols - 1; c++) pairs.push([(c / (cols - 1) - 0.5) * 32, 0, z, ((c + 1) / (cols - 1) - 0.5) * 32, 0, z]); }
    ridge.add(new THREE.LineSegments(segs(pairs), ridgeMat)); }
  // 3: the radar rings and the sweep
  const radar = groupAt(3);
  { const pairs = []; [2, 3.6, 5.2, 6.8, 8.4, 10].forEach((r) => pairs.push(...circle(r, 96))); for (let i = 0; i < 4; i++) { const a = i / 4 * 6.2832; pairs.push([Math.cos(a) * 2, 0, Math.sin(a) * 2, Math.cos(a) * 10, 0, Math.sin(a) * 10]); }
    radar.add(addLines(pairs, 0.42)); }
  const sweep = addLines([[0, 0, 0, 10.2, 0, 0], [0, 0, 0, 10.2 * Math.cos(0.12), 0, 10.2 * Math.sin(0.12)], [0, 0, 0, 10.2 * Math.cos(0.24), 0, 10.2 * Math.sin(0.24)]], 1); radar.add(sweep);
  // 4: the slabs and the five module blocks
  const stack = groupAt(4);
  const SLOTS = [[-3.6, -2.1], [0, -2.1], [3.6, -2.1], [-1.8, 2.1], [1.8, 2.1]];
  const blocks = [];
  const boxPieces = (w, h, d) => {
    const geo = new THREE.BoxGeometry(w, h, d), edges = new THREE.LineSegments(new THREE.EdgesGeometry(geo), makeLineMaterial(colors.accent.clone(), 1));
    edges.material.userData.base = 1; lineMats.push(edges.material);
    const fill = new THREE.Mesh(geo, new THREE.MeshBasicMaterial({ color: colors.ink.clone(), transparent: true, opacity: 0.6, depthWrite: false })); fillMats.push(fill.material);
    const g = new THREE.Group(); g.add(fill, edges); return { g, edges, fill };
  };
  [[12.4, 0.7, 8.4, -3.35], [12, 0.7, 8, -2.6]].forEach(([w, h, d, y]) => { const b = boxPieces(w, h, d); b.g.position.set(0, y, 0); stack.add(b.g); });
  SLOTS.forEach(([x, z], i) => {
    const b = boxPieces(2.7, 1.3, 2.7); b.g.position.set(x, 9, z); b.g.visible = false; stack.add(b.g);
    blocks.push({ ...b, x, z, on: false, t: 1, landed: true, i });
  });
  const BLOCK_Y = -1.6;
  // 5: the colour orbs
  const orbit = groupAt(5), orbs = [];
  { orbit.add(addLines(circle(8, 160), 0.5));
    (themes.length ? themes : [{ accent: '#FF5A1F' }]).forEach((t) => {
      const col = new THREE.Color(t.accent || '#ffffff');
      const mesh = new THREE.Mesh(new THREE.IcosahedronGeometry(0.34, 2), new THREE.MeshBasicMaterial({ color: col }));
      const hMat = haloMat.clone(); hMat.uniforms = THREE.UniformsUtils.clone(haloMat.uniforms); hMat.uniforms.uColor.value = col.clone(); hMat.uniforms.uOpacity.value = 0.5;
      const hl = new THREE.Points(new THREE.BufferGeometry().setAttribute('position', new THREE.BufferAttribute(new Float32Array([0, 0, 0]), 3)), hMat); hl.frustumCulled = false;
      const g = new THREE.Group(); g.add(mesh, hl); orbit.add(g); orbs.push({ g, mesh, hMat });
    }); }
  // 6: the dial
  const dial = groupAt(6);
  { const pairs = [...circle(8.6, 160, 0, 'xy'), ...circle(7.2, 160, 0, 'xy'), ...circle(1.3, 48, 0, 'xy')];
    for (let i = 0; i < 96; i++) { const a = i / 96 * 6.2832, r0 = 8.6, r1 = i % 8 === 0 ? 9.8 : 9.2; pairs.push([Math.cos(a) * r0, Math.sin(a) * r0, 0, Math.cos(a) * r1, Math.sin(a) * r1, 0]); }
    dial.add(addLines(pairs, 0.55)); }
  const hand = addLines([[0, 0, 0, 7.6, 0, 0], [7.6, 0, 0, 6.5, 0.55, 0], [7.6, 0, 0, 6.5, -0.55, 0]], 1); dial.add(hand);
  // 7: the core pulses
  const core = groupAt(7);
  const pulses = [0, 1, 2].map(() => { const l = addLines(circle(1, 120), 0.8); core.add(l); return l; });
  extras.push(null, net, ridge, radar, stack, orbit, dial, core);

  // ---- colour sync (the page's variables -> uniforms, tweened)
  const cur = { accent: colors.accent.clone(), accent2: colors.accent2.clone(), ink: colors.ink.clone(), fg: colors.fg.clone(), bone: colors.bone.clone(), light: colors.light ? 1 : 0 };
  const lightSwitch = (light) => {
    const blend = light ? THREE.NormalBlending : THREE.AdditiveBlending;
    [pMat, dustMat, burstMat, sparkMat, haloMat, haloPlaneMat, ridgeMat, glowMat].forEach((m) => { m.blending = blend; m.needsUpdate = true; });
    lineMats.forEach((m) => { m.blending = blend; m.needsUpdate = true; });
  };
  function pushColors() {
    renderer.setClearColor(cur.ink, 1);
    pMat.uniforms.uColor.value.copy(cur.accent); pMat.uniforms.uColor2.value.copy(cur.accent2); pMat.uniforms.uBone.value.copy(cur.light > 0.5 ? cur.fg : cur.bone); pMat.uniforms.uLight.value = cur.light;
    dustMat.uniforms.uColor.value.copy(cur.accent); dustMat.uniforms.uBone.value.copy(cur.light > 0.5 ? cur.fg : cur.bone); dustMat.uniforms.uLight.value = cur.light;
    burstMat.uniforms.uColor.value.copy(cur.accent); burstMat.uniforms.uColor2.value.copy(cur.accent2);
    sparkMat.uniforms.uColor.value.copy(cur.accent); sparkMat.uniforms.uColor2.value.copy(cur.accent2);
    glowMat.uniforms.uColor.value.copy(cur.accent); glowMat.uniforms.uColor2.value.copy(cur.accent2);
    haloMat.uniforms.uColor.value.copy(cur.accent); haloPlaneMat.uniforms.uColor.value.copy(cur.accent); ridgeMat.uniforms.uColor.value.copy(cur.accent);
    rings.forEach((r) => r.m.material.uniforms.uColor.value.copy(cur.accent)); strikeRing.material.uniforms.uColor.value.copy(cur.accent);
    lineMats.forEach((m) => m.color.copy(cur.accent));
    const fill = cur.ink.clone().lerp(cur.light > 0.5 ? new THREE.Color(0, 0, 0) : cur.accent, cur.light > 0.5 ? 0.04 : 0.14); fillMats.forEach((m) => m.color.copy(fill));
    cutLight.color.copy(cur.accent); cutLight2.color.copy(cur.accent);
    if (word) { word.footMat.color.copy(cur.accent); word.footMat.emissive.copy(cur.accent); word.boneMat.color.copy(cur.fg).multiplyScalar(1.05); word.boneMat.emissive.copy(cur.fg); }
  }
  let lastLight = colors.light ? 1 : 0;
  if (lastLight) lightSwitch(true);
  pushColors();
  let tweening = false;
  function applyColors(instant) {
    const c = readColors();
    target.accent.copy(c.accent); target.accent2.copy(c.accent2); target.ink.copy(c.ink); target.bone.copy(c.bone); target.fg.copy(c.fg); target.light = c.light ? 1 : 0;
    if (target.light !== lastLight) { lastLight = target.light; lightSwitch(!!target.light); }
    if (instant) { cur.accent.copy(target.accent); cur.accent2.copy(target.accent2); cur.ink.copy(target.ink); cur.fg.copy(target.fg); cur.bone.copy(target.bone); cur.light = target.light; pushColors(); }
    else tweening = true;
  }

  // ---- size
  let W = 1, H = 1, dprCap = mobile ? 1.25 : 1.6, quality = 1, aspect = 1.7;
  function resize(w, h, dpr) {
    W = Math.max(1, w); H = Math.max(1, h); aspect = W / H;
    const px = Math.min(dpr || 1, dprCap) * quality;
    renderer.setPixelRatio(px); renderer.setSize(W, H, false);
    camera.aspect = aspect;
    [dustMat, pMat, burstMat, sparkMat, haloMat].forEach((m) => { if (m.uniforms.uPx) m.uniforms.uPx.value = px; });
    orbs.forEach((o) => { o.hMat.uniforms.uPx.value = px; });
    camera.updateProjectionMatrix();
  }

  // ---- camera path: one key per chapter (offset from its station, what it looks at, field of view)
  const portrait = () => aspect < 1;
  const dMul = () => (portrait() ? Math.min(2.1, 0.95 / aspect) : Math.max(1, 1.5 / aspect * 0.8 + 0.0));
  const dFit = () => { const fov = 36 * Math.PI / 180, wWorld = SVG_W * WS / (aspect >= 1.3 ? 0.56 : 0.9); return wWorld / (2 * Math.tan(fov / 2) * aspect); };
  const KEYS = [
    null,
    { off: [0, 1.5, 25], look: [0, 0, 0], fov: 38, roll: 0 },
    { off: [0, 4.5, 21], look: [0, -1, 0], fov: 38, roll: 0 },
    { off: [0, 16, 15], look: [0, 0, 0], fov: 38, roll: 0 },
    { off: [13, 8, 26], look: [0, -1.2, 0], fov: 38, roll: 0 },
    { off: [0, 6.5, 21], look: [0, 0, 0], fov: 38, roll: 0 },
    { off: [0, 0, 25], look: [0, 0, 0], fov: 38, roll: 0 },
    { off: [0, 0.5, 17], look: [0, 0, 0], fov: 38, roll: 0 },
  ];
  const v1 = new THREE.Vector3(), v2 = new THREE.Vector3(), v3 = new THREE.Vector3(), v4 = new THREE.Vector3(), vp = new THREE.Vector3(), vl = new THREE.Vector3();
  function keyPos(k, out, lookOut) {
    if (k === 0) { out.set(0, 0.2, dFit()); lookOut.set(0, 0.2, -30); return { fov: 36, roll: 0 }; }
    const K = KEYS[k], m = dMul(), st = station(k);
    out.set(K.off[0] * m, K.off[1] * (portrait() ? m * 0.8 : 1), K.off[2] * m).add(st);
    lookOut.set(...K.look).add(st);
    return { fov: K.fov, roll: K.roll };
  }
  let shakeAmp = 0, tilt = { x: 0, y: 0 }, camBase = new THREE.Vector3();
  function placeCamera(st) {
    const f = Math.max(0, Math.min(NCH - 1, st.f)), k = Math.min(NCH - 2, Math.floor(f)), a = f - k, swoop = Math.sin(a * Math.PI), dir = k % 2 ? -1 : 1;
    const A = keyPos(k, v1, v2), B = keyPos(k + 1, v3, v4);
    vp.copy(v1).lerp(v3, a); vl.copy(v2).lerp(v4, a);
    const fov = lerp(A.fov, B.fov, a) + swoop * 16;
    // the swoop: the camera leaves the straight line a little, banks, and the field of view opens
    vp.x += dir * swoop * 6; vp.y += swoop * 2.2;
    // idle: the hold drifts a little (time) and answers the scroll inside the chapter (hold 0..1) and the pointer
    const settled = Math.round(f), near = 1 - smooth(Math.abs(f - settled) * 3);
    const hold = (st.hold == null ? 0.5 : st.hold) - 0.5, tm = st.time;
    if (settled > 0) {
      const c = station(settled); const yaw = (hold * 0.5 + Math.sin(tm * 0.16) * 0.06 + (st.px || 0) * 0.07) * near;
      vp.sub(c); const cs = Math.cos(yaw), sn = Math.sin(yaw); const x = vp.x * cs + vp.z * sn, z = -vp.x * sn + vp.z * cs; vp.x = x; vp.z = z; vp.y += (st.py || 0) * -0.8 * near + hold * 1.4 * near; vp.add(c);
    } else {
      vp.x += (st.px || 0) * 1.2 * (1 - smooth(f * 2)); vp.y += (st.py || 0) * 0.8 * (1 - smooth(f * 2));
      vp.z -= (hold + 0.5) * dFit() * 0.12 * (1 - smooth(f * 3));        // slow push-in while the first chapter holds
    }
    if (st.shake) vp.add(v3.set((rnd() - 0.5) * st.shake, (rnd() - 0.5) * st.shake, 0));
    camera.position.copy(vp); camera.up.set(0, 1, 0); camera.lookAt(vl);
    camera.rotateZ(dir * swoop * 0.12 + lerp(A.roll, B.roll, a));
    if (Math.abs(camera.fov - fov) > 0.01) camera.fov = fov;
    const sx = st.shiftX || 0, sy = st.shiftY || 0;
    camera.setViewOffset(W, H, -sx * W, sy * H, W, H);
    camera.updateProjectionMatrix();
    return vp.z;
  }

  // ---- taps: the world point under a screen point (on the plane through what the camera looks at)
  const ray = new THREE.Vector3(), tmpW = new THREE.Vector3();
  function worldAt(nx, ny) {
    const D = camera.position.distanceTo(focusPoint);
    ray.set(nx, ny, 0.5).unproject(camera).sub(camera.position).normalize();
    return { p: tmpW.copy(camera.position).addScaledVector(ray, D).clone(), D };
  }
  const focusPoint = new THREE.Vector3();
  function burst(nx, ny, strength = 1) {
    const { p, D } = worldAt(nx, ny), s = D / 24;
    spawn(p, Math.round((mobile ? 46 : 80) * strength), 9 * s * (0.8 + strength * 0.5), 1.7 * s, 1.1 + strength * 0.5);
    stats.bursts++;
    return p;
  }
  function shock(nx, ny, strength = 1) {
    const { p, D } = worldAt(nx, ny), r = rings[ringCur]; ringCur = (ringCur + 1) % rings.length;
    r.m.position.copy(p); r.t0 = clockNow; r.dur = 0.9 + strength * 0.5; r.size = D * (0.55 + strength * 0.5); r.m.scale.setScalar(r.size); r.m.visible = true; r.m.material.uniforms.uA.value = 1;
    stats.shocks++;
    return p;
  }
  function kick(a) { shakeAmp = Math.max(shakeAmp, a); }

  // ---- stack: blocks drop onto the base (set from the page)
  function setBlock(i, on) {
    const b = blocks[i]; if (!b || b.on === on) return;
    b.on = on; b.t = 0; b.landed = false; b.g.visible = true;
    stats.blocks = blocks.filter((x) => x.on).length;
  }

  // ---- ignition clock + frame
  let igStart = null, igTime = 0, strikeAt = 1.55, pulseT = -99;
  function ignite(now) { igStart = now; igTime = 0; }
  function pulse(power = 1) { pulseT = clockNow; kick(0.5 * power); stats.charges++; }
  const frameTimes = [], dummy = new THREE.Vector3();
  let lastNow = 0;

  function frame(st) {
    const now = st.now / 1000, time = now, dt = Math.min(0.1, st.dt / 1000 || 0.016);
    clockNow = now; lastNow = now;
    if (igStart === null) igStart = now - (st.still ? 99 : 0);
    igTime = st.igOverride != null ? st.igOverride : now - igStart;
    const ig = igTime, f = st.f, ex = st.extra || {};
    stats.f = f;
    if (tweening) {
      const k = 1 - Math.exp(-dt * 5.5);
      cur.accent.lerp(target.accent, k); cur.accent2.lerp(target.accent2, k); cur.ink.lerp(target.ink, k); cur.fg.lerp(target.fg, k); cur.bone.lerp(target.bone, k); cur.light = target.light;
      pushColors();
      if (cdist(cur.accent, target.accent) < 0.004 && cdist(cur.ink, target.ink) < 0.004) { cur.accent.copy(target.accent); cur.accent2.copy(target.accent2); cur.ink.copy(target.ink); cur.fg.copy(target.fg); cur.bone.copy(target.bone); pushColors(); tweening = false; }
    }

    // ---- the wordmark: assembles (ignition), opens when the film leaves chapter 1, answers drag / hold
    const strikeP = ig - strikeAt;
    const open = smooth(f / 0.5), gone = f > 0.92;
    const charge = st.charge || 0, flashP = clockNow - pulseT, pf = flashP < 2 ? Math.exp(-flashP * 3.2) : 0;
    if (word) {
      const prog = ig < 0.4 ? 0 : easeSnap((ig - 0.35) / (strikeAt - 0.35));
      const spring = strikeP > 0 ? Math.exp(-strikeP * 7) * Math.cos(strikeP * 26) * 0.6 : 0;
      const alpha = clamp01((ig - 0.15) / 0.7) * (1 - smooth((f - 0.55) / 0.35));
      word.boneMat.opacity = alpha; word.footMat.opacity = alpha;
      for (const m of word.pieces) {
        const u = m.userData, dr = u.upper ? 1 : -1, fa = 1 - prog;
        const jx = charge * (rnd() - 0.5) * 0.35, jy = charge * (rnd() - 0.5) * 0.35;
        m.position.set(dr * (30 + u.seed * 14) * fa + dr * spring * 1.6 + (u.cx > 0 ? 1 : -1) * open * 26 + jx, dr * (9 + u.seed * 6) * fa + dr * open * (14 + u.seed * 6) + jy, (6 + u.seed * 10) * fa - open * 10 + pf * dr * 0.5);
        m.rotation.set(dr * fa * 0.9 * (u.seed - 0.3), 0, dr * fa * 0.6 + dr * open * 0.5 * (u.seed - 0.4));
        if (u.foot) word.footMat.emissiveIntensity = strikeP < 0 ? 0.04 : 0.5 + 0.9 * Math.exp(-strikeP * 2.2) + 0.1 * Math.sin(time * 2.4) + charge * 1.2 + pf * 1.5;
      }
      const flash = strikeP > 0 ? Math.exp(-strikeP * 3.2) : 0;
      glow.scale.set(1 + open * 1.5, 1 + open * 5 + charge * 0.6, 1);
      glowMat.uniforms.uI.value = (strikeP < 0 ? clamp01((ig - 0.9) / 0.65) * 0.22 : (0.62 + 1.2 * flash + 0.08 * Math.sin(time * 1.7) + charge * 1.0 + pf * 1.4) * (1 + open * 0.3)) * (1 - smooth((f - 0.7) / 0.2));
      cutLight.intensity = strikeP < 0 ? 0 : 300 * (0.35 + 1.4 * flash + charge * 0.8 + pf) * (1 - smooth((f - 0.7) / 0.2)); cutLight2.intensity = strikeP < 0 ? 0 : 110 * (0.4 + flash + charge * 0.5 + pf);
      haloPlaneMat.uniforms.uOpacity.value = (strikeP < 0 ? 0.1 : 0.55 + 1.5 * flash + charge * 1.2 + pf * 1.5) * (1 - smooth((f - 0.7) / 0.2));
      strikeRing.material.uniforms.uP.value = strikeP > 0 ? clamp01(strikeP / 1.1) : 1.2;
      sparkMat.uniforms.uStrike.value = strikeAt; sparkMat.uniforms.uTime.value = ig;
      // drag tilt (springs back), mouse parallax
      const tx = (st.drag ? st.drag.x : 0) * 0.7 + (st.px || 0) * 0.05, ty = (st.drag ? st.drag.y : 0) * 0.45 + (st.py || 0) * 0.03;
      tilt.y += (tx - tilt.y) * (1 - Math.exp(-dt * (st.drag && st.drag.on ? 14 : 5))); tilt.x += (ty - tilt.x) * (1 - Math.exp(-dt * (st.drag && st.drag.on ? 14 : 5)));
      wordGroup.rotation.y = tilt.y; wordGroup.rotation.x = -tilt.x; stats.tilt = tilt.y;
      wordGroup.visible = !gone;
      let sh = strikeP > 0 && strikeP < 0.7 ? Math.exp(-strikeP * 7) * 0.5 : 0; sh = Math.max(sh, charge * 0.05, shakeAmp); st.shake = sh; shakeAmp *= Math.exp(-dt * 6);
    } else { st.shake = shakeAmp; shakeAmp *= Math.exp(-dt * 6); }

    // ---- the world: which pair of formations, how far between them
    const kA = Math.max(0, Math.min(NCH - 2, Math.floor(f)));
    setPair(kA);
    pMat.uniforms.uMix.value = Math.max(0, Math.min(1, f - kA));
    pMat.uniforms.uTime.value = time; pMat.uniforms.uScrub.value = ex.scrub == null ? 0.5 : ex.scrub; pMat.uniforms.uRewind.value = ex.rewind || 0; pMat.uniforms.uCharge.value = ex.charge || 0;
    pMat.uniforms.uOpacity.value = clamp01(ig / 0.8) * (st.dim == null ? 0.9 : st.dim);

    const cz = placeCamera(st);
    { const k = Math.round(f); focusPoint.copy(station(Math.min(NCH - 1, k))); if (k === 0) focusPoint.set(0, 0.2, 0); }
    dustMat.uniforms.uCamZ.value = cz; dustMat.uniforms.uTime.value = time; dustMat.uniforms.uOpacity.value = clamp01(ig / 0.8) * 0.8; dustMat.uniforms.uSpeed.value = st.speed || 0;
    burstMat.uniforms.uTime.value = time;
    for (const r of rings) { if (!r.m.visible) continue; const p = (clockNow - r.t0) / r.dur; if (p >= 1) { r.m.visible = false; continue; } r.m.material.uniforms.uP.value = p; r.m.quaternion.copy(camera.quaternion); }

    // ---- crisp pieces: visible near their chapter
    for (let k = 1; k < NCH; k++) {
      const g = extras[k], pres = clamp01(1 - Math.abs(f - k) * 1.5);
      g.visible = pres > 0.01; if (!g.visible) continue;
      const op = pres * (st.dim == null ? 1 : Math.min(1, st.dim + 0.1));
      if (k === 1) { net.rotation.y = time * 0.12; lineMats[0].opacity = op * 0.4; }
      if (k === 2) { ridgeMat.uniforms.uOpacity.value = op; ridgeMat.uniforms.uTime.value = time; ridgeMat.uniforms.uScrub.value = ex.scrub == null ? 0.5 : ex.scrub; }
      if (k === 3) { sweep.rotation.y = -(time * 0.9) % 6.2832; radar.children[0].material.opacity = op * 0.42; sweep.material.opacity = op; }
      if (k === 4) {
        stack.rotation.y = -0.35 + Math.sin(time * 0.2) * 0.1;
        for (const b of blocks) {
          if (b.t < 1) b.t = Math.min(1, b.t + dt / (b.on ? 0.7 : 0.45));
          const e = b.on ? easeOut(b.t) : 1 - easeOut(b.t);
          b.g.position.y = lerp(9, BLOCK_Y, e); b.g.rotation.y = (1 - e) * (b.on ? 1.8 : -1.8);
          const vis = b.on || b.t < 1; b.g.visible = vis;
          if (b.on && !b.landed && b.t > 0.62) { b.landed = true; spawn(dummy.set(b.x, -2.2, b.z).applyMatrix4(stack.matrixWorld).clone(), mobile ? 26 : 44, 10, 1.9, 0.9); stats.bursts++; kick(0.18); }
          const o = op * (b.on ? clamp01(b.t * 4) : 1 - b.t); b.edges.material.opacity = o; b.fill.material.opacity = 0.6 * o;
        }
        stack.children.slice(0, 2).forEach((c) => { c.children[1].material.opacity = op; c.children[0].material.opacity = 0.6 * op; });
      }
      if (k === 5) {
        const active = ex.theme == null ? 0 : ex.theme;
        orbs.forEach((o, i) => { const a = (i / orbs.length) * 6.2832 + time * 0.14; o.g.position.set(Math.cos(a) * 8, Math.sin(a * 2 + time * 0.3) * 0.5, Math.sin(a) * 8); const on = i === active ? 1 : 0; o.g.scale.setScalar(lerp(o.g.scale.x || 1, on ? 1.7 : 0.85, 0.14)); o.hMat.uniforms.uOpacity.value = (on ? 1.5 : 0.55) * pres; o.mesh.visible = pres > 0.05; });
      }
      if (k === 6) { const rw = ex.rewind || 0; hand.rotation.z = -(time * 0.28 + rw * 6.2832 * 2) ; hand.material.opacity = op; dial.children[0].material.opacity = op * 0.55; }
      if (k === 7) {
        const ch = ex.charge || 0;
        pulses.forEach((l, i) => { const ph = ((time * (0.25 + ch * 0.9) + i / 3) % 1), r = (1 - ph) * (6 + 6 * (1 - ch)) + 0.8; l.scale.setScalar(Math.max(0.01, r)); l.rotation.x = Math.PI / 2 - 0.35; l.material.opacity = op * (1 - ph) * (0.35 + ch * 0.9); });
      }
    }
    if (lineMats.length) lineMats.forEach((m) => { if (m.userData.base === undefined) m.userData.base = 1; });

    renderer.render(scene, camera);

    // ---- adaptive quality: never promise 60 fps on a slow GPU, drop work instead
    if (!st.still) {
      frameTimes.push(st.dt);
      if (frameTimes.length >= 90) {
        const avg = frameTimes.reduce((a, b) => a + b, 0) / frameTimes.length; frameTimes.length = 0;
        if (avg > 26 && quality > 0.55) { quality *= 0.8; world.geometry.setDrawRange(0, Math.floor(N * Math.max(0.4, quality))); dust.geometry.setDrawRange(0, Math.floor(DUST * Math.max(0.4, quality))); resize(W, H, window.devicePixelRatio); api.quality = stats.quality = quality; }
      }
    }
  }

  const api = {
    renderer, camera, scene, resize, frame, ignite, applyColors, burst, shock, kick, pulse, setBlock, stats, quality,
    get igTime() { return igTime; },
    get accent() { return '#' + cur.accent.getHexString(); },
    get blockCount() { return blocks.filter((b) => b.on).length; },
    dispose() { renderer.dispose(); scene.traverse((o) => { if (o.geometry) o.geometry.dispose(); if (o.material) (Array.isArray(o.material) ? o.material : [o.material]).forEach((m) => m.dispose()); }); },
  };
  return api;
}
