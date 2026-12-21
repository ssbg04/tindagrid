import { z } from 'zod';

export const generateApiKeySchema = z.object({
  clientName: z.string().trim().min(1),
  tier: z.enum(['STANDARD', 'ENTERPRISE']).default('STANDARD'),
  rateLimit: z.coerce.number().int().positive().default(1000),
});

export const brandVelocityQuerySchema = z.object({
  category: z.string().optional(),
  limit: z.coerce.number().int().min(1).max(100).default(20),
});

export const pricingBenchmarkQuerySchema = z.object({
  barcode: z.string().optional(),
  category: z.string().optional(),
  limit: z.coerce.number().int().min(1).max(100).default(20),
});

export type GenerateApiKeyInput = z.infer<typeof generateApiKeySchema>;
