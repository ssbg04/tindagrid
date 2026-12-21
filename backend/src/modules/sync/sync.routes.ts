import { Hono } from 'hono';
import { parseJsonBody, parseOptionalJsonBody, parseQuery } from '../../lib/http.js';
import { requireMerchantAuth } from '../../middleware/auth.js';
import type { AppDeps, AppEnv } from '../../types.js';
import {
  createCompanionSessionSchema,
  pollCompanionScansQuerySchema,
  pushCompanionScanSchema,
  pushSyncSchema,
} from './sync.schema.js';
import { createSyncService } from './sync.service.js';

export function createSyncRoutes({ db, config, auth }: AppDeps & { auth: NonNullable<AppDeps['auth']> }) {
  const app = new Hono<AppEnv>();
  const syncService = createSyncService(db);
  const authMiddleware = requireMerchantAuth({
    jwtSecret: config.JWT_SECRET,
    db,
    auth,
  });

  app.get('/', (c) =>
    c.json({
      service: 'sync',
      status: 'online',
      description: 'Delta Synchronization & Offline Replication Engine',
      endpoints: [
        'POST /sync/push',
        'GET /sync/pull',
        'GET /sync/restore',
        'POST /sync/companion/session',
        'POST /sync/companion/scan',
        'GET /sync/companion/poll',
      ],
    }),
  );

  app.get('/health', (c) => c.json({ status: 'ok', service: 'sync' }));

  app.post('/push', authMiddleware, async (c) => {
    const dto = await parseJsonBody(c, pushSyncSchema);
    const merchant = c.get('merchant');
    const result = await syncService.pushMutations(merchant.sub, dto.storeId, dto.mutations);
    return c.json(result);
  });

  app.get('/pull', authMiddleware, async (c) => {
    const merchant = c.get('merchant');
    const storeId = c.req.query('storeId');
    const since = c.req.query('since');
    const result = await syncService.pullDeltas(merchant.sub, storeId, since);
    return c.json(result);
  });

  app.get('/restore', authMiddleware, async (c) => {
    const merchant = c.get('merchant');
    const storeId = c.req.query('storeId');
    const result = await syncService.restoreFullStore(merchant.sub, storeId);
    return c.json(result);
  });

  app.post('/companion/session', async (c) => {
    const body = await parseOptionalJsonBody(c, createCompanionSessionSchema);
    const result = syncService.createCompanionSession(undefined, body.storeId);
    return c.json(result, 201);
  });

  app.post('/companion/scan', async (c) => {
    const body = await parseJsonBody(c, pushCompanionScanSchema);
    const result = syncService.pushCompanionScan(body.sessionId, body.barcode);
    return c.json(result, 201);
  });

  app.get('/companion/poll', (c) => {
    const query = parseQuery(c, pollCompanionScansQuerySchema);
    const result = syncService.pollCompanionScans(query.sessionId, query.sinceScanId);
    return c.json(result);
  });

  return app;
}
