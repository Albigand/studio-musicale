// Risultati attesi per la logica: il sito calcola, i test Dart confrontano. Uso: node tool/fixtures_logic.mjs
import { openSite, writeJson } from './site.mjs';
const { browser, page } = await openSite();
await page.clock.setFixedTime(new Date('2026-03-14T10:00:00'));
const out = await page.evaluate(() => {
  const F = {}, say = new Set(), keep = s => { say.add(Lang ? s.replace(/^<span>(.*)<\/span>$/s, '$1') : s); return s; };
  const DIFF = ['easy', 'medium', 'hard'], INST = Object.keys(INSTRUMENT_META);
  const feedback = []; const own = setFeedback; setFeedback = (k, m) => { feedback.push(m); keep(m); };
  let seed = 100;
  // note, intervalli, accordi, melodie, giri: cinque domande di fila per ogni combinazione
  F.pitch = [];
  for (const mode of ['notes', 'intervals', 'chords', 'melody', 'cadence']) for (const inst of INST) for (const diff of DIFF) for (const root of [0, 3, 10]) {
    state.trainingMode = mode; state.instrument = inst; state.rootPitchClass = root; state.difficulty = diff;
    const b = getOctaveBounds(); state.baseOctave = Math.min(b.max, Math.max(b.min, INSTRUMENT_META[inst].defaultOctave + (root === 10 ? -1 : 0)));
    state.targetNote = state.targetChord = state.targetInterval = null; Melody._state.notes = []; Cadence._state.target = null;
    rebuildInstrumentState();
    __seed(++seed);
    const got = [];
    for (let i = 0; i < 5; i++) {
      pickNewTargetNote(false);
      got.push(mode === 'notes' ? state.targetNote.midi : mode === 'intervals' ? [state.targetInterval.rootMidi, state.targetInterval.type.id] : mode === 'chords' ? [state.targetChord.rootMidi, state.targetChord.type.id]
        : mode === 'melody' ? [Melody._state.scale.id, ...Melody._state.notes] : [Cadence._state.target.seq, ...Cadence._state.options.map(o => o.seq)]);
    }
    F.pitch.push({ mode, inst, diff, root, oct: state.baseOctave, bounds: b, seed, notes: state.notes.map(n => n.midi), playable: state.playableNotes.map(n => n.midi), got });
  }
  // generatori de «Il Mio Strumento»
  F.gens = [];
  for (const who of [...Object.keys(PLAYERS), null]) for (const notation of ['it', 'en']) for (const diff of DIFF) {
    Mine._state.player = who; state.notation = notation; state.difficulty = diff; state.instrument = 'piano';
    for (const g of Mine.gens()) {
      const log = [], own = { play: synth.play, click: synth.click, chord: synth.playChord };
      synth.play = (i, m, d) => log.push([+(synth.startDelay || 0).toFixed(6), +m.toFixed(6), d]);
      synth.click = (t, a) => log.push([+t.toFixed(6), a]);
      synth.startDelay = 0;
      __seed(++seed);
      const list = [];
      for (let i = 0; i < 4; i++) {
        const q = GENERATORS[g].make(Mine._context());
        log.length = 0; q.play();
        const play = [...log];
        const choices = q.choices.map(c => { log.length = 0; if (c.play) c.play(); keep(c.label); if (c.sub) keep(c.sub); return [c.label, c.sub || null, c.play ? [...log] : null]; });
        keep(q.text); keep(q.explain);
        list.push({ text: q.text, explain: q.explain, answer: q.answer, silent: !!q.silent, play, choices });
      }
      Object.assign(synth, { play: own.play, click: own.click, playChord: own.chord }); delete synth.play; delete synth.click; delete synth.playChord;
      F.gens.push({ who, notation, diff, gen: g, seed, sound: Mine._context().sound, list });
    }
  }
  state.notation = 'it';
  // ritmi
  F.meters = {};
  for (let n = 2; n <= 16; n++) for (const d of [4, 8, 16]) F.meters[`${n}/${d}`] = meterRhythms(`${n}/${d}`).map(r => { keep(r.name); keep(r.info); return { id: r.id, name: r.name, a: r.a, info: r.info, div: divOf(r), groups: r.groups || defaultGroups(n, d) }; });
  F.groupings = [...Array(17).keys()].map(groupings);
  // nomi delle note, scale, voci dei giri
  F.names = {}; F.seqs = [];
  for (const notation of ['it', 'en']) for (let root = 0; root < 12; root++) {
    state.notation = notation; state.rootPitchClass = root;
    F.names[`${notation}${root}`] = CADENCES.map(c => [Cadence.chordNames(c), Cadence.voicing(c)]);
    const spell = SCALES.filter(s => s.up.length === 7).map(s => { const f = makeSpeller(root, s.up.map((x, i) => [i, x])); return [s.id, ...[...Array(26).keys()].map(i => f(47 + i))]; });
    F.names[`${notation}${root}s`] = spell;
  }
  state.notation = 'it';
  for (const s of SCALES) for (const p of SCALE_PATTERNS) for (const o of [1, 2]) { __seed(++seed); F.seqs.push([s.id, p.id, o, seed, buildScaleSequence(s, p.id, o).map(x => [x.degree, x.semis])]); }
  // punteggio, progressi, scelta pesata, programma del giorno
  __seed(7);
  Object.assign(state.stats, { score: 0, streak: 0, bestStreak: 0, totalQuestions: 0, firstTryCorrect: 0 });
  Progress.clear();
  F.answers = [];
  const topics = [...INTERVAL_TYPES.map(t => ['intervals', t.id, t.name]), ...CHORD_TYPES.map(t => ['chords', t.id, t.name]), ['notes', 4, 'Mi'], ['rhythm', 'son', 'Son Clave'], ['mine', 'leap-piano', 'Che salto è?']];
  const plans = [];
  const plan = () => { for (const who of [...Object.keys(PLAYERS), null]) for (const voice of [false, true]) for (const day of ['2026-01-01', '2026-03-14', '2026-12-31']) { Mine._state.player = who; plans.push([F.answers.length, who, voice, day, Daily.makePlan(day, voice)]); } };
  plan();
  for (let i = 0; i < 260; i++) {
    const t = topics[Math.floor(Math.random() * topics.length)], ok = Math.random() < 0.62, first = Math.random() < 0.8, pts = [10, 15, 20][i % 3];
    registerAnswer(ok, pts, first, t);
    F.answers.push({ t: t.map(String), ok, first, pts, stats: { ...state.stats } });
  }
  plan();
  F.plans = plans;
  F.weak = Progress.weak().map(t => [t.area, t.id, t.now]);
  Daily._state.on = true; Daily._state.paused = false;
  __seed(9);
  F.weighted = Array.from({ length: 200 }, () => Progress.pick(INTERVAL_TYPES, 'intervals', t => t.id).id);
  Daily._state.on = false;
  F.progress = JSON.parse(JSON.stringify(Progress.data()));
  const code = 'RITMO-7-8-1-223-d4-80-120-0-2-Perch%C3%A9%20no%2D7%20%F0%9F%A5%81';
  Rhythm.restore({ easy: ['four'], medium: [], hard: ['son', 5] }, [code, 'RITMO-rotto', 3]);
  F.save = Progress.exportCode();
  F.mine = Rhythm._state.mine;
  F.bad = ['RITMO-7-8-1-223-d4-80-120-0-2-a', 'RITMO-7-8-1-222-d4-80-120-0-2-a', 'RITMO-40-8-1-223-d4-80-120-0-2-a', 'xx RITMO-3-4-1-3-f-8-999-1-1-Ciao%3Cb%3E fine', 'RITMO-3-4-1-3-ff-8-90-1-1-x', 'RITMO-3-4-1-3-f-8-90-1-1-%E0%A4%A'].map(c => { Rhythm.restore({}, [c]); return [c, Rhythm._state.mine[0] || null]; });
  // corpus per le traduzioni: frasi vere, con i valori dentro
  const names = [RHYTHMS, SCALES, CADENCES, INTERVAL_TYPES, CHORD_TYPES, POLY_RATIOS, POLY_CHORDS, SCALE_PATTERNS, DAILY_BLOCKS].flat();
  names.forEach(x => ['name', 'info', 'interval', 'title', 'hint'].forEach(k => x[k] && keep(x[k])));
  F.corpus = [...say, ...LANG_KEYS.filter(k => !/\{/.test(k)), 'inesistente zuccone', '🎵 Note Singole →', '  Metronomo  ', 'Do♯4', '♩ = 90 BPM'];
  return F;
});
await browser.close();
out.tr = {};
for (const lang of ['en', 'fr', 'de', 'es', 'pt']) {
  const s = await openSite({ lang });
  out.tr[lang] = await s.page.evaluate(c => ({ t: c.map(x => Lang.t(x)), notes: NOTE_NAMES, letters: LETTERS }), out.corpus);
  await s.browser.close();
}
console.log(writeJson('test/fixtures/logic.json', out), `pitch ${out.pitch.length} gens ${out.gens.length} corpus ${out.corpus.length}`);
