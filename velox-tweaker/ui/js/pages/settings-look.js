// Einstellungen -> Aussehen (VELOX 2.0, area "Themes & Motion"): colour themes with live preview
// tiles, "Eigene Farbe" (corrected for contrast, ui/js/theme.js), the four motion levels and the
// living background (ui/js/motion.js). Writes settings.theme / themeColor / motion / bgAnim.
import { icon } from '../icons.js';
import { h, toggle, segmented, optionRow, toast, radioKeys, button, badge } from '../ui.js';
import { THEMES, CUSTOM_THEME, themeOf, applyTheme, customTheme, contrast, themeName } from '../theme.js';
import { MOTION_LEVELS, levelOf, userChoseMotion, powerUp } from '../motion.js';

const MOTION_DESC = {
  max: 'Maximal: Seiten wischen herein, Karten leuchten unter der Maus, Erfolge gibt es mit Power-up.',
  normal: 'Normal: dieselben Effekte, nur ruhiger und kürzer.',
  reduced: 'Reduziert: nur sanfte Überblendungen, nichts fliegt oder blinkt.',
  off: 'Aus: keine Animationen – alles erscheint sofort.'
};
const fmt = (n) => n.toFixed(1).replace('.', ',') + ':1';

function preview() {
  return h('div', { class: 'theme-prev', 'aria-hidden': 'true' },
    h('div', { class: 'tp-side' }, h('i'), h('i'), h('i'), h('i')),
    h('div', { class: 'tp-main' },
      h('div', { class: 'tp-card' }, h('span', { class: 'tp-line' }), h('span', { class: 'tp-btn' })),
      h('div', { class: 'tp-bar' }),
      h('div', { class: 'tp-card' }, h('span', { class: 'tp-line' }))));
}

export function lookSection(ctx) {
  const s = () => ctx.settings;
  const osReduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  // ---------- colour themes: every tile IS the theme (its own data-theme), live
  const grid = h('div', { class: 'theme-grid', role: 'radiogroup', 'aria-label': 'Farbthema', 'data-testid': 'theme-grid' });
  const tiles = new Map();
  const mkTile = (t) => {
    const b = h('button', { class: 'theme-tile', type: 'button', role: 'radio', 'aria-checked': 'false', 'data-theme-id': t.id, 'data-theme': t.id, title: t.desc },
      preview(),
      h('span', { class: 'theme-name' }, h('span', { text: t.name }), h('span', { class: 'theme-dots', 'aria-hidden': 'true' }, h('i'), h('i'))),
      h('span', { class: 'theme-desc', text: t.desc }),
      h('span', { class: 'theme-check', 'aria-hidden': 'true' }, icon('check', 13)));
    b.addEventListener('click', (e) => {
      const r = b.getBoundingClientRect();
      const origin = e.clientX || e.clientY ? { x: e.clientX, y: e.clientY } : { x: r.left + r.width / 2, y: r.top + r.height / 2 };
      pick(t.id, t.id === 'custom' ? colorInput.value : themeOf(s()).color, origin);
    });
    tiles.set(t.id, b);
    grid.appendChild(b);
    return b;
  };
  for (const t of THEMES) mkTile(t);
  const customTile = mkTile(CUSTOM_THEME);
  const paintCustomTile = (color) => { for (const [k, v] of Object.entries(customTheme(color).vars)) customTile.style.setProperty(k, v); };
  const mark = (id) => { for (const [tid, b] of tiles) b.setAttribute('aria-checked', String(tid === id)); if (grid.syncRadios) grid.syncRadios(); };
  radioKeys(grid, (b) => b.click());

  let busy = false;
  async function pick(id, color, origin) {
    const prev = themeOf(s());
    if (busy || (prev.id === id && (id !== 'custom' || prev.color === color))) { mark(id); return; }
    busy = true;
    mark(id);
    await applyTheme(id, color, { origin });
    const ok = await ctx.saveSettings({ theme: id, themeColor: color }, { silent: true });
    busy = false;
    if (ok) toast({ type: 'ok', title: 'Farbthema: ' + themeName(id), text: id === 'custom' ? 'Deine Farbe – für gute Lesbarkeit angepasst, wo nötig.' : (THEMES.find(x => x.id === id) || {}).desc });
    else { mark(prev.id); applyTheme(prev.id, prev.color); }
  }

  // ---------- Eigene Farbe
  const colorInput = h('input', { type: 'color', value: themeOf(s()).color, 'aria-label': 'Eigene Farbe wählen', 'data-testid': 'theme-color' });
  const readHex = h('span', { class: 'mono' });
  const readNote = h('span', { class: 'custom-note' });
  const chips = h('div', { class: 'contrast-chips' });
  const showCustom = (color) => {
    const t = customTheme(color);
    const v = t.vars;
    readHex.textContent = t.changed ? color.toUpperCase() + ' → ' + t.accent : t.accent;
    readNote.textContent = t.notes.length ? t.notes.join(' ') : 'Passt so – lesbar ohne Anpassung.';
    chips.replaceChildren(
      badge('Text auf Akzent ' + fmt(contrast(v['--vx-on-signal'], v['--vx-signal'])), 'ok', 'check'),
      badge('Akzent auf Grund ' + fmt(contrast(v['--vx-signal'], v['--vx-ink'])), 'ok', 'check'),
      badge('Schrift ' + fmt(contrast(v['--vx-bone'], v['--vx-ink-2'])), 'ok', 'check'));
    paintCustomTile(color);
  };
  let live = 0;
  colorInput.addEventListener('input', () => {
    if (live) return;
    live = requestAnimationFrame(() => {
      live = 0;
      showCustom(colorInput.value);
      if (themeOf(s()).id === 'custom' || grid.querySelector('[data-theme-id="custom"][aria-checked="true"]')) { mark('custom'); applyTheme('custom', colorInput.value); }
    });
  });
  colorInput.addEventListener('change', () => {
    const r = colorInput.getBoundingClientRect();
    pick('custom', colorInput.value, { x: r.left + r.width / 2, y: r.top + r.height / 2 });
  });
  showCustom(colorInput.value);
  const customRow = h('div', { class: 'custom-row' },
    h('label', { class: 'color-pick', title: 'Eigene Farbe wählen' }, colorInput),
    h('div', { class: 'custom-read' }, readHex, readNote), chips);

  // ---------- motion
  const motion = segmented({
    label: 'Animationen', value: levelOf(s()), cls: 'motion-level', options: MOTION_LEVELS,
    onChange: async (v) => {
      const prev = levelOf(s());
      const ok = await ctx.saveSettings({ motion: v }, { silent: true });
      if (ok) toast({ type: 'ok', title: 'Animationen: ' + MOTION_LEVELS.find(x => x.value === v).label });
      else motion.select(prev);
      motionRow.querySelector('.opt-desc').textContent = motionDesc();
    }
  });
  motion.dataset.testid = 'motion-level';
  const motionDesc = () => MOTION_DESC[levelOf(s())] + (osReduced && !userChoseMotion(s()) ? ' Windows wünscht weniger Bewegung – darum ist „Reduziert“ voreingestellt.' : '');
  const demo = button({ label: 'Vorschau', icon: 'sparkles', size: 'sm', attrs: { 'data-testid': 'powerup-demo', title: 'Zeigt den Erfolgsmoment nach einem Preset oder Tuning' }, onClick: () => {
    const lv = levelOf(s());
    if (lv === 'reduced' || lv === 'off') { toast({ type: 'info', title: 'Animationen sind ' + (lv === 'off' ? 'aus' : 'reduziert'), text: 'Dann gibt es den Erfolgsmoment nur als Meldung.' }); return; }
    powerUp({ label: 'So feiert VELOX einen Erfolg' });
  } });
  const motionRow = optionRow({ icon: 'motion', title: 'Animationen', desc: motionDesc(), control: null });
  motionRow.classList.add('opt-row-stack');
  motionRow.querySelector('.opt-control').append(h('div', { class: 'motion-ctl' }, motion, demo));

  const bg = toggle({ checked: s().bgAnim !== false, label: 'Hintergrund-Animation', cls: 'bg-anim', onChange: async (v) => {
    const ok = await ctx.saveSettings({ bgAnim: v }, { silent: true });
    if (ok) toast({ type: 'ok', title: v ? 'Hintergrund lebt' : 'Hintergrund ruhig' });
    return ok;
  } });

  const el = h('div', { class: 'stack-12' },
    h('div', { class: 'field-label', text: 'Farbthema' }),
    grid,
    customRow,
    motionRow,
    optionRow({ icon: 'layers', title: 'Hintergrund-Animation', desc: 'Ein langsames Leuchten in deinen Themenfarben, schneller während VELOX arbeitet. Pausiert, wenn das Fenster nicht zu sehen ist.', control: bg }));

  function refresh() {
    const t = themeOf(s());
    mark(t.id);
    if (document.activeElement !== colorInput && t.id === 'custom') { colorInput.value = t.color; showCustom(t.color); }
    motion.select(levelOf(s()));
    motionRow.querySelector('.opt-desc').textContent = motionDesc();
    bg.setChecked(s().bgAnim !== false);
  }
  refresh();
  return { el, refresh };
}
