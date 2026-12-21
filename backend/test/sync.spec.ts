import { describe, expect, it } from 'vitest';
import { generateTokenPair } from '../src/lib/jwt.js';
import { createTestApp, testConfig } from './helpers.js';

describe('Sync routes (/sync)', () => {
  const merchant = { id: 'merchant-1', phone: '+639171234567', role: 'MERCHANT' };
  const { accessToken } = generateTokenPair(merchant, testConfig.JWT_SECRET, '30d');

  it('returns info and health endpoints', async () => {
    const { app } = createTestApp();
    const infoRes = await app.request('/sync');
    expect(infoRes.status).toBe(200);
    const info = (await infoRes.json()) as any;
    expect(info.service).toBe('sync');
    expect(info.status).toBe('online');

    const healthRes = await app.request('/sync/health');
    expect(healthRes.status).toBe(200);
    expect(await healthRes.json()).toEqual({ status: 'ok', service: 'sync' });
  });

  it('blocks /sync/push without Bearer token', async () => {
    const { app } = createTestApp();
    const res = await app.request('/sync/push', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ storeId: null, mutations: [] }),
    });
    expect(res.status).toBe(401);
  });

  it('pushes mutations with null storeId and detects LWW product conflict', async () => {
    const { app, db } = createTestApp();
    db.store.findFirst.mockResolvedValue({
      id: 'store-1',
      name: 'My Store',
      slug: 'my-store',
    });
    db.product.findUnique.mockResolvedValue({
      id: 'prod-1',
      storeId: 'store-1',
      name: 'Server Product',
      updatedAt: new Date('2026-12-20T12:00:00.000Z'),
    });
    db.sale.findFirst.mockResolvedValue(null);
    db.sale.create.mockResolvedValue({ id: 'sale-1' });

    const res = await app.request('/sync/push', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${accessToken}`,
      },
      body: JSON.stringify({
        storeId: null,
        mutations: [
          {
            id: 'mut-1',
            entityTable: 'products',
            entityId: 'prod-1',
            operation: 'UPDATE',
            payload: {
              id: 'prod-1',
              name: 'Older Client Product',
              updatedAt: '2026-12-19T12:00:00.000Z',
            },
          },
          {
            id: 'mut-2',
            entityTable: 'sales',
            entityId: 'sale-1',
            operation: 'INSERT',
            payload: {
              id: 'sale-1',
              totalAmount: 150,
              totalProfit: 30,
              paymentMethod: 'cash',
            },
          },
        ],
      }),
    });

    expect(res.status).toBe(200);
    const body = (await res.json()) as any;
    expect(body.success).toBe(true);
    expect(body.syncedCount).toBe(2);
    expect(body.syncedIds).toEqual(['mut-1', 'mut-2']);
    expect(body.conflicts).toHaveLength(1);
    expect(body.conflicts[0].resolution).toBe('SERVER_WINS');
  });

  it('pulls deltas and restores full store snapshot', async () => {
    const { app, db } = createTestApp();
    db.store.findFirst.mockResolvedValue({
      id: 'store-1',
      name: 'My Store',
      slug: 'my-store',
      address: 'Manila',
      isPublic: true,
    });
    db.product.findMany.mockResolvedValue([{ id: 'p1', name: 'Canton' }]);
    db.sale.findMany.mockResolvedValue([]);
    db.debt.findMany.mockResolvedValue([]);
    db.gcashLedger.findMany.mockResolvedValue([]);

    const pullRes = await app.request('/sync/pull?since=2026-01-01T00:00:00.000Z', {
      headers: { Authorization: `Bearer ${accessToken}` },
    });
    expect(pullRes.status).toBe(200);
    const pullBody = (await pullRes.json()) as any;
    expect(pullBody.products).toHaveLength(1);

    const restoreRes = await app.request('/sync/restore', {
      headers: { Authorization: `Bearer ${accessToken}` },
    });
    expect(restoreRes.status).toBe(200);
    const restoreBody = (await restoreRes.json()) as any;
    expect(restoreBody.success).toBe(true);
    expect(restoreBody.counts.products).toBe(1);
  });

  it('manages companion scanner lifecycle (session -> scan -> poll)', async () => {
    const { app } = createTestApp();

    const sessionRes = await app.request('/sync/companion/session', {
      method: 'POST',
    });
    expect(sessionRes.status).toBe(201);
    const session = (await sessionRes.json()) as any;
    expect(session.success).toBe(true);
    expect(session.pairingCode).toMatch(/^SCAN-\d{4}$/);

    const scanRes = await app.request('/sync/companion/scan', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        sessionId: session.pairingCode,
        barcode: '4800016644819',
      }),
    });
    expect(scanRes.status).toBe(201);
    const scan = (await scanRes.json()) as any;
    expect(scan.barcode).toBe('4800016644819');

    const pollRes = await app.request(
      `/sync/companion/poll?sessionId=${encodeURIComponent(session.sessionId)}`,
    );
    expect(pollRes.status).toBe(200);
    const poll = (await pollRes.json()) as any;
    expect(poll.newScans).toHaveLength(1);
    expect(poll.newScans[0].barcode).toBe('4800016644819');

    const pollAfterRes = await app.request(
      `/sync/companion/poll?sessionId=${encodeURIComponent(session.sessionId)}&sinceScanId=${encodeURIComponent(scan.scanId)}`,
    );
    const pollAfter = (await pollAfterRes.json()) as any;
    expect(pollAfter.newScans).toHaveLength(0);
  });
});
