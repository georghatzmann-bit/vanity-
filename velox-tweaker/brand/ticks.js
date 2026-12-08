// VELOX 3 progress line - the installer's progress bar in the brand's hairline language.
//
//   import { VeloxTicks } from './brand/ticks.js';        // + <link rel="stylesheet" href="brand/kit.css">
//   const bar = VeloxTicks.mount(intro.slot, { status: 'Dateien werden kopiert' });
//   bar.set(0.42); bar.step('3 / 7'); bar.status('Verknüpfungen werden angelegt');
//   bar.done('Fertig');  /  bar.fail('Kopieren fehlgeschlagen');  bar.destroy();
//
// A 2 px line: the faint track (28 %) under the filling citrus line. The fill is one element scaled with transform
// (a CSS transition, eased on the compositor - no canvas, no requestAnimationFrame loop, no layout). Status left,
// tabular "42 %" right. Done = the line runs to the end and stays (a quiet "Fertig"); failed = the status colour of
// errors. Name and API are the 2.x ones, so the installer's code did not change.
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
  const statusEl = el('span', 'vx-ticks-status', meta, o.status);
  statusEl.setAttribute('aria-live', 'polite');
  const right = el('span', 'vx-ticks-read', meta);
  const stepEl = el('span', 'vx-ticks-step', right, o.step);
  const pctEl = el('span', 'vx-ticks-pct', right, '0 %');
  const line = el('div', 'vx-ticks-line', root);
  const fill = el('div', 'vx-ticks-fill', line);
  let value = 0;
  const show = (p) => { value = clamp01(p); fill.style.transform = 'scaleX(' + value.toFixed(4) + ')'; const pc = Math.round(value * 100); pctEl.textContent = pc + ' %'; root.setAttribute('aria-valuenow', String(pc)); };
  show(0);
  return {
    element: root,
    set(p) { root.classList.remove('vx-ticks--done', 'vx-ticks--fail'); show(+p || 0); },
    status(text) { statusEl.textContent = String(text); },
    step(text) { stepEl.textContent = text ? String(text) : ''; },
    done(text = 'Fertig') { show(1); root.classList.add('vx-ticks--done'); statusEl.textContent = text; },
    fail(text) { root.classList.add('vx-ticks--fail'); if (text) statusEl.textContent = text; },
    redraw() { /* nothing is measured: the line scales with its box */ },
    seek(p) { root.classList.add('vx-ticks--seek'); show(+p || 0); },
    get value() { return value; },
    destroy() { root.remove(); },
  };
}

export const VeloxTicks = { mount };
export default VeloxTicks;
