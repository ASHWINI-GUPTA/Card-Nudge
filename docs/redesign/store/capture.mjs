// Captures Play Store phone screenshots from the HTML mock (docs/redesign/index.html).
// Usage: node capture.mjs <puppeteer-core path> [outDir]
// Output: 1080x2160 PNGs (2:1 — the tallest ratio Play Store accepts), Pixel-style status bar.
import fs from 'fs'; import path from 'path'; import { fileURLToPath, pathToFileURL } from 'url';
const here = path.dirname(fileURLToPath(import.meta.url));
const _m = (await import(pathToFileURL(process.argv[2]).href)).default; const pptr = _m.launch ? _m : _m.default;
const out = process.argv[3] || path.resolve(here, '../../../screenshots/playstore');
fs.mkdirSync(out, { recursive: true });

// ---- 1. build store variant of the mock (original stays untouched) ----
let html = fs.readFileSync(path.join(here, '../index.html'), 'utf8');
const rep = (a, b) => { if (!html.includes(a)) throw new Error('missing: ' + a.slice(0, 50)); html = html.split(a).join(b); };
rep('ASHWINI GUPTA', 'MAANVIK G');
html = html.split('Ashwini Gupta').join('Maanvik G').split('ashwini@gmail.com').join('maanvik@demo.mode');
rep('Good evening, Ashwini', 'Good evening, Maanvik');
rep('<div class="avatar">A</div>', '<div class="avatar">M</div>');
rep('font-size:24px">A</div>', 'font-size:24px">M</div>');
// Android status bar + punch-hole camera instead of the iOS island
const bar = `<div class="island"></div><div class="status"><span>9:41</span><span style="display:flex;gap:6px;align-items:center"><svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor"><path d="M1 9l2 2c4.97-4.97 13.03-4.97 18 0l2-2C16.93 2.93 7.08 2.93 1 9zm8 8l3 3 3-3a4.237 4.237 0 00-6 0zm-4-4l2 2a7.074 7.074 0 0110 0l2-2C15.14 9.14 8.87 9.14 5 13z"/></svg><svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor"><path d="M2 22h20V2z"/></svg><svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor"><path d="M15.67 4H14V2h-4v2H8.33C7.6 4 7 4.6 7 5.33v15.33C7 21.4 7.6 22 8.33 22h7.33c.74 0 1.34-.6 1.34-1.33V5.33C17 4.6 16.4 4 15.67 4z"/></svg></span></div>`;
html = html.replace(/const status=\(\)=>`[^`]*`;/, 'const status=()=>`' + bar + '`;');
const css = `<style>
body{background:#000}.stage{display:block!important;min-height:0!important;background:#000!important}
.top,.rail,.notes,.zonekey{display:none!important}.main{padding:0!important;display:block!important}
.phone{zoom:1!important;width:390px!important;height:780px!important;border-radius:0!important;box-shadow:none!important}
.island{top:12px!important;width:14px!important;height:14px!important;border-radius:50%!important}
.status{height:44px!important;padding:0 22px 8px!important;align-items:flex-end!important}
.mnav{padding-bottom:26px!important}
.fab{display:none!important}
</style></head>`;
html = html.replace('</head>', css);
const gen = path.join(here, '../_playstore_mock.html');
fs.writeFileSync(gen, html);

// ---- 2. screens to capture ----
const SHOTS = [
  { file: '01-dashboard', screen: 'dash' },
  { file: '02-wallet', screen: 'wallet' },
  { file: '03-card-details', screen: 'card', card: 'hdfc' },
  { file: '04-dues', screen: 'dues' },
  { file: '05-bill-detection', screen: 'bills' },
  { file: '06-spend-analysis', screen: 'spend' },
  { file: '07-emi-calculator', screen: 'emi' },
  { file: '08-settings', screen: 'settings' },
];
const edge = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const browser = await pptr.launch({ executablePath: edge, headless: true, args: ['--no-sandbox', '--allow-file-access-from-files'] });
const page = await browser.newPage();
const DPR = 1080 / 390; // 2.769 → exactly 1080 px wide; 780 css px → 2160 px tall
await page.setViewport({ width: 390, height: 780, deviceScaleFactor: DPR });
for (const s of SHOTS) {
  await page.goto(pathToFileURL(gen).href, { waitUntil: 'networkidle0' });
  await page.evaluate((id, c) => { const p = document.querySelector('.phone'); if (c) p.dataset.card = c; mount(p, id, false); }, s.screen, s.card || null);
  await new Promise(r => setTimeout(r, 1800)); // let entry animations settle
  const el = await page.$('.phone');
  await el.screenshot({ path: path.join(out, s.file + '.png') });
  console.log('saved', s.file);
}
await browser.close();
