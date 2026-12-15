import test from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, mkdirSync, writeFileSync, rmSync, utimesSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  deriveDiagUrl,
  summarizeEvents,
  parseCiqLogYaml,
  readWatchUsbLogs,
  parseCliArgs,
  formatHealthReport,
  redact,
  describeError,
} from './health.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));

test('deriveDiagUrl replaces trailing /api/usage with /api/diag and rejects unrelated paths', () => {
  assert.equal(deriveDiagUrl('https://t3-gauge.vercel.app/api/usage'), 'https://t3-gauge.vercel.app/api/diag');
  assert.equal(deriveDiagUrl('https://t3-gauge.vercel.app/api/usage/'), 'https://t3-gauge.vercel.app/api/diag');
  assert.equal(deriveDiagUrl('https://t3-gauge.vercel.app/api/usage?foo=1#x'), 'https://t3-gauge.vercel.app/api/diag');
  assert.equal(deriveDiagUrl('http://127.0.0.1:8787/api/usage'), 'http://127.0.0.1:8787/api/diag');
  assert.equal(deriveDiagUrl('https://example.com/v1/api/usage'), 'https://example.com/v1/api/diag');
  assert.equal(deriveDiagUrl('https://example.com/other'), '');
  assert.equal(deriveDiagUrl('not-a-url'), '');
  assert.equal(deriveDiagUrl(''), '');
});

test('summarizeEvents aggregates window metrics, refresh success ratio, latencies, and last error', () => {
  const nowSec = 1_800_000_000;
  const sinceSec = nowSec - 24 * 3600;
  const lines = [
    // Outside window: should not be counted in window totals
    JSON.stringify({
      ts: sinceSec - 600,
      action: 'sent',
      refreshed: true,
      refreshOk: true,
      refreshMs: 9999,
      putMs: 9999,
      err: 'old error',
    }),
    'not-valid-json',
    '',
    JSON.stringify({
      ts: nowSec - 300,
      action: 'sent',
      refreshed: true,
      refreshOk: true,
      refreshMs: 1200,
      putMs: 250,
      httpStatus: 200,
      bytes: 170,
      err: null,
    }),
    JSON.stringify({
      ts: nowSec - 240,
      action: 'skipped',
      refreshed: false,
      refreshOk: null,
      refreshMs: null,
      putMs: null,
      httpStatus: null,
      bytes: 170,
      err: null,
    }),
    JSON.stringify({
      ts: nowSec - 180,
      action: 'heartbeat',
      refreshed: true,
      refreshOk: false,
      refreshMs: 3000,
      putMs: 450,
      httpStatus: 200,
      bytes: 170,
      err: 'refresh: timeout',
    }),
    JSON.stringify({
      ts: nowSec - 60,
      action: 'error',
      refreshed: false,
      refreshOk: null,
      refreshMs: null,
      putMs: 800,
      httpStatus: 502,
      bytes: 170,
      err: 'endpoint balas HTTP 502 with Bearer superSecret999',
    }),
  ];

  const sum = summarizeEvents(lines, sinceSec, nowSec);
  assert.equal(sum.total, 4);
  assert.deepEqual(sum.counts, { sent: 1, heartbeat: 1, skipped: 1, 'dry-run': 0, error: 1 });
  assert.equal(sum.refresh.attempts, 2);
  assert.equal(sum.refresh.ok, 1);
  assert.equal(sum.refresh.err, 1);
  assert.equal(sum.refresh.successRate, 0.5);
  assert.equal(sum.refresh.avgMs, 2100);
  assert.equal(sum.refresh.maxMs, 3000);
  assert.equal(sum.put.attempts, 3);
  assert.equal(sum.put.avgMs, 500);
  assert.equal(sum.put.maxMs, 800);
  assert.equal(sum.lastRunAt, nowSec - 60);
  assert.equal(sum.lastRunAgeSec, 60);
  assert.equal(sum.lastAction, 'error');
  assert.equal(sum.malformedLines, 1);
  assert.equal(sum.lastError.at, nowSec - 60);
  assert.ok(!sum.lastError.err.includes('superSecret999'));
  assert.ok(sum.lastError.err.includes('[REDACTED]'));
});

test('summarizeEvents handles empty input and old-only events cleanly', () => {
  const empty = summarizeEvents([], 1000, 2000);
  assert.equal(empty.total, 0);
  assert.equal(empty.refresh.successRate, null);
  assert.equal(empty.put.avgMs, null);
  assert.equal(empty.lastRunAt, null);
  assert.equal(empty.lastRunAgeSec, null);

  const oldOnly = summarizeEvents([{ ts: 500, action: 'skipped' }], 1000, 2000);
  assert.equal(oldOnly.total, 0);
  assert.equal(oldOnly.lastRunAt, 500);
  assert.equal(oldOnly.lastRunAgeSec, 1500);
});

test('parseCiqLogYaml handles SDK format without ---, prefers Appname, and filters T3 Gauge crashes', () => {
  const yaml = [
    'Error: Out Of Memory Error',
    'Details: Out of memory',
    'Time: 2026-12-14T10:00:00Z',
    'Filename: T3GAUGE',
    'Appname: T3 Gauge',
    'Stack:',
    '  - pc: 0x100000ef',
    "    File: 'C:\\src\\Diag.mc'",
    '    Line: 53',
    '    Function: recordFetch',
    'Error: Unhandled Exception',
    "Time: '2026-12-15T08:30:00Z'",
    'Filename: OTHERAPP',
    'Appname: Other Watch Face',
  ].join('\n');

  const parsed = parseCiqLogYaml(yaml);
  assert.equal(parsed.count, 2);
  assert.equal(parsed.countOurs, 1);
  assert.deepEqual(parsed.latest, {
    error: 'Unhandled Exception',
    time: '2026-12-15T08:30:00Z',
    app: 'Other Watch Face',
    ours: false,
  });
  assert.deepEqual(parsed.latestOurs, {
    error: 'Out Of Memory Error',
    time: '2026-12-14T10:00:00Z',
    app: 'T3 Gauge',
    ours: true,
  });
});

test('readWatchUsbLogs inspects flat YYYYMMDD-HHMMSS snapshot including .BAK and ERR_LOG.txt', () => {
  const dir = mkdtempSync(join(tmpdir(), 't3-gauge-usb-'));
  try {
    const oldSnap = join(dir, '20261214-100000');
    const newSnap = join(dir, '20261215-160000');
    mkdirSync(oldSnap, { recursive: true });
    mkdirSync(newSnap, { recursive: true });
    writeFileSync(join(oldSnap, 'T3Gauge.TXT'), 'old line\n');
    writeFileSync(join(newSnap, 'CIQ_LOG.YAML'), 'Error: Other Crash\nTime: 2026-12-15T15:59:00Z\nFilename: OTHERAPP\nAppname: Other\n');
    writeFileSync(join(newSnap, 'CIQ_LOG.BAK'), 'Error: Symbol Not Found\nTime: 2026-12-15T15:55:00Z\nFilename: T3GAUGE\nAppname: T3 Gauge\n');
    writeFileSync(join(newSnap, 'T3Gauge.TXT'), 'line1\nline2\nline3\n');
    writeFileSync(join(newSnap, 'T3Gauge.BAK'), 'archived1\n');
    writeFileSync(join(newSnap, 'ERR_LOG.txt'), 'device crash dump');

    const oldDate = new Date('2026-12-14T10:00:00Z');
    const newDate = new Date('2026-12-15T16:00:00Z');
    utimesSync(oldSnap, oldDate, oldDate);
    utimesSync(newSnap, newDate, newDate);

    const res = readWatchUsbLogs(dir);
    assert.equal(res.present, true);
    assert.equal(res.snapshotName, '20261215-160000');
    assert.equal(res.ciqLog.found, true);
    assert.equal(res.ciqLog.crashCount, 1);
    assert.equal(res.ciqLog.crashCountAll, 2);
    assert.equal(res.ciqLog.latestCrash.error, 'Symbol Not Found');
    assert.equal(res.appLog.found, true);
    assert.equal(res.appLog.lines, 4);
    assert.equal(res.errLog.found, true);

    const missing = readWatchUsbLogs(join(dir, 'does-not-exist'));
    assert.equal(missing.present, false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('readWatchUsbLogs reads AiUsage.TXT/.BAK (app storage keeps its first PRG name after the rename)', () => {
  const dir = mkdtempSync(join(tmpdir(), 't3-gauge-usb-'));
  try {
    const snap = join(dir, '20261216-010000');
    mkdirSync(snap, { recursive: true });
    writeFileSync(join(snap, 'AiUsage.BAK'), 'a1\na2\n');
    writeFileSync(join(snap, 'AiUsage.TXT'), 'a3\n');
    writeFileSync(join(snap, 'T3Gauge.TXT'), '\r\n');

    const res = readWatchUsbLogs(dir);
    assert.equal(res.appLog.found, true);
    assert.equal(res.appLog.lines, 3);
    assert.deepEqual(res.appLog.files, ['AiUsage.BAK', 'AiUsage.TXT', 'T3Gauge.TXT']);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('parseCliArgs parses valid flags and rejects bad numeric args', () => {
  assert.deepEqual(parseCliArgs([]), { help: false, json: false, localOnly: false, hours: 24, limit: 50 });
  assert.deepEqual(parseCliArgs(['--json', '--local-only', '--hours', '6', '--limit', '10']), {
    help: false,
    json: true,
    localOnly: true,
    hours: 6,
    limit: 10,
  });
  assert.equal(parseCliArgs(['-h']).help, true);
  assert.throws(() => parseCliArgs(['--hours', '0']));
  assert.throws(() => parseCliArgs(['--limit', 'abc']));
});

test('formatHealthReport renders remote /api/diag data and graceful 404 state', () => {
  const full = formatHealthReport({
    generatedAt: 1797325000,
    windowHours: 24,
    pusher: {
      eventsFileExists: true,
      window: summarizeEvents(
        [{ ts: 1797324970, action: 'sent', refreshed: true, refreshOk: true, refreshMs: 900, putMs: 210 }],
        1797325000 - 86400,
        1797325000,
      ),
      state: { sentAt: 1797324970, refreshAt: 1797324970, stats: null },
    },
    remote: {
      ok: true,
      status: 200,
      url: 'https://t3-gauge.vercel.app/api/diag',
      data: {
        v: 1,
        now: 1797325000,
        snapshot: { rx: 1797324950, age: 50, t: 1797324900 },
        watch: {
          latest: { rx: 1797324980, src: 'b', ok: 12, er: 2, ms: 612, mx: 1840, mem: 14208, bat: 98, ver: '0.3.0' },
          lastSeenAgeSec: 20,
          count: 42,
          summary: {
            bySrc: { b: 30, g: 8, a: 4 },
            latencyMs: { avg: 710, p95: 1520, max: 1840 },
            peakMemBytes: { b: 14208, g: 11200, a: 18400 },
            battery: { latest: 98, min: 82, max: 100 },
            lastError: { code: -104, at: 1797324000 },
          },
          events: [],
        },
      },
    },
    usbLogs: { present: false, path: 'watch/out/logs' },
  });

  assert.match(full, /T3 Gauge Health/);
  assert.match(full, /v0\.3\.0/);
  assert.match(full, /bg 30, glance 8, app 4/);
  assert.match(full, /p95 1520ms/);
  assert.match(full, /code -104/);

  const notDeployed = formatHealthReport({
    generatedAt: 1797325000,
    windowHours: 24,
    pusher: { eventsFileExists: false, window: summarizeEvents([], 0, 1797325000), state: null },
    remote: { ok: false, status: 404, notDeployed: true, url: 'https://t3-gauge.vercel.app/api/diag', error: 'Endpoint /api/diag not deployed yet (HTTP 404)' },
    usbLogs: { present: false, path: 'watch/out/logs' },
  });
  assert.match(notDeployed, /unavailable — Endpoint \/api\/diag not deployed yet \(HTTP 404\)/);
});

test('health.mjs --help and --local-only --json smoke checks exit 0', () => {
  const helpOut = execFileSync(process.execPath, [join(HERE, 'health.mjs'), '--help'], { encoding: 'utf8' });
  assert.match(helpOut, /--local-only/);
  assert.match(helpOut, /--hours/);
  assert.match(helpOut, /--limit/);

  const dir = mkdtempSync(join(tmpdir(), 't3-gauge-health-cli-'));
  try {
    const jsonOut = execFileSync(process.execPath, [join(HERE, 'health.mjs'), '--local-only', '--json'], {
      encoding: 'utf8',
      env: {
        ...process.env,
        EVENTS_FILE: join(dir, 'events.jsonl'),
        STATE_FILE: join(dir, 'state.json'),
        WATCH_LOGS_DIR: join(dir, 'logs'),
      },
    });
    const parsed = JSON.parse(jsonOut);
    assert.equal(parsed.remote.skipped, true);
    assert.equal(parsed.pusher.window.total, 0);
    assert.equal(parsed.usbLogs.present, false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('health redact scrubs ?t= / &t= tokens and X-Read-Token headers', () => {
  assert.ok(!redact('https://x/api/usage?t=abcSECRET123 failed').includes('abcSECRET123'));
  assert.ok(!redact('https://x/api/usage?v=1&t=zzTOKEN987').includes('zzTOKEN987'));
  assert.ok(!redact('X-Read-Token: hdrTOKEN555').includes('hdrTOKEN555'));
  assert.ok(!redact('{"x-read-token":"jsonTOKEN444"}').includes('jsonTOKEN444'));
});

test('health describeError keeps the cause of "fetch failed" and redacts it', () => {
  const err = new TypeError('fetch failed', { cause: Object.assign(new Error('x'), { code: 'ECONNRESET' }) });
  assert.equal(describeError(err), 'fetch failed (ECONNRESET)');
  assert.ok(!describeError(new Error('a', { cause: new Error('?t=SECRETVALUE99') })).includes('SECRETVALUE99'));
});

test('summarizeEvents counts T3-closed idle runs separately from refresh errors', () => {
  const sum = summarizeEvents([
    { ts: 1797324900, action: 'skipped', refreshed: false, refreshOk: null, refreshSkip: 't3-closed', err: null },
    { ts: 1797324960, action: 'skipped', refreshed: false, refreshOk: null, refreshSkip: 't3-closed', err: null },
    { ts: 1797325020, action: 'sent', refreshed: true, refreshOk: true, refreshMs: 1500, err: null },
  ], 0, 1797325030);
  assert.equal(sum.refresh.t3Closed, 2);
  assert.equal(sum.refresh.attempts, 1);
  assert.equal(sum.refresh.err, 0);
  assert.equal(sum.lastError, null);
  const text = formatHealthReport({
    generatedAt: 1797325030, windowHours: 24,
    pusher: { eventsFileExists: true, window: sum, state: { sentAt: 1797325020, refreshAt: null, stats: { runs: 3, sent: 1, heartbeat: 0, skipped: 2, refreshOk: 1, refreshErr: 0, t3Closed: 2, putErr: 0 } } },
    remote: { skipped: true, reason: '--local-only' }, usbLogs: { present: false, path: 'x' },
  });
  assert.match(text, /T3 closed\s+: 2 run/);
  assert.match(text, /2 t3-closed/);
});

test('health.mjs tolerates a state.json that is valid JSON but not an object', () => {
  const dir = mkdtempSync(join(tmpdir(), 't3-gauge-health-state-'));
  try {
    for (const raw of ['123', '[]', '"x"', 'null']) {
      writeFileSync(join(dir, 'state.json'), raw);
      const out = execFileSync(process.execPath, [join(HERE, 'health.mjs'), '--local-only', '--json'], {
        encoding: 'utf8',
        env: { ...process.env, EVENTS_FILE: join(dir, 'e.jsonl'), STATE_FILE: join(dir, 'state.json'), WATCH_LOGS_DIR: join(dir, 'logs') },
      });
      assert.equal(JSON.parse(out).pusher.state, null, raw);
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
