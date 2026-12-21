import { createHash, randomBytes } from 'node:crypto';
import type { DatabaseClient } from '../../lib/db.js';
import type { GenerateApiKeyInput } from './b2b.schema.js';

export function createB2bService(db: DatabaseClient) {
  return {
    async generateApiKey(dto: GenerateApiKeyInput) {
      const rawKey = `tg_live_${randomBytes(24).toString('hex')}`;
      const apiKeyHash = createHash('sha256').update(rawKey).digest('hex');

      const record = await db.b2bApiKey.create({
        data: {
          clientName: dto.clientName,
          apiKeyHash,
          tier: dto.tier || 'STANDARD',
          rateLimit: dto.rateLimit || 1000,
          isActive: true,
        },
      });

      return {
        apiKey: rawKey,
        keyId: record.id,
        clientName: record.clientName,
        tier: record.tier,
        rateLimit: record.rateLimit,
        message:
          'Store this API key safely in your secret manager. It will not be shown again.',
      };
    },

    async getBrandVelocity(category?: string, limit = 20) {
      const thirtyDaysAgo = new Date();
      thirtyDaysAgo.setDate(thirtyDaysAgo.getDate() - 30);

      const sales = await db.sale.findMany({
        where: {
          createdAt: { gte: thirtyDaysAgo },
        },
        select: {
          items: true,
          totalAmount: true,
          createdAt: true,
        },
        take: 1000,
      });

      const velocityMap = new Map<
        string,
        {
          productName: string;
          category: string;
          unitsSold: number;
          totalVolumePhp: number;
          transactionCount: number;
        }
      >();

      for (const s of sales) {
        if (!Array.isArray(s.items)) continue;

        for (const item of s.items as any[]) {
          if (!item || !item.name) continue;
          const itemCategory = item.category || 'General';

          if (category && !itemCategory.toLowerCase().includes(category.toLowerCase())) {
            continue;
          }

          const key = String(item.name).toLowerCase().trim();
          const existing = velocityMap.get(key) || {
            productName: String(item.name),
            category: itemCategory,
            unitsSold: 0,
            totalVolumePhp: 0,
            transactionCount: 0,
          };

          const qty = Number(item.quantity || 1);
          const price = Number(item.price || item.sellingPrice || 0);

          existing.unitsSold += qty;
          existing.totalVolumePhp += qty * price;
          existing.transactionCount += 1;
          velocityMap.set(key, existing);
        }
      }

      const aggregated = Array.from(velocityMap.values())
        .sort((a, b) => b.unitsSold - a.unitsSold)
        .slice(0, limit);

      return {
        period: 'last_30_days',
        categoryFilter: category || 'all',
        totalSalesSampled: sales.length,
        topVelocityProducts: aggregated,
      };
    },

    async getPricingBenchmarks(barcode?: string, category?: string, limit = 20) {
      const products = await db.product.findMany({
        where: {
          isDeleted: false,
          ...(barcode ? { barcode } : {}),
          ...(category
            ? { category: { contains: category, mode: 'insensitive' as const } }
            : {}),
        },
        select: {
          barcode: true,
          name: true,
          category: true,
          sellingPrice: true,
          costPrice: true,
          isTingi: true,
        },
        take: 2000,
      });

      const benchmarkMap = new Map<
        string,
        {
          identifier: string;
          name: string;
          category: string | null;
          prices: number[];
          costs: number[];
          sampleStoresCount: number;
        }
      >();

      for (const p of products) {
        const key = p.barcode || p.name.toLowerCase().trim();
        const existing = benchmarkMap.get(key) || {
          identifier: key,
          name: p.name,
          category: p.category,
          prices: [],
          costs: [],
          sampleStoresCount: 0,
        };

        existing.prices.push(p.sellingPrice);
        if (p.costPrice > 0) existing.costs.push(p.costPrice);
        existing.sampleStoresCount += 1;
        benchmarkMap.set(key, existing);
      }

      const benchmarks = Array.from(benchmarkMap.values())
        .map((b) => {
          const sorted = [...b.prices].sort((a, c) => a - c);
          const minPrice = sorted[0] || 0;
          const maxPrice = sorted[sorted.length - 1] || 0;
          const avgPrice = sorted.reduce((acc, val) => acc + val, 0) / (sorted.length || 1);
          const medianPrice = sorted[Math.floor(sorted.length / 2)] || 0;

          const avgCost =
            b.costs.length > 0
              ? b.costs.reduce((acc, val) => acc + val, 0) / b.costs.length
              : null;

          return {
            barcodeOrKey: b.identifier,
            productName: b.name,
            category: b.category,
            sampleCount: b.sampleStoresCount,
            minPrice: Math.round(minPrice * 100) / 100,
            maxPrice: Math.round(maxPrice * 100) / 100,
            avgPrice: Math.round(avgPrice * 100) / 100,
            medianPrice: Math.round(medianPrice * 100) / 100,
            estimatedMerchantMarginPercent:
              avgCost && avgPrice > 0
                ? Math.round(((avgPrice - avgCost) / avgPrice) * 1000) / 10
                : null,
          };
        })
        .sort((a, b) => b.sampleCount - a.sampleCount)
        .slice(0, limit);

      return {
        totalProductsAnalyzed: products.length,
        benchmarks,
      };
    },

    async getTingiRatio() {
      const [totalCount, tingiCount] = await Promise.all([
        db.product.count({ where: { isDeleted: false } }),
        db.product.count({ where: { isDeleted: false, isTingi: true } }),
      ]);
      const standardCount = totalCount - tingiCount;
      const tingiPercentage =
        totalCount > 0 ? Math.round((tingiCount / totalCount) * 1000) / 10 : 0;

      return {
        totalCatalogedProducts: totalCount,
        tingiProductsCount: tingiCount,
        standardPackagedCount: standardCount,
        tingiRatioPercentage: tingiPercentage,
        insight:
          tingiPercentage > 40
            ? 'High micro-transaction portioning detected. Sachet packaging dominates retail volume.'
            : 'Moderate tingi adoption.',
      };
    },
  };
}
