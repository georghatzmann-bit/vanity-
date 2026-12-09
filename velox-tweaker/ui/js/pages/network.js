// Netzwerk (VELOX 3, Einfach): the page the Netzwerk-Optimierer will fill. Until then it says so honestly and leads to
// what exists today: the measurements of the Gaming Lab (Ping, Bufferbloat, DNS-Vergleich) and the network tweaks.
import { icon } from '../icons.js';
import { h, button, append } from '../ui.js';

export default {
  id: 'network', title: 'Netzwerk', icon: 'wifi', desc: 'Eine stabile Verbindung fürs Spielen', keywords: 'netzwerk internet ping dns lag verbindung wlan router',
  mount(el, ctx) {
    const door = (ic, title, text, label, onClick, testid) => h('div', { class: 'net-door' },
      h('span', { class: 'net-door-ic' }, icon(ic, 20)),
      h('div', { class: 'net-door-t' }, h('strong', { text: title }), h('span', { text })),
      button({ label, variant: 'secondary', size: 'sm', iconRight: 'arrowRight', onClick, attrs: { 'data-testid': testid } }));
    append(el,
      h('section', { class: 'card net-hero', 'data-testid': 'network-hero' },
        h('div', { class: 'net-mark', 'aria-hidden': 'true' }, icon('wifi', 26)),
        h('h2', { class: 'net-title', text: 'Der Netzwerk-Optimierer kommt bald.' }),
        h('p', { class: 'net-lead', text: 'Er wird deine Verbindung prüfen und mit einem Klick passend einstellen – genauso wie „PC optimieren“. Bis dahin gibt es schon die Messungen und die Netzwerk-Anpassungen.' })),
      h('section', { class: 'card net-doors' },
        door('gauge', 'Verbindung messen', 'Ping, Verzögerung beim Download (Bufferbloat) und der schnellste DNS-Server – im Gaming Lab.', 'Messen', () => ctx.moreControl('lab', { tab: 'net' }), 'network-lab'),
        door('sliders', 'Netzwerk-Anpassungen', 'Alle Einstellungen rund ums Netzwerk einzeln ansehen und wählen.', 'Ansehen', () => ctx.moreControl('tweaks', { category: 'network' }), 'network-tweaks')));
  }
};
