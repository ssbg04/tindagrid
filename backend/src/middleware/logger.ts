import type { MiddlewareHandler } from 'hono';

export function requestLogger(): MiddlewareHandler {
  return async (c, next) => {
    const start = Date.now();
    await next();
    const elapsed = Date.now() - start;
    const ip =
      c.req.header('cf-connecting-ip') ||
      c.req.header('x-forwarded-for')?.split(',')[0]?.trim() ||
      'unknown';
    const userAgent = (c.req.header('user-agent') || '').slice(0, 40);
    console.info(
      `[HTTP] [${c.req.method}] ${c.req.path} ${c.res.status} - ${elapsed}ms - IP: ${ip} [${userAgent}]`,
    );
  };
}
