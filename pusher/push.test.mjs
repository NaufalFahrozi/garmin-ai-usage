import test from 'node:test';
import assert from 'node:assert/strict';
import { buildSnapshot } from './push.mjs';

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
