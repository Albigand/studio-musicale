// Apre il sito (index.html, mai modificato) in Chromium headless: fa da fonte dei dati e da oracolo per i test.
import { chromium } from 'playwright-core';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
export const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
export function browserPath() {
  if (process.env.CHROMIUM) return process.env.CHROMIUM;
  const base = path.join(process.env.HOME, '.cache/ms-playwright');
  const dir = fs.readdirSync(base).filter(d => d.startsWith('chromium_headless_shell')).sort().pop();
  const walk = d => fs.readdirSync(d, { withFileTypes: true }).flatMap(e => (e.isDirectory() ? walk(path.join(d, e.name)) : [path.join(d, e.name)]));
  return walk(path.join(base, dir)).find(f => /\/(headless_shell|chrome-headless-shell)$/.test(f));
}
// seme riproducibile al posto di Math.random: stesso algoritmo in test/support/mulberry.dart
export const SEED = `window.__seed = s => { let a = s >>> 0; Math.random = () => { a = (a + 0x6D2B79F5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }; __seed(1);`;
export async function openSite({ lang = 'it', patch, width = 390, height = 844 } = {}) {
  const browser = await chromium.launch({ executablePath: browserPath() });
  const page = await browser.newPage({ viewport: { width, height }, locale: 'it-IT', timezoneId: 'Europe/Rome' });
  const errors = [];
  page.on('pageerror', e => errors.push(e.message));
  await page.addInitScript(SEED);
  const url = pathToFileURL(path.join(ROOT, 'index.html')).href;
  if (patch) await page.route(u => u.href.startsWith(url), r => r.fulfill({ contentType: 'text/html; charset=utf-8', body: patch(fs.readFileSync(path.join(ROOT, 'index.html'), 'utf8')) }));
  await page.goto(`${url}?lang=${lang}`);
  if (errors.length) throw new Error(errors.join('\n'));
  return { browser, page, errors };
}
export function writeJson(rel, data) {
  const f = path.join(ROOT, rel);
  fs.mkdirSync(path.dirname(f), { recursive: true });
  fs.writeFileSync(f, JSON.stringify(data));
  return `${rel} ${(fs.statSync(f).size / 1024).toFixed(0)} KB`;
}
