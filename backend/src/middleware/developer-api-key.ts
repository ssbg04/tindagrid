import { createHash } from 'node:crypto';
import type { MiddlewareHandler } from 'hono';
import type { DatabaseClient } from '../lib/db.js';
import { AppError, forbidden, unauthorized } from '../lib/errors.js';
import type { AppEnv } from '../types.js';

function getCurrentMonthKey(): string {
  const now = new Date();
  const yyyy = now.getUTCFullYear();
  const mm = String(now.getUTCMonth() + 1).padStart(2, '0');
  return `${yyyy}-${mm}`;
}

function extractDeveloperApiKey(rawHeader: string | undefined, authHeader: string | undefined): string | null {
  if (rawHeader && rawHeader.trim().length > 0) return rawHeader.trim();
  if (authHeader && authHeader.startsWith('Bearer tg_')) {
    return authHeader.slice('Bearer '.length).trim();
  }
  return null;
}

export function requireDeveloperApiKey(db: DatabaseClient): MiddlewareHandler<AppEnv> {
  return async (c, next) => {
    const rawKey = extractDeveloperApiKey(c.req.header('x-api-key'), c.req.header('authorization'));
    if (!rawKey) {
      throw unauthorized(
        'Missing API key. Pass X-API-Key: tg_live_... or Authorization: Bearer tg_live_...',
      );
    }

    const keyHash = createHash('sha256').update(rawKey).digest('hex');
    const keyRecord = await db.developerApiKey.findUnique({
      where: { keyHash },
    });

    if (!keyRecord) {
      throw unauthorized('Invalid Developer API key.');
    }
    if (!keyRecord.isActive) {
      throw forbidden('This Developer API key has been revoked or deactivated.');
    }

    const month = getCurrentMonthKey();

    // Check current usage before incrementing
    const existingUsage = await db.apiUsageMonthly.findUnique({
      where: { apiKeyId_month: { apiKeyId: keyRecord.id, month } },
    });
    const currentCount = existingUsage?.requestCount ?? 0;

    if (currentCount >= keyRecord.monthlyQuota) {
      c.header('X-RateLimit-Limit', String(keyRecord.monthlyQuota));
      c.header('X-RateLimit-Remaining', '0');
      c.header('X-RateLimit-Month', month);
      throw new AppError(
        429,
        `Monthly quota exceeded (${keyRecord.monthlyQuota} requests/month on ${keyRecord.tier} tier). Upgrade to Pro for 50,000 requests/month.`,
      );
    }

    const updatedUsage = await db.apiUsageMonthly.upsert({
      where: { apiKeyId_month: { apiKeyId: keyRecord.id, month } },
      create: { apiKeyId: keyRecord.id, month, requestCount: 1 },
      update: { requestCount: { increment: 1 } },
    });

    const remaining = Math.max(0, keyRecord.monthlyQuota - updatedUsage.requestCount);
    c.header('X-RateLimit-Limit', String(keyRecord.monthlyQuota));
    c.header('X-RateLimit-Remaining', String(remaining));
    c.header('X-RateLimit-Month', month);

    // Non-blocking lastUsedAt update
    void db.developerApiKey
      .update({
        where: { id: keyRecord.id },
        data: { lastUsedAt: new Date() },
      })
      .catch(() => {});

    c.set('developerClient', {
      id: keyRecord.id,
      merchantId: keyRecord.merchantId,
      name: keyRecord.name,
      tier: keyRecord.tier,
      monthlyQuota: keyRecord.monthlyQuota,
      usedThisMonth: updatedUsage.requestCount,
      month,
    });

    await next();
  };
}
