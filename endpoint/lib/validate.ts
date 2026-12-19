export const MAX_BODY_BYTES = 2048; // 2 KB hard cap
const MAX_JSON_DEPTH = 6;
const FORBIDDEN_KEYS = new Set(['__proto__', 'constructor', 'prototype']);
const SERVER_MANAGED_KEYS = new Set(['rx', 'age']);

export type BodyReadResult =
  | { ok: true; text: string; bytes: number }
  | { ok: false; status: number; error: string; maxBytes?: number };

export type JsonParseResult =
  | { ok: true; data: Record<string, unknown> }
  | { ok: false; status: number; error: string };

/**
 * Reads a Request body while enforcing a strict byte cap even when
 * Content-Length is missing, chunked, or falsified.
 */
export async function readBoundedBody(
  request: Request,
  maxBytes: number = MAX_BODY_BYTES,
): Promise<BodyReadResult> {
  const contentLengthHeader = request.headers.get('content-length');
  if (contentLengthHeader !== null) {
    const declared = Number(contentLengthHeader);
    if (Number.isFinite(declared) && declared > maxBytes) {
      return { ok: false, status: 413, error: 'payload_too_large', maxBytes };
    }
  }

  const chunks: Uint8Array[] = [];
  let totalBytes = 0;

  if (request.body) {
    const reader = request.body.getReader();
    try {
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        if (!value || value.byteLength === 0) continue;
        totalBytes += value.byteLength;
        if (totalBytes > maxBytes) {
          await reader.cancel().catch(() => {});
          return { ok: false, status: 413, error: 'payload_too_large', maxBytes };
        }
        chunks.push(value);
      }
    } finally {
      reader.releaseLock();
    }
  } else {
    const buffer = new Uint8Array(await request.arrayBuffer());
    totalBytes = buffer.byteLength;
    if (totalBytes > maxBytes) {
      return { ok: false, status: 413, error: 'payload_too_large', maxBytes };
    }
    if (totalBytes > 0) chunks.push(buffer);
  }

  if (totalBytes === 0) {
    return { ok: false, status: 400, error: 'empty_body' };
  }

  const merged = new Uint8Array(totalBytes);
  let offset = 0;
  for (const chunk of chunks) {
    merged.set(chunk, offset);
    offset += chunk.byteLength;
  }

  try {
    const text = new TextDecoder('utf-8', { fatal: true }).decode(merged);
    return { ok: true, text, bytes: totalBytes };
  } catch {
    return { ok: false, status: 400, error: 'invalid_utf8' };
  }
}

function validateValue(value: unknown, depth: number): boolean {
  if (depth > MAX_JSON_DEPTH) return false;
  if (
    value === null ||
    typeof value === 'string' ||
    typeof value === 'boolean'
  ) {
    return true;
  }
  if (typeof value === 'number') {
    return Number.isFinite(value);
  }
  if (Array.isArray(value)) {
    return value.every((item) => validateValue(item, depth + 1));
  }
  if (typeof value === 'object') {
    for (const key of Object.keys(value as Record<string, unknown>)) {
      if (FORBIDDEN_KEYS.has(key)) return false;
      if (!validateValue((value as Record<string, unknown>)[key], depth + 1)) {
        return false;
      }
    }
    return true;
  }
  return false;
}

/** Snapshot format version the pusher sends and the watch understands. */
export const SNAPSHOT_VERSION = 1;

const PROVIDER_FAMILIES = new Set(['c', 'g', 'x', 'o']);
const MAX_PROVIDERS = 16;

function isValidProviderEntry(item: unknown): boolean {
  if (typeof item !== 'object' || item === null || Array.isArray(item)) {
    return false;
  }
  const p = item as Record<string, unknown>;
  return (
    typeof p.i === 'string' &&
    p.i.length > 0 &&
    p.i.length <= 32 &&
    typeof p.d === 'string' &&
    PROVIDER_FAMILIES.has(p.d) &&
    typeof p.n === 'string' &&
    p.n.length > 0 &&
    p.n.length <= 16 &&
    typeof p.k === 'number' &&
    Number.isFinite(p.k)
  );
}

/**
 * A snapshot must at least declare `v: 1` and carry a finite numeric `t` (T3 check time);
 * if the optional multi-provider list `p` is present, each entry must carry valid `i`/`d`/`n`/`k`.
 */
function hasSnapshotShape(obj: Record<string, unknown>): boolean {
  if (
    obj.v !== SNAPSHOT_VERSION ||
    typeof obj.t !== 'number' ||
    !Number.isFinite(obj.t)
  ) {
    return false;
  }
  if (obj.p !== undefined) {
    if (!Array.isArray(obj.p) || obj.p.length > MAX_PROVIDERS) {
      return false;
    }
    if (!obj.p.every(isValidProviderEntry)) {
      return false;
    }
  }
  return true;
}

export function parseSnapshotJson(text: string): JsonParseResult {
  let parsed: unknown;
  try {
    parsed = JSON.parse(text);
  } catch {
    return { ok: false, status: 400, error: 'invalid_json' };
  }

  if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) {
    return { ok: false, status: 400, error: 'expected_json_object' };
  }

  if (!validateValue(parsed, 0)) {
    return { ok: false, status: 400, error: 'invalid_snapshot_structure' };
  }

  if (!hasSnapshotShape(parsed as Record<string, unknown>)) {
    return { ok: false, status: 400, error: 'invalid_snapshot_schema' };
  }

  const sanitized: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(parsed as Record<string, unknown>)) {
    if (SERVER_MANAGED_KEYS.has(key)) continue;
    sanitized[key] = value;
  }

  return { ok: true, data: sanitized };
}
