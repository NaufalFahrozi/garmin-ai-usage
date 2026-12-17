// Unit test opsi build watch face (node --test watch/build.test.mjs).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { faceOptions, SAMPLES } from './build.mjs';

test('build rilis ke T3GaugeFace.prg', () => {
  assert.deepEqual(faceOptions(['--face']), { state: null, out: 'T3GaugeFace.prg', unit: false });
  assert.deepEqual(faceOptions(['--face', '--run']), { state: null, out: 'T3GaugeFace.prg', unit: false });
});

test('build sample nggak pernah menimpa prg rilis', () => {
  for (const state of Object.keys(SAMPLES)) {
    const o = faceOptions(['--face', '--sample', state, '--run']);
    assert.equal(o.state, state);
    assert.equal(o.out, 'T3GaugeFace-sample.prg');
  }
});

test('--sample tanpa nilai valid gagal, bukan jadi build rilis', () => {
  for (const argv of [['--face', '--sample'], ['--face', '--sample', '--run'], ['--face', '--sample', 'bogus'], ['--face', '--sample', 'toString']]) {
    assert.ok(faceOptions(argv).error, argv.join(' '));
  }
});

test('--sample nggak bisa digabung dengan --test', () => {
  assert.ok(faceOptions(['--face', '--test', '--sample', 'normal']).error);
  assert.deepEqual(faceOptions(['--face', '--test']), { state: null, out: 'T3GaugeFace-test.prg', unit: true });
});
