// VELOX rendered intro - the 3D scene (runs in headless Chromium, driven by brand/tools/render-intro.mjs; nothing of this ships).
//
// Pure function of time: window.__renderAt(p, variant) draws the frame at progress p (0..1) of the long or the short clip and
// returns it as a PNG data URL. Fixed time steps, seeded random numbers, no wall clock: the same input renders the same
// frames, on the ground colour of the default theme (the page plays the clip only there). Everything is offline, so it may be expensive: PBR metal with an image-based environment, multisampled HDR target,
// a five-level bloom, an anamorphic streak, chromatic fringe and vignette in one composite.
//
// The picture is VELOX's own: the logo "Schnitt" (the V and its cut tip, brand/mark.svg) and the letters E L O X extruded
// from the same outlines as brand/wordmark.svg, citrus on ink. The last frames are FLAT: unlit citrus and off-white, camera
// square-on at the exact scale and place of the static wordmark that the page puts over the video - so the hand-over from
// video to the DOM wordmark is not a cut.
//
// Coordinates: 1 world unit = 1 wordmark unit (the wordmark is 224.52 x 56 units, its viewBox box 228.52 x 60 is centred on
// the origin). In the final frame 1 unit = K pixels, the box is 400 px wide in a 1280 x 720 frame (video element = 3.2 x lock).
import * as THREE from 'three';
import { PIECES } from '../intro.js';
import { BEATS } from '../sound.js';

const SCALE = +(new URLSearchParams(location.search).get('scale') || 1);   // preview renders at a fraction of the size (same picture)
const W = Math.round(1280 * SCALE), H = Math.round(720 * SCALE);
const K = 400 / 228.52;                       // pixels per wordmark unit in the final frame of the 1280 x 720 clip
const CX = 112.26, CY = 28;                   // centre of the viewBox box (-2 -2 228.52 60) in wordmark coordinates
const D_FINAL = 900;
const FOV = 2 * Math.atan((720 / K) / 2 / D_FINAL) * 180 / Math.PI;
const CITRUS = new THREE.Color('#D6F23E'), BONE = new THREE.Color('#EAF2ED');
const DEPTH = 13, BEVEL = 1.1;

const clamp01 = (x) => Math.min(1, Math.max(0, x));
const lerp = (a, b, t) => a + (b - a) * t;
const smooth = (a, b, x) => { const t = clamp01((x - a) / (b - a)); return t * t * (3 - 2 * t); };
const easeOut = (t) => 1 - Math.pow(1 - clamp01(t), 3);
const easeOut5 = (t) => 1 - Math.pow(1 - clamp01(t), 5);
const easeIn = (t) => { t = clamp01(t); return t * t * t; };
const easeInOut = (t) => { t = clamp01(t); return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2; };
let seed = 1;
const rnd = () => { seed = (Math.imul(seed, 1664525) + 1013904223) | 0; return ((seed >>> 8) & 0xffffff) / 0x1000000; };

// ---------------------------------------------------------------- renderer
const canvas = document.getElementById('c');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: false, alpha: false, preserveDrawingBuffer: true, powerPreference: 'high-performance' });
renderer.setPixelRatio(1);
renderer.setSize(W, H, false);
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.toneMapping = THREE.NoToneMapping;
renderer.localClippingEnabled = true;
renderer.setClearColor(0x000000, 1);

const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(FOV, W / H, 20, 4000);

// ---------------------------------------------------------------- environment (soft boxes the metal reflects)
{
  const env = new THREE.Scene();
  env.background = new THREE.Color(0x010302);
  const box = (w, h, x, y, z, rgb, lookAtOrigin = true) => {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ color: new THREE.Color().setRGB(rgb[0], rgb[1], rgb[2]), side: THREE.DoubleSide }));
    m.position.set(x, y, z); if (lookAtOrigin) m.lookAt(0, 0, 0); env.add(m);
  };
  box(220, 70, 0, 120, 40, [6, 6.2, 6]);              // key: large, from above
  box(60, 160, -150, 10, 50, [2.2, 3.6, 0.8]);        // citrus strip, left
  box(50, 140, 160, 0, 20, [2.6, 2.8, 3.0]);          // cool strip, right
  box(260, 40, 0, -110, 60, [0.5, 0.8, 0.25]);        // dim citrus bounce from below
  box(120, 50, 0, 10, -160, [1.2, 1.3, 1.2]);         // back rim
  const pm = new THREE.PMREMGenerator(renderer);
  scene.environment = pm.fromScene(env, 0.025).texture;
  scene.environmentIntensity = 1;
  pm.dispose();
}

// ---------------------------------------------------------------- geometry: the wordmark's own outlines
const world = (x, y) => new THREE.Vector2(x - CX, -(y - CY));
function polyShape(pts) {
  const s = new THREE.Shape();
  pts.forEach(([x, y], i) => { const p = world(x, y); if (i) s.lineTo(p.x, p.y); else s.moveTo(p.x, p.y); });
  s.closePath();
  return s;
}
function pathPoints(d) {                      // M / L / Z only (V and tip)
  const n = d.match(/[MLZ]|-?\d*\.?\d+/g), pts = [];
  for (let i = 0; i < n.length; i++) if (n[i] === 'M' || n[i] === 'L') { pts.push([+n[i + 1], +n[i + 2]]); i += 2; }
  return pts;
}
function roundedRect(x0, y0, x1, y1, r) {     // world coordinates, counter-clockwise
  const s = new THREE.Shape();
  s.moveTo(x0 + r, y0); s.lineTo(x1 - r, y0); s.absarc(x1 - r, y0 + r, r, -Math.PI / 2, 0, false);
  s.lineTo(x1, y1 - r); s.absarc(x1 - r, y1 - r, r, 0, Math.PI / 2, false);
  s.lineTo(x0 + r, y1); s.absarc(x0 + r, y1 - r, r, Math.PI / 2, Math.PI, false);
  s.lineTo(x0, y0 + r); s.absarc(x0 + r, y0 + r, r, Math.PI, 1.5 * Math.PI, false);
  return s;
}
const SHAPES = {
  v: polyShape(pathPoints(PIECES.find((p) => p.id === 'v').d)),
  tip: polyShape(pathPoints(PIECES.find((p) => p.id === 'tip').d)),
  // the letters as merged outlines of brand/wordmark.svg's strokes (the SVG draws overlapping bars; a solid needs one contour)
  e: polyShape([[60.52, 0], [88.52, 0], [88.52, 11], [71.52, 11], [71.52, 22.5], [84.52, 22.5], [84.52, 33.5], [71.52, 33.5], [71.52, 45], [88.52, 45], [88.52, 56], [60.52, 56]]),
  l: polyShape([[96.52, 0], [107.52, 0], [107.52, 45], [122.52, 45], [122.52, 56], [96.52, 56]]),
  x: polyShape([[180.52, 0], [194.27, 0], [202.52, 15.27], [210.77, 0], [224.52, 0], [209.395, 28], [224.52, 56], [210.77, 56], [202.52, 40.73], [194.27, 56], [180.52, 56], [195.645, 28]]),
};
{
  const a = world(132.52, 56), b = world(172.52, 0);                 // O: outer 40 x 56, r 12; counter 18 x 34, r 4
  const o = roundedRect(a.x, a.y, b.x, b.y, 12);
  const c = world(143.52, 45), d = world(161.52, 11);
  o.holes.push(new THREE.Path(roundedRect(c.x, c.y, d.x, d.y, 4).getPoints(10).reverse()));
  SHAPES.o = o;
}
function solid(shape, depth = DEPTH) {
  const g = new THREE.ExtrudeGeometry(shape, { depth, bevelEnabled: true, bevelThickness: BEVEL, bevelSize: BEVEL, bevelOffset: -BEVEL - 0.3, bevelSegments: 3, curveSegments: 18 });
  g.translate(0, 0, -depth / 2);
  g.computeVertexNormals();
  return g;
}

// ---------------------------------------------------------------- materials (flat = 1: unlit, the exact colour of the static wordmark)
const clipLetters = new THREE.Plane(new THREE.Vector3(0, 1, 0), 28);
const mats = {};
function metal(color, o = {}) {
  const m = new THREE.MeshPhysicalMaterial({ color: color.clone(), metalness: o.metalness ?? 0.92, roughness: o.roughness ?? 0.26, clearcoat: o.clearcoat ?? 0.7, clearcoatRoughness: 0.12, envMapIntensity: o.env ?? 1.15, emissive: color.clone(), emissiveIntensity: 0 });
  m.userData = { base: color.clone() };
  return m;
}
mats.mark = metal(CITRUS, { metalness: 0.5, roughness: 0.3, clearcoat: 0.9, env: 1.5 });
mats.letter = metal(BONE, { metalness: 0.45, roughness: 0.38, env: 1.4 });
mats.letter.clippingPlanes = [clipLetters];
function setFlat(m, flat, glow = 0) {         // flat -> colour 0, emissive = the colour: output is exactly the sRGB colour
  const base = m.userData.base;
  m.color.copy(base).multiplyScalar(1 - flat);
  m.emissive.copy(base);
  m.emissiveIntensity = flat + glow * (1 - flat);
  m.envMapIntensity = (m === mats.mark ? 1.5 : 1.4) * (1 - flat);
  m.clearcoat = 0.7 * (1 - flat);
  m.specularIntensity = 1 - flat;
}

// ---------------------------------------------------------------- the wordmark
const root = new THREE.Group();
scene.add(root);
const parts = {};
for (const id of ['v', 'tip', 'e', 'l', 'o', 'x']) {
  const mesh = new THREE.Mesh(solid(SHAPES[id]), id === 'v' || id === 'tip' ? mats.mark : mats.letter);
  const holder = new THREE.Group();
  holder.add(mesh);
  root.add(holder);
  parts[id] = { holder, mesh };
}

// ---------------------------------------------------------------- lights
scene.add(new THREE.AmbientLight(0xffffff, 0.45));
const key = new THREE.DirectionalLight(0xffffff, 3.2); key.position.set(-90, 110, 160); scene.add(key);
const rim = new THREE.DirectionalLight(0xd6f23e, 1.4); rim.position.set(140, -30, -90); scene.add(rim);
const sweep = new THREE.PointLight(0xf4ffd0, 0, 700, 1.4); scene.add(sweep);          // runs over the letters
const vLight = new THREE.PointLight(0xf4ffd0, 0, 600, 1.4); scene.add(vLight);            // a glint that crosses the V while it stands up
const clickLight = new THREE.PointLight(0xe8ff72, 0, 520, 1.5); scene.add(clickLight);  // the flash of the click

// ---------------------------------------------------------------- additive sprites: light shafts, shock ring
function gradientTexture(stops, w = 256, h = 256, radial = false) {
  const c = document.createElement('canvas'); c.width = w; c.height = h;
  const g = c.getContext('2d');
  const grad = radial ? g.createRadialGradient(w / 2, h / 2, 0, w / 2, h / 2, w / 2) : g.createLinearGradient(0, 0, 0, h);
  for (const [o, col] of stops) grad.addColorStop(o, col);
  g.fillStyle = grad; g.fillRect(0, 0, w, h);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t;
}
const addMat = (map, color, opacity = 1) => new THREE.MeshBasicMaterial({ map, color, transparent: true, opacity, blending: THREE.AdditiveBlending, depthWrite: false, depthTest: false, side: THREE.DoubleSide });
const shaftTex = gradientTexture([[0, 'rgba(255,255,255,0)'], [0.5, 'rgba(255,255,255,0.55)'], [1, 'rgba(255,255,255,0)']], 8, 256);
const shafts = [];
const glowTex = gradientTexture([[0, 'rgba(255,255,255,1)'], [0.25, 'rgba(255,255,255,0.35)'], [1, 'rgba(255,255,255,0)']], 256, 256, true);
const back = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), addMat(null, 0xd6f23e, 0)); back.renderOrder = -3; scene.add(back);
const flash = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), addMat(glowTex, 0xe8ff72, 0)); flash.renderOrder = 5; scene.add(flash);
const ringTex = gradientTexture([[0, 'rgba(255,255,255,0)'], [0.9, 'rgba(255,255,255,0)'], [0.955, 'rgba(255,255,255,0.8)'], [0.985, 'rgba(255,255,255,0.15)'], [1, 'rgba(255,255,255,0)']], 256, 256, true);
const ring = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), addMat(ringTex, 0xd6f23e, 0)); ring.renderOrder = 4; scene.add(ring);

// ---------------------------------------------------------------- particles: sparks (streaks) and dust (motes), seeded
const NS = 240, ND = 90;
const spark = [];
seed = 7;
for (let i = 0; i < NS; i++) {
  const a = rnd() * Math.PI * 2, up = (rnd() - 0.3) * 1.2, sp = 60 + Math.pow(rnd(), 1.6) * 360;
  spark.push({ vx: Math.cos(a) * sp * (0.6 + rnd() * 0.6), vy: Math.sin(a) * sp * 0.8 + up * 40, vz: (rnd() - 0.2) * sp * 0.7, life: 0.35 + rnd() * 0.75, w: 0.5 + rnd() * 0.5, hue: rnd() });
}
const dust = [];
seed = 99;
for (let i = 0; i < ND; i++) dust.push({ x: (rnd() - 0.5) * 360, y: (rnd() - 0.5) * 200, z: -120 + rnd() * 240, vx: (rnd() - 0.5) * 6, vy: 4 + rnd() * 8, tw: rnd() * 6.28, a: 0.25 + rnd() * 0.6 });
const sparkGeo = new THREE.BufferGeometry();
sparkGeo.setAttribute('position', new THREE.BufferAttribute(new Float32Array(NS * 2 * 3), 3));
sparkGeo.setAttribute('color', new THREE.BufferAttribute(new Float32Array(NS * 2 * 3), 3));
const sparks = new THREE.LineSegments(sparkGeo, new THREE.LineBasicMaterial({ vertexColors: true, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, depthTest: false }));
sparks.frustumCulled = false; sparks.renderOrder = 6; scene.add(sparks);
const dustGeo = new THREE.BufferGeometry();
dustGeo.setAttribute('position', new THREE.BufferAttribute(new Float32Array(ND * 3), 3));
dustGeo.setAttribute('color', new THREE.BufferAttribute(new Float32Array(ND * 3), 3));
const dotTex = gradientTexture([[0, 'rgba(255,255,255,1)'], [0.4, 'rgba(255,255,255,0.4)'], [1, 'rgba(255,255,255,0)']], 64, 64, true);
const motes = new THREE.Points(dustGeo, new THREE.PointsMaterial({ map: dotTex, size: 5, vertexColors: true, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, sizeAttenuation: true }));
motes.frustumCulled = false; motes.renderOrder = -1; scene.add(motes);

// ---------------------------------------------------------------- post: HDR target, bloom chain, streak, composite
const FS = new THREE.Mesh(new THREE.PlaneGeometry(2, 2));
const FSCAM = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);
const FSSCENE = new THREE.Scene(); FSSCENE.add(FS);
const rt = (w, h, samples = 0) => new THREE.WebGLRenderTarget(w, h, { type: THREE.HalfFloatType, samples, depthBuffer: samples > 0, minFilter: THREE.LinearFilter, magFilter: THREE.LinearFilter, colorSpace: THREE.LinearSRGBColorSpace });
const sceneRT = rt(W, H, 4);
const VERT = 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = vec4(position.xy, 0., 1.); }';
const passMat = (frag, uniforms) => new THREE.ShaderMaterial({ vertexShader: VERT, fragmentShader: frag, uniforms, depthTest: false, depthWrite: false });
function pass(mat, target) { FS.material = mat; renderer.setRenderTarget(target); renderer.render(FSSCENE, FSCAM); }

const brightMat = passMat(`
  varying vec2 vUv; uniform sampler2D tex; uniform float threshold;
  void main(){ vec3 c = texture2D(tex, vUv).rgb; float l = max(c.r, max(c.g, c.b)); float k = max(l - threshold, 0.) / max(l, 1e-4); gl_FragColor = vec4(c * k, 1.); }`,
  { tex: { value: null }, threshold: { value: 0.9 } });
const blurMat = passMat(`
  varying vec2 vUv; uniform sampler2D tex; uniform vec2 dir; // dir = texel step
  void main(){ vec3 s = texture2D(tex, vUv).rgb * 0.227027;
    s += (texture2D(tex, vUv + dir * 1.3846).rgb + texture2D(tex, vUv - dir * 1.3846).rgb) * 0.316216;
    s += (texture2D(tex, vUv + dir * 3.2308).rgb + texture2D(tex, vUv - dir * 3.2308).rgb) * 0.070270;
    gl_FragColor = vec4(s, 1.); }`,
  { tex: { value: null }, dir: { value: new THREE.Vector2() } });
const LV = 5;
const levH = [], levV = [];
for (let i = 0; i < LV; i++) { const w = Math.max(2, W >> (i + 1)), h = Math.max(2, H >> (i + 1)); levH.push(rt(w, h)); levV.push(rt(w, h)); }
const streakW = W >> 2, streakH = H >> 2;
const stH = rt(streakW, streakH), stV = rt(streakW, streakH);
const downMat = passMat('varying vec2 vUv; uniform sampler2D tex; void main(){ gl_FragColor = vec4(texture2D(tex, vUv).rgb, 1.); }', { tex: { value: null } });
const compMat = passMat(`
  varying vec2 vUv;
  uniform sampler2D scene; uniform sampler2D b0, b1, b2, b3, b4, streak;
  uniform float bloom; uniform float streakAmt; uniform float ca; uniform float vig; uniform float fade; uniform vec3 streakTint;
  vec3 knee(vec3 x){ vec3 hi = x - 0.92; return mix(x, 0.92 + 0.5 * (1. - exp(-hi * 2.)), step(0.92, x)); }
  void main(){
    vec2 c = vUv - 0.5; float r2 = dot(c, c);
    vec2 off = c * r2 * ca;
    vec3 col = vec3(texture2D(scene, vUv + off).r, texture2D(scene, vUv).g, texture2D(scene, vUv - off).b);
    vec3 bl = texture2D(b0, vUv).rgb * 1.0 + texture2D(b1, vUv).rgb * 0.9 + texture2D(b2, vUv).rgb * 0.75 + texture2D(b3, vUv).rgb * 0.6 + texture2D(b4, vUv).rgb * 0.45;
    col += bl * bloom;
    col += texture2D(streak, vUv).rgb * streakTint * streakAmt;
    float v = 1. - smoothstep(0.34, 0.62, sqrt(r2) * 1.15) * vig;      // starts beyond the logo; the frame's edge is black
    col = knee(col) * v * fade;
    gl_FragColor = vec4(col, 1.);
    #include <colorspace_fragment>
    // the ground is baked in: "screen" of the picture over the page's ink (#09120F) - the clip is opaque, no blend mode needed in the page
    gl_FragColor.rgb = 1. - (1. - gl_FragColor.rgb) * (1. - vec3(9., 18., 15.) / 255.);
  }`,
  { scene: { value: sceneRT.texture }, b0: { value: levV[0].texture }, b1: { value: levV[1].texture }, b2: { value: levV[2].texture }, b3: { value: levV[3].texture }, b4: { value: levV[4].texture }, streak: { value: stV.texture },
    bloom: { value: 0 }, streakAmt: { value: 0 }, ca: { value: 0 }, vig: { value: 1 }, fade: { value: 1 }, streakTint: { value: new THREE.Vector3(0.85, 1, 0.45) } });

function blurInto(src, hT, vT, scale) {
  blurMat.uniforms.tex.value = src; blurMat.uniforms.dir.value.set(scale / hT.width, 0); pass(blurMat, hT);
  blurMat.uniforms.tex.value = hT.texture; blurMat.uniforms.dir.value.set(0, scale / vT.height); pass(blurMat, vT);
}

// ---------------------------------------------------------------- the picture at time t (seconds on the long clock)
function pose(t, B) {
  const ms = t * 1000;
  const v0 = B.rise[0], v1 = B.rise[1], tp0 = B.tip[0], click = B.click;
  const flat = smooth(B.settle[0], B.settle[1], ms);
  const k = 1 - flat;

  // V: stands up out of the dark - a quarter turn about the vertical axis, rising from below and from far behind
  const vp = easeOut5((ms - v0) / (v1 - v0));
  parts.v.holder.position.set(lerp(-26, 0, vp), lerp(-34, 0, vp) * k, lerp(-210, 0, vp) * k);
  parts.v.holder.rotation.set(lerp(0.5, 0, vp) * k, lerp(-1.5, 0, vp) * k, lerp(-0.18, 0, vp) * k);
  parts.v.holder.visible = ms >= v0 - 5;
  const vGlow = (1 - smooth(v0, v1 + 120, ms)) * 1.1 + pulse(ms, click, 70, 260) * 0.9;

  // tip: from far lower left, accelerating along a bent path, locks in at the click: overshoot along the arm, settle
  const tt = clamp01((ms - tp0) / (click - tp0));
  const tAcc = Math.pow(tt, 2.4);
  const settleT = clamp01((ms - click) / 170);
  const over = Math.sin(settleT * Math.PI) * (1 - settleT) * 4.2 * (ms >= click ? 1 : 0);   // along the arm's axis (up and right)
  const tx = lerp(-150, 0, tAcc) + over * 0.5, ty = lerp(-95, 0, tAcc) + over * 0.87 + Math.sin(tAcc * Math.PI) * 14, tz = lerp(190, 0, tAcc);
  parts.tip.holder.position.set(tx * 1, ty * k, tz * k);
  parts.tip.holder.rotation.set(lerp(-0.9, 0, tAcc) * k, lerp(1.1, 0, tAcc) * k, lerp(0.7, 0, tAcc) * k);
  parts.tip.holder.visible = ms >= tp0;
  const tipGlow = smooth(tp0, click, ms) * 0.55 + pulse(ms, click, 60, 330) * 2.2;

  // letters: up through the baseline (a clipping plane at the bottom of the letters), staggered, with a slight turn that settles
  let lettersDone = true;
  ['e', 'l', 'o', 'x'].forEach((id, i) => {
    const p = easeOut((ms - B.letters[i]) / B.letterDur);
    const h = parts[id].holder;
    h.position.set(0, lerp(-70, 0, p) * (p < 1 ? 1 : 0), lerp(-60, 0, p) * k);
    h.rotation.set(lerp(0.55, 0, p) * k, lerp(i % 2 ? 0.35 : -0.35, 0, p) * k, 0);
    h.visible = ms >= B.letters[i] - 5;
    if (p < 1) lettersDone = false;
  });
  clipLetters.constant = lettersDone ? 400 : 28;
  mats.letter.userData.glowBase = 0;

  // the light that runs over the letters
  const vs = smooth(B.rise[0] + 100, B.tip[0] + 200, ms);
  vLight.position.set(lerp(-200, -10, vs), lerp(70, -10, vs), 60);
  vLight.intensity = Math.sin(Math.PI * clamp01((ms - B.rise[0]) / (B.tip[1] - B.rise[0]))) * 7000 * k;
  const sw = smooth(B.sweep[0], B.sweep[1], ms);
  sweep.position.set(lerp(-170, 130, sw), 30, 70);
  sweep.intensity = (ms >= B.sweep[0] && ms <= B.sweep[1] + 80 ? 1 : 0) * Math.sin(Math.PI * clamp01((ms - B.sweep[0]) / (B.sweep[1] - B.sweep[0]))) * 9000 * k;
  key.intensity = 3.2 * k; rim.intensity = (0.4 + 1.0 * smooth(v0, v1, ms)) * k;
  scene.environmentIntensity = k;
  clickLight.position.set(0, 4, 90);
  clickLight.intensity = pulse(ms, click, 30, 300) * 30000 * k;
  setFlat(mats.mark, flat, 0.12 + vGlow * 0.5 + tipGlow);
  setFlat(mats.letter, flat, 0.10);
  // letters catch the click's light a little: a faint warm emissive pulse
  mats.letter.emissiveIntensity += pulse(ms, click + 60, 40, 340) * 0.22 * k;

  // camera: starts close and a little off-axis, pulls back and turns square-on; a small punch at the click
  const c1 = easeInOut(clamp01((ms - 100) / (click - 100)));                    // push towards the click ...
  const c2 = easeInOut(clamp01((ms - click) / (B.settle[1] - click)));              // ... then pull back to the static frame
  const punch = pulse(ms, click, 20, 170);
  const dist = (ms < click ? lerp(215, 330, c1) : lerp(330, D_FINAL, c2)) - 24 * punch * k;
  const focusX = ms < click ? lerp(-92, -60, c1) : lerp(-60, 0, c2);
  const yaw = (ms < click ? lerp(-0.34, -0.14, c1) : lerp(-0.14, 0, c2)), pitch = (ms < click ? lerp(0.16, 0.08, c1) : lerp(0.08, 0, c2));
  const roll = (ms < click ? lerp(-0.08, -0.03, c1) : lerp(-0.03, 0, c2)) + Math.sin(ms * 0.0011) * 0.004 * k;
  camera.position.set(focusX + Math.sin(yaw) * dist, Math.sin(pitch) * dist, Math.cos(yaw) * Math.cos(pitch) * dist);
  camera.up.set(Math.sin(roll), Math.cos(roll), 0);
  camera.lookAt(focusX, 0, 0);
  camera.fov = FOV; camera.updateProjectionMatrix();

  // a soft backlight behind the mark: comes up with the V, flares with the click, gone when flat
  back.material.map = glowTex; back.material.needsUpdate = true;
  back.position.set(lerp(-60, 0, smooth(B.rise[0], B.settle[0], ms)), 0, -90); back.scale.set(420, 230, 1); back.lookAt(camera.position);
  back.material.opacity = (smooth(80, 800, ms) * 0.075 + pulse(ms, click, 40, 500) * 0.17) * k;
  // flash + ring at the click point (the tip's resting place, world coordinates of the cut)
  const cp = new THREE.Vector3(38.3 - CX + 0, -(12 - CY) + 0, 14);
  const fl = pulse(ms, click, 10, 140);
  flash.position.copy(cp); flash.scale.setScalar(80 + 150 * fl); flash.lookAt(camera.position); flash.material.opacity = fl * 0.55 * k;
  const rp = clamp01((ms - click) / 520);
  ring.position.copy(cp); ring.position.z += 2; ring.scale.setScalar(20 + 330 * easeOut(rp)); ring.lookAt(camera.position); ring.material.opacity = (ms >= click ? Math.pow(1 - rp, 2.6) * 0.26 : 0) * k;

  // sparks: out of the cut, a ballistic arc with drag, fading by their own life; streaks that follow the velocity
  const sp = sparkGeo.attributes.position.array, sc = sparkGeo.attributes.color.array;
  const dt = Math.max(0, (ms - click) / 1000);
  for (let i = 0; i < NS; i++) {
    const q = spark[i], o = i * 6;
    const age = dt / q.life, alive = dt > 0 && age < 1;
    const drag = 1 - Math.exp(-3.2 * dt), kD = 1 / 3.2;                       // x(t) = v * (1 - e^-ct)/c
    const px = q.vx * kD * drag + cp.x, py = q.vy * kD * drag - 90 * dt * dt + cp.y, pz = q.vz * kD * drag + cp.z;
    const vx = q.vx * Math.exp(-3.2 * dt), vy = q.vy * Math.exp(-3.2 * dt) - 180 * dt, vz = q.vz * Math.exp(-3.2 * dt);
    const tail = 0.022 + 0.012 * (1 - age);
    sp[o] = px; sp[o + 1] = py; sp[o + 2] = pz; sp[o + 3] = px - vx * tail; sp[o + 4] = py - vy * tail; sp[o + 5] = pz - vz * tail;
    const a = alive ? Math.pow(1 - age, 1.6) * q.w * 1.8 * k : 0;
    const r = lerp(1, 0.84, q.hue), g = lerp(1, 0.95, q.hue), b = lerp(0.9, 0.24, q.hue);
    sc[o] = r * a; sc[o + 1] = g * a; sc[o + 2] = b * a; sc[o + 3] = r * a * 0.15; sc[o + 4] = g * a * 0.15; sc[o + 5] = b * a * 0.15;
  }
  sparkGeo.attributes.position.needsUpdate = true; sparkGeo.attributes.color.needsUpdate = true;

  // dust: a few slow motes catching the shafts, only while the mark is dark-lit
  const dp = dustGeo.attributes.position.array, dc = dustGeo.attributes.color.array;
  for (let i = 0; i < ND; i++) {
    const q = dust[i];
    dp[i * 3] = q.x + q.vx * t; dp[i * 3 + 1] = ((q.y + q.vy * t + 100) % 200) - 100; dp[i * 3 + 2] = q.z;
    const a = q.a * (0.5 + 0.5 * Math.sin(t * 2.2 + q.tw)) * smooth(0, 500, ms) * k * 0.55;
    dc[i * 3] = a * 0.9; dc[i * 3 + 1] = a; dc[i * 3 + 2] = a * 0.55;
  }
  dustGeo.attributes.position.needsUpdate = true; dustGeo.attributes.color.needsUpdate = true;

  // post
  const hot = pulse(ms, click, 15, 330);
  compMat.uniforms.bloom.value = (0.16 + 0.22 * smooth(v0, v1, ms) + 0.38 * hot) * k;
  compMat.uniforms.streakAmt.value = (0.03 * smooth(v0, v1, ms) + 0.5 * pulse(ms, click, 12, 380)) * k;
  compMat.uniforms.ca.value = (0.12 * pulse(ms, click, 20, 260) + 0.03) * k;
  compMat.uniforms.vig.value = k;
  brightMat.uniforms.threshold.value = 0.78;
}
// a fast rise (a ms) and a smooth fall (b ms) around the moment t0; 0 before it
function pulse(ms, t0, a, b) { const d = ms - t0; if (d < -a) return 0; if (d < 0) return easeIn(1 + d / a); return Math.pow(Math.max(0, 1 - d / b), 2); }

function render() {
  renderer.setRenderTarget(sceneRT); renderer.setClearColor(0x000000, 1); renderer.clear();
  renderer.render(scene, camera);
  brightMat.uniforms.tex.value = sceneRT.texture;
  pass(brightMat, levV[0]);
  blurInto(levV[0].texture, levH[0], levV[0], 1);
  for (let i = 1; i < LV; i++) { downMat.uniforms.tex.value = levV[i - 1].texture; pass(downMat, levH[i]); blurInto(levH[i].texture, levH[i], levV[i], 1.4); }
  // the streak: a long horizontal smear of the brightest parts
  downMat.uniforms.tex.value = levV[0].texture; pass(downMat, stH);
  for (let n = 0; n < 4; n++) {
    blurMat.uniforms.tex.value = n ? stV.texture : stH.texture; blurMat.uniforms.dir.value.set((3 + n * 5) / streakW, 0); pass(blurMat, stV);
    if (n < 3) { downMat.uniforms.tex.value = stV.texture; pass(downMat, stH); }
  }
  renderer.setRenderTarget(null);
  pass(compMat, null);
}

window.__renderAt = (p, variant = 'long') => {
  seed = 1;
  pose((p * BEATS.long.dur) / 1000, BEATS.long);          // the short clip is the same picture on a shorter clock: progress p maps onto the long beats
  render();
  return canvas.toDataURL('image/png');
};
window.__meta = { W, H, K, FOV, D_FINAL };
window.__ready = true;
