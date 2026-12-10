import { describe, expect, it, vi } from 'vitest';
import { RemoteAppleVerifier, type VerificationContext } from '../src/verification';
import { device, other, harness } from './helpers';
import type { Fetcher } from '../src/types';
const context: VerificationContext = { deviceId: device, bodyHash: 'sha256', method: 'POST', path: '/v1/nl/parse',
  now: new Date('2026-12-04T00:00:00Z'), assertion: 'assertion', entitlement: 'signed-entitlement' };
describe('trusted Apple verification hook', () => {
  it.each([['pro', '2027-01-01T00:00:00Z', 'pro'], ['pro', '2025-01-01T00:00:00Z', 'free'], ['free', null, 'free']])('handles %s validUntil=%s as %s', async (tier, validUntil, expected) => {
    const http = vi.fn<Fetcher>(async () => Response.json({ deviceId: device, appId: 'com.leisir.lifebar', attested: true, tier, validUntil }));
    const { env } = harness(); env.APPLE_VERIFIER_URL = 'https://verifier.test/verify'; env.APPLE_VERIFIER_SECRET = 'verifier-secret';
    expect(await new RemoteAppleVerifier(env, http).verify(context)).toEqual({ deviceId: device, tier: expected });
    const body = JSON.parse(String(http.mock.calls[0]?.[1]?.body)) as VerificationContext;
    expect(body).toMatchObject({ deviceId: device, bodyHash: 'sha256', assertion: 'assertion', entitlement: 'signed-entitlement' });
  });
  it('rejects mismatched devices and invalid app IDs', async () => {
    const { env } = harness(); env.APPLE_VERIFIER_URL = 'https://verifier.test/verify'; env.APPLE_VERIFIER_SECRET = 'secret';
    await expect(new RemoteAppleVerifier(env, async () => Response.json({ deviceId: other, appId: 'com.leisir.lifebar', attested: true, tier: 'pro', validUntil: '2027-01-01T00:00:00Z' })).verify(context)).rejects.toMatchObject({ status: 401 });
    await expect(new RemoteAppleVerifier(env, async () => Response.json({ deviceId: device, appId: 'another.app', attested: true, tier: 'pro', validUntil: '2027-01-01T00:00:00Z' })).verify(context)).rejects.toMatchObject({ status: 503 });
  });
  it('fails closed on service failure, denial, or insecure configuration', async () => {
    const { env } = harness(); env.APPLE_VERIFIER_URL = 'https://verifier.test/verify'; env.APPLE_VERIFIER_SECRET = 'secret';
    await expect(new RemoteAppleVerifier(env, async () => new Response('', { status: 500 })).verify(context)).rejects.toMatchObject({ status: 503 });
    await expect(new RemoteAppleVerifier(env, async () => new Response('', { status: 403 })).verify(context)).rejects.toMatchObject({ status: 401 });
    env.APPLE_VERIFIER_URL = 'http://verifier.test/verify';
    await expect(new RemoteAppleVerifier(env).verify(context)).rejects.toMatchObject({ status: 503 });
  });
});
