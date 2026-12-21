import { createHash } from 'node:crypto';
import type { MiddlewareHandler } from 'hono';
import type { DatabaseClient } from '../lib/db.js';
import { forbidden, unauthorized } from '../lib/errors.js';
import type { AppEnv } from '../types.js';

export function requireB2bApiKey(db: DatabaseClient): MiddlewareHandler<AppEnv> {
  return async (c, next) => {
    const apiKey = c.req.header('x-api-key') || c.req.query('api_key');

    if (!apiKey || typeof apiKey !== 'string') {
      throw unauthorized(
        'Missing or invalid X-API-Key header. Access to B2B FMCG data feeds requires an authorized key.',
      );
    }

    const hashedKey = createHash('sha256').update(apiKey.trim()).digest('hex');

    const keyRecord = await db.b2bApiKey.findUnique({
      where: { apiKeyHash: hashedKey },
    });

    if (!keyRecord) {
      throw unauthorized('Invalid B2B API Key provided.');
    }

    if (!keyRecord.isActive) {
      throw forbidden('This B2B API Key has been suspended or deactivated.');
    }

    c.set('b2bClient', {
      id: keyRecord.id,
      clientName: keyRecord.clientName,
      tier: keyRecord.tier,
      rateLimit: keyRecord.rateLimit,
    });

    await next();
  };
}
