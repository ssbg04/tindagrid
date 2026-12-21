import { vi } from 'vitest';
import { createApp } from '../src/app.js';
import type { AppConfig } from '../src/config/env.js';
import type { BetterAuthInstance } from '../src/lib/better-auth.js';
import type { DatabaseClient } from '../src/lib/db.js';
import type { R2Storage } from '../src/lib/r2.js';

export const testConfig: AppConfig = {
  NODE_ENV: 'test',
  PORT: 3000,
  DATABASE_URL: 'postgresql://test:test@localhost:5432/tindagrid_test',
  JWT_SECRET: 'test_secret_key_for_vitest',
  JWT_EXPIRES_IN: '30d',
  BETTER_AUTH_SECRET: 'test_better_auth_secret_32_characters_min',
  BETTER_AUTH_URL: 'http://localhost:3000',
  TRUSTED_ORIGINS: 'https://tindagrid.us.ci,http://localhost:3000',
  CLOUDFLARE_R2_BUCKET_NAME: 'tindagrid-storefronts',
  CLOUDFLARE_R2_PUBLIC_URL: 'https://cdn.tindagrid.test',
};

export function createMockDb() {
  return {
    $queryRaw: vi.fn().mockResolvedValue([{ '?column?': 1 }]),
    $queryRawUnsafe: vi.fn().mockResolvedValue([]),
    $connect: vi.fn().mockResolvedValue(undefined),
    $disconnect: vi.fn().mockResolvedValue(undefined),
    merchant: {
      findUnique: vi.fn(),
      create: vi.fn(),
      update: vi.fn(),
    },
    store: {
      findUnique: vi.fn(),
      findFirst: vi.fn(),
      findMany: vi.fn(),
      update: vi.fn(),
    },
    product: {
      findUnique: vi.fn(),
      findMany: vi.fn(),
      create: vi.fn(),
      update: vi.fn(),
      count: vi.fn(),
    },
    globalBarcode: {
      findUnique: vi.fn(),
      findMany: vi.fn().mockResolvedValue([]),
      create: vi.fn(),
      update: vi.fn(),
    },
    sale: {
      findFirst: vi.fn(),
      findMany: vi.fn(),
      create: vi.fn(),
    },
    debt: {
      findFirst: vi.fn(),
      findMany: vi.fn(),
      create: vi.fn(),
      update: vi.fn(),
    },
    gcashLedger: {
      findFirst: vi.fn(),
      findMany: vi.fn(),
      create: vi.fn(),
    },
    b2bApiKey: {
      create: vi.fn(),
      findUnique: vi.fn(),
    },
  };
}

export function createMockR2(): R2Storage {
  return {
    getPresignedUploadUrl: vi.fn().mockResolvedValue({
      uploadUrl: 'https://upload.r2.test/storefronts/store-1/cover.webp',
      publicUrl: 'https://cdn.tindagrid.test/storefronts/store-1/cover.webp',
      fileKey: 'storefronts/store-1/cover.webp',
    }),
  };
}

export function createMockAuth() {
  return {
    handler: vi.fn().mockResolvedValue(
      new Response(JSON.stringify({ ok: true }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      }),
    ),
    api: {
      getSession: vi.fn().mockResolvedValue(null),
    },
  };
}

export function createTestApp(overrides?: {
  db?: ReturnType<typeof createMockDb>;
  r2?: R2Storage;
  auth?: ReturnType<typeof createMockAuth>;
  config?: Partial<AppConfig>;
}) {
  const db = overrides?.db ?? createMockDb();
  const r2 = overrides?.r2 ?? createMockR2();
  const auth = overrides?.auth ?? createMockAuth();
  const config: AppConfig = { ...testConfig, ...overrides?.config };
  const app = createApp({
    db: db as unknown as DatabaseClient,
    r2,
    auth: auth as unknown as BetterAuthInstance,
    config,
  });
  return { app, db, r2, auth, config };
}
