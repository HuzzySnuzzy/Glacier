// tools/art/render.js: an SVG to a PNG, at the size asked for, in the
// pre-installed Chromium (Playwright).
//
//   node tools/art/render.js in.svg out.png [width height]
const fs = require('fs');
const { chromium } = require('playwright');

(async () => {
  const [input, output, w = '1920', h = '1080'] = process.argv.slice(2);
  const width = parseInt(w, 10), height = parseInt(h, 10);
  const svg = fs.readFileSync(input, 'utf8')
    .replace(/width="\d+" height="\d+"/, `width="${width}" height="${height}"`);
  const browser = await chromium.launch({ args: ['--disable-gpu'] });
  const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 });
  await page.setContent(`<html><body style="margin:0;background:#000">${svg}</body></html>`);
  await page.waitForTimeout(400);
  await page.screenshot({ path: output, clip: { x: 0, y: 0, width, height } });
  await browser.close();
})();
