import { createHash, timingSafeEqual } from 'node:crypto';

function sha256(value: string): Buffer {
  return createHash('sha256').update(value, 'utf8').digest();
}

/**
 * Constant-time token comparison. Hashing both inputs to 32 bytes avoids
 * leaking token length via timingSafeEqual's equal-length requirement.
 */
export function timingSafeTokenEqual(
  provided: string | null | undefined,
  expected: string | null | undefined,
): boolean {
  if (!provided || !expected) return false;
  return timingSafeEqual(sha256(provided), sha256(expected));
}

export function extractBearerToken(headerValue: string | null): string | null {
  if (!headerValue) return null;
  const match = /^Bearer\s+(\S+)$/i.exec(headerValue.trim());
  return match?.[1] ?? null;
}

/**
 * Extracts READ_TOKEN from (in priority order):
 * 1. Query string `?t=<token>` (simplest for Garmin Connect IQ makeWebRequest)
 * 2. Header `Authorization: Bearer <token>`
 * 3. Header `X-Read-Token: <token>`
 */
export function extractReadToken(request: Request): string | null {
  try {
    const url = new URL(request.url);
    const queryToken = url.searchParams.get('t')?.trim();
    if (queryToken) return queryToken;
  } catch {
    // Ignore malformed URL; fall back to headers.
  }

  const bearer = extractBearerToken(request.headers.get('authorization'));
  if (bearer) return bearer;

  const headerToken = request.headers.get('x-read-token')?.trim();
  if (headerToken) return headerToken;

  return null;
}
