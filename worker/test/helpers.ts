import { QuotaCoordinator } from '../src/quota';
import type { Env, Tier } from '../src/types';
import { createApp } from '../src/index';
import type { ParsedItem } from '../src/schemas';
import type { AppleVerifier } from '../src/verification';

export const device = '00000000-0000-4000-8000-000000000001';
export const other = '00000000-0000-4000-8000-000000000002';
export const imageBase64 = btoa('\x89PNG\r\n\x1a\n');
export const item: ParsedItem = {
  name: 'Milk', quantity: 1, category: 'food', storageLocation: 'Fridge', priceUSD: null,
  cycleDays: null, dateSource: 'none', expiryDate: null, purchaseDate: null,
  dateEvidence: null, uncertainFields: [], needsReview: false,
};
export const vision = { documentType: 'products', items: [{ lineType: 'product', item }] };
export const nl = { operations: [{ operation: 'Query', query: 'What is due?', requiresConfirmation: false, clarification: null }],
  requiresConfirmation: false, clarification: null };
export function gemini(value: unknown) { return Response.json({ candidates: [{ content: { parts: [{ text: typeof value === 'string' ? value : JSON.stringify(value) }] } }] }); }
export function openai(value: unknown) { return Response.json({ choices: [{ message: { content: typeof value === 'string' ? value : JSON.stringify(value) } }] }); }

export function harness(tier: Tier = 'free', verifier?: AppleVerifier) {
  const kv = new Map<string, string>();
  const instances = new Map<string, QuotaCoordinator>();
  const storageMaps = new Map<string, Map<string, unknown>>();
  const env = {
    APP_SHARED_SECRET: 'test-secret', GEMINI_API_KEY: 'gemini-key', OPENAI_API_KEY: 'openai-key',
    QUOTA_KV: { get: async (key: string) => kv.get(key) ?? null,
      put: async (key: string, value: string) => { kv.set(key, value); } } as unknown as KVNamespace,
  } as Env;
  env.QUOTA_COORDINATOR = {
    idFromName: (name: string) => ({ toString: () => name }),
    get: (id: DurableObjectId) => {
      const name = id.toString();
      let coordinator = instances.get(name);
      if (!coordinator) {
        const map = new Map<string, unknown>(); storageMaps.set(name, map);
        let queue = Promise.resolve();
        const state = {
          blockConcurrencyWhile: <T>(callback: () => Promise<T>) => {
            const next = queue.then(callback);
            queue = next.then(() => undefined, () => undefined);
            return next;
          },
          storage: { get: async (key: string) => structuredClone(map.get(key)),
            put: async (key: string, value: unknown) => { map.set(key, structuredClone(value)); },
            delete: async (key: string) => map.delete(key),
            setAlarm: async () => {}, deleteAll: async () => { map.clear(); } },
        } as unknown as DurableObjectState;
        coordinator = new QuotaCoordinator(state, env); instances.set(name, coordinator);
      }
      return { fetch: (input: RequestInfo | URL, init?: RequestInit) => coordinator.fetch(new Request(input, init)) };
    },
  } as unknown as DurableObjectNamespace;
  const app = createApp({ verifier: verifier ?? { verify: async context => ({ deviceId: context.deviceId, tier }) } });
  return { env, app, kv, storageMaps, instances };
}
export function request(endpoint: 'vision' | 'nl' = 'vision', body: unknown = endpoint === 'vision'
  ? { imageBase64, mimeType: 'image/png' } : { text: 'What is due?' }, headers: Record<string, string> = {}) {
  return new Request(`https://worker.test/v1/${endpoint}/parse`, { method: 'POST', headers: {
    'Content-Type': 'application/json', 'X-App-Secret': 'test-secret', 'X-Device-ID': device,
    'X-App-Attest': 'test-assertion', 'CF-Connecting-IP': '192.0.2.1', ...headers,
  }, body: JSON.stringify(body) });
}
