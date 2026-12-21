import { z } from 'zod';

export const syncMutationSchema = z.object({
  id: z.string().min(1),
  entityTable: z.string().min(1),
  entityId: z.string().min(1),
  operation: z.string().min(1),
  payload: z.record(z.string(), z.any()),
  clientTimestamp: z.string().nullish(),
});

export const pushSyncSchema = z.object({
  storeId: z.string().nullish(),
  mutations: z.array(syncMutationSchema),
});

export const createCompanionSessionSchema = z.object({
  storeId: z.string().nullish(),
});

export const pushCompanionScanSchema = z.object({
  sessionId: z.string().min(1),
  barcode: z.string().min(1),
});

export const pollCompanionScansQuerySchema = z.object({
  sessionId: z.string().min(1, 'sessionId query parameter is required.'),
  sinceScanId: z.string().optional(),
});

export type SyncMutationInput = z.infer<typeof syncMutationSchema>;
export type PushSyncInput = z.infer<typeof pushSyncSchema>;
