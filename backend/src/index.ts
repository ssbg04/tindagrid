import { serve } from '@hono/node-server';
import { createApp } from './app.js';
import { loadDotEnv, validateEnv } from './config/env.js';
import { createBetterAuth } from './lib/better-auth.js';
import { disconnectDb, getDbClient } from './lib/db.js';
import { createR2Storage } from './lib/r2.js';

loadDotEnv();
const config = validateEnv();
const db = getDbClient(config.DATABASE_URL);
const r2 = createR2Storage(config);
const auth = createBetterAuth(db, config);
const app = createApp({ db, r2, config, auth });

const server = serve(
  {
    fetch: app.fetch,
    port: config.PORT,
    hostname: '0.0.0.0',
  },
  (info) => {
    console.info(`TindaGrid Hono API listening on http://0.0.0.0:${info.port}`);
  },
);

void db.$connect().catch((err) => {
  console.warn('[DB] Initial connection warning (will retry on request):', err?.message ?? err);
});

async function shutdown(signal: string) {
  console.info(`Received ${signal}, shutting down gracefully...`);
  server.close();
  await disconnectDb();
  process.exit(0);
}

process.on('SIGINT', () => void shutdown('SIGINT'));
process.on('SIGTERM', () => void shutdown('SIGTERM'));
