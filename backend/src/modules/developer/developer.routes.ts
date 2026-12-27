import { createHash, randomBytes } from 'node:crypto';
import { Hono } from 'hono';
import { z } from 'zod';
import { forbidden, notFound } from '../../lib/errors.js';
import { parseJsonBody } from '../../lib/http.js';
import { requireMerchantAuth } from '../../middleware/auth.js';
import { requireDeveloperApiKey } from '../../middleware/developer-api-key.js';
import { rateLimit } from '../../middleware/rate-limit.js';
import type { AppDeps, AppEnv } from '../../types.js';
import { developerBatchLookupSchema } from '../catalog/catalog.schema.js';
import { createCatalogService } from '../catalog/catalog.service.js';

const createDevKeySchema = z.object({
  name: z.string().trim().min(1).max(60).default('Default App Key'),
});

function getCurrentMonthKey(): string {
  const now = new Date();
  return `${now.getUTCFullYear()}-${String(now.getUTCMonth() + 1).padStart(2, '0')}`;
}

/**
 * Authenticated Developer Portal Key Management (/developer/*)
 */
export function createDeveloperPortalRoutes({ db, config, auth }: AppDeps) {
  const app = new Hono<AppEnv>();
  const authGuard = requireMerchantAuth({
    jwtSecret: config.JWT_SECRET,
    db,
    auth: auth!,
  });

  app.use('/keys', authGuard);
  app.use('/keys/*', authGuard);

  app.get('/keys', async (c) => {
    const merchant = c.get('merchant');
    const month = getCurrentMonthKey();

    const keys = await db.developerApiKey.findMany({
      where: { merchantId: merchant.sub },
      orderBy: { createdAt: 'desc' },
      include: {
        usage: {
          where: { month },
          take: 1,
        },
      },
    });

    return c.json({
      month,
      keys: keys.map((k) => ({
        id: k.id,
        name: k.name,
        keyPrefix: k.keyPrefix,
        tier: k.tier,
        monthlyQuota: k.monthlyQuota,
        usedThisMonth: k.usage[0]?.requestCount ?? 0,
        isActive: k.isActive,
        lastUsedAt: k.lastUsedAt,
        createdAt: k.createdAt,
      })),
    });
  });

  app.post('/keys', async (c) => {
    const merchant = c.get('merchant');
    const dto = await parseJsonBody(c, createDevKeySchema);

    const activeCount = await db.developerApiKey.count({
      where: { merchantId: merchant.sub, isActive: true },
    });
    if (activeCount >= 5) {
      throw forbidden('Maximum of 5 active API keys per account. Revoke an unused key first.');
    }

    const rawSecret = `tg_live_${randomBytes(20).toString('hex')}`;
    const keyPrefix = rawSecret.slice(0, 14);
    const keyHash = createHash('sha256').update(rawSecret).digest('hex');

    const created = await db.developerApiKey.create({
      data: {
        merchantId: merchant.sub,
        name: dto.name,
        keyPrefix,
        keyHash,
        tier: 'FREE',
        monthlyQuota: 1000,
        isActive: true,
      },
    });

    return c.json(
      {
        id: created.id,
        name: created.name,
        apiKey: rawSecret,
        keyPrefix: created.keyPrefix,
        tier: created.tier,
        monthlyQuota: created.monthlyQuota,
        warning: 'Store this API key safely now. It will not be shown again.',
      },
      201,
    );
  });

  app.delete('/keys/:id', async (c) => {
    const merchant = c.get('merchant');
    const keyId = c.req.param('id');

    const existing = await db.developerApiKey.findFirst({
      where: { id: keyId, merchantId: merchant.sub },
    });
    if (!existing) {
      throw notFound('API key not found.');
    }

    await db.developerApiKey.update({
      where: { id: keyId },
      data: { isActive: false },
    });

    return c.json({ success: true, id: keyId, isActive: false });
  });

  return app;
}

/**
 * Public Monetized Developer API (/v1/catalog/*)
 */
export function createPublicCatalogV1Routes({ db }: AppDeps) {
  const app = new Hono<AppEnv>();
  const catalogService = createCatalogService(db);
  const devKeyGuard = requireDeveloperApiKey(db);
  const perMinuteLimiter = rateLimit({ limit: 60, windowMs: 60_000 });

  app.get('/', (c) =>
    c.json({
      service: 'tindagrid-catalog-v1',
      version: '1.0',
      description: 'Philippine Sari-Sari Store Barcode & Anonymized Street-Price API',
      auth: 'Header X-API-Key: tg_live_... (or Authorization: Bearer tg_live_...)',
      tiers: {
        FREE: {
          monthlyQuota: 1000,
          endpoints: ['GET /v1/catalog/barcode/:barcode'],
          priceStats: false,
        },
        PRO: {
          monthlyQuota: 50000,
          endpoints: [
            'GET /v1/catalog/barcode/:barcode (with priceStats)',
            'GET /v1/catalog/search?q=...',
            'POST /v1/catalog/batch (up to 50 barcodes)',
          ],
          priceStats: true,
        },
      },
    }),
  );

  app.use('/barcode/*', devKeyGuard, perMinuteLimiter);
  app.use('/search', devKeyGuard, perMinuteLimiter);
  app.use('/batch', devKeyGuard, perMinuteLimiter);

  app.get('/barcode/:barcode', async (c) => {
    const client = c.get('developerClient');
    const isPaid = client.tier === 'PRO' || client.tier === 'ENTERPRISE';

    const result = await catalogService.lookupBarcode(c.req.param('barcode'), {
      includeDefaultPrice: false,
      includePriceStats: isPaid,
    });

    return c.json({
      ...result,
      tier: client.tier,
    });
  });

  app.get('/search', async (c) => {
    const client = c.get('developerClient');
    const isPaid = client.tier === 'PRO' || client.tier === 'ENTERPRISE';
    if (!isPaid) {
      throw forbidden('Catalog search requires Pro or Enterprise tier. Upgrade your API key.');
    }

    const q = c.req.query('q') || '';
    const items = await catalogService.searchCatalog(q, { includePriceStats: true });
    return c.json({ query: q, count: items.length, items });
  });

  app.post('/batch', async (c) => {
    const client = c.get('developerClient');
    const isPaid = client.tier === 'PRO' || client.tier === 'ENTERPRISE';
    if (!isPaid) {
      throw forbidden('Batch barcode lookup requires Pro or Enterprise tier. Upgrade your API key.');
    }

    const dto = await parseJsonBody(c, developerBatchLookupSchema);
    const items = await catalogService.lookupBatch(dto.barcodes, {
      includeDefaultPrice: false,
      includePriceStats: true,
    });
    return c.json({ count: items.length, items });
  });

  return app;
}
