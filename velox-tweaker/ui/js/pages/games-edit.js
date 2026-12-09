// Spiele › Bearbeiten und Hinzufügen (Teil der Seite "games", register: ui.components).
// A game is what VELOX detected - unless the player says otherwise: own name, own logo, which engine family it belongs to,
// "forget" (hide / remove) and "add by hand". All of it is the job game-edit (core/Games.ps1), which writes only VELOX's own
// games folder and never touches the game.
import { icon } from '../icons.js';
import { h, clear, button, dialog, confirmDialog, toast } from '../ui.js';
import { coverUrlOf, iconUrlOf, iconSlot, displayName } from '../gamekit.js';

const MAX_BYTES = 2 * 1024 * 1024;   // what the backend takes (core/Games.ps1); a request itself may not exceed 1 MB, so the picture is scaled down first
const MAX_REQUEST = 900000;
const field = (label, input, hint) => h('label', { class: 'ge-field' }, h('span', { class: 'ge-label', text: label }), input, hint ? h('span', { class: 'ge-hint', text: hint }) : null);

function readAsDataUrl(file) {
  return new Promise((resolve, reject) => { const r = new FileReader(); r.onload = () => resolve(String(r.result)); r.onerror = () => reject(new Error('Die Datei lässt sich nicht lesen.')); r.readAsDataURL(file); });
}
function loadImage(url) {
  return new Promise((resolve, reject) => { const i = new Image(); i.onload = () => resolve(i); i.onerror = () => reject(new Error('Das ist kein Bild, das VELOX anzeigen kann.')); i.src = url; });
}
/** A picked image -> a data URL the backend takes (PNG, longest side shrunk until the request is small enough). Throws a plain German sentence. */
export async function prepareLogo(file, limits = {}) {
  const name = String(file.name || '');
  if (file.type === 'image/svg+xml' || /\.svg$/i.test(name)) throw new Error('SVG nimmt VELOX nicht (solche Dateien können Code enthalten). Nimm PNG, JPG, WebP, GIF, BMP oder ICO.');
  if (!/^image\//.test(file.type) && !/\.(png|jpe?g|gif|webp|bmp|ico)$/i.test(name)) throw new Error('Das ist kein Bild. Nimm PNG, JPG, WebP, GIF, BMP oder ICO.');
  if (file.size > (limits.maxBytes || MAX_BYTES)) throw new Error('Das Bild ist größer als 2 MB.');
  const img = await loadImage(await readAsDataUrl(file));
  const w = img.naturalWidth || img.width, hgt = img.naturalHeight || img.height;
  if (Math.min(w, hgt) < (limits.minPx || 16)) throw new Error('Das Bild ist zu klein (mindestens 16 × 16 Pixel).');
  for (const max of [512, 384, 256, 160]) {
    const k = Math.min(1, max / Math.max(w, hgt));
    const c = document.createElement('canvas');
    c.width = Math.max(16, Math.round(w * k)); c.height = Math.max(16, Math.round(hgt * k));
    c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
    const out = c.toDataURL('image/png');
    if (out.length <= MAX_REQUEST) return out;
  }
  throw new Error('Das Bild lässt sich nicht klein genug machen. Nimm ein einfacheres Bild.');
}

function familySelect(ctx, g) {
  const sel = h('select', { class: 'input', 'aria-label': 'Engine-Familie', 'data-testid': 'game-edit-family' });
  const fams = (ctx.cache.gameFamilies || (ctx.cache.gamesState && ctx.cache.gamesState.families) || []);
  sel.appendChild(h('option', { value: 'auto', text: g && g.autoFamilyName ? 'Automatisch (' + g.autoFamilyName + ')' : 'Automatisch erkennen' }));
  for (const f of fams) sel.appendChild(h('option', { value: f.id, text: f.name }));
  return sel;
}

// ------------------------------------------------------------------ edit
export function openEdit(ctx, g, { onChange, onRemove } = {}) {
  const S = { logoData: null, logoClear: false };
  const name = h('input', { class: 'input', type: 'text', value: g.own && g.own.name ? g.name : (g.autoName || g.name), placeholder: g.autoName || g.name, maxlength: 60, 'aria-label': 'Name des Spiels', 'data-testid': 'game-edit-name', spellcheck: 'false' });
  const fam = familySelect(ctx, g);
  fam.value = g.own && g.own.family ? g.family : 'auto';
  const logoSlot = h('div', { class: 'ge-logo', 'aria-hidden': 'true' });
  const fileInput = h('input', { type: 'file', accept: 'image/png,image/jpeg,image/gif,image/webp,image/bmp,image/x-icon,.ico', hidden: true, 'data-testid': 'game-edit-logo-file', 'aria-label': 'Logo-Datei' });
  const clearBtn = button({ label: 'Logo entfernen', variant: 'ghost', size: 'sm', attrs: { 'data-testid': 'game-edit-logo-clear' }, onClick: () => { S.logoData = null; S.logoClear = true; paintLogo(); } });
  const err = h('p', { class: 'ge-error', role: 'alert', hidden: true });
  function paintLogo() {
    clear(logoSlot);
    if (S.logoData) logoSlot.appendChild(h('img', { src: S.logoData, alt: '' }));
    else if (S.logoClear) logoSlot.appendChild(iconSlot({ name: displayName(g) }, null));
    else logoSlot.appendChild(iconSlot(g, iconUrlOf(g) || coverUrlOf(g)));
    clearBtn.hidden = !(S.logoData || (g.own && g.own.logo && !S.logoClear));
  }
  fileInput.addEventListener('change', async () => {
    const f = fileInput.files && fileInput.files[0];
    fileInput.value = '';
    if (!f) return;
    err.hidden = true;
    try { S.logoData = await prepareLogo(f, ctx.cache.gamesState && ctx.cache.gamesState.logo); S.logoClear = false; paintLogo(); }
    catch (e) { err.textContent = e.message; err.hidden = false; }
  });
  paintLogo();
  const pickBtn = button({ label: 'Logo wählen …', icon: 'upload', variant: 'secondary', size: 'sm', attrs: { 'data-testid': 'game-edit-logo-pick' }, onClick: () => fileInput.click() });

  const body = h('div', { class: 'ge', 'data-testid': 'game-edit' },
    field('Name', name, g.autoName && g.autoName !== name.value ? 'Erkannt als: ' + g.autoName : 'Leer lassen, dann nimmt VELOX den erkannten Namen.'),
    h('div', { class: 'ge-field' }, h('span', { class: 'ge-label', text: 'Logo' }),
      h('div', { class: 'ge-logo-row' }, logoSlot, h('div', { class: 'ge-logo-actions' }, pickBtn, clearBtn, fileInput, h('span', { class: 'ge-hint', text: 'PNG, JPG, WebP, GIF, BMP oder ICO bis 2 MB. Es ersetzt das Titelbild dieser Karte.' })))),
    err,
    field('Engine-Familie', fam, 'Bestimmt, welche Einstellungen VELOX für dieses Spiel kennt. Normalerweise stimmt „Automatisch“.'),
    h('p', { class: 'ge-path mono', text: g.path, title: g.path }));

  let entry;
  async function op(params) {
    const j = await ctx.runJob('game-edit', Object.assign({ id: g.id }, params), { overlay: false, quiet: true });
    if (!j || j.status !== 'done' || !j.result) return null;
    return j.result;
  }
  const save = button({ label: 'Speichern', variant: 'primary', attrs: { 'data-testid': 'game-edit-save' }, onClick: async () => {
    save.disabled = true; save.setAttribute('aria-busy', 'true');
    try {
      let game = null;
      const detected = g.autoName || g.name;
      const startedWith = g.own && g.own.name ? g.name : detected;
      const want = name.value.trim() || detected;
      if (want !== startedWith) { const r = await op({ op: 'rename', name: want === detected ? '' : want }); if (!r) return; game = r.game || game; }
      if (S.logoData) { const r = await op({ op: 'logo', data: S.logoData }); if (!r) return; game = r.game || game; }
      else if (S.logoClear) { const r = await op({ op: 'logo-clear' }); if (!r) return; game = r.game || game; }
      const wantFam = fam.value;
      const curFam = g.own && g.own.family ? g.family : 'auto';
      if (wantFam !== curFam) { const r = await op({ op: 'family', family: wantFam }); if (!r) return; game = r.game || game; }
      if (game && onChange) onChange(game);
      entry.close(true);
      if (game) toast({ type: 'ok', title: 'Gespeichert', text: displayName(game) + ' wurde angepasst.' });
    } finally { save.disabled = false; save.removeAttribute('aria-busy'); }
  } });
  const cancel = button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-action': 'cancel' }, onClick: () => entry.close(false) });
  const reset = button({ label: 'Zurücksetzen', icon: 'undo', variant: 'ghost', attrs: { 'data-testid': 'game-edit-reset', title: 'Eigenen Namen, eigenes Logo und eigene Familie vergessen' }, onClick: async () => {
    const r = await op({ op: 'reset' });
    if (r && r.game) { if (onChange) onChange(r.game); entry.close(true); toast({ type: 'ok', title: 'Zurückgesetzt', text: 'Name, Logo und Familie sind wieder die erkannten.' }); }
  } });
  reset.hidden = !(g.own && (g.own.name || g.own.logo || g.own.family));
  const forget = button({ label: g.source === 'manual' ? 'Aus der Liste entfernen' : 'Ausblenden', icon: 'trash', variant: 'ghost', cls: 'ge-forget', attrs: { 'data-testid': 'game-edit-forget' }, onClick: async () => {
    const manual = g.source === 'manual';
    const yes = await confirmDialog({ title: manual ? 'Spiel aus der Liste entfernen?' : 'Spiel ausblenden?', text: manual ? 'VELOX vergisst, dass du es hinzugefügt hast. Das Spiel und seine Dateien bleiben unverändert.' : 'VELOX zeigt dieses Spiel nicht mehr an. Das Spiel und seine Dateien bleiben unverändert. Du kannst es später wieder einblenden.', confirmLabel: manual ? 'Entfernen' : 'Ausblenden', danger: true });
    if (!yes) return;
    const r = await op({ op: 'forget' });
    if (r) { if (onRemove) onRemove(g); entry.close(true); toast({ type: 'ok', title: manual ? 'Entfernt' : 'Ausgeblendet', text: displayName(g) + (manual ? ' ist nicht mehr in der Liste.' : ' ist ausgeblendet.') }); }
  } });
  entry = dialog({ title: 'Spiel bearbeiten', text: displayName(g), icon: 'gamepad', body, footer: [forget, reset, cancel, save], label: 'Spiel bearbeiten: ' + displayName(g) });
  return entry;
}

// ------------------------------------------------------------------ add by hand
export function openAdd(ctx, { path = '', onAdded } = {}) {
  const input = h('input', { class: 'input mono', type: 'text', placeholder: 'C:\\Spiele\\MeinSpiel\\spiel.exe', 'aria-label': 'Pfad zur .exe-Datei', spellcheck: 'false', 'data-testid': 'game-path', value: path });
  const name = h('input', { class: 'input', type: 'text', maxlength: 60, placeholder: 'Wird aus dem Dateinamen gemacht', 'aria-label': 'Name (optional)', 'data-testid': 'game-add-name', spellcheck: 'false' });
  const fam = familySelect(ctx, null);
  const pick = button({ label: 'Datei wählen …', icon: 'folder', variant: 'secondary', attrs: { 'data-testid': 'game-pick' }, onClick: async () => {
    const job = await ctx.runJob('pick-file', {}, { overlay: false, quiet: true });
    if (!job || job.status !== 'done') return;
    const p = job.result && job.result.path;
    if (!p) { toast({ type: 'info', title: 'Keine Datei gewählt', text: ctx.mode.simulate ? 'Im Testmodus gibt es keinen Dateidialog. Gib den Pfad einfach ein.' : 'Du kannst den Pfad auch eintippen.' }); input.focus(); return; }
    input.value = p; input.focus();
  } });
  const go = button({ label: 'Hinzufügen', icon: 'plus', variant: 'primary', attrs: { 'data-testid': 'game-add-go' }, onClick: () => submit() });
  const cancel = button({ label: 'Abbrechen', variant: 'ghost', attrs: { 'data-action': 'cancel' }, onClick: () => entry.close(false) });
  const body = h('div', { class: 'ge', 'data-testid': 'game-add' },
    h('div', { class: 'ge-field' }, h('span', { class: 'ge-label', text: 'Programmdatei (.exe)' }), h('div', { class: 'ge-path-row' }, input, pick)),
    field('Name (optional)', name),
    field('Engine-Familie', fam, 'Normalerweise stimmt „Automatisch“ – VELOX erkennt die Engine an den Dateien des Spiels.'));
  input.addEventListener('keydown', (e) => { if (e.key === 'Enter') submit(); });
  let entry;
  async function submit() {
    const p = input.value.trim().replace(/^"(.*)"$/, '$1');
    if (!p) { toast({ type: 'warn', title: 'Kein Pfad', text: 'Gib den vollständigen Pfad zur .exe-Datei ein.' }); input.focus(); return; }
    if (!/\.exe$/i.test(p)) { toast({ type: 'warn', title: 'Keine .exe-Datei', text: 'Der Pfad muss auf eine .exe-Datei zeigen.' }); input.focus(); return; }
    go.disabled = true; go.setAttribute('aria-busy', 'true');
    try {
      const params = { op: 'add', path: p };
      if (name.value.trim()) params.name = name.value.trim();
      if (fam.value !== 'auto') params.family = fam.value;
      const j = await ctx.runJob('game-edit', params, { overlay: false, quiet: true });
      if (!j || j.status !== 'done' || !j.result || !j.result.game) return;
      entry.close(true);
      if (onAdded) onAdded(j.result.game);
      toast({ type: 'ok', title: displayName(j.result.game) + ' hinzugefügt', text: j.result.message || 'Tippe auf „Boosten“ oder öffne die Einstellungen des Spiels.' });
    } finally { go.disabled = false; go.removeAttribute('aria-busy'); }
  }
  entry = dialog({ title: 'Spiel hinzufügen', text: 'Für Spiele, die VELOX nicht von selbst findet.', icon: 'plus', body, footer: [cancel, go], label: 'Spiel hinzufügen' });
  return entry;
}
