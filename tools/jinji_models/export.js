const { chromium } = require('playwright'); const fs = require('fs');
(async () => {
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const p = await b.newPage(); p.on('pageerror', e => console.log('PAGEERR', e.message));
  await p.goto('http://localhost:8123/src/export.html');
  await p.waitForFunction('window.DONE', null, { timeout: 300000 });
  const out = await p.evaluate('window.OUT'), meta = await p.evaluate('window.META');
  fs.mkdirSync('glb', { recursive: true });
  for (const [k, v] of Object.entries(out)) fs.writeFileSync(`glb/${k}.glb`, Buffer.from(v, 'base64'));
  fs.writeFileSync('glb/meta.json', JSON.stringify(meta, null, 1));
  console.log(JSON.stringify(meta));
  await b.close();
})();
