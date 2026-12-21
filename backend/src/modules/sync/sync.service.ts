import { randomInt, randomUUID } from 'node:crypto';
import type { DatabaseClient } from '../../lib/db.js';
import { forbidden, notFound } from '../../lib/errors.js';
import type { SyncMutationInput } from './sync.schema.js';

interface CompanionScan {
  id: string;
  barcode: string;
  scannedAt: string;
}

interface CompanionSession {
  sessionId: string;
  pairingCode: string;
  merchantId?: string;
  storeId?: string;
  createdAt: Date;
  expiresAt: Date;
  scans: CompanionScan[];
}

export function createSyncService(db: DatabaseClient) {
  const companionSessions = new Map<string, CompanionSession>();

  async function resolveStore(merchantId: string, requestedStoreId?: string | null) {
    if (requestedStoreId) {
      const store = await db.store.findFirst({
        where: { id: requestedStoreId, merchantId },
      });
      if (!store) {
        throw forbidden('Walang access sa tindahang ito o hindi umiiral.');
      }
      return store;
    }

    const defaultStore = await db.store.findFirst({
      where: { merchantId },
      orderBy: { createdAt: 'asc' },
    });

    if (!defaultStore) {
      throw notFound('Walang nahanap na tindahan para sa merchant na ito.');
    }

    return defaultStore;
  }

  return {
    async pushMutations(
      merchantId: string,
      requestedStoreId: string | null | undefined,
      mutations: SyncMutationInput[],
    ) {
      const store = await resolveStore(merchantId, requestedStoreId);
      const storeId = store.id;

      const syncedIds: string[] = [];
      const conflicts: Array<{
        id: string;
        entityTable: string;
        entityId: string;
        resolution: string;
        serverData: unknown;
      }> = [];

      for (const mutation of mutations) {
        try {
          const { entityTable, payload, clientTimestamp, id } = mutation;
          const recordTime = clientTimestamp ? new Date(clientTimestamp) : new Date();

          switch (entityTable.toLowerCase()) {
            case 'products': {
              const productId = String(payload.id || mutation.entityId);
              const existing = await db.product.findUnique({
                where: { id: productId },
              });

              if (existing) {
                if (existing.storeId && existing.storeId !== storeId) {
                  continue;
                }

                const incomingTime = payload.updatedAt
                  ? new Date(payload.updatedAt)
                  : recordTime;

                if (incomingTime >= existing.updatedAt) {
                  await db.product.update({
                    where: { id: productId },
                    data: {
                      barcode: payload.barcode ?? existing.barcode,
                      name: payload.name ?? existing.name,
                      category: payload.category ?? existing.category,
                      costPrice:
                        payload.costPrice !== undefined
                          ? Number(payload.costPrice)
                          : existing.costPrice,
                      sellingPrice:
                        payload.sellingPrice !== undefined
                          ? Number(payload.sellingPrice)
                          : existing.sellingPrice,
                      currentStock:
                        payload.currentStock !== undefined
                          ? Math.round(Number(payload.currentStock))
                          : existing.currentStock,
                      unit: payload.unit ?? existing.unit,
                      isTingi:
                        payload.isTingi !== undefined
                          ? Boolean(payload.isTingi)
                          : existing.isTingi,
                      imageUrl: payload.imageUrl ?? existing.imageUrl,
                      isDeleted:
                        payload.isDeleted !== undefined
                          ? Boolean(payload.isDeleted)
                          : existing.isDeleted,
                      updatedAt: incomingTime,
                    },
                  });
                  syncedIds.push(id);
                } else {
                  conflicts.push({
                    id,
                    entityTable: 'products',
                    entityId: productId,
                    resolution: 'SERVER_WINS',
                    serverData: existing,
                  });
                  syncedIds.push(id);
                }
              } else {
                await db.product.create({
                  data: {
                    id: productId,
                    storeId,
                    barcode: payload.barcode || null,
                    name: payload.name || 'Unnamed Product',
                    category: payload.category || 'General',
                    costPrice: Number(payload.costPrice || 0),
                    sellingPrice: Number(payload.sellingPrice || 0),
                    currentStock: Math.round(Number(payload.currentStock || 0)),
                    unit: payload.unit || 'pcs',
                    isTingi: Boolean(payload.isTingi || false),
                    imageUrl: payload.imageUrl || null,
                    isDeleted: Boolean(payload.isDeleted || false),
                    createdAt: payload.createdAt ? new Date(payload.createdAt) : recordTime,
                    updatedAt: payload.updatedAt ? new Date(payload.updatedAt) : recordTime,
                  },
                });
                syncedIds.push(id);
              }
              break;
            }

            case 'sales': {
              const saleId = String(payload.id || mutation.entityId);
              const existing = await db.sale.findFirst({
                where: {
                  OR: [{ id: saleId }, { clientSaleId: saleId }],
                },
              });

              if (!existing) {
                await db.sale.create({
                  data: {
                    id: saleId,
                    storeId,
                    clientSaleId: saleId,
                    totalAmount: Number(payload.totalAmount || 0),
                    estimatedTubo: Number(payload.totalProfit || payload.estimatedTubo || 0),
                    paymentMethod: String(payload.paymentMethod || 'CASH').toUpperCase(),
                    items: payload.items || null,
                    createdAt: payload.timestamp ? new Date(payload.timestamp) : recordTime,
                  },
                });
              }
              syncedIds.push(id);
              break;
            }

            case 'debts': {
              const debtId = String(payload.id || mutation.entityId);
              const existing = await db.debt.findFirst({
                where: {
                  OR: [{ id: debtId }, { clientDebtId: debtId }],
                },
              });

              const debtTime = payload.updatedAt ? new Date(payload.updatedAt) : recordTime;

              if (existing) {
                if (existing.storeId && existing.storeId !== storeId) {
                  continue;
                }

                if (debtTime >= existing.updatedAt) {
                  await db.debt.update({
                    where: { id: existing.id },
                    data: {
                      customerName: payload.customerName ?? existing.customerName,
                      customerPhone: payload.customerPhone ?? existing.customerPhone,
                      totalAmount:
                        payload.totalAmount !== undefined
                          ? Number(payload.totalAmount)
                          : existing.totalAmount,
                      remainingBalance:
                        payload.remainingBalance !== undefined
                          ? Number(payload.remainingBalance)
                          : existing.remainingBalance,
                      status: String(payload.status || existing.status).toUpperCase(),
                      dueDate: payload.dueDate ? new Date(payload.dueDate) : existing.dueDate,
                      notes: payload.notes ?? existing.notes,
                      updatedAt: debtTime,
                    },
                  });
                }
              } else {
                await db.debt.create({
                  data: {
                    id: debtId,
                    storeId,
                    clientDebtId: debtId,
                    customerName: payload.customerName || 'Customer',
                    customerPhone: payload.customerPhone || null,
                    totalAmount: Number(payload.totalAmount || 0),
                    remainingBalance: Number(
                      payload.remainingBalance !== undefined
                        ? payload.remainingBalance
                        : payload.totalAmount || 0,
                    ),
                    status: String(payload.status || 'UNPAID').toUpperCase(),
                    dueDate: payload.dueDate ? new Date(payload.dueDate) : null,
                    notes: payload.notes || null,
                    createdAt: payload.borrowedDate
                      ? new Date(payload.borrowedDate)
                      : recordTime,
                    updatedAt: debtTime,
                  },
                });
              }
              syncedIds.push(id);
              break;
            }

            case 'gcash_ledger': {
              const gcashId = String(payload.id || mutation.entityId);
              const existing = await db.gcashLedger.findFirst({
                where: {
                  OR: [
                    { id: gcashId },
                    ...(payload.referenceNumber
                      ? [{ referenceNumber: String(payload.referenceNumber), storeId }]
                      : []),
                  ],
                },
              });

              if (!existing) {
                await db.gcashLedger.create({
                  data: {
                    id: gcashId,
                    storeId,
                    type: String(payload.transactionType || 'CASH_IN').toUpperCase(),
                    amount: Number(payload.amount || 0),
                    feeCharged: Number(payload.feeCharged || 0),
                    referenceNumber: payload.referenceNumber || null,
                    createdAt: payload.timestamp ? new Date(payload.timestamp) : recordTime,
                  },
                });
              }
              syncedIds.push(id);
              break;
            }

            default: {
              syncedIds.push(id);
              break;
            }
          }
        } catch (err: any) {
          console.error(
            `[Sync] Error syncing mutation ${mutation.id} on table ${mutation.entityTable}: ${err?.message ?? err}`,
          );
        }
      }

      return {
        success: true,
        syncedCount: syncedIds.length,
        syncedIds,
        conflicts,
        serverTimestamp: new Date().toISOString(),
      };
    },

    async pullDeltas(merchantId: string, requestedStoreId?: string, since?: string) {
      const store = await resolveStore(merchantId, requestedStoreId);
      const storeId = store.id;
      const filterDate = since ? new Date(since) : new Date(0);

      const [products, sales, debts, gcash] = await Promise.all([
        db.product.findMany({
          where: { storeId, updatedAt: { gt: filterDate } },
          orderBy: { updatedAt: 'asc' },
        }),
        db.sale.findMany({
          where: { storeId, createdAt: { gt: filterDate } },
          orderBy: { createdAt: 'asc' },
        }),
        db.debt.findMany({
          where: { storeId, updatedAt: { gt: filterDate } },
          orderBy: { updatedAt: 'asc' },
        }),
        db.gcashLedger.findMany({
          where: { storeId, createdAt: { gt: filterDate } },
          orderBy: { createdAt: 'asc' },
        }),
      ]);

      return {
        serverTimestamp: new Date().toISOString(),
        store: {
          id: store.id,
          name: store.name,
          slug: store.slug,
        },
        products,
        sales,
        debts,
        gcash,
      };
    },

    async restoreFullStore(merchantId: string, requestedStoreId?: string) {
      const store = await resolveStore(merchantId, requestedStoreId);
      const storeId = store.id;

      const ninetyDaysAgo = new Date();
      ninetyDaysAgo.setDate(ninetyDaysAgo.getDate() - 90);

      const [products, debts, sales, gcash] = await Promise.all([
        db.product.findMany({
          where: { storeId, isDeleted: false },
          orderBy: { name: 'asc' },
        }),
        db.debt.findMany({
          where: { storeId },
          orderBy: { createdAt: 'desc' },
        }),
        db.sale.findMany({
          where: { storeId, createdAt: { gte: ninetyDaysAgo } },
          orderBy: { createdAt: 'desc' },
          take: 500,
        }),
        db.gcashLedger.findMany({
          where: { storeId, createdAt: { gte: ninetyDaysAgo } },
          orderBy: { createdAt: 'desc' },
          take: 300,
        }),
      ]);

      return {
        success: true,
        serverTimestamp: new Date().toISOString(),
        store: {
          id: store.id,
          name: store.name,
          slug: store.slug,
          address: store.address,
          isPublic: store.isPublic,
        },
        counts: {
          products: products.length,
          debts: debts.length,
          sales: sales.length,
          gcash: gcash.length,
        },
        products,
        debts,
        sales,
        gcash,
      };
    },

    createCompanionSession(merchantId?: string, storeId?: string | null) {
      const now = new Date();
      for (const [key, session] of companionSessions.entries()) {
        if (session.expiresAt < now) {
          companionSessions.delete(key);
        }
      }

      const sessionId = randomUUID();
      const pairingCode = `SCAN-${randomInt(1000, 9999)}`;
      const expiresAt = new Date(Date.now() + 30 * 60 * 1000);

      const sessionData: CompanionSession = {
        sessionId,
        pairingCode,
        merchantId,
        storeId: storeId ?? undefined,
        createdAt: now,
        expiresAt,
        scans: [],
      };

      companionSessions.set(sessionId, sessionData);
      companionSessions.set(pairingCode, sessionData);

      return {
        success: true,
        sessionId,
        pairingCode,
        expiresAt: expiresAt.toISOString(),
        pairUrl: `tindagrid://pair-scanner?sessionId=${sessionId}&code=${pairingCode}`,
      };
    },

    pushCompanionScan(sessionIdOrCode: string, barcode: string) {
      const session = companionSessions.get(sessionIdOrCode);
      if (!session || session.expiresAt < new Date()) {
        throw notFound('Companion scanner session expired or invalid.');
      }

      const scanEntry: CompanionScan = {
        id: randomUUID(),
        barcode: barcode.trim(),
        scannedAt: new Date().toISOString(),
      };

      session.scans.push(scanEntry);
      if (session.scans.length > 50) {
        session.scans.shift();
      }

      return {
        success: true,
        scanId: scanEntry.id,
        barcode: scanEntry.barcode,
        scannedAt: scanEntry.scannedAt,
      };
    },

    pollCompanionScans(sessionIdOrCode: string, sinceScanId?: string) {
      const session = companionSessions.get(sessionIdOrCode);
      if (!session || session.expiresAt < new Date()) {
        throw notFound('Companion scanner session expired or not found.');
      }

      let pendingScans = session.scans;
      if (sinceScanId) {
        const index = session.scans.findIndex((s) => s.id === sinceScanId);
        if (index !== -1) {
          pendingScans = session.scans.slice(index + 1);
        }
      }

      return {
        success: true,
        sessionId: session.sessionId,
        pairingCode: session.pairingCode,
        active: true,
        newScans: pendingScans,
        totalScans: session.scans.length,
      };
    },
  };
}
