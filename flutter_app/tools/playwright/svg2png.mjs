// Renders SVG diagrams to PNG: node tools/playwright/svg2png.mjs in1.svg [in2.svg ...]
import { chromium } from 'playwright';
import fs from 'node:fs';
import path from 'node:path';
const browser = await chromium.launch();
for (const f of process.argv.slice(2)) {
  const svg = fs.readFileSync(f, 'utf8');
  const vb = /viewBox="([\d.\s-]+)"/.exec(svg)[1].trim().split(/\s+/).map(Number);
  const page = await browser.newPage({ viewport: { width: vb[2], height: vb[3] }, deviceScaleFactor: 1 });
  await page.setContent(`<html><body style="margin:0">${svg}</body></html>`);
  await page.locator('svg').first().screenshot({ path: f.replace(/\.svg$/, '.png') });
  console.log('png', path.basename(f));
  await page.close();
}
await browser.close();
