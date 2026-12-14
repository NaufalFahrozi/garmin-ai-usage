import { Redis } from '@upstash/redis';

export interface StoredSnapshot {
  data: Record<string, unknown>;
  /** Unix timestamp (seconds, UTC) when the server stored this snapshot. */
  rx: number;
}

export interface UsageStore {
  get(): Promise<StoredSnapshot | null>;
  set(record: StoredSnapshot): Promise<void>;
}

const DEFAULT_STORAGE_KEY = 'garmin-ai-usage:latest';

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

export function createUpstashStore(
  env: Record<string, string | undefined> = process.env,
): UsageStore {
  const url = env.UPSTASH_REDIS_REST_URL || env.KV_REST_API_URL;
  const token = env.UPSTASH_REDIS_REST_TOKEN || env.KV_REST_API_TOKEN;
  const key = env.USAGE_STORAGE_KEY || DEFAULT_STORAGE_KEY;

  if (!url || !token) {
    throw new Error(
      'Storage belum dikonfigurasi: set UPSTASH_REDIS_REST_URL & UPSTASH_REDIS_REST_TOKEN (atau KV_REST_API_URL & KV_REST_API_TOKEN).',
    );
  }

  const redis = new Redis({ url, token });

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

let cachedStore: UsageStore | null = null;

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
