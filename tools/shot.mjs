// Screenshot a page of the local web build with headless Chromium.
// usage: node tools/shot.mjs <path under web/, e.g. player/index.html?frame=2> <out.png> [ms to wait] [keys...]
import { chromium } from 'playwright';
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';

const [, , page_, out, wait = '1500', ...keys] = process.argv;
const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '../web');
const types = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json',
  '.png': 'image/png', '.wav': 'audio/wav', '.css': 'text/css' };
const server = http.createServer((req, res) => {
  const p = path.join(root, decodeURIComponent(new URL(req.url, 'http://x').pathname));
  if (!p.startsWith(root) || !fs.existsSync(p) || fs.statSync(p).isDirectory()) { res.writeHead(404); return res.end(); }
  res.writeHead(200, { 'content-type': types[path.extname(p)] || 'application/octet-stream' });
  fs.createReadStream(p).pipe(res);
}).listen(0);
const port = server.address().port;
const exe = process.env.CHROME || `${process.env.HOME}/Library/Caches/ms-playwright/chromium_headless_shell-1228/chrome-headless-shell-mac-arm64/chrome-headless-shell`;
const browser = await chromium.launch(fs.existsSync(exe) ? { executablePath: exe } : {});
const pg = await browser.newPage({ viewport: { width: 800, height: 600 } });
const logs = [];
pg.on('console', m => logs.push(`[${m.type()}] ${m.text()}`));
pg.on('pageerror', e => logs.push(`[pageerror] ${e.message}`));
await pg.goto(`http://localhost:${port}/${page_}`);
for (const k of keys) {
  // "key:ms" holds a key for ms; "wait:ms" waits
  // "eval:<js>" prints the value of an expression in the page
  if (k.startsWith('eval:')) { logs.push('[eval] ' + JSON.stringify(await pg.evaluate(k.slice(5)))); continue; }
  const [name, ms] = k.split(':');
  if (name === 'wait') { await pg.waitForTimeout(+ms); continue; }
  await pg.keyboard.down(name); await pg.waitForTimeout(+(ms || 80)); await pg.keyboard.up(name);
}
await pg.waitForTimeout(+wait);
await pg.screenshot({ path: out });
console.log(logs.slice(-30).join('\n'));
await browser.close();
server.close();
