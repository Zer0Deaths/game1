// Render tools/mockups.html to docs/mockups/*.png at 2x (1800 x 840).
//   node sandbox/ascension_ui/tools/render_mockups.js
const path = require('path');
const fs = require('fs');
const { chromium } = require('playwright');
const OUT = path.join(__dirname, '..', 'docs', 'mockups');
const SCREENS = [['hud', '01_combat_hud'], ['hub', '02_hub'], ['chests', '03_shop_chests'], ['reveal', '04_chest_reveal'],
  ['bag', '05_bag'], ['featured', '06_robux_featured'], ['pass', '07_ascent_pass']];
(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const b = await chromium.launch();
  const page = await b.newPage({ viewport: { width: 900, height: 420 }, deviceScaleFactor: 2 });
  for (const [key, name] of SCREENS) {
    await page.goto(`file://${__dirname}/mockups.html?s=${key}`);
    await page.waitForLoadState('networkidle');
    await page.waitForTimeout(300);
    await page.screenshot({ path: path.join(OUT, name + '.png') });
    console.log('wrote', name);
  }
  await b.close();
})();
