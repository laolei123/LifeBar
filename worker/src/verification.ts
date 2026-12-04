import { z } from 'zod';
import { withTimeout, readBounded } from './http';
import { ApiError, type Env, type Fetcher, type Identity } from './types';
export interface VerificationContext {
  deviceId: string; bodyHash: string; method: string; path: string; now: Date;
  assertion: string; entitlement: string | null;
}
export interface AppleVerifier { verify(context: VerificationContext): Promise<Identity> }
const verified = z.object({
  deviceId: z.string().uuid(), appId: z.literal('com.leisir.lifebar'),
  attested: z.literal(true), tier: z.enum(['free', 'pro']),
  validUntil: z.string().datetime().nullable(),
}).strict();
/** Trust boundary: service must verify Apple chains/signatures, challenge body binding,
 * App Attest counters/replay, bundle/environment and StoreKit product/revocation/expiry.
 * No client header or decoded-but-unverified JWS ever grants a subscription.
 */
export class RemoteAppleVerifier implements AppleVerifier {
  constructor(private env: Env, private http: Fetcher = fetch) {}
  async verify(context: VerificationContext): Promise<Identity> {
    let url: URL;
    try { url = new URL(this.env.APPLE_VERIFIER_URL ?? ''); }
    catch { throw new ApiError(503, 'VERIFICATION_UNAVAILABLE', 'Apple verification is not configured.'); }
    if (url.protocol !== 'https:' || !this.env.APPLE_VERIFIER_SECRET)
      throw new ApiError(503, 'VERIFICATION_UNAVAILABLE', 'Apple verification is not configured.');
    try {
      return await withTimeout(async signal => {
        const response = await this.http(url, { method: 'POST', redirect: 'error', signal,
          headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${this.env.APPLE_VERIFIER_SECRET}` },
          body: JSON.stringify(context) });
        if (response.status === 401 || response.status === 403) throw new ApiError(401, 'ATTESTATION_FAILED', 'Device verification failed.');
        if (!response.ok) throw new Error('Verifier unavailable');
        const data = verified.parse(JSON.parse(new TextDecoder().decode(await readBounded(response.body, 16384))));
        if (data.deviceId !== context.deviceId) throw new ApiError(401, 'ATTESTATION_FAILED', 'Device verification failed.');
        const pro = data.tier === 'pro' && data.validUntil !== null && new Date(data.validUntil) > context.now;
        return { deviceId: data.deviceId, tier: pro ? 'pro' : 'free' };
      }, 2500);
    } catch (error) {
      if (error instanceof ApiError && error.code === 'ATTESTATION_FAILED') throw error;
      throw new ApiError(503, 'VERIFICATION_UNAVAILABLE', 'Device verification is temporarily unavailable.');
    }
  }
}
