import type { AppConfig } from './config/env.js';
import type { BetterAuthInstance, BetterAuthUser } from './lib/better-auth.js';
import type { DatabaseClient } from './lib/db.js';
import type { MerchantTokenPayload } from './lib/jwt.js';
import type { R2Storage } from './lib/r2.js';

export interface B2bClientContext {
  id: string;
  clientName: string;
  tier: string;
  rateLimit: number;
}

export interface DeveloperApiClientContext {
  id: string;
  merchantId: string;
  name: string;
  tier: string;
  monthlyQuota: number;
  usedThisMonth: number;
  month: string;
}

export interface AppEnv {
  Variables: {
    merchant: MerchantTokenPayload;
    authUser?: BetterAuthUser;
    b2bClient: B2bClientContext;
    developerClient: DeveloperApiClientContext;
  };
}

export interface AppDeps {
  db: DatabaseClient;
  r2: R2Storage;
  config: AppConfig;
  auth?: BetterAuthInstance;
}
