/**
 * Watch telemetry piggybacked on `GET /api/usage` via the `X-T3G-Diag` header.
 *
 * Format: semicolon-separated `key=value` pairs, printable ASCII, <= 256 bytes.
 * Example: `v=1;src=b;ok=12;er=2;ms=612;mx=1840;mem=14208;bat=98;le=-104;ver=0.3.0`
 *
 * Parsing is strict and never throws: a header without `v=1`, with non-ASCII
 * bytes, or over the size cap is dropped whole; unknown keys and invalid values
 * are ignored one by one (forward-compatible).
 */

export const DIAG_HEADER = 'x-t3g-diag';
export const MAX_DIAG_HEADER_BYTES = 256;
export const MAX_DIAG_ENTRIES = 200;

export type DiagSrc = 'b' | 'g' | 'a';

export interface DiagFields {
  /** Process that sent the request: background, glance, app. */
  src?: DiagSrc;
  /** Cumulative successful / failed requests since install or stats reset. */
  ok?: number;
  er?: number;
  /** Latency of this request's predecessor and the max seen (ms). */
  ms?: number;
  mx?: number;
  /** Memory used now, and peak per process (bytes). */
  mem?: number;
  mb?: number;
  mg?: number;
  ma?: number;
  /** Battery percent. */
  bat?: number;
  /** Notifications shown. */
  nf?: number;
  /** Last error code (0 = UNKNOWN_ERROR if `let` is set, otherwise none) and when it happened (Unix sec). */
  le?: number;
  let?: number;
  /** App version. */
  ver?: string;
}

export interface DiagPayload extends DiagFields {
  v: 1;
}

export interface DiagEntry extends DiagPayload {
  /** Server receive time, Unix sec UTC. */
  rx: number;
}

type FieldSpec =
  | { kind: 'int'; min: number; max: number }
  | { kind: 'enum'; values: readonly string[] }
  | { kind: 'str'; pattern: RegExp };

const COUNTER: FieldSpec = { kind: 'int', min: 0, max: 1e9 };

const FIELD_SPECS: Readonly<Record<keyof DiagFields, FieldSpec>> = {
  src: { kind: 'enum', values: ['b', 'g', 'a'] },
  ok: COUNTER,
  er: COUNTER,
  ms: COUNTER,
  mx: COUNTER,
  mem: COUNTER,
  mb: COUNTER,
  mg: COUNTER,
  ma: COUNTER,
  nf: COUNTER,
  bat: { kind: 'int', min: 0, max: 100 },
  le: { kind: 'int', min: -99999, max: 99999 },
  let: { kind: 'int', min: 1, max: 9_999_999_999 },
  ver: { kind: 'str', pattern: /^[0-9A-Za-z._-]{1,16}$/ },
};

const FIELD_NAMES = Object.keys(FIELD_SPECS) as Array<keyof DiagFields>;
const INT_TEXT = /^-?\d{1,12}$/;
const PRINTABLE_ASCII = /^[\x20-\x7e]*$/;

function hasOwn(obj: object, key: string): boolean {
  return Object.prototype.hasOwnProperty.call(obj, key);
}

function isFieldName(key: string): key is keyof DiagFields {
  return hasOwn(FIELD_SPECS, key);
}

/** Checks an already-typed value (used when reading entries back from Redis). */
function checkValue(spec: FieldSpec, value: unknown): boolean {
  switch (spec.kind) {
    case 'int':
      return (
        typeof value === 'number' &&
        Number.isSafeInteger(value) &&
        value >= spec.min &&
        value <= spec.max
      );
    case 'enum':
      return typeof value === 'string' && spec.values.includes(value);
    case 'str':
      return typeof value === 'string' && spec.pattern.test(value);
  }
}

/** Converts header text to a typed value, or undefined when invalid. */
function parseValue(spec: FieldSpec, raw: string): number | string | undefined {
  if (spec.kind === 'int') {
    if (!INT_TEXT.test(raw)) return undefined;
    const rawNum = Number(raw);
    const n = rawNum === 0 ? 0 : rawNum;
    return checkValue(spec, n) ? n : undefined;
  }
  return checkValue(spec, raw) ? raw : undefined;
}

/**
 * Parses an `X-T3G-Diag` header value. Returns null when the header is absent,
 * oversized, non-ASCII, or lacks `v=1`. Never throws.
 */
export function parseDiagHeader(raw: string | null | undefined): DiagPayload | null {
  if (typeof raw !== 'string') return null;
  // Printable ASCII only, so string length equals byte length.
  if (raw.length === 0 || raw.length > MAX_DIAG_HEADER_BYTES) return null;
  if (!PRINTABLE_ASCII.test(raw)) return null;

  let version: string | undefined;
  const fields: DiagFields = {};
  const seen = new Set<string>();

  for (const part of raw.split(';')) {
    const eq = part.indexOf('=');
    if (eq <= 0) continue;
    const key = part.slice(0, eq).trim();
    const value = part.slice(eq + 1).trim();
    // First occurrence wins; a repeated key cannot override an earlier one.
    if (seen.has(key)) continue;
    seen.add(key);

    if (key === 'v') {
      version = value;
      continue;
    }
    if (!isFieldName(key)) continue;
    const parsed = parseValue(FIELD_SPECS[key], value);
    if (parsed !== undefined) {
      (fields as Record<string, number | string>)[key] = parsed;
    }
  }

  if (version !== '1') return null;
  return { v: 1, ...fields };
}

/**
 * Re-validates an entry read back from storage. Drops invalid fields, rejects
 * entries without `v: 1` or a valid `rx`.
 */
export function sanitizeDiagEntry(value: unknown): DiagEntry | null {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    return null;
  }
  const obj = value as Record<string, unknown>;
  if (obj.v !== 1) return null;
  const rx = obj.rx;
  if (typeof rx !== 'number' || !Number.isSafeInteger(rx) || rx <= 0) {
    return null;
  }

  const entry: DiagEntry = { v: 1, rx };
  for (const name of FIELD_NAMES) {
    if (!hasOwn(obj, name)) continue;
    const fieldValue = obj[name];
    if (checkValue(FIELD_SPECS[name], fieldValue)) {
      (entry as unknown as Record<string, unknown>)[name] = fieldValue;
    }
  }
  return entry;
}

export interface DiagSummary {
  bySrc: Record<DiagSrc, number>;
  latencyMs: { avg: number | null; p95: number | null; max: number | null };
  peakMemBytes: Record<DiagSrc, number | null>;
  battery: { latest: number | null; min: number | null; max: number | null };
  lastError: { code: number; at: number | null } | null;
}

function maxOrNull(values: number[]): number | null {
  return values.length > 0 ? Math.max(...values) : null;
}

function minOrNull(values: number[]): number | null {
  return values.length > 0 ? Math.min(...values) : null;
}

/** Nearest-rank percentile (p in 0..100) of a non-empty list. */
export function percentile(values: number[], p: number): number | null {
  if (values.length === 0) return null;
  const sorted = [...values].sort((a, b) => a - b);
  const rank = Math.ceil((p / 100) * sorted.length);
  return sorted[Math.min(sorted.length, Math.max(1, rank)) - 1] ?? null;
}

const PEAK_FIELD: Record<DiagSrc, 'mb' | 'mg' | 'ma'> = {
  b: 'mb',
  g: 'mg',
  a: 'ma',
};

/**
 * Aggregates entries ordered newest first (as LPUSH stores them).
 *
 * - latency avg/p95 come from positive `ms`; max also considers positive `mx`.
 * - peak memory per process = max of its positive peak field (`mb`/`mg`/`ma`)
 *   and of positive `mem` reported by that process.
 * - lastError = newest entry whose `le` is non-zero, or `le === 0` with `let`
 *   (Connect IQ `Communications.UNKNOWN_ERROR` is 0).
 */
export function summarizeDiags(entries: DiagEntry[]): DiagSummary {
  const bySrc: Record<DiagSrc, number> = { b: 0, g: 0, a: 0 };
  const latencies: number[] = [];
  const latencyMaxes: number[] = [];
  const mem: Record<DiagSrc, number[]> = { b: [], g: [], a: [] };
  const batteries: number[] = [];
  let batteryLatest: number | null = null;
  let lastError: DiagSummary['lastError'] = null;

  for (const entry of entries) {
    if (entry.src) bySrc[entry.src] += 1;
    if (entry.ms !== undefined && entry.ms > 0) {
      latencies.push(entry.ms);
      latencyMaxes.push(entry.ms);
    }
    if (entry.mx !== undefined && entry.mx > 0) latencyMaxes.push(entry.mx);

    for (const src of ['b', 'g', 'a'] as const) {
      const peak = entry[PEAK_FIELD[src]];
      if (peak !== undefined && peak > 0) mem[src].push(peak);
    }
    if (entry.src && entry.mem !== undefined && entry.mem > 0) mem[entry.src].push(entry.mem);

    if (entry.bat !== undefined) {
      batteries.push(entry.bat);
      if (batteryLatest === null) batteryLatest = entry.bat;
    }
    if (lastError === null && entry.le !== undefined && (entry.le !== 0 || entry.let !== undefined)) {
      lastError = { code: entry.le, at: entry.let ?? null };
    }
  }

  const avg =
    latencies.length > 0
      ? Math.round(latencies.reduce((sum, n) => sum + n, 0) / latencies.length)
      : null;

  return {
    bySrc,
    latencyMs: { avg, p95: percentile(latencies, 95), max: maxOrNull(latencyMaxes) },
    peakMemBytes: {
      b: maxOrNull(mem.b),
      g: maxOrNull(mem.g),
      a: maxOrNull(mem.a),
    },
    battery: {
      latest: batteryLatest,
      min: minOrNull(batteries),
      max: maxOrNull(batteries),
    },
    lastError,
  };
}
