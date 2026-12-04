import { z } from 'zod';

const date = z.string().regex(/^\d{4}-\d{2}-\d{2}$/).refine(value => {
  const parsed = new Date(`${value}T00:00:00Z`);
  return Number.isFinite(parsed.getTime()) && parsed.toISOString().slice(0, 10) === value;
}, 'Invalid calendar date');
const text = z.string().trim().min(1).max(200);
const timezone = z.string().max(100).default('UTC').refine(value => {
  try { new Intl.DateTimeFormat('en', { timeZone: value }); return true; } catch { return false; }
}, 'Invalid IANA timezone');
export const contextFields = {
  locale: z.string().min(2).max(40).optional(), timezone,
  localOcrHint: z.string().max(16000).optional(),
};
export const visionRequest = z.object({
  imageBase64: z.string().min(1).max(4 * 1024 * 1024),
  mimeType: z.enum(['image/jpeg', 'image/png', 'image/webp']), ...contextFields,
}).strict();
export const nlRequest = z.object({
  text: z.string().trim().min(1).max(8000), timezone,
  inventory: z.array(z.object({ id: z.string().uuid(), name: text }).strict()).max(200).default([]),
}).strict().refine(value => new Set(value.inventory.map(i => i.id)).size === value.inventory.length, 'Duplicate inventory IDs');

export const itemSchema = z.object({
  name: text, quantity: z.number().positive().max(100000),
  category: z.enum(['food', 'gear']),
  storageLocation: z.enum(['Fridge', 'Freezer', 'Pantry', 'Cosmetics', 'Household', 'Other']),
  priceUSD: z.number().nonnegative().max(1000000).nullable(),
  cycleDays: z.number().int().min(1).max(3650).nullable(),
  dateSource: z.enum(['printed_expiry', 'receipt_purchase', 'estimated', 'none']),
  expiryDate: date.nullable(), purchaseDate: date.nullable(),
  dateEvidence: z.string().min(1).max(500).nullable(),
  uncertainFields: z.array(z.enum(['name', 'quantity', 'priceUSD', 'expiryDate', 'purchaseDate', 'cycleDays', 'storageLocation'])).max(7),
  needsReview: z.boolean(),
}).strict().superRefine((value, ctx) => {
  const invalid = (message: string) => ctx.addIssue({ code: z.ZodIssueCode.custom, message });
  if (value.dateSource === 'printed_expiry' && (!value.expiryDate || !value.dateEvidence || value.purchaseDate !== null)) invalid('Printed expiry requires date and evidence');
  if (value.dateSource === 'receipt_purchase' && (!value.purchaseDate || value.expiryDate !== null || !value.dateEvidence)) invalid('Receipt date is purchase only, never expiry');
  if (value.dateSource === 'none' && (value.expiryDate !== null || value.purchaseDate !== null)) invalid('No source cannot carry a date');
  if (value.dateSource === 'estimated' && (!value.needsReview || value.purchaseDate !== null)) invalid('Estimates require review and cannot assert purchase date');
  if (value.uncertainFields.length > 0 && !value.needsReview) invalid('Uncertain fields require review');
});
export const visionResult = z.object({
  documentType: z.enum(['products', 'receipt', 'handwritten', 'whiteboard', 'packaging', 'unknown']),
  items: z.array(z.object({ lineType: z.enum(['product', 'tax', 'discount', 'subtotal', 'total', 'other']), item: itemSchema }).strict()).max(50),
}).strict();
const confirmation = { requiresConfirmation: z.boolean(), clarification: z.string().min(1).max(300).nullable() };
const target = { targetId: z.string().uuid().nullable(), targetName: text, quantity: z.number().positive().max(100000).nullable() };
const changes = z.object({
  name: text.optional(), quantity: z.number().positive().max(100000).optional(),
  storageLocation: z.enum(['Fridge', 'Freezer', 'Pantry', 'Cosmetics', 'Household', 'Other']).optional(),
  isFrozen: z.boolean().optional(),
}).strict().refine(v => Object.keys(v).length > 0, 'Empty update');
export const operationSchema = z.discriminatedUnion('operation', [
  z.object({ operation: z.literal('Add'), item: itemSchema, ...confirmation }).strict(),
  z.object({ operation: z.literal('Update'), ...target, changes, ...confirmation }).strict(),
  z.object({ operation: z.literal('Consume'), ...target, ...confirmation }).strict(),
  z.object({ operation: z.literal('Discard'), ...target, ...confirmation }).strict(),
  z.object({ operation: z.literal('Reset'), ...target, ...confirmation }).strict(),
  z.object({ operation: z.literal('Query'), query: z.string().min(1).max(1000), ...confirmation }).strict(),
]);
export const nlResult = z.object({ operations: z.array(operationSchema).min(1).max(20), ...confirmation }).strict();
export type ParsedItem = z.infer<typeof itemSchema>;
export type NLInput = z.infer<typeof nlRequest>;
export type NLResult = z.infer<typeof nlResult>;

/** Image-model claims alone are never promoted to verified printed dates.
 * Preserve a printed ISO date only with matching client OCR, still requiring review.
 * Non-ISO/ambiguous date text remains evidence for the review UI, not a guessed date.
 */
export function groundItem(item: ParsedItem, ocr: string | undefined): ParsedItem {
  const result = { ...item, uncertainFields: [...item.uncertainFields] };
  if (item.dateSource === 'printed_expiry' || item.dateSource === 'receipt_purchase') {
    const value = item.dateSource === 'printed_expiry' ? item.expiryDate : item.purchaseDate;
    const label = item.dateSource !== 'printed_expiry' || /\b(exp(?:iry|ires|iration)?|use\s*by|best\s*(before|by)|bb)\b/i.test(item.dateEvidence ?? '');
    const grounded = label && ocr && item.dateEvidence && ocr.includes(item.dateEvidence) && value && item.dateEvidence.includes(value);
    result.needsReview = true; // OCR corroboration is not a food-safety or authenticity guarantee.
    if (!grounded) {
      result.dateSource = 'none'; result.expiryDate = null; result.purchaseDate = null;
      result.uncertainFields = [...new Set([...result.uncertainFields, item.dateSource === 'receipt_purchase' ? 'purchaseDate' as const : 'expiryDate' as const])];
    }
  }
  return result;
}

export function confirmOperations(result: NLResult, input: NLInput): NLResult {
  const bulk = /\b(delete|discard|remove|clear|empty|throw\s+away)\b.{0,60}\b(all|everything|entire|whole)\b|\b(all|everything|entire|whole)\b.{0,60}\b(delete|discard|remove|clear|empty|throw\s+away)\b|\b(delete|clear|empty)\s+(the\s+)?(fridge|freezer|pantry|inventory)\b/i.test(input.text);
  const operations = result.operations.map(operation => {
    if (operation.operation === 'Add') {
      const item = groundItem(operation.item, undefined);
      return { ...operation, item, requiresConfirmation: operation.requiresConfirmation || item.needsReview,
        clarification: operation.clarification ?? (item.needsReview ? 'Please review the uncertain item fields.' : null) };
    }
    if (operation.operation === 'Query') return operation;
    const matches = input.inventory.filter(i => i.name.toLowerCase() === operation.targetName.toLowerCase());
    const known = input.inventory.find(i => i.id === operation.targetId);
    const safeMatch = matches.length === 1 && known?.id === matches[0]?.id;
    if (!safeMatch || bulk) return { ...operation, targetId: null, requiresConfirmation: true,
      clarification: bulk ? 'Please select and confirm each batch to change.' : `Which batch of ${operation.targetName} do you mean?` };
    if ((operation.operation === 'Consume' || operation.operation === 'Discard') && operation.quantity !== null)
      return { ...operation, requiresConfirmation: true, clarification: 'Confirm the batch and partial quantity before applying this change.' };
    if (['Consume', 'Discard', 'Reset'].includes(operation.operation))
      return { ...operation, requiresConfirmation: true, clarification: operation.clarification ?? 'Please confirm this batch change.' };
    if (operation.requiresConfirmation && !operation.clarification) return { ...operation, clarification: 'Please confirm this change.' };
    return operation;
  });
  const needs = bulk || result.requiresConfirmation || operations.some(o => o.requiresConfirmation);
  return { operations, requiresConfirmation: needs,
    clarification: needs ? (result.clarification ?? operations.find(o => o.requiresConfirmation)?.clarification ?? 'Please confirm these operations.') : null };
}
