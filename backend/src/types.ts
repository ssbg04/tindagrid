import type { AppConfig } from './config/env.js';
import type { DatabaseClient } from './lib/db.js';
import type { MerchantTokenPayload } from './lib/jwt.js';
import type { R2Storage } from './lib/r2.js';

export interface B2bClientContext {
  id: string;
  clientName: string;
  tier: string;
  rateLimit: number;
}

export interface AppEnv {
  Variables: {
    merchant: MerchantTokenPayload;
    b2bClient: B2bClientContext;
  };
}

export interface AppDeps {
  db: DatabaseClient;
  r2: R2Storage;
  config: AppConfig;
}
