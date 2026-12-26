// Unisce più immagini in un foglio da guardare: node tool/sheet.mjs uscita.png colonne larghezza a.png b.png …
import { chromium } from 'playwright-core';
import fs from 'node:fs';
import path from 'node:path';
import { browserPath } from './site.mjs';

const [out, cols, w, ...files] = process.argv.slice(2);
const browser = await chromium.launch({ executablePath: browserPath() });
const page = await browser.newPage({ viewport: { width: cols * (+w + 8), height: 800 } });
await page.setContent(`<body style="margin:0;background:#555;display:grid;grid-template-columns:repeat(${cols},${w}px);gap:8px;padding:4px">${files.map(f => `<figure style="margin:0;color:#fff;font:12px sans-serif">${path.basename(f, '.png')}<img style="width:100%;display:block" src="data:image/png;base64,${fs.readFileSync(f).toString('base64')}"></figure>`).join('')}`);
await page.screenshot({ path: out, fullPage: true });
await browser.close();
