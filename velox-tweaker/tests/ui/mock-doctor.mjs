// PC-Doktor for the UI mock backend (tests/ui/mock-server.mjs): the /api/doctor/* routes and the
// doctor-* job types. The data is the backend's own output for its fake PCs (tests/ui/doctor-sample.json,
// kept in step with core/Doctor.ps1 by the 'doctor' backend test); the --real run uses the real backend.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
let SAMPLE = null;
const sample = () => { if (!SAMPLE) SAMPLE = JSON.parse(fs.readFileSync(path.join(here, 'doctor-sample.json'), 'utf8')); return SAMPLE; };
const D = { fixture: 'sick', last: null, space: null, export: '', scans: [], healed: false };
export function resetDoctor() { Object.assign(D, { fixture: 'sick', last: null, space: null, export: '', scans: [], slowMs: 0, healed: false }); }
/** VELOX 4.2: a plan of the source 'doctor' ran - the fixture PC is the one after its preselected repairs (the backend's own output, see afterFix in doctor-sample.json). */
export function doctorHeal() { D.healed = true; }
export const doctorScans = () => (D.scans || []).slice();

const pad = (n) => String(n).padStart(2, '0');
const isoNow = () => { const d = new Date(); return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + 'T' + pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds()); };
const clone = (o) => JSON.parse(JSON.stringify(o));

export const doctorJobs = {
  async 'doctor-scan'(p, ctx, job) {
    const fx = sample()[D.fixture];
    D.scans = (D.scans || []).concat([{ mode: p.mode || '', only: p.only || '' }]);
    if (p.only === 'velox' && D.last) {
      ctx.step('Prüfe, ob es ein VELOX-Update gibt …', 0.3); await ctx.tick(0.4);
      D.last.scanned = isoNow();
      return clone(D.last);
    }
    ctx.step('Der PC-Doktor untersucht deinen PC …', 0.1);
    // job.partial like core/Doctor.ps1: one more finished area per step (the UI fills its tiles in from it)
    const areas = (fx.report.areas || []).map(a => ({ id: a.id, title: a.title || a.id, grade: a.grade, summary: a.summary || '' }));
    const t0 = Date.now();
    for (let i = 0; i <= areas.length; i++) {
      job.partial = { kind: 'doctor', seq: i + 1, done: i, total: areas.length, running: i < areas.length ? [areas[i].id] : [], areas: areas.map((a, j) => j < i ? a : { id: a.id, title: a.title, grade: 'pending', summary: '' }), top: [], elapsedMs: Date.now() - t0 };
      job.progress = Math.max(job.progress, 0.1 + 0.8 * (i / Math.max(1, areas.length)));
      await ctx.tick(p.only === 'velox' ? 0.05 : 0.25);
      if (D.slowMs && p.only !== 'velox') await new Promise(r => setTimeout(r, D.slowMs));
    }
    ctx.step('Werte die Befunde aus …', 0.9); await ctx.tick(0.1);
    const r = clone(D.healed && fx.afterFix ? fx.afterFix : fx.report);
    r.scanned = isoNow(); r.scanMs = 900;
    // like core/Doctor.ps1: the before / after only comes back when the caller asked for it ({ verify: { fixIds } }), and is not kept in the last report
    const verify = r.verify; delete r.verify;
    D.last = clone(r);
    if (p.verify && verify) r.verify = verify;
    ctx.log('ok', 'PC-Doktor: ' + r.counts.bad + ' Bereiche kritisch, ' + r.counts.warn + ' zum Prüfen, ' + r.counts.good + ' gut.');
    return clone(r);
  },
  async 'doctor-space'(p, ctx) {
    const fx = sample()[D.fixture];
    ctx.step('Speicher-Analyse startet …', 0.1); await ctx.tick(0.6);
    const sp = clone(fx.space); sp.scanned = isoNow();
    D.space = sp;
    if (!D.last) { D.last = clone(fx.report); D.last.scanned = isoNow(); }
    return { space: clone(sp), report: clone(D.last) };
  },
  async 'doctor-export'(p, ctx) {
    ctx.step('Erstelle den Bericht …', 0.6); await ctx.tick(0.3);
    const name = 'VELOX-PC-Bericht-' + isoNow().slice(0, 10) + '.html';
    D.export = 'C:\\Users\\Test\\Downloads\\' + name;
    ctx.log('ok', 'Bericht gespeichert: ' + name + ' im Download-Ordner.');
    return { ok: true, path: D.export, fileName: name, folder: 'C:\\Users\\Test\\Downloads', bytes: 48000, asUser: true };
  }
};

export function doctorRoute(req, p, url, body, send, res) {
  if (p === '/api/doctor/last' && req.method === 'GET') { send(res, 200, { report: D.last ? clone(D.last) : null, space: D.space ? clone(D.space) : null, export: D.export }); return true; }
  if (p === '/api/doctor/fixplan' && req.method === 'GET') {
    const fx = sample()[D.fixture];
    send(res, 200, { fixplan: D.last ? clone(D.healed && fx.afterFixplan ? fx.afterFixplan : fx.fixplan) : null }); return true;
  }
  if (p === '/api/doctor/scans' && req.method === 'GET') { send(res, 200, { scans: doctorScans() }); return true; }   // test hook: the params of the doctor-scan jobs so far
  if (p === '/api/doctor/summary' && req.method === 'GET') { send(res, 200, { summary: D.last ? { grade: D.last.counts.bad ? 'bad' : D.last.counts.warn ? 'warn' : 'good', top: D.last.top } : null }); return true; }
  if (p === '/api/doctor/open' && req.method === 'POST') {
    const ok = ['ms-settings:windowsupdate', 'ms-settings:windowsdefender', 'ms-settings:appsfeatures', 'ms-settings:batterysaver', 'ms-settings:storagesense', 'ms-settings:startupapps', 'ms-settings:recovery', 'ms-settings:about', 'devmgmt', 'uac', 'reliability', 'report', 'downloads'];
    if (!ok.includes(body.target)) { send(res, 400, { error: 'Dieses Ziel darf nicht geöffnet werden.' }); return true; }
    if (body.target === 'report' && !D.export) { send(res, 400, { error: 'Es wurde noch kein Bericht gespeichert.' }); return true; }
    send(res, 200, { ok: true, simulated: true }); return true;
  }
  return false;
}
export function doctorFixture(name, opts) { if (sample()[name]) D.fixture = name; if (opts && 'slowMs' in opts) D.slowMs = Math.max(0, Number(opts.slowMs) || 0); return D.fixture; }   // slowMs: a pause per finished area, so tests can watch the tiles fill in
/** The last report of this mock (wave 2: the PC-Score reads the grades). */
export function doctorLastReport() { return D.last ? clone(D.last) : null; }
