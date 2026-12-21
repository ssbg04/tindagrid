import { z } from 'zod';

export const contributeBarcodeSchema = z.object({
  barcode: z.string().trim().min(1),
  name: z.string().trim().min(1),
  category: z.string().nullish(),
  defaultPrice: z.coerce.number().nonnegative().nullish(),
});

export type ContributeBarcodeInput = z.infer<typeof contributeBarcodeSchema>;
