// VELOX film - the WebGL scene (three.js r170, vendored in assets/vendor/three).
//
// One fixed canvas behind the whole film. It holds
//   - the VELOX wordmark as 3D letters, every one cut once and struck into its "Versatz" (the ignition),
//   - a field of light dust that is always around the camera,
//   - one small "set piece" per chapter (research network, frame-time ridge, radar, AI orb, package stack,
//     colour orbit, dust vortex, chip, rewind dial) that the camera flies to.
// Nothing here is a measurement or a promise: it is scenery. All colours come from the page's CSS variables
// (so the colour themes recolour the scene), nothing is loaded except the wordmark SVG from brand/.
//
// The engine (film.js) calls frame(state) once per animation frame; this module never reads the scroll position.
import * as THREE from '../../vendor/three/three.module.min.js';

const WS = 0.1;                       // wordmark: SVG unit -> world unit
const SVG_W = 424.84, SVG_H = 100;
const clamp01 = (x) => Math.min(1, Math.max(0, x));
const smooth = (x) => { x = clamp01(x); return x * x * (3 - 2 * x); };
const lerp = (a, b, t) => a + (b - a) * t;
const easeSnap = (x) => { x = clamp01(x); return x * x * x * x; };           // accelerate into the strike
const easeOut = (x) => 1 - Math.pow(1 - clamp01(x), 3);

// ---------------------------------------------------------------- colours from the page
function readColors() {
  const cs = getComputedStyle(document.documentElement);
  const v = (n) => cs.getPropertyValue(n).trim();
  const rgb = (n, fb) => { const m = v(n).match(/[\d.]+/g); return m && m.length >= 3 ? new THREE.Vector3(+m[0] / 255, +m[1] / 255, +m[2] / 255) : new THREE.Vector3(...fb); };
  const hex = (n, fb) => new THREE.Color(v(n) || fb);
  return {
    accent: rgb('--vx-signal-rgb', [1, 0.353, 0.122]),
    accent2: rgb('--vx-signal-2-rgb', [1, 0.647, 0.227]),
    ink: hex('--vx-ink', '#0C0D0F'),
    bone: hex('--vx-bone', '#ECE9E2'),
  };
}

// ---------------------------------------------------------------- shared shader pieces
const NOISE = /* glsl */`
float vxn(vec3 p, float t){ return sin(p.x*1.3+t)*sin(p.y*1.7-t*0.8)*sin(p.z*1.1+t*0.6); }
float vxh(float n){ return fract(sin(n*91.345)*47453.5453); }
`;

function pointsMaterial(u, vertexExtra = '') {
  return new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
    uniforms: Object.assign({ uTime: { value: 0 }, uOpacity: { value: 1 }, uReveal: { value: 1 }, uPx: { value: 1 }, uSize: { value: 1 }, uColor: { value: new THREE.Vector3(1, 0.4, 0.1) }, uColor2: { value: new THREE.Vector3(1, 0.7, 0.3) } }, u || {}),
    vertexShader: /* glsl */`
      uniform float uTime, uPx, uSize, uReveal; attribute vec4 aA; varying vec3 vC; varying float vAlpha; uniform vec3 uColor, uColor2;
      ${NOISE}
      ${vertexExtra}
      void main(){
        float alpha = 1.0; float sz = aA.x; vec3 p = position;
        vec4 mv = modelViewMatrix * vec4(p,1.0); float d = max(-mv.z, 0.5);
        gl_Position = projectionMatrix * mv;
        gl_PointSize = clamp(sz * uSize * uPx * 46.0 / d, 1.0, 9.0 * uPx);
        float tw = 0.7 + 0.3*sin(uTime*(0.7+aA.z*2.0) + aA.z*40.0);
        float rv = smoothstep(uReveal, uReveal-0.12, aA.w);
        vAlpha = alpha * aA.y * tw * rv;
        vC = mix(uColor, uColor2, fract(aA.z*7.0)*0.8);
      }`,
    fragmentShader: /* glsl */`
      uniform float uOpacity; varying vec3 vC; varying float vAlpha;
      void main(){ float r = length(gl_PointCoord-0.5)*2.0; float a = clamp(1.0-r,0.0,1.0); a *= a; gl_FragColor = vec4(vC, a*vAlpha*uOpacity); }`,
  });
}

// Lines: aO = order along the draw (0..1), aB = brightness. uMode 0: hidden beyond uReveal, 1: dim beyond it (lit behind),
// 2: travelling pulses along aO on top of a dim base.
function linesMaterial(extra = {}, vertexMod = '') {
  const m = new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
    uniforms: Object.assign({ uTime: { value: 0 }, uOpacity: { value: 1 }, uReveal: { value: 1 }, uMode: { value: 0 }, uBase: { value: 0.5 }, uColor: { value: new THREE.Vector3(1, 0.4, 0.1) }, uColor2: { value: new THREE.Vector3(1, 0.7, 0.3) } }, extra),
    vertexShader: /* glsl */`
      attribute vec2 aOB; uniform float uTime; varying float vO; varying float vB; ${NOISE}
      ${extra.__decl || ''}
      void main(){ vec3 p = position; ${vertexMod} vO = aOB.x; vB = aOB.y; gl_Position = projectionMatrix * modelViewMatrix * vec4(p,1.0); }`,
    fragmentShader: /* glsl */`
      uniform float uOpacity, uReveal, uMode, uBase, uTime; uniform vec3 uColor, uColor2; varying float vO; varying float vB;
      void main(){
        float a;
        if (uMode < 0.5) a = smoothstep(uReveal, uReveal-0.04, vO);
        else if (uMode < 1.5) a = mix(0.28, 1.0, step(vO, uReveal));
        else { float ph = fract(vO*3.0 - uTime*0.35); a = 0.18 + 0.82*pow(max(0.0, 1.0-ph*5.0), 2.0) * uReveal; }
        gl_FragColor = vec4(mix(uColor, uColor2, vO*0.6), a*vB*uOpacity*uBase*2.0);
      }`,
  });
  return m;
}

function makePoints(positions, attrs, material) {
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(positions, 3));
  g.setAttribute('aA', new THREE.BufferAttribute(attrs, 4));
  const p = new THREE.Points(g, material);
  p.frustumCulled = false;
  return p;
}
function makeLines(segs, material) {           // segs: array of [x1,y1,z1,x2,y2,z2,o1,o2,b]
  const pos = new Float32Array(segs.length * 6), ob = new Float32Array(segs.length * 4);
  segs.forEach((s, i) => { pos.set(s.slice(0, 6), i * 6); ob.set([s[6], s[8] === undefined ? 1 : s[8], s[7], s[8] === undefined ? 1 : s[8]], i * 4); });
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  g.setAttribute('aOB', new THREE.BufferAttribute(ob, 2));
  const l = new THREE.LineSegments(g, material);
  l.frustumCulled = false;
  return l;
}
const rnd = (() => { let s = 1337; return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; }; })();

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
  const boneMat = new THREE.MeshStandardMaterial({ color: colors.bone.clone().multiplyScalar(0.9), roughness: 0.78, metalness: 0.0, transparent: true });
  const footMat = new THREE.MeshStandardMaterial({ color: new THREE.Color(colors.accent.x, colors.accent.y, colors.accent.z), roughness: 0.45, metalness: 0.0, emissive: new THREE.Color(colors.accent.x, colors.accent.y, colors.accent.z), emissiveIntensity: 0, transparent: true });
  const pieces = [];
  for (const part of parts) {
    const shape = new THREE.Shape();
    part.pts.forEach(([x, y], i) => { const X = (x - SVG_W / 2) * WS, Y = (50 - y) * WS; if (i === 0) shape.moveTo(X, Y); else shape.lineTo(X, Y); });
    const geo = new THREE.ExtrudeGeometry(shape, { depth: 2.6, bevelEnabled: true, bevelThickness: 0.06, bevelSize: 0.05, bevelSegments: 1, curveSegments: 1 });
    geo.translate(0, 0, -1.3);
    const isFoot = part.fill === '#FF5A1F';
    const ys = part.pts.map((p) => p[1]);
    const upper = Math.max(...ys) <= 44.5;                       // upper halves sit above the cut (SVG y 0..44)
    const mesh = new THREE.Mesh(geo, isFoot ? footMat : boneMat);
    const cx = part.pts.reduce((a, p) => a + p[0], 0) / part.pts.length;
    mesh.userData = { upper, foot: isFoot, seed: rnd(), cx: (cx - SVG_W / 2) * WS };
    group.add(mesh); pieces.push(mesh);
  }
  return { group, pieces, boneMat, footMat };
}

// ---------------------------------------------------------------- set pieces (each: { group, update(t, time, k) })
function setNetwork(c) {
  const N = 110, nodes = [], pos = new Float32Array(N * 3), at = new Float32Array(N * 4);
  for (let i = 0; i < N; i++) {
    const a = rnd() * 6.283, b = Math.acos(2 * rnd() - 1), r = 3 + rnd() * 6;
    const p = [Math.sin(b) * Math.cos(a) * r * 1.2, Math.cos(b) * r * 0.62, Math.sin(b) * Math.sin(a) * r * 0.7];
    nodes.push(p); pos.set(p, i * 3);
    const o = Math.hypot(p[0] / 1.2, p[1] / 0.62, p[2] / 0.7) / 9;
    at.set([2.6 + rnd() * 4.2, 0.6 + rnd() * 0.4, rnd(), o], i * 4);
  }
  const segs = [];
  nodes.forEach((p, i) => {
    const near = nodes.map((q, j) => [j, Math.hypot(p[0] - q[0], p[1] - q[1], p[2] - q[2])]).filter((x) => x[0] !== i).sort((a, b) => a[1] - b[1]).slice(0, 2);
    near.forEach(([j]) => { const q = nodes[j]; segs.push([...p, ...q, at[i * 4 + 3], at[j * 4 + 3], 0.5 + rnd() * 0.5]); });
  });
  const pm = pointsMaterial(), lm = linesMaterial();
  lm.uniforms.uMode.value = 0; lm.uniforms.uBase.value = 0.62;
  const group = new THREE.Group();
  group.add(makeLines(segs, lm), makePoints(pos, at, pm));
  // the core: the plan, lit once the research is through
  const core = makePoints(new Float32Array([0, 0, 0]), new Float32Array([34, 1, 0.1, 0]), pointsMaterial());
  group.add(core);
  return { group, mats: [pm, lm, core.material], update(t, time) {
    const reveal = easeOut(t / 0.62) * 1.15;
    pm.uniforms.uReveal.value = reveal; lm.uniforms.uReveal.value = reveal;
    core.material.uniforms.uOpacity.value = smooth((t - 0.5) / 0.3);
    group.rotation.y = time * 0.07 + t * 0.6; group.rotation.x = Math.sin(time * 0.1) * 0.12;
  } };
}

function setRidge() {
  const rows = 26, cols = 160, segs = [];
  for (let r = 0; r < rows; r++) {
    const z = -r * 0.9, fade = 1 - r / rows;
    for (let i = 0; i < cols - 1; i++) {
      const x0 = (i / (cols - 1) - 0.5) * 26, x1 = ((i + 1) / (cols - 1) - 0.5) * 26;
      segs.push([x0, r, z, x1, r, z, i / (cols - 1), (i + 1) / (cols - 1), 0.25 + 0.75 * fade * fade]);
    }
  }
  const lm = linesMaterial({}, /* glsl */`
    float row = p.y; float x = p.x; float tt = uTime;
    float y = 0.8*sin(x*0.55 + row*0.5 + tt*0.6) + 0.45*sin(x*1.9 - tt*1.1 + row*1.3);
    float sp = pow(max(0.0, sin(x*0.9 + row*4.1 + floor(tt*0.35)*2.3)), 18.0) * 3.2;
    p.y = y + sp - 3.0 + row*0.0;`);
  lm.uniforms.uBase.value = 0.7;
  const group = new THREE.Group(); group.add(makeLines(segs, lm)); group.rotation.x = -0.1;
  return { group, mats: [lm], update(t, time) {
    lm.uniforms.uReveal.value = easeOut(t / 0.55) * 1.1; lm.uniforms.uTime.value = time;
    group.position.y = 0; group.rotation.y = -0.35 + Math.sin(time * 0.1) * 0.05;
  } };
}

function setRadar() {
  const segs = [], R = [2.2, 3.6, 5, 6.4, 7.8];
  R.forEach((r, ri) => {
    const n = 120;
    for (let i = 0; i < n; i++) { const a0 = (i / n) * 6.2832, a1 = ((i + 1) / n) * 6.2832; segs.push([Math.cos(a0) * r, Math.sin(a0) * r, 0, Math.cos(a1) * r, Math.sin(a1) * r, 0, i / n, (i + 1) / n, 0.5 + ri * 0.1]); }
  });
  for (let i = 0; i < 72; i++) { const a = (i / 72) * 6.2832, r0 = 7.8, r1 = i % 6 === 0 ? 8.7 : 8.2; segs.push([Math.cos(a) * r0, Math.sin(a) * r0, 0, Math.cos(a) * r1, Math.sin(a) * r1, 0, i / 72, i / 72, 0.9]); }
  for (let i = 0; i < 4; i++) { const a = (i / 4) * 6.2832; segs.push([Math.cos(a) * 2.2, Math.sin(a) * 2.2, 0, Math.cos(a) * 7.8, Math.sin(a) * 7.8, 0, 0, 1, 0.3]); }
  const lm = linesMaterial(); lm.uniforms.uMode.value = 1; lm.uniforms.uBase.value = 0.75;
  // eight area markers (Datenträger ... Update), lit when the sweep passes
  const pos = new Float32Array(8 * 3), at = new Float32Array(8 * 4);
  for (let i = 0; i < 8; i++) { const a = (i / 8) * 6.2832 + 0.3, r = 3 + (i % 3) * 1.7; pos.set([Math.cos(a) * r, Math.sin(a) * r, 0], i * 3); at.set([16, 1, rnd(), a / 6.2832 % 1], i * 4); }
  const pm = pointsMaterial();
  const group = new THREE.Group(); group.add(makeLines(segs, lm), makePoints(pos, at, pm)); group.rotation.x = -0.95; group.rotation.z = 0.2;
  return { group, mats: [lm, pm], update(t, time) {
    const sweep = clamp01(t / 0.8);
    lm.uniforms.uReveal.value = sweep; pm.uniforms.uReveal.value = sweep * 1.12;
    group.rotation.z = 0.2 - sweep * 6.2832 * 0.0 + time * 0.03;
  } };
}

function setOrb() {
  const N = 3200, pos = new Float32Array(N * 3), at = new Float32Array(N * 4);
  for (let i = 0; i < N; i++) {
    const y = 1 - (i / (N - 1)) * 2, r = Math.sqrt(1 - y * y), th = i * 2.399963;
    pos.set([Math.cos(th) * r, y, Math.sin(th) * r], i * 3);
    at.set([1.6 + rnd() * 2.0, 0.7 + rnd() * 0.5, rnd(), rnd() * 0.4], i * 4);
  }
  const m = pointsMaterial({ uDisp: { value: 0 }, uRad: { value: 4.2 } });
  m.vertexShader = m.vertexShader.replace('vec3 p = position;', 'vec3 p = position; float nn = vxn(p*2.2, uTime*0.9); p *= uRad * (1.0 + uDisp*nn); alpha = 0.55 + 0.45*nn;').replace('uniform float uTime,', 'uniform float uDisp, uRad; uniform float uTime,');
  const group = new THREE.Group(); group.add(makePoints(pos, at, m));
  return { group, mats: [m], update(t, time) {
    m.uniforms.uDisp.value = 0.12 + 0.2 * Math.sin(t * 6.2832 * 1.5) * Math.sin(t * 3.14159) + 0.1 * smooth(t * 3);
    group.rotation.y = time * 0.12; group.rotation.z = 0.2;
    m.uniforms.uReveal.value = 1.2;
  } };
}

function setStack(c) {
  const group = new THREE.Group(), mats = [], blocks = [];
  const lmBase = linesMaterial(); lmBase.uniforms.uBase.value = 0.8; lmBase.uniforms.uMode.value = 0;
  const addBox = (w, h, d, x, y, z, big) => {
    const box = new THREE.BoxGeometry(w, h, d);
    const e = new THREE.EdgesGeometry(box);
    const pos = e.getAttribute('position'), segs = [];
    for (let i = 0; i < pos.count; i += 2) segs.push([pos.getX(i), pos.getY(i), pos.getZ(i), pos.getX(i + 1), pos.getY(i + 1), pos.getZ(i + 1), 0.0, 0.0, 1]);
    const lm = lmBase.clone(); lm.uniforms = THREE.UniformsUtils.clone(lmBase.uniforms); lm.uniforms.uReveal.value = 2;
    const fill = new THREE.Mesh(box, new THREE.MeshBasicMaterial({ color: c.ink.clone().lerp(new THREE.Color(1, 1, 1), 0.06), transparent: true, opacity: 0.0, depthWrite: false }));
    const g = new THREE.Group(); g.add(makeLines(segs, lm), fill); g.position.set(x, y, z);
    group.add(g); mats.push(lm); blocks.push({ g, lm, fill, home: new THREE.Vector3(x, y, z), big });
  };
  [[9, 0.9, 6, 0, 0, 0], [9, 0.9, 6, 0, 1.2, 0], [9, 0.9, 6, 0, 2.4, 0]].forEach((b) => addBox(...b, true));   // Sicherer Boost / Gaming Max / Esport
  [[2.6, 1.4, 2.6, -3.2, 3.9, -1.2], [2.6, 1.4, 2.6, 0, 3.9, -1.2], [2.6, 1.4, 2.6, 3.2, 3.9, -1.2], [2.6, 1.4, 2.6, -1.6, 3.9, 1.7], [2.6, 1.4, 2.6, 1.6, 3.9, 1.7]].forEach((b) => addBox(...b, false)); // five modules
  const fx = { dummy: 0 };
  return { group, mats, update(t, time) {
    blocks.forEach((b, i) => {
      const big = b.big, k = big ? i : i - 3;
      const start = big ? 0.02 + i * 0.1 : 0.32 + k * 0.1, dur = 0.22;
      const f = easeOut((t - start) / dur);
      const dir = big ? 1 : (k % 2 ? 1 : -1);
      b.g.position.set(b.home.x + (1 - f) * (big ? 0 : dir * 14), b.home.y + (1 - f) * (big ? 11 : 6), b.home.z + (1 - f) * (big ? 0 : -6));
      b.g.rotation.y = (1 - f) * (big ? 0.6 : 1.4) * dir;
      b.lm.uniforms.uOpacity.value = clamp01(f * 1.6);
      b.fill.material.opacity = clamp01(f * 1.6) * (big ? 0.55 : 0.7);
    });
    group.rotation.y = -0.5 + time * 0.08; group.rotation.x = 0.25;
  } };
}

function setOrbit(c, themes) {
  const group = new THREE.Group(), balls = [];
  const ringSeg = []; const n = 160;
  for (let i = 0; i < n; i++) { const a0 = (i / n) * 6.2832, a1 = ((i + 1) / n) * 6.2832; ringSeg.push([Math.cos(a0) * 6, 0, Math.sin(a0) * 6, Math.cos(a1) * 6, 0, Math.sin(a1) * 6, i / n, (i + 1) / n, 0.7]); }
  const lm = linesMaterial(); lm.uniforms.uMode.value = 1; lm.uniforms.uReveal.value = 2; lm.uniforms.uBase.value = 0.5;
  group.add(makeLines(ringSeg, lm));
  themes.forEach((t, i) => {
    const col = new THREE.Color(t.accent || '#ffffff');
    const mesh = new THREE.Mesh(new THREE.IcosahedronGeometry(0.38, 2), new THREE.MeshBasicMaterial({ color: col, transparent: true }));
    const halo = makePoints(new Float32Array([0, 0, 0]), new Float32Array([60, 0.7, 0.1, 0]), pointsMaterial({ uColor: { value: new THREE.Vector3(col.r, col.g, col.b) }, uColor2: { value: new THREE.Vector3(col.r, col.g, col.b) } }));
    const g = new THREE.Group(); g.add(mesh, halo); group.add(g); balls.push({ g, mesh, halo });
  });
  return { group, mats: [lm, ...balls.flatMap((b) => [b.mesh.material, b.halo.material])], update(t, time, k, extra) {
    const active = extra && extra.theme != null ? extra.theme : Math.floor(t * themes.length);
    balls.forEach((b, i) => {
      const a = (i / themes.length) * 6.2832 + time * 0.12;
      b.g.position.set(Math.cos(a) * 6, Math.sin(a * 2 + time * 0.3) * 0.5, Math.sin(a) * 6);
      const on = i === active ? 1 : 0, s = lerp(b.g.scale.x, on ? 1.9 : 0.9, 0.12);
      b.g.scale.setScalar(s);
      b.halo.material.uniforms.uOpacity.value = on ? 1.5 : 0.6;
    });
    group.rotation.x = 0.35;
  } };
}

function setVortex() {
  const N = 5200, pos = new Float32Array(N * 3), at = new Float32Array(N * 4);
  for (let i = 0; i < N; i++) {
    const r = 1.5 + Math.pow(rnd(), 0.7) * 10, th = rnd() * 6.2832;
    pos.set([r, th, (rnd() - 0.5) * 1.2], i * 3);       // polar: x = radius, y = angle, z = height
    at.set([1.8 + rnd() * 2.4, 0.7 + rnd() * 0.5, rnd(), rnd()], i * 4);
  }
  const m = pointsMaterial({ uClean: { value: 0 } });
  m.vertexShader = m.vertexShader.replace('vec3 p = position;', `
      float rr = position.x; float th = position.y + uTime*(0.9/(rr*0.25+1.0));
      float gone = smoothstep(aA.w - 0.001, aA.w + 0.12, uClean);
      rr = mix(rr, 0.2, gone); th += gone*3.0;
      vec3 p = vec3(cos(th)*rr, position.z*(1.0-gone), sin(th)*rr); alpha = 1.0 - gone*0.9;`).replace('uniform float uTime,', 'uniform float uClean; uniform float uTime,');
  const group = new THREE.Group(); group.add(makePoints(pos, at, m)); group.rotation.x = 0.55;
  return { group, mats: [m], update(t, time) { m.uniforms.uClean.value = smooth((t - 0.15) / 0.65); m.uniforms.uReveal.value = 1.2; } };
}

function setChip() {
  const segs = [], S = 4.2;
  const rect = (s, b) => { const q = [[-s, -s], [s, -s], [s, s], [-s, s]]; for (let i = 0; i < 4; i++) { const a = q[i], c = q[(i + 1) % 4]; segs.push([a[0], 0, a[1], c[0], 0, c[1], 0, 1, b]); } };
  rect(S, 0.9); rect(S * 0.55, 0.6); rect(S * 0.28, 0.9);
  const pins = 14;
  for (let i = 0; i < pins; i++) {
    const p = -S + (i + 0.5) * (2 * S / pins);
    [[p, -S, p, -S - 1.4], [p, S, p, S + 1.4], [-S, p, -S - 1.4, p], [S, p, S + 1.4, p]].forEach((q, qi) => segs.push([q[0], 0, q[1], q[2], 0, q[3], 0, 0, 0.5]));
  }
  // traces from the die to the pins (pulses run outwards)
  for (let i = 0; i < 14; i++) {
    const side = i % 4, p = -S + (1 + (i * 3) % 12) * (2 * S / pins), inner = S * 0.55;
    const a = side === 0 ? [p * 0.6, -inner] : side === 1 ? [p * 0.6, inner] : side === 2 ? [-inner, p * 0.6] : [inner, p * 0.6];
    const b = side === 0 ? [p, -S] : side === 1 ? [p, S] : side === 2 ? [-S, p] : [S, p];
    const mid = side < 2 ? [b[0], a[1] + (b[1] - a[1]) * 0.5] : [a[0] + (b[0] - a[0]) * 0.5, b[1]];
    segs.push([a[0], 0, a[1], mid[0], 0, mid[1], 0, 0.5, 0.8], [mid[0], 0, mid[1], b[0], 0, b[1], 0.5, 1, 0.8]);
  }
  const lm = linesMaterial(); lm.uniforms.uMode.value = 2; lm.uniforms.uBase.value = 0.75;
  const group = new THREE.Group(); group.add(makeLines(segs, lm)); group.scale.setScalar(1.25);
  return { group, mats: [lm], update(t, time) {
    lm.uniforms.uReveal.value = 0.4 + smooth(t / 0.5) * 0.9; lm.uniforms.uTime.value = time * 1.6;
    group.rotation.x = 0.88; group.rotation.z = -0.35 + Math.sin(time * 0.15) * 0.08;
  } };
}

function setRewind() {
  const segs = [], n = 96;
  for (let i = 0; i < n; i++) { const a = (i / n) * 6.2832, r0 = 6, r1 = i % 8 === 0 ? 7.6 : 6.8; segs.push([Math.cos(a) * r0, Math.sin(a) * r0, 0, Math.cos(a) * r1, Math.sin(a) * r1, 0, i / n, i / n, 1]); }
  const m = 240; for (let i = 0; i < m; i++) { const a0 = (i / m) * 6.2832, a1 = ((i + 1) / m) * 6.2832; segs.push([Math.cos(a0) * 5.4, Math.sin(a0) * 5.4, 0, Math.cos(a1) * 5.4, Math.sin(a1) * 5.4, 0, i / m, (i + 1) / m, 0.55]); }
  const lm = linesMaterial(); lm.uniforms.uMode.value = 1; lm.uniforms.uBase.value = 0.8;
  const hand = makeLines([[0, 0, 0, 5.4, 0, 0, 1, 1, 1], [5.4, 0, 0, 4.7, 0.5, 0, 1, 1, 1], [5.4, 0, 0, 4.7, -0.5, 0, 1, 1, 1]], (() => { const x = linesMaterial(); x.uniforms.uMode.value = 0; x.uniforms.uReveal.value = 2; x.uniforms.uBase.value = 0.9; return x; })());
  const handHolder = new THREE.Group(); handHolder.add(hand);
  // dust running backwards along the ring
  const N = 360, pos = new Float32Array(N * 3), at = new Float32Array(N * 4);
  for (let i = 0; i < N; i++) { const a = rnd() * 6.2832, r = 5.4 + (rnd() - 0.5) * 1.2; pos.set([Math.cos(a) * r, Math.sin(a) * r, (rnd() - 0.5) * 0.8], i * 3); at.set([1.4 + rnd() * 1.6, 0.8, rnd(), rnd()], i * 4); }
  const pm = pointsMaterial();
  const pts = makePoints(pos, at, pm);
  const group = new THREE.Group(); group.add(makeLines(segs, lm), handHolder, pts); group.rotation.x = -0.35;
  return { group, mats: [lm, hand.material, pm], update(t, time) {
    const frac = 1 - smooth(t / 0.9);                      // the hand winds back from 1 to 0
    handHolder.rotation.z = frac * 6.2832 * 0.9 + 0.5;
    lm.uniforms.uReveal.value = frac * 0.9 + 0.05;
    pts.rotation.z = -time * 0.35;
    pm.uniforms.uReveal.value = 1.2;
  } };
}

// ---------------------------------------------------------------- the scene
export async function createScene({ canvas, mobile, themes = [], still = false }) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: !mobile, alpha: false, powerPreference: 'high-performance', preserveDrawingBuffer: still });
  const colors = readColors();
  renderer.setClearColor(colors.ink, 1);
  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(36, 1, 0.08, 900);
  scene.add(camera);

  // ---- lights
  scene.add(new THREE.AmbientLight(0xffffff, 0.62));
  const key = new THREE.DirectionalLight(0xffffff, 0.7); key.position.set(-14, 18, 26); scene.add(key);
  const rim = new THREE.DirectionalLight(0x9fb4ff, 0.7); rim.position.set(18, -6, -16); scene.add(rim);
  const cutLight = new THREE.PointLight(0xff5a1f, 0, 60, 1.4); cutLight.position.set(0, 0.2, 5.5); scene.add(cutLight);
  const cutLight2 = new THREE.PointLight(0xff5a1f, 0, 30, 1.5); cutLight2.position.set(0, 0.2, 0); scene.add(cutLight2);

  // ---- wordmark
  let word = null, wordGroup = new THREE.Group();
  scene.add(wordGroup);
  try {
    const svg = await (await fetch(new URL('../../../brand/wordmark.svg', import.meta.url))).text();
    word = buildWordmark(parseWordmark(svg), colors);
    wordGroup.add(word.group);
  } catch (e) { console.warn('VELOX scene: wordmark not available', e); }

  // slit glow, halo, shockwave
  const glowMat = new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
    uniforms: { uColor: { value: colors.accent.clone() }, uColor2: { value: colors.accent2.clone() }, uI: { value: 0 } },
    vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = projectionMatrix*modelViewMatrix*vec4(position,1.0); }',
    fragmentShader: 'varying vec2 vUv; uniform vec3 uColor, uColor2; uniform float uI; void main(){ float x = abs(vUv.x-0.5)*2.0; float y = abs(vUv.y-0.5)*2.0; float core = pow(max(0.0,1.0-y),5.0); float halo = pow(max(0.0,1.0-y),1.6)*0.22; float ends = smoothstep(1.0,0.55,x); vec3 c = mix(uColor, uColor2, core*0.3); gl_FragColor = vec4(c*(core*1.4+halo)*ends*uI, 1.0); }',
  });
  const glow = new THREE.Mesh(new THREE.PlaneGeometry(SVG_W * WS + 14, 3.6), glowMat); glow.position.set(0, 0.22, -1.2); wordGroup.add(glow);
  const haloMat = pointsMaterial({ uSize: { value: 1 } });
  const halo = makePoints(new Float32Array([0, 0.2, -2]), new Float32Array([210, 0.5, 0.2, 0]), haloMat);
  wordGroup.add(halo);
  const ringMat = new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide,
    uniforms: { uColor: { value: colors.accent.clone() }, uP: { value: 0 } },
    vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = projectionMatrix*modelViewMatrix*vec4(position,1.0); }',
    fragmentShader: 'varying vec2 vUv; uniform vec3 uColor; uniform float uP; void main(){ float r = length(vUv-0.5)*2.0; float w = smoothstep(0.03,0.0,abs(r-uP)); gl_FragColor = vec4(uColor, w*(1.0-uP)*0.55); }',
  });
  const ring = new THREE.Mesh(new THREE.PlaneGeometry(90, 90), ringMat); ring.position.set(0, 0.2, 0.5); wordGroup.add(ring);

  // sparks
  const SP = mobile ? 360 : 900;
  const spPos = new Float32Array(SP * 3), spVel = new Float32Array(SP * 4), spA = new Float32Array(SP * 4);
  for (let i = 0; i < SP; i++) {
    const burst = i < SP * 0.7;
    spPos.set([(rnd() - 0.5) * SVG_W * WS * 0.96, 0.2, (rnd() - 0.5) * 4], i * 3);
    const a = rnd() * 6.2832, sp = (burst ? 8 + rnd() * 26 : 2 + rnd() * 6);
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
        float on = step(0.0, age) * step(age, life);
        float a = 1.0 - age/life;
        vAlpha = on * a * a * aA.y;
        vC = mix(uColor2*1.4, uColor, clamp(age/life*1.6,0.0,1.0));
        vec4 mv = modelViewMatrix*vec4(p,1.0); gl_Position = projectionMatrix*mv;
        gl_PointSize = clamp(aA.x * uPx * 34.0 / max(-mv.z,1.0), 1.0, 7.0*uPx);
      }`,
    fragmentShader: 'varying vec3 vC; varying float vAlpha; void main(){ float r = length(gl_PointCoord-0.5)*2.0; float a = clamp(1.0-r,0.0,1.0); gl_FragColor = vec4(vC, a*a*vAlpha); }',
  });
  const sg = new THREE.BufferGeometry();
  sg.setAttribute('position', new THREE.BufferAttribute(spPos, 3)); sg.setAttribute('aV', new THREE.BufferAttribute(spVel, 4)); sg.setAttribute('aA', new THREE.BufferAttribute(spA, 4));
  const sparks = new THREE.Points(sg, sparkMat); sparks.frustumCulled = false; wordGroup.add(sparks);

  // ---- dust: always around the camera
  const DUST = mobile ? 4200 : 11000, DEPTH = 260;
  const dPos = new Float32Array(DUST * 3), dA = new Float32Array(DUST * 4);
  for (let i = 0; i < DUST; i++) { dPos.set([(rnd() - 0.5) * 120, (rnd() - 0.5) * 70, rnd() * DEPTH], i * 3); dA.set([0.8 + rnd() * 1.5, 0.35 + rnd() * 0.65, rnd(), 0], i * 4); }
  const dustMat = pointsMaterial({ uCamZ: { value: 0 }, uDepth: { value: DEPTH }, uSpeed: { value: 0 }, uBone: { value: new THREE.Vector3(colors.bone.r, colors.bone.g, colors.bone.b) } });
  dustMat.vertexShader = dustMat.vertexShader.replace('vec3 p = position;', `
      vec3 p = position; p.z = uCamZ - mod(position.z - uCamZ, uDepth);
      p.x += sin(uTime*0.13 + aA.z*6.28)*0.7; p.y += cos(uTime*0.11 + aA.z*9.0)*0.7;
      float dz = uCamZ - p.z; alpha = smoothstep(uDepth, uDepth*0.35, dz) * smoothstep(1.0, 9.0, dz); sz = sz * (1.0 + uSpeed*0.8);`).replace('uniform float uTime,', 'uniform float uCamZ, uDepth, uSpeed; uniform vec3 uBone; uniform float uTime,');
  dustMat.vertexShader = dustMat.vertexShader.replace('vC = mix(uColor, uColor2, fract(aA.z*7.0)*0.8);', 'vC = mix(uBone*0.9, uColor, step(0.86, aA.z));');
  dustMat.uniforms.uReveal.value = 2;
  const dust = makePoints(dPos, dA, dustMat); scene.add(dust);

  // ---- flood: the glow that fills the frame when the camera passes through the cut
  const floodMat = new THREE.MeshBasicMaterial({ color: new THREE.Color(colors.accent.x, colors.accent.y, colors.accent.z), transparent: true, opacity: 0, depthTest: false, depthWrite: false, blending: THREE.AdditiveBlending });
  const flood = new THREE.Mesh(new THREE.PlaneGeometry(4, 4), floodMat); flood.position.z = -0.3; flood.renderOrder = 999; camera.add(flood);

  // ---- set pieces
  const pieces = {
    tuner: setNetwork(colors), lab: setRidge(), doktor: setRadar(), assistent: setOrb(), pakete: setStack(colors),
    farben: setOrbit(colors, themes.length ? themes : [{ accent: '#FF5A1F' }]), reinigung: setVortex(), bios: setChip(), sicherungen: setRewind(),
  };
  Object.values(pieces).forEach((p) => { p.group.visible = false; scene.add(p.group); });

  // ---- colour sync: page colour variables -> uniforms
  function applyColors() {
    const c = readColors();
    colors.accent.copy(c.accent); colors.accent2.copy(c.accent2); colors.ink.copy(c.ink); colors.bone.copy(c.bone);
    renderer.setClearColor(c.ink, 1);
    const acc = new THREE.Color(c.accent.x, c.accent.y, c.accent.z);
    const all = [haloMat, ...Object.values(pieces).flatMap((p) => p.mats)];
    all.forEach((m) => { if (m.uniforms && m.uniforms.uColor && m.uniforms.uColor2 && !m.userData.fixed) { m.uniforms.uColor.value.copy(c.accent); m.uniforms.uColor2.value.copy(c.accent2); } });
    dustMat.uniforms.uColor.value.copy(c.accent); dustMat.uniforms.uBone.value.set(c.bone.r, c.bone.g, c.bone.b);
    glowMat.uniforms.uColor.value.copy(c.accent); glowMat.uniforms.uColor2.value.copy(c.accent2); ringMat.uniforms.uColor.value.copy(c.accent);
    sparkMat.uniforms.uColor.value.copy(c.accent); sparkMat.uniforms.uColor2.value.copy(c.accent2);
    floodMat.color.copy(acc); cutLight.color.copy(acc); cutLight2.color.copy(acc);
    if (word) { word.footMat.color.copy(acc); word.footMat.emissive.copy(acc); word.boneMat.color.copy(c.bone).multiplyScalar(0.9); }
  }
  applyColors();
  // the orbit's planets keep their own (theme) colours
  pieces.farben.mats.forEach((m) => { m.userData.fixed = m !== pieces.farben.mats[0]; });

  // ---- size
  let W = 1, H = 1, dprCap = mobile ? 1.25 : 1.6, quality = 1, wide = 1.7;
  function resize(w, h, dpr) {
    W = Math.max(1, w); H = Math.max(1, h);
    const px = Math.min(dpr || 1, dprCap) * quality;
    renderer.setPixelRatio(px); renderer.setSize(W, H, false);
    camera.aspect = W / H; wide = W / H;
    [dustMat, haloMat, sparkMat, ...Object.values(pieces).flatMap((p) => p.mats)].forEach((m) => { if (m.uniforms && m.uniforms.uPx) m.uniforms.uPx.value = px; });
    camera.updateProjectionMatrix();
  }

  // ---- camera path
  const ZK = (k) => -40 - (Math.max(k, 1) - 1) * 70;          // station k (k >= 1): z along the field
  const dFit = () => {
    const fov = 36 * Math.PI / 180, wWorld = SVG_W * WS / (wide >= 1.3 ? 0.56 : 0.9);
    return wWorld / (2 * Math.tan(fov / 2) * wide);
  };
  const tmpLook = new THREE.Vector3();
  function placeCamera(st) {
    const { k, t, s, px, py, shiftX, shiftY } = st;
    let fov = 36, cx = 0, cy = 0, cz, look = tmpLook;
    const sway = (st.time || 0);
    if (k === 0 && s < 0.0001) {
      const d0 = dFit(), qa = clamp01((t - 0.04) / 0.76), e = qa;
      cz = t < 0.8 ? d0 * (1 - Math.pow(qa, 1.5)) : lerp(0, -18, clamp01((t - 0.8) / 0.2));
      cy = 0.2; cx = px * 1.2 * (1 - e);
      fov = 36 + 36 * smooth((t - 0.7) / 0.3);
      look.set(0, 0.2, cz - 30);
      cy += py * 0.8 * (1 - e);
    } else {
      // between station a and a+1 (a = k at rest, s in [0,1] fraction after leaving k)
      const a = k, f = smooth(s), swoop = Math.sin(clamp01(s) * Math.PI);
      const za = a === 0 ? -18 : ZK(a), zb = ZK(a + 1);
      cz = lerp(za, zb, f);
      const dir = (a % 2 ? 1 : -1);
      cx = Math.sin(a * 1.7 + 0.5) * 1.6 * (1 - f) + Math.sin((a + 1) * 1.7 + 0.5) * 1.6 * f + dir * swoop * 6;
      cy = swoop * 1.8 + Math.sin(sway * 0.2 + a) * 0.2;
      fov = 40 + 18 * swoop;
      look.set(0, 0, cz - 24);
      cx += px * 0.9; cy += py * 0.6;
    }
    camera.position.set(cx, cy, cz);
    camera.lookAt(look);
    if (st.shake) camera.position.add(new THREE.Vector3((rnd() - 0.5) * st.shake, (rnd() - 0.5) * st.shake, 0));
    if (Math.abs(camera.fov - fov) > 0.01) { camera.fov = fov; }
    camera.setViewOffset(W, H, (shiftX || 0) * W, (shiftY || 0) * H, W, H);
    camera.updateProjectionMatrix();
    return cz;
  }

  // ---- ignition clock + frame
  let igStart = null, igTime = 0, strikeAt = 1.55;
  const dummyV = new THREE.Vector3();
  function ignite(now) { igStart = now; igTime = 0; }
  const frameTimes = [];
  const centres = {};   // station -> set piece name, set by the engine

  function frame(st) {
    const now = st.now / 1000, time = now;
    if (igStart === null) igStart = now - (st.still ? 99 : 0);
    igTime = st.igOverride != null ? st.igOverride : now - igStart;
    const ig = igTime;

    // ---- wordmark animation
    const strikeP = ig - strikeAt;
    if (word) {
      const prog = ig < 0.4 ? 0 : easeSnap((ig - 0.35) / (strikeAt - 0.35));
      const spring = strikeP > 0 ? Math.exp(-strikeP * 7) * Math.cos(strikeP * 26) * 0.6 : 0;
      const alpha = clamp01((ig - 0.15) / 0.7);
      word.boneMat.opacity = alpha; word.footMat.opacity = alpha;
      for (const m of word.pieces) {
        const u = m.userData, dir = u.upper ? 1 : -1;
        const f = 1 - prog;                                   // 1 = far away, 0 = struck into place
        const open = st.k > 0 || st.s > 0 ? 1 : smooth((st.t - 0.4) / 0.42);       // scrolling opens the cut
        m.position.set(dir * (30 + u.seed * 14) * f + dir * spring * 1.6 + (u.cx > 0 ? 1 : -1) * open * 6, dir * (9 + u.seed * 6) * f + dir * open * (30 + u.seed * 8), (6 + u.seed * 10) * f - open * 4);
        m.rotation.set(dir * f * 0.9 * (u.seed - 0.3), 0, dir * f * 0.6);
        // the V's foot: cold until the strike
        if (u.foot) word.footMat.emissiveIntensity = strikeP < 0 ? 0.04 : 0.5 + 0.9 * Math.exp(-strikeP * 2.2) + 0.1 * Math.sin(time * 2.4);
      }
      const flash = strikeP > 0 ? Math.exp(-strikeP * 3.2) : 0;
      const openG = st.k > 0 || st.s > 0 ? 1 : smooth((st.t - 0.4) / 0.42);
      glow.scale.set(1 + openG * 1.5, 1 + openG * 5, 1);
      glowMat.uniforms.uI.value = strikeP < 0 ? clamp01((ig - 0.9) / 0.65) * 0.22 : (0.62 + 1.2 * flash + 0.08 * Math.sin(time * 1.7)) * (1 + openG * 0.3) * (st.k === 0 && st.s < 0.0001 ? 1 - smooth((st.t - 0.72) / 0.08) : 0);
      cutLight.intensity = strikeP < 0 ? 0 : 300 * (0.35 + 1.4 * flash); cutLight2.intensity = strikeP < 0 ? 0 : 110 * (0.4 + flash);
      haloMat.uniforms.uOpacity.value = strikeP < 0 ? 0.1 : 0.55 + 1.5 * flash; haloMat.uniforms.uReveal.value = 2;
      ringMat.uniforms.uP.value = strikeP > 0 ? clamp01(strikeP / 1.1) : 1.2;
      sparkMat.uniforms.uStrike.value = strikeAt; sparkMat.uniforms.uTime.value = ig;
      st.shake = strikeP > 0 && strikeP < 0.7 ? Math.exp(-strikeP * 7) * 0.5 : 0;
      // lights follow the accent
      wordGroup.rotation.y = (st.px || 0) * 0.06; wordGroup.rotation.x = -(st.py || 0) * 0.03;
      wordGroup.visible = st.k < 2 || (st.k === 2 && st.s < 0.6);
    }

    // ---- camera
    const cz = placeCamera(st);
    dustMat.uniforms.uCamZ.value = cz; dustMat.uniforms.uTime.value = time; dustMat.uniforms.uOpacity.value = clamp01(ig / 0.8) * 0.9; dustMat.uniforms.uSpeed.value = st.speed || 0;
    floodMat.opacity = st.k === 0 && st.s < 0.0001 ? smooth((st.t - 0.82) / 0.08) * (1 - smooth((st.t - 0.9) / 0.08)) * 0.3 : 0;
    flood.scale.setScalar(Math.max(1, camera.fov / 36) * 1.2);

    // ---- set pieces
    for (const [name, p] of Object.entries(pieces)) {
      const idx = st.order[name];
      if (idx == null) { p.group.visible = false; continue; }
      // while the camera approaches / leaves
      let near;
      if (idx === st.k) near = 1 - smooth(st.s * 1.3);
      else if (idx === st.k + 1) near = smooth((st.s - 0.25) / 0.75);
      else near = 0;
      p.group.visible = near > 0.01;
      if (!p.group.visible) continue;
      const side = st.sides[name] || 0;
      p.group.position.set(side * 0.0, 0, ZK(idx) - 24);
      const foc = st.focus[name] == null ? 1 : st.focus[name];
      const op = near * Math.max(0.13, 0.3 + 0.7 * foc);
      const local = idx === st.k ? st.t : (idx === st.k + 1 ? 0 : 1);
      p.update(local, time, idx, st.extra && st.extra[name]);
      for (const m of p.mats) if (m.uniforms && m.uniforms.uOpacity) m.uniforms.uOpacity.value = op * (m.userData.baseOpacity ?? 1);
      p.mats.forEach((m) => { if (m.uniforms && m.uniforms.uTime) m.uniforms.uTime.value = time; if (m.opacity !== undefined && m.isMeshBasicMaterial) m.opacity = op; });
    }

    renderer.render(scene, camera);

    // ---- adaptive quality: never promise 60 fps on a slow GPU, drop work instead
    if (!st.still) {
      frameTimes.push(st.dt);
      if (frameTimes.length >= 90) {
        const avg = frameTimes.reduce((a, b) => a + b, 0) / frameTimes.length; frameTimes.length = 0;
        if (avg > 26 && quality > 0.55) { quality *= 0.8; dust.geometry.setDrawRange(0, Math.floor(DUST * Math.max(0.35, quality))); resize(W, H, window.devicePixelRatio); api.quality = quality; }
      }
    }
  }

  const api = {
    renderer, camera, scene, pieces, resize, frame, ignite, applyColors, quality,
    get igTime() { return igTime; },
    dispose() { renderer.dispose(); scene.traverse((o) => { if (o.geometry) o.geometry.dispose(); if (o.material) (Array.isArray(o.material) ? o.material : [o.material]).forEach((m) => m.dispose()); }); },
  };
  return api;
}
