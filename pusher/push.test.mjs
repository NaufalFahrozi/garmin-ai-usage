import test from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, existsSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { buildSnapshot, formatEvent, redact, updateStats, appendJsonl } from './push.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));

test('buildSnapshot summarizes Claude and Antigravity limits into a compact v1 payload', () => {
  const checkedClaude = '2026-12-15T10:00:00Z';
  const checkedAg = '2026-12-15T10:01:30Z';
  const snap = buildSnapshot({
    claudeAgent: {
      checkedAt: checkedClaude,
      windows: [
        { id: 'five_hour', usedPercent: 41.6, resetsAt: '2026-12-15T12:15:00Z' },
        { id: 'seven_day', usedPercent: 63.2, resetsAt: '2026-12-18T15:00:00Z' },
      ],
      resetCredits: { availableCount: 1, nextExpiresAt: '2026-12-20T00:00:00Z' },
    },
    antigravity: {
      checkedAt: checkedAg,
      windows: [
        { id: 'gemini-5h', usedPercent: 12.4, resetsAt: '2026-12-15T14:30:00Z' },
        { id: 'gemini-weekly', usedPercent: 5, resetsAt: '2026-12-21T10:00:00Z' },
        { id: '3p-5h', usedPercent: 40.4 },
        { id: '3p-weekly', usedPercent: 11.8 },
      ],
    },
  });

  assert.equal(snap.v, 1);
  assert.equal(snap.t, Math.floor(Date.parse(checkedAg) / 1000));
  assert.deepEqual(snap.c, {
    k: Math.floor(Date.parse(checkedClaude) / 1000),
    s: [42, Math.floor(Date.parse('2026-12-15T12:15:00Z') / 1000)],
    w: [63, Math.floor(Date.parse('2026-12-18T15:00:00Z') / 1000)],
    r: 1,
    x: Math.floor(Date.parse('2026-12-20T00:00:00Z') / 1000),
  });
  assert.deepEqual(snap.g, {
    k: Math.floor(Date.parse(checkedAg) / 1000),
    s: [12, Math.floor(Date.parse('2026-12-15T14:30:00Z') / 1000)],
    w: [5, Math.floor(Date.parse('2026-12-21T10:00:00Z') / 1000)],
    o: [40, 12],
  });
  assert.ok(Buffer.byteLength(JSON.stringify(snap)) < 300);
});

test('buildSnapshot omits credit expiry when credits are zero and normalizes missing fields', () => {
  const nowMs = Date.parse('2026-12-15T10:00:00Z');
  const snap = buildSnapshot({
    claudeAgent: {
      checkedAt: '2026-12-15T09:59:00Z',
      windows: [
        { id: 'five_hour', usedPercent: Number.NaN },
        { id: 'seven_day', usedPercent: 10 },
      ],
      resetCredits: { availableCount: 0, nextExpiresAt: '2026-12-20T00:00:00Z' },
    },
    antigravity: { unavailable: true, windows: [] },
  }, nowMs);

  assert.equal(snap.c.r, 0);
  assert.equal('x' in snap.c, false);
  assert.deepEqual(snap.c.s, [-1, 0]);
  assert.deepEqual(snap.c.w, [10, 0]);
  assert.equal(snap.g, null);
});

test('buildSnapshot returns null providers and falls back to now when caches are empty', () => {
  const nowMs = Date.parse('2026-12-15T10:00:00Z');
  const snap = buildSnapshot({}, nowMs);
  assert.deepEqual(snap, { v: 1, t: Math.floor(nowMs / 1000), c: null, g: null });
});

test('formatEvent produces exact structured schema, redacts secrets, and truncates err to 200 chars', () => {
  const secretVal = 'super_secret_token_value_12345';
  const longMsg = `failed Bearer abcDEF123_456 with token=xyz987 and ${secretVal}\n${'x'.repeat(260)}`;
  const ev = formatEvent(
    {
      ts: 1797325000.9,
      action: 'error',
      cacheAgeSec: 45.4,
      refreshed: true,
      refreshOk: false,
      refreshMs: 1234.6,
      putMs: 567.2,
      httpStatus: 500,
      bytes: 175,
      err: longMsg,
    },
    [secretVal],
  );

  assert.deepEqual(Object.keys(ev), [
    'ts',
    'action',
    'cacheAgeSec',
    'refreshed',
    'refreshOk',
    'refreshMs',
    'putMs',
    'httpStatus',
    'bytes',
    'err',
  ]);
  assert.equal(ev.ts, 1797325000);
  assert.equal(ev.action, 'error');
  assert.equal(ev.cacheAgeSec, 45);
  assert.equal(ev.refreshed, true);
  assert.equal(ev.refreshOk, false);
  assert.equal(ev.refreshMs, 1235);
  assert.equal(ev.putMs, 567);
  assert.equal(ev.httpStatus, 500);
  assert.equal(ev.bytes, 175);
  assert.ok(ev.err.length <= 200);
  assert.ok(!ev.err.includes(secretVal));
  assert.ok(!ev.err.includes('abcDEF123_456'));
  assert.ok(!ev.err.includes('xyz987'));
  assert.ok(!ev.err.includes('\n'));
  assert.ok(ev.err.includes('[REDACTED]'));
});

test('redact scrubs Bearer headers, key=value tokens, and explicit secret values', () => {
  const out = redact('Header Authorization: Bearer tok_12345 secret="mySec" raw=myLiteralSecret', ['myLiteralSecret']);
  assert.ok(!out.includes('tok_12345'));
  assert.ok(!out.includes('mySec'));
  assert.ok(!out.includes('myLiteralSecret'));
});

test('updateStats accumulates run, action, refresh, put error, and last error counters', () => {
  let stats = updateStats(undefined, { ts: 100, action: 'sent', refreshed: true, refreshOk: true, err: null });
  assert.deepEqual(stats, {
    runs: 1,
    sent: 1,
    heartbeat: 0,
    skipped: 0,
    refreshOk: 1,
    refreshErr: 0,
    putErr: 0,
    lastErr: null,
    lastErrAt: null,
  });

  stats = updateStats(stats, { ts: 160, action: 'skipped', refreshed: false, refreshOk: null, err: null });
  stats = updateStats(stats, { ts: 220, action: 'heartbeat', refreshed: true, refreshOk: false, err: 'refresh: timeout' });
  stats = updateStats(stats, { ts: 280, action: 'error', refreshed: false, refreshOk: null, err: 'endpoint balas HTTP 503' }, { putFailed: true });

  assert.deepEqual(stats, {
    runs: 4,
    sent: 1,
    heartbeat: 1,
    skipped: 1,
    refreshOk: 1,
    refreshErr: 1,
    putErr: 1,
    lastErr: 'endpoint balas HTTP 503',
    lastErrAt: 280,
  });
});

test('appendJsonl writes JSON lines and rotates to .1 when exceeding maxBytes', () => {
  const dir = mkdtempSync(join(tmpdir(), 't3-gauge-jsonl-'));
  const file = join(dir, 'events.jsonl');
  try {
    assert.equal(appendJsonl(file, { ts: 1, action: 'sent', pad: 'a'.repeat(80) }, 64), true);
    assert.equal(existsSync(`${file}.1`), false);
    assert.equal(appendJsonl(file, { ts: 2, action: 'skipped' }, 64), true);
    assert.equal(existsSync(`${file}.1`), true);
    const rotated = JSON.parse(readFileSync(`${file}.1`, 'utf8').trim());
    const current = JSON.parse(readFileSync(file, 'utf8').trim());
    assert.equal(rotated.ts, 1);
    assert.equal(current.ts, 2);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('push.mjs --help exits 0 without touching events or state files', () => {
  const dir = mkdtempSync(join(tmpdir(), 't3-gauge-push-help-'));
  const eventsFile = join(dir, 'events.jsonl');
  const stateFile = join(dir, 'state.json');
  try {
    const out = execFileSync(process.execPath, [join(HERE, 'push.mjs'), '--help'], {
      encoding: 'utf8',
      env: { ...process.env, EVENTS_FILE: eventsFile, STATE_FILE: stateFile },
    });
    assert.match(out, /--dry-run/);
    assert.equal(existsSync(eventsFile), false);
    assert.equal(existsSync(stateFile), false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
