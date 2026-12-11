// Concept D "Eloxal" - material and light, product-film style. The wordmark as solid machined aluminium: the V and its tip anodized
// citrus, E L O X natural anodized (silver-white), brushed, with a diamond-cut chamfer on every edge. One static studio (a front fill,
// an overhead box, one tall strip on the right, a rim on the left); nothing in the light moves. The OBJECT turns: it starts turned
// away in the dark, only its edges catch the light; as it turns towards us the strip passes once over its faces (the one gleam,
// made by the turn, not by a moving light), and as it arrives square-on the faces fill with their colour. Then it is the flat
// wordmark. Long lens, slow, one move.
import * as THREE from 'three';
import * as C from './common.js';
const { W, H, K, CX, CY, INK, CITRUS, BONE, clamp, lerp, seg, eInOut } = C;

const DUR = 2800;
const SS = 2;
const DEPTH = 10, BEV = 0.9;
const T_MOVE = [0, 2250], T_DISSOLVE = [2140, 2400];
const FOV = 14, DIST = (H / K / 2) / Math.tan(FOV / 2 * Math.PI / 180);

const glc = document.createElement('canvas'); glc.width = W * SS; glc.height = H * SS;
const renderer = new THREE.WebGLRenderer({ canvas: glc, antialias: true, alpha: false, preserveDrawingBuffer: true });
renderer.setPixelRatio(1); renderer.setSize(W * SS, H * SS, false);
renderer.outputColorSpace = THREE.SRGBColorSpace; renderer.toneMapping = THREE.NoToneMapping;
renderer.setClearColor(new THREE.Color(INK), 1);
const scene = new THREE.Scene();
const cam = new THREE.PerspectiveCamera(FOV, W / H, 50, 5000);

// ---- the studio (static): emissive boxes around the object, prefiltered once
{
  const env = new THREE.Scene(); env.background = new THREE.Color(0x000000);
  const box = (w, h, az, el, dist, rad) => {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ color: new THREE.Color().setRGB(rad, rad, rad * 0.97), side: THREE.DoubleSide }));
    const a = az * Math.PI / 180, e = el * Math.PI / 180;
    m.position.set(dist * Math.sin(a) * Math.cos(e), dist * Math.sin(e), dist * Math.cos(a) * Math.cos(e)); m.lookAt(0, 0, 0); env.add(m);
  };
  box(96, 84, 0, 3, 150, 1.0);          // front fill (behind the camera): square-on faces read exactly their colour
  box(220, 90, 0, 78, 150, 1.5);        // overhead: top chamfers
  box(12, 260, 50, 6, 150, 3.0);        // the strip: the one gleam as the faces turn through it
  box(18, 240, -112, 4, 150, 3.2);      // rim, behind left: edge light in the dark start
  box(260, 60, 0, -70, 150, 0.22);      // a dim floor bounce
  const pm = new THREE.PMREMGenerator(renderer);
  scene.environment = pm.fromScene(env, 0.018, 1, 1000).texture; pm.dispose();   // (far plane: the boxes stand at 150)
}

// ---- brushed finish: fine horizontal streaks in the roughness (seeded)
function brushed() {
  const c = document.createElement('canvas'); c.width = c.height = 512;
  const x = c.getContext('2d'), img = x.createImageData(512, 512), r = C.rng(77);
  const rows = new Float32Array(512); for (let y = 0; y < 512; y++) rows[y] = r();
  for (let y = 0; y < 512; y++) for (let i = 0; i < 512; i++) {
    const v = 0.78 + 0.16 * rows[y] + 0.06 * r() + 0.06 * Math.sin((i + rows[(y + 7) % 512] * 900) * 0.013);
    const o = (y * 512 + i) * 4; img.data[o] = img.data[o + 1] = img.data[o + 2] = Math.round(clamp(v) * 255); img.data[o + 3] = 255;
  }
  x.putImageData(img, 0, 0);
  const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(1 / 70, 1 / 18); t.anisotropy = 8;
  return t;
}
const BR = brushed();
const metal = (hex, rough) => new THREE.MeshPhysicalMaterial({ color: new THREE.Color(hex), metalness: 1, roughness: rough, roughnessMap: BR, envMapIntensity: 1 });
const MAT = { mark: metal(CITRUS, 0.2), bone: metal(BONE, 0.24) };

// ---- geometry
const world = (x, y) => new THREE.Vector2(x - CX, -(y - CY));
function poly(pts) { const s = new THREE.Shape(); pts.forEach(([x, y], i) => { const p = world(x, y); i ? s.lineTo(p.x, p.y) : s.moveTo(p.x, p.y); }); s.closePath(); return s; }
function rrect(x0, y0, x1, y1, r) {
  const s = new THREE.Shape();
  s.moveTo(x0 + r, y0); s.lineTo(x1 - r, y0); s.absarc(x1 - r, y0 + r, r, -Math.PI / 2, 0, false);
  s.lineTo(x1, y1 - r); s.absarc(x1 - r, y1 - r, r, 0, Math.PI / 2, false);
  s.lineTo(x0 + r, y1); s.absarc(x0 + r, y1 - r, r, Math.PI / 2, Math.PI, false);
  s.lineTo(x0, y0 + r); s.absarc(x0 + r, y0 + r, r, Math.PI, 1.5 * Math.PI, false);
  return s;
}
const SHAPES = { v: poly(C.OUTLINES.v), tip: poly(C.OUTLINES.tip), e: poly(C.OUTLINES.e), l: poly(C.OUTLINES.l), x: poly(C.OUTLINES.x) };
{ const a = world(132.52, 56), b = world(172.52, 0), o = rrect(a.x, a.y, b.x, b.y, 12), c = world(143.52, 45), d = world(161.52, 11);
  o.holes.push(new THREE.Path(rrect(c.x, c.y, d.x, d.y, 4).getPoints(14).reverse())); SHAPES.o = o; }
const solid = (shape) => { const g = new THREE.ExtrudeGeometry(shape, { depth: DEPTH, bevelEnabled: true, bevelThickness: BEV, bevelSize: BEV, bevelOffset: -BEV, bevelSegments: 1, curveSegments: 28 }); g.translate(0, 0, -DEPTH - BEV); return g; };
// pivot through the V: the word swings in around its first letter
const PIV = 20 - CX;
const pivot = new THREE.Group(); pivot.position.x = PIV; scene.add(pivot);
const body = new THREE.Group(); body.position.x = -PIV; pivot.add(body);
for (const id of ['v', 'tip', 'e', 'l', 'o', 'x']) body.add(new THREE.Mesh(solid(SHAPES[id]), id === 'v' || id === 'tip' ? MAT.mark : MAT.bone));

function pose(t) {
  const u = eInOut(seg(t, T_MOVE[0], T_MOVE[1]));
  const v = C.SOFT(seg(t, T_MOVE[0], T_MOVE[1]));
  return {
    yaw: lerp(42, 0, u) * Math.PI / 180,
    pitch: lerp(-9, 0, u) * Math.PI / 180,
    near: lerp(1.95, 1, v),                         // the camera is closer at first, pulls back to the final framing
    look: [lerp(PIV + 12, 0, v), lerp(3, 0, v)],
    light: eInOut(seg(t, 0, 900)),                 // the studio comes up from black
  };
}
function apply(p) {
  pivot.rotation.set(p.pitch, p.yaw, 0, 'YXZ');
  cam.position.set(p.look[0], p.look[1], DIST / p.near); cam.lookAt(p.look[0], p.look[1], 0); cam.updateProjectionMatrix();
  scene.environmentIntensity = p.light;
}

const SHUT = 1000 / 60 * 0.5;
const canvas = document.getElementById('c');
const ctx = canvas.getContext('2d', { willReadFrequently: true });
ctx.imageSmoothingEnabled = true; ctx.imageSmoothingQuality = 'high';
function drawAt(c, t) {
  apply(pose(t)); renderer.render(scene, cam);
  c.setTransform(1, 0, 0, 1, 0, 0); c.drawImage(glc, 0, 0, W, H);
  const f = C.SOFT(seg(t, T_DISSOLVE[0], T_DISSOLVE[1]));
  if (f > 0) { c.globalAlpha = f; c.fillStyle = INK; c.fillRect(0, 0, W, H); C.drawWordmark(c); c.globalAlpha = 1; }
}
function renderAt(t) {
  if (t >= T_DISSOLVE[1]) { ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.fillStyle = INK; ctx.fillRect(0, 0, W, H); C.drawWordmark(ctx); return canvas.toDataURL('image/png'); }
  // slow move: 4 sub-frames are enough for a soft, filmic shutter
  C.accumulate(ctx, 4, (c, u) => drawAt(c, t + (u - 0.5) * SHUT));
  return canvas.toDataURL('image/png');
}

function sound() {
  return C.renderSound(DUR + 1000, (S) => {
    // the studio comes up: a low, warm bed (two sines a fifth apart) and soft air
    S.tone({ t: 0, f: 55, dur: 2500, gain: 0.07, attack: 700, hold: 900, rev: 0.25 });
    S.tone({ t: 120, f: 82.41, dur: 2300, gain: 0.04, attack: 800, hold: 700, rev: 0.35 });
    S.noise({ t: 0, dur: 2300, f0: 500, f1: 900, q: 0.5, type: 'lowpass', env: [[700, 0.035], [1700, 0.03], [2300, 0]], rev: 0.4 });
    // the gleam: a soft metallic shimmer that blooms and goes, as the strip crosses the faces
    [[1318.5, 0.018], [1975.5, 0.012], [2637, 0.008], [3951, 0.005]].forEach(([f, g], i) => S.tone({ t: 820 + i * 25, f, dur: 1100, gain: g, attack: 260, hold: 120, rev: 0.8, pan: 0.3 - i * 0.15 }));
    S.noise({ t: 760, dur: 700, f0: 5200, f1: 7800, q: 1.2, env: [[260, 0.018], [700, 0]], pan: 0.4, panTo: -0.3, rev: 0.6 });
    // arrival: one muted, deep "thock" as it settles square-on, then the two notes
    S.thump({ t: 2130, f: 96, to: 48, dur: 260, gain: 0.3 });
    S.noise({ t: 2130, dur: 40, f0: 1400, f1: 700, q: 0.8, type: 'lowpass', env: [[2, 0.12], [40, 0]], rev: 0.2 });
    S.tone({ t: 2200, f: 880, dur: 800, gain: 0.05, attack: 14, rev: 0.6 });
    S.tone({ t: 2270, f: 1318.51, dur: 900, gain: 0.038, attack: 16, rev: 0.6 });
  });
}

window.__scene = {
  ready: true, dur: DUR, title: 'Konzept D · Eloxal (Material und Licht, Produktfilm)', renderAt, sound,
  keys: [[150, 'Dunkel, das Studio geht an'], [420, 'nur Kanten fangen Licht'], [700, 'das Objekt dreht sich zu uns'], [950, 'der eine Glanz'],
    [1200, 'Glanz läuft aus'], [1500, 'Flächen füllen sich'], [1850, 'fast frontal'], [2150, 'frontal, volle Farbe'],
    [2300, 'wird flach'], [2790, 'Ende: statisches Wortzeichen']],
};
