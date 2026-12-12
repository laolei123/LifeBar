import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../src/index';
import { ApiError } from '../src/types';
import { MAX_BODY_BYTES } from '../src/http';
import { device, other, gemini, harness, imageBase64, item, nl, openai, request, vision } from './helpers';

beforeEach(() => { vi.stubGlobal('fetch', vi.fn(async () => gemini(vision))); });
afterEach(() => { vi.unstubAllGlobals(); vi.useRealTimers(); });

describe('API and input boundaries', () => {
  it('health is unauthenticated with quota headers and UTC timestamp', async () => {
    const h = harness();
    const response = await h.app.fetch(new Request('https://worker.test/v1/health'), h.env);
    expect(await response.json()).toMatchObject({ status: 'ok', service: 'lifebar-worker' });
    expect(response.headers.get('X-Quota-Limit')).toBe('0');
    expect(response.headers.get('X-Quota-Reset')).toMatch(/T00:00:00.000Z$/);
  });
  it.each([['/bad', 'GET', 404], ['/v1/vision/parse', 'GET', 405], ['/v1/health', 'POST', 405]])('routes %s %s', async (path, method, status) => {
    const h = harness();
    const response = await h.app.fetch(new Request(`https://worker.test${path}`, { method }), h.env);
    expect(response.status).toBe(status);
    expect(response.headers.has('X-Quota-Remaining')).toBe(true);
  });
  it('rejects secret, attestation and verifier failures without upstream calls', async () => {
    const h = harness();
    expect((await h.app.fetch(request('vision', undefined, { 'X-App-Secret': 'wrong' }), h.env)).status).toBe(401);
    expect((await h.app.fetch(request('vision', undefined, { 'X-App-Attest': '' }), h.env)).status).toBe(401);
    const rejected = harness('free', { verify: async () => { throw new ApiError(401, 'ATTESTATION_FAILED', 'Rejected'); } });
    expect((await rejected.app.fetch(request(), rejected.env)).status).toBe(401);
    expect(fetch).not.toHaveBeenCalled();
  });
  it('fails closed without a production Apple verifier', async () => {
    const h = harness();
    const response = await createApp().fetch(request(), h.env);
    expect(response.status).toBe(503);
    expect(await response.json()).toMatchObject({ error: { code: 'VERIFICATION_UNAVAILABLE' } });
  });
  it('does not trust a client Pro tier header', async () => {
    const h = harness();
    const response = await h.app.fetch(request('vision', undefined, { 'X-Tier': 'pro' }), h.env);
    expect(response.status).toBe(200);
    expect(response.headers.get('X-Quota-Limit')).toBe('5');
  });
  it('returns validated vision rows and provider metadata', async () => {
    const h = harness();
    const response = await h.app.fetch(request(), h.env);
    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({ data: { items: [item] }, meta: { providerUsed: 'gemini' } });
    expect(response.headers.get('X-Quota-Remaining')).toBe('4');
    expect([...h.kv.keys()][0]).toMatch(/^quota:v1:[a-f0-9]{64}:\d{4}-\d{2}$/);
  });
  it.each(['tax', 'discount', 'subtotal', 'total', 'other'])('excludes %s rows', async lineType => {
    vi.mocked(fetch).mockResolvedValue(gemini({ ...vision, items: [...vision.items, { lineType, item: { ...item, name: 'Excluded' } }] }));
    const h = harness();
    const response = await h.app.fetch(request(), h.env);
    expect((await response.json() as { data: { items: unknown[] } }).data.items).toHaveLength(1);
  });
  it('never retains an uncorroborated printed expiry', async () => {
    vi.mocked(fetch).mockResolvedValue(gemini({ ...vision, items: [{ lineType: 'product', item: {
      ...item, dateSource: 'printed_expiry', expiryDate: '2027-01-31', dateEvidence: 'EXP 2027-01-31',
    } }] }));
    const h = harness();
    const response = await h.app.fetch(request(), h.env);
    expect(await response.json()).toMatchObject({ data: { items: [{ dateSource: 'none', expiryDate: null, needsReview: true }] } });
  });
  it('retains OCR-corroborated ISO expiry as a review candidate', async () => {
    vi.mocked(fetch).mockResolvedValue(gemini({ ...vision, items: [{ lineType: 'product', item: {
      ...item, dateSource: 'printed_expiry', expiryDate: '2027-01-31', dateEvidence: 'EXP 2027-01-31',
    } }] }));
    const h = harness();
    const response = await h.app.fetch(request('vision', { imageBase64, mimeType: 'image/png', localOcrHint: 'Milk EXP 2027-01-31' }), h.env);
    expect(await response.json()).toMatchObject({ data: { items: [{ dateSource: 'printed_expiry', expiryDate: '2027-01-31', needsReview: true }] } });
  });
  it.each([
    { imageBase64: 'not base64', mimeType: 'image/png' },
    { imageBase64, mimeType: 'image/jpeg' },
    { imageBase64, mimeType: 'image/png', timezone: 'Mars/Olympus' },
    { imageBase64, mimeType: 'image/png', extra: 'unexpected' },
  ])('rejects malformed input before consuming monthly quota', async body => {
    const h = harness();
    const response = await h.app.fetch(request('vision', body), h.env);
    expect(response.status).toBe(400);
    expect(response.headers.get('X-Quota-Remaining')).toBe('5');
    expect(h.kv.size).toBe(0);
    expect(fetch).not.toHaveBeenCalled();
  });
  it('rejects oversized body with and without Content-Length', async () => {
    const h = harness();
    const oversized = 'x'.repeat(MAX_BODY_BYTES + 1);
    for (const extra of [{} as Record<string, string>, { 'Content-Length': String(oversized.length) }]) {
      const req = new Request('https://worker.test/v1/vision/parse', { method: 'POST',
        headers: { 'X-App-Secret': 'test-secret', ...extra }, body: oversized });
      expect((await h.app.fetch(req, h.env)).status).toBe(413);
    }
    expect(fetch).not.toHaveBeenCalled();
  });
  it('accepts multipart image and rejects duplicate metadata', async () => {
    const h = harness();
    for (const duplicate of [false, true]) {
      const form = new FormData();
      form.append('image', new Blob([new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10])], { type: 'image/png' }), 'test.png');
      form.append('timezone', 'UTC');
      if (duplicate) form.append('timezone', 'UTC');
      const req = new Request('https://worker.test/v1/vision/parse', { method: 'POST', headers: {
        'X-App-Secret': 'test-secret', 'X-Device-ID': device, 'X-App-Attest': 'assertion' }, body: form });
      expect((await h.app.fetch(req, h.env)).status).toBe(duplicate ? 400 : 200);
    }
  });
});

describe('provider HTTP failover', () => {
  it.each([500, 429])('falls back after primary HTTP %i and charges once', async status => {
    vi.mocked(fetch).mockResolvedValueOnce(new Response('upstream', { status })).mockResolvedValueOnce(openai(vision));
    const h = harness();
    const response = await h.app.fetch(request(), h.env);
    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({ meta: { providerUsed: 'openai' } });
    expect(response.headers.get('X-Quota-Remaining')).toBe('4');
    expect(fetch).toHaveBeenCalledTimes(2);
    expect(String(vi.mocked(fetch).mock.calls[0]?.[0])).toContain('gemini-3.5-flash-lite');
  });
  it.each(['not JSON', JSON.stringify({ unexpected: true }), JSON.stringify({ ...vision, items: [{ lineType: 'product', item: { ...item, dateSource: 'printed_expiry', expiryDate: null } }] })])('fails over on malformed or invalid output', async primary => {
    vi.mocked(fetch).mockResolvedValueOnce(gemini(primary)).mockResolvedValueOnce(openai(vision));
    const h = harness();
    const response = await h.app.fetch(request(), h.env);
    expect(await response.json()).toMatchObject({ meta: { providerUsed: 'openai' } });
  });
  it('falls back after a hanging primary HTTP request', async () => {
    vi.mocked(fetch).mockImplementationOnce((_url, init) => new Promise((_resolve, reject) => {
      init?.signal?.addEventListener('abort', () => reject(new Error('aborted')));
    })).mockResolvedValueOnce(openai(vision));
    const h = harness(); h.env.PROVIDER_TIMEOUT_MS = '10';
    const response = await h.app.fetch(request(), h.env);
    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({ meta: { providerUsed: 'openai' } });
  });
  it('returns a structured sanitized error when both providers fail', async () => {
    vi.mocked(fetch).mockImplementation(async () => new Response('private error with key', { status: 500 }));
    const h = harness();
    const response = await h.app.fetch(request(), h.env);
    expect(response.status).toBe(502);
    expect(await response.text()).not.toContain('private error');
    expect(response.headers.get('X-Quota-Remaining')).toBe('4');
  });
  it('does not retry nonretryable primary authentication errors', async () => {
    vi.mocked(fetch).mockResolvedValue(new Response('', { status: 401 }));
    const h = harness();
    expect((await h.app.fetch(request(), h.env)).status).toBe(502);
    expect(fetch).toHaveBeenCalledTimes(1);
  });
});

describe('NL operation plans', () => {
  it('maps all six operations including a multi-intent sentence', async () => {
    const confirmation = { requiresConfirmation: false, clarification: null };
    const target = { targetId: device, targetName: 'Milk', quantity: null, ...confirmation };
    const parsed = { operations: [
      { operation: 'Consume', ...target }, { operation: 'Discard', ...target },
      { operation: 'Update', ...target, changes: { storageLocation: 'Freezer', isFrozen: true } },
      { operation: 'Add', item: { ...item, name: 'Eggs', quantity: 2 }, ...confirmation },
      { operation: 'Reset', ...target }, { operation: 'Query', query: 'What remains?', ...confirmation },
    ], ...confirmation };
    vi.mocked(fetch).mockResolvedValue(gemini(parsed));
    const h = harness();
    const response = await h.app.fetch(request('nl', { text: 'Finished milk, threw away milk, moved milk to freezer, bought 2 eggs, reset milk, what remains?', inventory: [{ id: device, name: 'Milk' }] }), h.env);
    expect(response.status).toBe(200);
    expect((await response.json() as { data: typeof parsed }).data.operations.map(op => op.operation))
      .toEqual(['Consume', 'Discard', 'Update', 'Add', 'Reset', 'Query']);
    expect(response.headers.get('X-Quota-Limit')).toBe('10');
  });
  it.each(['ambiguous', 'unknown', 'bulk', 'partial'])('forces confirmation for %s targets', async reason => {
    const targetId = reason === 'unknown' ? other : device;
    vi.mocked(fetch).mockResolvedValue(gemini({ operations: [{ operation: 'Discard', targetId, targetName: 'Milk', quantity: reason === 'partial' ? 1 : null,
      requiresConfirmation: false, clarification: null }], requiresConfirmation: false, clarification: null }));
    const inventory = [{ id: device, name: 'Milk' }, ...(reason === 'ambiguous' ? [{ id: other, name: 'Milk' }] : [])];
    const h = harness();
    const response = await h.app.fetch(request('nl', { text: reason === 'bulk' ? 'Delete all milk' : 'Discard milk', inventory }), h.env);
    expect(await response.json()).toMatchObject({ data: { requiresConfirmation: true, operations: [{ requiresConfirmation: true }] } });
  });
  it('rejects unknown inventory fields and duplicate IDs', async () => {
    const h = harness();
    for (const inventory of [[{ id: device, name: 'Milk', tier: 'pro' }], [{ id: device, name: 'Milk' }, { id: device, name: 'Milk' }]]) {
      expect((await h.app.fetch(request('nl', { text: 'Milk?', inventory }), h.env)).status).toBe(400);
    }
    expect(fetch).not.toHaveBeenCalled();
  });
  it('supports an empty inventory query', async () => {
    vi.mocked(fetch).mockResolvedValue(gemini(nl));
    const h = harness();
    expect((await h.app.fetch(request('nl'), h.env)).status).toBe(200);
  });
});

describe('end-to-end defensive responses', () => {
  it('returns quota headers, retry timing and a structured monthly 429', async () => {
    const h = harness();
    for (let i = 0; i < 5; i++) expect((await h.app.fetch(request(), h.env)).status).toBe(200);
    const response = await h.app.fetch(request(), h.env);
    expect(response.status).toBe(429);
    expect(response.headers.get('X-Quota-Remaining')).toBe('0');
    expect(response.headers.get('X-Quota-Limit')).toBe('5');
    expect(Number(response.headers.get('Retry-After'))).toBeGreaterThan(0);
    expect(await response.json()).toMatchObject({ error: { code: 'QUOTA_EXCEEDED' } });
    expect(fetch).toHaveBeenCalledTimes(5);
  });
  it('requires confirmation even for a unique destructive match', async () => {
    vi.mocked(fetch).mockResolvedValue(gemini({ operations: [{ operation: 'Consume', targetId: device,
      targetName: 'Milk', quantity: null, requiresConfirmation: false, clarification: null }],
      requiresConfirmation: false, clarification: null }));
    const h = harness();
    const response = await h.app.fetch(request('nl', { text: 'Finished milk', inventory: [{ id: device, name: 'Milk' }] }), h.env);
    expect(await response.json()).toMatchObject({ data: { requiresConfirmation: true, operations: [{ targetId: device, requiresConfirmation: true }] } });
  });
  it('respects configurable provider models', async () => {
    vi.mocked(fetch).mockResolvedValueOnce(new Response('', { status: 429 })).mockResolvedValueOnce(openai(vision));
    const h = harness(); h.env.PRIMARY_MODEL = 'custom-gemini'; h.env.FALLBACK_MODEL = 'custom-openai';
    expect((await h.app.fetch(request(), h.env)).status).toBe(200);
    expect(String(vi.mocked(fetch).mock.calls[0]?.[0])).toContain('custom-gemini');
    expect(JSON.parse(String(vi.mocked(fetch).mock.calls[1]?.[1]?.body))).toMatchObject({ model: 'custom-openai' });
  });
  it('bounds both provider attempts, even if upstream ignores abort', async () => {
    vi.mocked(fetch).mockImplementation(() => new Promise(() => {}));
    const h = harness(); h.env.PROVIDER_TIMEOUT_MS = '5';
    const response = await h.app.fetch(request(), h.env);
    expect(response.status).toBe(502);
    expect(fetch).toHaveBeenCalledTimes(2);
  });
  it('rejects compressed request bodies', async () => {
    const h = harness();
    expect((await h.app.fetch(request('vision', undefined, { 'Content-Encoding': 'gzip' }), h.env)).status).toBe(415);
    expect(fetch).not.toHaveBeenCalled();
  });
});
it('server allowance endpoint reports verified Free quota without consuming an AI request or trusting client tier',async()=>{const h=harness('free');const response=await h.app.fetch(new Request('https://worker.test/v2/entitlements',{method:'POST',headers:{'Content-Type':'application/json','X-App-Secret':'test-secret','X-Device-ID':device,'X-App-Attest':'assertion','X-Tier':'pro'},body:'{}'}),h.env);expect(response.status).toBe(200);const body=await response.json() as any;expect(body.tier).toBe('free');expect(body.vision.remaining).toBe(body.vision.limit);expect(body.nl.remaining).toBe(body.nl.limit);});
