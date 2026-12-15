import { handleUsageRequest } from '../lib/handler.ts';

export async function GET(request: Request): Promise<Response> {
  return handleUsageRequest(request);
}

export async function POST(request: Request): Promise<Response> {
  return handleUsageRequest(request);
}

export async function PUT(request: Request): Promise<Response> {
  return handleUsageRequest(request);
}

// Other methods are routed to the handler so they get a proper JSON 405 + Allow
// (same as api/diag.ts) instead of the platform's plain-text 405.
export async function PATCH(request: Request): Promise<Response> {
  return handleUsageRequest(request);
}

export async function DELETE(request: Request): Promise<Response> {
  return handleUsageRequest(request);
}
