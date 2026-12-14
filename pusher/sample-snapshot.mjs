#!/usr/bin/env node
// Tulis snapshot CONTOH (angka karangan, bukan data asli) ke out/snapshot.json.
// Dipakai untuk simulator & screenshot dokumentasi supaya nggak ada data usage pribadi di repo.
//   node sample-snapshot.mjs            # snapshot segar
//   node sample-snapshot.mjs --stale    # umur 45 menit (uji tampilan "basi")
import { writeFileSync, mkdirSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const OUT = process.env.SNAPSHOT_FILE || join(HERE, 'out', 'snapshot.json');
const now = Math.floor(Date.now() / 1000);
const t = process.argv.includes('--stale') ? now - 45 * 60 : now;

const snap = {
  v: 1,
  t,
  c: { k: t - 20, s: [42, now + 2 * 3600 + 15 * 60], w: [63, now + 3 * 86400 + 5 * 3600], r: 1 },
  g: { k: t - 40, s: [12, now + 4 * 3600 + 30 * 60], w: [5, now + 6 * 86400], o: [0, 0] },
};
mkdirSync(dirname(OUT), { recursive: true });
writeFileSync(OUT, JSON.stringify(snap));
console.log(`snapshot contoh ditulis ke ${OUT}`);
