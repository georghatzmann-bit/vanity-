// VELOX 3: Einfach | Profi. One app, two depths (brand/V3-IDENTITY.md section f): Einfach shows a handful of pages in plain
// words and does things with one click; Profi adds depth to the same pages (the grouped sidebar, the single switches, the
// technical words). The mode is settings.uiMode (core/Common.ps1). This file only holds the vocabulary: which pages Einfach
// shows, what they are called there and the plain words for the things Profi calls by their technical names.
import { h } from './ui.js';

/** The sidebar in Einfach, in this order (six items at most). */
export const EINFACH_NAV = ['overview', 'games', 'network', 'cleanup', 'doctor', 'timeline'];
/** Plain names for the pages in Einfach (Profi keeps the page's own title). */
export const EINFACH_TITLE = { overview: 'Start', games: 'Spiele', network: 'Netzwerk', cleanup: 'Aufräumen', doctor: 'Gesundheit', timeline: 'Verlauf', tweaks: 'Empfehlungen', settings: 'Einstellungen', bios: 'BIOS-Check' };
export const EINFACH_DESC = {
  overview: 'Ein Klick – und dein PC ist passend eingestellt',
  games: 'Spiel wählen, boosten, fertig',
  network: 'Eine stabile Verbindung fürs Spielen',
  cleanup: 'Platz schaffen – sicher und mit Vorschau',
  doctor: 'Prüft deinen PC und sagt, was zu tun ist',
  timeline: 'Alles, was VELOX geändert hat – mit Rückgängig',
  tweaks: 'Die empfohlenen Anpassungen für deinen PC',
  settings: 'Aussehen, Start und Sicherheit',
  bios: 'Was du im BIOS für deine Spiele einstellen solltest'
};
/** Pages that have a real Einfach face. Every other page is a Profi page: opened in Einfach it says so and offers the switch. */
export const EINFACH_PAGES = new Set(EINFACH_NAV.concat(['tweaks', 'settings', 'bios']));
/** Einfach pages that lead to the BIOS-Check (it is not a sidebar item: six at most). */
export const BIOS_DOOR_PAGES = new Set(['games', 'doctor']);

export const modeOf = (settings) => (settings && settings.uiMode === 'profi' ? 'profi' : 'einfach');

/** Words: Einfach says "Anpassung", Profi says "Tweak". */
export function words(einfach) {
  return einfach
    ? { tweak: 'Anpassung', tweaks: 'Anpassungen', applied: 'angewendet', reverted: 'zurückgenommen', undoTail: 'Mit „Rückgängig“ holst du alles zurück.' }
    : { tweak: 'Tweak', tweaks: 'Tweaks', applied: 'angewendet', reverted: 'zurückgesetzt', undoTail: 'Gesichert – mit „Rückgängig“ oder unter „Sicherungen“ zurückholbar.' };
}

/**
 * Plain sentence for an error text in Einfach: the first sentence only, without paths or exit codes, with a way on.
 * Profi keeps the technical message.
 */
export function plainError(msg) {
  const first = String(msg || '').split(/\s\|\s|\r?\n/)[0].trim();
  if (!first) return 'Das hat nicht geklappt. Versuch es bitte noch einmal.';
  let t = first.replace(/[A-Za-z]:\\[^\s"“”]+/g, 'deinem PC').replace(/\b0x[0-9A-Fa-f]{4,}\b/g, '').replace(/\s{2,}/g, ' ').trim();
  if (t.length > 140) t = t.slice(0, 137).replace(/[\s,;:.–-]+$/, '') + ' …';
  if (/administrator|adminrechte|zugriff verweigert|access.*denied/i.test(first)) return 'VELOX braucht dafür Administratorrechte. Starte VELOX bitte über die Verknüpfung „VELOX“ neu.';
  if (/zeit|timeout|time-out|timed out/i.test(first)) return 'Das hat zu lange gedauert. Versuch es bitte noch einmal.';
  return t.endsWith('.') || t.endsWith('!') || t.endsWith('?') ? t : t + '.';
}

/** "Mehr Kontrolle" link: leads into the Profi page (switches to Profi first, says so). */
export function moreControlLink(ctx, page, label = 'Mehr Kontrolle', opts) {
  const b = h('button', { class: 'more-link', type: 'button', 'data-testid': 'more-control', 'data-to': page, title: 'Wechselt auf Profi und öffnet die ausführliche Seite' }, h('span', { text: label }), h('span', { class: 'more-arrow', 'aria-hidden': 'true', text: '→' }));
  b.addEventListener('click', () => ctx.moreControl(page, opts));
  return b;
}

/** The door to the BIOS-Check on the Spiele and Gesundheit pages of Einfach. */
export function biosDoor(ctx) {
  const b = h('button', { class: 'btn btn-secondary btn-sm', type: 'button', 'data-testid': 'bios-door-go', onClick: () => ctx.navigate('bios') }, h('span', { class: 'btn-label', text: 'BIOS-Check ansehen' }));
  return h('section', { class: 'card bios-door', 'data-testid': 'bios-door' },
    h('div', { class: 'bios-door-t' }, h('strong', { text: 'BIOS-Check' }), h('span', { text: 'Arbeitsspeicher-Profil, Resizable BAR, Secure Boot und Co.: Was du im BIOS für deine Spiele einstellen solltest – VELOX liest es aus, ändern tust du es selbst.' })), b);
}
