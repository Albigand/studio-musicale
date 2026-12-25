// Suoni e altezze di riferimento calcolati da Chromium con il codice del sito.
// I file .f32 stanno in test/fixtures/audio (non versionati: si rigenerano con questo script).
import fs from 'node:fs';
import path from 'node:path';
import { openSite, writeJson, ROOT } from './site.mjs';
const { browser, page } = await openSite();
const dir = path.join(ROOT, 'test/fixtures/audio');
fs.mkdirSync(dir, { recursive: true });
const list = await page.evaluate(async () => {
  const SR = 44100, out = [];
  const render = async (seconds, fn) => {
    const ctx = new OfflineAudioContext(1, Math.ceil(seconds * SR), SR);
    const keep = { ctx: synth.ctx, m: synth.masterGain, n: synth.noiseBuffer, i: synth.init };
    synth.init = () => {}; synth.ctx = ctx; synth.masterGain = ctx.createGain(); synth.masterGain.gain.value = 0.6; synth.masterGain.connect(ctx.destination);
    __seed(7); synth.noiseBuffer = synth.createNoiseBuffer();
    const own = Math.random; Math.random = () => 0.3; // punto d'inizio del fruscio
    fn(); Math.random = own;
    const b = await ctx.startRendering();
    Object.assign(synth, { ctx: keep.ctx, masterGain: keep.m, noiseBuffer: keep.n, init: keep.i });
    const u = new Uint8Array(b.getChannelData(0).buffer); let s = '';
    for (let i = 0; i < u.length; i += 32768) s += String.fromCharCode(...u.subarray(i, i + 32768));
    return btoa(s);
  };
  for (const inst of Object.keys(INSTRUMENT_META)) {
    const base = 12 * (INSTRUMENT_META[inst].defaultOctave + 1);
    for (const midi of [base - 5, base + 4, base + 16]) for (const dur of [0.6, 1.6]) out.push({ file: `${inst}_${midi}_${dur}`, inst, midi, dur, b64: await render(dur * 1.4 + 0.1, () => synth.play(inst, midi, dur)) });
  }
  for (const d of ['kick', 'snare', 'hat', 'tap', 'accent', 'click', 'wood', 'woodhi', 'cow', 'clave']) out.push({ file: `drum_${d}`, drum: d, b64: await render(0.36, () => playDrum(d, 0, 1)) });
  out.push({ file: 'drum_beep', drum: 'beep', b64: await render(0.36, () => synth.click(0, false)) });
  out.push({ file: 'drum_beepHi', drum: 'beepHi', b64: await render(0.36, () => synth.click(0, true)) });
  return out;
});
for (const s of list) { fs.writeFileSync(path.join(dir, `${s.file}.f32`), Buffer.from(s.b64, 'base64')); delete s.b64; }
const pitch = await page.evaluate(() => {
  const SR = 44100, res = [];
  for (const [name, o] of [['voice', MIC_VOICE], ['tuner', MIC_TUNER]]) {
    const cases = [];
    for (let m = Math.ceil(69 + 12 * Math.log2(o.minHz * 0.9 / 440)); 440 * 2 ** ((m - 69) / 12) < o.maxHz * 1.1; m++) for (const c of [0, 0.37]) cases.push([440 * 2 ** ((m + c - 69) / 12), 0.2, 0]);
    cases.push([220, 0, 0], [220, 0.004, 0], [220, 0.001, 0], [0, 0, 0.3], [330, 0.1, 0.05], [330, 0.1, 0.3], [110, 0.05, 0.02]);
    cases.forEach(([hz, amp, noise], i) => {
      __seed(500 + i);
      const b = new Float32Array(o.size);
      for (let j = 0; j < o.size; j++) b[j] = amp * (Math.sin(2 * Math.PI * hz * j / SR) + 0.5 * Math.sin(4 * Math.PI * hz * j / SR + 1) + 0.25 * Math.sin(6 * Math.PI * hz * j / SR + 2)) + noise * (Math.random() * 2 - 1);
      vocalTracker.opts = o;
      res.push([name, hz, amp, noise, 500 + i, vocalTracker.detectPitch(b, SR)]);
    });
  }
  return res;
});
await browser.close();
console.log(writeJson('test/fixtures/audio.json', { sounds: list, pitch }), list.length, 'suoni', pitch.length, 'altezze');
