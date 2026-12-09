/* VELOX website - the hero logo as real 3D geometry ("Schnitt"). Loaded lazily by home.js after the first paint, only
 * when WebGL works and motion is allowed. three.js r170 is vendored in assets/vendor/three (MIT, LICENSE next to it).
 *
 * The two polygons are the ones of brand/mark.svg (same path strings; tests/site-test.mjs compares them), extruded to a
 * solid with flat faces: no bevel, no gloss, no glow. The cut tip is a second mesh that slides along the arm's axis while
 * you scroll and snaps back; the group turns slowly, so the cut is seen from the side. Placement follows the 2D mark
 * (the SVG the page shows without WebGL): one CSS rule decides where the logo sits, this module reads it.
 * Rendering is on demand (only while the scroll value is still settling). */
import * as THREE from '../vendor/three/three.module.min.js';

export const MARK_BODY = 'M10 14L30 56L45.55 26.1L30.55 26.1L30.66 25.89L25 14Z';
export const MARK_TIP = 'M47.73 21.9L56 6L41 6L32.73 21.9Z';
const CX = 33, CY = 31;              // centre of the mark's viewBox (4 0 58 62)
const DEPTH = 13;                    // thickness in mark units
const SLIDE = [2.184, 4.2];          // the tip's step along the arm's axis: from "closed" to its resting place (mark units, y up)

const smooth = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
const lerp = (a, b, t) => a + (b - a) * t;

function shapeOf(d) {
  const n = d.match(/[MLZ]|-?\d*\.?\d+/g), pts = [];
  for (let i = 0; i < n.length; i++) if (n[i] === 'M' || n[i] === 'L') { pts.push([+n[i + 1], +n[i + 2]]); i += 2; }
  const s = new THREE.Shape();
  pts.forEach((p, i) => { const x = p[0] - CX, y = -(p[1] - CY); if (i === 0) s.moveTo(x, y); else s.lineTo(x, y); });
  s.closePath();
  return s;
}

export function createLogo(canvas, stage, markEl, getColor) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true, powerPreference: 'low-power' });
  renderer.setClearColor(0x000000, 0);
  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(30, 1, 10, 4000);
  const group = new THREE.Group();
  scene.add(group);

  const mat = new THREE.MeshLambertMaterial({ color: getColor() });
  const mk = (d) => { const g = new THREE.ExtrudeGeometry(shapeOf(d), { depth: DEPTH, bevelEnabled: false }); g.translate(0, 0, -DEPTH / 2); return new THREE.Mesh(g, mat); };
  const body = mk(MARK_BODY), tip = mk(MARK_TIP);
  group.add(body, tip);
  scene.add(new THREE.AmbientLight(0xffffff, 0.42));
  const key = new THREE.DirectionalLight(0xffffff, 2.6); key.position.set(-70, 80, 110); scene.add(key);
  const fill = new THREE.DirectionalLight(0xffffff, 0.5); fill.position.set(100, -20, 20); scene.add(fill);

  let cw = 1, ch = 1, scale = 1, px = 0, py = 0, want = 0, cur = 0, raf = 0, last = 0, disposed = false, painted = false;

  function place() {
    const w = stage.clientWidth, h = stage.clientHeight;
    if (!w || !h) return;
    const dpr = Math.min(window.devicePixelRatio || 1, w < 720 ? 1.75 : 2);
    cw = w; ch = h;
    renderer.setPixelRatio(dpr);
    renderer.setSize(w, h, false);
    const D = 1200;                                          // camera distance; the field of view makes 1 world unit = 1 css px at z = 0
    camera.fov = 2 * Math.atan(h / 2 / D) * 180 / Math.PI;
    camera.aspect = w / h;
    camera.position.set(0, 0, D);
    camera.updateProjectionMatrix();
    const mr = markEl.getBoundingClientRect(), sr = stage.getBoundingClientRect();   // the 2D mark decides where the logo sits
    scale = (mr.width || 300) / 58;                          // css px per mark unit
    px = mr.left - sr.left + mr.width / 2 - w / 2;
    py = -(mr.top - sr.top + mr.height / 2 - h / 2);
    request();
  }

  function frame(t) {
    raf = 0;
    if (disposed) return;
    const dt = Math.min(0.05, (t - (last || t)) / 1000); last = t;
    cur += (want - cur) * (1 - Math.exp(-14 * dt));          // frame-rate independent catch-up
    const done = Math.abs(want - cur) < 0.0004;
    if (done) cur = want;
    const p = cur;
    const bump = smooth(0.04, 0.3, p) - smooth(0.3, 0.46, p);   // the cut opens, then snaps back
    const a = 1 + 2 * bump;                                    // 1 = resting place, 0 = closed
    tip.position.set(SLIDE[0] * (a - 1), SLIDE[1] * (a - 1), 5 * bump);
    const turn = smooth(0, 0.5, p);
    group.rotation.set(lerp(0.1, -0.1, turn), lerp(-0.42, 0.5, turn), lerp(0, 0.03, turn));
    const exit = smooth(0.36, 0.62, p);                       // the logo steps back and fades while the window arrives
    group.scale.setScalar(scale * (1 + 0.08 * smooth(0, 0.4, p)));
    group.position.set(px, py + exit * ch * 0.08, -exit * 520);
    canvas.style.setProperty('--gl', (1 - smooth(0.42, 0.62, p)).toFixed(3));   // fade the whole canvas (no see-through overlaps)
    renderer.render(scene, camera);
    if (!painted) { painted = true; canvas.classList.add('is-on'); markEl.classList.add('is-off'); }
    if (!done) request();
  }
  function request() { if (!raf && !disposed) raf = requestAnimationFrame(frame); }

  canvas.addEventListener('webglcontextlost', (e) => { e.preventDefault(); canvas.classList.remove('is-on'); markEl.classList.remove('is-off'); disposed = true; });
  place();
  return {
    setProgress(p) { want = p; request(); },
    setColor() { mat.color.set(getColor()); request(); },
    resize: place,
    dispose() { disposed = true; if (raf) cancelAnimationFrame(raf); renderer.dispose(); body.geometry.dispose(); tip.geometry.dispose(); mat.dispose(); canvas.classList.remove('is-on'); markEl.classList.remove('is-off'); },
  };
}
