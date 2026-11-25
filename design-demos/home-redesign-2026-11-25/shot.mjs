import { chromium } from '/Users/adam/.dsh/profiles/desktop/node_modules/playwright/index.mjs';
const files = ['A-viewfinder','B-proof','C-cabinet'];
const browser = await chromium.launch({ channel: 'chrome' });
const ctx = await browser.newContext({ viewport: { width: 430, height: 932 }, deviceScaleFactor: 3 });
const page = await ctx.newPage();
for (const f of files) {
  await page.goto(`file:///Users/adam/code/apple/PocketCCD/.tmp/home9/${f}.html`);
  await page.waitForTimeout(400);
  const el = await page.$('.phone');
  await el.screenshot({ path: `${f}.png` });
  console.log('shot', f);
}
await browser.close();
