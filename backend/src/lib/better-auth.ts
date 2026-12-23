import { betterAuth } from 'better-auth';
import { prismaAdapter } from 'better-auth/adapters/prisma';
import { bearer } from 'better-auth/plugins';
import type { AppConfig } from '../config/env.js';
import type { DatabaseClient } from './db.js';

export interface BetterAuthUser {
  id: string;
  email: string;
  name?: string | null;
  image?: string | null;
}

export interface BetterAuthSessionResult {
  user: BetterAuthUser;
  session: {
    id: string;
    userId: string;
    token: string;
    expiresAt: Date;
  };
}

export interface BetterAuthInstance {
  handler(request: Request): Promise<Response>;
  api: {
    getSession(input: { headers: Headers }): Promise<BetterAuthSessionResult | null>;
  };
}

export function createBetterAuth(db: DatabaseClient, config: AppConfig): BetterAuthInstance {
  const trustedOrigins = config.TRUSTED_ORIGINS.split(',')
    .map((origin) => origin.trim())
    .filter(Boolean);

  const googleEnabled = Boolean(config.GOOGLE_CLIENT_ID && config.GOOGLE_CLIENT_SECRET);
  const facebookEnabled = Boolean(config.FACEBOOK_CLIENT_ID && config.FACEBOOK_CLIENT_SECRET);

  const socialProviders: Record<string, { clientId: string; clientSecret: string }> = {};
  if (googleEnabled) {
    socialProviders.google = {
      clientId: config.GOOGLE_CLIENT_ID!,
      clientSecret: config.GOOGLE_CLIENT_SECRET!,
    };
  }
  if (facebookEnabled) {
    socialProviders.facebook = {
      clientId: config.FACEBOOK_CLIENT_ID!,
      clientSecret: config.FACEBOOK_CLIENT_SECRET!,
    };
  }

  const auth = betterAuth({
    secret: config.BETTER_AUTH_SECRET || config.JWT_SECRET,
    baseURL: config.BETTER_AUTH_URL,
    basePath: '/api/auth',
    database: prismaAdapter(db, {
      provider: 'postgresql',
    }),
    emailAndPassword: {
      enabled: true,
    },
    ...(Object.keys(socialProviders).length > 0 ? { socialProviders } : {}),
    plugins: [bearer()],
    trustedOrigins,
  });

  return auth as unknown as BetterAuthInstance;
}

function buildDefaultSlug(name: string): string {
  const baseSlug = name
    .toLowerCase()
    .replace(/[^a-z0-9]/g, '-')
    .replace(/-+/g, '-')
    .replace(/^-|-$/g, '');
  const randomSuffix = Math.random().toString(36).substring(2, 6);
  return `${baseSlug || 'tindahan'}-${randomSuffix}`;
}

/**
 * Resolves the Merchant + Stores linked to a Better Auth user, creating a default
 * Merchant & Store on first cloud sync/session lookup so OAuth/Email users can sync immediately.
 */
export async function resolveOrCreateMerchantForUser(
  db: DatabaseClient,
  user: BetterAuthUser,
) {
  const existingByUser = await db.merchant.findUnique({
    where: { userId: user.id },
    include: { stores: true },
  });
  if (existingByUser) {
    return existingByUser;
  }

  const displayName = user.name?.trim() || user.email.split('@')[0] || 'TindaGrid Merchant';
  const storeName = `${displayName}'s Tindahan`;

  return db.merchant.create({
    data: {
      userId: user.id,
      fullName: displayName,
      backupEmail: user.email,
      stores: {
        create: {
          name: storeName,
          slug: buildDefaultSlug(storeName),
          isPublic: false,
        },
      },
    },
    include: { stores: true },
  });
}
