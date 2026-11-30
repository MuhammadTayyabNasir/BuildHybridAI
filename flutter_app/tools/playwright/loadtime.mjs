// Measures how long the hosted web app takes to show its first Flutter frame
// and lists the slowest requests: node tools/playwright/loadtime.mjs [url]
import { chromium } from 'playwright';
const url = process.argv[2] ?? 'https://buildhybridai-e2cc2.web.app';
const browser = await chromium.launch({ args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader'] });
const page = await browser.newPage({ viewport: { width: 390, height: 844 } });
const t0 = Date.now();
const reqs = new Map();
page.on('request', (r) => reqs.set(r, { url: r.url(), start: Date.now() - t0 }));
page.on('requestfinished', async (r) => {
  const e = reqs.get(r); if (!e) return;
  e.end = Date.now() - t0;
  try { const s = await r.sizes(); e.kb = Math.round(s.responseBodySize / 1024); } catch {}
});
page.on('requestfailed', (r) => { const e = reqs.get(r); if (e) { e.end = Date.now() - t0; e.failed = r.failure()?.errorText; } });
await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 300000 });
await page.waitForFunction(() => !document.querySelector('#loader, .loader, #pma-loader') || document.querySelector('flt-glass-pane, flutter-view'), null, { timeout: 300000 }).catch(() => {});
await page.waitForSelector('flt-semantics-placeholder, flutter-view', { state: 'attached', timeout: 300000 }).catch(() => {});
console.log('flutter view attached at', Date.now() - t0, 'ms');
await page.waitForTimeout(8000);
const list = [...reqs.values()].map((e) => ({ ...e, dur: (e.end ?? (Date.now() - t0)) - e.start }))
  .sort((a, b) => b.dur - a.dur).slice(0, 15);
for (const e of list) console.log(`${String(e.dur).padStart(7)}ms start ${String(e.start).padStart(6)} ${e.kb ?? '?'}KB ${e.failed ?? (e.end ? '' : 'PENDING')} ${e.url.slice(0, 110)}`);
await browser.close();
