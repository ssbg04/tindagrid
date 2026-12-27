import { Hono } from 'hono';
import { parseJsonBody } from '../../lib/http.js';
import type { AppDeps, AppEnv } from '../../types.js';
import { contributeBarcodeSchema, contributeBatchSchema } from './catalog.schema.js';
import { createCatalogService } from './catalog.service.js';

export function createCatalogRoutes({ db }: AppDeps) {
  const app = new Hono<AppEnv>();
  const catalogService = createCatalogService(db);

  app.get('/', (c) =>
    c.json({
      service: 'catalog',
      status: 'online',
      description: 'Master Philippine Barcode & Crowdsourced Product Catalog',
      endpoints: [
        'GET /catalog/barcode/:barcode',
        'POST /catalog/barcode/contribute',
        'POST /catalog/barcode/contribute-batch',
        'GET /catalog/search?q=...',
      ],
    }),
  );

  app.get('/health', (c) => c.json({ status: 'ok', service: 'catalog' }));

  app.get('/barcode/:barcode', async (c) => {
    const result = await catalogService.lookupBarcode(c.req.param('barcode'));
    return c.json(result);
  });

  app.post('/barcode/contribute', async (c) => {
    const dto = await parseJsonBody(c, contributeBarcodeSchema);
    const result = await catalogService.contributeBarcode(dto);
    return c.json(result, 201);
  });

  app.post('/barcode/contribute-batch', async (c) => {
    const dto = await parseJsonBody(c, contributeBatchSchema);
    const result = await catalogService.contributeBatch(dto.items);
    return c.json(result, 201);
  });

  app.get('/search', async (c) => {
    const query = c.req.query('q') || '';
    const results = await catalogService.searchCatalog(query);
    return c.json(results);
  });

  return app;
}
