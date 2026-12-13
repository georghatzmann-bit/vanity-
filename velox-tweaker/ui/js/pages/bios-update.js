// BIOS-Update (VELOX 4.2.3) - the second tab of the area "BIOS" (data/register.json, capability bios.update). One card: is there a newer BIOS
// (official source of the vendor), what changes, and the way to it. ASUS / MSI / Gigabyte / ASRock: VELOX downloads the file itself, honestly
// (bios-file-fetch); only when the vendor says no, its exact BIOS page opens in the normal browser and ONE click on Download is left - VELOX watches
// the download folder and the sticks by itself, checks the file, asks once before it erases the stick, restarts into the BIOS and checks the version
// afterwards. Dell / HP / Lenovo: the vendor's own update tool. VELOX never flashes a mainboard itself.
// The card is built by bios-auto.js (part 'update') with bios-flash.js; this module is only the page around it.
import { h, append, stagger } from '../ui.js';
import { mountBiosAuto } from './bios-auto.js';
import { rebootIntoBios } from './bios-flash.js';

export default {
  id: 'bios-update', title: 'BIOS-Update', icon: 'download', desc: 'Neues BIOS vom Hersteller – VELOX holt, prüft und bereitet den Stick vor',
  keywords: 'bios update flash stick usb q-flash ez flash m-flash instant flash download firmware version',
  mount(el, ctx) {
    const auto = mountBiosAuto(ctx, {
      part: 'update',
      getFacts: () => (ctx.cache.bios && ctx.cache.bios.facts) || null,
      onFactsChanged: () => { ctx.cache.bios = null; },
      // the guide without Claude Code offers "Neustart ins BIOS" too - the plain restart into the firmware, the stick stays plugged in
      reboot: () => rebootIntoBios(ctx, { vendorName: '', flashName: '', keys: [], bitlocker: false }),
      showQr: null, printList: null
    });
    append(el,
      h('p', { class: 'bs-intro muted', 'data-testid': 'bios-update-intro', text: ctx.isSimple() ? 'VELOX flasht nie selbst: es holt die Datei, prüft sie und legt sie auf einen Stick – den letzten Druck im BIOS machst du.' : 'VELOX flasht nie selbst. Erweitert zeigt zusätzlich den Flashback-Weg, Dateiname, Prüfsumme und Quelle.' }),
      auto.pendingEl,
      auto.updateEl);
    stagger(el, ':scope > *');
    const go = () => { if (el.isConnected) auto.start(); };
    if (ctx.busy) ctx.whenIdle(go); else setTimeout(go, 0);
    return { destroy: () => auto.stop() };
  }
};
