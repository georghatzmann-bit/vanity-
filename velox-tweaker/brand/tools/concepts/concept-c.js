// Concept C "Explosionszeichnung" - hardware precision. The wordmark as six machined parts in an exploded assembly view, drawn like
// a technical illustration: orthographic camera (no perspective), flat faces in the brand colours, sides shaded in three fixed tones,
// a chamfer that catches the light. The parts float into their exploded places, the view turns slowly, then the parts slide along
// their assembly axes into one plane - E, L, O, X, the V - each seating with a small machined click; the tip seats last. The view
// arrives exactly square-on: the faces are the flat wordmark.
import * as THREE from 'three';
import * as C from './common.js';
const { W, H, K, CX, CY, INK, CITRUS, BONE, clamp, lerp, seg, SNAP, eInOut, eOut } = C;

const DUR = 2700;
const SS = 2;                                           // supersampling
const DEPTH = 12, BEV = 0.55;
const T_ROT = [100, 2100];
const T_SEAT = { e: 1020, l: 1110, o: 1200, x: 1290, v: 1420, tip: 1800 }, SEAT_DUR = { tip: 260, def: 440 };
const T_FLAT = [2100, 2190];

// ---- renderer (offscreen, 2x), output through a 2D canvas
const glc = document.createElement('canvas'); glc.width = W * SS; glc.height = H * SS;
const renderer = new THREE.WebGLRenderer({ canvas: glc, antialias: true, alpha: false, preserveDrawingBuffer: true });
renderer.setPixelRatio(1); renderer.setSize(W * SS, H * SS, false);
renderer.outputColorSpace = THREE.SRGBColorSpace; renderer.toneMapping = THREE.NoToneMapping;
renderer.setClearColor(new THREE.Color(INK), 1);
const scene = new THREE.Scene();
const cam = new THREE.OrthographicCamera(-W / 2 / K, W / 2 / K, H / 2 / K, -H / 2 / K, 1, 4000);
cam.position.set(0, 0, 1500); cam.lookAt(0, 0, 0);

// ---- geometry: the wordmark's own outlines (world: x right, y up, 1 unit = 1 wordmark unit, centred on the box)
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
const rect = (x, y, w, h) => poly([[x, y], [x + w, y], [x + w, y + h], [x, y + h]]);
const SHAPES = {
  v: poly(C.OUTLINES.v), tip: poly(C.OUTLINES.tip),
  eS: rect(60.52, 0, 11, 56), eA1: rect(71.52, 0, 17, 11), eA2: rect(71.52, 22.5, 13, 11), eA3: rect(71.52, 45, 17, 11),
  lS: rect(96.52, 0, 11, 56), lF: rect(107.52, 45, 15, 11),
  x1: poly([[180.52, 0], [194.27, 0], [224.52, 56], [210.77, 56]]), x2: poly([[210.77, 0], [224.52, 0], [194.27, 56], [180.52, 56]]),
};
{ const a = world(132.52, 56), b = world(172.52, 0), o = rrect(a.x, a.y, b.x, b.y, 12), c = world(143.52, 45), d = world(161.52, 11);
  o.holes.push(new THREE.Path(rrect(c.x, c.y, d.x, d.y, 4).getPoints(12).reverse())); SHAPES.o = o; }
function solid(shape) {
  // the front face keeps the exact outline (bevel offset 0 on the cap side: the chamfer goes inward from the side walls)
  const g = new THREE.ExtrudeGeometry(shape, { depth: DEPTH, bevelEnabled: true, bevelThickness: BEV, bevelSize: BEV, bevelOffset: -BEV, bevelSegments: 1, curveSegments: 24 });
  g.translate(0, 0, -DEPTH - BEV);                     // the front face lies in z = 0
  return g;
}
// faces: exact colour (unlit). Sides: flat-shaded Lambert in fixed light -> three tones, chamfers catch the light
const lights = new THREE.Group(); scene.add(lights);
lights.add(new THREE.AmbientLight(0xffffff, 0.42));
const key = new THREE.DirectionalLight(0xffffff, 0.62); key.position.set(-0.45, -0.55, 0.75); lights.add(key);
const mk = (col) => {
  const cap = new THREE.MeshBasicMaterial({ color: new THREE.Color(col), transparent: true });
  const side = new THREE.MeshLambertMaterial({ color: new THREE.Color(col), flatShading: true, transparent: true });
  return [cap, side];
};
const MAT = { mark: mk(CITRUS), bone: mk(BONE) };
const root = new THREE.Group(); scene.add(root);
// the twelve parts of the wordmark's construction (the bars the SVG is drawn from), each with its exploded offset along its own
// assembly axis (units; z towards the viewer) and the moment it seats. Arms are pulled out sideways like plug-in parts.
const ARMW = [C.ARM[0], -C.ARM[1]];
const PARTS = [
  { id: 'eS', ex: [0, 0, 52], seat: 980 },
  { id: 'lS', ex: [0, 0, 52], seat: 1040 },
  { id: 'eA1', ex: [16, 0, 74], seat: 1110 },
  { id: 'eA2', ex: [20, 0, 74], seat: 1160 },
  { id: 'eA3', ex: [16, 0, 74], seat: 1210 },
  { id: 'lF', ex: [16, 0, 74], seat: 1270 },
  { id: 'o', ex: [0, 0, 60], seat: 1340 },
  { id: 'x1', ex: [0, 0, 56], seat: 1420 },
  { id: 'x2', ex: [0, 0, 84], seat: 1480 },
  { id: 'v', ex: [0, 0, 56], seat: 1590 },
  { id: 'tip', ex: [ARMW[0] * 12, ARMW[1] * 12, 96], seat: 1850, dur: 240 },
];
const IN_ORDER = ['v', 'tip', 'eS', 'eA1', 'eA2', 'eA3', 'lS', 'lF', 'o', 'x1', 'x2'];
const seatMat = new THREE.MeshBasicMaterial({ color: new THREE.Color(C.INK3), transparent: true, depthWrite: false });
const seats = new THREE.Group(); root.add(seats);
for (const p of PARTS) {
  const mats = p.id === 'v' || p.id === 'tip' ? MAT.mark : MAT.bone;
  p.m = new THREE.Mesh(solid(SHAPES[p.id]), mats.map((x) => x.clone())); root.add(p.m);
  p.inAt = 240 + IN_ORDER.indexOf(p.id) * 38;
  const sm = new THREE.Mesh(new THREE.ShapeGeometry(SHAPES[p.id], 24), seatMat); sm.position.z = -DEPTH - BEV - 0.2; seats.add(sm);
}

function pose(t) {
  // view: the ground seen at an angle (the parts lift off it towards the viewer), turning to square-on while they seat
  const r = lerp(1.06, 1, seg(t, 0, 900)) * (1 - eInOut(seg(t, 820, T_ROT[1])));
  const yaw = -0.26 * r, pitch = -0.74 * r;
  const zoom = lerp(0.84, 1, eInOut(seg(t, 700, T_ROT[1])));
  const shift = [lerp(-3, 0, 1 - r), lerp(-28, 0, 1 - r)];
  const P = PARTS.map((p) => {
    const ein = SNAP(seg(t, p.inAt, p.inAt + 560));
    const seat = p.id === 'tip' ? eOut(seg(t, p.seat, p.seat + p.dur), 4) : SNAP(seg(t, p.seat, p.seat + 320));
    const lift = (1 - seat) * (1 + (1 - ein) * 1.6);
    return { pos: [p.ex[0] * lift, p.ex[1] * lift, p.ex[2] * lift], op: clamp(ein * 1.6) };
  });
  return { yaw, pitch, zoom, shift, P, seatOp: C.SOFT(seg(t, 100, 480)) * (1 - seg(t, 1700, 2100)) };
}
function apply(s) {
  root.rotation.set(s.pitch, s.yaw, 0, 'YXZ');
  root.position.set(s.shift[0], s.shift[1], 0);
  cam.zoom = s.zoom; cam.updateProjectionMatrix();
  PARTS.forEach((p, i) => { const q = s.P[i]; p.m.position.set(...q.pos); p.m.material.forEach((m) => { m.opacity = q.op; }); p.m.visible = q.op > 0.002; });
  lights.rotation.copy(root.rotation);
  seatMat.opacity = s.seatOp;
}
// motion blur: projected travel of each part's corners over the half-open shutter
const SHUT = 1000 / 60 * 0.5;
const probe = (s, i) => { apply(s); root.updateMatrixWorld(true); const b = new THREE.Box3().setFromObject(PARTS[i].m); return [b.min, b.max].map((v) => v.clone().project(cam)); };
function travel(t) {
  const a = pose(t - SHUT / 2), b = pose(t + SHUT / 2);
  let m = 0;
  for (let id = 0; id < PARTS.length; id++) { const A = probe(a, id), B = probe(b, id); for (let i = 0; i < 2; i++) m = Math.max(m, Math.hypot((A[i].x - B[i].x) * W / 2, (A[i].y - B[i].y) * H / 2)); }
  return m;
}

const canvas = document.getElementById('c');
const ctx = canvas.getContext('2d', { willReadFrequently: true });
ctx.imageSmoothingEnabled = true; ctx.imageSmoothingQuality = 'high';
function drawAt(c, t) {
  apply(pose(t)); renderer.render(scene, cam);
  c.setTransform(1, 0, 0, 1, 0, 0); c.drawImage(glc, 0, 0, W, H);
  const f = seg(t, T_FLAT[0], T_FLAT[1]);
  if (f > 0) { c.globalAlpha = f; C.drawWordmark(c); c.globalAlpha = 1; }
}
function renderAt(t) {
  if (t >= T_FLAT[1]) { ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.fillStyle = INK; ctx.fillRect(0, 0, W, H); C.drawWordmark(ctx); return canvas.toDataURL('image/png'); }
  const n = Math.min(24, Math.max(1, Math.ceil(travel(t) / 2)));
  C.accumulate(ctx, n, (c, u) => drawAt(c, t + (u - 0.5) * SHUT));
  return canvas.toDataURL('image/png');
}

function sound() {
  return C.renderSound(DUR + 900, (S) => {
    // the parts float in: one soft pneumatic breath, the view's low air bed
    S.noise({ t: 220, dur: 700, f0: 1400, f1: 420, q: 0.8, type: 'lowpass', env: [[120, 0.07], [700, 0]], rev: 0.4 });
    S.noise({ t: 100, dur: 2100, f0: 220, f1: 140, q: 0.6, type: 'lowpass', env: [[500, 0.045], [1600, 0.035], [2100, 0]], rev: 0.3 });
    S.tone({ t: 200, f: 73.4, dur: 1900, gain: 0.045, attack: 500, hold: 700, rev: 0.2 });
    // the cascade: one machined click per part as it seats (stems lower, arms brighter), panned with the part
    const pan = { eS: -0.35, lS: -0.12, eA1: -0.28, eA2: -0.28, eA3: -0.28, lF: -0.08, o: 0.12, x1: 0.36, x2: 0.4, v: -0.6 };
    const f = { eS: 1650, lS: 1750, eA1: 2500, eA2: 2650, eA3: 2500, lF: 2800, o: 1500, x1: 2200, x2: 2350, v: 1350 };
    PARTS.filter((p) => p.id !== 'tip').forEach((p) => {
      const t = p.seat + 95;
      S.klack({ t, f: f[p.id], gain: p.id === 'v' ? 0.12 : 0.075, pan: pan[p.id], rev: 0.2, dur: 70 });
      if (p.id === 'v' || p.id === 'o') S.thump({ t, f: 110, to: 60, dur: 100, gain: 0.12 });
    });
    // the tip seats last: the clearest click, a small low press, then the two notes
    const tt = PARTS[PARTS.length - 1].seat + 55;
    S.klack({ t: tt, f: 2900, gain: 0.15, pan: -0.45, rev: 0.25 });
    S.click({ t: tt, gain: 0.2, f: 2600, ping: 0.3, pan: -0.45 });
    S.thump({ t: tt, f: 140, to: 55, dur: 160, gain: 0.3 });
    S.tone({ t: tt + 90, f: 880, dur: 700, gain: 0.05, attack: 10, rev: 0.6 });
    S.tone({ t: tt + 150, f: 1318.51, dur: 820, gain: 0.038, attack: 12, rev: 0.6 });
  });
}

window.__scene = {
  ready: true, dur: DUR, title: 'Konzept C · Explosionszeichnung (Hardware-Präzision)', renderAt, sound,
  keys: [[180, 'Aufnahmen erscheinen im Boden'], [480, '12 Bauteile schweben ein'], [880, 'Explosionszeichnung steht'], [1060, 'Stämme sitzen'],
    [1200, 'Arme stecken sich ein'], [1380, 'O, dann X'], [1640, 'das V sitzt'], [1840, 'nur die Spitze schwebt'],
    [2010, 'Spitze rastet ein, Ansicht frontal'], [2690, 'Ende: statisches Wortzeichen']],
};
