// VELOX progress readout - the installer's progress in the brand's quiet language (VELOX 4.1: no line anywhere).
//
//   import { VeloxTicks } from './brand/ticks.js';        // + <link rel="stylesheet" href="brand/kit.css">
//   const bar = VeloxTicks.mount(intro.slot, { status: 'Dateien werden kopiert' });
//   bar.set(0.42); bar.step('3 / 7'); bar.status('Verknüpfungen werden angelegt');
//   bar.done('Fertig');  /  bar.fail('Kopieren fehlgeschlagen');  bar.destroy();
//
// A status text with a small citrus dot on the left and the tabular percentage on the right ("42 %"). The dot is the
// only moving thing: it breathes (opacity) while the work runs, rests when it is done and turns to the error colour when
// it failed. No track, no bar, no canvas, no requestAnimationFrame loop. The element is a progressbar for assistive
// technology (aria-valuenow follows). Name and API are the 2.x ones, so the installer's code did not change.
const clamp01 = (x) => (x < 0 ? 0 : x > 1 ? 1 : x);

function el(tag, cls, parent, text) {
  const e = document.createElement(tag); if (cls) e.className = cls;
  if (text !== undefined) e.textContent = text;
  if (parent) parent.appendChild(e);
  return e;
}

export function mount(container, opts = {}) {
  const o = { status: '', step: '', ...opts };
  const root = el('div', 'vx-ticks', container);
  root.setAttribute('role', 'progressbar');
  root.setAttribute('aria-valuemin', '0'); root.setAttribute('aria-valuemax', '100'); root.setAttribute('aria-valuenow', '0');
  const meta = el('div', 'vx-ticks-meta', root);
  const dot = el('span', 'vx-ticks-dot', meta); dot.setAttribute('aria-hidden', 'true');
  const statusEl = el('span', 'vx-ticks-status', meta, o.status);
  statusEl.setAttribute('aria-live', 'polite');
  const right = el('span', 'vx-ticks-read', meta);
  const stepEl = el('span', 'vx-ticks-step', right, o.step);
  const pctEl = el('span', 'vx-ticks-pct', right, '0 %');
  let value = 0;
  const show = (p) => { value = clamp01(p); const pc = Math.round(value * 100); pctEl.textContent = pc + ' %'; root.setAttribute('aria-valuenow', String(pc)); };
  show(0);
  root.classList.add('vx-ticks--run');
  return {
    element: root,
    set(p) { root.classList.remove('vx-ticks--done', 'vx-ticks--fail'); root.classList.add('vx-ticks--run'); show(+p || 0); },
    status(text) { statusEl.textContent = String(text); },
    step(text) { stepEl.textContent = text ? String(text) : ''; },
    done(text = 'Fertig') { show(1); root.classList.remove('vx-ticks--run'); root.classList.add('vx-ticks--done'); statusEl.textContent = text; },
    fail(text) { root.classList.remove('vx-ticks--run'); root.classList.add('vx-ticks--fail'); if (text) statusEl.textContent = text; },
    redraw() { /* nothing is measured */ },
    seek(p) { root.classList.add('vx-ticks--seek'); show(+p || 0); },
    get value() { return value; },
    destroy() { root.remove(); },
  };
}

export const VeloxTicks = { mount };
export default VeloxTicks;
