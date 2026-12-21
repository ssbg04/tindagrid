import type { MiddlewareHandler } from 'hono';
import {
  type BetterAuthInstance,
  resolveOrCreateMerchantForUser,
} from '../lib/better-auth.js';
import type { DatabaseClient } from '../lib/db.js';
import { unauthorized } from '../lib/errors.js';
import { verifyJwtToken } from '../lib/jwt.js';
import type { AppEnv } from '../types.js';

export interface MerchantAuthDeps {
  jwtSecret: string;
  db: DatabaseClient;
  auth: BetterAuthInstance;
}

/**
 * Accepts either:
 * 1. Legacy Phone+PIN Merchant JWT (`Authorization: Bearer <jwt>`)
 * 2. Better Auth session (cookie or `Authorization: Bearer <session_token>` via bearer plugin)
 */
export function requireMerchantAuth({
  jwtSecret,
  db,
  auth,
}: MerchantAuthDeps): MiddlewareHandler<AppEnv> {
  return async (c, next) => {
    const authHeader = c.req.header('authorization');
    const bearerToken =
      authHeader && authHeader.startsWith('Bearer ')
        ? authHeader.slice('Bearer '.length).trim()
        : null;

    // 1. Fast-path: legacy Merchant JWT
    if (bearerToken) {
      try {
        const payload = verifyJwtToken(bearerToken, jwtSecret);
        c.set('merchant', payload);
        await next();
        return;
      } catch {
        // Fall through to Better Auth session verification (bearer session token)
      }
    }

    // 2. Better Auth session (cookie or bearer session token)
    try {
      const session = await auth.api.getSession({ headers: c.req.raw.headers });
      if (session?.user) {
        const merchant = await resolveOrCreateMerchantForUser(db, session.user);
        c.set('authUser', session.user);
        c.set('merchant', {
          sub: merchant.id,
          phone: merchant.phone ?? undefined,
          role: merchant.role,
        });
        await next();
        return;
      }
    } catch {
      // Treat as unauthenticated
    }

    if (!bearerToken && !c.req.header('cookie')) {
      throw unauthorized(
        'Kailangan ng valid session token para mag-sync sa Neon cloud.',
      );
    }

    throw unauthorized(
      'Expired o imbalidong session token. Paki-login muli sa Tindahan PIN o OAuth account.',
    );
  };
}
