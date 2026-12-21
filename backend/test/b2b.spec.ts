import { createHash } from 'node:crypto';
import { describe, expect, it } from 'vitest';
import { createTestApp } from './helpers.js';

describe('B2B Analytics routes (/b2b)', () => {
  const validApiKey = 'tg_live_test_partner_key_123456';
  const validApiKeyHash = createHash('sha256').update(validApiKey).digest('hex');

  it('returns info and health endpoints', async () => {
    const { app } = createTestApp();
    const infoRes = await app.request('/b2b');
    expect(infoRes.status).toBe(200);
    expect(((await infoRes.json()) as any).service).toBe('b2b');

    const healthRes = await app.request('/b2b/health');
    expect(healthRes.status).toBe(200);
    expect(await healthRes.json()).toEqual({ status: 'ok', service: 'b2b' });
  });

  it('generates a hashed partner API key', async () => {
    const { app, db } = createTestApp();
    db.b2bApiKey.create.mockResolvedValue({
      id: 'key-uuid-1',
      clientName: 'Unilever Philippines',
      tier: 'ENTERPRISE',
      rateLimit: 5000,
    });

    const res = await app.request('/b2b/keys/generate', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        clientName: 'Unilever Philippines',
        tier: 'ENTERPRISE',
        rateLimit: 5000,
      }),
    });

    expect(res.status).toBe(201);
    const body = (await res.json()) as any;
    expect(body.apiKey).toMatch(/^tg_live_/);
    expect(body.clientName).toBe('Unilever Philippines');
  });

  it('enforces X-API-Key authentication on insights routes', async () => {
    const { app, db } = createTestApp();

    const missingRes = await app.request('/b2b/insights/tingi-ratio');
    expect(missingRes.status).toBe(401);

    db.b2bApiKey.findUnique.mockResolvedValueOnce({
      id: 'key-1',
      clientName: 'Suspended Co',
      tier: 'STANDARD',
      rateLimit: 1000,
      isActive: false,
    });
    const suspendedRes = await app.request('/b2b/insights/tingi-ratio', {
      headers: { 'X-API-Key': validApiKey },
    });
    expect(suspendedRes.status).toBe(403);
  });

  it('aggregates brand velocity, pricing benchmarks, and tingi ratio', async () => {
    const { app, db } = createTestApp();
    db.b2bApiKey.findUnique.mockImplementation(({ where }: any) => {
      if (where.apiKeyHash === validApiKeyHash) {
        return Promise.resolve({
          id: 'key-1',
          clientName: 'Unilever Philippines',
          tier: 'ENTERPRISE',
          rateLimit: 5000,
          isActive: true,
        });
      }
      return Promise.resolve(null);
    });

    db.sale.findMany.mockResolvedValue([
      {
        items: [
          { name: 'Bear Brand Fortified 33g', category: 'Dairy', quantity: 10, price: 15 },
          { name: 'Nescafe Classic 2g', category: 'Coffee', quantity: 20, price: 5 },
        ],
        totalAmount: 250,
        createdAt: new Date(),
      },
      {
        items: [{ name: 'Nescafe Classic 2g', category: 'Coffee', quantity: 15, price: 5 }],
        totalAmount: 75,
        createdAt: new Date(),
      },
    ]);

    const velocityRes = await app.request('/b2b/insights/brand-velocity?limit=10', {
      headers: { 'X-API-Key': validApiKey },
    });
    expect(velocityRes.status).toBe(200);
    const velocity = (await velocityRes.json()) as any;
    expect(velocity.topVelocityProducts[0].productName).toBe('Nescafe Classic 2g');
    expect(velocity.topVelocityProducts[0].unitsSold).toBe(35);

    db.product.findMany.mockResolvedValue([
      {
        barcode: '4800016644802',
        name: 'Lucky Me Pancit Canton',
        category: 'Noodles',
        sellingPrice: 15,
        costPrice: 12,
        isTingi: false,
      },
      {
        barcode: '4800016644802',
        name: 'Lucky Me Pancit Canton',
        category: 'Noodles',
        sellingPrice: 16,
        costPrice: 13,
        isTingi: false,
      },
      {
        barcode: '4800016644802',
        name: 'Lucky Me Pancit Canton',
        category: 'Noodles',
        sellingPrice: 17,
        costPrice: 13,
        isTingi: false,
      },
    ]);

    const benchRes = await app.request(
      '/b2b/insights/pricing-benchmarks?barcode=4800016644802',
      { headers: { 'X-API-Key': validApiKey } },
    );
    expect(benchRes.status).toBe(200);
    const bench = (await benchRes.json()) as any;
    expect(bench.benchmarks[0]).toMatchObject({
      minPrice: 15,
      maxPrice: 17,
      avgPrice: 16,
      medianPrice: 16,
      sampleCount: 3,
    });

    db.product.count.mockResolvedValueOnce(100).mockResolvedValueOnce(45);
    const tingiRes = await app.request('/b2b/insights/tingi-ratio', {
      headers: { 'X-API-Key': validApiKey },
    });
    expect(tingiRes.status).toBe(200);
    const tingi = (await tingiRes.json()) as any;
    expect(tingi.tingiRatioPercentage).toBe(45);
    expect(tingi.insight).toContain('High micro-transaction portioning');
  });
});
