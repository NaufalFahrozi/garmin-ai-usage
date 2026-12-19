// Unit test opsi build watch face (node --test watch/build.test.mjs).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { faceOptions, samplePayload, SAMPLES, FACES } from './build.mjs';

test('build rilis Caliber ke T3GaugeCaliber.prg (dan alias --face)', () => {
  assert.deepEqual(faceOptions(['--caliber']), { target: 'caliber', state: null, clock: -1, out: 'T3GaugeCaliber.prg', unit: false });
  assert.deepEqual(faceOptions(['--face', '--run']), { target: 'caliber', state: null, clock: -1, out: 'T3GaugeCaliber.prg', unit: false });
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
  for (const argv of [['--caliber', '--sample'], ['--caliber', '--sample', '--run'], ['--caliber', '--sample', 'bogus'], ['--caliber', '--sample', 'toString']]) {
    assert.ok(faceOptions(argv).error, argv.join(' '));
  }
});

test('--sample nggak bisa digabung dengan --test', () => {
  assert.ok(faceOptions(['--caliber', '--test', '--sample', 'normal']).error);
  assert.deepEqual(faceOptions(['--caliber', '--test']), { target: 'caliber', state: null, clock: -1, out: 'T3GaugeCaliber-test.prg', unit: true });
  assert.ok(faceOptions(['--halo', '--test', '--sample', 'est']).error);
});

test('Halo: build rilis, test, dan sample ke PRG sendiri (dan alias --hairline)', () => {
  assert.deepEqual(faceOptions(['--halo']), { target: 'halo', state: null, clock: -1, out: 'T3GaugeHalo.prg', unit: false });
  assert.deepEqual(faceOptions(['--hairline', '--test']), { target: 'halo', state: null, clock: -1, out: 'T3GaugeHalo-test.prg', unit: true });
  assert.equal(faceOptions(['--halo', '--sample', 'stale']).out, 'T3GaugeHalo-sample.prg');
  assert.ok(faceOptions(['--caliber', '--halo']).error);
  assert.ok(faceOptions(['--face', '--hairline']).error);
});

test('--clock mematok jam contoh, cuma dengan --sample dan format HHMM 24 jam', () => {
  assert.equal(faceOptions(['--halo', '--sample', 'normal', '--clock', '1111']).clock, 1111);
  assert.equal(faceOptions(['--halo', '--sample', 'normal', '--clock', '0000']).clock, 0);
  assert.equal(faceOptions(['--caliber', '--sample', 'normal', '--clock', '2359']).clock, 2359);
  for (const v of ['2400', '1260', '111', 'abcd', undefined]) {
    assert.ok(faceOptions(['--halo', '--sample', 'normal', '--clock', ...(v ? [v] : [])]).error, String(v));
  }
  assert.ok(faceOptions(['--halo', '--clock', '1111']).error);
});

test('payload contoh v2 membawa waktu cek per provider, v3 menyertakan family + tag', () => {
  assert.equal(samplePayload(10000, 0, [42, 1, 63, 2], [12, 3, 5, 4]), '2|10000|10000|42|1|63|2|10000|12|3|5|4');
  assert.equal(samplePayload(10000, [0, 45], [42, 1, 63, 2], [12, 3, 5, 4]), '2|10000|10000|42|1|63|2|7300|12|3|5|4');
  assert.equal(samplePayload(10000, 45, [-1, 0, -1, 0], [-1, 0, -1, 0]), '2|7300|7300|-1|0|-1|0|7300|-1|0|-1|0');
  assert.equal(samplePayload(10000, 0, [42, 1, 63, 2], [12, 3, 5, 4], [1, 'MAIN', 1, 'ULTR']), '3|10000|1|MAIN|10000|42|1|63|2|1|ULTR|10000|12|3|5|4');
});
