import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { DurableQuotaService } from '../src/quota';
import { device, harness } from './helpers';
import { digest } from '../src/http';
import type { Endpoint, Tier } from '../src/types';
beforeEach(() => { vi.useFakeTimers(); vi.setSystemTime(new Date('2026-01-15T12:00:00Z')); });
afterEach(() => { vi.useRealTimers(); });

describe('monthly quota and serialized reservations', () => {
  it.each<[Tier, Endpoint, number]>([['free', 'vision', 5], ['free', 'nl', 10], ['pro', 'vision', 100], ['pro', 'nl', 300]])(
    '%s %s allows exactly %i per UTC month', async (tier, endpoint, limit) => {
      const h = harness(tier); const service = new DurableQuotaService(h.env);
      const identity = { deviceId: device, tier };
      expect(await service.peek(identity, endpoint)).toMatchObject({ limit, remaining: limit });
      for (let i = 0; i < limit; i++) {
        vi.advanceTimersByTime(61000);
        expect((await service.reserve(identity, endpoint)).remaining).toBe(limit - i - 1);
      }
      await expect(service.reserve(identity, endpoint)).rejects.toMatchObject({ status: 429, code: 'QUOTA_EXCEEDED', quota: { remaining: 0, limit } });
      expect((JSON.parse([...h.kv.values()][0] ?? '{}') as Record<string, number>)[endpoint]).toBe(limit);
    });
  it('shares Pro/free usage, keeps vision/NL independent and enforces downgrade', async () => {
    const service = new DurableQuotaService(harness().env);
    const identity = { deviceId: device, tier: 'pro' as const };
    for (let i = 0; i < 6; i++) await service.reserve(identity, 'vision');
    expect((await service.peek(identity, 'nl')).remaining).toBe(300);
    await expect(service.reserve({ ...identity, tier: 'free' }, 'vision')).rejects.toMatchObject({ code: 'QUOTA_EXCEEDED' });
  });
  it('rolls over by UTC month', async () => {
    vi.setSystemTime(new Date('2026-01-31T23:58:00Z'));
    const h = harness(); const service = new DurableQuotaService(h.env);
    const identity = { deviceId: device, tier: 'free' as const };
    for (let i = 0; i < 5; i++) await service.reserve(identity, 'vision');
    vi.setSystemTime(new Date('2026-02-01T00:00:00Z'));
    expect(await service.reserve(identity, 'vision')).toEqual({ limit: 5, remaining: 4, reset: '2026-03-01T00:00:00.000Z' });
    vi.advanceTimersByTime(1100);
    await h.instances.get(`device:${await digest(device)}`)?.alarm();
    expect(h.kv.size).toBe(2);
    expect(JSON.parse(h.kv.get(`quota:v1:${await digest(device)}:2026-01`) ?? '{}')).toMatchObject({ vision: 5 });
  });
  it('does not overspend quota under concurrent requests', async () => {
    const service = new DurableQuotaService(harness().env);
    const results = await Promise.allSettled(Array.from({ length: 20 }, () => service.reserve({ deviceId: device, tier: 'free' }, 'vision')));
    expect(results.filter(r => r.status === 'fulfilled')).toHaveLength(5);
    expect(results.filter(r => r.status === 'rejected')).toHaveLength(15);
  });
  it('recovers from KV if coordinator storage is recreated', async () => {
    const h = harness(); const service = new DurableQuotaService(h.env);
    const identity = { deviceId: device, tier: 'free' as const };
    await service.reserve(identity, 'vision');
    h.instances.delete(`device:${await digest(device)}`);
    expect((await service.reserve(identity, 'vision')).remaining).toBe(3);
  });
  it('fails closed on corrupt KV data and unavailable writes', async () => {
    const h = harness(); const service = new DurableQuotaService(h.env);
    const identity = { deviceId: device, tier: 'free' as const };
    const key = `quota:v1:${await digest(device)}:2026-01`;
    h.kv.set(key, 'corrupt');
    await expect(service.reserve(identity, 'vision')).rejects.toMatchObject({ status: 503 });
    h.kv.delete(key);
    vi.spyOn(h.env.QUOTA_KV, 'put').mockRejectedValueOnce(new Error('KV down'));
    await expect(service.reserve(identity, 'vision')).rejects.toMatchObject({ status: 503, quota: { remaining: 4 } });
    expect((await service.peek(identity, 'vision')).remaining).toBe(4);
  });
  it('isolates devices', async () => {
    const service = new DurableQuotaService(harness().env);
    await service.reserve({ deviceId: device, tier: 'free' }, 'vision');
    expect((await service.peek({ deviceId: '00000000-0000-4000-8000-000000000003', tier: 'free' }, 'vision')).remaining).toBe(5);
  });
});
describe('burst controls', () => {
  it('limits IPs to 30/minute and resets the window', async () => {
    const service = new DurableQuotaService(harness().env);
    for (let i = 0; i < 30; i++) await service.checkIP('192.0.2.1');
    await expect(service.checkIP('192.0.2.1')).rejects.toMatchObject({ status: 429, code: 'RATE_LIMITED', retryAfter: 60 });
    await expect(service.checkIP('192.0.2.2')).resolves.toBeUndefined();
    vi.advanceTimersByTime(60001);
    await expect(service.checkIP('192.0.2.1')).resolves.toBeUndefined();
  });
  it('limits verified devices to 10/minute without charging rejected bursts', async () => {
    const service = new DurableQuotaService(harness('pro').env);
    const identity = { deviceId: device, tier: 'pro' as const };
    for (let i = 0; i < 10; i++) await service.reserve(identity, 'vision');
    await expect(service.reserve(identity, 'vision')).rejects.toMatchObject({ code: 'RATE_LIMITED', quota: { remaining: 90 } });
    vi.advanceTimersByTime(60001);
    expect((await service.reserve(identity, 'vision')).remaining).toBe(89);
  });
});

describe('KV checkpoint batching and lifecycle', () => {
  it('coalesces rapid writes then flushes the latest usage through an alarm', async () => {
    const h = harness(); const service = new DurableQuotaService(h.env);
    const identity = { deviceId: device, tier: 'free' as const };
    const put = vi.spyOn(h.env.QUOTA_KV, 'put');
    for (let i = 0; i < 5; i++) await service.reserve(identity, 'vision');
    expect(put).toHaveBeenCalledTimes(1);
    expect((await service.peek(identity, 'vision')).remaining).toBe(0);
    vi.advanceTimersByTime(1100);
    await h.instances.get(`device:${await digest(device)}`)?.alarm();
    expect(put).toHaveBeenCalledTimes(2);
    expect(JSON.parse([...h.kv.values()][0] ?? '{}')).toMatchObject({ vision: 5 });
  });
  it('retains pending usage if background KV flush fails, then retries', async () => {
    const h = harness(); const service = new DurableQuotaService(h.env);
    const identity = { deviceId: device, tier: 'free' as const };
    await service.reserve(identity, 'vision');
    await service.reserve(identity, 'vision');
    const instance = h.instances.get(`device:${await digest(device)}`);
    vi.spyOn(h.env.QUOTA_KV, 'put').mockRejectedValueOnce(new Error('KV unavailable'));
    await instance?.alarm();
    expect((await service.peek(identity, 'vision')).remaining).toBe(3);
    vi.advanceTimersByTime(5000);
    await instance?.alarm();
    expect(JSON.parse([...h.kv.values()][0] ?? '{}')).toMatchObject({ vision: 2 });
  });
});
