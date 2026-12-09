#!/usr/bin/env node
// VELOX start-up + scan timing through the REAL server (Velox.ps1 -Simulate -NoBrowser), measured from outside
// like the UI sees it: process start -> VELOX_READY, GET /api/bootstrap (time + size), POST /api/jobs scan,
// polling GET /api/jobs/<id> every 25 ms (first time a partial result is visible, time to done), then a
// second ("repeat") scan.
//
//   node tests/perf/measure-startup.mjs [--out file.json] [--runs 2] [--latency typical|<file>] [--latency-scale 1]
//                                       [--sequential] [--label text]
//
// --latency sets VELOX_SIM_LATENCY (honoured in simulate mode only, see core/Probes.ps1) so a real Windows PC's
// CIM / process cost is MODELLED; without it only the CPU cost of the code itself is measured.
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import http from 'node:http';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const appRoot = path.resolve(here, '..', '..');
const argv = process.argv.slice(2);
const arg = (n, d) => (argv.includes(n) ? argv[argv.indexOf(n) + 1] : d);
const OUT = arg('--out', '');
const RUNS = parseInt(arg('--runs', '2'), 10);
const LAT = arg('--latency', '');
const SCALE = arg('--latency-scale', '1');
const SEQ = argv.includes('--sequential');
const LABEL = arg('--label', '');

const token = crypto.randomBytes(16).toString('hex');
const dataRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'velox-perf-'));
const env = { ...process.env };
if (LAT) { env.VELOX_SIM_LATENCY = LAT === 'typical' ? path.join(appRoot, 'tests', 'fixtures', 'perf', 'latency-windows-typical.json') : LAT; env.VELOX_SIM_LATENCY_SCALE = SCALE; }

function req(method, url, body) {
  return new Promise((resolve, reject) => {
    const u = new URL(url);
    const data = body === undefined ? null : Buffer.from(JSON.stringify(body));
    const r = http.request({ method, hostname: u.hostname, port: u.port, path: u.pathname + u.search, headers: { 'X-Velox-Token': token, ...(data ? { 'Content-Type': 'application/json', 'Content-Length': data.length } : {}) } }, res => {
      const chunks = [];
      res.on('data', c => chunks.push(c));
      res.on('end', () => { const buf = Buffer.concat(chunks); let json = null; try { json = JSON.parse(buf.toString('utf8')); } catch { /* not json */ } resolve({ status: res.statusCode, bytes: buf.length, json }); });
    });
    r.on('error', reject);
    if (data) r.write(data);
    r.end();
  });
}
const sleep = ms => new Promise(r => setTimeout(r, ms));

const t0 = Date.now();
const child = spawn('pwsh', ['-NoProfile', '-File', path.join(appRoot, 'Velox.ps1'), '-Simulate', '-NoBrowser', '-Port', '0', '-Token', token, '-DataRoot', dataRoot, '-SimReset'], { env, stdio: ['ignore', 'pipe', 'pipe'] });
let buf = '';
let base = null;
let readyMs = null;
const statusMarks = {};
child.stdout.on('data', d => {
  buf += d.toString();
  for (const line of buf.split(/\r?\n/)) {
    const m = line.match(/^VELOX_READY (\S+)/);
    if (m && !base) { base = new URL(m[1]).origin; readyMs = Date.now() - t0; }
  }
});
child.stderr.on('data', d => process.stderr.write(d));
const stop = async () => { try { await req('POST', base + '/api/shutdown?t=' + token); } catch { /* gone */ } await sleep(300); try { child.kill(); } catch { /* gone */ } try { fs.rmSync(dataRoot, { recursive: true, force: true }); } catch { /* busy */ } };

for (let i = 0; i < 600 && !base; i++) await sleep(50);
if (!base) { console.error('VELOX_READY nicht gesehen'); try { child.kill(); } catch { /* */ } process.exit(2); }

const out = { label: LABEL, when: new Date().toISOString(), host: { node: process.version, cores: os.cpus().length }, latencyModel: LAT || null, latencyScale: Number(SCALE), sequential: SEQ, readyMs, scans: [] };
const tb = Date.now();
const boot = await req('GET', base + '/api/bootstrap');
out.bootstrapMs = Date.now() - tb;
out.bootstrapBytes = boot.bytes;
out.tweaks = boot.json ? boot.json.tweaks.length : null;

for (let i = 0; i < RUNS; i++) {
  const ts = Date.now();
  const start = await req('POST', base + '/api/jobs', { type: 'scan', params: SEQ ? { mode: 'sequential' } : {} });
  const startMs = Date.now() - ts;
  const jobId = start.json && start.json.jobId;
  let firstPartialMs = null; let firstProgressMs = null; let doneMs = null; let final = null; let polls = 0; let lastProgress = 0;
  const progressTrail = [];
  while (Date.now() - ts < 180000) {
    const j = await req('GET', base + '/api/jobs/' + jobId);
    polls++;
    const now = Date.now() - ts;
    const jj = j.json || {};
    if (jj.progress > 0 && firstProgressMs === null) firstProgressMs = now;
    if (jj.progress !== lastProgress) { lastProgress = jj.progress; progressTrail.push([now, jj.progress]); }
    if (jj.partial && firstPartialMs === null) firstPartialMs = now;
    if (jj.status && jj.status !== 'running') { doneMs = now; final = jj; break; }
    await sleep(25);
  }
  const perf = final && final.result && final.result.perf ? final.result.perf : null;
  out.scans.push({ run: i + 1, kind: i === 0 ? 'cold' : 'repeat', status: final && final.status, postMs: startMs, firstProgressMs, firstPartialMs, doneMs, polls, jobDurationMs: final && final.durationMs, perf, progressTrail: progressTrail.slice(0, 40) });
  console.log(`scan #${i + 1} (${i === 0 ? 'cold' : 'repeat'}): done ${doneMs} ms, first progress ${firstProgressMs} ms, first partial ${firstPartialMs} ms, job ${final && final.durationMs} ms`);
}
console.log(`VELOX_READY nach ${readyMs} ms, bootstrap ${out.bootstrapMs} ms (${Math.round(out.bootstrapBytes / 1024)} KB, ${out.tweaks} Tweaks)`);
await stop();
if (OUT) { fs.writeFileSync(OUT, JSON.stringify(out, null, 2)); console.log('geschrieben: ' + OUT); }
