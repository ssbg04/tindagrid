import { Hono } from 'hono';
import { notFound } from '../../lib/errors.js';
import { parseJsonBody } from '../../lib/http.js';
import { createR2Storage } from '../../lib/r2.js';
import { requireMerchantAuth } from '../../middleware/auth.js';
import type { AppDeps, AppEnv } from '../../types.js';
import {
  facebookAccessTokenSchema,
  googleAccessTokenSchema,
  loginSchema,
  recoverPinSchema,
  refreshTokenSchema,
  registerSchema,
} from './auth.schema.js';
import { createAuthService } from './auth.service.js';

export function createAuthRoutes({
  db,
  config,
  auth,
}: AppDeps & { auth: NonNullable<AppDeps['auth']> }) {
  const app = new Hono<AppEnv>();
  const authService = createAuthService(db, config);
  const authMiddleware = requireMerchantAuth({
    jwtSecret: config.JWT_SECRET,
    db,
    auth,
  });

  app.get('/me', authMiddleware, async (c) => {
    const merchantCtx = c.get('merchant');
    const authUser = c.get('authUser');

    const merchant = await db.merchant.findUnique({
      where: { id: merchantCtx.sub },
      include: { stores: true },
    });

    if (!merchant) {
      throw notFound('Hindi nahanap ang tindahan');
    }

    return c.json({
      authType: authUser ? 'better-auth' : 'jwt',
      user: authUser ?? null,
      merchant: {
        id: merchant.id,
        phone: merchant.phone,
        fullName: merchant.fullName,
        role: merchant.role,
        backupEmail: merchant.backupEmail,
        hasSecurityQuestion: Boolean(merchant.securityQuestion),
      },
      stores: merchant.stores,
    });
  });

  app.post('/register', async (c) => {
    const dto = await parseJsonBody(c, registerSchema);
    const result = await authService.register(dto);
    return c.json(result, 201);
  });

  app.post('/login', async (c) => {
    const dto = await parseJsonBody(c, loginSchema);
    const result = await authService.login(dto);
    return c.json(result, 200);
  });

  app.post('/recover-pin', async (c) => {
    const dto = await parseJsonBody(c, recoverPinSchema);
    const result = await authService.recoverPin(dto);
    return c.json(result, 200);
  });

  app.post('/refresh', async (c) => {
    const dto = await parseJsonBody(c, refreshTokenSchema);
    const result = await authService.refreshToken(dto.refreshToken);
    return c.json(result, 200);
  });

  app.post('/google-access-token', async (c) => {
    const dto = await parseJsonBody(c, googleAccessTokenSchema);
    const result = await authService.loginWithGoogleAccessToken(dto.accessToken);
    return c.json(result, 200);
  });

  app.post('/facebook-access-token', async (c) => {
    const dto = await parseJsonBody(c, facebookAccessTokenSchema);
    const result = await authService.loginWithFacebookAccessToken(dto.accessToken);
    return c.json(result, 200);
  });

  // Browser OAuth bridge for mobile/desktop apps (preserves Better Auth state cookie)
  app.get('/oauth/facebook', async (c) => {
    if (!config.FACEBOOK_CLIENT_ID || !config.FACEBOOK_CLIENT_SECRET) {
      return c.redirect(
        'tindagrid://auth-callback?error=Facebook%20OAuth%20not%20configured%20on%20server',
      );
    }

    const baseUrl = config.BETTER_AUTH_URL.replace(/\/$/, '');
    const startReq = new Request(`${baseUrl}/api/auth/sign-in/social`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        origin: baseUrl,
      },
      body: JSON.stringify({
        provider: 'facebook',
        callbackURL: `${baseUrl}/auth/oauth/complete`,
        disableRedirect: true,
      }),
    });

    const startRes = await auth.handler(startReq);
    const payload = (await startRes.json().catch(() => null)) as {
      url?: string;
      message?: string;
    } | null;

    if (!startRes.ok || !payload?.url) {
      const errMsg = encodeURIComponent(payload?.message ?? 'Facebook OAuth init failed');
      return c.redirect(`tindagrid://auth-callback?error=${errMsg}`);
    }

    const headers = new Headers({ Location: payload.url });
    const setCookies =
      typeof startRes.headers.getSetCookie === 'function'
        ? startRes.headers.getSetCookie()
        : startRes.headers.get('set-cookie')
          ? [startRes.headers.get('set-cookie')!]
          : [];
    for (const cookie of setCookies) {
      headers.append('Set-Cookie', cookie);
    }

    return new Response(null, { status: 302, headers });
  });

  // Completes browser OAuth by handing Better Auth bearer session token back to custom scheme
  app.get('/oauth/complete', async (c) => {
    const session = await auth.api.getSession({ headers: c.req.raw.headers });
    if (!session?.session?.token) {
      return c.redirect('tindagrid://auth-callback?error=OAuth%20session%20not%20found');
    }
    const token = encodeURIComponent(session.session.token);
    return c.redirect(`tindagrid://auth-callback?token=${token}`);
  });

  app.delete('/account', authMiddleware, async (c) => {
    const merchantCtx = c.get('merchant');
    const merchant = await db.merchant.findUnique({
      where: { id: merchantCtx.sub },
      include: { stores: true },
    });

    if (!merchant) {
      throw notFound('Hindi nahanap ang account');
    }

    let deletedPhotos = 0;
    const r2 = createR2Storage(config);
    for (const store of merchant.stores) {
      try {
        const objects = await r2.listObjects(`storefronts/${store.id}/`);
        for (const obj of objects) {
          await r2.deleteObject(obj.fileKey);
          deletedPhotos++;
        }
      } catch (err) {
        console.warn(`[Auth] R2 cleanup warning for store ${store.id}:`, err);
      }
    }

    await db.merchant.delete({ where: { id: merchant.id } });

    if (merchant.userId) {
      try {
        await db.user.delete({ where: { id: merchant.userId } });
      } catch (err) {
        console.warn(`[Auth] Better Auth user cleanup warning for ${merchant.userId}:`, err);
      }
    }

    return c.json({
      success: true,
      deletedStores: merchant.stores.length,
      deletedPhotos,
    });
  });

  return app;
}
