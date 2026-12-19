#!/usr/bin/env node
// Jalankan unit test Monkey C (Run No Evil) di simulator Connect IQ.
//
//   node watch/test.mjs           # build app dengan --unit-test lalu monkeydo ... /t
//
// Simulator dibuka otomatis kalau belum jalan (Windows). Exit 1 kalau ada test yang gagal
// atau output nggak berisi ringkasan hasil. Docs: SDK Core_Topics/Unit_Testing.
import { execFileSync, spawn, spawnSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
if (process.argv.includes('--help') || process.argv.includes('-h')) {
  console.log('Pakai: node watch/test.mjs [--caliber|--halo]');
  console.log('  Build watch/bin/T3Gauge-test.prg (--unit-test) lalu jalankan semua (:test) di simulator.');
  console.log('  --caliber   unit test watch face Caliber (caliber/) ke bin/T3GaugeCaliber-test.prg (alias: --face)');
  console.log('  --halo      unit test watch face Halo (halo/) ke bin/T3GaugeHalo-test.prg (alias: --hairline)');
  process.exit(0);
}

const sdk = process.env.CIQ_SDK || readCurrentSdk();
if (!sdk || !existsSync(sdk)) fail('SDK Connect IQ nggak ketemu; set CIQ_SDK.');
const device = process.env.CIQ_DEVICE || 'fr165';

const caliber = process.argv.includes('--caliber') || process.argv.includes('--face');
const halo = process.argv.includes('--halo') || process.argv.includes('--hairline');
if (caliber && halo) fail('Pilih salah satu: --caliber atau --halo.');
const flag = caliber ? ['--caliber'] : (halo ? ['--halo'] : []);
try {
  execFileSync(process.execPath, [join(HERE, 'build.mjs'), '--test', ...flag], { stdio: 'inherit' });
} catch {
  fail('Build unit test gagal.');
}

ensureSimulator();
const prg = join(HERE, 'bin', caliber ? 'T3GaugeCaliber-test.prg' : (halo ? 'T3GaugeHalo-test.prg' : 'T3Gauge-test.prg'));
const run = spawnSync('cmd.exe', ['/d', '/c', join(sdk, 'bin', 'monkeydo.bat'), prg, device, '/t'], { encoding: 'utf8', timeout: 180_000 });
const output = `${run.stdout || ''}${run.stderr || ''}`;
process.stdout.write(output);
const failed = /\bFAIL(ED)?\b|\bERROR\b/.test(output);
const passed = /\bPASSED\b/.test(output);
if (failed || !passed) fail(failed ? 'Ada unit test yang gagal.' : 'Hasil unit test nggak terbaca (simulator belum siap?). Coba lagi.');
console.log('Semua unit test lolos.');

function ensureSimulator() {
  if (process.platform !== 'win32') return;
  const list = spawnSync('tasklist', ['/FI', 'IMAGENAME eq simulator.exe'], { encoding: 'utf8' }).stdout || '';
  if (/simulator\.exe/i.test(list)) return;
  spawn(join(sdk, 'bin', 'simulator.exe'), [], { stdio: 'ignore', detached: true }).unref();
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 10_000); // tunggu simulator siap
}
function readCurrentSdk() {
  try {
    return readFileSync(join(process.env.APPDATA || '', 'Garmin', 'ConnectIQ', 'current-sdk.cfg'), 'utf8').trim().replace(/[\\/]$/, '');
  } catch {
    return '';
  }
}
function fail(msg) {
  console.error(msg);
  process.exit(1);
}
