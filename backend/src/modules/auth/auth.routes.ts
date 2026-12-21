import { Hono } from 'hono';
import { parseJsonBody } from '../../lib/http.js';
import type { AppDeps, AppEnv } from '../../types.js';
import {
  loginSchema,
  recoverPinSchema,
  refreshTokenSchema,
  registerSchema,
} from './auth.schema.js';
import { createAuthService } from './auth.service.js';

export function createAuthRoutes({ db, config }: AppDeps) {
  const app = new Hono<AppEnv>();
  const authService = createAuthService(db, config);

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

  return app;
}
