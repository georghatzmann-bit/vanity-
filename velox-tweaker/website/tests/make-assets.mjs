// Regenerates the one image the site draws from its own brand files:
//   assets/img/og.png  - the social preview (OpenGraph), 1200x630: the VELOX 3 wordmark on ink and one line
// Usage: node website/tests/make-assets.mjs
import path from 'node:path';
import { loadPlaywright, startServer, site } from './lib.mjs';

const { chromium } = loadPlaywright();
const server = await startServer();
const browser = await chromium.launch();
try {
  const og = await browser.newPage({ viewport: { width: 1200, height: 630 }, deviceScaleFactor: 1 });
  await og.goto(server.url + 'brand/fonts.css');   // same origin as the images below, so the fonts resolve
  await og.setContent(`<!doctype html><html><head><link rel="stylesheet" href="${server.url}brand/fonts.css"></head>
  <body style="margin:0;background:#09120F;width:1200px;height:630px;position:relative;overflow:hidden;font-family:'Hanken Grotesk',sans-serif">
    <img src="${server.url}brand/wordmark.svg" style="position:absolute;left:84px;top:96px;width:300px;height:auto">
    <div style="position:absolute;left:80px;top:250px;color:#EAF2ED;font:700 92px/0.98 'Bricolage Grotesque',sans-serif;letter-spacing:-3px">Ein Klick.<br>Dein PC, optimiert.</div>
    <div style="position:absolute;left:84px;top:500px;color:#A3B8AE;font-size:30px;font-weight:500">Kostenlos für Windows 10 und 11. Alles rückgängig.</div>
    <div style="position:absolute;left:0;bottom:0;width:1200px;height:6px;background:#D6F23E"></div>
  </body></html>`, { waitUntil: 'networkidle' });
  await og.evaluate(() => document.fonts.ready);
  await og.waitForTimeout(400);
  await og.screenshot({ path: path.join(site, 'assets/img/og.png') });
  console.log('assets/img/og.png written');
} finally {
  await browser.close();
  await server.close();
}
