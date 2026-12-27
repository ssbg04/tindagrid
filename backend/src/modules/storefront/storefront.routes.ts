import { Hono } from 'hono';
import { z } from 'zod';
import { parseJsonBody, parseOptionalJsonBody, parseQuery } from '../../lib/http.js';
import { rateLimit } from '../../middleware/rate-limit.js';
import type { AppDeps, AppEnv } from '../../types.js';
import {
  mapBoundsQuerySchema,
  nearbyQuerySchema,
  updateStorefrontSchema,
  uploadUrlSchema,
} from './storefront.schema.js';
import { createStorefrontService } from './storefront.service.js';

export function createStorefrontRoutes({ db, r2 }: AppDeps) {
  const app = new Hono<AppEnv>();
  const storefrontService = createStorefrontService(db, r2);
  const nearbyRateLimit = rateLimit({ limit: 60, windowMs: 60_000 });

  app.get('/', (c) =>
    c.json({
      service: 'storefront',
      status: 'online',
      description: 'Public Web Storefront & PostGIS Spatial Discovery Engine',
      endpoints: [
        'GET /storefront/nearby?lat=...&lng=...&radiusMeters=...',
        'GET /storefront/:slug',
        'GET /storefront/:slug/products',
        'POST /storefront/:storeId/upload-url',
        'PATCH /storefront/:storeId',
      ],
    }),
  );

  app.get('/health', (c) => c.json({ status: 'ok', service: 'storefront' }));

  app.get('/map', nearbyRateLimit, async (c) => {
    const query = parseQuery(c, mapBoundsQuerySchema);
    const stores = await storefrontService.findPublicStoresInBounds(query);
    c.header('Cache-Control', 'public, s-maxage=60, stale-while-revalidate=300');
    return c.json(stores);
  });

  app.get('/nearby', nearbyRateLimit, async (c) => {
    const query = parseQuery(c, nearbyQuerySchema);
    const stores = await storefrontService.findNearbyStores(
      query.lat,
      query.lng,
      query.radiusMeters,
      query.limit,
    );
    return c.json(stores);
  });

  app.get('/id/:storeId', async (c) => {
    const result = await storefrontService.getStoreById(c.req.param('storeId'));
    return c.json(result);
  });

  app.get('/:storeId/photos', async (c) => {
    const result = await storefrontService.listStorePhotos(c.req.param('storeId'));
    return c.json(result);
  });

  app.delete('/:storeId/photos', async (c) => {
    const body = await parseJsonBody(
      c,
      z.object({ fileKey: z.string().trim().min(1) }),
    );
    const result = await storefrontService.deleteStorePhoto(
      c.req.param('storeId'),
      body.fileKey,
    );
    return c.json(result);
  });

  app.get('/:slug/products', async (c) => {
    const result = await storefrontService.getStoreProducts(c.req.param('slug'));
    c.header('Cache-Control', 'public, s-maxage=60, stale-while-revalidate=300');
    return c.json(result);
  });

  app.get('/:slug', async (c) => {
    const result = await storefrontService.getStoreBySlug(c.req.param('slug'));
    c.header('Cache-Control', 'public, s-maxage=60, stale-while-revalidate=300');
    return c.json(result);
  });

  app.post('/:storeId/upload-url', async (c) => {
    const body = await parseOptionalJsonBody(c, uploadUrlSchema);
    const result = await storefrontService.getPhotoUploadUrl(
      c.req.param('storeId'),
      body.contentType,
    );
    return c.json(result, 201);
  });

  app.patch('/:storeId', async (c) => {
    const dto = await parseJsonBody(c, updateStorefrontSchema);
    const result = await storefrontService.updateStorefront(c.req.param('storeId'), dto);
    return c.json(result);
  });

  return app;
}
