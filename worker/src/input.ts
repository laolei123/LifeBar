import { z } from 'zod';
import { visionRequest, contextFields } from './schemas';
import { ApiError } from './types';

export interface ImageInput { imageBase64: string; mimeType: 'image/jpeg' | 'image/png' | 'image/webp' }
export function validateImage(image: ImageInput): ImageInput {
  if (image.imageBase64.length % 4 !== 0 || !/^[A-Za-z0-9+/]*={0,2}$/.test(image.imageBase64))
    throw new ApiError(400, 'INVALID_IMAGE', 'Use canonical base64 without a data-URL prefix.');
  let bytes: string;
  try { bytes = atob(image.imageBase64); } catch { throw new ApiError(400, 'INVALID_IMAGE', 'Invalid base64.'); }
  if (btoa(bytes) !== image.imageBase64) throw new ApiError(400, 'INVALID_IMAGE', 'Noncanonical base64.');
  const jpeg = bytes.startsWith('\xff\xd8\xff');
  const png = bytes.startsWith('\x89PNG\r\n\x1a\n');
  const webp = bytes.startsWith('RIFF') && bytes.slice(8, 12) === 'WEBP';
  if (!(image.mimeType === 'image/jpeg' ? jpeg : image.mimeType === 'image/png' ? png : webp))
    throw new ApiError(400, 'INVALID_IMAGE', 'Image bytes do not match MIME type.');
  if (bytes.length > 3 * 1024 * 1024) throw new ApiError(413, 'PAYLOAD_TOO_LARGE', 'Decoded image exceeds 3 MiB.');
  return image;
}
export async function parseVision(bytes: Uint8Array, contentType: string) {
  if (contentType.startsWith('application/json')) {
    const value = visionRequest.parse(JSON.parse(new TextDecoder().decode(bytes)));
    validateImage(value);
    return value;
  }
  if (!contentType.startsWith('multipart/form-data')) throw new ApiError(415, 'UNSUPPORTED_MEDIA_TYPE', 'Use JSON or multipart/form-data.');
  const form = await new Response(bytes.slice().buffer, { headers: { 'Content-Type': contentType } }).formData();
  const allowed = new Set(['image', 'locale', 'timezone', 'localOcrHint']);
  const keys = new Set<string>();
  form.forEach((_value, key) => {
    if (!allowed.has(key) || keys.has(key)) throw new ApiError(400, 'INVALID_REQUEST', 'Unknown or duplicate multipart field.');
    keys.add(key);
  });
  const image = form.get('image');
  if (!image || typeof image === 'string') throw new ApiError(400, 'INVALID_IMAGE', 'Provide one image file.');
  const mimeType = z.enum(['image/jpeg', 'image/png', 'image/webp']).parse(image.type);
  const raw = new Uint8Array(await image.arrayBuffer());
  let binary = '';
  for (let offset = 0; offset < raw.length; offset += 8192) binary += String.fromCharCode(...raw.subarray(offset, offset + 8192));
  const optional: Record<string, string> = {};
  for (const key of ['locale', 'timezone', 'localOcrHint']) {
    const value = form.get(key);
    if (value !== null) {
      if (typeof value !== 'string') throw new ApiError(400, 'INVALID_REQUEST', 'Metadata fields must be text.');
      optional[key] = value;
    }
  }
  const context = z.object(contextFields).strict().parse(optional);
  const result = { ...context, imageBase64: btoa(binary), mimeType };
  validateImage(result);
  return result;
}
