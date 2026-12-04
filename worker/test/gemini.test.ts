import { describe, expect, it, vi } from 'vitest';
import { z } from 'zod';
import { GeminiProvider } from '../src/providers';
import { visionResult, nlResult } from '../src/schemas';
import type { Endpoint, Fetcher } from '../src/types';
import { gemini, harness, imageBase64, nl, vision } from './helpers';

describe('Gemini 3.5+ request contract', () => {
  it.each<Endpoint>(['vision', 'nl'])('uses structured %s output, system instructions and no deprecated controls/model prefill', async endpoint => {
    const http = vi.fn<Fetcher>(async () => gemini(endpoint === 'vision' ? vision : nl));
    const { env } = harness();
    const provider = new GeminiProvider(env, http);
    const image = endpoint === 'vision' ? { imageBase64, mimeType: 'image/png' as const } : undefined;
    await provider.generate({ endpoint, context: { timezone: 'UTC' }, image }, new AbortController().signal);
    expect(String(http.mock.calls[0]?.[0])).toContain('/models/gemini-3.5-flash-lite:generateContent');
    const body = JSON.parse(String(http.mock.calls[0]?.[1]?.body));
    expect(body.contents).toHaveLength(1);
    expect(body.contents[0].role).toBe('user');
    expect(body.contents[0].parts[0]).toEqual({ text: JSON.stringify({ timezone: 'UTC' }) });
    if (image) expect(body.contents[0].parts[1]).toEqual({ inlineData: { mimeType: 'image/png', data: imageBase64 } });
    expect(body.systemInstruction.parts[0].text).toContain('Never invent printed expiry dates');
    expect(Object.keys(body.generationConfig).sort()).toEqual(['maxOutputTokens', 'responseJsonSchema', 'responseMimeType']);
    expect(body.generationConfig.responseMimeType).toBe('application/json');
    const expected = z.toJSONSchema(endpoint === 'vision' ? visionResult : nlResult);
    delete expected.$schema;
    expect(body.generationConfig.responseJsonSchema).toEqual(expected);
    expect(body.generationConfig.responseJsonSchema.additionalProperties).toBe(false);
    // Inspect every nested property too, guarding both REST and SDK spellings.
    const prohibited = new Set(['temperature', 'top_p', 'topP', 'top_k', 'topK', 'candidate_count', 'candidateCount']);
    function inspect(value: unknown) {
      if (Array.isArray(value)) { value.forEach(inspect); return; }
      if (typeof value !== 'object' || value === null) return;
      for (const [key, child] of Object.entries(value)) { expect(prohibited.has(key)).toBe(false); inspect(child); }
    }
    inspect(body);
  });
  it('still honors PRIMARY_MODEL overrides', async () => {
    const http = vi.fn<Fetcher>(async () => gemini(vision));
    const { env } = harness(); env.PRIMARY_MODEL = 'deployment-specific-model';
    await new GeminiProvider(env, http).generate({ endpoint: 'vision', context: {} }, new AbortController().signal);
    expect(String(http.mock.calls[0]?.[0])).toContain('/models/deployment-specific-model:generateContent');
  });
});
