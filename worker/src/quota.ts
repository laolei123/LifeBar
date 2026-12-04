import { z } from 'zod';
import { ApiError, LIMITS, monthWindow, type Endpoint, type Env, type Identity, type Quota } from './types';
import { digest } from './http';

const actionSchema = z.discriminatedUnion('action', [
  z.object({ action: z.literal('ip') }).strict(),
  z.object({ action: z.enum(['reserve', 'peek']), deviceHash: z.string().regex(/^[a-f0-9]{64}$/),
    tier: z.enum(['free', 'pro']), endpoint: z.enum(['vision', 'nl']) }).strict(),
]);
type Usage = { month: string; vision: number; nl: number };
type Mirror = { key: string; usage: Usage; expiration: number };
const usageSchema = z.object({ month: z.string().regex(/^\d{4}-\d{2}$/), vision: z.number().int().nonnegative(), nl: z.number().int().nonnegative() }).strict();

/** One DO per device serializes both monthly counters; separate per-IP DOs limit bursts.
 * KV is a TTL-backed usage mirror; storage is authoritative because KV has no CAS.
 */
export class QuotaCoordinator {
  constructor(private state: DurableObjectState, private env: Env) {}
  async fetch(request: Request): Promise<Response> {
    return this.state.blockConcurrencyWhile(async () => {
      let currentQuota: Quota | undefined;
      try {
        const action = actionSchema.parse(await request.json());
        const now = new Date();
        const { month, reset } = monthWindow(now);
        await this.state.storage.put('lastActive', Date.now());
        if (!await this.state.storage.get<Mirror[]>('pendingMirror'))
          await this.state.storage.setAlarm(Date.now() + 45 * 86400000);
        const burst = async (limit: number) => {
          const old = await this.state.storage.get<{ start: number; count: number }>('burst');
          const bucket = !old || Date.now() - old.start >= 60000 ? { start: Date.now(), count: 0 } : old;
          if (bucket.count >= limit) throw new ApiError(429, 'RATE_LIMITED', 'Too many requests.', undefined,
            Math.max(1, Math.ceil((bucket.start + 60000 - Date.now()) / 1000)));
          await this.state.storage.put('burst', { ...bucket, count: bucket.count + 1 });
        };
        if (action.action === 'ip') { await burst(30); return Response.json({ ok: true }); }
        const key = `quota:v1:${action.deviceHash}:${month}`;
        const stored = await this.state.storage.get<Usage>('usage');
        let usage: Usage;
        if (!stored || stored.month !== month) {
          const mirror = await this.env.QUOTA_KV.get(key);
          usage = mirror === null ? { month, vision: 0, nl: 0 } : usageSchema.parse(JSON.parse(mirror));
          if (usage.month !== month) throw new Error('Invalid quota month');
        }
        else { usage = stored; }
        const limit = LIMITS[action.tier][action.endpoint];
        const quota = (): Quota => ({ limit, remaining: Math.max(0, limit - usage[action.endpoint]), reset });
        currentQuota = quota();
        if (action.action === 'reserve') {
          if (usage[action.endpoint] >= limit) throw new ApiError(429, 'QUOTA_EXCEEDED', 'Monthly parse quota exceeded.', quota(),
            Math.max(1, Math.ceil((new Date(reset).getTime() - Date.now()) / 1000)));
          try { await burst(10); } catch (error) {
            if (error instanceof ApiError) error.quota = quota();
            throw error;
          }
          usage = { ...usage, [action.endpoint]: usage[action.endpoint] + 1 };
          await this.state.storage.put('usage', usage);
          currentQuota = quota();
          // Keep unflushed previous-month checkpoints as well as the current one.
          const prior = await this.state.storage.get<Mirror[]>('pendingMirror') ?? [];
          const pending = prior.filter(entry => entry.key !== key);
          pending.push({ key, usage, expiration: Math.floor(new Date(reset).getTime() / 1000) + 7 * 86400 });
          await this.state.storage.put('pendingMirror', pending);
          await this.state.storage.setAlarm(Date.now() + 1100);
          const lastMirror = await this.state.storage.get<number>('lastMirror') ?? 0;
          if (Date.now() - lastMirror >= 1100) await this.flushMirror();
        }
        return Response.json({ quota: quota() });
      } catch (error) {
        const api = error instanceof ApiError ? error : new ApiError(503, 'QUOTA_UNAVAILABLE', 'Quota service is unavailable.');
        api.quota ??= currentQuota;
        return Response.json({ error: { code: api.code, message: api.message }, quota: api.quota, retryAfter: api.retryAfter }, { status: api.status });
      }
    });
  }
  private async flushMirror() {
    const pending = await this.state.storage.get<Mirror[]>('pendingMirror');
    if (!pending) return;
    for (const entry of pending) {
      if (entry.expiration > Date.now() / 1000)
        await this.env.QUOTA_KV.put(entry.key, JSON.stringify(entry.usage), { expiration: entry.expiration });
    }
    await this.state.storage.put('lastMirror', Date.now());
    await this.state.storage.delete('pendingMirror');
  }
  async alarm() {
    return this.state.blockConcurrencyWhile(async () => {
      try { await this.flushMirror(); }
      catch { await this.state.storage.setAlarm(Date.now() + 5000); return; }
      const lastActive = await this.state.storage.get<number>('lastActive') ?? 0;
      if (Date.now() - lastActive >= 45 * 86400000) await this.state.storage.deleteAll();
      else await this.state.storage.setAlarm(lastActive + 45 * 86400000);
    });
  }
}
export interface QuotaService {
  checkIP(ip: string): Promise<void>;
  peek(identity: Identity, endpoint: Endpoint): Promise<Quota>;
  reserve(identity: Identity, endpoint: Endpoint): Promise<Quota>;
}
export class DurableQuotaService implements QuotaService {
  constructor(private env: Env) {}
  private async call(name: string, action: unknown): Promise<Quota> {
    try {
      const stub = this.env.QUOTA_COORDINATOR.get(this.env.QUOTA_COORDINATOR.idFromName(name));
      const response = await stub.fetch('https://quota.internal/', { method: 'POST', body: JSON.stringify(action) });
      const data = await response.json() as { quota: Quota; error?: { code: string; message: string }; retryAfter?: number };
      if (!response.ok) throw new ApiError(response.status, data.error?.code ?? 'QUOTA_UNAVAILABLE',
        data.error?.message ?? 'Quota service unavailable.', data.quota, data.retryAfter);
      return data.quota;
    } catch (error) {
      if (error instanceof ApiError) throw error;
      throw new ApiError(503, 'QUOTA_UNAVAILABLE', 'Quota service unavailable.');
    }
  }
  async checkIP(ip: string) { await this.call(`ip:${await digest(ip)}`, { action: 'ip' }); }
  async peek(identity: Identity, endpoint: Endpoint) { return this.device('peek', identity, endpoint); }
  async reserve(identity: Identity, endpoint: Endpoint) { return this.device('reserve', identity, endpoint); }
  private async device(action: 'peek' | 'reserve', identity: Identity, endpoint: Endpoint) {
    const deviceHash = await digest(identity.deviceId);
    return this.call(`device:${deviceHash}`, { action, deviceHash, tier: identity.tier, endpoint });
  }
}
