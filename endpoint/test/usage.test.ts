import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { describe, it } from 'node:test';
import { handleUsageRequest } from '../lib/handler.ts';
import type { StoredSnapshot, UsageStore } from '../lib/store.ts';

function createMemoryStore(initial: StoredSnapshot | null = null): UsageStore {
  let current: StoredSnapshot | null = initial;
  return {
    async get() {
      return current ? structuredClone(current) : null;
    },
    async set(record) {
      current = structuredClone(record);
    },
  };
}

const TEST_ENV = {
  PUSH_SECRET: 'push-secret-test-value-123',
  READ_TOKEN: 'read-token-test-value-456',
};

const SAMPLE_SNAPSHOT = {
  v: 1,
  t: 1797252106,
  c: { k: 1797252086, s: [42, 1797260206], w: [63, 1797529306], r: 1 },
  g: { k: 1797252066, s: [12, 1797268306], w: [5, 1797770506], o: [0, 0] },
};

describe('POST/PUT/GET /api/usage', () => {
  it('returns 404 when no snapshot has been pushed yet', async () => {
    const store = createMemoryStore();
    const res = await handleUsageRequest(
      new Request(`https://example.vercel.app/api/usage?t=${TEST_ENV.READ_TOKEN}`),
      { store, env: TEST_ENV, nowSec: () => 1797251600 },
    );

    assert.equal(res.status, 404);
    assert.equal(res.headers.get('cache-control'), 'no-store');
    assert.deepEqual(await res.json(), { error: 'no_snapshot' });
  });

  it('rejects unauthorized POST/PUT and enforces token separation', async () => {
    const store = createMemoryStore();
    const body = JSON.stringify(SAMPLE_SNAPSHOT);

    const noAuth = await handleUsageRequest(
      new Request('https://example.vercel.app/api/usage', { method: 'POST', body }),
      { store, env: TEST_ENV },
    );
    assert.equal(noAuth.status, 401);

    const wrongAuth = await handleUsageRequest(
      new Request('https://example.vercel.app/api/usage', {
        method: 'POST',
        headers: { authorization: 'Bearer wrong-token' },
        body,
      }),
      { store, env: TEST_ENV },
    );
    assert.equal(wrongAuth.status, 401);

    // READ_TOKEN must NOT be accepted for write
    const usingReadToken = await handleUsageRequest(
      new Request('https://example.vercel.app/api/usage', {
        method: 'PUT',
        headers: { authorization: `Bearer ${TEST_ENV.READ_TOKEN}` },
        body,
      }),
      { store, env: TEST_ENV },
    );
    assert.equal(usingReadToken.status, 401);
  });

  it('stores snapshot via POST and reads back with rx & age via ?t=, Bearer, and X-Read-Token', async () => {
    const store = createMemoryStore();
    let now = 1797252109;

    const postRes = await handleUsageRequest(
      new Request('https://example.vercel.app/api/usage', {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          authorization: `Bearer ${TEST_ENV.PUSH_SECRET}`,
        },
        body: JSON.stringify(SAMPLE_SNAPSHOT),
      }),
      { store, env: TEST_ENV, nowSec: () => now },
    );

    assert.equal(postRes.status, 200);
    const postJson = await postRes.json();
    assert.equal(postJson.ok, true);
    assert.equal(postJson.rx, 1797252109);
    assert.equal(postJson.bytes, Buffer.byteLength(JSON.stringify(SAMPLE_SNAPSHOT)));

    // Advance clock by 45 seconds
    now += 45;

    const getByQuery = await handleUsageRequest(
      new Request(`https://example.vercel.app/api/usage?t=${TEST_ENV.READ_TOKEN}`),
      { store, env: TEST_ENV, nowSec: () => now },
    );
    assert.equal(getByQuery.status, 200);
    assert.equal(getByQuery.headers.get('content-type'), 'application/json');
    assert.equal(getByQuery.headers.get('cache-control'), 'no-store');
    assert.equal(getByQuery.headers.get('x-snapshot-age'), '45');
    const text = await getByQuery.text();
    assert.ok(Buffer.byteLength(text) < 300, `Expected <300 bytes, got ${Buffer.byteLength(text)}`);
    assert.deepEqual(JSON.parse(text), {
      ...SAMPLE_SNAPSHOT,
      rx: 1797252109,
      age: 45,
    });

    const getByBearer = await handleUsageRequest(
      new Request('https://example.vercel.app/api/usage', {
        headers: { authorization: `Bearer ${TEST_ENV.READ_TOKEN}` },
      }),
      { store, env: TEST_ENV, nowSec: () => now },
    );
    assert.equal(getByBearer.status, 200);

    const getByHeader = await handleUsageRequest(
      new Request('https://example.vercel.app/api/usage', {
        headers: { 'x-read-token': TEST_ENV.READ_TOKEN },
      }),
      { store, env: TEST_ENV, nowSec: () => now },
    );
    assert.equal(getByHeader.status, 200);

    // PUSH_SECRET must NOT be accepted for read
    const getWithPushSecret = await handleUsageRequest(
      new Request(`https://example.vercel.app/api/usage?t=${TEST_ENV.PUSH_SECRET}`),
      { store, env: TEST_ENV, nowSec: () => now },
    );
    assert.equal(getWithPushSecret.status, 401);
  });

  it('also accepts PUT /api/usage (matching pusher/push.mjs)', async () => {
    const store = createMemoryStore();
    const putRes = await handleUsageRequest(
      new Request('https://example.vercel.app/api/usage', {
        method: 'PUT',
        headers: {
          'content-type': 'application/json',
          authorization: `Bearer ${TEST_ENV.PUSH_SECRET}`,
        },
        body: JSON.stringify(SAMPLE_SNAPSHOT),
      }),
      { store, env: TEST_ENV, nowSec: () => 1797252200 },
    );

    assert.equal(putRes.status, 200);
    const getRes = await handleUsageRequest(
      new Request(`https://example.vercel.app/api/usage?t=${TEST_ENV.READ_TOKEN}`),
      { store, env: TEST_ENV, nowSec: () => 1797252210 },
    );
    assert.equal(getRes.status, 200);
    const data = await getRes.json();
    assert.equal(data.age, 10);
    assert.equal(data.c.w[0], 63);
  });

  it('rejects payloads larger than 2 KB (2048 bytes) and accepts exact 2048 bytes', async () => {
    const store = createMemoryStore();

    // Exact 2048 bytes: a valid snapshot header ({"v":1,"t":..}) padded with a filler string
    const header = Buffer.byteLength(JSON.stringify({ v: 1, t: 1797252106, pad: '' }));
    const exact2048 = JSON.stringify({ v: 1, t: 1797252106, pad: 'a'.repeat(2048 - header) });
    assert.equal(Buffer.byteLength(exact2048), 2048);

    const okRes = await handleUsageRequest(
      new Request('https://example.vercel.app/api/usage', {
        method: 'POST',
        headers: { authorization: `Bearer ${TEST_ENV.PUSH_SECRET}` },
        body: exact2048,
      }),
      { store, env: TEST_ENV, nowSec: () => 1000 },
    );
    assert.equal(okRes.status, 200);

    // 2049 bytes without Content-Length (streaming body)
    const tooBig = JSON.stringify({ v: 1, t: 1797252106, pad: 'a'.repeat(2049 - header) });
    assert.equal(Buffer.byteLength(tooBig), 2049);

    const stream = new ReadableStream({
      start(controller) {
        const bytes = new TextEncoder().encode(tooBig);
        controller.enqueue(bytes.subarray(0, 1024));
        controller.enqueue(bytes.subarray(1024));
        controller.close();
      },
    });

    const bigRes = await handleUsageRequest(
      new Request('https://example.vercel.app/api/usage', {
        method: 'POST',
        headers: { authorization: `Bearer ${TEST_ENV.PUSH_SECRET}` },
        body: stream,
        duplex: 'half',
      } as RequestInit),
      { store, env: TEST_ENV, nowSec: () => 1000 },
    );
    assert.equal(bigRes.status, 413);
    assert.deepEqual(await bigRes.json(), { error: 'payload_too_large', maxBytes: 2048 });
  });

  it('validates JSON body and prevents spoofing server-managed fields', async () => {
    const store = createMemoryStore();
    const authHeader = { authorization: `Bearer ${TEST_ENV.PUSH_SECRET}` };

    const invalidCases: Array<[string, string]> = [
      ['', 'empty_body'],
      ['{broken', 'invalid_json'],
      ['[1,2,3]', 'expected_json_object'],
      ['"hello"', 'expected_json_object'],
      ['null', 'expected_json_object'],
      ['{"__proto__":{"polluted":true}}', 'invalid_snapshot_structure'],
      ['{}', 'invalid_snapshot_schema'],
      ['{"a":1}', 'invalid_snapshot_schema'],
      ['{"t":1797252106}', 'invalid_snapshot_schema'],
      ['{"v":1}', 'invalid_snapshot_schema'],
      ['{"v":2,"t":1797252106}', 'invalid_snapshot_schema'],
      ['{"v":"1","t":1797252106}', 'invalid_snapshot_schema'],
      ['{"v":1,"t":"1797252106"}', 'invalid_snapshot_schema'],
      ['{"v":1,"t":null}', 'invalid_snapshot_schema'],
      ['{"v":1,"t":[1]}', 'invalid_snapshot_schema'],
      ['{"v":1,"t":1797252106,"p":"bad"}', 'invalid_snapshot_schema'],
      ['{"v":1,"t":1797252106,"p":[{"i":"","d":"c","n":"Claude","k":1}]}', 'invalid_snapshot_schema'],
      ['{"v":1,"t":1797252106,"p":[{"i":"claude","d":"z","n":"Claude","k":1}]}', 'invalid_snapshot_schema'],
      ['{"v":1,"t":1797252106,"p":[{"i":"claude","d":"c","n":"Claude","k":"bad"}]}', 'invalid_snapshot_schema'],
      ['{"v":1,"t":1e999}', 'invalid_snapshot_structure'],
      ['{"a":{"b":{"c":{"d":{"e":{"f":{"g":1}}}}}}}', 'invalid_snapshot_structure'],
    ];

    for (const [body, expectedError] of invalidCases) {
      const res = await handleUsageRequest(
        new Request('https://example.vercel.app/api/usage', {
          method: 'POST',
          headers: authHeader,
          body,
        }),
        { store, env: TEST_ENV },
      );
      assert.equal(res.status, 400, `body=${body}`);
      assert.deepEqual(await res.json(), { error: expectedError });
    }

    // Attempting to inject fake rx/age must be overwritten by server
    const spoofRes = await handleUsageRequest(
      new Request('https://example.vercel.app/api/usage', {
        method: 'POST',
        headers: authHeader,
        body: JSON.stringify({ v: 1, t: 1797252106, rx: 1, age: 999999 }),
      }),
      { store, env: TEST_ENV, nowSec: () => 5000 },
    );
    assert.equal(spoofRes.status, 200);

    const getRes = await handleUsageRequest(
      new Request(`https://example.vercel.app/api/usage?t=${TEST_ENV.READ_TOKEN}`),
      { store, env: TEST_ENV, nowSec: () => 5005 },
    );
    assert.deepEqual(await getRes.json(), { v: 1, t: 1797252106, rx: 5000, age: 5 });

    // A rejected body must not overwrite the snapshot that is already stored
    const rejected = await handleUsageRequest(
      new Request('https://example.vercel.app/api/usage', {
        method: 'POST',
        headers: authHeader,
        body: '{}',
      }),
      { store, env: TEST_ENV, nowSec: () => 6000 },
    );
    assert.equal(rejected.status, 400);
    const stillThere = await handleUsageRequest(
      new Request(`https://example.vercel.app/api/usage?t=${TEST_ENV.READ_TOKEN}`),
      { store, env: TEST_ENV, nowSec: () => 6001 },
    );
    assert.deepEqual(await stillThere.json(), { v: 1, t: 1797252106, rx: 5000, age: 1001 });
  });

  it('fails closed when server secrets are missing or storage fails', async () => {
    const store = createMemoryStore();

    const noPushEnv = await handleUsageRequest(
      new Request('https://example.vercel.app/api/usage', {
        method: 'POST',
        headers: { authorization: 'Bearer anything' },
        body: '{"v":1}',
      }),
      { store, env: { READ_TOKEN: 'abc' } },
    );
    assert.equal(noPushEnv.status, 500);

    const noReadEnv = await handleUsageRequest(
      new Request('https://example.vercel.app/api/usage?t=anything'),
      { store, env: { PUSH_SECRET: 'abc' } },
    );
    assert.equal(noReadEnv.status, 500);

    const brokenStore: UsageStore = {
      async get() {
        throw new Error('redis down');
      },
      async set() {
        throw new Error('redis down');
      },
    };
    const storeErr = await handleUsageRequest(
      new Request(`https://example.vercel.app/api/usage?t=${TEST_ENV.READ_TOKEN}`),
      { store: brokenStore, env: TEST_ENV },
    );
    assert.equal(storeErr.status, 500);
    assert.deepEqual(await storeErr.json(), { error: 'storage_error' });
  });

  it('returns JSON 405 + Allow for unsupported HTTP methods', async () => {
    const store = createMemoryStore();
    for (const method of ['DELETE', 'PATCH', 'OPTIONS']) {
      const res = await handleUsageRequest(
        new Request('https://example.vercel.app/api/usage', { method }),
        { store, env: TEST_ENV },
      );
      assert.equal(res.status, 405, method);
      assert.equal(res.headers.get('allow'), 'GET, POST, PUT', method);
      assert.equal(res.headers.get('content-type'), 'application/json', method);
      assert.deepEqual(await res.json(), { error: 'method_not_allowed' }, method);
    }
  });

  it('api/usage.ts and api/diag.ts export PATCH/DELETE so Vercel routes them to the JSON 405', async () => {
    const usage = await import('../api/usage.ts');
    const diag = await import('../api/diag.ts');
    for (const [name, mod, allow] of [
      ['usage', usage, 'GET, POST, PUT'],
      ['diag', diag, 'GET'],
    ] as const) {
      for (const method of ['PATCH', 'DELETE'] as const) {
        assert.equal(typeof mod[method], 'function', `${name} exports ${method}`);
        const res = await mod[method](
          new Request(`https://example.vercel.app/api/${name}`, { method }),
        );
        assert.equal(res.status, 405, `${name} ${method}`);
        assert.equal(res.headers.get('allow'), allow, `${name} ${method}`);
        assert.deepEqual(await res.json(), { error: 'method_not_allowed' });
      }
    }
  });

  it('prefers the Authorization: Bearer header over X-Read-Token and ?t= (query kept only for compatibility)', async () => {
    const store = createMemoryStore({ data: SAMPLE_SNAPSHOT, rx: 1797252109 });
    const url = 'https://example.vercel.app/api/usage';
    const get = (headers: Record<string, string>, query = '') =>
      handleUsageRequest(new Request(`${url}${query}`, { headers }), {
        store,
        env: TEST_ENV,
        nowSec: () => 1797252110,
      });

    // Bearer wins even if the other carriers hold a wrong token
    assert.equal(
      (await get({ authorization: `Bearer ${TEST_ENV.READ_TOKEN}`, 'x-read-token': 'nope' }, '?t=nope')).status,
      200,
    );
    // ...and a wrong Bearer is not rescued by a correct query token
    assert.equal(
      (await get({ authorization: 'Bearer nope' }, `?t=${TEST_ENV.READ_TOKEN}`)).status,
      401,
    );
    assert.equal(
      (await get({ authorization: 'Bearer nope', 'x-read-token': TEST_ENV.READ_TOKEN })).status,
      401,
    );
    // X-Read-Token beats ?t=
    assert.equal(
      (await get({ 'x-read-token': TEST_ENV.READ_TOKEN }, '?t=nope')).status,
      200,
    );
    assert.equal(
      (await get({ 'x-read-token': 'nope' }, `?t=${TEST_ENV.READ_TOKEN}`)).status,
      401,
    );
    // Query token still works on its own (compat)
    assert.equal((await get({}, `?t=${TEST_ENV.READ_TOKEN}`)).status, 200);
    assert.equal((await get({})).status, 401);
  });

  it('works end-to-end over a local HTTP server', async () => {
    const store = createMemoryStore();
    const server = createServer(async (req, res) => {
      const origin = `http://127.0.0.1:${(server.address() as { port: number }).port}`;
      const chunks: Buffer[] = [];
      for await (const chunk of req) chunks.push(Buffer.from(chunk));
      const body = chunks.length > 0 ? Buffer.concat(chunks) : undefined;
      const webReq = new Request(`${origin}${req.url ?? '/'}`, {
        method: req.method,
        headers: req.headers as Record<string, string>,
        body: req.method === 'GET' || req.method === 'HEAD' ? undefined : body,
      });
      const webRes = await handleUsageRequest(webReq, { store, env: TEST_ENV });
      res.writeHead(webRes.status, Object.fromEntries(webRes.headers.entries()));
      res.end(Buffer.from(await webRes.arrayBuffer()));
    });

    await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
    const port = (server.address() as { port: number }).port;
    const baseUrl = `http://127.0.0.1:${port}/api/usage`;

    try {
      const pushRes = await fetch(baseUrl, {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          authorization: `Bearer ${TEST_ENV.PUSH_SECRET}`,
        },
        body: JSON.stringify(SAMPLE_SNAPSHOT),
      });
      assert.equal(pushRes.status, 200);

      const readRes = await fetch(`${baseUrl}?t=${TEST_ENV.READ_TOKEN}`);
      assert.equal(readRes.status, 200);
      const data = await readRes.json();
      assert.equal(data.v, 1);
      assert.equal(data.c.r, 1);
      assert.equal(typeof data.rx, 'number');
      assert.equal(typeof data.age, 'number');
      assert.ok(data.age >= 0 && data.age <= 5);
    } finally {
      await new Promise<void>((resolve) => server.close(() => resolve()));
    }
  });
});
