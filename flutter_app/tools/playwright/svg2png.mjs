// Renders SVG diagrams to PNG: node tools/playwright/svg2png.mjs in1.svg [in2.svg ...]
import { chromium } from 'playwright';
import fs from 'node:fs';
import path from 'node:path';
const browser = await chromium.launch();
for (const f of process.argv.slice(2)) {
  const svg = fs.readFileSync(f, 'utf8');
  // viewBox values may be separated by spaces or commas; fall back to width/height.
  const vbm = /viewBox\s*=\s*["']([^"']+)["']/.exec(svg);
  const vb = vbm ? vbm[1].trim().split(/[\s,]+/).map(Number) : [];
  const attr = (n) => parseFloat((new RegExp(`\\s${n}\\s*=\\s*["']([\\d.]+)`).exec(svg) || [])[1]);
  const width = Math.round(vb[2] || attr('width'));
  const height = Math.round(vb[3] || attr('height'));
  if (!(width > 0 && height > 0)) { console.log('skip (no size)', path.basename(f)); continue; }
  const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 });
  await page.setContent(`<html><body style="margin:0">${svg}</body></html>`);
  await page.locator('svg').first().screenshot({ path: f.replace(/\.svg$/, '.png') });
  console.log('png', path.basename(f));
  await page.close();
}
await browser.close();
