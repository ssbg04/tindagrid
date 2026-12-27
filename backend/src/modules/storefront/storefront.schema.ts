import { z } from 'zod';

export const updateStorefrontSchema = z.object({
  name: z.string().trim().min(1).nullish(),
  slug: z.string().trim().min(1).nullish(),
  address: z.string().nullish(),
  phone: z.string().nullish(),
  receiptFooter: z.string().nullish(),
  latitude: z
    .number()
    .refine((v) => v >= -90 && v <= 90, {
      message: 'Latitude must be between -90 and 90.',
    })
    .nullish(),
  longitude: z
    .number()
    .refine((v) => v >= -180 && v <= 180, {
      message: 'Longitude must be between -180 and 180.',
    })
    .nullish(),
  photoUrl: z.string().nullish(),
  isPublic: z.boolean().nullish(),
});

export const uploadUrlSchema = z.object({
  contentType: z.string().trim().min(1).default('image/webp'),
});

export const nearbyQuerySchema = z.object({
  lat: z.coerce.number().refine((v) => Number.isFinite(v), {
    message: 'Valid latitude and longitude coordinates are required.',
  }),
  lng: z.coerce.number().refine((v) => Number.isFinite(v), {
    message: 'Valid latitude and longitude coordinates are required.',
  }),
  radiusMeters: z.coerce.number().positive().default(5000),
  limit: z.coerce.number().int().min(1).max(100).default(20),
});

export const mapBoundsQuerySchema = z.object({
  minLat: z.coerce.number().min(-90).max(90).default(4.5),
  maxLat: z.coerce.number().min(-90).max(90).default(21.5),
  minLng: z.coerce.number().min(-180).max(180).default(116.0),
  maxLng: z.coerce.number().min(-180).max(180).default(127.0),
  limit: z.coerce.number().int().min(1).max(200).default(150),
});

export type UpdateStorefrontInput = z.infer<typeof updateStorefrontSchema>;
