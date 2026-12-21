import { describe, expect, it } from 'vitest';
import { createTestApp } from './helpers.js';

describe('App core routes', () => {
  it('returns Hello World on GET /', async () => {
    const { app } = createTestApp();
    const res = await app.request('/');
    expect(res.status).toBe(200);
    expect(await res.text()).toBe('Hello World!');
  });

  it('returns ok health status when DB responds', async () => {
    const { app } = createTestApp();
    const res = await app.request('/health');
    expect(res.status).toBe(200);
    const body = (await res.json()) as any;
    expect(body.status).toBe('ok');
    expect(body.service).toBe('tindagrid-api');
    expect(body.runtime).toBe('hono-node');
    expect(body.database).toBe('connected');
    expect(body.modules).toMatchObject({
      auth: 'active (/auth)',
      sync: 'active (/sync)',
      catalog: 'active (/catalog)',
      storefront: 'active (/storefront)',
      b2b: 'active (/b2b)',
    });
  });

  it('returns degraded health status when DB query fails', async () => {
    const { app, db } = createTestApp();
    db.$queryRaw.mockRejectedValueOnce(new Error('connection refused'));
    const res = await app.request('/health');
    expect(res.status).toBe(200);
    const body = (await res.json()) as any;
    expect(body.status).toBe('degraded');
    expect(body.database).toContain('disconnected');
  });

  it('returns structured 404 JSON for unknown routes', async () => {
    const { app } = createTestApp();
    const res = await app.request('/does-not-exist');
    expect(res.status).toBe(404);
    const body = (await res.json()) as any;
    expect(body.statusCode).toBe(404);
    expect(body.message).toContain('/does-not-exist');
  });

  it('includes CORS headers on preflight OPTIONS', async () => {
    const { app } = createTestApp();
    const res = await app.request('/health', {
      method: 'OPTIONS',
      headers: {
        Origin: 'https://tindagrid.us.ci',
        'Access-Control-Request-Method': 'GET',
      },
    });
    expect(res.status).toBe(204);
    expect(res.headers.get('access-control-allow-origin')).toBe('https://tindagrid.us.ci');
  });
});
