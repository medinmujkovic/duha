// Pokreće web izdanje tool/e2e/e2e_main.dart u Chromeu bez prozora, uz Firebase
// emulatore. Firebase JS skripte služi iz npm paketa "firebase" (ista verzija koju
// traži firebase_core_web), pa test ne zavisi od interneta.
// Upotreba: firebase emulators:exec --only auth,firestore "node run.mjs <web folder>"
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import puppeteer from 'puppeteer-core';

const root = process.argv[2] || 'web';
const shot = process.argv[3];
const types = {'.js':'text/javascript','.html':'text/html','.json':'application/json','.wasm':'application/wasm','.png':'image/png','.ttf':'font/ttf','.otf':'font/otf','.mjs':'text/javascript'};
const srv = http.createServer((req, res) => {
  let p = decodeURIComponent(req.url.split('?')[0]); if (p.endsWith('/')) p += 'index.html';
  const f = path.join(root, p);
  if (!fs.existsSync(f)) { res.writeHead(404); return res.end(); }
  res.writeHead(200, {'content-type': types[path.extname(f)] || 'application/octet-stream'});
  fs.createReadStream(f).pipe(res);
}).listen(8099);
const browser = await puppeteer.launch({executablePath: process.env.CHROME || '/usr/bin/google-chrome', headless: true,
  args: ['--no-sandbox', '--no-proxy-server', '--window-size=412,900']});
const page = await browser.newPage();
await page.setViewport({width: 412, height: 900, deviceScaleFactor: 1});
await page.setRequestInterception(true);
page.on('request', r => {
  const u = r.url();
  const m = u.match(/gstatic\.com\/firebasejs\/[^/]+\/(firebase-[a-z-]+\.js)/);
  if (m) {
    const f = path.join('node_modules/firebase', m[1]);
    if (fs.existsSync(f)) {
      let body = fs.readFileSync(f, 'utf8');
      return r.respond({status: 200, contentType: 'text/javascript', headers: {'Access-Control-Allow-Origin': '*'}, body});
    }
  }
  if (u.includes('/__fb/')) {
    const f = path.join('node_modules/firebase', u.split('/__fb/')[1]);
    let body = fs.readFileSync(f, 'utf8');
    return r.respond({status: 200, contentType: 'text/javascript', headers: {'Access-Control-Allow-Origin': '*'}, body});
  }
  if (/^https?:\/\/(localhost|127\.0\.0\.1)/.test(u) || u.startsWith('data:') || u.startsWith('blob:')) return r.continue();
  r.abort();
});
let done;
let passed = false;
const finished = new Promise(r => done = r);
page.on('console', m => {
  const t = m.text();
  if (t.includes('E2E:')) console.log(t);
  if (t.includes('E2E: RESULT PASS')) passed = true;
  if (t.includes('E2E: DONE')) done();
});
page.on('pageerror', e => console.log('PAGEERROR', e.message));
await page.goto('http://localhost:8099/', {waitUntil: 'domcontentloaded'});
await Promise.race([finished, new Promise(r => setTimeout(r, Number(process.env.WAIT || 90000)))]);
if (shot) { await new Promise(r => setTimeout(r, 1500)); await page.screenshot({path: shot}); }
await browser.close(); srv.close();
if (!passed) { console.log('E2E test nije prošao.'); process.exit(1); }
