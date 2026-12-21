import type { MiddlewareHandler } from 'hono';
import { unauthorized } from '../lib/errors.js';
import { verifyJwtToken } from '../lib/jwt.js';
import type { AppEnv } from '../types.js';

export function requireMerchantAuth(jwtSecret: string): MiddlewareHandler<AppEnv> {
  return async (c, next) => {
    const authHeader = c.req.header('authorization');
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      throw unauthorized(
        'Kailangan ng valid session token para mag-sync sa Neon cloud.',
      );
    }

    const token = authHeader.slice('Bearer '.length).trim();
    try {
      const payload = verifyJwtToken(token, jwtSecret);
      c.set('merchant', payload);
    } catch {
      throw unauthorized(
        'Expired o imbalidong session token. Paki-login muli sa Tindahan PIN.',
      );
    }

    await next();
  };
}
