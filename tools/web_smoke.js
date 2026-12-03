// Ouvre l'export web dans Chromium headless, attend le rendu et fait une capture.
// Usage : node tools/web_smoke.js <url> <out.png> [mobile|landscape]
//   mobile    : iPhone en portrait (390x844 pt, Retina ×3, tactile) — la cible du jeu
//   landscape : iPhone en paysage (contrôle de secours)
const { chromium, devices } = require('playwright');
(async () => {
  const [url, out, mode] = process.argv.slice(2);
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const iphone = devices['iPhone 13'];
  const ctx = mode === 'mobile'
    ? await browser.newContext({
      ...iphone, viewport: { width: 390, height: 844 }, deviceScaleFactor: 3, isMobile: true, hasTouch: true,
    })
    : mode === 'landscape'
      ? await browser.newContext({ ...devices['iPhone 13 landscape'] })
      : await browser.newContext({ viewport: { width: 1280, height: 720 } });
  const page = await ctx.newPage();
  const logs = [];
  page.on('console', (m) => logs.push(m.type() + ': ' + m.text()));
  page.on('pageerror', (e) => logs.push('pageerror: ' + e.message));
  await page.goto(url);
  await page.waitForFunction(() => {
    const s = document.getElementById('status');
    // L'écran de chargement est retiré du DOM une fois le jeu démarré.
    return !s || getComputedStyle(s).visibility === 'hidden' || s.style.display === 'none';
  }, null, { timeout: 120000 }).catch(() => logs.push('timeout: écran de chargement toujours visible'));
  await page.waitForTimeout(8000);
  await page.screenshot({ path: out });
  console.log(logs.filter((l) => !l.includes('ALSA')).slice(-15).join('\n'));
  await browser.close();
})();
