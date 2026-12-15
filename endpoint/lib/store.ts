import { Redis } from '@upstash/redis';
import {
  MAX_DIAG_ENTRIES,
  sanitizeDiagEntry,
  type DiagEntry,
} from './diag.ts';

export interface StoredSnapshot {
  data: Record<string, unknown>;
  /** Unix timestamp (seconds, UTC) when the server stored this snapshot. */
  rx: number;
}

export interface UsageStore {
  get(): Promise<StoredSnapshot | null>;
  set(record: StoredSnapshot): Promise<void>;
}

export interface DiagStore {
  /** Prepends an entry and keeps only the newest MAX_DIAG_ENTRIES. */
  pushDiag(entry: DiagEntry): Promise<void>;
  /** Newest first; invalid entries are skipped. */
  getDiags(limit: number): Promise<DiagEntry[]>;
}

const DEFAULT_STORAGE_KEY = 't3-gauge:latest';
const DEFAULT_DIAG_STORAGE_KEY = 't3-gauge:diag:watch';

function isValidStoredSnapshot(value: unknown): value is StoredSnapshot {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    return false;
  }
  const candidate = value as Record<string, unknown>;
  return (
    typeof candidate.rx === 'number' &&
    Number.isFinite(candidate.rx) &&
    typeof candidate.data === 'object' &&
    candidate.data !== null &&
    !Array.isArray(candidate.data)
  );
}

function createRedis(env: Record<string, string | undefined>): Redis {
  const url = env.UPSTASH_REDIS_REST_URL || env.KV_REST_API_URL;
  const token = env.UPSTASH_REDIS_REST_TOKEN || env.KV_REST_API_TOKEN;

  if (!url || !token) {
    throw new Error(
      'Storage belum dikonfigurasi: set UPSTASH_REDIS_REST_URL & UPSTASH_REDIS_REST_TOKEN (atau KV_REST_API_URL & KV_REST_API_TOKEN).',
    );
  }

  return new Redis({ url, token });
}

export function createUpstashStore(
  env: Record<string, string | undefined> = process.env,
): UsageStore {
  const redis = createRedis(env);
  const key = env.USAGE_STORAGE_KEY || DEFAULT_STORAGE_KEY;

  return {
    async get(): Promise<StoredSnapshot | null> {
      const raw = await redis.get<unknown>(key);
      if (raw === null || raw === undefined) return null;
      if (typeof raw === 'string') {
        try {
          const parsed: unknown = JSON.parse(raw);
          return isValidStoredSnapshot(parsed) ? parsed : null;
        } catch {
          return null;
        }
      }
      return isValidStoredSnapshot(raw) ? raw : null;
    },

    async set(record: StoredSnapshot): Promise<void> {
      await redis.set(key, record);
    },
  };
}

function parseStoredDiag(raw: unknown): DiagEntry | null {
  // @upstash/redis deserializes JSON automatically; plain strings are handled too.
  if (typeof raw === 'string') {
    try {
      return sanitizeDiagEntry(JSON.parse(raw));
    } catch {
      return null;
    }
  }
  return sanitizeDiagEntry(raw);
}

export function createUpstashDiagStore(
  env: Record<string, string | undefined> = process.env,
): DiagStore {
  const redis = createRedis(env);
  const key = env.DIAG_STORAGE_KEY || DEFAULT_DIAG_STORAGE_KEY;

  return {
    async pushDiag(entry: DiagEntry): Promise<void> {
      const pipeline = redis.pipeline();
      pipeline.lpush(key, JSON.stringify(entry));
      pipeline.ltrim(key, 0, MAX_DIAG_ENTRIES - 1);
      await pipeline.exec();
    },

    async getDiags(limit: number): Promise<DiagEntry[]> {
      const count = Math.min(MAX_DIAG_ENTRIES, Math.max(1, Math.floor(limit)));
      const raw = await redis.lrange<unknown>(key, 0, count - 1);
      const entries: DiagEntry[] = [];
      for (const item of raw) {
        const entry = parseStoredDiag(item);
        if (entry) entries.push(entry);
      }
      return entries;
    },
  };
}

let cachedStore: UsageStore | null = null;
let cachedDiagStore: DiagStore | null = null;

/**
 * Lazy singleton so module import / build time never throws when env vars
 * are not yet present.
 */
export function getDefaultStore(): UsageStore {
  if (!cachedStore) {
    cachedStore = createUpstashStore(process.env);
  }
  return cachedStore;
}

export function getDefaultDiagStore(): DiagStore {
  if (!cachedDiagStore) {
    cachedDiagStore = createUpstashDiagStore(process.env);
  }
  return cachedDiagStore;
}
