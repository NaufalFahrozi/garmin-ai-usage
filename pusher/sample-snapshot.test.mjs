// Tes skrip snapshot contoh (dipakai simulator & screenshot).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), 'sample-snapshot.mjs');

function sample(...flags) {
  const dir = mkdtempSync(join(tmpdir(), 't3g-sample-'));
  try {
    const file = join(dir, 'snapshot.json');
    execFileSync(process.execPath, [SCRIPT, ...flags], { env: { ...process.env, SNAPSHOT_FILE: file }, stdio: 'pipe' });
    return JSON.parse(readFileSync(file, 'utf8'));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test('--reset-passed puts the Claude session reset in the past, keeps the rest in the future', () => {
  const now = Math.floor(Date.now() / 1000);
  const s = sample('--reset-passed');
  assert.equal(s.v, 1);
  assert.ok(s.c.s[1] < now && s.c.s[1] > now - 3600, 'Claude 5h reset should be ~10 min ago');
  assert.ok(s.c.w[1] > now, 'Claude weekly reset stays in the future');
  assert.ok(s.g.s[1] > now, 'Gemini session reset stays in the future');
});

test('default sample has every reset in the future', () => {
  const now = Math.floor(Date.now() / 1000);
  const s = sample();
  for (const w of [s.c.s, s.c.w, s.g.s, s.g.w]) assert.ok(w[1] > now);
});
