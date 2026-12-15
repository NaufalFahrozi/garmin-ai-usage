#!/usr/bin/env node
// End-to-end health CLI for T3 Gauge: combines local pusher telemetry
// (events.jsonl + state.json), remote endpoint/watch diagnostics (/api/diag),
// and local Watch USB log snapshots (watch/out/logs/).
// Zero external dependencies (Node 22+).

import { readFileSync, existsSync, readdirSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { join, dirname, resolve, basename } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(HERE, '..');

loadDotEnv(join(HERE, '.env'));

const SECRETS = new Set(
  [process.env.PUSH_SECRET, process.env.READ_TOKEN].filter((s) => s && s.length >= 8),
);

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch((err) => {
    console.error(`health error: ${describeError(err)}`);
    process.exitCode = 1;
  });
}

async function main() {
  const opts = parseCliArgs(process.argv.slice(2));
  if (opts.help) {
    printHelp();
    return;
  }

  const nowSec = Math.floor(Date.now() / 1000);
  const sinceSec = nowSec - Math.round(opts.hours * 3600);

  const eventsFile = process.env.EVENTS_FILE || join(HERE, 'out', 'events.jsonl');
  const stateFile = process.env.STATE_FILE || join(HERE, 'out', 'state.json');
  const watchLogsDir = process.env.WATCH_LOGS_DIR || join(REPO_ROOT, 'watch', 'out', 'logs');

  const lines = readEventLines(eventsFile);
  const eventsSummary = summarizeEvents(lines, sinceSec, nowSec);
  const rawState = readJsonSafe(stateFile);
  // state.json bisa rusak/diedit (`123`, `[]`): cuma object biasa yang dianggap state.
  const state = rawState && typeof rawState === 'object' && !Array.isArray(rawState) ? rawState : null;

  let remote;
  if (opts.localOnly) {
    remote = { skipped: true, reason: '--local-only' };
  } else {
    const pushUrl = process.env.PUSH_URL || '';
    const diagUrl = (process.env.DIAG_URL || '').trim() || deriveDiagUrl(pushUrl);
    const pushSecret = process.env.PUSH_SECRET || '';
    remote = await fetchDiag(diagUrl, pushSecret, { limit: opts.limit });
  }

  const usbLogs = readWatchUsbLogs(watchLogsDir);

  const report = {
    generatedAt: nowSec,
    windowHours: opts.hours,
    pusher: {
      eventsFileExists: existsSync(eventsFile) || existsSync(`${eventsFile}.1`),
      window: eventsSummary,
      state: state
        ? {
            sentAt: Number.isFinite(state.sentAt) ? Math.floor(state.sentAt / 1000) : null,
            refreshAt: Number.isFinite(state.refreshAt) ? Math.floor(state.refreshAt / 1000) : null,
            stats: state.stats && typeof state.stats === 'object' && !Array.isArray(state.stats) ? state.stats : null,
          }
        : null,
    },
    remote,
    usbLogs,
  };

  if (opts.json) {
    console.log(JSON.stringify(report, null, 2));
  } else {
    console.log(formatHealthReport(report));
  }
}

function printHelp() {
  console.log('Usage: node pusher/health.mjs [options]');
  console.log('  -h, --help        Show this help message');
  console.log('  --json            Output structured JSON report');
  console.log('  --local-only      Skip HTTP request to remote /api/diag');
  console.log('  --hours <n>       Local pusher aggregation window in hours (default: 24)');
  console.log('  --limit <n>       Number of watch events to request from /api/diag (default: 50; shown in --json)');
}

export function parseCliArgs(argv = []) {
  const { values } = parseArgs({
    args: argv,
    options: {
      help: { type: 'boolean', short: 'h', default: false },
      json: { type: 'boolean', default: false },
      'local-only': { type: 'boolean', default: false },
      hours: { type: 'string', default: '24' },
      limit: { type: 'string', default: '50' },
    },
    strict: true,
    allowPositionals: false,
  });

  if (values.help) {
    return { help: true, json: false, localOnly: false, hours: 24, limit: 50 };
  }

  const hours = Number(values.hours);
  if (!Number.isFinite(hours) || hours <= 0) {
    throw new Error(`Invalid --hours value "${values.hours}" (must be a positive number)`);
  }
  const limit = Number(values.limit);
  if (!Number.isInteger(limit) || limit <= 0) {
    throw new Error(`Invalid --limit value "${values.limit}" (must be a positive integer)`);
  }

  return {
    help: false,
    json: values.json,
    localOnly: values['local-only'],
    hours,
    limit,
  };
}

// Derive /api/diag URL from PUSH_URL by replacing trailing /api/usage with /api/diag.
// Returns '' if pushUrl is missing, invalid, or does not end in /api/usage.
export function deriveDiagUrl(pushUrl) {
  if (typeof pushUrl !== 'string' || !pushUrl.trim()) return '';
  let url;
  try {
    url = new URL(pushUrl.trim());
  } catch {
    return '';
  }
  if (!/\/api\/usage\/?$/i.test(url.pathname)) return '';
  url.pathname = url.pathname.replace(/\/api\/usage\/?$/i, '/api/diag');
  url.search = '';
  url.hash = '';
  return url.toString();
}

export function summarizeEvents(lines, sinceSec, nowSec = Math.floor(Date.now() / 1000)) {
  const counts = { sent: 0, heartbeat: 0, skipped: 0, 'dry-run': 0, error: 0 };
  let total = 0;
  let refreshAttempts = 0;
  let refreshOk = 0;
  let refreshErr = 0;
  let t3Closed = 0;
  let refreshMsSum = 0;
  let refreshMsCount = 0;
  let refreshMsMax = null;
  let putAttempts = 0;
  let putMsSum = 0;
  let putMsMax = null;
  let lastRunAt = null;
  let lastAction = null;
  let lastError = null;
  let malformedLines = 0;

  const list = Array.isArray(lines) ? lines : [];
  for (const raw of list) {
    let ev;
    if (typeof raw === 'string') {
      const trimmed = raw.trim();
      if (!trimmed) continue;
      try {
        ev = JSON.parse(trimmed);
      } catch {
        malformedLines += 1;
        continue;
      }
    } else if (raw && typeof raw === 'object') {
      ev = raw;
    } else {
      malformedLines += 1;
      continue;
    }

    if (!ev || typeof ev !== 'object' || !Number.isFinite(ev.ts)) {
      malformedLines += 1;
      continue;
    }

    const ts = Math.floor(ev.ts);
    if (lastRunAt === null || ts >= lastRunAt) {
      lastRunAt = ts;
      lastAction = typeof ev.action === 'string' ? ev.action : null;
    }

    if (Number.isFinite(sinceSec) && ts < sinceSec) continue;

    total += 1;
    if (typeof ev.action === 'string' && Object.prototype.hasOwnProperty.call(counts, ev.action)) {
      counts[ev.action] += 1;
    }

    if (ev.refreshSkip === 't3-closed') t3Closed += 1;
    if (ev.refreshed === true || typeof ev.refreshOk === 'boolean') {
      refreshAttempts += 1;
      if (ev.refreshOk === true) refreshOk += 1;
      else if (ev.refreshOk === false) refreshErr += 1;
    }
    if (Number.isFinite(ev.refreshMs) && ev.refreshMs >= 0) {
      refreshMsSum += ev.refreshMs;
      refreshMsCount += 1;
      if (refreshMsMax === null || ev.refreshMs > refreshMsMax) refreshMsMax = Math.round(ev.refreshMs);
    }

    if (Number.isFinite(ev.putMs) && ev.putMs >= 0) {
      putAttempts += 1;
      putMsSum += ev.putMs;
      if (putMsMax === null || ev.putMs > putMsMax) putMsMax = Math.round(ev.putMs);
    }

    if (typeof ev.err === 'string' && ev.err.trim()) {
      if (!lastError || ts >= lastError.at) {
        lastError = {
          at: ts,
          action: typeof ev.action === 'string' ? ev.action : 'error',
          err: redact(ev.err),
        };
      }
    }
  }

  return {
    total,
    counts,
    refresh: {
      attempts: refreshAttempts,
      ok: refreshOk,
      err: refreshErr,
      t3Closed,
      successRate: refreshAttempts > 0 ? refreshOk / refreshAttempts : null,
      avgMs: refreshMsCount > 0 ? Math.round(refreshMsSum / refreshMsCount) : null,
      maxMs: refreshMsMax,
    },
    put: {
      attempts: putAttempts,
      avgMs: putAttempts > 0 ? Math.round(putMsSum / putAttempts) : null,
      maxMs: putMsMax,
    },
    lastRunAt,
    lastRunAgeSec: lastRunAt !== null ? Math.max(0, Math.floor(nowSec) - lastRunAt) : null,
    lastAction,
    lastError,
    malformedLines,
  };
}

async function fetchDiag(diagUrl, pushSecret, { limit = 50, timeoutMs = 10000 } = {}) {
  if (!diagUrl) {
    return {
      ok: false,
      status: null,
      error: 'DIAG_URL not set and could not be derived from PUSH_URL',
    };
  }
  if (!pushSecret) {
    return {
      ok: false,
      status: null,
      url: sanitizeUrl(diagUrl),
      error: 'PUSH_SECRET is not set (configure pusher/.env)',
    };
  }
  if (!/^https:\/\//i.test(diagUrl) && !/^http:\/\/(127\.0\.0\.1|localhost)(:\d+)?\//i.test(diagUrl)) {
    return {
      ok: false,
      status: null,
      url: sanitizeUrl(diagUrl),
      error: 'DIAG_URL must use https:// (http:// is only allowed for localhost)',
    };
  }

  let reqUrl;
  try {
    const u = new URL(diagUrl);
    u.searchParams.set('limit', String(limit));
    reqUrl = u.toString();
  } catch {
    return {
      ok: false,
      status: null,
      error: 'Invalid DIAG_URL',
    };
  }

  const displayUrl = sanitizeUrl(diagUrl);
  try {
    const res = await fetch(reqUrl, {
      method: 'GET',
      headers: { authorization: `Bearer ${pushSecret}` },
      signal: AbortSignal.timeout(timeoutMs),
    });

    if (res.status === 404) {
      return {
        ok: false,
        status: 404,
        notDeployed: true,
        url: displayUrl,
        error: 'Endpoint /api/diag not deployed yet (HTTP 404)',
      };
    }
    if (res.status === 401 || res.status === 403) {
      return {
        ok: false,
        status: res.status,
        url: displayUrl,
        error: `Unauthorized (HTTP ${res.status}; check PUSH_SECRET)`,
      };
    }
    if (!res.ok) {
      return {
        ok: false,
        status: res.status,
        url: displayUrl,
        error: `Endpoint returned HTTP ${res.status}`,
      };
    }

    let data;
    try {
      data = await res.json();
    } catch {
      return {
        ok: false,
        status: res.status,
        url: displayUrl,
        error: `Endpoint returned invalid JSON (HTTP ${res.status})`,
      };
    }
    return {
      ok: true,
      status: res.status,
      url: displayUrl,
      data,
    };
  } catch (err) {
    return {
      ok: false,
      status: null,
      offline: true,
      url: displayUrl,
      error: describeError(err),
    };
  }
}

const OUR_APP_RE = /t3\s*gauge|aiusage|ai usage/i;

function pickLatestCrash(list) {
  let latest = null;
  let latestMs = -Infinity;
  for (const c of list) {
    const parsed = c.time ? Date.parse(c.time) : Number.NaN;
    if (Number.isFinite(parsed)) {
      if (parsed >= latestMs) {
        latestMs = parsed;
        latest = c;
      }
    } else if (latestMs === -Infinity) {
      latest = c;
    }
  }
  return latest;
}

// Parse Connect IQ CIQ_LOG.YAML crash log without external YAML libraries.
export function parseCiqLogYaml(text) {
  if (typeof text !== 'string' || !text.trim()) {
    return { count: 0, countOurs: 0, latest: null, latestOurs: null, crashes: [] };
  }

  let chunks = text.split(/^---\s*$/m).map((c) => c.trim()).filter(Boolean);
  if (chunks.length <= 1 && /^Error\s*:/im.test(text)) {
    // Fallback if a log has multiple Error: blocks without --- separators.
    chunks = text.split(/(?=^Error\s*:)/im).map((c) => c.trim()).filter(Boolean);
  }

  const crashes = [];
  for (const chunk of chunks) {
    const errMatch = chunk.match(/^\s*Error\s*:\s*(.+)$/im);
    const timeMatch = chunk.match(/^\s*Time\s*:\s*(.+)$/im);
    const appnameMatch = chunk.match(/^\s*Appname\s*:\s*(.+)$/im);
    const filenameMatch = chunk.match(/^\s*Filename\s*:\s*(.+)$/im);
    if (!errMatch && !timeMatch) continue;
    const stripQuotes = (s) => s.trim().replace(/^(['"])(.*)\1$/, '$2');
    const appname = appnameMatch ? stripQuotes(appnameMatch[1]) : null;
    const filename = filenameMatch ? stripQuotes(filenameMatch[1]) : null;
    const ours = OUR_APP_RE.test(`${filename || ''} ${appname || ''}`);
    crashes.push({
      error: errMatch ? redact(stripQuotes(errMatch[1])) : 'Unknown error',
      time: timeMatch ? stripQuotes(timeMatch[1]) : null,
      app: appname || filename || null,
      ours,
    });
  }

  const oursList = crashes.filter((c) => c.ours);
  return {
    count: crashes.length,
    countOurs: oursList.length,
    latest: pickLatestCrash(crashes),
    latestOurs: pickLatestCrash(oursList),
    crashes,
  };
}

export function readWatchUsbLogs(logsRoot) {
  const safePath = maskHome(logsRoot);
  if (!logsRoot || !existsSync(logsRoot)) {
    return { present: false, path: safePath };
  }

  let entries;
  try {
    entries = readdirSync(logsRoot, { withFileTypes: true });
  } catch (err) {
    return { present: false, path: safePath, error: describeError(err) };
  }

  const subdirs = entries
    .filter((d) => d.isDirectory())
    .map((d) => {
      const full = join(logsRoot, d.name);
      let mtimeMs = 0;
      try { mtimeMs = statSync(full).mtimeMs; } catch {}
      return { name: d.name, path: full, mtimeMs };
    })
    .sort((a, b) => (b.mtimeMs - a.mtimeMs) || b.name.localeCompare(a.name));

  const targetDir = subdirs.length > 0 ? subdirs[0].path : logsRoot;
  const snapshotName = subdirs.length > 0 ? subdirs[0].name : null;
  let mtimeSec = null;
  try { mtimeSec = Math.floor(statSync(targetDir).mtimeMs / 1000); } catch {}

  const files = collectFiles(targetDir, 4);
  const byLower = (name) => files.find((f) => basename(f).toLowerCase() === name) || null;
  const ciqFiles = [byLower('ciq_log.yaml') || byLower('ciq_log.yml'), byLower('ciq_log.bak')].filter(Boolean);
  // Jam memetakan app per UUID ke nama PRG saat pertama dipasang (AiUsage.prg), jadi println bisa
  // masuk ke AiUsage.TXT walau PRG sekarang T3Gauge.prg. .BAK dulu supaya urutannya kronologis.
  const appLogFiles = ['aiusage.bak', 'aiusage.txt', 't3gauge.bak', 't3gauge.txt'].map(byLower).filter(Boolean);
  const errLogFile = byLower('err_log.txt');

  let ciqLog = { found: false, file: null, files: [], crashCount: 0, crashCountAll: 0, latestCrash: null };
  if (ciqFiles.length > 0) {
    try {
      const combined = ciqFiles.map((f) => readFileSync(f, 'utf8')).join('\n---\n');
      const parsed = parseCiqLogYaml(combined);
      const names = ciqFiles.map((f) => basename(f));
      ciqLog = {
        found: true,
        file: names.join(' + '),
        files: names,
        crashCount: parsed.countOurs,
        crashCountAll: parsed.count,
        latestCrash: parsed.latestOurs,
      };
    } catch (err) {
      ciqLog = {
        found: true,
        file: ciqFiles.map((f) => basename(f)).join(' + '),
        files: ciqFiles.map((f) => basename(f)),
        crashCount: 0,
        crashCountAll: 0,
        latestCrash: null,
        error: describeError(err),
      };
    }
  }

  let appLog = { found: false, file: null, files: [], lines: 0, bytes: 0 };
  if (appLogFiles.length > 0) {
    try {
      let totalLines = 0;
      let totalBytes = 0;
      for (const f of appLogFiles) {
        const text = readFileSync(f, 'utf8');
        totalLines += text.split(/\r?\n/).filter((l) => l.trim().length > 0).length;
        totalBytes += Buffer.byteLength(text, 'utf8');
      }
      const names = appLogFiles.map((f) => basename(f));
      appLog = {
        found: true,
        file: names.join(' + '),
        files: names,
        lines: totalLines,
        bytes: totalBytes,
      };
    } catch (err) {
      appLog = {
        found: true,
        file: appLogFiles.map((f) => basename(f)).join(' + '),
        files: appLogFiles.map((f) => basename(f)),
        lines: 0,
        bytes: 0,
        error: describeError(err),
      };
    }
  }

  let errLog = { found: false, file: null, bytes: 0 };
  if (errLogFile) {
    try {
      errLog = { found: true, file: basename(errLogFile), bytes: statSync(errLogFile).size };
    } catch (err) {
      errLog = { found: true, file: basename(errLogFile), bytes: 0, error: describeError(err) };
    }
  }

  return {
    present: true,
    path: safePath,
    snapshotName,
    mtimeSec,
    ciqLog,
    appLog,
    errLog,
  };
}

function collectFiles(dir, maxDepth, depth = 0) {
  if (depth > maxDepth) return [];
  let entries;
  try {
    entries = readdirSync(dir, { withFileTypes: true });
  } catch {
    return [];
  }
  const out = [];
  for (const entry of entries) {
    const full = join(dir, entry.name);
    if (entry.isFile()) out.push(full);
    else if (entry.isDirectory()) out.push(...collectFiles(full, maxDepth, depth + 1));
  }
  return out;
}

export function formatHealthReport(report) {
  const lines = [];
  const nowSec = report.generatedAt ?? Math.floor(Date.now() / 1000);

  lines.push(`T3 Gauge Health (window: last ${report.windowHours}h)`);
  lines.push('='.repeat(60));

  // 1. Local Pusher
  lines.push('');
  lines.push('[Pusher — local]');
  const w = report.pusher?.window;
  const stats = report.pusher?.state?.stats;

  if (!report.pusher?.eventsFileExists && !report.pusher?.state) {
    lines.push('  Status      : no local telemetry yet (pusher/out/events.jsonl not found)');
  } else {
    if (w && w.lastRunAt !== null) {
      const status = w.lastAction === 'error'
        ? 'WARN (last run failed)'
        : (Number.isFinite(w.lastRunAgeSec) && w.lastRunAgeSec > 300 ? 'WARN (stale)' : 'OK');
      lines.push(`  Status      : ${status} — last run ${fmtDuration(w.lastRunAgeSec)} ago (${w.lastAction ?? 'unknown'})`);
    } else if (report.pusher?.state?.sentAt) {
      const age = Math.max(0, nowSec - report.pusher.state.sentAt);
      lines.push(`  Status      : no events.jsonl yet (last PUT ${fmtDuration(age)} ago from state.json)`);
    } else {
      lines.push('  Status      : no runs recorded yet');
    }

    if (w) {
      const c = w.counts;
      const dryPart = c['dry-run'] ? `, dry-run ${c['dry-run']}` : '';
      lines.push(
        `  Runs (${report.windowHours}h)  : ${w.total} total (sent ${c.sent}, heartbeat ${c.heartbeat}, skipped ${c.skipped}${dryPart}, error ${c.error})`,
      );

      if (w.refresh.attempts > 0) {
        const pct = Math.round(w.refresh.successRate * 100);
        const lat = w.refresh.avgMs !== null ? `, avg ${w.refresh.avgMs}ms, max ${w.refresh.maxMs}ms` : '';
        lines.push(`  T3 Refresh  : ${w.refresh.ok}/${w.refresh.attempts} ok (${pct}%)${lat}`);
      } else {
        lines.push('  T3 Refresh  : 0 attempts');
      }
      if (w.refresh.t3Closed > 0) {
        lines.push(`  T3 closed   : ${w.refresh.t3Closed} run(s) idle (T3 not running, refresh skipped; not an error)`);
      }

      if (w.put.attempts > 0) {
        lines.push(`  PUT Latency : avg ${w.put.avgMs}ms, max ${w.put.maxMs}ms (${w.put.attempts} puts)`);
      } else {
        lines.push('  PUT Latency : no PUTs in window');
      }

      if (w.lastError) {
        const errAge = fmtDuration(Math.max(0, nowSec - w.lastError.at));
        lines.push(`  Last Error  : ${errAge} ago — ${w.lastError.err}`);
      }
    }

    if (stats) {
      lines.push(
        `  State Stats : ${stats.runs} runs, ${stats.sent} sent, ${stats.heartbeat} hb, ${stats.skipped} skip, refresh ${stats.refreshOk} ok/${stats.refreshErr} err${stats.t3Closed ? `, ${stats.t3Closed} t3-closed` : ''}, ${stats.putErr} putErr`,
      );
      if (!w?.lastError && stats.lastErr) {
        const errTs = normalizeSec(stats.lastErrAt);
        const ageTxt = errTs !== null ? `${fmtDuration(Math.max(0, nowSec - errTs))} ago — ` : '';
        lines.push(`  Last Error  : ${ageTxt}${redact(stats.lastErr)}`);
      }
    }
  }

  // 2. Remote Endpoint & Watch
  lines.push('');
  lines.push('[Endpoint & Watch — remote]');
  const r = report.remote;
  if (r?.skipped) {
    lines.push(`  Skipped (${r.reason})`);
  } else if (!r?.ok) {
    if (r?.url) lines.push(`  Endpoint    : ${r.url}`);
    lines.push(`  Status      : unavailable — ${r?.error ?? 'unknown error'}`);
  } else {
    const d = r.data || {};
    const remoteNow = Number.isFinite(d.now) ? d.now : nowSec;
    lines.push(`  Endpoint    : ${r.url} (HTTP ${r.status})`);

    if (d.snapshot) {
      const snapAge = Number.isFinite(d.snapshot.age) ? fmtDuration(d.snapshot.age) : 'n/a';
      const tAge = Number.isFinite(d.snapshot.t) ? fmtDuration(Math.max(0, remoteNow - d.snapshot.t)) : 'n/a';
      lines.push(`  Snapshot    : endpoint age ${snapAge}, T3 data age ${tAge}`);
    } else {
      lines.push('  Snapshot    : none stored');
    }

    const watch = d.watch;
    if (!watch || (!watch.latest && !watch.count)) {
      lines.push('  Watch       : no watch telemetry received yet');
    } else {
      const lat = watch.latest || {};
      const ver = lat.ver ? `v${lat.ver}` : 'unknown ver';
      const seenAge = Number.isFinite(watch.lastSeenAgeSec) ? `${fmtDuration(watch.lastSeenAgeSec)} ago` : 'n/a';
      const okErr = Number.isFinite(lat.ok) || Number.isFinite(lat.er)
        ? `, ${lat.ok ?? 0} ok / ${lat.er ?? 0} err`
        : '';
      lines.push(`  Watch       : ${ver}, last seen ${seenAge} (${watch.count ?? 0} events${okErr})`);

      const sum = watch.summary || {};
      if (sum.bySrc) {
        const b = sum.bySrc.b ?? 0;
        const g = sum.bySrc.g ?? 0;
        const a = sum.bySrc.a ?? 0;
        lines.push(`  Sources     : bg ${b}, glance ${g}, app ${a}`);
      }
      if (sum.latencyMs && (sum.latencyMs.avg != null || sum.latencyMs.max != null)) {
        const parts = [];
        if (sum.latencyMs.avg != null) parts.push(`avg ${Math.round(sum.latencyMs.avg)}ms`);
        if (sum.latencyMs.p95 != null) parts.push(`p95 ${Math.round(sum.latencyMs.p95)}ms`);
        if (sum.latencyMs.max != null) parts.push(`max ${Math.round(sum.latencyMs.max)}ms`);
        lines.push(`  Latency     : ${parts.join(', ')}`);
      }
      if (sum.peakMemBytes) {
        const parts = [];
        if (sum.peakMemBytes.b != null) parts.push(`bg ${fmtKb(sum.peakMemBytes.b)}`);
        if (sum.peakMemBytes.g != null) parts.push(`glance ${fmtKb(sum.peakMemBytes.g)}`);
        if (sum.peakMemBytes.a != null) parts.push(`app ${fmtKb(sum.peakMemBytes.a)}`);
        if (parts.length) lines.push(`  Peak Memory : ${parts.join(', ')}`);
      }
      if (sum.battery && sum.battery.latest != null) {
        const minMax = sum.battery.min != null && sum.battery.max != null
          ? ` (min ${sum.battery.min}%, max ${sum.battery.max}%)`
          : '';
        lines.push(`  Battery     : ${sum.battery.latest}%${minMax}`);
      }
      if (sum.lastError && sum.lastError.code != null) {
        const atTxt = Number.isFinite(sum.lastError.at)
          ? ` (${fmtDuration(Math.max(0, remoteNow - sum.lastError.at))} ago)`
          : '';
        lines.push(`  Last Error  : code ${sum.lastError.code}${atTxt}`);
      }
    }
  }

  // 3. Local Watch USB Logs
  lines.push('');
  lines.push('[Watch USB Logs — local]');
  const usb = report.usbLogs;
  if (!usb?.present) {
    lines.push('  Directory   : not found (watch/out/logs/)');
  } else {
    const snapLabel = usb.snapshotName ? usb.snapshotName : '(root)';
    const ageLabel = Number.isFinite(usb.mtimeSec) ? `, ${fmtDuration(Math.max(0, nowSec - usb.mtimeSec))} ago` : '';
    lines.push(`  Snapshot    : ${snapLabel}${ageLabel}`);

    if (usb.ciqLog?.found) {
      const ours = usb.ciqLog.crashCount ?? 0;
      const all = usb.ciqLog.crashCountAll ?? ours;
      const other = Math.max(0, all - ours);
      if (ours === 0) {
        const extra = other > 0 ? `, ${other} other app` : '';
        lines.push(`  CIQ_LOG     : ${usb.ciqLog.file} (0 T3 Gauge crashes${extra})`);
      } else {
        const lc = usb.ciqLog.latestCrash;
        const detail = lc
          ? ` — latest: ${lc.error}${lc.time ? ` @ ${lc.time}` : ''}${lc.app ? ` (${lc.app})` : ''}`
          : '';
        const totalTxt = other > 0 ? ` (of ${all} total)` : '';
        lines.push(`  CIQ_LOG     : ${ours} T3 Gauge crash(es)${totalTxt}${detail}`);
      }
    } else {
      lines.push('  CIQ_LOG     : none found');
    }

    if (usb.errLog?.found) {
      lines.push(`  ERR_LOG.txt : PRESENT (${fmtKb(usb.errLog.bytes)}) — device crash log`);
    }

    if (usb.appLog?.found) {
      lines.push(`  App log     : ${usb.appLog.lines} lines (${fmtKb(usb.appLog.bytes)}) [${usb.appLog.file}]`);
    } else {
      lines.push('  App log     : none found (AiUsage.TXT / T3Gauge.TXT)');
    }
  }

  return lines.join('\n');
}

// ---------- helpers ----------

function readEventLines(eventsFile) {
  const out = [];
  for (const file of [`${eventsFile}.1`, eventsFile]) {
    if (!existsSync(file)) continue;
    try {
      const content = readFileSync(file, 'utf8');
      if (content) out.push(...content.split(/\r?\n/));
    } catch {
      // Ignore unreadable file.
    }
  }
  return out;
}

function readJsonSafe(file) {
  if (!existsSync(file)) return null;
  try {
    return JSON.parse(readFileSync(file, 'utf8'));
  } catch {
    return null;
  }
}

function sanitizeUrl(raw) {
  try {
    const u = new URL(raw);
    u.username = '';
    u.password = '';
    u.search = '';
    u.hash = '';
    return u.toString();
  } catch {
    return '[invalid-url]';
  }
}

function normalizeSec(ts) {
  if (!Number.isFinite(ts) || ts <= 0) return null;
  return ts > 1e12 ? Math.floor(ts / 1000) : Math.floor(ts);
}

function fmtKb(bytes) {
  if (!Number.isFinite(bytes)) return 'n/a';
  return `${(bytes / 1024).toFixed(1)} KB`;
}

export function fmtDuration(sec) {
  if (!Number.isFinite(sec) || sec < 0) return 'n/a';
  const s = Math.floor(sec);
  if (s < 60) return `${s}s`;
  const m = Math.floor(s / 60);
  if (m < 60) return `${m}m${s % 60 ? `${s % 60}s` : ''}`;
  const h = Math.floor(m / 60);
  if (h < 48) return `${h}h${m % 60 ? `${m % 60}m` : ''}`;
  const d = Math.floor(h / 24);
  return `${d}d${h % 24 ? `${h % 24}h` : ''}`;
}

function maskHome(p) {
  if (typeof p !== 'string' || !p) return p;
  const home = homedir();
  return home ? p.split(home).join('~') : p;
}

// Pesan error + penyebabnya (`fetch failed` dari undici menyembunyikan ENOTFOUND/ECONNRESET/... di `err.cause`).
// Hasil selalu lewat redact().
export function describeError(err) {
  const base = String(err?.message ?? err);
  const c = err?.cause;
  let cause;
  if (c && typeof c === 'object') cause = c.code || c.message || c.errors?.[0]?.code || c.errors?.[0]?.message;
  else if (typeof c === 'string') cause = c;
  const text = cause && !base.includes(String(cause)) ? `${base} (${cause})` : base;
  return redact(text);
}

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
    .replace(/(x-read-token["']?\s*[:=]\s*["']?)[^"'\s,&}]+/gi, '$1[REDACTED]')
    .replace(/("?(?:token|secret|authorization|api[_-]?key|password)"?\s*[:=]\s*"?)[^"\s,&}]+/gi, '$1[REDACTED]');
}

function loadDotEnv(file) {
  if (!existsSync(file)) return;
  for (const line of readFileSync(file, 'utf8').split(/\r?\n/)) {
    const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*?)\s*$/);
    if (m && process.env[m[1]] === undefined) process.env[m[1]] = m[2].replace(/^(['"])(.*)\1$/, '$2');
  }
}
