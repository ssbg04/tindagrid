import { z } from 'zod';

const phPhoneRegex = /^(09|\+639)\d{9}$/;
const pinRegex = /^\d{4,6}$/;

export const registerSchema = z.object({
  phone: z
    .string()
    .trim()
    .transform((v) => v.replace(/[\s-]/g, ''))
    .refine((v) => phPhoneRegex.test(v), {
      message:
        'Ang numero ng telepono ay dapat wastong Philippine mobile number (hal. 09171234567 o +639171234567)',
    }),
  fullName: z.string().trim().min(2).max(100),
  pin: z.string().regex(pinRegex, {
    message: 'Ang Store PIN ay dapat 4 hanggang 6 na numero lamang',
  }),
  securityQuestion: z.string().nullish(),
  securityAnswer: z.string().nullish(),
  backupEmail: z.string().nullish(),
  storeName: z.string().nullish(),
});

export const loginSchema = z.object({
  phone: z.string().min(1),
  pin: z.string().min(1),
});

export const recoverPinSchema = z.object({
  phone: z.string().min(1),
  securityQuestion: z.string().min(1),
  securityAnswer: z.string().min(1),
  newPin: z.string().regex(pinRegex, {
    message: 'Ang bagong Store PIN ay dapat 4 hanggang 6 na numero lamang',
  }),
});

export const refreshTokenSchema = z.object({
  refreshToken: z.string().min(1),
});

export const googleAccessTokenSchema = z.object({
  accessToken: z.string().min(10),
});

export const facebookAccessTokenSchema = z.object({
  accessToken: z.string().min(10),
});

export type RegisterInput = z.infer<typeof registerSchema>;
export type LoginInput = z.infer<typeof loginSchema>;
export type RecoverPinInput = z.infer<typeof recoverPinSchema>;
export type RefreshTokenInput = z.infer<typeof refreshTokenSchema>;
export type GoogleAccessTokenInput = z.infer<typeof googleAccessTokenSchema>;
export type FacebookAccessTokenInput = z.infer<typeof facebookAccessTokenSchema>;
