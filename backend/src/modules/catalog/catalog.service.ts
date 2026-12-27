import type { DatabaseClient } from '../../lib/db.js';
import type { ContributeBarcodeInput } from './catalog.schema.js';
import { type CatalogItem, INITIAL_MASTER_SEEDS } from './catalog.seeds.js';

const MIN_PRICE_SAMPLES_FOR_BENCHMARK = 5;
const VERIFIED_LOCK_THRESHOLD = 2;

export interface LookupOptions {
  includePriceStats?: boolean;
  includeDefaultPrice?: boolean;
}

function formatPriceStats(record: {
  defaultPrice: number | null;
  minPrice: number | null;
  maxPrice: number | null;
  priceSampleCount: number;
}) {
  if (record.priceSampleCount < MIN_PRICE_SAMPLES_FOR_BENCHMARK || record.defaultPrice == null) {
    return null;
  }
  return {
    avgPrice: Number(record.defaultPrice.toFixed(2)),
    minPrice: record.minPrice != null ? Number(record.minPrice.toFixed(2)) : Number(record.defaultPrice.toFixed(2)),
    maxPrice: record.maxPrice != null ? Number(record.maxPrice.toFixed(2)) : Number(record.defaultPrice.toFixed(2)),
    sampleCount: record.priceSampleCount,
    currency: 'PHP',
  };
}

export function createCatalogService(db: DatabaseClient) {
  const masterSeeds: Record<string, Omit<CatalogItem, 'barcode'>> = { ...INITIAL_MASTER_SEEDS };

  return {
    async lookupBarcode(barcode: string, options: LookupOptions = {}) {
      const cleanBarcode = barcode.trim();
      const includeDefaultPrice = options.includeDefaultPrice ?? true;
      const includePriceStats = options.includePriceStats ?? false;

      try {
        const record = await db.globalBarcode.findUnique({
          where: { barcode: cleanBarcode },
        });

        if (record) {
          return {
            found: true,
            barcode: record.barcode,
            name: record.name,
            category: record.category ?? 'General',
            ...(includeDefaultPrice ? { defaultPrice: record.defaultPrice ?? 0.0 } : {}),
            ...(includePriceStats ? { priceStats: formatPriceStats(record) } : {}),
            verifiedCount: record.verifiedCount,
            source: 'neon_postgres',
          };
        }
      } catch (err) {
        console.warn(`[Catalog] Database lookup failed for barcode ${cleanBarcode}:`, err);
      }

      const seed = masterSeeds[cleanBarcode];
      if (seed) {
        return {
          found: true,
          barcode: cleanBarcode,
          name: seed.name,
          category: seed.category,
          ...(includeDefaultPrice ? { defaultPrice: seed.defaultPrice } : {}),
          ...(includePriceStats
            ? {
                priceStats: {
                  avgPrice: seed.defaultPrice,
                  minPrice: seed.defaultPrice,
                  maxPrice: seed.defaultPrice,
                  sampleCount: seed.verifiedCount,
                  currency: 'PHP',
                },
              }
            : {}),
          verifiedCount: seed.verifiedCount,
          source: 'philippines_master_seed',
        };
      }

      return {
        found: false,
        barcode: cleanBarcode,
      };
    },

    async lookupBatch(barcodes: string[], options: LookupOptions = {}) {
      const unique = Array.from(new Set(barcodes.map((b) => b.trim()).filter(Boolean))).slice(0, 50);
      const includeDefaultPrice = options.includeDefaultPrice ?? false;
      const includePriceStats = options.includePriceStats ?? true;

      const byCode = new Map<string, Record<string, unknown>>();
      try {
        const rows = await db.globalBarcode.findMany({
          where: { barcode: { in: unique } },
        });
        for (const r of rows) {
          byCode.set(r.barcode, {
            found: true,
            barcode: r.barcode,
            name: r.name,
            category: r.category ?? 'General',
            ...(includeDefaultPrice ? { defaultPrice: r.defaultPrice ?? 0.0 } : {}),
            ...(includePriceStats ? { priceStats: formatPriceStats(r) } : {}),
            verifiedCount: r.verifiedCount,
            source: 'neon_postgres',
          });
        }
      } catch (err) {
        console.warn('[Catalog] Batch lookup DB fallback:', err);
      }

      return unique.map((code) => {
        const hit = byCode.get(code);
        if (hit) return hit;
        const seed = masterSeeds[code];
        if (seed) {
          return {
            found: true,
            barcode: code,
            name: seed.name,
            category: seed.category,
            ...(includeDefaultPrice ? { defaultPrice: seed.defaultPrice } : {}),
            ...(includePriceStats
              ? {
                  priceStats: {
                    avgPrice: seed.defaultPrice,
                    minPrice: seed.defaultPrice,
                    maxPrice: seed.defaultPrice,
                    sampleCount: seed.verifiedCount,
                    currency: 'PHP',
                  },
                }
              : {}),
            verifiedCount: seed.verifiedCount,
            source: 'philippines_master_seed',
          };
        }
        return { found: false, barcode: code };
      });
    },

    async contributeBarcode(dto: ContributeBarcodeInput) {
      const cleanBarcode = dto.barcode.trim();
      const cleanName = dto.name.trim();
      const cleanCategory = dto.category?.trim() || null;
      const incomingPrice =
        dto.defaultPrice != null && Number.isFinite(dto.defaultPrice) && dto.defaultPrice > 0
          ? Number(dto.defaultPrice.toFixed(2))
          : null;

      try {
        const existing = await db.globalBarcode.findUnique({
          where: { barcode: cleanBarcode },
        });

        if (existing) {
          // Protect verified names/categories from accidental single-user typos
          const isNameLocked =
            existing.verifiedCount >= VERIFIED_LOCK_THRESHOLD && existing.name.trim().length > 2;
          const nextName = isNameLocked
            ? existing.name
            : cleanName.length > 2
              ? cleanName
              : existing.name;

          const existingCatEmpty = !existing.category || existing.category === 'General';
          const nextCategory = existingCatEmpty && cleanCategory ? cleanCategory : existing.category;

          let nextDefaultPrice = existing.defaultPrice;
          let nextMinPrice = existing.minPrice;
          let nextMaxPrice = existing.maxPrice;
          let nextSampleCount = existing.priceSampleCount;

          if (incomingPrice !== null) {
            const prevCount =
              existing.priceSampleCount > 0
                ? existing.priceSampleCount
                : existing.defaultPrice != null && existing.defaultPrice > 0
                  ? 1
                  : 0;
            nextSampleCount = prevCount + 1;
            nextDefaultPrice =
              prevCount > 0 && existing.defaultPrice != null
                ? Number((((existing.defaultPrice * prevCount) + incomingPrice) / nextSampleCount).toFixed(2))
                : incomingPrice;
            const baselineMin = existing.minPrice ?? (existing.defaultPrice && existing.defaultPrice > 0 ? existing.defaultPrice : incomingPrice);
            const baselineMax = existing.maxPrice ?? (existing.defaultPrice && existing.defaultPrice > 0 ? existing.defaultPrice : incomingPrice);
            nextMinPrice = Number(Math.min(baselineMin, incomingPrice).toFixed(2));
            nextMaxPrice = Number(Math.max(baselineMax, incomingPrice).toFixed(2));
          }

          const updated = await db.globalBarcode.update({
            where: { barcode: cleanBarcode },
            data: {
              verifiedCount: { increment: 1 },
              name: nextName,
              category: nextCategory,
              defaultPrice: nextDefaultPrice,
              minPrice: nextMinPrice,
              maxPrice: nextMaxPrice,
              priceSampleCount: nextSampleCount,
            },
          });

          return {
            success: true,
            barcode: updated.barcode,
            name: updated.name,
            verifiedCount: updated.verifiedCount,
            priceSampleCount: updated.priceSampleCount,
            isNew: false,
          };
        }

        const created = await db.globalBarcode.create({
          data: {
            barcode: cleanBarcode,
            name: cleanName,
            category: cleanCategory ?? 'General',
            defaultPrice: incomingPrice ?? 0.0,
            minPrice: incomingPrice,
            maxPrice: incomingPrice,
            priceSampleCount: incomingPrice !== null ? 1 : 0,
            verifiedCount: 1,
          },
        });

        return {
          success: true,
          barcode: created.barcode,
          name: created.name,
          verifiedCount: created.verifiedCount,
          priceSampleCount: created.priceSampleCount,
          isNew: true,
        };
      } catch (err) {
        console.warn('[Catalog] Crowdsource contribution fallback to memory:', err);
        masterSeeds[cleanBarcode] = {
          name: cleanName,
          category: cleanCategory ?? 'General',
          defaultPrice: incomingPrice ?? 0.0,
          verifiedCount: 1,
        };
        return {
          success: true,
          barcode: cleanBarcode,
          name: cleanName,
          verifiedCount: 1,
          priceSampleCount: incomingPrice !== null ? 1 : 0,
          isNew: true,
        };
      }
    },

    async contributeBatch(items: ContributeBarcodeInput[]) {
      let accepted = 0;
      let created = 0;
      let updated = 0;

      for (const item of items) {
        const res = await this.contributeBarcode(item);
        if (res.success) {
          accepted++;
          if (res.isNew) created++;
          else updated++;
        }
      }

      return { success: true, accepted, created, updated };
    },

    async searchCatalog(query: string, options: LookupOptions = {}) {
      const clean = query.trim().toLowerCase();
      const includePriceStats = options.includePriceStats ?? false;
      const byBarcode = new Map<string, Record<string, unknown>>();

      if (clean && typeof db.globalBarcode?.findMany === 'function') {
        try {
          const dbMatches = await db.globalBarcode.findMany({
            where: {
              OR: [
                { name: { contains: clean, mode: 'insensitive' } },
                { barcode: { contains: clean } },
              ],
            },
            orderBy: { verifiedCount: 'desc' },
            take: 25,
          });
          for (const row of dbMatches) {
            byBarcode.set(row.barcode, {
              barcode: row.barcode,
              name: row.name,
              category: row.category ?? 'General',
              defaultPrice: row.defaultPrice ?? 0,
              ...(includePriceStats ? { priceStats: formatPriceStats(row) } : {}),
              verifiedCount: row.verifiedCount,
            });
          }
        } catch {
          // Fall back to master seeds
        }
      }

      for (const [code, item] of Object.entries(masterSeeds)) {
        if (byBarcode.has(code)) continue;
        if (!clean || item.name.toLowerCase().includes(clean) || code.includes(clean)) {
          byBarcode.set(code, {
            barcode: code,
            ...item,
            ...(includePriceStats
              ? {
                  priceStats: {
                    avgPrice: item.defaultPrice,
                    minPrice: item.defaultPrice,
                    maxPrice: item.defaultPrice,
                    sampleCount: item.verifiedCount,
                    currency: 'PHP',
                  },
                }
              : {}),
          });
        }
      }

      return Array.from(byBarcode.values()).slice(0, 25);
    },
  };
}
