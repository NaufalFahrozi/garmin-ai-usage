import {
  extractBearerToken,
  extractReadToken,
  timingSafeTokenEqual,
} from './auth.ts';
import { getDefaultStore, type UsageStore } from './store.ts';
import {
  MAX_BODY_BYTES,
  parseSnapshotJson,
  readBoundedBody,
} from './validate.ts';

export interface HandlerDeps {
  store?: UsageStore;
  env?: Record<string, string | undefined>;
  nowSec?: () => number;
}

const BASE_HEADERS = {
  'content-type': 'application/json',
  'cache-control': 'no-store',
  'x-content-type-options': 'nosniff',
};

function jsonResponse(
  payload: Record<string, unknown>,
  status: number,
  extraHeaders?: Record<string, string>,
): Response {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { ...BASE_HEADERS, ...extraHeaders },
  });
}

function defaultNowSec(): number {
  return Math.floor(Date.now() / 1000);
}

async function handleGet(
  request: Request,
  deps: Required<Pick<HandlerDeps, 'env' | 'nowSec'>> & { store?: UsageStore },
): Promise<Response> {
  const expectedToken = deps.env.READ_TOKEN?.trim();
  if (!expectedToken) {
    console.error('[api/usage] READ_TOKEN is not configured');
    return jsonResponse({ error: 'server_misconfigured' }, 500);
  }

  const providedToken = extractReadToken(request);
  if (!timingSafeTokenEqual(providedToken, expectedToken)) {
    return jsonResponse({ error: 'unauthorized' }, 401);
  }

  let record;
  try {
    const store = deps.store ?? getDefaultStore();
    record = await store.get();
  } catch (err) {
    console.error(
      '[api/usage] failed to read snapshot:',
      err instanceof Error ? err.message : 'unknown error',
    );
    return jsonResponse({ error: 'storage_error' }, 500);
  }

  if (!record) {
    return jsonResponse({ error: 'no_snapshot' }, 404);
  }

  const now = deps.nowSec();
  const age = Math.max(0, now - record.rx);

  return jsonResponse(
    {
      ...record.data,
      rx: record.rx,
      age,
    },
    200,
    { 'x-snapshot-age': String(age) },
  );
}

async function handleWrite(
  request: Request,
  deps: Required<Pick<HandlerDeps, 'env' | 'nowSec'>> & { store?: UsageStore },
): Promise<Response> {
  const expectedSecret = deps.env.PUSH_SECRET?.trim();
  if (!expectedSecret) {
    console.error('[api/usage] PUSH_SECRET is not configured');
    return jsonResponse({ error: 'server_misconfigured' }, 500);
  }

  const providedSecret = extractBearerToken(
    request.headers.get('authorization'),
  );
  if (!timingSafeTokenEqual(providedSecret, expectedSecret)) {
    return jsonResponse({ error: 'unauthorized' }, 401);
  }

  const body = await readBoundedBody(request, MAX_BODY_BYTES);
  if (!body.ok) {
    const errPayload: Record<string, unknown> = { error: body.error };
    if (body.maxBytes !== undefined) errPayload.maxBytes = body.maxBytes;
    return jsonResponse(errPayload, body.status);
  }

  const parsed = parseSnapshotJson(body.text);
  if (!parsed.ok) {
    return jsonResponse({ error: parsed.error }, parsed.status);
  }

  const rx = deps.nowSec();
  try {
    const store = deps.store ?? getDefaultStore();
    await store.set({ data: parsed.data, rx });
  } catch (err) {
    console.error(
      '[api/usage] failed to store snapshot:',
      err instanceof Error ? err.message : 'unknown error',
    );
    return jsonResponse({ error: 'storage_error' }, 500);
  }

  return jsonResponse({ ok: true, bytes: body.bytes, rx }, 200);
}

export async function handleUsageRequest(
  request: Request,
  deps: HandlerDeps = {},
): Promise<Response> {
  const resolved = {
    store: deps.store,
    env: deps.env ?? process.env,
    nowSec: deps.nowSec ?? defaultNowSec,
  };

  switch (request.method.toUpperCase()) {
    case 'GET':
      return handleGet(request, resolved);
    case 'POST':
    case 'PUT':
      return handleWrite(request, resolved);
    default:
      return jsonResponse({ error: 'method_not_allowed' }, 405, {
        allow: 'GET, POST, PUT',
      });
  }
}
