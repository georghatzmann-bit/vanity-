// Start: the state line, "PC optimieren", the two other ways in and the Spiele-Boost (home.js). "Erweitert" adds what
// the scan found (the system cards, mainboard and BIOS) and three numbers with links to their owners. VELOX 4 took the
// PC-Score card (now on Gesundheit), the findings (KI-Vorschlag) and the ten quick tiles (a second navigation) away.
import { icon } from '../icons.js';
import { h, clear, countUp, fmtRelative, fmtDate, fmtNumber, stagger, badge, append } from '../ui.js';
import { api } from '../api.js';
// ---- VELOX 3: the Start page (state line, PC optimieren, Spiele-Boost)
import { mountHome } from './home.js';

const pick = (...v) => v.find(x => x !== undefined && x !== null && x !== '');

function cleanCpu(n) {
  return String(n || '').replace(/\((R|TM|C)\)/gi, '').replace(/\s+\d+-Core Processor/i, '').replace(/\s+(CPU|Processor)\b/gi, '').replace(/\s+@.*$/, '').replace(/\s+/g, ' ').trim();
}

/**
 * Turns state.profile into display cards. The profile shape is owned by core/Scan.ps1 and not
 * fixed by the contract, so this accepts several plausible spellings for every field.
 */
export function describeProfile(p) {
  if (!p) return null;
  const cpu = p.cpu && typeof p.cpu === 'object' ? p.cpu : {};
  const cpuName = cleanCpu(pick(cpu.name, typeof p.cpu === 'string' ? p.cpu : null, p.cpuName, p.processor)) || 'Unbekannt';
  const cores = pick(cpu.cores, p.cpuCores);
  const threads = pick(cpu.threads, cpu.logical, cpu.logicalProcessors, p.cpuThreads);
  let gpus = Array.isArray(p.gpus) ? p.gpus : Array.isArray(p.gpu) ? p.gpu : p.gpu ? [p.gpu] : [];
  gpus = gpus.map(g => typeof g === 'string' ? { name: g } : g || {});
  const gpu = gpus.find(g => /nvidia|amd|radeon|geforce/i.test((g.vendor || '') + ' ' + (g.name || ''))) || gpus[0] || {};
  const ramObj = p.ram && typeof p.ram === 'object' ? p.ram : {};
  const ramGB = pick(p.ramGB, ramObj.totalGB, ramObj.gb, p.memoryGB, typeof p.ram === 'number' ? p.ram : null);
  const ramSpeed = pick(ramObj.speedMHz, ramObj.speedMhz, ramObj.speed, p.ramSpeedMhz, p.ramSpeed);
  const ramConf = pick(ramObj.configuredMHz, null);
  // running below what the modules can do = the RAM profile (XMP / EXPO) is off (core/Bios.ps1)
  const ramSlow = ramObj.profile === 'off' || (ramConf && ramSpeed && ramSpeed > ramConf + 100);
  const ramSpeedText = ramConf && ramSpeed && ramSpeed > ramConf + 100 ? ramConf + ' von ' + ramSpeed + ' MHz' : (ramConf || ramSpeed) ? (ramConf || ramSpeed) + ' MHz' : null;
  const disks = Array.isArray(p.disks) ? p.disks : Array.isArray(p.drives) ? p.drives : [];
  const sys = disks.find(d => d && (d.system || d.isSystem)) || disks[0] || {};
  const diskType = String(pick(p.systemDisk, sys.media, sys.type, sys.mediaType, '') || '').toLowerCase();
  const diskName = pick(sys.model, sys.name, sys.friendlyName);
  const freeGB = pick(p.systemDriveFreeGB, sys.freeGB);
  const os = p.os && typeof p.os === 'object' ? p.os : {};
  const osName = pick(os.caption, os.name, typeof p.os === 'string' ? p.os : null, p.osName, p.windows && p.windows.caption) || 'Windows';
  const osVer = pick(os.displayVersion, os.version, p.osVersion);
  const build = pick(os.build, p.build, p.osBuild);
  const displays = Array.isArray(p.displays) ? p.displays : Array.isArray(p.monitors) ? p.monitors : p.display ? [p.display] : [];
  const disp = displays.find(d => d && d.primary) || displays[0] || {};
  const hz = pick(disp.currentHz, disp.hz, disp.refreshRate, p.refreshRate, p.hz);
  const maxHz = pick(disp.maxHz, null);
  const res = disp.width && disp.height ? disp.width + ' × ' + disp.height : pick(disp.resolution, null);
  return [
    { key: 'cpu', icon: 'cpu', label: 'Prozessor', value: cpuName, sub: [cores && cores + ' Kerne', threads && threads + ' Threads'].filter(Boolean).join(' · ') || ' ' },
    { key: 'gpu', icon: 'gpu', label: 'Grafikkarte', value: gpu.name || 'Unbekannt', sub: [gpu.vramGB ? gpu.vramGB + ' GB VRAM' : null, gpus.length > 1 ? '+' + (gpus.length - 1) + ' weitere' : null, gpu.driver ? 'Treiber ' + gpu.driver : null].filter(Boolean).join(' · ') || ' ' },
    { key: 'ram', icon: 'ram', label: 'Arbeitsspeicher', value: ramGB ? fmtNumber(Number(ramGB)) + ' GB' + (ramObj.type && ramObj.type !== 'unknown' ? ' ' + ramObj.type : '') : 'Unbekannt', sub: [ramSpeedText, ramSlow ? 'RAM-Profil aus' : null, ramObj.modules ? ramObj.modules + (ramObj.modules === 1 ? ' Modul' : ' Module') : null].filter(Boolean).join(' · ') || ' ', warn: !!ramSlow },
    { key: 'disk', icon: 'drive', label: 'Systemlaufwerk', value: diskType === 'ssd' || diskType === 'nvme' ? (sys.bus === 'nvme' ? 'NVMe-SSD' : 'SSD') : diskType === 'hdd' ? 'Festplatte (HDD)' : (diskName || 'Unbekannt'), sub: [diskType ? diskName : null, freeGB !== undefined && freeGB !== null ? fmtNumber(Number(freeGB), 0) + ' GB frei' : null].filter(Boolean).join(' · ') || ' ' },
    { key: 'os', icon: 'windows', label: 'Windows', value: osName, sub: [osVer, build && 'Build ' + build].filter(Boolean).join(' · ') || ' ' },
    { key: 'display', icon: 'monitor', label: 'Bildschirm', value: hz ? hz + ' Hz' : 'Unbekannt', sub: [res, maxHz && hz && maxHz > hz ? 'kann ' + maxHz + ' Hz' : null].filter(Boolean).join(' · ') || ' ', warn: !!(maxHz && hz && maxHz > hz + 5) }
  ];
}

const SYS_SKELETON = [['cpu', 'Prozessor'], ['gpu', 'Grafikkarte'], ['ram', 'Arbeitsspeicher'], ['drive', 'Systemlaufwerk'], ['windows', 'Windows'], ['monitor', 'Bildschirm']];

export default {
  id: 'overview', title: 'Start', icon: 'home', desc: 'Dein PC auf einen Blick', keywords: 'dashboard start home übersicht optimieren',
  mount(el, ctx) {
    const simple = ctx.isSimple();
    const home = mountHome(el, ctx);
    if (simple) return home;
    /** Foreign tweaks: last detweak scan in this session, else the count the backend remembered. */
    function foreignCount() {
      if (ctx.cache.detweak) return typeof ctx.cache.detweakCount === 'number' ? ctx.cache.detweakCount : ctx.cache.detweak.items.length;
      const p = ctx.state.profile || {};
      const n = typeof p.foreignCount === 'number' ? p.foreignCount : ctx.state.foreignCount;
      return typeof n === 'number' ? n : null;
    }

    const scanBadge = h('span', { class: 'scan-badge' });
    function fillScanBadge() {
      clear(scanBadge);
      if (ctx.scanning) scanBadge.appendChild(badge('Scan läuft …', 'accent', 'refresh'));
      else if (ctx.state.lastScan) { const b = badge('Gescannt ' + fmtRelative(ctx.state.lastScan), 'neutral', 'clock'); b.title = fmtDate(ctx.state.lastScan); scanBadge.appendChild(b); }
    }
    fillScanBadge();

    // ---------- system cards
    const sysGrid = h('section', { class: 'sys-grid', 'aria-label': 'System' });
    let sysShown = false;
    function fillSys() {
      clear(sysGrid);
      const cards = describeProfile(ctx.state.profile);
      if (!cards) {
        for (const [ic, label] of SYS_SKELETON) {
          sysGrid.appendChild(h('div', { class: 'card sys-card is-loading' },
            h('div', { class: 'sys-icon' }, icon(ic, 20)),
            h('div', { class: 'sys-text' }, h('div', { class: 'sys-label', text: label }),
              ctx.scanning ? h('div', { class: 'skel', style: { width: '80%', height: '14px' } }) : h('div', { class: 'sys-value muted', text: 'Noch nicht erkannt' }),
              ctx.scanning ? h('div', { class: 'skel', style: { width: '50%', height: '10px' } }) : h('div', { class: 'sys-sub', text: 'Wird beim Scan gelesen' }))));
        }
        return;
      }
      for (const c of cards) {
        sysGrid.appendChild(h('div', { class: 'card sys-card spot', 'data-sys': c.key, title: c.value },
          h('div', { class: 'sys-icon' }, icon(c.icon, 20)),
          h('div', { class: 'sys-text' }, h('div', { class: 'sys-label', text: c.label }), h('div', { class: 'sys-value', text: c.value }), h('div', { class: 'sys-sub' + (c.warn ? ' is-warn' : ''), text: c.sub }))));
      }
      // entrance once (skeleton -> content); later status refreshes must not replay it
      if (!sysShown) stagger(sysGrid);
      sysShown = true;
    }

    // ---------- mainboard, BIOS and RAM profile -> BIOS page
    const biosStrip = h('button', { class: 'card clickable bios-strip spot', type: 'button', 'data-testid': 'overview-bios', hidden: true });
    biosStrip.addEventListener('click', () => ctx.navigate('bios'));
    function fillBios() {
      const p = ctx.state.profile || {};
      const b = p.board;
      clear(biosStrip);
      biosStrip.hidden = !b;
      if (!b) return;
      const r = p.ram || {};
      const prof = r.profile === 'on' ? h('span', { class: 'is-ok', text: 'RAM-Profil an' })
        : r.profile === 'off' ? h('span', { class: 'is-warn', text: 'RAM-Profil aus' + (r.configuredMHz && r.speedMHz > r.configuredMHz + 100 ? ' – ' + r.configuredMHz + ' statt ' + r.speedMHz + ' MHz' : '') })
          : h('span', { text: 'RAM-Profil unklar' });
      const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(b.biosDate || ''));
      append(biosStrip,
        h('span', { class: 'bios-strip-icon' }, icon('board', 20)),
        h('span', { class: 'bios-strip-text' },
          h('span', { class: 'bios-strip-label', text: 'Mainboard & BIOS' }),
          h('span', { class: 'bios-strip-value', 'data-testid': 'overview-board', text: [b.vendorName, b.model].filter(Boolean).join(' ') || 'Unbekannt' }),
          h('span', { class: 'bios-strip-sub' },
            h('span', { 'data-testid': 'overview-bios-version', text: 'BIOS ' + (b.biosVersion || '?') + (m ? ' vom ' + m[3] + '.' + m[2] + '.' + m[1] : '') }),
            h('span', { 'data-testid': 'overview-ram-profile' }, prof),
            b.firmware === 'legacy' ? h('span', { class: 'is-warn', text: 'Legacy-Start (CSM)' }) : null)),
        h('span', { class: 'bios-strip-go' }, h('span', { text: 'BIOS-Check öffnen' }), icon('arrowRight', 15)));
    }

    // ---------- stats
    const statActive = h('span', { class: 'stat-num', text: '0' });
    const statActiveOf = h('span', { class: 'stat-of' });
    const statBar = h('div', { class: 'mini-bar' }, h('div', { class: 'mini-bar-fill' }));
    const statForeign = h('span', { class: 'stat-num', text: '0' });
    const statForeignSub = h('div', { class: 'stat-sub' });
    const statBackup = h('span', { class: 'stat-num stat-num-sm', text: '…' });
    const statBackupSub = h('div', { class: 'stat-sub', text: ' ' });
    const mkStat = (ic, label, body, sub, onClick, testid) => {
      const card = h('button', { class: 'card stat-card clickable spot', type: 'button', 'data-testid': testid },
        h('div', { class: 'stat-head' }, h('span', { class: 'stat-icon' }, icon(ic, 16)), h('span', { class: 'stat-label', text: label }), icon('arrowRight', 14, 'stat-go')),
        h('div', { class: 'stat-body' }, body), sub);
      card.addEventListener('click', onClick);
      return card;
    };
    const stats = h('section', { class: 'stat-grid' },
      mkStat('sliders', 'Aktive Tweaks', [statActive, statActiveOf], statBar, () => ctx.openAdvanced('tweaks'), 'stat-active'),
      mkStat('undo', 'Fremd-Tweaks', [statForeign], statForeignSub, () => ctx.openAdvanced('detweak'), 'stat-foreign'),
      mkStat('archive', 'Letzte Änderung', [statBackup], statBackupSub, () => ctx.navigate('timeline'), 'stat-backup'));
    function fillStats() {
      const toggles = ctx.countable();
      const on = toggles.filter(t => ctx.isApplied(t.id)).length;
      countUp(statActive, on);
      statActiveOf.textContent = ' von ' + fmtNumber(toggles.length);
      statBar.firstChild.style.transform = 'scaleX(' + (toggles.length ? on / toggles.length : 0) + ')';
      const known = foreignCount();
      if (known !== null) {
        countUp(statForeign, known);
        statForeignSub.textContent = known ? 'beim letzten Scan gefunden' : 'alles auf Windows-Standard';
      } else {
        const n = Object.values(ctx.state.statuses).filter(s => s === 'custom' || s === 'partial').length;
        countUp(statForeign, n);
        statForeignSub.textContent = n ? 'von anderen Tools geänderte Werte' : 'Scan für alle Details';
      }
    }
    async function fillBackup() {
      try {
        if (!ctx.cache.backups) ctx.cache.backups = (await api.backups()).backups || [];
        const b = ctx.cache.backups[0];
        statBackup.textContent = b ? fmtRelative(b.created) : 'Noch keine';
        statBackupSub.textContent = b ? String(b.label || '').replace(/\bPreset\b/g, 'Paket') : 'Wird vor jeder Änderung angelegt';
        statBackup.title = b ? fmtDate(b.created) : '';
      } catch { statBackup.textContent = '–'; }
    }

    append(el,
      h('div', { class: 'section-head' }, h('div', {}, h('h2', { class: 'section-title', text: 'Dein System' }), h('p', { class: 'section-desc', text: 'Erkannt beim letzten Scan. VELOX wählt passende Tweaks automatisch danach aus.' })),
        scanBadge),
      sysGrid,
      biosStrip,
      stats);
    stagger(el, ':scope > *');

    fillSys(); fillBios(); fillStats(); fillBackup();
    ctx.on('statuses', fillStats);
    ctx.on('state', () => { fillSys(); fillBios(); fillStats(); fillScanBadge(); });
    ctx.on('scanning', () => { fillSys(); fillScanBadge(); });
    ctx.on('detweak', () => { fillStats(); });
    ctx.on('backups', fillBackup);
    return home;
  }
};
