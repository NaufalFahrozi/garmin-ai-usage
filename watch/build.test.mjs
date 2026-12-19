// Unit test opsi build watch face (node --test watch/build.test.mjs).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { faceOptions, samplePayload, SAMPLES, FACES } from './build.mjs';

test('build rilis ke T3GaugeFace.prg', () => {
  assert.deepEqual(faceOptions(['--face']), { target: 'face', state: null, clock: -1, out: 'T3GaugeFace.prg', unit: false });
  assert.deepEqual(faceOptions(['--face', '--run']), { target: 'face', state: null, clock: -1, out: 'T3GaugeFace.prg', unit: false });
});

test('build sample nggak pernah menimpa prg rilis', () => {
  for (const [flag, { prg }] of Object.entries(FACES)) {
    for (const state of Object.keys(SAMPLES)) {
      const o = faceOptions([`--${flag}`, '--sample', state, '--run']);
      assert.equal(o.state, state);
      assert.equal(o.out, `${prg}-sample.prg`);
      assert.notEqual(o.out, `${prg}.prg`);
    }
  }
});

test('--sample tanpa nilai valid gagal, bukan jadi build rilis', () => {
  for (const argv of [['--face', '--sample'], ['--face', '--sample', '--run'], ['--face', '--sample', 'bogus'], ['--face', '--sample', 'toString']]) {
    assert.ok(faceOptions(argv).error, argv.join(' '));
  }
});

test('--sample nggak bisa digabung dengan --test', () => {
  assert.ok(faceOptions(['--face', '--test', '--sample', 'normal']).error);
  assert.deepEqual(faceOptions(['--face', '--test']), { target: 'face', state: null, clock: -1, out: 'T3GaugeFace-test.prg', unit: true });
  assert.ok(faceOptions(['--hairline', '--test', '--sample', 'est']).error);
});

test('Hairline: build rilis, test, dan sample ke PRG sendiri', () => {
  assert.deepEqual(faceOptions(['--hairline']), { target: 'hairline', state: null, clock: -1, out: 'T3GaugeHairline.prg', unit: false });
  assert.deepEqual(faceOptions(['--hairline', '--test']), { target: 'hairline', state: null, clock: -1, out: 'T3GaugeHairline-test.prg', unit: true });
  assert.equal(faceOptions(['--hairline', '--sample', 'stale']).out, 'T3GaugeHairline-sample.prg');
  assert.ok(faceOptions(['--face', '--hairline']).error);
});

test('--clock mematok jam contoh, cuma dengan --sample dan format HHMM 24 jam', () => {
  assert.equal(faceOptions(['--hairline', '--sample', 'normal', '--clock', '1111']).clock, 1111);
  assert.equal(faceOptions(['--hairline', '--sample', 'normal', '--clock', '0000']).clock, 0);
  assert.equal(faceOptions(['--face', '--sample', 'normal', '--clock', '2359']).clock, 2359);
  for (const v of ['2400', '1260', '111', 'abcd', undefined]) {
    assert.ok(faceOptions(['--hairline', '--sample', 'normal', '--clock', ...(v ? [v] : [])]).error, String(v));
  }
  assert.ok(faceOptions(['--hairline', '--clock', '1111']).error);
});

test('payload contoh v2 membawa waktu cek per provider, v3 menyertakan family + tag', () => {
  assert.equal(samplePayload(10000, 0, [42, 1, 63, 2], [12, 3, 5, 4]), '2|10000|10000|42|1|63|2|10000|12|3|5|4');
  assert.equal(samplePayload(10000, [0, 45], [42, 1, 63, 2], [12, 3, 5, 4]), '2|10000|10000|42|1|63|2|7300|12|3|5|4');
  assert.equal(samplePayload(10000, 45, [-1, 0, -1, 0], [-1, 0, -1, 0]), '2|7300|7300|-1|0|-1|0|7300|-1|0|-1|0');
  assert.equal(samplePayload(10000, 0, [42, 1, 63, 2], [12, 3, 5, 4], [1, 'MAIN', 1, 'ULTR']), '3|10000|1|MAIN|10000|42|1|63|2|1|ULTR|10000|12|3|5|4');
});
