// End-to-end check: the real computer app + the phone page in a phone-sized, slowed-down browser.
import { chromium } from 'playwright';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import jsQR from 'jsqr';
import { PNG } from 'pngjs';

const here = path.dirname(new URL(import.meta.url).pathname);
const BIN = process.env.KMP_BIN || path.join(here, '..', 'dist', 'keepmyphotos-test');
const ROOT = process.env.E2E_DIR || '/tmp/kmp-e2e';
const OUT = process.env.SHOTS || path.join(here, 'shots');
const CFG = `${ROOT}/cfg`, BACKUP = `${ROOT}/backup`;
fs.rmSync(CFG, { recursive: true, force: true });
fs.rmSync(BACKUP, { recursive: true, force: true });
fs.mkdirSync(OUT, { recursive: true });
const results = [];
const ok = (name, cond, extra = '') => { results.push({ name, pass: !!cond, extra }); console.log((cond ? 'PASS ' : 'FAIL ') + name + (extra ? ' — ' + extra : '')); };

let proc;
function startServer() {
  proc = spawn(BIN, ['--config', CFG, '--backup-dir', BACKUP, '--background',
    '--address', '127.0.0.1', '--admin-port', '18764', '--port', '18765', '--secure-port', '18766'], { stdio: 'inherit' });
  return new Promise(r => setTimeout(r, 800));
}
const sha = f => crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex');
function backedUpHashes() {
  const out = new Map();
  const walk = d => { for (const e of fs.readdirSync(d, { withFileTypes: true })) {
    const p = path.join(d, e.name);
    if (e.name === '.keepmyphotos') continue;
    if (e.isDirectory()) walk(p); else out.set(sha(p), p);
  } };
  if (fs.existsSync(BACKUP)) walk(BACKUP);
  return out;
}

await startServer();
// CHROMIUM_PATH lets you use a browser you already have; otherwise Playwright's own.
const browser = await chromium.launch({
  headless: true,
  executablePath: process.env.CHROMIUM_PATH || undefined,
  args: process.env.CHROMIUM_PATH ? ['--no-sandbox', '--no-zygote', '--disable-gpu'] : [],
});

// ---- Computer page ----
const desk = await browser.newPage({ viewport: { width: 1200, height: 860 } });
await desk.goto('http://127.0.0.1:18764/');
await desk.waitForFunction(() => { const i = document.getElementById('qr'); return i && i.complete && i.naturalWidth > 0; }, null, {timeout: 20000});
await desk.screenshot({ path: `${OUT}/computer-start.png` });
const qrB64 = await desk.evaluate(async () => {
  const r = await fetch(document.getElementById('qr').src); const b = new Uint8Array(await r.arrayBuffer());
  let s = ''; b.forEach(x => s += String.fromCharCode(x)); return btoa(s);
});
const png = PNG.sync.read(Buffer.from(qrB64, 'base64'));
const code = jsQR(new Uint8ClampedArray(png.data), png.width, png.height);
ok('QR code on the computer page can be read', code && code.data.startsWith('http://'), code && code.data.replace(/k=[^&]+/, 'k=…'));
const pairURL = code.data;

// ---- Phone: low-end Android profile ----
const phoneCtx = await browser.newContext({
  viewport: { width: 360, height: 740 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true,
  userAgent: 'Mozilla/5.0 (Linux; Android 10; moto e(7)) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
});
const phone = await phoneCtx.newPage();
const cdp = await phoneCtx.newCDPSession(phone);
await cdp.send('Emulation.setCPUThrottlingRate', { rate: 6 }); // roughly a cheap phone
await cdp.send('Network.enable');
await cdp.send('Network.emulateNetworkConditions', { offline: false, latency: 20, downloadThroughput: 5e6 / 8 * 4, uploadThroughput: 20e6 / 8 });
const t0 = Date.now();
await phone.goto(pairURL);
await phone.waitForSelector('#screen-pair:not([hidden])');
const loadMs = Date.now() - t0;
ok('Phone page opens on a slow phone in under 3 s', loadMs < 3000, `${loadMs} ms with CPU slowed 6x`);
ok('Secret removed from the address bar', !(await phone.evaluate(() => location.href)).includes('k='));
await phone.screenshot({ path: `${OUT}/phone-1-connect.png` });
ok('Phone name suggested', (await phone.inputValue('#phone-name')) === 'Android phone');
await phone.tap('#pair-btn');
await phone.waitForSelector('#screen-home:not([hidden])');
await phone.screenshot({ path: `${OUT}/phone-2-home.png` });

async function choose(files) {
  const [fc] = await Promise.all([phone.waitForEvent('filechooser'), phone.tap('#pick-btn')]);
  await fc.setFiles(files);
}
if (!fs.existsSync(`${ROOT}/media`)) throw new Error(`Make test media first: python3 e2e/make_media.py ${ROOT}`);
const media = fs.readdirSync(`${ROOT}/media`).map(f => `${ROOT}/media/${f}`);
const start1 = Date.now();
await choose(media);
await phone.waitForFunction(() => parseInt(document.getElementById('pct').textContent, 10) >= 15, null, { timeout: 60000 });
await phone.screenshot({ path: `${OUT}/phone-3-copying.png` });
await phone.waitForSelector('#screen-done:not([hidden])', { timeout: 180000 });
await phone.screenshot({ path: `${OUT}/phone-4-done.png` });
const secs1 = (Date.now() - start1) / 1000;
const heap = await phone.evaluate(() => performance.memory ? performance.memory.usedJSHeapSize : 0);
ok('Page memory stays small while sending a 25 MB video', heap < 30e6, `${(heap / 1e6).toFixed(1)} MB JavaScript memory`);
let have = backedUpHashes();
const allThere = media.every(f => have.has(sha(f)));
ok(`All ${media.length} files arrived byte for byte`, allThere, `${secs1.toFixed(1)} s for ${(media.reduce((a, f) => a + fs.statSync(f).size, 0) / 1e6).toFixed(0)} MB`);
ok('Done message names the computer', /safe on/.test(await phone.textContent('#done-detail')), await phone.textContent('#done-detail'));

// Same photos again: nothing should be sent twice.
await phone.tap('#again-btn');
const before = have.size;
const start2 = Date.now();
await choose(media);
await phone.waitForSelector('#screen-done:not([hidden])', { timeout: 60000 });
ok('Choosing the same photos again sends nothing', backedUpHashes().size === before, `${((Date.now() - start2) / 1000).toFixed(1)} s; says "${await phone.textContent('#done-detail')}"`);
await phone.screenshot({ path: `${OUT}/phone-5-already-safe.png` });

// Wi-Fi drops / computer restarts in the middle of a video.
await phone.tap('#again-btn');
await cdp.send('Network.emulateNetworkConditions', { offline: false, latency: 40, downloadThroughput: 1e6, uploadThroughput: 2e6 / 8 });
const vid2 = `${ROOT}/media2/VID_2002.mp4`;
await choose([vid2]);
await phone.waitForFunction(() => parseInt(document.getElementById('pct').textContent, 10) >= 8, null, { timeout: 120000 });
proc.kill('SIGKILL');
const killedAt = Date.now();
await phone.waitForFunction(() => /Trying again|Can't reach/.test(document.getElementById('work-detail').textContent), null, { timeout: 200000 });
console.log('phone noticed after', (Date.now() - killedAt) / 1000, 's');
await phone.screenshot({ path: `${OUT}/phone-6-retrying.png` });
await new Promise(r => setTimeout(r, 4000));
await startServer();
await cdp.send('Network.emulateNetworkConditions', { offline: false, latency: 20, downloadThroughput: 5e6, uploadThroughput: 20e6 / 8 });
await phone.waitForSelector('#screen-done:not([hidden])', { timeout: 240000 });
ok('Video finishes after the computer restarts mid-way, and is not damaged', backedUpHashes().has(sha(vid2)));
const partial = fs.readdirSync(`${BACKUP}/.keepmyphotos/partial`);
ok('No half-sent files left behind', partial.length === 0, partial.join(','));

// Bangla
await phone.tap('#again-btn');
await phone.tap('#menu-btn');
await phone.screenshot({ path: `${OUT}/phone-7-settings.png` });
const langCount = await phone.locator('#lang-select option').count();
await phone.selectOption('#lang-select', 'es');
await phone.waitForFunction(() => document.documentElement.lang === 'es');
await phone.tap('#sheet-close');
await phone.screenshot({ path: `${OUT}/phone-8-home-spanish.png` });
ok('Language setting switches the page', (await phone.textContent('#pick-btn')) !== 'Back up photos', `${langCount - 1} languages; button says "${await phone.textContent('#pick-btn')}"`);
await phone.selectOption('#lang-select', 'ar').catch(() => {});
await phone.evaluate(() => KMPi18n.use('ar'));
ok('Right-to-left languages flip the page', (await phone.evaluate(() => document.documentElement.dir)) === 'rtl');
await phone.evaluate(() => { localStorage.removeItem('kmp-lang'); return KMPi18n.use(''); });

// Computer page after the backup
const desk2 = await browser.newPage({ viewport: { width: 1200, height: 860 } });
await desk2.goto('http://127.0.0.1:18764/');
await desk2.waitForFunction(() => document.querySelectorAll('#phones li').length > 0);
await desk2.screenshot({ path: `${OUT}/computer-after.png` });
ok('Computer page lists the phone and the count', (await desk2.textContent('#count')) === String(media.length + 1));
await desk2.selectOption('#lang-select', 'fr');
await desk2.waitForFunction(() => document.documentElement.lang === 'fr');
await desk2.screenshot({ path: `${OUT}/computer-french.png` });
await desk2.selectOption('#lang-select', '');
await desk2.waitForFunction(() => document.documentElement.lang === 'en');

// Removing the phone on the computer stops it.
desk2.once('dialog', d => d.accept());
await desk2.click('#phones li button');
await new Promise(r => setTimeout(r, 500));
await choose([media[0]]);
await phone.waitForSelector('#screen-error:not([hidden])', { timeout: 30000 });
ok('A removed phone is told to scan again', /disconnected/.test(await phone.textContent('#error-text')));

await browser.close();
proc.kill();
fs.writeFileSync(`${OUT}/results.json`, JSON.stringify(results, null, 2));
const failed = results.filter(r => !r.pass).length;
console.log(`\n${results.length - failed} of ${results.length} checks passed`);
process.exit(failed ? 1 : 0);
