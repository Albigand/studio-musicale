// Ricava dal sito i dati dell'app. Uso: node tool/extract.mjs   (da rilanciare quando index.html cambia)
import fs from 'node:fs';
import path from 'node:path';
import { openSite, writeJson, ROOT } from './site.mjs';
const { browser, page } = await openSite();
const out = await page.evaluate(() => {
  const plain = x => JSON.parse(JSON.stringify(x));
  const info = {};
  document.querySelectorAll('[data-panel]').forEach(p => {
    info[p.dataset.panel] = [...p.querySelectorAll('h2,h3,h4,p,li')].filter(e => !e.querySelector('p,li') && !e.closest('[data-ephemeral]'))
      .map(e => ({ tag: e.tagName.toLowerCase(), html: e.innerHTML.replace(/\s+/g, ' ').trim() }));
  });
  return {
    data: plain({
      version: APP_VERSION, config: CFG, noteNames: NOTE_NAMES, letters: LETTERS, chords: CHORD_TYPES, intervals: INTERVAL_TYPES,
      instruments: INSTRUMENT_META, stringSets: STRING_SETS, icons: ICON_PATHS, timbres: TIMBRES, valves: VALVES,
      rhythms: RHYTHMS, rhythmGroups: RHYTHM_GROUPS, meters: METERS, groupingNames: GROUPING_NAMES, tapOrder: TAP_ORDER,
      polyRatios: POLY_RATIOS, polyChords: POLY_CHORDS, scales: SCALES, scalePatterns: SCALE_PATTERNS, tempoNames: TEMPO_NAMES,
      tuner: TUNER_INSTRUMENTS, melodyScales: MELODY_SCALES, melodyLength: MELODY_LENGTH, degreeChords: DEGREE_CHORDS, cadences: CADENCES,
      areas: AREAS, dailyBlocks: DAILY_BLOCKS, baseWeights: BASE_WEIGHTS, players: PLAYERS, slots: SLOTS,
      generators: Object.fromEntries(Object.entries(GENERATORS).map(([k, g]) => [k, { icon: g.icon, title: g.title, info: g.info, n: g.n, sec: g.sec }]))
    }),
    i18n: { keys: LANG_KEYS, tables: LANG_TABLES }, lessons: plain(LESSONS), times: LESSON_TIMES, info
  };
});
const controls = await page.evaluate(() => {
  const area = el => (el.closest('section') || el.closest('aside,header,footer,main,body')).id || (el.closest('aside') ? 'menu' : el.closest('header') ? 'testata' : el.closest('footer') ? 'piede' : 'barra');
  const rows = [];
  document.querySelectorAll('main button, main input, main select, main textarea, header button, header input, header select, aside button, footer button, canvas, #controls-bar *').forEach(el => {
    if (!/^(BUTTON|INPUT|SELECT|TEXTAREA|CANVAS)$/.test(el.tagName) || rows.some(r => r.el === el)) return;
    const data = Object.entries(el.dataset).filter(([k]) => k !== 'itemId').map(([k, v]) => `${k}=${v}`).join(' ');
    rows.push({ el, area: area(el), id: el.id || data || el.className.toString().split(' ')[0], tag: el.tagName.toLowerCase(), text: (el.getAttribute('aria-label') || el.closest('label')?.textContent || el.textContent || '').replace(/\s+/g, ' ').trim().slice(0, 60) });
    if (el.tagName === 'SELECT') [...el.options].forEach(o => rows.push({ el: o, area: area(el), id: `${el.id} › ${o.value}`, tag: 'option', text: o.textContent.trim().slice(0, 60) }));
  });
  return rows.map(({ el, ...r }) => r);
});
await browser.close();
console.log([writeJson('assets/data/data.json', out.data), writeJson('assets/data/i18n.json', out.i18n), writeJson('assets/data/lessons.json', out.lessons),
  writeJson('assets/data/lesson_times.json', out.times), writeJson('assets/data/info.json', out.info)].join('\n'));
const parity = path.join(ROOT, 'tool/parita.json');
fs.writeFileSync(parity, JSON.stringify(controls, null, 1));
const by = {}; controls.forEach(c => { by[c.area] = (by[c.area] || 0) + 1; });
console.log('controlli', controls.length, JSON.stringify(by));
console.log(`frasi ${out.i18n.keys.length} · lezioni ${out.lessons.length} · scene ${out.lessons.reduce((s, l) => s + l.scenes.length, 0)} · ritmi ${out.data.rhythms.length} · timbri ${Object.keys(out.data.timbres).length + 5}`);
