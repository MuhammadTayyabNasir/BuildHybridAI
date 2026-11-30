// UI hand-off screenshots of the web build at phone and desktop sizes.
// Navigation clicks by position (bottom bar on phones, sidebar on desktop),
// because text matching also hits cards that mention the same words.
//   node tools/playwright/handoff.mjs [baseUrl] [outDir]
import { chromium } from 'playwright';
import fs from 'node:fs';
import path from 'node:path';

const base = process.argv[2] ?? 'http://localhost:8787';
const out = process.argv[3] ?? 'build/handoff';
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const log = [];

const sizes = [
  {
    name: 'web-phone', width: 390, height: 844,
    nav: { today: [95, 798], assistant: [195, 798], insights: [262, 798], sections: [328, 798] },
    dabba: [335, 715],
  },
  {
    name: 'web-desktop', width: 1440, height: 900,
    nav: { today: [95, 138], assistant: [95, 190], insights: [95, 242], sections: [95, 294] },
    dabba: [120, 785], account: [120, 868],
  },
];

async function tapText(page, text) {
  for (const loc of [
    page.getByRole('button', { name: new RegExp(text, 'i') }).first(),
    page.getByText(text, { exact: false }).first(),
  ]) {
    if (!(await loc.count())) continue;
    try {
      await loc.click({ timeout: 4000, force: true });
      await wait(1500);
      return true;
    } catch { /* try next */ }
  }
  log.push(`text "${text}" not found`);
  return false;
}

const launchArgs = ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'];
const browser = await chromium
  .launch({ channel: 'chrome', args: launchArgs })
  .catch(() => chromium.launch({ args: launchArgs }));

for (const s of sizes) {
  const dir = path.join(out, s.name);
  fs.mkdirSync(dir, { recursive: true });
  const ctx = await browser.newContext({ viewport: { width: s.width, height: s.height } });
  const page = await ctx.newPage();
  let n = 0;
  const shot = async (name) => {
    await wait(1200);
    n++;
    await page.screenshot({ path: path.join(dir, `${String(n).padStart(2, '0')}-${name}.png`) });
  };
  const go = async (where) => {
    await page.mouse.click(...s.nav[where]);
    await wait(1800);
  };

  await page.goto(base, { waitUntil: 'networkidle', timeout: 120000 });
  await page.waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 60000 });
  await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
  await wait(1500);
  await shot('login');
  if (await tapText(page, 'Create account')) {
    await shot('create-account');
    await tapText(page, 'Sign in');
  }
  if (!(await tapText(page, 'Try the demo'))) {
    log.push(`[${s.name}] demo button not found`);
    await ctx.close();
    continue;
  }
  await wait(6000);
  await shot('dabba-tour');
  await tapText(page, 'Skip tour');
  await shot('today');
  await page.mouse.move(s.width / 2, s.height / 2);
  await page.mouse.wheel(0, 700);
  await shot('today-scrolled');
  await page.mouse.wheel(0, -2000);
  await wait(500);

  await page.mouse.click(...s.dabba);
  await shot('dabba-explains');
  await page.keyboard.press('Escape');
  await wait(800);

  await go('assistant');
  await shot('assistant');
  const box = page.locator('flt-semantics input, flt-semantics textarea').last();
  if (await box.count()) {
    await box.focus();
    await page.keyboard.type('peri peri humidity 45');
    await page.keyboard.press('Enter');
    await shot('assistant-readback');
  } else log.push(`[${s.name}] assistant box not found`);

  await go('insights');
  await shot('insights');
  await go('sections');
  await shot('sections');
  await page.mouse.move(s.width / 2, s.height / 2);
  await page.mouse.wheel(0, 700);
  await shot('sections-scrolled');
  await page.mouse.wheel(0, -2000);
  await wait(500);

  for (const [label, name] of [
    ['Weekly presentation', 'presentation'],
    ['Paper forms', 'paper-forms'],
    ['Automations', 'automations'],
    ['Settings', 'settings'],
  ]) {
    await go('sections');
    // Settings sits inside the header's Menu popup.
    if (label === 'Settings') await tapText(page, 'Menu');
    if (await tapText(page, label)) {
      await shot(name);
      await page.goBack().catch(() => {});
    }
  }

  if (s.account) {
    await go('today');
    await page.mouse.click(...s.account);
    await shot('account-menu');
    await page.keyboard.press('Escape');
  }
  await ctx.close();
}
await browser.close();
fs.writeFileSync(path.join(out, 'log.txt'), log.join('\n'));
console.log(log.join('\n') || 'ok');
