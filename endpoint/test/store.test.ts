import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import type { DiagEntry } from '../lib/diag.ts';
import {
  createUpstashDiagStore,
  createUpstashStore,
  getDefaultRedis,
  type RedisClient,
} from '../lib/store.ts';

/** Minimal in-memory stand-in for the Upstash client; records which operations hit it. */
function createFakeRedis() {
  const kv = new Map<string, unknown>();
  const lists = new Map<string, string[]>();
  const hashes = new Map<string, Record<string, unknown>>();
  const calls: string[] = [];
  const fake = {
    async get(key: string) {
      calls.push(`get:${key}`);
      return kv.has(key) ? kv.get(key) : null;
    },
    async set(key: string, value: unknown) {
      calls.push(`set:${key}`);
      kv.set(key, value);
      return 'OK';
    },
    pipeline() {
      const ops: Array<() => void> = [];
      const pipe = {
        lpush(key: string, value: string) {
          ops.push(() => {
            calls.push(`lpush:${key}`);
            lists.set(key, [value, ...(lists.get(key) ?? [])]);
          });
          return pipe;
        },
        ltrim(key: string, start: number, stop: number) {
          ops.push(() => {
            calls.push(`ltrim:${key}`);
            lists.set(key, (lists.get(key) ?? []).slice(start, stop + 1));
          });
          return pipe;
        },
        hset(key: string, fields: Record<string, unknown>) {
          ops.push(() => {
            calls.push(`hset:${key}`);
            hashes.set(key, { ...(hashes.get(key) ?? {}), ...fields });
          });
          return pipe;
        },
        async exec() {
          ops.forEach((op) => op());
          return [];
        },
      };
      return pipe;
    },
    async hgetall(key: string) {
      calls.push(`hgetall:${key}`);
      const h = hashes.get(key);
      return h && Object.keys(h).length > 0 ? h : null;
    },
    async lrange(key: string, start: number, stop: number) {
      calls.push(`lrange:${key}`);
      return (lists.get(key) ?? []).slice(start, stop + 1);
    },
  };
  return { redis: fake as unknown as RedisClient, calls, hashes };
}

const ENV = {
  UPSTASH_REDIS_REST_URL: 'https://example.upstash.io',
  UPSTASH_REDIS_REST_TOKEN: 'fake-token-for-tests',
};

describe('upstash stores', () => {
  it('snapshot store and diag store can share one injected Redis client', async () => {
    const { redis, calls } = createFakeRedis();
    const usage = createUpstashStore(ENV, redis);
    const diag = createUpstashDiagStore(ENV, redis);

    await usage.set({ data: { v: 1, t: 10 }, rx: 11 });
    assert.deepEqual(await usage.get(), { data: { v: 1, t: 10 }, rx: 11 });

    const entry = { v: 1, src: 'b', rx: 12 } as DiagEntry;
    await diag.pushDiag(entry);
    const got = await diag.getDiags(5);
    assert.equal(got.length, 1);
    assert.equal(got[0]?.rx, 12);

    // Everything went through the single injected client
    assert.deepEqual(calls, [
      'set:t3-gauge:latest',
      'get:t3-gauge:latest',
      'lpush:t3-gauge:diag:watch',
      'ltrim:t3-gauge:diag:watch',
      'lrange:t3-gauge:diag:watch',
    ]);
  });

  it('getDefaultRedis builds the client once and reuses it', () => {
    const a = getDefaultRedis(ENV);
    const b = getDefaultRedis(ENV);
    assert.equal(a, b);
  });

  it('throws a clear error when storage env vars are missing', async () => {
    const mod = await import('../lib/store.ts');
    assert.throws(() => mod.createRedis({}), /Storage belum dikonfigurasi/);
  });
});
