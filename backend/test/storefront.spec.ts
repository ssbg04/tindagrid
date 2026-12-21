import { describe, expect, it } from 'vitest';
import { createTestApp } from './helpers.js';

describe('Storefront routes (/storefront)', () => {
  it('returns info and health endpoints', async () => {
    const { app } = createTestApp();
    const infoRes = await app.request('/storefront');
    expect(infoRes.status).toBe(200);
    expect(((await infoRes.json()) as any).service).toBe('storefront');

    const healthRes = await app.request('/storefront/health');
    expect(healthRes.status).toBe(200);
    expect(await healthRes.json()).toEqual({ status: 'ok', service: 'storefront' });
  });

  it('returns public store profile and 404 when private or missing', async () => {
    const { app, db } = createTestApp();
    db.store.findUnique.mockResolvedValueOnce({
      id: 'store-123',
      name: "Aling Nena's Sari-Sari Store",
      slug: 'aling-nena',
      address: 'Brgy 174, Caloocan',
      latitude: 14.7566,
      longitude: 121.045,
      photoUrl: 'https://cdn.tindagrid.test/aling-nena.webp',
      isPublic: true,
      merchant: { fullName: 'Nena Santos', phone: '09171234567' },
      createdAt: new Date(),
    });

    const okRes = await app.request('/storefront/aling-nena');
    expect(okRes.status).toBe(200);
    const body = (await okRes.json()) as any;
    expect(body.merchantName).toBe('Nena Santos');
    expect(body.isPublic).toBe(true);

    db.store.findUnique.mockResolvedValueOnce(null);
    const notFoundRes = await app.request('/storefront/unknown');
    expect(notFoundRes.status).toBe(404);
  });

  it('returns active in-stock products for public store', async () => {
    const { app, db } = createTestApp();
    db.store.findUnique.mockResolvedValue({ id: 'store-123', isPublic: true });
    db.product.findMany.mockResolvedValue([
      {
        id: 'prod-1',
        barcode: '4800016644802',
        name: 'Lucky Me Pancit Canton Original',
        sellingPrice: 15,
        currentStock: 25,
        isTingi: false,
      },
    ]);

    const res = await app.request('/storefront/aling-nena/products');
    expect(res.status).toBe(200);
    const body = (await res.json()) as any;
    expect(body.totalItems).toBe(1);
    expect(body.products[0].name).toBe('Lucky Me Pancit Canton Original');
  });

  it('finds nearby stores via PostGIS and falls back to Haversine', async () => {
    const { app, db } = createTestApp();
    db.$queryRawUnsafe.mockResolvedValueOnce([
      {
        id: 'store-1',
        name: "Aling Nena's Sari-Sari Store",
        slug: 'aling-nena',
        address: 'Brgy 174, Caloocan',
        latitude: 14.7566,
        longitude: 121.045,
        photoUrl: null,
        isPublic: true,
        distanceMeters: 450.5,
      },
    ]);

    const postgisRes = await app.request(
      '/storefront/nearby?lat=14.756&lng=121.045&radiusMeters=2000&limit=10',
    );
    expect(postgisRes.status).toBe(200);
    expect(postgisRes.headers.get('x-ratelimit-limit')).toBe('60');
    const stores = (await postgisRes.json()) as any[];
    expect(stores).toHaveLength(1);
    expect(stores[0].distanceMeters).toBe(450.5);

    db.$queryRawUnsafe.mockRejectedValueOnce(new Error('PostGIS not enabled'));
    db.store.findMany.mockResolvedValueOnce([
      {
        id: 'store-2',
        name: 'Kanto Store',
        slug: 'kanto-store',
        address: 'Caloocan',
        latitude: 14.7566,
        longitude: 121.045,
        photoUrl: null,
        isPublic: true,
      },
    ]);

    const fallbackRes = await app.request(
      '/storefront/nearby?lat=14.756&lng=121.045&radiusMeters=2000',
    );
    expect(fallbackRes.status).toBe(200);
    const fallbackStores = (await fallbackRes.json()) as any[];
    expect(fallbackStores).toHaveLength(1);
    expect(fallbackStores[0].slug).toBe('kanto-store');
  });

  it('generates R2 presigned upload URL and updates storefront profile', async () => {
    const { app, db } = createTestApp();
    db.store.findUnique.mockResolvedValue({ id: 'store-123' });
    db.store.update.mockResolvedValue({
      id: 'store-123',
      name: 'Updated Store',
      slug: 'updated-store',
      isPublic: true,
    });

    const uploadRes = await app.request('/storefront/store-123/upload-url', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ contentType: 'image/webp' }),
    });
    expect(uploadRes.status).toBe(201);
    const uploadBody = (await uploadRes.json()) as any;
    expect(uploadBody.uploadUrl).toContain('upload.r2.test');

    const patchRes = await app.request('/storefront/store-123', {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ name: 'Updated Store', isPublic: true }),
    });
    expect(patchRes.status).toBe(200);
    const patchBody = (await patchRes.json()) as any;
    expect(patchBody.store.isPublic).toBe(true);
  });
});
