// tools/art/render.js: an SVG to a PNG, at the size asked for, in the
// pre-installed Chromium (Playwright).
//
//   node tools/art/render.js in.svg out.png [width height] [--transparent]
//
// --transparent keeps what the SVG leaves empty see-through (an icon cut to
// a shape: tools/art/perk_icons.py).
const fs = require('fs');
const { chromium } = require('playwright');

(async () => {
  const args = process.argv.slice(2);
  const clear = args.includes('--transparent');
  const [input, output, w = '1920', h = '1080'] = args.filter((a) => a !== '--transparent');
  const width = parseInt(w, 10), height = parseInt(h, 10);
  const svg = fs.readFileSync(input, 'utf8')
    .replace(/width="\d+" height="\d+"/, `width="${width}" height="${height}"`);
  const browser = await chromium.launch({ args: ['--disable-gpu'] });
  const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 });
  await page.setContent(`<html><body style="margin:0;background:${clear ? 'transparent' : '#000'}">${svg}</body></html>`);
  await page.waitForTimeout(400);
  await page.screenshot({ path: output, clip: { x: 0, y: 0, width, height }, omitBackground: clear });
  await browser.close();
})();
