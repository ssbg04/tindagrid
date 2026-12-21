import jwt, { type SignOptions } from 'jsonwebtoken';
import { DEFAULT_JWT_SECRET } from '../config/env.js';

export interface MerchantTokenPayload {
  sub: string;
  phone?: string;
  role?: string;
  type?: 'access' | 'refresh';
  iat?: number;
  exp?: number;
}

export interface TokenPair {
  accessToken: string;
  refreshToken: string;
  expiresIn: string;
}

export function generateTokenPair(
  merchant: { id: string; phone?: string | null; role: string },
  secret: string = DEFAULT_JWT_SECRET,
  expiresIn: string = '30d',
): TokenPair {
  const accessOptions: SignOptions = {
    expiresIn: expiresIn as SignOptions['expiresIn'],
  };
  const refreshOptions: SignOptions = {
    expiresIn: '365d',
  };

  const accessToken = jwt.sign(
    { sub: merchant.id, phone: merchant.phone ?? undefined, role: merchant.role },
    secret,
    accessOptions,
  );

  const refreshToken = jwt.sign(
    { sub: merchant.id, type: 'refresh' },
    secret,
    refreshOptions,
  );

  return {
    accessToken,
    refreshToken,
    expiresIn,
  };
}

export function verifyJwtToken(
  token: string,
  secret: string = DEFAULT_JWT_SECRET,
): MerchantTokenPayload {
  const decoded = jwt.verify(token, secret);
  if (typeof decoded === 'string' || !decoded.sub) {
    throw new Error('Invalid token payload');
  }
  return decoded as MerchantTokenPayload;
}
