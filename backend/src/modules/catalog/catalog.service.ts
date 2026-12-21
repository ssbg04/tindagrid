import type { DatabaseClient } from '../../lib/db.js';
import type { ContributeBarcodeInput } from './catalog.schema.js';
import { type CatalogItem, INITIAL_MASTER_SEEDS } from './catalog.seeds.js';

export function createCatalogService(db: DatabaseClient) {
  const masterSeeds: Record<string, Omit<CatalogItem, 'barcode'>> = { ...INITIAL_MASTER_SEEDS };

  return {
    async lookupBarcode(barcode: string) {
      const cleanBarcode = barcode.trim();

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
            defaultPrice: record.defaultPrice ?? 0.0,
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
          defaultPrice: seed.defaultPrice,
          verifiedCount: seed.verifiedCount,
          source: 'philippines_master_seed',
        };
      }

      return {
        found: false,
        barcode: cleanBarcode,
      };
    },

    async contributeBarcode(dto: ContributeBarcodeInput) {
      const cleanBarcode = dto.barcode.trim();
      const cleanName = dto.name.trim();

      try {
        const existing = await db.globalBarcode.findUnique({
          where: { barcode: cleanBarcode },
        });

        if (existing) {
          const updated = await db.globalBarcode.update({
            where: { barcode: cleanBarcode },
            data: {
              verifiedCount: { increment: 1 },
              name: cleanName.length > 2 ? cleanName : existing.name,
              category: dto.category ?? existing.category,
              defaultPrice: dto.defaultPrice ?? existing.defaultPrice,
            },
          });
          return {
            success: true,
            barcode: updated.barcode,
            name: updated.name,
            verifiedCount: updated.verifiedCount,
            isNew: false,
          };
        }

        const created = await db.globalBarcode.create({
          data: {
            barcode: cleanBarcode,
            name: cleanName,
            category: dto.category ?? 'General',
            defaultPrice: dto.defaultPrice ?? 0.0,
            verifiedCount: 1,
          },
        });

        return {
          success: true,
          barcode: created.barcode,
          name: created.name,
          verifiedCount: created.verifiedCount,
          isNew: true,
        };
      } catch (err) {
        console.warn('[Catalog] Crowdsource contribution fallback to memory:', err);
        masterSeeds[cleanBarcode] = {
          name: cleanName,
          category: dto.category ?? 'General',
          defaultPrice: dto.defaultPrice ?? 0.0,
          verifiedCount: 1,
        };
        return {
          success: true,
          barcode: cleanBarcode,
          name: cleanName,
          verifiedCount: 1,
          isNew: true,
        };
      }
    },

    async searchCatalog(query: string): Promise<CatalogItem[]> {
      const clean = query.trim().toLowerCase();
      const byBarcode = new Map<string, CatalogItem>();

      if (clean && typeof db.globalBarcode?.findMany === 'function') {
        try {
          const dbMatches = await db.globalBarcode.findMany({
            where: {
              OR: [
                { name: { contains: clean, mode: 'insensitive' } },
                { barcode: { contains: clean } },
              ],
            },
            take: 20,
          });
          for (const row of dbMatches) {
            byBarcode.set(row.barcode, {
              barcode: row.barcode,
              name: row.name,
              category: row.category ?? 'General',
              defaultPrice: row.defaultPrice ?? 0,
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
          byBarcode.set(code, { barcode: code, ...item });
        }
      }

      return Array.from(byBarcode.values()).slice(0, 20);
    },
  };
}
