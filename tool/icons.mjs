// Rigenera le icone PNG (Android vecchi e iOS) dallo stesso disegno di ic_launcher_foreground.xml: node tool/icons.mjs "$PWD"
import { createRequire } from 'module'; import fs from 'fs';
const require = createRequire(process.argv[2] + '/tool/'); const { chromium } = require('playwright-core');
const root = process.argv[2], res = root + '/android/app/src/main/res/', ios = root + '/ios/Runner/Assets.xcassets/AppIcon.appiconset/';
const note = `<g fill="#111827"><path d="M54.5,31h5v35h-5z"/><path d="M59,31h0.5C60.5,42 75,44 71,61C70.5,52 64,49 59.5,48.5h-0.5z"/><ellipse cx="48.5" cy="69" rx="11" ry="8.3" transform="rotate(-20 48.5 69)"/></g>`;
const svg = (px, r) => `<body style="margin:0"><svg style="display:block" width="${px}" height="${px}" viewBox="18 18 72 72"><rect x="18" y="18" width="72" height="72" rx="${r}" fill="#F59E0B"/>${note}</svg>`;
const { browserPath } = await import(root + '/' + 'tool/site.mjs');
const b = await chromium.launch({ executablePath: browserPath() });
const shot = async (px, r, out) => { const p = await b.newPage({ viewport: { width: px, height: px } }); await p.setContent(svg(px, r)); await p.screenshot({ path: out, omitBackground: r > 0 }); await p.close(); };
for (const [d, px] of Object.entries({ mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 })) await shot(px, 16, `${res}mipmap-${d}/ic_launcher.png`);
for (const f of fs.readdirSync(ios).filter((f) => f.endsWith('.png'))) { const m = f.match(/-([\d.]+)x[\d.]+@(\d)x/); await shot(Math.round(m[1] * m[2]), 0, ios + f); }
await b.close();
