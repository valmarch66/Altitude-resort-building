// Pilote interactif de l'export web (contrôle qualité) : garde un Chromium mobile ouvert et reçoit des
// commandes HTTP. Usage : node tools/qa_drive.js <url> <port> [largeur] [hauteur]
// QA_DPR=2 : densité de pixels réduite (rendu logiciel plus rapide dans le conteneur ; défaut 3 = iPhone).
//   curl 'localhost:PORT/tap?x=..&y=..'           toucher (px CSS)
//   curl 'localhost:PORT/drag?x0=&y0=&x1=&y1=&n=' glisser au doigt (événements tactiles CDP)
//   curl 'localhost:PORT/shot?f=out/a.png'        capture
//   curl 'localhost:PORT/wait?ms=1000'
//   curl 'localhost:PORT/logs'                    console du navigateur depuis le dernier appel
//   curl 'localhost:PORT/eval?js=...'             évalue du JS dans la page
//   curl 'localhost:PORT/quit'
const { chromium } = require('playwright');
const http = require('http');
const [url, port, w, h] = process.argv.slice(2);
(async () => {
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const ctx = await browser.newContext({ viewport: { width: +(w || 390), height: +(h || 844) }, deviceScaleFactor: +(process.env.QA_DPR || 3), isMobile: true, hasTouch: true,
    userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1' });
  const page = await ctx.newPage();
  const cdp = await ctx.newCDPSession(page);
  let logs = [];
  page.on('console', (m) => logs.push(m.type() + ': ' + m.text()));
  page.on('pageerror', (e) => logs.push('pageerror: ' + e.message));
  await page.goto(url);
  const touch = (type, x, y) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: type === 'touchEnd' ? [] : [{ x, y, id: 1 }] });
  http.createServer(async (req, res) => {
    const u = new URL(req.url, 'http://x');
    const q = Object.fromEntries(u.searchParams);
    let out = 'ok';
    try {
      switch (u.pathname) {
        case '/tap': await page.touchscreen.tap(+q.x, +q.y); break;
        case '/drag': {
          const n = +(q.n || 15);
          await touch('touchStart', +q.x0, +q.y0);
          for (let i = 1; i <= n; i++) {
            await touch('touchMove', +q.x0 + (q.x1 - q.x0) * i / n, +q.y0 + (q.y1 - q.y0) * i / n);
            await page.waitForTimeout(+(q.dt || 30));
          }
          await touch('touchEnd', 0, 0); break;
        }
        case '/shot': await page.screenshot({ path: q.f }); break;
        case '/wait': await page.waitForTimeout(+q.ms); break;
        case '/logs': out = logs.filter((l) => !l.includes('ReadPixels')).join('\n'); logs = []; break;
        case '/eval': out = String(await page.evaluate(q.js)); break;
        case '/quit': res.end('bye'); await browser.close(); process.exit(0);
      }
    } catch (e) { out = 'ERR ' + e.message; }
    res.end(out + '\n');
  }).listen(+port);
  console.log('ready');
})();
