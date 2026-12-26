// Oracolo delle lezioni: tempi di ogni scena (nel repo) e un fotogramma per scena (fuori dal repo).
// Uso: node tool/fixtures_lessons.mjs <cartella dei fotogrammi>
import fs from 'node:fs';
import path from 'node:path';
import { openSite, writeJson } from './site.mjs';
const dir = process.argv[2]; fs.mkdirSync(dir, { recursive: true });
// sceneAt è privata: si espone su una copia della pagina in memoria, index.html non si tocca
const { browser, page } = await openSite({ patch: h => h.replace('_S: S, _frame: frame }', '_S: S, _frame: frame, _sceneAt: sceneAt }') });
await page.evaluate(() => document.fonts.ready);
const scenes = await page.evaluate(() => {
  const out = [];
  for (const lang of LANGS) { Lessons._S.lang = lang; for (const l of LESSONS) l.scenes.forEach((sc, i) => {
    const tm = LESSON_TIMES[l.id][lang], [a, m, marks] = tm.s[i], end = i + 1 < tm.s.length ? tm.s[i + 1][0] : tm.d;
    if (lang !== 'it' && (i % 3)) return;
    for (const T of [a + 0.2, (marks[0] + marks[marks.length - 1]) / 2, m + Math.min(0.6, (end - m) / 2)]) {
      const s = Lessons._sceneAt(l, T), notes = [...new Set(s.cues.flatMap(c => c.n || []))].slice(0, 6);
      out.push([l.id, lang, T, s.i, s.same ? 1 : 0, s.t, s.e, s.r, s.p, s.any, s.first, s.kick, s.end, notes.map(n => [n, s.on(n), s.since(n), s.onPc(n % 12), s.sincePc(n % 12), s.note(n)]), sayParts(sc.say[LANGS.indexOf(lang)]).length]);
    }
  }); }
  return out;
});
console.log(writeJson('test/fixtures/lessons.json', scenes));
const shots = await page.evaluate(() => {
  const cv = document.createElement('canvas'), out = []; cv.width = 270; cv.height = 480; const c = cv.getContext('2d'); Lessons._S.lang = 'it'; Lessons._S.cc = true;
  for (const l of LESSONS) l.scenes.forEach((_, i) => {
    const tm = LESSON_TIMES[l.id].it, [a, m] = tm.s[i], end = i + 1 < tm.s.length ? tm.s[i + 1][0] : tm.d, times = [m + Math.min(0.35, (end - m) / 2)];
    if (i && i % 4 === 1) times.push(a + 0.22); // passaggio fra due scene
    times.forEach((T, k) => { c.setTransform(0.25, 0, 0, 0.25, 0, 0); c.globalAlpha = 1; Lessons._frame(c, l, T); out.push([`${l.id}-${i}${k ? 'x' : ''}`, l.scenes[i].draw, T, cv.toDataURL('image/png')]); });
  });
  return out;
});
shots.forEach(([n, , , d]) => fs.writeFileSync(path.join(dir, `${n}.png`), Buffer.from(d.split(',')[1], 'base64')));
fs.writeFileSync(path.join(dir, 'elenco.json'), JSON.stringify(shots.map(s => s.slice(0, 3))));
console.log(`${shots.length} fotogrammi`);
await browser.close();
