import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { z } from 'zod';

const DEFAULT_JWT_SECRET = 'tindagrid_super_secret_jwt_key_change_in_production';

const envSchema = z.object({
  NODE_ENV: z.enum(['development', 'production', 'test']).default('development'),
  PORT: z.coerce.number().int().positive().default(3000),
  DATABASE_URL: z.string().min(1, 'DATABASE_URL is required'),
  JWT_SECRET: z.string().min(1).default(DEFAULT_JWT_SECRET),
  JWT_EXPIRES_IN: z.string().min(1).default('30d'),
  BETTER_AUTH_SECRET: z.string().optional(),
  BETTER_AUTH_URL: z.string().url().default('http://localhost:3000'),
  GOOGLE_CLIENT_ID: z.string().optional(),
  GOOGLE_CLIENT_SECRET: z.string().optional(),
  FACEBOOK_CLIENT_ID: z.string().optional(),
  FACEBOOK_CLIENT_SECRET: z.string().optional(),
  TRUSTED_ORIGINS: z
    .string()
    .default('https://tindagrid.us.ci,https://tindagrid-api.fly.dev,http://localhost:3000'),
  CLOUDFLARE_R2_ACCOUNT_ID: z.string().optional(),
  CLOUDFLARE_R2_ACCESS_KEY_ID: z.string().optional(),
  CLOUDFLARE_R2_SECRET_ACCESS_KEY: z.string().optional(),
  CLOUDFLARE_R2_BUCKET_NAME: z.string().default('tindagrid-storefronts'),
  CLOUDFLARE_R2_PUBLIC_URL: z.string().default(''),
});

export type AppConfig = z.infer<typeof envSchema>;

export function loadDotEnv(envPath = resolve(process.cwd(), '.env')): void {
  if (!existsSync(envPath)) return;
  if (typeof process.loadEnvFile === 'function') {
    process.loadEnvFile(envPath);
  }
}

export function validateEnv(rawEnv: Record<string, string | undefined> = process.env): AppConfig {
  const result = envSchema.safeParse(rawEnv);
  if (!result.success) {
    const details = result.error.issues
      .map((issue) => `${issue.path.join('.') || 'env'}: ${issue.message}`)
      .join('; ');
    throw new Error(`[TindaGrid Config Error] ${details}`);
  }
  return result.data;
}

export { DEFAULT_JWT_SECRET };
