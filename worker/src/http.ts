import { ApiError } from './types';
export const MAX_BODY_BYTES = 4 * 1024 * 1024;
export async function readBounded(stream: ReadableStream<Uint8Array> | null, max: number, signal?: AbortSignal): Promise<Uint8Array> {
  if (!stream) return new Uint8Array();
  const reader = stream.getReader();
  const abort = () => { void reader.cancel().catch(() => undefined); };
  signal?.addEventListener('abort', abort, { once: true });
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      if (signal?.aborted) throw new ApiError(408, 'REQUEST_TIMEOUT', 'Request upload timed out.');
      const part = await reader.read();
      if (part.done) break;
      total += part.value.byteLength;
      if (total > max) { await reader.cancel(); throw new ApiError(413, 'PAYLOAD_TOO_LARGE', 'Payload exceeds the size limit.'); }
      chunks.push(part.value);
    }
  } finally { signal?.removeEventListener('abort', abort); reader.releaseLock(); }
  const output = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) { output.set(chunk, offset); offset += chunk.length; }
  return output;
}
export async function digest(value: string | Uint8Array): Promise<string> {
  const data = typeof value === 'string' ? new TextEncoder().encode(value) : value;
  const hash = await crypto.subtle.digest('SHA-256', data as BufferSource);
  return [...new Uint8Array(hash)].map(b => b.toString(16).padStart(2, '0')).join('');
}
export async function equalSecret(a: string, b: string) {
  const left = await digest(a), right = await digest(b);
  let diff = 0;
  for (let i = 0; i < left.length; i++) diff |= left.charCodeAt(i) ^ right.charCodeAt(i);
  return diff === 0;
}
export async function withTimeout<T>(work: (signal: AbortSignal) => Promise<T>, ms: number, timeoutError = new ApiError(504, 'UPSTREAM_TIMEOUT', 'AI provider timed out.')): Promise<T> {
  const controller = new AbortController();
  let timer: ReturnType<typeof setTimeout> | undefined;
  try {
    return await Promise.race([work(controller.signal), new Promise<never>((_, reject) => {
      timer = setTimeout(() => { controller.abort(); reject(timeoutError); }, ms);
    })]);
  } finally { clearTimeout(timer); }
}
