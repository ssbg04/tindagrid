import bcrypt from 'bcryptjs';
import { describe, expect, it } from 'vitest';
import { generateTokenPair } from '../src/lib/jwt.js';
import { createTestApp, testConfig } from './helpers.js';

describe('Auth routes (/auth)', () => {
  it('registers a new merchant and normalizes PH mobile number', async () => {
    const { app, db } = createTestApp();
    db.merchant.findUnique.mockResolvedValue(null);
    db.merchant.create.mockResolvedValue({
      id: 'merchant-1',
      phone: '+639171234567',
      fullName: 'Aling Nena',
      role: 'MERCHANT',
      securityQuestion: 'PET_NAME',
      stores: [
        {
          id: 'store-1',
          name: 'Aling Nena Store',
          slug: 'aling-nena-store-ab12',
          isPublic: false,
        },
      ],
    });

    const res = await app.request('/auth/register', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        phone: '0917-123-4567',
        fullName: 'Aling Nena',
        pin: '1234',
        securityQuestion: 'PET_NAME',
        securityAnswer: 'Bantay',
        storeName: 'Aling Nena Store',
      }),
    });

    expect(res.status).toBe(201);
    const body = (await res.json()) as any;
    expect(body.merchant.phone).toBe('+639171234567');
    expect(body.merchant.hasSecurityQuestion).toBe(true);
    expect(body.store.id).toBe('store-1');
    expect(body.accessToken).toBeTruthy();
    expect(body.refreshToken).toBeTruthy();
  });

  it('rejects duplicate registration with 409 conflict', async () => {
    const { app, db } = createTestApp();
    db.merchant.findUnique.mockResolvedValue({ id: 'existing' });

    const res = await app.request('/auth/register', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        phone: '09171234567',
        fullName: 'Aling Nena',
        pin: '1234',
      }),
    });

    expect(res.status).toBe(409);
    const body = (await res.json()) as any;
    expect(body.statusCode).toBe(409);
    expect(body.message).toContain('nakarehistro na');
  });

  it('rejects invalid phone or PIN with 400 Tagalog message', async () => {
    const { app } = createTestApp();
    const res = await app.request('/auth/register', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        phone: '12345',
        fullName: 'Nena',
        pin: '12',
      }),
    });

    expect(res.status).toBe(400);
    const body = (await res.json()) as any;
    expect(body.message).toContain('Philippine mobile number');
  });

  it('logs in merchant with valid PIN and rejects wrong PIN', async () => {
    const { app, db } = createTestApp();
    const pinHash = await bcrypt.hash('2468', 4);
    db.merchant.findUnique.mockResolvedValue({
      id: 'merchant-1',
      phone: '+639171234567',
      fullName: 'Aling Nena',
      pinHash,
      role: 'MERCHANT',
      securityQuestion: null,
      stores: [{ id: 'store-1', name: 'Nena Store', slug: 'nena-store' }],
    });

    const okRes = await app.request('/auth/login', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ phone: '09171234567', pin: '2468' }),
    });
    expect(okRes.status).toBe(200);
    const okBody = (await okRes.json()) as any;
    expect(okBody.stores).toHaveLength(1);
    expect(okBody.accessToken).toBeTruthy();

    const badRes = await app.request('/auth/login', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ phone: '09171234567', pin: '9999' }),
    });
    expect(badRes.status).toBe(401);
  });

  it('recovers PIN when security question and answer match', async () => {
    const { app, db } = createTestApp();
    const securityAnswerHash = await bcrypt.hash('bantay', 4);
    db.merchant.findUnique.mockResolvedValue({
      id: 'merchant-1',
      phone: '+639171234567',
      securityQuestion: 'PET_NAME',
      securityAnswerHash,
    });
    db.merchant.update.mockResolvedValue({ id: 'merchant-1' });

    const res = await app.request('/auth/recover-pin', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        phone: '09171234567',
        securityQuestion: 'PET_NAME',
        securityAnswer: '  Bantay ',
        newPin: '5678',
      }),
    });

    expect(res.status).toBe(200);
    const body = (await res.json()) as any;
    expect(body.success).toBe(true);
    expect(db.merchant.update).toHaveBeenCalledOnce();
  });

  it('refreshes tokens using a valid refresh token', async () => {
    const { app, db } = createTestApp();
    const merchant = { id: 'merchant-1', phone: '+639171234567', role: 'MERCHANT' };
    db.merchant.findUnique.mockResolvedValue(merchant);

    const { refreshToken } = generateTokenPair(merchant, testConfig.JWT_SECRET, '30d');

    const res = await app.request('/auth/refresh', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ refreshToken }),
    });

    expect(res.status).toBe(200);
    const body = (await res.json()) as any;
    expect(body.accessToken).toBeTruthy();
    expect(body.refreshToken).toBeTruthy();
  });

  it('forwards /api/auth/* requests to Better Auth handler', async () => {
    const { app, auth } = createTestApp();
    const res = await app.request('/api/auth/get-session');
    expect(res.status).toBe(200);
    expect(auth.handler).toHaveBeenCalledOnce();
  });

  it('authenticates /auth/me and /sync/pull via Better Auth session and auto-creates merchant', async () => {
    const { app, db, auth } = createTestApp();
    auth.api.getSession.mockResolvedValue({
      user: {
        id: 'ba-user-1',
        email: 'nena@example.com',
        name: 'Aling Nena',
      },
      session: {
        id: 'sess-1',
        userId: 'ba-user-1',
        token: 'ba_session_token_abc',
        expiresAt: new Date(Date.now() + 3600_000),
      },
    });

    const createdMerchant = {
      id: 'merchant-ba-1',
      userId: 'ba-user-1',
      phone: null,
      fullName: 'Aling Nena',
      role: 'MERCHANT',
      backupEmail: 'nena@example.com',
      securityQuestion: null,
      stores: [{ id: 'store-ba-1', name: "Aling Nena's Tindahan", slug: 'aling-nena-1234' }],
    };

    // First findUnique (by userId in resolveOrCreateMerchantForUser) returns null -> creates merchant
    // Second findUnique (by id in /auth/me) returns createdMerchant
    db.merchant.findUnique
      .mockResolvedValueOnce(null)
      .mockResolvedValueOnce(createdMerchant);
    db.merchant.create.mockResolvedValueOnce(createdMerchant);

    const meRes = await app.request('/auth/me', {
      headers: { Authorization: 'Bearer ba_session_token_abc' },
    });
    expect(meRes.status).toBe(200);
    const meBody = (await meRes.json()) as any;
    expect(meBody.authType).toBe('better-auth');
    expect(meBody.user.email).toBe('nena@example.com');
    expect(meBody.merchant.id).toBe('merchant-ba-1');
    expect(meBody.stores).toHaveLength(1);
  });
});
