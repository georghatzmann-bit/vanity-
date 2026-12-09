// Journal entries in plain words (VELOX 4: moved out of the former Sicherungen page). The Verlauf - the one place that
// lists what VELOX changed and takes it back - shows them when an entry is opened.
import { fmtValue } from './tweakrow.js';

const START = { Automatic: 'Automatisch', AutomaticDelayed: 'Automatisch (verzögert)', Manual: 'Manuell', Disabled: 'Deaktiviert' };
const PLANS = { '381b4222-f694-41f0-9685-ff5bb260df2e': 'Ausbalanciert', '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c': 'Höchstleistung', 'e9a42b02-d5df-448d-aa00-03f14749eb61': 'Ultimative Leistung', 'a1841308-3541-4fab-bc81-f71556f20b4a': 'Energiesparmodus' };

function regVal(v) {
  if (v && typeof v === 'object' && 'exists' in v) return v.exists === false ? 'nicht vorhanden' : fmtValue(v.value);
  return fmtValue(v);
}
function onOff(v) { return v === null || v === undefined ? 'nicht gesetzt' : v ? 'an' : 'aus'; }

/** Journal entry -> { what, target, from, to } as plain strings. */
export function describeEntry(e) {
  switch (e.op) {
    case 'reg': return { what: 'Registry', target: (e.path || '') + (e.name !== undefined ? '\\' + (e.name === '' ? '(Standard)' : e.name) : ''), from: regVal(e.before), to: regVal(e.after) };
    case 'regkey': return { what: 'Registry-Schlüssel', target: e.path, from: e.before ? 'vorhanden' : 'nicht vorhanden', to: e.after ? 'vorhanden' : 'nicht vorhanden' };
    case 'service': return { what: 'Dienst', target: e.name, from: START[e.before] || fmtValue(e.before), to: START[e.after] || fmtValue(e.after) };
    case 'maintask': return { what: 'Geplante Wartung', target: e.label || e.item || '', from: e.before && e.before.enabled ? 'an' : 'aus', to: e.after && e.after.enabled ? 'an' : 'aus' };
    case 'task': return { what: 'Geplante Aufgabe', target: e.path, from: onOff(e.before), to: onOff(e.after) };
    case 'bcd': return { what: 'Boot-Einstellung', target: e.name, from: e.before === null || e.before === undefined ? 'nicht gesetzt' : String(e.before), to: e.after === null || e.after === undefined ? 'nicht gesetzt' : String(e.after) };
    case 'powerplan': return { what: 'Energieplan', target: 'Aktiver Plan', from: PLANS[String(e.before).toLowerCase()] || fmtValue(e.before), to: PLANS[String(e.after).toLowerCase()] || fmtValue(e.after) };
    case 'powersetting': return { what: 'Energieoption', target: (e.subgroup || '') + ' / ' + (e.setting || ''), from: e.before ? 'Netz ' + fmtValue(e.before.ac) + ', Akku ' + fmtValue(e.before.dc) : '–', to: e.after ? 'Netz ' + fmtValue(e.after.ac) + ', Akku ' + fmtValue(e.after.dc) : '–' };
    case 'feature': return { what: 'Windows-Feature', target: e.name, from: onOff(e.before), to: onOff(e.after) };
    case 'ps': return { what: 'Skript', target: e.tweakId || '', from: null, to: e.mode === 'revert' ? 'zurückgesetzt' : 'ausgeführt' };
    case 'cmd': return { what: 'Befehl', target: e.label || e.id || '', from: null, to: 'ausgeführt (nicht automatisch umkehrbar)' };
    case 'clean': return { what: 'Dateien gelöscht', target: e.label || e.id || e.path || '', from: null, to: 'gelöscht' };
    case 'appx': return { what: 'App entfernt', target: e.package, from: null, to: 'nicht wiederherstellbar' };
    case 'startup': return { what: 'Autostart', target: e.id || e.name || '', from: onOff(e.before), to: onOff(e.after) };
    case 'game': return { what: 'Spiel-Boost', target: e.path || '', from: null, to: e.after ? Object.entries(e.after).filter(([, v]) => v).map(([k]) => ({ priority: 'Priorität', gpu: 'Grafikkarte', fso: 'Vollbild' }[k] || k)).join(', ') || 'keine Boosts' : '' };
    default: return { what: e.op || 'Änderung', target: e.path || e.name || '', from: e.before !== undefined ? fmtValue(e.before) : null, to: e.after !== undefined ? fmtValue(e.after) : null };
  }
}
