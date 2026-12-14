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
