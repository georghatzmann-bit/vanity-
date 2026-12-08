// Renders the hero poster (the still shown without WebGL, with reduced motion and while the scene loads)
// from the real 3D scene: the page in poster mode (?poster) draws the settled "Zündung" frame.
//   node velox-tweaker/website/tools/capture-hero.mjs        -> assets/img/hero-1440.webp (16:9) and hero-720.webp (portrait)
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { loadPlaywright, startServer, site } from '../tests/lib.mjs';

const { chromium } = loadPlaywright();
const server = await startServer();
const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'velox-hero-'));
for (const [name, w, h, out] of [['hero-1440', 1440, 810, 1440], ['hero-720', 720, 1000, 720]]) {
  const ctx = await browser.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 1 });
  const page = await ctx.newPage();
  await page.goto(server.url + '?poster');
  await page.waitForFunction(() => window.__posterReady, null, { timeout: 30000 });
  await page.waitForTimeout(1500);
  const png = path.join(tmp, name + '.png');
  await page.screenshot({ path: png });
  execFileSync('convert', [png, '-strip', '-resize', out + 'x', '-quality', '70', '-define', 'webp:method=6', path.join(site, 'assets/img', name + '.webp')]);
  await ctx.close();
}
await browser.close(); await server.close();
fs.rmSync(tmp, { recursive: true, force: true });
console.log('hero posters written');
