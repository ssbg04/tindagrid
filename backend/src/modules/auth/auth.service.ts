import bcrypt from 'bcryptjs';
import type { AppConfig } from '../../config/env.js';
import type { DatabaseClient } from '../../lib/db.js';
import { badRequest, conflict, unauthorized } from '../../lib/errors.js';
import { generateTokenPair, verifyJwtToken } from '../../lib/jwt.js';
import type { LoginInput, RecoverPinInput, RegisterInput } from './auth.schema.js';

function normalizePhone(phone: string): string {
  const cleaned = phone.replace(/[\s-]/g, '');
  if (cleaned.startsWith('09')) {
    return '+63' + cleaned.substring(1);
  }
  return cleaned;
}

export function createAuthService(db: DatabaseClient, config: AppConfig) {
  return {
    async register(dto: RegisterInput) {
      const normalizedPhone = normalizePhone(dto.phone);

      const existing = await db.merchant.findUnique({
        where: { phone: normalizedPhone },
      });

      if (existing) {
        throw conflict(
          'Ang numero ng teleponong ito ay nakarehistro na. Paki-login na lang gamit ang iyong Store PIN.',
        );
      }

      const pinHash = await bcrypt.hash(dto.pin, 10);

      let securityAnswerHash: string | undefined;
      if (dto.securityAnswer) {
        const normalizedAnswer = dto.securityAnswer.trim().toLowerCase();
        securityAnswerHash = await bcrypt.hash(normalizedAnswer, 10);
      }

      const storeName = dto.storeName || `${dto.fullName}'s Tindahan`;
      const baseSlug = storeName
        .toLowerCase()
        .replace(/[^a-z0-9]/g, '-')
        .replace(/-+/g, '-')
        .replace(/^-|-$/g, '');
      const randomSuffix = Math.random().toString(36).substring(2, 6);
      const storeSlug = `${baseSlug || 'tindahan'}-${randomSuffix}`;

      const merchant = await db.merchant.create({
        data: {
          phone: normalizedPhone,
          fullName: dto.fullName,
          pinHash,
          securityQuestion: dto.securityQuestion ?? undefined,
          securityAnswerHash,
          backupEmail: dto.backupEmail ?? undefined,
          stores: {
            create: {
              name: storeName,
              slug: storeSlug,
              isPublic: false,
            },
          },
        },
        include: {
          stores: true,
        },
      });

      const tokens = generateTokenPair(merchant, config.JWT_SECRET, config.JWT_EXPIRES_IN);

      return {
        message: 'Matagumpay na narehistro ang tindahan!',
        merchant: {
          id: merchant.id,
          phone: merchant.phone,
          fullName: merchant.fullName,
          role: merchant.role,
          hasSecurityQuestion: Boolean(merchant.securityQuestion),
        },
        store: merchant.stores[0],
        ...tokens,
      };
    },

    async login(dto: LoginInput) {
      const normalizedPhone = normalizePhone(dto.phone);

      const merchant = await db.merchant.findUnique({
        where: { phone: normalizedPhone },
        include: { stores: true },
      });

      if (!merchant || !merchant.pinHash) {
        throw unauthorized('Maling numero ng telepono o Store PIN');
      }

      const isPinValid = await bcrypt.compare(dto.pin, merchant.pinHash);
      if (!isPinValid) {
        throw unauthorized('Maling numero ng telepono o Store PIN');
      }

      const tokens = generateTokenPair(merchant, config.JWT_SECRET, config.JWT_EXPIRES_IN);

      return {
        message: 'Maligayang pagbabalik!',
        merchant: {
          id: merchant.id,
          phone: merchant.phone,
          fullName: merchant.fullName,
          role: merchant.role,
          hasSecurityQuestion: Boolean(merchant.securityQuestion),
        },
        stores: merchant.stores,
        ...tokens,
      };
    },

    async recoverPin(dto: RecoverPinInput) {
      const normalizedPhone = normalizePhone(dto.phone);

      const merchant = await db.merchant.findUnique({
        where: { phone: normalizedPhone },
      });

      if (!merchant || !merchant.securityAnswerHash) {
        throw badRequest(
          'Walang naitakdang secret security question para sa numerong ito. Mangyaring gumamit ng ibang paraan ng pagbawi.',
        );
      }

      if (merchant.securityQuestion !== dto.securityQuestion) {
        throw badRequest('Maling security question');
      }

      const normalizedAnswer = dto.securityAnswer.trim().toLowerCase();
      const isAnswerValid = await bcrypt.compare(normalizedAnswer, merchant.securityAnswerHash);
      if (!isAnswerValid) {
        throw unauthorized('Maling sagot sa security question');
      }

      const newPinHash = await bcrypt.hash(dto.newPin, 10);
      await db.merchant.update({
        where: { id: merchant.id },
        data: { pinHash: newPinHash },
      });

      return {
        success: true,
        message:
          'Matagumpay na nabago ang iyong Store PIN! Maaari ka nang mag-login gamit ang bagong PIN.',
      };
    },

    async refreshToken(refreshTokenString: string) {
      try {
        const payload = verifyJwtToken(refreshTokenString, config.JWT_SECRET);
        if (payload.type && payload.type !== 'refresh') {
          throw new Error('Not a refresh token');
        }

        const merchant = await db.merchant.findUnique({
          where: { id: payload.sub },
        });

        if (!merchant) {
          throw unauthorized('Hindi nahanap ang tindahan');
        }

        return generateTokenPair(merchant, config.JWT_SECRET, config.JWT_EXPIRES_IN);
      } catch (err) {
        if (err instanceof Error && err.name === 'AppError') {
          throw err;
        }
        throw unauthorized(
          'Expired o hindi wastong refresh token. Paki-type ang iyong PIN muli.',
        );
      }
    },

    async loginWithGoogleAccessToken(accessToken: string) {
      const res = await fetch('https://www.googleapis.com/oauth2/v3/userinfo', {
        headers: { Authorization: `Bearer ${accessToken}` },
      });

      if (!res.ok) {
        throw unauthorized('Invalid or expired Google access token');
      }

      const profile = (await res.json()) as {
        sub?: string;
        email?: string;
        name?: string;
      };

      const email = profile.email?.trim().toLowerCase();
      if (!email) {
        throw unauthorized('Google account email is unavailable');
      }

      const fullName = profile.name?.trim() || email.split('@')[0] || 'TindaGrid Merchant';

      let merchant = await db.merchant.findFirst({
        where: { backupEmail: email },
        include: { stores: true },
      });

      if (!merchant) {
        const baseSlug = fullName
          .toLowerCase()
          .replace(/[^a-z0-9]/g, '-')
          .replace(/-+/g, '-')
          .replace(/^-|-$/g, '');
        const randomSuffix = Math.random().toString(36).substring(2, 6);
        const storeSlug = `${baseSlug || 'tindahan'}-${randomSuffix}`;
        const placeholderPhone = `google:${profile.sub ?? email}`;

        merchant = await db.merchant.create({
          data: {
            phone: placeholderPhone,
            fullName,
            backupEmail: email,
            stores: {
              create: {
                name: `${fullName}'s Tindahan`,
                slug: storeSlug,
                isPublic: false,
              },
            },
          },
          include: { stores: true },
        });
      }

      const tokens = generateTokenPair(merchant, config.JWT_SECRET, config.JWT_EXPIRES_IN);

      return {
        message: 'Maligayang pagbabalik!',
        merchant: {
          id: merchant.id,
          phone: merchant.phone,
          fullName: merchant.fullName,
          role: merchant.role,
          backupEmail: merchant.backupEmail,
          hasSecurityQuestion: Boolean(merchant.securityQuestion),
        },
        stores: merchant.stores,
        ...tokens,
      };
    },

    async loginWithFacebookAccessToken(accessToken: string) {
      const res = await fetch(
        `https://graph.facebook.com/me?fields=id,name,email&access_token=${encodeURIComponent(accessToken)}`,
      );

      if (!res.ok) {
        throw unauthorized('Invalid or expired Facebook access token');
      }

      const profile = (await res.json()) as {
        id?: string;
        email?: string;
        name?: string;
      };

      if (!profile.id) {
        throw unauthorized('Facebook account ID is unavailable');
      }

      const email = profile.email?.trim().toLowerCase() || null;
      const fullName =
        profile.name?.trim() || (email ? email.split('@')[0] : null) || 'TindaGrid Merchant';
      const placeholderPhone = `facebook:${profile.id}`;

      let merchant = await db.merchant.findFirst({
        where: email
          ? { OR: [{ backupEmail: email }, { phone: placeholderPhone }] }
          : { phone: placeholderPhone },
        include: { stores: true },
      });

      if (!merchant) {
        const baseSlug = fullName
          .toLowerCase()
          .replace(/[^a-z0-9]/g, '-')
          .replace(/-+/g, '-')
          .replace(/^-|-$/g, '');
        const randomSuffix = Math.random().toString(36).substring(2, 6);
        const storeSlug = `${baseSlug || 'tindahan'}-${randomSuffix}`;

        merchant = await db.merchant.create({
          data: {
            phone: placeholderPhone,
            fullName,
            backupEmail: email,
            stores: {
              create: {
                name: `${fullName}'s Tindahan`,
                slug: storeSlug,
                isPublic: false,
              },
            },
          },
          include: { stores: true },
        });
      }

      const tokens = generateTokenPair(merchant, config.JWT_SECRET, config.JWT_EXPIRES_IN);

      return {
        message: 'Maligayang pagbabalik!',
        merchant: {
          id: merchant.id,
          phone: merchant.phone,
          fullName: merchant.fullName,
          role: merchant.role,
          backupEmail: merchant.backupEmail,
          hasSecurityQuestion: Boolean(merchant.securityQuestion),
        },
        stores: merchant.stores,
        ...tokens,
      };
    },
  };
}
