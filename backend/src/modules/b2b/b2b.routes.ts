import { Hono } from 'hono';
import { parseJsonBody, parseQuery } from '../../lib/http.js';
import { requireB2bApiKey } from '../../middleware/b2b-api-key.js';
import { rateLimit } from '../../middleware/rate-limit.js';
import type { AppDeps, AppEnv } from '../../types.js';
import {
  brandVelocityQuerySchema,
  generateApiKeySchema,
  pricingBenchmarkQuerySchema,
} from './b2b.schema.js';
import { createB2bService } from './b2b.service.js';

export function createB2bRoutes({ db }: AppDeps) {
  const app = new Hono<AppEnv>();
  const b2bService = createB2bService(db);
  const apiKeyGuard = requireB2bApiKey(db);
  const insightsRateLimit = rateLimit({ limit: 120, windowMs: 60_000 });

  app.get('/', (c) =>
    c.json({
      service: 'b2b',
      status: 'online',
      description: 'Anonymized FMCG Market Share & Pricing Intelligence Engine',
      authMethod: 'HTTP Header X-API-Key: tg_live_...',
      endpoints: [
        'GET /b2b/insights/brand-velocity?category=...&limit=...',
        'GET /b2b/insights/pricing-benchmarks?barcode=...&category=...',
        'GET /b2b/insights/tingi-ratio',
        'POST /b2b/keys/generate',
      ],
    }),
  );

  app.get('/health', (c) => c.json({ status: 'ok', service: 'b2b' }));

  app.post('/keys/generate', async (c) => {
    const dto = await parseJsonBody(c, generateApiKeySchema);
    const result = await b2bService.generateApiKey(dto);
    return c.json(result, 201);
  });

  app.use('/insights/*', apiKeyGuard, insightsRateLimit);

  app.get('/insights/brand-velocity', async (c) => {
    const query = parseQuery(c, brandVelocityQuerySchema);
    const result = await b2bService.getBrandVelocity(query.category, query.limit);
    return c.json(result);
  });

  app.get('/insights/pricing-benchmarks', async (c) => {
    const query = parseQuery(c, pricingBenchmarkQuerySchema);
    const result = await b2bService.getPricingBenchmarks(
      query.barcode,
      query.category,
      query.limit,
    );
    return c.json(result);
  });

  app.get('/insights/tingi-ratio', async (c) => {
    const result = await b2bService.getTingiRatio();
    return c.json(result);
  });

  return app;
}
