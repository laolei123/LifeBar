export interface Env {
  SHARED_LISTS?: DurableObjectNamespace;
  VOICE_PLANS?: DurableObjectNamespace;
  VOICE_PRIMARY_PROVIDER?: string;
  VOICE_GEMINI_MODEL?: string;
  VOICE_OPENAI_MODEL?: string;
  QUOTA_KV: KVNamespace;
  QUOTA_COORDINATOR: DurableObjectNamespace;
  GEMINI_API_KEY: string;
  OPENAI_API_KEY: string;
  APP_SHARED_SECRET: string;
  APPLE_VERIFIER_SECRET?: string;
  APPLE_VERIFIER_URL?: string;
  PRIMARY_MODEL?: string;
  FALLBACK_MODEL?: string;
  PROVIDER_TIMEOUT_MS?: string;
  AI_DEADLINE_MS?: string;
}
export type Endpoint = 'vision' | 'nl';
export type Tier = 'free' | 'pro';
export interface Identity { deviceId: string; tier: Tier }
export interface Quota { limit: number; remaining: number; reset: string }
export type Fetcher = typeof fetch;
export class ApiError extends Error {
  constructor(public status: number, public code: string, message: string, public quota?: Quota,
    public retryAfter?: number) { super(message); }
}
export const LIMITS = { free: { vision: 5, nl: 10 }, pro: { vision: 100, nl: 300 } } as const;
export function monthWindow(now: Date) {
  return { month: now.toISOString().slice(0, 7), reset: new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() + 1, 1)).toISOString() };
}
export function configInt(value: string | undefined, fallback: number, max: number) {
  const n = Number(value);
  return Number.isInteger(n) && n >= 1 ? Math.min(n, max) : fallback;
}
