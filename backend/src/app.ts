import { Hono } from 'hono';
import { cors } from 'hono/cors';
import { createBetterAuth } from './lib/better-auth.js';
import { AppError } from './lib/errors.js';
import { requestLogger } from './middleware/logger.js';
import { createAuthRoutes } from './modules/auth/auth.routes.js';
import { createB2bRoutes } from './modules/b2b/b2b.routes.js';
import { createCatalogRoutes } from './modules/catalog/catalog.routes.js';
import {
  createDeveloperPortalRoutes,
  createPublicCatalogV1Routes,
} from './modules/developer/developer.routes.js';
import { createStorefrontRoutes } from './modules/storefront/storefront.routes.js';
import { createSyncRoutes } from './modules/sync/sync.routes.js';
import type { AppDeps, AppEnv } from './types.js';

export function createApp(deps: AppDeps) {
  const app = new Hono<AppEnv>();
  const auth = deps.auth ?? createBetterAuth(deps.db, deps.config);
  const resolvedDeps = { ...deps, auth };

  app.use(
    '*',
    cors({
      origin: (origin) => origin || '*',
      allowMethods: ['GET', 'HEAD', 'PUT', 'PATCH', 'POST', 'DELETE', 'OPTIONS'],
      allowHeaders: ['Content-Type', 'Authorization', 'X-API-Key'],
      exposeHeaders: [
        'X-RateLimit-Limit',
        'X-RateLimit-Remaining',
        'X-RateLimit-Month',
        'Retry-After',
        'set-auth-token',
      ],
      credentials: true,
    }),
  );

  if (deps.config.NODE_ENV !== 'test') {
    app.use('*', requestLogger());
  }

  app.get('/', (c) => c.text('Hello World!'));

  app.get('/health', async (c) => {
    let dbStatus = 'connected';
    try {
      await deps.db.$queryRaw`SELECT 1`;
    } catch (err: any) {
      dbStatus = `disconnected: ${err?.message ?? 'unknown error'}`;
    }

    return c.json({
      status: dbStatus === 'connected' ? 'ok' : 'degraded',
      service: 'tindagrid-api',
      runtime: 'hono-node',
      database: dbStatus,
      modules: {
        auth: 'active (/auth)',
        betterAuth: 'active (/api/auth/*)',
        sync: 'active (/sync)',
        catalog: 'active (/catalog)',
        storefront: 'active (/storefront)',
        b2b: 'active (/b2b)',
        developer: 'active (/developer/keys, /v1/catalog)',
      },
      timestamp: new Date().toISOString(),
    });
  });

  // Better Auth OAuth + Email/Password endpoints (/api/auth/*)
  app.on(['POST', 'GET'], '/api/auth/*', (c) => auth.handler(c.req.raw));

  app.route('/auth', createAuthRoutes(resolvedDeps));
  app.route('/sync', createSyncRoutes(resolvedDeps));
  app.route('/catalog', createCatalogRoutes(resolvedDeps));
  app.route('/storefront', createStorefrontRoutes(resolvedDeps));
  app.route('/b2b', createB2bRoutes(resolvedDeps));
  app.route('/developer', createDeveloperPortalRoutes(resolvedDeps));
  app.route('/v1/catalog', createPublicCatalogV1Routes(resolvedDeps));

  app.notFound((c) =>
    c.json(
      {
        statusCode: 404,
        message: `Route ${c.req.method} ${c.req.path} not found.`,
      },
      404,
    ),
  );

  app.onError((err, c) => {
    if (err instanceof AppError) {
      return c.json(
        {
          statusCode: err.statusCode,
          message: err.message,
          ...(err.details !== undefined ? { details: err.details } : {}),
        },
        err.statusCode,
      );
    }

    console.error('[Unhandled Error]', err);
    return c.json(
      {
        statusCode: 500,
        message: 'Internal server error',
      },
      500,
    );
  });

  return app;
}
