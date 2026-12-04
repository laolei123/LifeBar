import { z, type ZodType } from 'zod';
import { readBounded, withTimeout } from './http';
import { ApiError, configInt, type Endpoint, type Env, type Fetcher } from './types';
import type { ImageInput } from './input';
import { systemPrompt } from './prompts';
import { visionResult, nlResult } from './schemas';

// Generate structured-output constraints from the same contracts validated below.
// Cross-field/date-evidence refinements still run in Zod after generation.
function jsonSchema(schema: ZodType) {
  const result = z.toJSONSchema(schema);
  delete result.$schema;
  return result;
}
const geminiOutputSchemas = { vision: jsonSchema(visionResult), nl: jsonSchema(nlResult) };

export interface AIRequest { endpoint: Endpoint; context: unknown; image?: ImageInput }
export interface AIProvider { readonly name: string; generate(input: AIRequest, signal: AbortSignal): Promise<string> }
export class ProviderError extends Error { constructor(public retryable: boolean) { super('Provider request failed.'); } }
async function upstreamJSON(response: Response): Promise<unknown> {
  if (!response.ok) throw new ProviderError(response.status === 429 || response.status >= 500 || response.status === 408);
  return JSON.parse(new TextDecoder().decode(await readBounded(response.body, 256 * 1024))) as unknown;
}
function object(value: unknown): Record<string, unknown> {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) throw new ProviderError(true);
  return value as Record<string, unknown>;
}
export class GeminiProvider implements AIProvider {
  readonly name = 'gemini';
  constructor(private env: Env, private http: Fetcher = fetch) {}
  async generate(input: AIRequest, signal: AbortSignal) {
    if (!this.env.GEMINI_API_KEY) throw new ProviderError(true);
    const parts: unknown[] = [{ text: JSON.stringify(input.context) }];
    if (input.image) parts.push({ inlineData: { mimeType: input.image.mimeType, data: input.image.imageBase64 } });
    const model = this.env.PRIMARY_MODEL ?? 'gemini-3.5-flash-lite';
    const response = await this.http(`https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent`, {
      method: 'POST', redirect: 'error', signal, headers: { 'Content-Type': 'application/json', 'x-goog-api-key': this.env.GEMINI_API_KEY },
      body: JSON.stringify({ systemInstruction: { parts: [{ text: systemPrompt(input.endpoint) }] },
        contents: [{ role: 'user', parts }], generationConfig: {
          responseMimeType: 'application/json',
          responseJsonSchema: geminiOutputSchemas[input.endpoint],
          maxOutputTokens: 8192,
        } }),
    });
    const data = object(await upstreamJSON(response));
    const candidate = Array.isArray(data.candidates) ? object(data.candidates[0]) : {};
    const content = object(candidate.content);
    if (!Array.isArray(content.parts)) throw new ProviderError(true);
    const text = content.parts.map(part => object(part).text).filter((part): part is string => typeof part === 'string').join('');
    if (!text) throw new ProviderError(true);
    return text;
  }
}
export class OpenAIProvider implements AIProvider {
  readonly name = 'openai';
  constructor(private env: Env, private http: Fetcher = fetch) {}
  async generate(input: AIRequest, signal: AbortSignal) {
    if (!this.env.OPENAI_API_KEY) throw new ProviderError(true);
    const content: unknown[] = [{ type: 'text', text: JSON.stringify(input.context) }];
    if (input.image) content.push({ type: 'image_url', image_url: { url: `data:${input.image.mimeType};base64,${input.image.imageBase64}` } });
    const response = await this.http('https://api.openai.com/v1/chat/completions', {
      method: 'POST', redirect: 'error', signal, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${this.env.OPENAI_API_KEY}` },
      body: JSON.stringify({ model: this.env.FALLBACK_MODEL ?? 'gpt-4o-mini', temperature: 0,
        max_tokens: 8192, response_format: { type: 'json_object' }, messages: [
          { role: 'system', content: systemPrompt(input.endpoint) }, { role: 'user', content },
        ] }),
    });
    const data = object(await upstreamJSON(response));
    const choice = Array.isArray(data.choices) ? object(data.choices[0]) : {};
    const text = object(choice.message).content;
    if (typeof text !== 'string') throw new ProviderError(true);
    return text;
  }
}
export async function generateValidated<T>(input: AIRequest, schema: ZodType<T>, env: Env,
  providers: AIProvider[] = [new GeminiProvider(env), new OpenAIProvider(env)]) {
  const deadline = Date.now() + configInt(env.AI_DEADLINE_MS, 12000, 12000);
  const timeout = configInt(env.PROVIDER_TIMEOUT_MS, 5000, 6000);
  for (const provider of providers) {
    try {
      const remaining = deadline - Date.now();
      if (remaining <= 0) break;
      const data = await withTimeout(async signal => {
        const json = await provider.generate(input, signal);
        return schema.parse(JSON.parse(json) as unknown);
      }, Math.min(timeout, remaining));
      return { data, providerUsed: provider.name };
    } catch (error) {
      if (error instanceof ProviderError && !error.retryable) break;
      // Never log payloads, credentials or provider error bodies.
    }
  }
  throw new ApiError(502, 'AI_UNAVAILABLE', 'AI parsing is temporarily unavailable.');
}
