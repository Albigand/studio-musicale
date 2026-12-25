// Genera tool/parita.md da parita.json. Lo stato di ogni riga sta in parita_stato.json: { "area | id": "test o escluso: motivo" }
import fs from 'node:fs';
const dir = new URL('.', import.meta.url).pathname;
const rows = JSON.parse(fs.readFileSync(dir + 'parita.json'));
const f = dir + 'parita_stato.json';
const done = fs.existsSync(f) ? JSON.parse(fs.readFileSync(f)) : {};
const PHASE = { menu: 'F4', testata: 'F4', barra: 'F4', 'stats-section': 'F4', 'play-section': 'F4', 'instrument-section': 'F4', piede: 'F4',
  'rhythm-section': 'F5', 'pulse-section': 'F5', 'metro-section': 'F5', 'tuner-section': 'F5', 'vocal-section': 'F5',
  'mine-section': 'F6', 'daily-section': 'F6', 'progress-section': 'F6', 'lessons-section': 'F8', 'info-section': 'F9' };
const esc = s => s.replace(/\|/g, '/');
let open = 0;
const body = rows.map(r => {
  const st = done[`${r.area} | ${r.id}`] || done[`${r.area} | *`] || '';
  if (!st) open++;
  return `| ${r.area} | ${esc(r.id)} | ${esc(r.text)} | ${PHASE[r.area] || 'F4'} | ${st} |`;
});
fs.writeFileSync(dir + 'parita.md', `# Parità con il sito\n\nRighe aperte: ${open} su ${rows.length}\n\n| Area | Controllo | Testo | Fase | Stato |\n|---|---|---|---|---|\n${body.join('\n')}\n`);
console.log(`parità: ${open} aperte su ${rows.length}`);
if (process.argv.includes('--chiusa') && open) process.exit(1);
