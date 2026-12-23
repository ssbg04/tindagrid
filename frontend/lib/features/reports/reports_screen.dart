import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/constants/app_colors.dart';
import '../../core/database/app_database.dart';
import '../../core/localization/language_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/frost_surface.dart';
import '../../core/utils/feedback_helper.dart';
import '../../core/widgets/tinda_ui.dart';
import '../settings/store_profile_provider.dart';

class StoreReportsScreen extends ConsumerStatefulWidget {
  const StoreReportsScreen({super.key});

  @override
  ConsumerState<StoreReportsScreen> createState() => _StoreReportsScreenState();
}

class _StoreReportsScreenState extends ConsumerState<StoreReportsScreen> {
  static const _expiryStorage = FlutterSecureStorage();
  static const _expiryKey = 'tg_product_expiry_v1';

  int _rangeDays = 1; // 1 = Today, 7 = 7 Days, 30 = 30 Days
  Future<StoreReportSnapshot>? _reportFuture;
  Map<String, DateTime> _expiryDates = const {};

  @override
  void initState() {
    super.initState();
    _loadReport();
    _loadExpiryDates();
  }

  DateTime _startDateForRange(int days) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    if (days <= 1) return todayStart;
    return todayStart.subtract(Duration(days: days - 1));
  }

  void _loadReport() {
    final db = ref.read(databaseProvider);
    setState(() {
      _reportFuture = db.getStoreReportSnapshot(
        startDate: _startDateForRange(_rangeDays),
      );
    });
  }

  Future<void> _loadExpiryDates() async {
    try {
      final raw = await _expiryStorage.read(key: _expiryKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final parsed = <String, DateTime>{};
      for (final entry in decoded.entries) {
        final dt = DateTime.tryParse(entry.value.toString());
        if (dt != null) parsed[entry.key] = dt;
      }
      if (mounted) setState(() => _expiryDates = parsed);
    } catch (_) {}
  }

  String _rangeLabel(AppStrings tr) {
    if (_rangeDays == 1) return tr.isTaglish ? 'Ngayon' : 'Today';
    if (_rangeDays == 7) return tr.isTaglish ? '7 Araw' : '7 Days';
    return tr.isTaglish ? '30 Araw' : '30 Days';
  }

  Future<void> _copySummary(StoreReportSnapshot r, AppStrings tr) async {
    final storeName = ref.read(storeProfileProvider).storeName;
    final label = _rangeLabel(tr);
    final marginPct = r.totalRevenue > 0 ? (r.totalProfit / r.totalRevenue) * 100 : 0.0;
    final buf = StringBuffer()
      ..writeln('$storeName — $label Report')
      ..writeln('------------------------')
      ..writeln('Sales (${r.txCount} tx): ₱${r.totalRevenue.toStringAsFixed(2)}')
      ..writeln('Net Profit: ₱${r.totalProfit.toStringAsFixed(2)} (${marginPct.toStringAsFixed(0)}%)')
      ..writeln(
        'Cash: ₱${r.cashRevenue.toStringAsFixed(2)} | E-Wallet: ₱${r.ewalletRevenue.toStringAsFixed(2)} | Utang: ₱${r.utangRevenue.toStringAsFixed(2)}',
      )
      ..writeln('------------------------')
      ..writeln('Inventory: ${r.totalProducts} items (Value ₱${r.totalStockValue.toStringAsFixed(0)})')
      ..writeln('Out of Stock: ${r.outOfStockProducts.length} | Low Stock: ${r.lowStockProducts.length}')
      ..writeln('Unpaid Utang: ₱${r.totalUnpaidUtang.toStringAsFixed(2)} (${r.overdueUtangCount} overdue)')
      ..writeln(
        'E-Wallet Float: ₱${r.ewalletFloat.toStringAsFixed(2)} | Cash Box: ₱${r.cashDrawer.toStringAsFixed(2)} | Fees: +₱${r.periodEwalletFees.toStringAsFixed(2)}',
      );
    await Clipboard.setData(ClipboardData(text: buf.toString().trim()));
    if (!mounted) return;
    showTindaToast(
      context,
      tr.isTaglish ? 'Nakopya ang store report!' : 'Copied store report!',
      type: TindaToastType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.watch(stringsProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
    final accent = isLight ? AppColors.primary : AppColors.primaryDark;
    final successColor = isLight ? AppColors.success : AppColors.successDark;
    final alertColor = isLight ? AppColors.alert : AppColors.alertDark;
    final warningColor = isLight ? AppColors.warning : AppColors.warningDark;
    final gcashColor = isLight ? AppColors.gcash : AppColors.gcashDark;

    return Scaffold(
      appBar: FrostAppBar(
        title: Text(
          tr.isTaglish ? 'Ulat ng Tindahan' : 'Store Overview',
          style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 19),
        ),
        actions: [
          FutureBuilder<StoreReportSnapshot>(
            future: _reportFuture,
            builder: (_, snap) {
              if (!snap.hasData) return const SizedBox.shrink();
              return IconButton(
                tooltip: tr.isTaglish ? 'Kopyahin ang Z-Reading' : 'Copy Summary',
                icon: Icon(Icons.copy_all_rounded, size: 20, color: accent),
                onPressed: () => _copySummary(snap.data!, tr),
              );
            },
          ),
          IconButton(
            tooltip: tr.isTaglish ? 'I-refresh' : 'Refresh',
            icon: Icon(Icons.refresh_rounded, size: 20, color: accent),
            onPressed: _loadReport,
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            children: [
              // Period Segmented Selector (0ms instant switch)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor, width: 1.0),
                  ),
                  child: Row(
                    children: [
                      for (final opt in const [(1, 'Today', 'Ngayon'), (7, '7 Days', '7 Araw'), (30, '30 Days', '30 Araw')])
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(9),
                            onTap: () {
                              if (_rangeDays == opt.$1) return;
                              FeedbackHelper.triggerSelectionClick();
                              _rangeDays = opt.$1;
                              _loadReport();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: _rangeDays == opt.$1
                                    ? (isLight ? AppColors.surfaceLight : AppColors.surfaceDark)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                tr.isTaglish ? opt.$3 : opt.$2,
                                style: AppTheme.heading(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _rangeDays == opt.$1 ? accent : subColor,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              Expanded(
                child: FutureBuilder<StoreReportSnapshot>(
                  future: _reportFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                      return const Padding(
                        padding: EdgeInsets.all(16),
                        child: TindaListSkeleton(count: 5, itemHeight: 74),
                      );
                    }
                    if (snapshot.hasError) {
                      return Padding(
                        padding: const EdgeInsets.all(16),
                        child: TindaEmptyState(
                          icon: Icons.error_outline_rounded,
                          title: 'Could not load report',
                          subtitle: '${snapshot.error}',
                        ),
                      );
                    }

                    final r = snapshot.data!;
                    final marginPct = r.totalRevenue > 0
                        ? (r.totalProfit / r.totalRevenue) * 100
                        : 0.0;

                    final now = DateTime.now();
                    final today = DateTime(now.year, now.month, now.day);
                    final expiringProducts = <(Product, int)>[];
                    for (final p in r.allProducts) {
                      final exp = _expiryDates[p.id];
                      if (exp == null) continue;
                      final days = exp.difference(today).inDays;
                      if (days <= 30) expiringProducts.add((p, days));
                    }
                    expiringProducts.sort((a, b) => a.$2.compareTo(b.$2));

                    final urgentStock = [
                      ...r.outOfStockProducts,
                      ...r.lowStockProducts,
                    ].take(6).toList();

                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                      children: [
                        // 1. SALES & PROFIT
                        TindaSectionHeader(
                          title: tr.isTaglish ? 'Benta at Tubo' : 'Sales & Profit',
                          trailing: Text(
                            '${r.txCount} tx',
                            style: AppTheme.mono(fontSize: 11, color: subColor, fontWeight: FontWeight.w600),
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: TindaStatCard(
                                title: tr.isTaglish ? 'Kabuuang Benta' : 'Gross Sales',
                                value: '₱${r.totalRevenue.toStringAsFixed(2)}',
                                subtitle: '${r.txCount} ${r.txCount == 1 ? 'sale' : 'sales'}',
                                icon: Icons.point_of_sale_rounded,
                                color: accent,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TindaStatCard(
                                title: tr.isTaglish ? 'Netong Tubo' : 'Est. Profit',
                                value: '₱${r.totalProfit.toStringAsFixed(2)}',
                                subtitle: '${marginPct.toStringAsFixed(0)}% margin',
                                icon: Icons.trending_up_rounded,
                                color: successColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _buildPaymentSplitCard(
                          context,
                          r: r,
                          isLight: isLight,
                          borderColor: borderColor,
                          subColor: subColor,
                          cashColor: successColor,
                          ewalletColor: gcashColor,
                          utangColor: warningColor,
                        ),
                        const SizedBox(height: 18),

                        // 2. TOP SELLERS & SLOW MOVERS
                        TindaSectionHeader(
                          title: tr.isTaglish ? 'Pinakamabenta (Top 5)' : 'Highest Sales (Top 5)',
                        ),
                        if (r.topSellers.isEmpty)
                          TindaEmptyState(
                            icon: Icons.bar_chart_rounded,
                            title: tr.isTaglish ? 'Wala pang benta sa petsang ito' : 'No sales in this period',
                          )
                        else
                          _buildRankedSalesCard(
                            context,
                            items: r.topSellers,
                            barColor: successColor,
                            isLight: isLight,
                            borderColor: borderColor,
                            subColor: subColor,
                            accent: accent,
                            showStockInstead: false,
                          ),
                        const SizedBox(height: 16),

                        TindaSectionHeader(
                          title: tr.isTaglish ? 'Pinakamabagal Mabenta' : 'Least Sales / Slow Movers',
                        ),
                        if (r.slowMovers.isEmpty)
                          TindaEmptyState(
                            icon: Icons.inventory_2_outlined,
                            title: tr.isTaglish ? 'Walang aktibong paninda' : 'No in-stock items yet',
                          )
                        else
                          _buildRankedSalesCard(
                            context,
                            items: r.slowMovers,
                            barColor: warningColor,
                            isLight: isLight,
                            borderColor: borderColor,
                            subColor: subColor,
                            accent: accent,
                            showStockInstead: true,
                          ),
                        const SizedBox(height: 18),

                        // 3. INVENTORY ALERTS & EXPIRY
                        TindaSectionHeader(
                          title: tr.isTaglish ? 'Imbentaryo at Expiry' : 'Inventory & Expiry Alerts',
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: TindaStatCard(
                                title: tr.isTaglish ? 'Ubos' : 'Out of Stock',
                                value: '${r.outOfStockProducts.length}',
                                icon: Icons.remove_shopping_cart_outlined,
                                color: alertColor,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TindaStatCard(
                                title: tr.isTaglish ? 'Paubos' : 'Low Stock',
                                value: '${r.lowStockProducts.length}',
                                icon: Icons.warning_amber_rounded,
                                color: warningColor,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TindaStatCard(
                                title: tr.isTaglish ? 'Expiring' : 'Expiring',
                                value: '${expiringProducts.length}',
                                icon: Icons.event_outlined,
                                color: expiringProducts.isNotEmpty ? alertColor : subColor,
                              ),
                            ),
                          ],
                        ),
                        if (urgentStock.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          TindaCard(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Column(
                              children: [
                                for (int i = 0; i < urgentStock.length; i++) ...[
                                  if (i > 0) Divider(height: 1, color: borderColor),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                urgentStock[i].name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTheme.body(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              Text(
                                                urgentStock[i].currentStock <= 0
                                                    ? (tr.isTaglish ? 'Ubos na' : 'Out of stock')
                                                    : '${urgentStock[i].currentStock.toInt()} ${urgentStock[i].unit.split(':').first.trim()} left',
                                                style: AppTheme.body(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: urgentStock[i].currentStock <= 0
                                                      ? alertColor
                                                      : warningColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        OutlinedButton(
                                          style: OutlinedButton.styleFrom(
                                            minimumSize: const Size(48, 34),
                                            padding: const EdgeInsets.symmetric(horizontal: 10),
                                            visualDensity: VisualDensity.compact,
                                            side: BorderSide(color: borderColor),
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                          ),
                                          onPressed: () async {
                                            final p = urgentStock[i];
                                            await ref.read(databaseProvider).adjustStock(
                                                  productId: p.id,
                                                  changeQuantity: 10,
                                                  reason: 'RESTOCK',
                                                  notes: 'Report quick +10 restock',
                                                );
                                            await FeedbackHelper.triggerSuccessFeedback();
                                            _loadReport();
                                            if (context.mounted) {
                                              showTindaToast(
                                                context,
                                                '+10 ${p.name}',
                                                type: TindaToastType.success,
                                              );
                                            }
                                          },
                                          child: Text(
                                            '+10',
                                            style: AppTheme.mono(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: accent,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        if (expiringProducts.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          TindaCard(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Column(
                              children: [
                                for (int i = 0; i < expiringProducts.length.clamp(0, 5); i++) ...[
                                  if (i > 0) Divider(height: 1, color: borderColor),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            expiringProducts[i].$1.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTheme.body(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: (expiringProducts[i].$2 <= 0
                                                    ? alertColor
                                                    : warningColor)
                                                .withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            expiringProducts[i].$2 <= 0
                                                ? 'Expired'
                                                : 'Exp ${expiringProducts[i].$2}d',
                                            style: AppTheme.mono(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: expiringProducts[i].$2 <= 0
                                                  ? alertColor
                                                  : warningColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),

                        // 4. E-WALLET & UTANG
                        TindaSectionHeader(
                          title: tr.isTaglish ? 'E-Wallet at Pautang' : 'E-Wallet & Debts',
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: TindaStatCard(
                                title: 'E-Wallet Float',
                                value: '₱${r.ewalletFloat.toStringAsFixed(0)}',
                                subtitle: '+₱${r.periodEwalletFees.toStringAsFixed(2)} fees',
                                icon: Icons.account_balance_wallet_outlined,
                                color: gcashColor,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TindaStatCard(
                                title: 'Cash Drawer',
                                value: '₱${r.cashDrawer.toStringAsFixed(0)}',
                                subtitle: '${r.periodCashInCount} In • ${r.periodCashOutCount} Out',
                                icon: Icons.payments_outlined,
                                color: accent,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TindaStatCard(
                                title: tr.isTaglish ? 'Pautang (Utang)' : 'Unpaid Utang',
                                value: '₱${r.totalUnpaidUtang.toStringAsFixed(2)}',
                                subtitle: r.overdueUtangCount > 0
                                    ? '${r.overdueUtangCount} overdue'
                                    : 'No overdue',
                                icon: Icons.menu_book_outlined,
                                color: r.overdueUtangCount > 0 ? alertColor : warningColor,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TindaStatCard(
                                title: tr.isTaglish ? 'Utang sa Bodega' : 'Supplier Payables',
                                value: '₱${r.totalSupplierPayables.toStringAsFixed(2)}',
                                subtitle: 'Stock Val ₱${r.totalStockValue.toStringAsFixed(0)}',
                                icon: Icons.local_shipping_outlined,
                                color: subColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPaymentSplitCard(
    BuildContext context, {
    required StoreReportSnapshot r,
    required bool isLight,
    required Color borderColor,
    required Color subColor,
    required Color cashColor,
    required Color ewalletColor,
    required Color utangColor,
  }) {
    final total = r.cashRevenue + r.ewalletRevenue + r.utangRevenue;
    final cashFlex = total > 0 ? ((r.cashRevenue / total) * 100).round().clamp(0, 100) : 100;
    final ewFlex = total > 0 ? ((r.ewalletRevenue / total) * 100).round().clamp(0, 100) : 0;
    final utangFlex = total > 0 ? ((r.utangRevenue / total) * 100).round().clamp(0, 100) : 0;

    return TindaCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 6,
              child: total <= 0
                  ? ColoredBox(
                      color: isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark,
                    )
                  : Row(
                      children: [
                        if (cashFlex > 0)
                          Expanded(flex: cashFlex, child: ColoredBox(color: cashColor)),
                        if (ewFlex > 0)
                          Expanded(flex: ewFlex, child: ColoredBox(color: ewalletColor)),
                        if (utangFlex > 0)
                          Expanded(flex: utangFlex, child: ColoredBox(color: utangColor)),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _legendDot('Cash', '₱${r.cashRevenue.toStringAsFixed(0)}', cashColor, subColor),
              _legendDot('E-Wallet', '₱${r.ewalletRevenue.toStringAsFixed(0)}', ewalletColor, subColor),
              _legendDot('Utang', '₱${r.utangRevenue.toStringAsFixed(0)}', utangColor, subColor),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendDot(String label, String value, Color dotColor, Color subColor) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          '$label ',
          style: AppTheme.body(fontSize: 11, color: subColor),
        ),
        Text(
          value,
          style: AppTheme.mono(fontSize: 11, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }

  Widget _buildRankedSalesCard(
    BuildContext context, {
    required List<ProductSalesRank> items,
    required Color barColor,
    required bool isLight,
    required Color borderColor,
    required Color subColor,
    required Color accent,
    required bool showStockInstead,
  }) {
    final maxUnits = items.fold<double>(
      1.0,
      (m, e) => e.unitsSold > m ? e.unitsSold : m,
    );

    return TindaCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 1, color: borderColor),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          items[i].name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        showStockInstead
                            ? '${items[i].unitsSold.toInt()} sold • ${items[i].currentStock.toInt()} stock'
                            : '${items[i].unitsSold.toInt()} sold • ₱${items[i].revenue.toStringAsFixed(0)}',
                        style: AppTheme.mono(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: showStockInstead ? subColor : accent,
                        ),
                      ),
                    ],
                  ),
                  if (!showStockInstead) ...[
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: SizedBox(
                        height: 4,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(
                              color: isLight
                                  ? AppColors.surfaceMutedLight
                                  : AppColors.surfaceMutedDark,
                            ),
                            FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: (items[i].unitsSold / maxUnits).clamp(0.05, 1.0),
                              child: ColoredBox(color: barColor),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
