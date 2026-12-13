// Render mockups.html views to PNG.
// Usage: node docs/mockups/src/render.js   (needs Playwright + Chromium)
const path = require("path");
const { chromium } = require("playwright");

const SRC = "file://" + path.join(__dirname, "mockups.html");
const OUT = path.join(__dirname, "..");
const VIEWS = [
  { name: "chart", selector: "#chart .frame", file: "01-chart-setup-sweep.png" },
  { name: "panels", selector: "#panels .wrap", file: "02-panel-gatekeeper.png" },
  { name: "phone", selector: "#phone .wrap", file: "03-phone-alert.png" },
];

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1700, height: 1000 }, deviceScaleFactor: 2 });
  for (const v of VIEWS) {
    await page.goto(SRC);
    await page.evaluate((name) => { document.body.dataset.view = name; }, v.name);
    await page.evaluate(() => document.fonts.ready);
    await page.locator(v.selector).screenshot({ path: path.join(OUT, v.file) });
    console.log("wrote", v.file);
  }
  await browser.close();
})();
