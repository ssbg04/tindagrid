import { describe, expect, it } from 'vitest';
import { createTestApp } from './helpers.js';

describe('Catalog routes (/catalog)', () => {
  it('returns info and health endpoints', async () => {
    const { app } = createTestApp();
    const infoRes = await app.request('/catalog');
    expect(infoRes.status).toBe(200);
    expect(((await infoRes.json()) as any).service).toBe('catalog');

    const healthRes = await app.request('/catalog/health');
    expect(healthRes.status).toBe(200);
    expect(await healthRes.json()).toEqual({ status: 'ok', service: 'catalog' });
  });

  it('looks up barcode from DB first and falls back to master seeds', async () => {
    const { app, db } = createTestApp();
    db.globalBarcode.findUnique.mockResolvedValueOnce({
      barcode: '4800016644819',
      name: 'Lucky Me! Instant Pancit Canton Original 80g',
      category: 'Noodles',
      defaultPrice: 18.0,
      verifiedCount: 154,
    });

    const dbRes = await app.request('/catalog/barcode/4800016644819');
    expect(dbRes.status).toBe(200);
    const dbBody = (await dbRes.json()) as any;
    expect(dbBody.found).toBe(true);
    expect(dbBody.source).toBe('neon_postgres');

    db.globalBarcode.findUnique.mockResolvedValueOnce(null);
    const seedRes = await app.request('/catalog/barcode/4800888137358');
    const seedBody = (await seedRes.json()) as any;
    expect(seedBody.found).toBe(true);
    expect(seedBody.source).toBe('philippines_master_seed');

    db.globalBarcode.findUnique.mockResolvedValueOnce(null);
    const missRes = await app.request('/catalog/barcode/9999999999999');
    const missBody = (await missRes.json()) as any;
    expect(missBody.found).toBe(false);
  });

  it('contributes a new barcode and searches catalog', async () => {
    const { app, db } = createTestApp();
    db.globalBarcode.findUnique.mockResolvedValue(null);
    db.globalBarcode.create.mockImplementation(({ data }: any) =>
      Promise.resolve({ ...data, verifiedCount: 1 }),
    );

    const contribRes = await app.request('/catalog/barcode/contribute', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        barcode: '4800019999999',
        name: 'Chocnut Peanut Bar 24s',
        category: 'Snacks',
        defaultPrice: 35.0,
      }),
    });
    expect(contribRes.status).toBe(201);
    const contribBody = (await contribRes.json()) as any;
    expect(contribBody.success).toBe(true);
    expect(contribBody.isNew).toBe(true);

    const searchRes = await app.request('/catalog/search?q=Pancit');
    expect(searchRes.status).toBe(200);
    const items = (await searchRes.json()) as any[];
    expect(items.length).toBeGreaterThan(0);
    expect(items.some((item) => item.name.includes('Pancit'))).toBe(true);
  });
});
