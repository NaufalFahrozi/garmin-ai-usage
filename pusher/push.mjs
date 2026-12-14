#!/usr/bin/env node
// Baca usage/limit AI dari T3 Code di laptop ini, ringkas jadi snapshot kecil,
// lalu tulis ke file (--dry-run) atau kirim ke endpoint (PUSH_URL + PUSH_SECRET).
// Nggak pakai dependency luar: cukup Node 22+ (WebSocket global).
//
// Pemakaian:
//   node push.mjs --dry-run            # tulis out/snapshot.json, nggak kirim apa-apa
//   node push.mjs                      # kirim ke PUSH_URL (butuh PUSH_SECRET)
//   node push.mjs --dry-run --no-refresh   # cuma baca cache, nggak minta T3 refresh
//
// Token T3 (orchestration:read, TTL 5 menit) cuma hidup di memori proses ini,
// nggak pernah di-print atau ditulis ke disk, dan selalu di-revoke di akhir.

import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { readFileSync, writeFileSync, mkdirSync, existsSync, renameSync } from 'node:fs';
import { homedir } from 'node:os';
import { join, dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const execFileP = promisify(execFile);
const HERE = dirname(fileURLToPath(import.meta.url));

loadDotEnv(join(HERE, '.env'));

const args = new Set(process.argv.slice(2));
const DRY_RUN = args.has('--dry-run');
const NO_REFRESH = args.has('--no-refresh');
const VERBOSE = args.has('--verbose');

const T3_HOME = process.env.T3CODE_HOME || join(homedir(), '.t3');
const T3_CLI = process.env.T3_CLI || join(T3_HOME, 'bin', 't3.cmd');
const MAX_CACHE_AGE_MS = Number(process.env.MAX_CACHE_AGE_SEC || 300) * 1000;
const OUT_FILE = process.env.SNAPSHOT_FILE || join(HERE, 'out', 'snapshot.json');
const PUSH_URL = process.env.PUSH_URL || '';
const PUSH_SECRET = process.env.PUSH_SECRET || '';

const PROVIDERS = [
  // key di snapshot, instanceId di T3, id window session, id window mingguan
  { key: 'c', instanceId: 'claudeAgent', session: 'five_hour', weekly: 'seven_day' },
  { key: 'g', instanceId: 'antigravity', session: 'gemini-5h', weekly: 'gemini-weekly',
    extra: { session: '3p-5h', weekly: '3p-weekly' } },
];

// Secret yang sedang aktif di proses ini; redact() menyamarkan nilai literalnya di semua log.
const SECRETS = new Set([PUSH_SECRET].filter((s) => s && s.length >= 8));

// Cuma jalan kalau dieksekusi langsung (bukan di-import untuk tes), supaya import nggak memicu PUT.
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch((err) => {
    log(`gagal: ${redact(err?.message ?? String(err))}`);
    process.exitCode = 1;
  });
}

async function main() {
  let limits = readCaches();
  const checked = PROVIDERS.map((p) => checkedAtMs(limits[p.instanceId]));
  const incomplete = checked.some((ms) => ms === 0);
  const age = Date.now() - Math.min(...checked);

  if (!NO_REFRESH && (incomplete || !(age <= MAX_CACHE_AGE_MS))) {
    log(`${incomplete ? 'cache belum lengkap' : `cache umur ${fmtAge(age)}`}, minta T3 refresh limit...`);
    try {
      const fresh = await refreshViaT3();
      for (const p of PROVIDERS) {
        if (fresh[p.instanceId] && checkedAtMs(fresh[p.instanceId]) >= checkedAtMs(limits[p.instanceId])) {
          limits[p.instanceId] = fresh[p.instanceId];
        }
      }
    } catch (err) {
      // T3 mati atau token gagal: tetap kirim isi cache. `t` snapshot = waktu cek T3 terbaru,
      // jadi jam tetap bisa menilai datanya basi walau pusher terus mengirim.
      log(`refresh gagal, pakai cache: ${redact(err?.message ?? String(err))}`);
    }
  }

  const snap = buildSnapshot(limits);
  if (PROVIDERS.every((p) => snap[p.key] === null)) {
    // Jangan timpa snapshot bagus terakhir di endpoint dengan data kosong.
    throw new Error('nggak ada data limit sama sekali (cache T3 kosong/rusak), batal kirim');
  }
  const body = JSON.stringify(snap);
  log(`snapshot ${Buffer.byteLength(body)} byte`);
  if (VERBOSE) log(body);

  if (DRY_RUN) {
    mkdirSync(dirname(OUT_FILE), { recursive: true });
    const tmp = `${OUT_FILE}.tmp`;
    writeFileSync(tmp, body);
    renameSync(tmp, OUT_FILE);
    log(`dry-run: ditulis ke ${OUT_FILE}`);
    return;
  }

  if (!PUSH_URL || !PUSH_SECRET) {
    throw new Error('PUSH_URL dan PUSH_SECRET belum diisi (lihat .env.example). Pakai --dry-run dulu.');
  }
  // https wajib; http cuma boleh ke loopback untuk tes lokal endpoint (vercel dev).
  if (!/^https:\/\//i.test(PUSH_URL) && !/^http:\/\/(127\.0\.0\.1|localhost)(:\d+)?\//i.test(PUSH_URL)) {
    throw new Error('PUSH_URL harus https:// (http cuma untuk localhost)');
  }
  const res = await fetch(PUSH_URL, {
    method: 'PUT',
    headers: { 'content-type': 'application/json', authorization: `Bearer ${PUSH_SECRET}` },
    body,
    signal: AbortSignal.timeout(15000),
  });
  if (!res.ok) throw new Error(`endpoint balas HTTP ${res.status}`);
  log(`terkirim (HTTP ${res.status})`);
}

// ---------- baca data ----------

function readCaches() {
  const out = {};
  for (const p of PROVIDERS) {
    const file = join(T3_HOME, 'caches', `${p.instanceId}.json`);
    try {
      out[p.instanceId] = JSON.parse(readFileSync(file, 'utf8')).usageLimits ?? null;
    } catch {
      out[p.instanceId] = null;
    }
  }
  return out;
}

async function refreshViaT3() {
  if (!existsSync(T3_CLI)) throw new Error(`t3 CLI nggak ketemu di ${T3_CLI}`);
  const origin = JSON.parse(readFileSync(join(T3_HOME, 'userdata', 'server-runtime.json'), 'utf8')).origin;
  if (!/^http:\/\/(127\.0\.0\.1|localhost)(:\d+)?$/.test(origin)) {
    throw new Error('origin T3 bukan loopback, batal demi aman');
  }

  let issued;
  try {
    issued = JSON.parse(await t3(['auth', 'session', 'issue', '--scope', 'orchestration:read',
      '--ttl', '5m', '--label', 'garmin-ai-usage-pusher', '--json']));
  } catch {
    // Pesan asli bisa memuat potongan output CLI (berisi token), jadi diganti pesan generik.
    throw new Error('t3 auth session issue gagal atau outputnya bukan JSON');
  }
  const token = issued?.token;
  const sessionId = issued?.sessionId;
  if (typeof token !== 'string' || !token || typeof sessionId !== 'string' || !sessionId) {
    throw new Error('output t3 auth session issue nggak berisi token/sessionId');
  }
  SECRETS.add(token);
  try {
    const rpc = await openRpc(`${origin.replace(/^http/, 'ws')}/ws?orchestrationProtocol=2`, token);
    try {
      await rpc.call('server.refreshProviders', { limitsOnly: true }, 60000);
      const config = await rpc.call('server.getConfig', {}, 30000);
      const result = {};
      for (const prov of config.providers ?? []) result[prov.instanceId] = prov.usageLimits ?? null;
      return result;
    } finally {
      rpc.close();
    }
  } finally {
    try {
      await t3(['auth', 'session', 'revoke', sessionId]);
    } catch (err) {
      log(`peringatan: revoke sesi gagal (sesi tetap kedaluwarsa sendiri dalam 5 menit)`);
    }
  }
}

async function t3(cliArgs) {
  // Output CLI bisa berisi token, jadi jangan pernah di-log.
  const { stdout } = await execFileP('cmd.exe', ['/d', '/s', '/c', T3_CLI, ...cliArgs], {
    windowsHide: true, timeout: 60000, maxBuffer: 1 << 20,
  });
  return stdout;
}

function openRpc(url, token, connectTimeoutMs = 10000) {
  return new Promise((resolveOpen, rejectOpen) => {
    const ws = new WebSocket(url, { headers: { Authorization: `Bearer ${token}` } });
    ws.binaryType = 'arraybuffer';
    const pending = new Map();
    let nextId = 0;
    let opened = false;
    const connectTimer = setTimeout(() => {
      try { ws.close(); } catch {}
      rejectOpen(new Error('timeout konek WebSocket T3'));
    }, connectTimeoutMs);
    ws.onmessage = (ev) => {
      const text = typeof ev.data === 'string' ? ev.data : Buffer.from(ev.data).toString('utf8');
      for (const line of text.split('\n')) {
        if (!line) continue;
        let msg;
        try { msg = JSON.parse(line); } catch { continue; }
        if (msg._tag === 'Ping') { ws.send(JSON.stringify({ _tag: 'Pong' }) + '\n'); continue; }
        if (msg._tag !== 'Exit' || !pending.has(msg.requestId)) continue;
        const { res, rej, timer } = pending.get(msg.requestId);
        pending.delete(msg.requestId);
        clearTimeout(timer);
        if (msg.exit?._tag === 'Success') res(msg.exit.value);
        else rej(new Error(`RPC gagal: ${JSON.stringify(msg.exit?.cause ?? msg.exit).slice(0, 300)}`));
      }
    };
    ws.onerror = () => {
      if (!opened) { clearTimeout(connectTimer); rejectOpen(new Error('koneksi WebSocket ke T3 gagal')); }
    };
    ws.onclose = () => {
      if (!opened) { clearTimeout(connectTimer); rejectOpen(new Error('socket T3 tertutup sebelum terbuka')); }
      for (const { rej, timer } of pending.values()) { clearTimeout(timer); rej(new Error('socket T3 tertutup')); }
      pending.clear();
    };
    ws.onopen = () => {
      opened = true;
      clearTimeout(connectTimer);
      resolveOpen({
        call(tag, payload, timeoutMs) {
          return new Promise((res, rej) => {
            const id = String(nextId++);
            const timer = setTimeout(() => { pending.delete(id); rej(new Error(`timeout ${tag}`)); }, timeoutMs);
            pending.set(id, { res, rej, timer });
            try {
              ws.send(JSON.stringify({ _tag: 'Request', id, tag, payload, headers: [] }) + '\n');
            } catch {
              clearTimeout(timer);
              pending.delete(id);
              rej(new Error(`gagal kirim ${tag}`));
            }
          });
        },
        close() { try { ws.close(); } catch {} },
      });
    };
  });
}

// ---------- ringkas ----------

// Format snapshot (semua waktu = detik Unix UTC):
// { v:1, t:<waktu cek T3 terbaru di antara provider; = waktu buat kalau nggak ada>, c:{k:<dicek>, s:[pct,reset], w:[pct,reset], r:<reset credit>},
//   g:{k, s:[pct,reset], w:[pct,reset], o:[pct 3p sesi, pct 3p mingguan]} }
// reset = 0 kalau T3 nggak kasih waktunya; provider = null kalau datanya nggak ada.
export function buildSnapshot(limits, now = Date.now()) {
  const newest = Math.max(0, ...PROVIDERS.map((p) => checkedAtMs(limits[p.instanceId])));
  const snap = { v: 1, t: sec(newest || now) };
  for (const p of PROVIDERS) {
    const ul = limits[p.instanceId];
    if (!ul || ul.unavailable || !Array.isArray(ul.windows) || ul.windows.length === 0) {
      snap[p.key] = null;
      continue;
    }
    const entry = { k: sec(Date.parse(ul.checkedAt) || 0), s: win(ul, p.session), w: win(ul, p.weekly) };
    if (p.extra) {
      const es = findWin(ul, p.extra.session);
      const ew = findWin(ul, p.extra.weekly);
      if (es || ew) entry.o = [pct(es), pct(ew)];
    }
    const rc = ul.resetCredits?.availableCount;
    if (Number.isFinite(rc)) entry.r = rc;
    snap[p.key] = entry;
  }
  return snap;
}

function findWin(ul, id) { return ul.windows.find((w) => w.id === id) ?? null; }
function pct(w) { return w && Number.isFinite(w.usedPercent) ? Math.round(w.usedPercent) : -1; }
function win(ul, id) {
  const w = findWin(ul, id);
  if (!w) return null;
  return [pct(w), w.resetsAt ? sec(Date.parse(w.resetsAt) || 0) : 0];
}

// ---------- util ----------

function checkedAtMs(ul) { return ul?.checkedAt ? Date.parse(ul.checkedAt) || 0 : 0; }
function sec(ms) { return Math.floor(ms / 1000); }
function fmtAge(ms) { return Number.isFinite(ms) ? `${Math.round(ms / 1000)} dtk` : 'tak diketahui'; }
function log(msg) { console.log(`[${new Date().toISOString()}] ${msg}`); }
function redact(s) {
  let out = String(s);
  for (const secret of SECRETS) out = out.split(secret).join('[REDACTED]');
  return out
    .replace(/Bearer\s+[A-Za-z0-9._~+/=-]+/g, 'Bearer [REDACTED]')
    .replace(/("?(?:token|secret|authorization)"?\s*[:=]\s*"?)[^"\s,}]+/gi, '$1[REDACTED]');
}

function loadDotEnv(file) {
  if (!existsSync(file)) return;
  for (const line of readFileSync(file, 'utf8').split(/\r?\n/)) {
    const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*?)\s*$/);
    if (m && process.env[m[1]] === undefined) process.env[m[1]] = m[2].replace(/^(['"])(.*)\1$/, '$2');
  }
}
