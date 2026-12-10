import { describe, expect, it } from 'vitest';
import { groundItem, itemSchema, nlResult, visionResult } from '../src/schemas';
import { item } from './helpers';
describe('strict date and uncertainty schemas', () => {
  it.each([
    { ...item, dateSource: 'printed_expiry', expiryDate: '2026-02-30', dateEvidence: 'EXP 2026-02-30' },
    { ...item, dateSource: 'printed_expiry', expiryDate: '2026-12-31', dateEvidence: null },
    { ...item, dateSource: 'receipt_purchase', purchaseDate: '2026-12-04', expiryDate: '2026-12-31', dateEvidence: 'Receipt' },
    { ...item, dateSource: 'none', expiryDate: '2026-12-31' },
    { ...item, dateSource: 'estimated', expiryDate: '2026-12-31', needsReview: false },
    { ...item, uncertainFields: ['quantity'], needsReview: false },
    { ...item, arbitrary: 'unexpected' }, { ...item, quantity: -1 },
  ])('rejects invalid dates, provenance, uncertainty and extra fields', value => {
    expect(itemSchema.safeParse(value).success).toBe(false);
  });
  it('does not treat a receipt date as printed expiry evidence', () => {
    const result = groundItem(itemSchema.parse({ ...item, dateSource: 'printed_expiry',
      expiryDate: '2026-12-04', dateEvidence: 'Purchased 2026-12-04' }), 'Purchased 2026-12-04');
    expect(result).toMatchObject({ dateSource: 'none', expiryDate: null, needsReview: true });
  });
  it('keeps receipt purchase separate from expiry', () => {
    const result = groundItem(itemSchema.parse({ ...item, dateSource: 'receipt_purchase',
      purchaseDate: '2026-12-04', dateEvidence: 'Purchase 2026-12-04' }), 'Purchase 2026-12-04');
    expect(result).toMatchObject({ dateSource: 'receipt_purchase', purchaseDate: '2026-12-04', expiryDate: null, needsReview: true });
  });
  it('keeps estimates explicitly reviewed', () => {
    expect(groundItem(itemSchema.parse({ ...item, dateSource: 'estimated', expiryDate: '2026-12-31', needsReview: true }), undefined).dateSource).toBe('estimated');
  });
  it('allows unreadable images without invented products', () => {
    expect(visionResult.parse({ documentType: 'unknown', items: [] }).items).toEqual([]);
  });
  it('rejects Delete operations', () => {
    expect(nlResult.safeParse({ operations: [{ operation: 'Delete' }], requiresConfirmation: false, clarification: null }).success).toBe(false);
  });
});
