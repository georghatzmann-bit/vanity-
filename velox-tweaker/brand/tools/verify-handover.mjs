// The hand-over of the rendered intro: the clip's LAST frame against the static wordmark the page puts on top of it (brand/intro.js "vend").
//   PLAYWRIGHT=/opt/node22/lib/node_modules/playwright/index.mjs node brand/tools/verify-handover.mjs [--keep <dir>]
// For every clip (1280 x 720 at devicePixelRatio 1 and 2, 1920 x 1080 at 2) and both variants: the clip is slowed down right before its end (the settled
// hold is its last 160 ms - the picture no longer changes), the word's box is screenshotted with the video showing; then the same box with the
// video gone and the page's own pieces showing. The two screenshots are compared pixel by pixel:
//   interior = pixels inside a flat area of the static wordmark (the V, the letters): must be within 1 level on average and never visibly off
//   edges    = the anti-aliasing of two renderers (canvas in the clip, SVG in the page): only a small share of the box may differ by more than 8 levels
// and at devicePixelRatio 2 the 1080p clip must be at least as exact as the 720p one (that is what it is for).
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
const brand = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const argv = process.argv.slice(2);
const keep = argv.includes('--keep') ? path.resolve(argv[argv.indexOf('--keep') + 1]) : null;
const pw = process.env.PLAYWRIGHT || (fs.existsSync('/opt/node22/lib/node_modules/playwright/index.mjs') ? '/opt/node22/lib/node_modules/playwright/index.mjs' : 'playwright');
const { chromium } = await import(pw.startsWith('/') ? pathToFileURL(pw).href : pw);
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.woff2': 'font/woff2', '.webm': 'video/webm' };
const HOST = '<!doctype html><html><head><meta charset="utf-8"><link rel="stylesheet" href="host.css"></head><body><div id="stage"></div><script type="module" src="host.js"></script></body></html>';
const HOST_JS = `import { VeloxIntro } from './intro.js'; const q = new URLSearchParams(location.search);
window.__intro = VeloxIntro.mount(document.getElementById('stage'), { variant: q.get('v') || 'long', sound: false, place: 'hero', loader: false, reducedMotion: false, hd: q.get('hd') !== '0' });`;
const server = http.createServer((req, res) => {
  const u = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  const virt = { '/host.html': [HOST, 'text/html'], '/host.css': ['html,body{margin:0;height:100%}#stage{width:1280px;height:720px}', 'text/css'], '/host.js': [HOST_JS, 'text/javascript'] }[u];
  if (virt) { res.writeHead(200, { 'Content-Type': virt[1] }); res.end(virt[0]); return; }
  const f = path.join(brand, path.normalize(u));
  if (!f.startsWith(brand) || !fs.existsSync(f)) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { 'Content-Type': TYPES[path.extname(f)] || 'application/octet-stream' });
  fs.createReadStream(f).pipe(res);
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const origin = `http://127.0.0.1:${server.address().port}`;
const browser = await chromium.launch({ args: ['--autoplay-policy=no-user-gesture-required'] });
const out = [];
let failed = 0;
const ok = (name, cond, info) => { if (!cond) failed++; console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}${info ? '  (' + info + ')' : ''}`); };
if (keep) fs.mkdirSync(keep, { recursive: true });

async function measure(dsf, hd, variant) {
  const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 }, deviceScaleFactor: dsf });
  const p = await ctx.newPage();
  await p.goto(`${origin}/host.html?v=${variant}&hd=${hd}`);
  await p.waitForFunction(() => window.__intro && window.__intro.startedAt !== null && document.querySelector('.vx-video'), null, { timeout: 10000 });
  const clip = await p.evaluate(() => document.querySelector('.vx-video').src.split('/').pop());
  // slow the clip right before its end, then look at it
  await p.waitForFunction(() => { const x = document.querySelector('.vx-video'); if (x.currentTime >= x.duration - 0.06) { x.playbackRate = 0.0625; return true; } return false; }, null, { polling: 'raf', timeout: 10000 });
  await p.waitForTimeout(80);
  const box = await p.evaluate(() => { const r = document.querySelector('.vx-lock').getBoundingClientRect(); return { x: Math.floor(r.left - 12), y: Math.floor(r.top - 12), width: Math.ceil(r.width + 24), height: Math.ceil(r.height + 24) }; });
  const a = await p.screenshot({ clip: box });
  // the page's own wordmark on the same ground
  await p.evaluate(() => {
    document.querySelector('.vx-video').style.visibility = 'hidden';
    document.querySelectorAll('.vx-pc').forEach((e) => { e.style.visibility = 'visible'; e.style.opacity = '1'; e.style.transform = 'none'; e.style.clipPath = 'none'; });
    document.querySelector('.vx').classList.add('vx--vend', 'vx--settled');
  });
  await p.waitForTimeout(250);
  const b = await p.screenshot({ clip: box });
  if (keep) { fs.writeFileSync(path.join(keep, `handover-${clip.replace('.webm', '')}-dpr${dsf}-clip.png`), a); fs.writeFileSync(path.join(keep, `handover-${clip.replace('.webm', '')}-dpr${dsf}-page.png`), b); }
  const stats = await p.evaluate(async ([A, B]) => {
    const load = (s) => new Promise((r) => { const i = new Image(); i.onload = () => r(i); i.src = 'data:image/png;base64,' + s; });
    const [ia, ib] = await Promise.all([load(A), load(B)]);
    const c = document.createElement('canvas'); c.width = ia.width; c.height = ia.height;
    const g = c.getContext('2d', { willReadFrequently: true });
    g.drawImage(ia, 0, 0); const da = g.getImageData(0, 0, c.width, c.height).data;
    g.clearRect(0, 0, c.width, c.height); g.drawImage(ib, 0, 0); const db = g.getImageData(0, 0, c.width, c.height).data;
    const W = c.width, H = c.height;
    let n = 0, over8 = 0, inn = 0, isum = 0, imax = 0;
    for (let i = 0; i < da.length; i += 4) {
      const d = Math.max(Math.abs(da[i] - db[i]), Math.abs(da[i + 1] - db[i + 1]), Math.abs(da[i + 2] - db[i + 2]));
      n++; if (d > 8) over8++;
      const x = (i / 4) % W, y = Math.floor(i / 4 / W);
      if (x < 2 || y < 2 || x >= W - 2 || y >= H - 2) continue;
      let flat = true;
      for (const [dx, dy] of [[-2, 0], [2, 0], [0, -2], [0, 2], [-2, -2], [2, 2], [-2, 2], [2, -2]]) { const q = i + (dy * W + dx) * 4; if (Math.abs(db[q] - db[i]) > 1 || Math.abs(db[q + 1] - db[i + 1]) > 1 || Math.abs(db[q + 2] - db[i + 2]) > 1) { flat = false; break; } }
      if (flat) { inn++; isum += d; if (d > imax) imax = d; }
    }
    return { w: W, h: H, over8: +(over8 / n * 100).toFixed(2), interior: inn, interiorMean: +(isum / Math.max(1, inn)).toFixed(3), interiorMax: imax };
  }, [a.toString('base64'), b.toString('base64')]);
  await ctx.close();
  return { clip, dsf, variant, ...stats };
}

for (const variant of ['long', 'short']) {
  const runs = {};
  for (const [dsf, hd] of [[1, '1'], [2, '0'], [2, '1']]) {
    const m = await measure(dsf, hd, variant);
    runs[dsf + ':' + hd] = m;
    out.push(m);
    ok(`${variant}, ${m.clip} at devicePixelRatio ${dsf}: flat areas match the page's wordmark (mean <= 1 level, none off by more than 24)`, m.interior > 20000 && m.interiorMean <= 1 && m.interiorMax <= 24, `mean ${m.interiorMean}, max ${m.interiorMax} over ${m.interior} px`);
    ok(`${variant}, ${m.clip} at devicePixelRatio ${dsf}: at most 6 % of the box differs by more than 8 levels (anti-aliasing of the edges)`, m.over8 <= 6, `${m.over8} %`);
  }
  const lo = runs['2:0'], hi = runs['2:1'];
  ok(`${variant}: at devicePixelRatio 2 the 1080p clip is at least as exact as the 1280 px one`, hi.clip.endsWith('-hd.webm') && lo.clip.indexOf('-hd') < 0 && hi.over8 <= lo.over8 + 0.2 && hi.interiorMean <= lo.interiorMean + 0.05, `edges ${hi.over8} % vs ${lo.over8} %, interior ${hi.interiorMean} vs ${lo.interiorMean}`);
}
await browser.close(); server.close();
console.log(failed ? `\n${failed} check(s) failed` : '\nall hand-over checks passed');
process.exit(failed ? 1 : 0);
