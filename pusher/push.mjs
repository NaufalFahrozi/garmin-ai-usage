#!/usr/bin/env node
// Baca usage/limit AI dari T3 Code di laptop ini, ringkas jadi snapshot kecil,
// lalu tulis ke file (--dry-run) atau kirim ke endpoint (PUSH_URL + PUSH_SECRET).
// Nggak pakai dependency luar: cukup Node 22+ (WebSocket global).
//
// Pemakaian:
//   node push.mjs --dry-run            # tulis out/snapshot.json, nggak kirim apa-apa
//   node push.mjs                      # kirim ke PUSH_URL (butuh PUSH_SECRET)
//   node push.mjs --dry-run --no-refresh   # cuma baca cache, nggak minta T3 refresh
//   node push.mjs --force              # kirim walau isinya sama dengan kiriman terakhir
//   node push.mjs --log out/pusher.log # log ke file (dirotasi di 1 MB), dipakai Task Scheduler
//
// Dirancang dipanggil tiap 1 menit. Biar ringan:
// - T3 sendiri sudah memperbarui cache limit tiap 1-2 menit; pusher cuma minta refresh kalau cache
//   lebih tua dari MAX_CACHE_AGE_SEC (default 180) DAN refresh terakhir >= 180 dtk lalu.
// - Snapshot cuma dikirim kalau angkanya berubah, atau sebagai heartbeat tiap HEARTBEAT_SEC
//   (default 600) supaya umur data di jam tetap akurat. Hitungan kuota: docs/kuota-layanan.md.
//
// Token T3 (orchestration:read, TTL 5 menit) cuma hidup di memori proses ini,
// nggak pernah di-print atau ditulis ke disk, dan selalu di-revoke di akhir.

import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { readFileSync, writeFileSync, mkdirSync, existsSync, renameSync, appendFileSync, statSync, rmSync } from 'node:fs';
import { homedir } from 'node:os';
import { join, dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const execFileP = promisify(execFile);
const HERE = dirname(fileURLToPath(import.meta.url));

loadDotEnv(join(HERE, '.env'));

const argv = process.argv.slice(2);
const args = new Set(argv);
const DRY_RUN = args.has('--dry-run');
const NO_REFRESH = args.has('--no-refresh');
const VERBOSE = args.has('--verbose');
const FORCE = args.has('--force');
const LOG_ARG = argv.includes('--log') ? argv[argv.indexOf('--log') + 1] : undefined;
const LOG_FILE = argv.includes('--log')
  ? resolve(HERE, LOG_ARG && !LOG_ARG.startsWith('--') ? LOG_ARG : 'out/pusher.log')
  : '';
const LOG_MAX_BYTES = 1024 * 1024;

const T3_HOME = process.env.T3CODE_HOME || join(homedir(), '.t3');
const T3_CLI = process.env.T3_CLI || join(T3_HOME, 'bin', 't3.cmd');
const MAX_CACHE_AGE_MS = Number(process.env.MAX_CACHE_AGE_SEC || 180) * 1000;
// Jeda minimum antar refresh T3 (termasuk yang gagal), supaya provider nggak dipanggil tiap menit.
const REFRESH_COOLDOWN_MS = Number(process.env.REFRESH_COOLDOWN_SEC || 180) * 1000;
const HEARTBEAT_MS = Number(process.env.HEARTBEAT_SEC || 600) * 1000;
const OUT_FILE = process.env.SNAPSHOT_FILE || join(HERE, 'out', 'snapshot.json');
const EVENTS_FILE = process.env.EVENTS_FILE || join(HERE, 'out', 'events.jsonl');
const STATE_FILE = process.env.STATE_FILE || join(HERE, 'out', 'state.json');
const ERR_MAX_LEN = 200;
const PUSH_URL = process.env.PUSH_URL || '';
const PUSH_SECRET = process.env.PUSH_SECRET || '';

const PROVIDERS = [
  // key di snapshot, instanceId di T3, id window session, id window mingguan
  { key: 'c', instanceId: 'claudeAgent', session: 'five_hour', weekly: 'seven_day' },
  { key: 'g', instanceId: 'antigravity', session: 'gemini-5h', weekly: 'gemini-weekly',
    extra: { session: '3p-5h', weekly: '3p-weekly' } },
];

// Secret yang sedang aktif di proses ini; redact() menyamarkan nilai literalnya di semua log.
const SECRETS = new Set([PUSH_SECRET, process.env.READ_TOKEN].filter((s) => s && s.length >= 8));

// Cuma jalan kalau dieksekusi langsung (bukan di-import untuk tes), supaya import nggak memicu PUT.
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch((err) => {
    log(`gagal: ${redact(err?.message ?? String(err))}`);
    process.exitCode = 1;
  });
}

async function main() {
  if (args.has('--help') || args.has('-h')) {
    console.log('Pakai: node pusher/push.mjs [--dry-run] [--no-refresh] [--force] [--verbose] [--log [file]]');
    console.log('  --dry-run     Tulis snapshot ke pusher/out/snapshot.json tanpa PUT ke endpoint');
    console.log('  --no-refresh  Cuma baca cache ~/.t3/caches tanpa minta T3 refresh via WebSocket');
    console.log('  --force       Paksa PUT walau angka sama dengan kiriman terakhir');
    console.log('  --verbose     Tampilkan log detail termasuk ukuran & isi snapshot');
    console.log('  --log [file]  Tulis log ke file (default: pusher/out/pusher.log, rotasi 1 MB)');
    return;
  }

  const ev = {
    action: 'error',
    cacheAgeSec: null,
    refreshed: false,
    refreshOk: null,
    refreshMs: null,
    putMs: null,
    httpStatus: null,
    bytes: null,
    err: null,
  };
  let putFailed = false;
  let didRefresh = false;
  let didSend = false;
  const state = readState();

  try {
    let limits = readCaches();
    const checked = PROVIDERS.map((p) => checkedAtMs(limits[p.instanceId]));
    const incomplete = checked.some((ms) => ms === 0);
    const age = Date.now() - Math.min(...checked);
    ev.cacheAgeSec = !incomplete && Number.isFinite(age) ? Math.max(0, Math.round(age / 1000)) : null;

    const sinceRefresh = Date.now() - (state.refreshAt || 0);

    if (!NO_REFRESH && (incomplete || !(age <= MAX_CACHE_AGE_MS)) && sinceRefresh >= REFRESH_COOLDOWN_MS) {
      log(`${incomplete ? 'cache belum lengkap' : `cache umur ${fmtAge(age)}`}, minta T3 refresh limit...`);
      state.refreshAt = Date.now();
      didRefresh = true;
      if (!DRY_RUN) writeState({ ...readState(), refreshAt: state.refreshAt });
      ev.refreshed = true;
      const refreshStart = Date.now();
      try {
        const fresh = await refreshViaT3();
        ev.refreshMs = Math.max(0, Date.now() - refreshStart);
        ev.refreshOk = true;
        for (const p of PROVIDERS) {
          const f = fresh[p.instanceId];
          // Hasil refresh yang gagal (unavailable / tanpa window) jangan menimpa cache yang masih berisi angka.
          const usable = f && !f.unavailable && Array.isArray(f.windows) && f.windows.length > 0;
          if (usable && checkedAtMs(f) >= checkedAtMs(limits[p.instanceId])) {
            limits[p.instanceId] = fresh[p.instanceId];
          }
        }
      } catch (err) {
        // T3 mati atau token gagal: tetap kirim isi cache. `t` snapshot = waktu cek T3 terbaru,
        // jadi jam tetap bisa menilai datanya basi walau pusher terus mengirim.
        ev.refreshMs = Math.max(0, Date.now() - refreshStart);
        ev.refreshOk = false;
        const msg = redact(err?.message ?? String(err));
        ev.err = `refresh: ${msg}`;
        log(`refresh gagal, pakai cache: ${msg}`);
      }
    }

    const snap = buildSnapshot(limits);
    if (PROVIDERS.every((p) => snap[p.key] === null)) {
      // Jangan timpa snapshot bagus terakhir di endpoint dengan data kosong.
      throw new Error('nggak ada data limit sama sekali (cache T3 kosong/rusak), batal kirim');
    }
    const body = JSON.stringify(snap);
    const bytes = Buffer.byteLength(body);
    ev.bytes = bytes;
    (DRY_RUN ? log : debug)(`snapshot ${bytes} byte`);
    debug(body);

    if (DRY_RUN) {
      mkdirSync(dirname(OUT_FILE), { recursive: true });
      const tmp = `${OUT_FILE}.${process.pid}.tmp`;
      writeFileSync(tmp, body);
      renameSync(tmp, OUT_FILE);
      log(`dry-run: ditulis ke ${OUT_FILE}`);
      ev.action = 'dry-run';
      return;
    }

    if (!PUSH_URL || !PUSH_SECRET) {
      throw new Error('PUSH_URL dan PUSH_SECRET belum diisi (lihat .env.example). Pakai --dry-run dulu.');
    }
    // https wajib; http cuma boleh ke loopback untuk tes lokal endpoint (vercel dev).
    if (!/^https:\/\//i.test(PUSH_URL) && !/^http:\/\/(127\.0\.0\.1|localhost)(:\d+)?\//i.test(PUSH_URL)) {
      throw new Error('PUSH_URL harus https:// (http cuma untuk localhost)');
    }
    // Kirim cuma kalau angka berubah (abaikan waktu cek t/k), atau heartbeat sudah jatuh tempo.
    const key = contentKey(snap);
    const sinceSent = Date.now() - (state.sentAt || 0);
    if (!FORCE && key === state.sentKey && sinceSent < HEARTBEAT_MS) {
      debug(`angka sama, kiriman terakhir ${fmtAge(sinceSent)} lalu: lewati`);
      ev.action = 'skipped';
      return;
    }
    const putStart = Date.now();
    let res;
    try {
      res = await fetch(PUSH_URL, {
        method: 'PUT',
        headers: { 'content-type': 'application/json', authorization: `Bearer ${PUSH_SECRET}` },
        body,
        signal: AbortSignal.timeout(15000),
      });
      ev.putMs = Math.max(0, Date.now() - putStart);
      ev.httpStatus = res.status;
    } catch (err) {
      ev.putMs = Math.max(0, Date.now() - putStart);
      putFailed = true;
      throw err;
    }
    if (!res.ok) {
      putFailed = true;
      throw new Error(`endpoint balas HTTP ${res.status}`);
    }
    const isHeartbeat = key === state.sentKey;
    log(`terkirim (HTTP ${res.status})${isHeartbeat ? ', heartbeat' : ''}`);
    ev.action = isHeartbeat ? 'heartbeat' : 'sent';
    state.sentKey = key;
    state.sentAt = Date.now();
    didSend = true;
  } catch (err) {
    ev.action = 'error';
    const msg = redact(err?.message ?? String(err));
    ev.err = ev.err ? `${ev.err} | ${msg}` : msg;
    throw err;
  } finally {
    if (!DRY_RUN) {
      const record = formatEvent({ ts: sec(Date.now()), ...ev });
      appendJsonl(EVENTS_FILE, record);
      // Baca ulang state supaya run manual & Task Scheduler yang bersamaan nggak saling menimpa.
      const latest = readState();
      if (didRefresh) latest.refreshAt = state.refreshAt;
      if (didSend) {
        latest.sentKey = state.sentKey;
        latest.sentAt = state.sentAt;
      }
      latest.stats = updateStats(latest.stats, record, { putFailed });
      writeState(latest);
    }
  }
}

// ---------- state antar-run (out/state.json, gitignored; isinya cuma waktu + ringkasan angka) ----------

function readState() {
  try {
    const parsed = JSON.parse(readFileSync(STATE_FILE, 'utf8'));
    return parsed && typeof parsed === 'object' && !Array.isArray(parsed) ? parsed : {};
  } catch {
    return {};
  }
}

function writeState(state) {
  const tmp = `${STATE_FILE}.${process.pid}.tmp`;
  try {
    mkdirSync(dirname(STATE_FILE), { recursive: true });
    // Nama tmp per proses: run manual bisa bersamaan dengan run Task Scheduler.
    writeFileSync(tmp, JSON.stringify(state));
    renameSync(tmp, STATE_FILE);
  } catch (err) {
    try { rmSync(tmp, { force: true }); } catch {}
    log(`gagal tulis state: ${redact(err?.message ?? String(err))}`);
  }
}

//! Isi snapshot tanpa waktu cek (t, k): dipakai untuk mendeteksi angka yang berubah.
export function contentKey(snap) {
  return JSON.stringify(snap, (k, v) => (k === 't' || k === 'k' ? undefined : v));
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
      '--ttl', '5m', '--label', 't3-gauge-pusher', '--json']));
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
      // Total terburuk ~125 dtk (CLI 20+20, connect 10, refresh 45, config 30): di bawah batas task 3 menit.
      await rpc.call('server.refreshProviders', { limitsOnly: true }, 45000);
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
    windowsHide: true, timeout: 20000, maxBuffer: 1 << 20,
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
        if (msg._tag === 'Ping') {
          try { ws.send(JSON.stringify({ _tag: 'Pong' }) + '\n'); } catch { /* socket sedang menutup */ }
          continue;
        }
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
// { v:1, t:<waktu cek T3 terbaru di antara provider; = waktu buat kalau nggak ada>, c:{k:<dicek>, s:[pct,reset], w:[pct,reset], r:<reset credit>, x:<kedaluwarsa credit berikutnya>},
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
    const rx = Date.parse(ul.resetCredits?.nextExpiresAt ?? '');
    if (Number.isFinite(rc) && rc > 0 && Number.isFinite(rx)) entry.x = sec(rx);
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
function log(msg) {
  const line = `[${new Date().toISOString()}] ${msg}`;
  if (!LOG_FILE) {
    console.log(line);
    return;
  }
  try {
    mkdirSync(dirname(LOG_FILE), { recursive: true });
    try {
      if (existsSync(LOG_FILE) && statSync(LOG_FILE).size > LOG_MAX_BYTES) renameSync(LOG_FILE, `${LOG_FILE}.1`);
    } catch {
      // File log sedang dibuka program lain (Windows mengunci rename): rotasi dicoba lagi run berikutnya.
    }
    appendFileSync(LOG_FILE, line + '\n');
  } catch {
    console.log(line);
  }
}
function debug(msg) { if (VERBOSE) log(msg); }

export function redact(s, extraSecrets) {
  let out = String(s);
  for (const secret of SECRETS) out = out.split(secret).join('[REDACTED]');
  if (extraSecrets) {
    for (const secret of extraSecrets) {
      if (typeof secret === 'string' && secret.length >= 4) {
        out = out.split(secret).join('[REDACTED]');
      }
    }
  }
  return out
    .replace(/Bearer\s+[A-Za-z0-9._~+/=-]+/gi, 'Bearer [REDACTED]')
    .replace(/Basic\s+[A-Za-z0-9._~+/=-]+/gi, 'Basic [REDACTED]')
    .replace(/([?&](?:t|token|key)=)[^&\s#"]+/gi, '$1[REDACTED]')
    .replace(/("?(?:token|secret|authorization|api[_-]?key|password)"?\s*[:=]\s*"?)[^"\s,&}]+/gi, '$1[REDACTED]');
}

export function formatEvent(input, extraSecrets) {
  const rawErr = input?.err == null || input.err === '' ? null : String(input.err);
  const home = homedir();
  const cleanErr = rawErr === null
    ? null
    : redact(rawErr, extraSecrets)
      .split(home).join('~')
      .replace(/[\r\n]+/g, ' ').trim().slice(0, ERR_MAX_LEN);
  return {
    ts: Number.isFinite(input?.ts) ? Math.floor(input.ts) : sec(Date.now()),
    action: typeof input?.action === 'string' && input.action ? input.action : 'error',
    cacheAgeSec: Number.isFinite(input?.cacheAgeSec) ? Math.max(0, Math.round(input.cacheAgeSec)) : null,
    refreshed: Boolean(input?.refreshed),
    refreshOk: typeof input?.refreshOk === 'boolean' ? input.refreshOk : null,
    refreshMs: Number.isFinite(input?.refreshMs) ? Math.max(0, Math.round(input.refreshMs)) : null,
    putMs: Number.isFinite(input?.putMs) ? Math.max(0, Math.round(input.putMs)) : null,
    httpStatus: Number.isFinite(input?.httpStatus) ? Math.trunc(input.httpStatus) : null,
    bytes: Number.isFinite(input?.bytes) ? Math.max(0, Math.trunc(input.bytes)) : null,
    err: cleanErr,
  };
}

export function updateStats(prev, event, { putFailed = false } = {}) {
  const s = {
    runs: Number(prev?.runs) || 0,
    sent: Number(prev?.sent) || 0,
    heartbeat: Number(prev?.heartbeat) || 0,
    skipped: Number(prev?.skipped) || 0,
    refreshOk: Number(prev?.refreshOk) || 0,
    refreshErr: Number(prev?.refreshErr) || 0,
    putErr: Number(prev?.putErr) || 0,
    lastErr: typeof prev?.lastErr === 'string' ? prev.lastErr : null,
    lastErrAt: Number.isFinite(prev?.lastErrAt) ? prev.lastErrAt : null,
  };
  s.runs += 1;
  if (event?.action === 'sent') s.sent += 1;
  else if (event?.action === 'heartbeat') s.heartbeat += 1;
  else if (event?.action === 'skipped') s.skipped += 1;
  if (event?.refreshed) {
    if (event.refreshOk === true) s.refreshOk += 1;
    else if (event.refreshOk === false) s.refreshErr += 1;
  }
  if (putFailed) s.putErr += 1;
  if (event?.err) {
    s.lastErr = event.err;
    s.lastErrAt = Number.isFinite(event.ts) ? event.ts : sec(Date.now());
  }
  return s;
}

export function appendJsonl(file, obj, maxBytes = LOG_MAX_BYTES) {
  if (!file) return false;
  try {
    mkdirSync(dirname(file), { recursive: true });
    try {
      if (existsSync(file) && statSync(file).size > maxBytes) renameSync(file, `${file}.1`);
    } catch {
      // File sedang dibuka proses lain (Windows mengunci rename): rotasi dicoba lagi run berikutnya.
    }
    appendFileSync(file, JSON.stringify(obj) + '\n');
    return true;
  } catch {
    return false;
  }
}

function loadDotEnv(file) {
  if (!existsSync(file)) return;
  for (const line of readFileSync(file, 'utf8').split(/\r?\n/)) {
    const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*?)\s*$/);
    if (m && process.env[m[1]] === undefined) process.env[m[1]] = m[2].replace(/^(['"])(.*)\1$/, '$2');
  }
}
