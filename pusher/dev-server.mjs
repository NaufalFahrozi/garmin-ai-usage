#!/usr/bin/env node
// Server lokal kecil untuk simulator Connect IQ: menyajikan out/snapshot.json hasil --dry-run.
//   node dev-server.mjs            -> http://127.0.0.1:8787/api/usage
// Cuma bind ke loopback. Query token (kalau ada) diabaikan; ini bukan endpoint produksi.
import { createServer } from 'node:http';
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const FILE = process.env.SNAPSHOT_FILE || join(HERE, 'out', 'snapshot.json');
const PORT = Number(process.env.PORT || 8787);

createServer((req, res) => {
  const path = (req.url || '').split('?')[0];
  if (req.method !== 'GET' || !['/api/usage', '/snapshot.json'].includes(path)) {
    res.writeHead(404).end();
    return;
  }
  try {
    const body = readFileSync(FILE);
    res.writeHead(200, { 'content-type': 'application/json', 'cache-control': 'no-store' }).end(body);
    console.log(`[${new Date().toISOString()}] GET ${path} -> ${body.length} byte (auth header: ${req.headers.authorization ? 'ada' : 'tidak'})`);
  } catch {
    res.writeHead(503, { 'content-type': 'application/json' }).end('{"error":"snapshot belum ada"}');
  }
}).listen(PORT, '127.0.0.1', () => console.log(`dev-server: http://127.0.0.1:${PORT}/api/usage`));
