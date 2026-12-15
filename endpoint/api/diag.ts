import { handleDiagRequest } from '../lib/handler.ts';

export async function GET(request: Request): Promise<Response> {
  return handleDiagRequest(request);
}

// Other methods are routed to the handler so they get a proper 405 + Allow.
export async function POST(request: Request): Promise<Response> {
  return handleDiagRequest(request);
}

export async function PUT(request: Request): Promise<Response> {
  return handleDiagRequest(request);
}

export async function PATCH(request: Request): Promise<Response> {
  return handleDiagRequest(request);
}

export async function DELETE(request: Request): Promise<Response> {
  return handleDiagRequest(request);
}
