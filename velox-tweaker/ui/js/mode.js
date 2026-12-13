// VELOX 4: ONE interface, no global mode (docs/V4-ARCHITECTURE.md section 3). Every area opens simple; its deeper part sits
// behind the one "Erweitert" switch of the area (settings.advanced = the hub ids where it is open). This file holds the
// vocabulary that goes with it: the plain words of the simple view, the technical ones of "Erweitert", a plain sentence
// for an error text, and the link that opens the Erweitert part of a page.
import { h } from './ui.js';

/** Plain one-liners for the top bar while an area is in its simple view (Erweitert shows the page's own description). */
export const SIMPLE_DESC = {
  overview: 'Ein Klick – und dein PC ist passend eingestellt',
  games: 'Spiel wählen, boosten, fertig',
  network: 'Eine stabile Verbindung fürs Spielen',
  cleanup: 'Platz schaffen – sicher und mit Vorschau',
  doctor: 'Prüft deinen PC und sagt, was zu tun ist',
  timeline: 'Alles, was VELOX geändert hat – mit Rückgängig',
  tweaks: 'Die empfohlenen Anpassungen für deinen PC',
  settings: 'Aussehen, Start und Sicherheit',
  bios: 'Was du im BIOS für deine Spiele einstellen solltest',
  'bios-update': 'Neues BIOS vom Hersteller – VELOX holt die Datei, du flashst im BIOS'
};

/** Words: the simple view says "Anpassung", Erweitert says "Tweak". */
export function words(simple) {
  return simple
    ? { tweak: 'Anpassung', tweaks: 'Anpassungen', applied: 'angewendet', reverted: 'zurückgenommen', undoTail: 'Mit „Rückgängig“ holst du alles zurück.' }
    : { tweak: 'Tweak', tweaks: 'Tweaks', applied: 'angewendet', reverted: 'zurückgesetzt', undoTail: 'Gesichert – mit „Rückgängig“ zurückholbar.' };
}

/**
 * Plain sentence for an error text in the simple view: the first sentence only, without paths or exit codes, with a way on.
 * Erweitert keeps the technical message.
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

/** The link into the Erweitert part of a page (opens "Erweitert" of that page's area, then the page). */
export function moreControlLink(ctx, page, label = 'Erweitert', opts) {
  const b = h('button', { class: 'more-link', type: 'button', 'data-testid': 'more-control', 'data-to': page, title: 'Öffnet „Erweitert“ in diesem Bereich' }, h('span', { text: label }), h('span', { class: 'more-arrow', 'aria-hidden': 'true', text: '→' }));
  b.addEventListener('click', () => ctx.openAdvanced(page, opts));
  return b;
}
