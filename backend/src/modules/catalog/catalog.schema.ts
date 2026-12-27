import { z } from 'zod';

export const contributeBarcodeSchema = z.object({
  barcode: z.string().trim().min(1).max(64),
  name: z.string().trim().min(1).max(160),
  category: z.string().trim().max(64).nullish(),
  defaultPrice: z.coerce.number().nonnegative().nullish(),
});

export const contributeBatchSchema = z.object({
  items: z.array(contributeBarcodeSchema).min(1).max(100),
});

export const developerBatchLookupSchema = z.object({
  barcodes: z.array(z.string().trim().min(1).max(64)).min(1).max(50),
});

export type ContributeBarcodeInput = z.infer<typeof contributeBarcodeSchema>;
export type ContributeBatchInput = z.infer<typeof contributeBatchSchema>;
export type DeveloperBatchLookupInput = z.infer<typeof developerBatchLookupSchema>;
