import type { DatabaseClient } from '../../lib/db.js';
import { badRequest, conflict, notFound } from '../../lib/errors.js';
import type { R2Storage } from '../../lib/r2.js';
import type { UpdateStorefrontInput } from './storefront.schema.js';

export interface NearbyStoreResult {
  id: string;
  name: string;
  slug: string;
  address: string | null;
  latitude: number | null;
  longitude: number | null;
  photoUrl: string | null;
  isPublic: boolean;
  distanceMeters: number;
}

function calculateHaversineDistance(
  lat1: number,
  lon1: number,
  lat2: number,
  lon2: number,
): number {
  const R = 6371e3;
  const phi1 = (lat1 * Math.PI) / 180;
  const phi2 = (lat2 * Math.PI) / 180;
  const deltaPhi = ((lat2 - lat1) * Math.PI) / 180;
  const deltaLambda = ((lon2 - lon1) * Math.PI) / 180;

  const a =
    Math.sin(deltaPhi / 2) * Math.sin(deltaPhi / 2) +
    Math.cos(phi1) * Math.cos(phi2) * Math.sin(deltaLambda / 2) * Math.sin(deltaLambda / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));

  return R * c;
}

export function createStorefrontService(db: DatabaseClient, r2: R2Storage) {
  return {
    async getStoreBySlug(slug: string) {
      const store = await db.store.findUnique({
        where: { slug },
        include: {
          merchant: {
            select: {
              fullName: true,
              phone: true,
            },
          },
        },
      });

      if (!store || !store.isPublic) {
        throw notFound(`Store '${slug}' not found or is currently private.`);
      }

      return {
        id: store.id,
        name: store.name,
        slug: store.slug,
        address: store.address,
        latitude: store.latitude,
        longitude: store.longitude,
        photoUrl: store.photoUrl,
        isPublic: store.isPublic,
        merchantName: store.merchant?.fullName ?? 'Sari-Sari Store Owner',
        contactPhone: store.phone ?? store.merchant?.phone ?? null,
        receiptFooter: store.receiptFooter ?? null,
        createdAt: store.createdAt,
      };
    },

    async getStoreProducts(slug: string) {
      const store = await db.store.findUnique({
        where: { slug },
        select: { id: true, isPublic: true },
      });

      if (!store || !store.isPublic) {
        throw notFound(`Store '${slug}' not found or is private.`);
      }

      const products = await db.product.findMany({
        where: {
          storeId: store.id,
          isDeleted: false,
          currentStock: { gt: 0 },
        },
        select: {
          id: true,
          barcode: true,
          name: true,
          category: true,
          sellingPrice: true,
          currentStock: true,
          unit: true,
          isTingi: true,
          imageUrl: true,
        },
        orderBy: { name: 'asc' },
      });

      return {
        storeSlug: slug,
        totalItems: products.length,
        products,
      };
    },

    async findPublicStoresInBounds(params: {
      minLat: number;
      maxLat: number;
      minLng: number;
      maxLng: number;
      limit?: number;
    }) {
      const lowLat = Math.min(params.minLat, params.maxLat);
      const highLat = Math.max(params.minLat, params.maxLat);
      const lowLng = Math.min(params.minLng, params.maxLng);
      const highLng = Math.max(params.minLng, params.maxLng);

      const stores = await db.store.findMany({
        where: {
          isPublic: true,
          latitude: { gte: lowLat, lte: highLat },
          longitude: { gte: lowLng, lte: highLng },
        },
        select: {
          id: true,
          name: true,
          slug: true,
          address: true,
          latitude: true,
          longitude: true,
          photoUrl: true,
        },
        take: params.limit ?? 150,
      });

      return stores
        .filter((s) => s.latitude !== null && s.longitude !== null)
        .map((s) => ({
          id: s.id,
          name: s.name,
          slug: s.slug,
          address: s.address,
          latitude: Number(s.latitude),
          longitude: Number(s.longitude),
          photoUrl: s.photoUrl,
        }));
    },

    async findNearbyStores(
      lat: number,
      lng: number,
      radiusMeters = 5000,
      limit = 20,
    ): Promise<NearbyStoreResult[]> {
      if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
        throw badRequest('Valid latitude and longitude coordinates are required.');
      }

      try {
        const query = `
          SELECT
            id, name, slug, address, latitude, longitude, "photoUrl", "isPublic",
            ROUND(ST_Distance(
              ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography,
              ST_SetSRID(ST_MakePoint($1, $2), 4326)::geography
            )::numeric, 1) as "distanceMeters"
          FROM stores
          WHERE "isPublic" = true
            AND latitude IS NOT NULL
            AND longitude IS NOT NULL
            AND ST_DWithin(
              ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography,
              ST_SetSRID(ST_MakePoint($1, $2), 4326)::geography,
              $3
            )
          ORDER BY "distanceMeters" ASC
          LIMIT $4;
        `;

        const rows = (await db.$queryRawUnsafe(query, lng, lat, radiusMeters, limit)) as any[];

        return rows.map((r) => ({
          id: r.id,
          name: r.name,
          slug: r.slug,
          address: r.address,
          latitude: r.latitude !== null && r.latitude !== undefined ? Number(r.latitude) : null,
          longitude: r.longitude !== null && r.longitude !== undefined ? Number(r.longitude) : null,
          photoUrl: r.photoUrl,
          isPublic: Boolean(r.isPublic),
          distanceMeters: Number(r.distanceMeters || 0),
        }));
      } catch (err: any) {
        console.warn(
          `[Storefront] PostGIS query failed (${err?.message ?? err}). Falling back to Haversine distance.`,
        );

        const stores = await db.store.findMany({
          where: {
            isPublic: true,
            latitude: { not: null },
            longitude: { not: null },
          },
        });

        const results: NearbyStoreResult[] = [];
        for (const s of stores) {
          if (s.latitude == null || s.longitude == null) continue;
          const d = calculateHaversineDistance(lat, lng, s.latitude, s.longitude);
          if (d <= radiusMeters) {
            results.push({
              id: s.id,
              name: s.name,
              slug: s.slug,
              address: s.address,
              latitude: s.latitude,
              longitude: s.longitude,
              photoUrl: s.photoUrl,
              isPublic: s.isPublic,
              distanceMeters: Math.round(d * 10) / 10,
            });
          }
        }

        results.sort((a, b) => a.distanceMeters - b.distanceMeters);
        return results.slice(0, limit);
      }
    },

    async getStoreById(storeId: string) {
      const store = await db.store.findUnique({
        where: { id: storeId },
        include: {
          merchant: {
            select: {
              fullName: true,
              phone: true,
            },
          },
        },
      });

      if (!store) {
        throw notFound(`Store with ID '${storeId}' not found.`);
      }

      return {
        id: store.id,
        name: store.name,
        slug: store.slug,
        address: store.address,
        phone: store.phone ?? store.merchant?.phone ?? null,
        receiptFooter: store.receiptFooter ?? null,
        latitude: store.latitude,
        longitude: store.longitude,
        photoUrl: store.photoUrl,
        isPublic: store.isPublic,
        merchantName: store.merchant?.fullName ?? 'Sari-Sari Store Owner',
        contactPhone: store.phone ?? store.merchant?.phone ?? null,
        createdAt: store.createdAt,
      };
    },

    async listStorePhotos(storeId: string) {
      const store = await db.store.findUnique({
        where: { id: storeId },
        select: { id: true, photoUrl: true },
      });
      if (!store) {
        throw notFound(`Store with ID '${storeId}' not found.`);
      }

      const prefix = `storefronts/${storeId}/`;
      const photos = await r2.listObjects(prefix);
      return {
        storeId,
        activePhotoUrl: store.photoUrl,
        photos,
      };
    },

    async deleteStorePhoto(storeId: string, fileKey: string) {
      const store = await db.store.findUnique({
        where: { id: storeId },
        select: { id: true, photoUrl: true },
      });
      if (!store) {
        throw notFound(`Store with ID '${storeId}' not found.`);
      }

      const expectedPrefix = `storefronts/${storeId}/`;
      if (!fileKey.startsWith(expectedPrefix)) {
        throw badRequest('Invalid photo key for this store.');
      }

      await r2.deleteObject(fileKey);

      let clearedActive = false;
      if (store.photoUrl && store.photoUrl.includes(fileKey)) {
        await db.store.update({
          where: { id: storeId },
          data: { photoUrl: null },
        });
        clearedActive = true;
      }

      return {
        deleted: true,
        fileKey,
        clearedActive,
      };
    },

    async getPhotoUploadUrl(storeId: string, contentType = 'image/webp') {
      const store = await db.store.findUnique({ where: { id: storeId } });
      if (!store) {
        throw notFound(`Store with ID '${storeId}' not found.`);
      }

      const fileKey = `storefronts/${storeId}/cover-${Date.now()}.webp`;

      try {
        return await r2.getPresignedUploadUrl(fileKey, contentType, 300);
      } catch {
        return {
          uploadUrl: `https://mock-r2.tindagrid.internal/${fileKey}`,
          publicUrl: `https://cdn.tindagrid.com/${fileKey}`,
          fileKey,
        };
      }
    },

    async updateStorefront(storeId: string, dto: UpdateStorefrontInput) {
      const store = await db.store.findUnique({ where: { id: storeId } });
      if (!store) {
        throw notFound(`Store with ID '${storeId}' not found.`);
      }

      if (dto.latitude != null && (dto.latitude < -90 || dto.latitude > 90)) {
        throw badRequest('Latitude must be between -90 and 90.');
      }
      if (dto.longitude != null && (dto.longitude < -180 || dto.longitude > 180)) {
        throw badRequest('Longitude must be between -180 and 180.');
      }

      try {
        const updated = await db.store.update({
          where: { id: storeId },
          data: {
            ...(dto.name ? { name: dto.name } : {}),
            ...(dto.slug ? { slug: dto.slug } : {}),
            ...(dto.address !== undefined ? { address: dto.address } : {}),
            ...(dto.phone !== undefined ? { phone: dto.phone } : {}),
            ...(dto.receiptFooter !== undefined ? { receiptFooter: dto.receiptFooter } : {}),
            ...(dto.latitude !== undefined ? { latitude: dto.latitude } : {}),
            ...(dto.longitude !== undefined ? { longitude: dto.longitude } : {}),
            ...(dto.photoUrl !== undefined ? { photoUrl: dto.photoUrl } : {}),
            ...(dto.isPublic !== undefined && dto.isPublic !== null
              ? { isPublic: dto.isPublic }
              : {}),
          },
        });

        return {
          message: 'Storefront updated successfully.',
          store: updated,
        };
      } catch (err: any) {
        if (err?.code === 'P2002') {
          throw conflict(`Store slug '${dto.slug}' is already taken.`);
        }
        throw err;
      }
    },
  };
}
