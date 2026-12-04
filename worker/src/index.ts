import { z } from 'zod';
import { ApiError, monthWindow, type Env, type Quota } from './types';
import { digest, equalSecret, MAX_BODY_BYTES, readBounded, withTimeout } from './http';
import { nlRequest, nlResult, visionResult, groundItem, confirmOperations } from './schemas';
import { parseVision } from './input';
import { generateValidated, type AIProvider } from './providers';
import { DurableQuotaService, type QuotaService } from './quota';
import { RemoteAppleVerifier, type AppleVerifier } from './verification';
export { QuotaCoordinator } from './quota';

interface Dependencies {
  verifier?: AppleVerifier;
  quota?: QuotaService;
  providers?: AIProvider[];
  now?: () => Date;
}
export function createApp(dependencies: Dependencies = {}) {
  return { async fetch(request: Request, env: Env): Promise<Response> {
    const now = (dependencies.now ?? (() => new Date()))();
    const requestId = crypto.randomUUID();
    let quota: Quota = { remaining: 0, limit: 0, reset: monthWindow(now).reset };
    const respond = (body: unknown, status = 200, retryAfter?: number) => {
      const headers = new Headers({ 'Content-Type': 'application/json', 'Cache-Control': 'no-store',
        'X-Content-Type-Options': 'nosniff', 'X-Request-ID': requestId,
        'X-Quota-Remaining': String(quota.remaining), 'X-Quota-Limit': String(quota.limit), 'X-Quota-Reset': quota.reset });
      if (retryAfter) headers.set('Retry-After', String(retryAfter));
      return new Response(JSON.stringify(body), { status, headers });
    };
    try {
      const path = new URL(request.url).pathname;
      if (path === '/v1/health') {
        if (request.method !== 'GET') throw new ApiError(405, 'METHOD_NOT_ALLOWED', 'Use GET.');
        return respond({ status: 'ok', service: 'lifebar-worker', timestamp: now.toISOString() });
      }
      const endpoint = path === '/v1/vision/parse' ? 'vision' : path === '/v1/nl/parse' ? 'nl' : null;
      if (!endpoint) throw new ApiError(404, 'NOT_FOUND', 'Endpoint not found.');
      if (request.method !== 'POST') throw new ApiError(405, 'METHOD_NOT_ALLOWED', 'Use POST.');
      const secret = request.headers.get('X-App-Secret');
      if (!env.APP_SHARED_SECRET) throw new ApiError(503, 'AUTH_UNAVAILABLE', 'Authentication is not configured.');
      if (!secret || secret.length > 1024 || !(await equalSecret(secret, env.APP_SHARED_SECRET)))
        throw new ApiError(401, 'UNAUTHORIZED', 'Invalid app credentials.');
      if (request.headers.has('Content-Encoding') && request.headers.get('Content-Encoding') !== 'identity')
        throw new ApiError(415, 'UNSUPPORTED_MEDIA_TYPE', 'Compressed request bodies are not supported.');
      const service = dependencies.quota ?? new DurableQuotaService(env);
      // Trust only Cloudflare's edge-provided address, not X-Forwarded-For.
      await service.checkIP(request.headers.get('CF-Connecting-IP') ?? 'local');
      const max = endpoint === 'vision' ? MAX_BODY_BYTES : 128 * 1024;
      const length = request.headers.get('Content-Length');
      if (length !== null && (!/^\d+$/.test(length) || Number(length) > max))
        throw new ApiError(413, 'PAYLOAD_TOO_LARGE', 'Payload exceeds the size limit.');
      const bytes = await withTimeout(signal => readBounded(request.body, max, signal), 5000, new ApiError(408, 'REQUEST_TIMEOUT', 'Request upload timed out.'));
      const deviceId = z.string().uuid().parse(request.headers.get('X-Device-ID'));
      const assertion = request.headers.get('X-App-Attest');
      if (!assertion || assertion.length > 16000) throw new ApiError(401, 'ATTESTATION_REQUIRED', 'App Attest assertion is required.');
      const entitlement = request.headers.get('X-StoreKit-Entitlement');
      if (entitlement && entitlement.length > 20000) throw new ApiError(400, 'INVALID_REQUEST', 'Entitlement is too large.');
      const identity = await (dependencies.verifier ?? new RemoteAppleVerifier(env)).verify({ deviceId,
        bodyHash: await digest(bytes), path, method: request.method, now, assertion, entitlement });
      if (identity.deviceId !== deviceId || !['free', 'pro'].includes(identity.tier))
        throw new ApiError(401, 'ATTESTATION_FAILED', 'Device verification failed.');
      quota = await service.peek(identity, endpoint);
      const contentType = request.headers.get('Content-Type') ?? '';
      if (endpoint === 'vision') {
        const parsed = await parseVision(bytes, contentType);
        quota = await service.reserve(identity, endpoint);
        const { imageBase64, mimeType, ...context } = parsed;
        const result = await generateValidated({ endpoint, context, image: { imageBase64, mimeType } }, visionResult, env, dependencies.providers);
        const items = result.data.items.filter(row => row.lineType === 'product' &&
          !/^(tax|sales tax|vat|discount|subtotal|total|change|payment)$/i.test(row.item.name))
          .map(row => groundItem(row.item, parsed.localOcrHint));
        return respond({ data: { documentType: result.data.documentType, items },
          meta: { providerUsed: result.providerUsed, requestId } });
      }
      if (!contentType.startsWith('application/json')) throw new ApiError(415, 'UNSUPPORTED_MEDIA_TYPE', 'Use application/json.');
      const parsed = nlRequest.parse(JSON.parse(new TextDecoder().decode(bytes)));
      quota = await service.reserve(identity, endpoint);
      const result = await generateValidated({ endpoint, context: parsed }, nlResult, env, dependencies.providers);
      return respond({ data: confirmOperations(result.data, parsed), meta: { providerUsed: result.providerUsed, requestId } });
    } catch (error) {
      let api: ApiError;
      if (error instanceof ApiError) api = error;
      else if (error instanceof z.ZodError || error instanceof SyntaxError || error instanceof TypeError)
        api = new ApiError(400, 'INVALID_REQUEST', 'Request body or metadata is invalid.');
      else api = new ApiError(500, 'INTERNAL_ERROR', 'Request could not be completed.');
      if (api.quota) quota = api.quota;
      return respond({ error: { code: api.code, message: api.message, requestId } }, api.status, api.retryAfter);
    }
  } };
}
export default createApp();
