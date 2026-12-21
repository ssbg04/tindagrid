import type { MiddlewareHandler } from 'hono';

export interface RateLimitOptions {
  limit: number;
  windowMs?: number;
}

interface RateRecord {
  timestamps: number[];
}

export function rateLimit({ limit, windowMs = 60_000 }: RateLimitOptions): MiddlewareHandler {
  const hits = new Map<string, RateRecord>();
  const cleanupMs = Math.max(windowMs * 2, 120_000);

  const timer = setInterval(() => {
    const now = Date.now();
    for (const [key, record] of hits.entries()) {
      record.timestamps = record.timestamps.filter((ts) => now - ts < windowMs);
      if (record.timestamps.length === 0) {
        hits.delete(key);
      }
    }
  }, cleanupMs);
  timer.unref?.();

  return async (c, next) => {
    const ip =
      c.req.header('cf-connecting-ip') ||
      c.req.header('x-forwarded-for')?.split(',')[0]?.trim() ||
      'unknown-ip';
    const key = `${ip}:${c.req.path}`;
    const now = Date.now();

    let record = hits.get(key);
    if (!record) {
      record = { timestamps: [] };
      hits.set(key, record);
    }

    record.timestamps = record.timestamps.filter((ts) => now - ts < windowMs);

    if (record.timestamps.length >= limit) {
      const retryAfterSeconds = Math.ceil(windowMs / 1000);
      c.header('Retry-After', String(retryAfterSeconds));
      return c.json(
        {
          statusCode: 429,
          message: 'Too many requests. Please slow down.',
          retryAfterSeconds,
        },
        429,
      );
    }

    record.timestamps.push(now);
    c.header('X-RateLimit-Limit', String(limit));
    c.header('X-RateLimit-Remaining', String(limit - record.timestamps.length));

    await next();
  };
}
