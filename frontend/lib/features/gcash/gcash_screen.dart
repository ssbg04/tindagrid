import 'dart:async';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' as drift;
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_colors.dart';
import '../../core/database/app_database.dart';
import '../../core/localization/language_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/frost_surface.dart';
import '../../core/utils/feedback_helper.dart';
import '../../core/widgets/tinda_ui.dart';
import '../settings/store_profile_provider.dart';
import 'rate_card_pdf_service.dart';
import 'gcash_receipt_ocr_service.dart';

class GcashScreen extends ConsumerStatefulWidget {
  const GcashScreen({super.key});

  @override
  ConsumerState<GcashScreen> createState() => _GcashScreenState();
}

class _GcashScreenState extends ConsumerState<GcashScreen> {
  int _activeTab = 0;
  static const _uuid = Uuid();

  String _formatPeso(double amount, {int decimals = 2}) =>
      TindaFormat.peso(amount, decimals: decimals);

  final TextEditingController _ledgerSearchCtrl = TextEditingController();
  Timer? _ledgerSearchDebounce;
  String _ledgerQuery = '';
  String _ledgerTypeFilter = 'ALL'; // 'ALL', 'CASH_IN', 'CASH_OUT', 'ELOAD', 'STORE_PAYMENT'
  String _ledgerProviderFilter = 'ALL'; // 'ALL', 'GCash', 'Maya', 'Other'
  bool _ledgerTodayOnly = false;
  int _ledgerPage = 0;
  static const int _ledgerPageSize = 20;

  static const List<String> _walletProviders = ['GCash', 'Maya', 'Other'];
  static const List<String> _eloadNetworks = ['Smart', 'Globe', 'DITO', 'Other'];

  late final Stream<DualFloatBalance> _balanceStream;
  late final Stream<List<GcashTransaction>> _transactionsStream;
  late final Stream<List<GcashFeeBracket>> _feeBracketsStream;
  List<GcashTransaction>? _lastTransactions;
  List<GcashFeeBracket>? _lastFeeBrackets;

  bool get _supportsMobileOcr =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    final db = ref.read(databaseProvider);
    _balanceStream = db.watchDualFloatBalance();
    _transactionsStream = db.watchGcashTransactions();
    _feeBracketsStream = db.watchFeeBrackets();
    _ledgerSearchCtrl.addListener(() {
      _ledgerSearchDebounce?.cancel();
      _ledgerSearchDebounce = Timer(const Duration(milliseconds: 150), () {
        if (mounted) {
          setState(() {
            _ledgerQuery = _ledgerSearchCtrl.text.trim().toLowerCase();
            _ledgerPage = 0;
          });
        }
      });
    });
    // Seed default fee brackets if empty
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(databaseProvider).seedDefaultFeeBrackets();
    });
  }

  String _extractProvider(String? notes) {
    if (notes == null || notes.isEmpty) return 'GCash';
    final match = RegExp(r'^\[(GCash|Maya|Smart|Globe|DITO|Other)\]').firstMatch(notes.trim());
    if (match != null) return match.group(1)!;
    final lower = notes.toLowerCase();
    if (lower.contains('maya')) return 'Maya';
    if (lower.contains('smart')) return 'Smart';
    if (lower.contains('globe')) return 'Globe';
    if (lower.contains('dito')) return 'DITO';
    if (lower.contains('maribank') || lower.contains('gotyme') || lower.contains('other')) {
      return 'Other';
    }
    return 'GCash';
  }

  Color _providerColor(String provider) {
    switch (provider) {
      case 'Maya':
      case 'Smart':
        return const Color(0xFF00A859);
      case 'DITO':
        return Colors.red.shade600;
      case 'Other':
        return Colors.indigo.shade600;
      default:
        return Colors.blue.shade600;
    }
  }

  Future<T?> _showAdaptiveModal<T>(
    BuildContext context, {
    required Widget Function(BuildContext ctx, bool isDialog) builder,
    double maxWidth = 520,
  }) =>
      showTindaAdaptiveModal<T>(context, builder: builder, maxWidth: maxWidth);

  @override
  void dispose() {
    _ledgerSearchDebounce?.cancel();
    _ledgerSearchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.watch(stringsProvider);
    final db = ref.watch(databaseProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;

    return Scaffold(
      appBar: FrostAppBar(
        title: Text(
          'E-Wallet',
          style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 20),
        ),
        actions: [
          IconButton(
            tooltip: tr.isTaglish ? 'Kopyahin EOD Report' : 'Copy End-of-Day Report',
            icon: const Icon(Icons.receipt_long_outlined, size: 20),
            onPressed: () => _copyEndOfDayReport(context, db, tr),
          ),
          IconButton(
            tooltip: tr.isTaglish ? 'I-adjust ang Float' : 'Rebalance Float',
            icon: const Icon(Icons.tune_rounded, size: 20),
            onPressed: () => _showAdjustFloatDialog(context, db, tr),
          ),
          IconButton(
            tooltip: tr.isTaglish ? 'I-print ang Rate Card (PDF)' : 'Print Rate Card (PDF)',
            icon: const Icon(Icons.print_outlined, size: 20),
            onPressed: () => _showPrintRateCardDialog(context, db, tr),
          ),
        ],
      ),
      body: StreamBuilder<DualFloatBalance>(
        stream: _balanceStream,
        initialData: ref.read(dualFloatBalanceStreamProvider).asData?.value,
        builder: (context, balanceSnapshot) {
          if (!balanceSnapshot.hasData &&
              balanceSnapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox.shrink();
          }
          final balance = balanceSnapshot.data ??
              const DualFloatBalance(
                gcashFloat: 0.0,
                cashDrawer: 0.0,
                totalFeesEarned: 0.0,
                totalTransactions: 0,
                cashInCount: 0,
                cashOutCount: 0,
                storePaymentCount: 0,
              );

          final isShort = MediaQuery.of(context).size.height < 520;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, isShort ? 6 : 12, 16, 0),
                    child: Column(
                      children: [
                        // Dual Balances (E-Wallet vs Cash Box Drawer)
                        Row(
                          children: [
                            Expanded(
                              child: TindaStatCard(
                                title: tr.isTaglish ? 'E-Wallet Float' : 'E-Wallet Balance',
                                value: _formatPeso(balance.gcashFloat),
                                subtitle: '${balance.cashInCount} Cash-In | ${balance.cashOutCount} Cash-Out',
                                icon: Icons.account_balance_wallet_outlined,
                                color: balance.gcashFloat < 0
                                    ? (isLight ? AppColors.alert : AppColors.alertDark)
                                    : (isLight ? AppColors.gcash : AppColors.gcashDark),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TindaStatCard(
                                title: 'Cash Drawer',
                                value: _formatPeso(balance.cashDrawer),
                                subtitle: '+${_formatPeso(balance.totalFeesEarned)} Fee Profit',
                                icon: Icons.payments_outlined,
                                color: balance.cashDrawer < 0
                                    ? (isLight ? AppColors.alert : AppColors.alertDark)
                                    : (isLight ? AppColors.primary : AppColors.primaryDark),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        // Float vs Cash Drawer Liquidity Split Bar
                        Builder(
                          builder: (_) {
                            final floatVal = balance.gcashFloat > 0 ? balance.gcashFloat : 0.0;
                            final cashVal = balance.cashDrawer > 0 ? balance.cashDrawer : 0.0;
                            final totalPool = floatVal + cashVal;
                            final floatPct = totalPool > 0 ? (floatVal / totalPool) : 0.5;
                            final floatFlex = (floatPct * 100).round().clamp(4, 96);
                            final cashFlex = 100 - floatFlex;
                            final floatBarColor = isLight ? AppColors.gcash : AppColors.gcashDark;
                            final cashBarColor =
                                isLight ? AppColors.success : AppColors.successDark;
                            final subCol = isLight
                                ? AppColors.textSecondaryLight
                                : AppColors.textSecondaryDark;
                            return Column(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: SizedBox(
                                    height: 6,
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          flex: floatFlex,
                                          child: ColoredBox(color: floatBarColor),
                                        ),
                                        const SizedBox(width: 2),
                                        Expanded(
                                          flex: cashFlex,
                                          child: ColoredBox(color: cashBarColor),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 7,
                                          height: 7,
                                          decoration: BoxDecoration(
                                            color: floatBarColor,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          'Float ${(floatPct * 100).round()}%',
                                          style: AppTheme.mono(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: subCol,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Cash ${((1 - floatPct) * 100).round()}%',
                                          style: AppTheme.mono(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: subCol,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Container(
                                          width: 7,
                                          height: 7,
                                          decoration: BoxDecoration(
                                            color: cashBarColor,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                        SizedBox(height: isShort ? 6 : 10),

                        // Quick Action Buttons (Cash-In, Cash-Out, E-Load)
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor:
                                      isLight ? AppColors.primary : AppColors.primaryDark,
                                  foregroundColor:
                                      isLight ? Colors.white : const Color(0xFF09090B),
                                  elevation: 0,
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                icon: const Icon(Icons.arrow_upward_rounded, size: 14),
                                onPressed: () => _showTransactionModal(
                                  context,
                                  db,
                                  tr,
                                  isCashIn: true,
                                  currentBalance: balance,
                                ),
                                label: const Text(
                                  'Cash-In',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: FilledButton.tonalIcon(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                icon: const Icon(Icons.arrow_downward_rounded, size: 14),
                                onPressed: () => _showTransactionModal(
                                  context,
                                  db,
                                  tr,
                                  isCashIn: false,
                                  currentBalance: balance,
                                ),
                                label: const Text(
                                  'Cash-Out',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 10,
                                  ),
                                  side: BorderSide(color: borderColor),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                icon: const Icon(Icons.sim_card_outlined, size: 14),
                                onPressed: () => _showEloadModal(
                                  context,
                                  db,
                                  tr,
                                  currentBalance: balance,
                                ),
                                label: const Text(
                                  'E-Load',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: isShort ? 6 : 12),

                        // Sub-Tabs Header
                        TindaLiquidSegmentedBar(
                          selectedIndex: _activeTab,
                          onSelected: (i) => setState(() => _activeTab = i),
                          items: [
                            TindaSegmentItem(
                              label: tr.isTaglish ? 'Kwaderno' : 'Ledger History',
                              icon: Icons.receipt_long_outlined,
                            ),
                            TindaSegmentItem(
                              label: tr.feeSchedule,
                              icon: Icons.table_chart_outlined,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Sub-Tabs Content
                  Expanded(
                    child: TindaDirectionalSwitch(
                      index: _activeTab,
                      child: KeyedSubtree(
                        key: ValueKey<int>(_activeTab),
                        child: _activeTab == 0
                            ? _buildLedgerList(db, tr, isLight, borderColor, balance)
                            : _buildFeeScheduleView(db, tr, isLight, borderColor),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // --------------------------------------------------------------------------
  // LEDGER TRANSACTION HISTORY
  // --------------------------------------------------------------------------

  Widget _buildLedgerList(
    AppDatabase db,
    AppStrings tr,
    bool isLight,
    Color borderColor,
    DualFloatBalance balance,
  ) {
    return StreamBuilder<List<GcashTransaction>>(
      stream: _transactionsStream,
      initialData: _lastTransactions ?? ref.read(gcashTransactionsStreamProvider).asData?.value,
      builder: (context, snapshot) {
        if (snapshot.hasData) _lastTransactions = snapshot.data;
        if (!snapshot.hasData && snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox.shrink();
        }
        final allTransactions = snapshot.data ?? [];
        final now = DateTime.now();
        final todayStart = DateTime(now.year, now.month, now.day);
        final todayTxns = allTransactions.where((t) => !t.timestamp.isBefore(todayStart)).toList();
        final todayCashIn = todayTxns
            .where((t) => t.transactionType == 'CASH_IN')
            .fold<double>(0.0, (s, t) => s + t.amount);
        final todayCashOut = todayTxns
            .where((t) => t.transactionType == 'CASH_OUT')
            .fold<double>(0.0, (s, t) => s + t.amount);
        final todayFees = todayTxns.fold<double>(0.0, (s, t) => s + t.feeCharged);

        final transactions = allTransactions.where((tx) {
          if (_ledgerTodayOnly && tx.timestamp.isBefore(todayStart)) {
            return false;
          }
          if (_ledgerTypeFilter != 'ALL' && tx.transactionType != _ledgerTypeFilter) {
            return false;
          }
          if (_ledgerProviderFilter != 'ALL' && _extractProvider(tx.notes) != _ledgerProviderFilter) {
            return false;
          }
          if (_ledgerQuery.isNotEmpty) {
            final matchesRef = (tx.referenceNumber ?? '').toLowerCase().contains(_ledgerQuery);
            final matchesName = (tx.customerName ?? '').toLowerCase().contains(_ledgerQuery);
            final matchesPhone = (tx.customerPhone ?? '').toLowerCase().contains(_ledgerQuery);
            final matchesNotes = (tx.notes ?? '').toLowerCase().contains(_ledgerQuery);
            if (!matchesRef && !matchesName && !matchesPhone && !matchesNotes) return false;
          }
          return true;
        }).toList();

        final totalPages = (transactions.length / _ledgerPageSize).ceil().clamp(1, 9999);
        final safePage = _ledgerPage.clamp(0, totalPages - 1);
        final pageStart = safePage * _ledgerPageSize;
        final pageEnd = (pageStart + _ledgerPageSize).clamp(0, transactions.length);
        final pagedTransactions = transactions.isEmpty
            ? const <GcashTransaction>[]
            : transactions.sublist(pageStart, pageEnd);

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    decoration: SoftDecorations.card(context, radius: 14),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${tr.isTaglish ? 'Ngayon' : 'Today'}: In ${_formatPeso(todayCashIn, decimals: 0)} • Out ${_formatPeso(todayCashOut, decimals: 0)}',
                            style: AppTheme.body(fontSize: 11.5, fontWeight: FontWeight.w600)
                                .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '+${_formatPeso(todayFees)} ${tr.isTaglish ? 'Tubo' : 'Fees'}',
                          style: AppTheme.heading(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: isLight ? AppColors.success : AppColors.successDark,
                          ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _ledgerSearchCtrl,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      hintText: tr.isTaglish
                          ? 'Hanapin ref no. o customer...'
                          : 'Search ref or customer...',
                      isDense: true,
                      suffixIcon: _ledgerQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () => _ledgerSearchCtrl.clear(),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          showCheckmark: false,
                          label: Text(
                            tr.isTaglish ? 'Ngayon (${todayTxns.length})' : 'Today (${todayTxns.length})',
                          ),
                          selected: _ledgerTodayOnly,
                          onSelected: (_) => setState(() {
                            _ledgerTodayOnly = !_ledgerTodayOnly;
                            _ledgerPage = 0;
                          }),
                        ),
                        const SizedBox(width: 6),
                        _buildLedgerFilterChip('ALL', tr.isTaglish ? 'Lahat' : 'All'),
                        const SizedBox(width: 6),
                        _buildLedgerFilterChip('CASH_IN', 'Cash-In'),
                        const SizedBox(width: 6),
                        _buildLedgerFilterChip('CASH_OUT', 'Cash-Out'),
                        const SizedBox(width: 6),
                        _buildLedgerFilterChip('ELOAD', 'E-Load'),
                        const SizedBox(width: 6),
                        _buildLedgerFilterChip('STORE_PAYMENT', 'Store Sale'),
                        const SizedBox(width: 10),
                        Container(width: 1, height: 20, color: borderColor),
                        const SizedBox(width: 10),
                        _buildProviderFilterChip('ALL', tr.isTaglish ? 'Lahat Wallet' : 'All Wallets'),
                        const SizedBox(width: 6),
                        ..._walletProviders.expand((p) => [
                              _buildProviderFilterChip(p, p),
                              const SizedBox(width: 6),
                            ]),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: transactions.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: TindaEmptyState(
                          icon: Icons.receipt_long_outlined,
                          title: allTransactions.isEmpty
                              ? (tr.isTaglish
                                  ? 'Wala pang E-Wallet transaction'
                                  : 'No E-Wallet transactions yet')
                              : (tr.isTaglish
                                  ? 'Walang tumugmang transaksyon'
                                  : 'No matching transactions'),
                          subtitle: allTransactions.isEmpty
                              ? (tr.isTaglish
                                  ? 'Gumamit ng Cash-In, Cash-Out, o E-Load sa itaas.'
                                  : 'Record a Cash-In, Cash-Out, or E-Load above.')
                              : (tr.isTaglish
                                  ? 'Subukang palitan ang filter o search keyword.'
                                  : 'Try changing the filter chips or search term.'),
                        ),
                      ),
                    )
                  : CustomScrollView(
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          sliver: SliverList.builder(
                            addAutomaticKeepAlives: false,
                            addSemanticIndexes: false,
                            itemCount: pagedTransactions.length,
                            itemBuilder: (context, index) {
                              final tx = pagedTransactions[index];
                              final isFirst = index == 0;
                              final isLast = index == pagedTransactions.length - 1;
                              final isCashOut = tx.transactionType == 'CASH_OUT';
                              final isEload = tx.transactionType == 'ELOAD';
                              final isStorePayment = tx.transactionType == 'STORE_PAYMENT';
                              final isFloatAdj = tx.transactionType == 'FLOAT_ADJUSTMENT';
                              final isCashAdj = tx.transactionType == 'CASH_ADJUSTMENT';
                              final provider = _extractProvider(tx.notes);
                              final providerCol = _providerColor(provider);

                              Color typeColor =
                                  isLight ? Colors.blue.shade600 : AppColors.gcashDark;
                              String typeLabel = 'Cash-In';
                              IconData typeIcon = Icons.arrow_upward_rounded;

                              if (isCashOut) {
                                typeColor = isLight ? AppColors.primary : AppColors.primaryDark;
                                typeLabel = 'Cash-Out';
                                typeIcon = Icons.arrow_downward_rounded;
                              } else if (isEload) {
                                typeColor = isLight ? AppColors.success : AppColors.successDark;
                                typeLabel = 'E-Load';
                                typeIcon = Icons.sim_card_outlined;
                              } else if (isStorePayment) {
                                typeColor = isLight
                                    ? Colors.purple.shade600
                                    : Colors.purple.shade300;
                                typeLabel = 'Store Sale';
                                typeIcon = Icons.shopping_bag_outlined;
                              } else if (isFloatAdj) {
                                typeColor = isLight
                                    ? Colors.teal.shade600
                                    : AppColors.successDark;
                                typeLabel = tx.amount >= 0 ? 'E-Wallet Top-up' : 'E-Wallet Withdraw';
                                typeIcon = Icons.account_balance_wallet_outlined;
                              } else if (isCashAdj) {
                                typeColor = isLight
                                    ? Colors.amber.shade800
                                    : const Color(0xFFFBBF24);
                                typeLabel = tx.amount >= 0 ? 'Cash Top-up' : 'Cash Withdraw';
                                typeIcon = Icons.payments_outlined;
                              }

                              final ts = tx.timestamp;
                              final timeLabel =
                                  '${ts.month}/${ts.day} ${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}';
                              final rowBg =
                                  isLight ? AppColors.surfaceLight : AppColors.surfaceDark;
                              final rowRadius = BorderRadius.vertical(
                                top: isFirst ? const Radius.circular(12) : Radius.zero,
                                bottom: isLast ? const Radius.circular(12) : Radius.zero,
                              );

                              return DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: rowBg,
                                    borderRadius: rowRadius,
                                    border: Border(
                                      top: isFirst
                                          ? BorderSide(color: borderColor, width: 1.0)
                                          : BorderSide.none,
                                      left: BorderSide(color: borderColor, width: 1.0),
                                      right: BorderSide(color: borderColor, width: 1.0),
                                      bottom: BorderSide(color: borderColor, width: 1.0),
                                    ),
                                  ),
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      borderRadius: rowRadius,
                                      onLongPress: (tx.transactionType == 'CASH_IN' ||
                                              tx.transactionType == 'CASH_OUT')
                                          ? () {
                                              FeedbackHelper.triggerSelectionClick();
                                              _showTransactionModal(
                                                context,
                                                db,
                                                tr,
                                                isCashIn: tx.transactionType == 'CASH_IN',
                                                currentBalance: balance,
                                                initialPhone: tx.customerPhone,
                                                initialName: tx.customerName,
                                                initialAmount: tx.amount,
                                                initialProvider: provider,
                                              );
                                            }
                                          : null,
                                      onTap: () => _showLedgerDetailsModal(
                                        context,
                                        db,
                                        tr,
                                        tx: tx,
                                        typeLabel: typeLabel,
                                        provider: provider,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 12,
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 38,
                                              height: 38,
                                              decoration: BoxDecoration(
                                                color: typeColor.withAlpha(24),
                                                borderRadius: BorderRadius.circular(10),
                                                border: Border.all(
                                                  color: typeColor.withAlpha(55),
                                                  width: 1.0,
                                                ),
                                              ),
                                              child: Icon(typeIcon, color: typeColor, size: 19),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Container(
                                                        padding: const EdgeInsets.symmetric(
                                                          horizontal: 6,
                                                          vertical: 2,
                                                        ),
                                                        decoration: BoxDecoration(
                                                          color: typeColor.withAlpha(25),
                                                          borderRadius: BorderRadius.circular(4),
                                                        ),
                                                        child: Text(
                                                          typeLabel,
                                                          style: AppTheme.body(
                                                            fontSize: 10,
                                                            fontWeight: FontWeight.w700,
                                                            color: typeColor,
                                                          ),
                                                        ),
                                                      ),
                                                      if (!isFloatAdj && !isCashAdj) ...[
                                                        const SizedBox(width: 7),
                                                        Container(
                                                          width: 8,
                                                          height: 8,
                                                          decoration: BoxDecoration(
                                                            color: providerCol,
                                                            shape: BoxShape.circle,
                                                          ),
                                                        ),
                                                        const SizedBox(width: 4),
                                                        Text(
                                                          provider,
                                                          style: AppTheme.body(
                                                            fontSize: 11,
                                                            fontWeight: FontWeight.w600,
                                                            color: isLight
                                                                ? AppColors.textSecondaryLight
                                                                : AppColors.textSecondaryDark,
                                                          ),
                                                        ),
                                                      ],
                                                      const Spacer(),
                                                      const SizedBox(width: 8),
                                                      Text(
                                                        _formatPeso(tx.amount),
                                                        style: AppTheme.heading(
                                                          fontSize: 15,
                                                          fontWeight: FontWeight.w800,
                                                          color: tx.amount < 0
                                                              ? (isLight
                                                                  ? AppColors.alert
                                                                  : AppColors.alertDark)
                                                              : (isLight
                                                                  ? AppColors.textPrimaryLight
                                                                  : AppColors.textPrimaryDark),
                                                        ).copyWith(
                                                          fontFeatures: const [
                                                            FontFeature.tabularFigures(),
                                                          ],
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Row(
                                                    children: [
                                                      Expanded(
                                                        child: Text(
                                                          [
                                                            timeLabel,
                                                            if (tx.customerName != null &&
                                                                tx.customerName!.isNotEmpty)
                                                              tx.customerName!,
                                                            if (tx.customerPhone != null &&
                                                                tx.customerPhone!.isNotEmpty)
                                                              tx.customerPhone!,
                                                          ].join(' • '),
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                          style: AppTheme.body(
                                                            fontSize: 11,
                                                            color: isLight
                                                                ? AppColors.textSecondaryLight
                                                                : AppColors.textSecondaryDark,
                                                          ),
                                                        ),
                                                      ),
                                                      if (tx.feeCharged > 0) ...[
                                                        const SizedBox(width: 8),
                                                        Text(
                                                          '+${_formatPeso(tx.feeCharged)} Fee',
                                                          style: AppTheme.heading(
                                                            fontSize: 12,
                                                            fontWeight: FontWeight.w700,
                                                            color: isLight
                                                                ? AppColors.primary
                                                                : AppColors.primaryDark,
                                                          ).copyWith(
                                                            fontFeatures: const [
                                                              FontFeature.tabularFigures(),
                                                            ],
                                                          ),
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                  if (tx.referenceNumber != null &&
                                                      tx.referenceNumber!.isNotEmpty) ...[
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      'Ref: ${tx.referenceNumber!}',
                                                      style: AppTheme.mono(
                                                        fontSize: 10,
                                                        color: isLight
                                                            ? Colors.blue.shade900
                                                            : Colors.blue.shade300,
                                                        fontWeight: FontWeight.w600,
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              );
                            },
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              16,
                              totalPages > 1 ? 12 : 0,
                              16,
                              16,
                            ),
                            child: totalPages > 1
                                ? TindaPaginationBar(
                                    currentPage: safePage,
                                    totalPages: totalPages,
                                    totalItems: transactions.length,
                                    isTaglish: tr.isTaglish,
                                    onPrevious: safePage > 0
                                        ? () => setState(() => _ledgerPage = safePage - 1)
                                        : null,
                                    onNext: safePage < totalPages - 1
                                        ? () => setState(() => _ledgerPage = safePage + 1)
                                        : null,
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLedgerFilterChip(String key, String label) {
    return ChoiceChip(
      showCheckmark: false,
      label: Text(label),
      selected: _ledgerTypeFilter == key,
      onSelected: (_) => setState(() {
        _ledgerTypeFilter = key;
        _ledgerPage = 0;
      }),
    );
  }

  Widget _buildProviderFilterChip(String key, String label) {
    return ChoiceChip(
      showCheckmark: false,
      label: Text(label),
      selected: _ledgerProviderFilter == key,
      onSelected: (_) => setState(() {
        _ledgerProviderFilter = key;
        _ledgerPage = 0;
      }),
    );
  }

  // --------------------------------------------------------------------------
  // CUSTOMIZABLE FEE SCHEDULE BRACKETS VIEW
  // --------------------------------------------------------------------------

  Widget _buildFeeScheduleView(AppDatabase db, AppStrings tr, bool isLight, Color borderColor) {
    return StreamBuilder<List<GcashFeeBracket>>(
      stream: _feeBracketsStream,
      initialData: _lastFeeBrackets ?? ref.read(gcashFeeBracketsStreamProvider).asData?.value,
      builder: (context, snapshot) {
        if (snapshot.hasData) _lastFeeBrackets = snapshot.data;
        if (!snapshot.hasData && snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox.shrink();
        }
        final brackets = snapshot.data ?? [];

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  tr.feeSchedule,
                  style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 16),
                ),
                TextButton.icon(
                  onPressed: () => _showEditBracketModal(context, db, tr),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: Text(
                    tr.isTaglish ? 'Magdagdag ng Bracket' : 'Add Bracket',
                    style: AppTheme.heading(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              decoration: SoftDecorations.card(context, radius: 14),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          tr.isTaglish ? 'Saklaw ng Halaga' : 'Amount Range',
                          style: AppTheme.body(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark,
                          ),
                        ),
                        Text(
                          tr.isTaglish ? 'Patong (Fee)' : 'Convenience Fee',
                          style: AppTheme.body(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(color: borderColor, height: 1),
                  if (brackets.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        tr.isTaglish ? 'Walang fee brackets.' : 'No fee brackets found.',
                        style: AppTheme.body(color: Colors.grey.shade600, fontSize: 12),
                      ),
                    ),
                  ...brackets.map((b) {
                    final rangeStr = '₱ ${b.minAmount.toStringAsFixed(0)} - ₱ ${b.maxAmount.toStringAsFixed(0)}';
                    final feeStr = b.percentageFee > 0
                        ? '${b.percentageFee.toStringAsFixed(1)}%'
                        : '₱ ${b.fixedFee.toStringAsFixed(2)}';

                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                      title: Text(rangeStr, style: AppTheme.body(fontWeight: FontWeight.w600, fontSize: 13)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            feeStr,
                            style: AppTheme.heading(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: isLight ? AppColors.primary : AppColors.primaryDark,
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            onPressed: () => _showEditBracketModal(context, db, tr, bracket: b),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 16,
                              color: isLight ? AppColors.alert : AppColors.alertDark,
                            ),
                            onPressed: () async {
                              await db.deleteFeeBracket(b.id);
                              if (context.mounted) {
                                showTindaToast(
                                  context,
                                  tr.isTaglish ? 'Naalis ang bracket!' : 'Bracket removed!',
                                  type: TindaToastType.info,
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  // --------------------------------------------------------------------------
  // EDIT BRACKET MODAL
  // --------------------------------------------------------------------------

  void _showEditBracketModal(BuildContext context, AppDatabase db, AppStrings tr, {GcashFeeBracket? bracket}) {
    final minCtrl = TextEditingController(text: bracket?.minAmount.toStringAsFixed(0) ?? '');
    final maxCtrl = TextEditingController(text: bracket?.maxAmount.toStringAsFixed(0) ?? '');
    final fixedCtrl = TextEditingController(text: bracket?.fixedFee.toStringAsFixed(2) ?? '');
    final percentCtrl = TextEditingController(text: bracket?.percentageFee.toStringAsFixed(1) ?? '0.0');

    _showAdaptiveModal(
      context,
      builder: (ctx, isDialog) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    bracket == null
                        ? (tr.isTaglish ? 'Magdagdag ng Fee Bracket' : 'Add Fee Bracket')
                        : (tr.isTaglish ? 'I-edit ang Fee Bracket' : 'Edit Fee Bracket'),
                    style: AppTheme.heading(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                if (isDialog)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
              ],
            ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: minCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: tr.isTaglish ? 'Pinakamababa (Min ₱)' : 'Min Amount (₱)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: maxCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: tr.isTaglish ? 'Pinakamataas (Max ₱)' : 'Max Amount (₱)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: fixedCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: tr.isTaglish ? 'Fixed Fee (₱)' : 'Fixed Fee (₱)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: percentCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Percentage (%)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              ElevatedButton(
                onPressed: () async {
                  final minAmt = double.tryParse(minCtrl.text.trim()) ?? 0.0;
                  final maxAmt = double.tryParse(maxCtrl.text.trim()) ?? 0.0;
                  final fixedFee = double.tryParse(fixedCtrl.text.trim()) ?? 0.0;
                  final percentage = double.tryParse(percentCtrl.text.trim()) ?? 0.0;

                  if (maxAmt <= minAmt) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(tr.isTaglish ? 'Dapat mas mataas ang Max kaysa Min!' : 'Max amount must exceed min!'),
                        backgroundColor: Colors.redAccent,
                      ),
                    );
                    return;
                  }

                  final id = bracket?.id ?? _uuid.v4();
                  await db.saveFeeBracket(
                    GcashFeeConfigCompanion.insert(
                      id: id,
                      minAmount: minAmt,
                      maxAmount: maxAmt,
                      fixedFee: drift.Value(fixedFee),
                      percentageFee: drift.Value(percentage),
                    ),
                  );

                  if (context.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(tr.isTaglish ? '✅ Na-save ang Fee Bracket!' : '✅ Fee Bracket saved!'),
                        backgroundColor: AppColors.primary,
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                ),
                child: Text(tr.isTaglish ? 'I-SAVE ANG BRACKET' : 'SAVE BRACKET'),
              ),
          ],
        );
      },
    );
  }

  // --------------------------------------------------------------------------
  // END-OF-DAY REPORT, LEDGER DETAILS/VOID, E-LOAD & REBALANCE MODALS
  // --------------------------------------------------------------------------

  Future<void> _copyEndOfDayReport(
    BuildContext context,
    AppDatabase db,
    AppStrings tr,
  ) async {
    final balance = await db.watchDualFloatBalance().first;
    final allTxns = await db.watchGcashTransactions().first;
    final profile = ref.read(storeProfileProvider);
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayTxns = allTxns.where((t) => !t.timestamp.isBefore(todayStart)).toList();

    final todayIn = todayTxns
        .where((t) => t.transactionType == 'CASH_IN')
        .fold<double>(0.0, (s, t) => s + t.amount);
    final todayOut = todayTxns
        .where((t) => t.transactionType == 'CASH_OUT')
        .fold<double>(0.0, (s, t) => s + t.amount);
    final todayEload = todayTxns
        .where((t) => t.transactionType == 'ELOAD')
        .fold<double>(0.0, (s, t) => s + t.amount);
    final todayFees = todayTxns.fold<double>(0.0, (s, t) => s + t.feeCharged);

    final report = StringBuffer()
      ..writeln('${profile.storeName} — E-Wallet EOD (${now.month}/${now.day}/${now.year})')
      ..writeln('E-Wallet Balance: ₱${balance.gcashFloat.toStringAsFixed(2)}')
      ..writeln('Cash Drawer: ₱${balance.cashDrawer.toStringAsFixed(2)}')
      ..writeln('Today Cash-In: ₱${todayIn.toStringAsFixed(2)}')
      ..writeln('Today Cash-Out: ₱${todayOut.toStringAsFixed(2)}')
      ..writeln('Today E-Load: ₱${todayEload.toStringAsFixed(2)}')
      ..writeln('Today Fee Profit: +₱${todayFees.toStringAsFixed(2)} (${todayTxns.length} txns)');

    await Clipboard.setData(ClipboardData(text: report.toString().trim()));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr.isTaglish ? 'Nakopya ang E-Wallet EOD Report!' : 'E-Wallet EOD Report copied!',
          ),
          backgroundColor: AppColors.primary,
        ),
      );
    }
  }

  void _showLedgerDetailsModal(
    BuildContext context,
    AppDatabase db,
    AppStrings tr, {
    required GcashTransaction tx,
    required String typeLabel,
    required String provider,
  }) {
    final profile = ref.read(storeProfileProvider);
    final ts = tx.timestamp;
    final dateStr =
        '${ts.month}/${ts.day}/${ts.year} ${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}';

    _showAdaptiveModal(
      context,
      maxWidth: 460,
      builder: (ctx, isDialog) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$typeLabel • $provider',
                  style: AppTheme.heading(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              if (isDialog)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(ctx),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '₱ ${tx.amount.toStringAsFixed(2)}',
            style: AppTheme.heading(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.primary)
                .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          if (tx.feeCharged > 0)
            Text(
              '+₱${tx.feeCharged.toStringAsFixed(2)} ${tr.isTaglish ? 'Patong (Fee)' : 'Convenience Fee'}',
              style: AppTheme.body(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.success),
            ),
          const SizedBox(height: 10),
          Divider(
            height: 1,
            color: Theme.of(ctx).brightness == Brightness.light
                ? AppColors.borderLight
                : AppColors.borderDark,
          ),
          const SizedBox(height: 10),
          Text('Time: $dateStr', style: AppTheme.body(fontSize: 12)),
          if (tx.customerName != null && tx.customerName!.isNotEmpty)
            Text('Customer: ${tx.customerName!}', style: AppTheme.body(fontSize: 12)),
          if (tx.customerPhone != null && tx.customerPhone!.isNotEmpty)
            Text('Phone: ${tx.customerPhone!}', style: AppTheme.body(fontSize: 12)),
          if (tx.referenceNumber != null && tx.referenceNumber!.isNotEmpty)
            Text('Ref No.: ${tx.referenceNumber!}', style: AppTheme.mono(fontSize: 12)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  onPressed: () async {
                    final footer = profile.receiptFooter.isNotEmpty ? '\n${profile.receiptFooter}' : '';
                    final refLine = (tx.referenceNumber != null && tx.referenceNumber!.isNotEmpty)
                        ? '\nRef: ${tx.referenceNumber}'
                        : '';
                    final receipt =
                        '${profile.storeName}\n$typeLabel ($provider) • $dateStr\nAmount: ₱${tx.amount.toStringAsFixed(2)} | Fee: ₱${tx.feeCharged.toStringAsFixed(2)}$refLine$footer';
                    await Clipboard.setData(ClipboardData(text: receipt));
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(tr.isTaglish ? 'Nakopya ang resibo!' : 'Receipt copied!'),
                          backgroundColor: AppColors.primary,
                        ),
                      );
                    }
                  },
                  label: Text(tr.isTaglish ? 'Resibo' : 'Copy Receipt'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.alert,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(0, 40),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 15),
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: ctx,
                      builder: (dCtx) => AlertDialog(
                        title: Text(
                          tr.isTaglish ? 'I-void ang Transaksyon?' : 'Void Transaction?',
                          style: AppTheme.heading(fontWeight: FontWeight.w700),
                        ),
                        content: Text(
                          '$typeLabel ($provider) • ₱${tx.amount.toStringAsFixed(2)}',
                          style: AppTheme.body(fontSize: 13),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dCtx, false),
                            child: Text(tr.isTaglish ? 'Hindi' : 'Cancel'),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.alert,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => Navigator.pop(dCtx, true),
                            child: Text(tr.isTaglish ? 'I-void' : 'Void'),
                          ),
                        ],
                      ),
                    );
                    if (confirm != true) return;
                    await db.deleteGcashTransaction(tx.id);
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            tr.isTaglish
                                ? 'Na-void ang transaksyon at na-update ang balanse.'
                                : 'Transaction voided & balances recalculated.',
                          ),
                          backgroundColor: AppColors.alert,
                        ),
                      );
                    }
                  },
                  label: Text(tr.isTaglish ? 'I-void' : 'Void'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showEloadModal(
    BuildContext context,
    AppDatabase db,
    AppStrings tr, {
    required DualFloatBalance currentBalance,
  }) {
    final phoneCtrl = TextEditingController();
    final amountCtrl = TextEditingController(text: '50');
    final feeCtrl = TextEditingController(text: '3.00');
    String selectedNetwork = 'Smart';

    _showAdaptiveModal(
      context,
      maxWidth: 480,
      builder: (ctx, isDialog) => StatefulBuilder(
        builder: (sheetCtx, setModalState) {
          final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
          final fee = double.tryParse(feeCtrl.text.trim()) ?? 0.0;
          final totalCollect = amt + fee;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr.isTaglish ? 'Mag-Load (E-Load)' : 'Record E-Load',
                      style: AppTheme.heading(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (isDialog)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: _eloadNetworks.map((net) {
                  return ChoiceChip(
                    label: Text(net, style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w700)),
                    selected: selectedNetwork == net,
                    onSelected: (_) => setModalState(() => selectedNetwork = net),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: tr.isTaglish ? 'Mobile Number (09xx...)' : 'Mobile Number',
                  prefixIcon: const Icon(Icons.phone_android_rounded, size: 18),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setModalState(() {}),
                      decoration: const InputDecoration(labelText: 'Load Amount (₱)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: feeCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setModalState(() {}),
                      decoration: InputDecoration(labelText: tr.isTaglish ? 'Patong (₱)' : 'Fee (₱)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [15, 20, 50, 100, 300].map((v) {
                  return ActionChip(
                    label: Text('₱$v', style: AppTheme.body(fontSize: 11)),
                    onPressed: () {
                      amountCtrl.text = '$v';
                      setModalState(() {});
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Container(
                decoration: SoftDecorations.card(sheetCtx, radius: 14),
                padding: const EdgeInsets.all(12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tr.isTaglish ? 'Singilin sa Customer:' : 'Collect Cash:',
                      style: AppTheme.body(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '₱ ${totalCollect.toStringAsFixed(2)}',
                      style: AppTheme.heading(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.primary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () async {
                  if (amt <= 0) return;
                  await db.recordGcash(
                    transactionType: 'ELOAD',
                    amount: amt,
                    feeCharged: fee,
                    customerPhone: phoneCtrl.text.trim().isEmpty ? null : phoneCtrl.text.trim(),
                    notes: '[$selectedNetwork] E-Load',
                  );
                  await FeedbackHelper.triggerSuccessFeedback();
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (context.mounted) {
                    showTindaToast(
                      context,
                      '$selectedNetwork E-Load ₱${amt.toStringAsFixed(0)} logged!',
                      type: TindaToastType.success,
                    );
                  }
                },
                child: Text(tr.isTaglish ? 'I-SAVE ANG E-LOAD' : 'RECORD E-LOAD'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showAdjustFloatDialog(BuildContext context, AppDatabase db, AppStrings tr) {
    final amountCtrl = TextEditingController();
    bool targetWallet = true;
    bool isTopUp = true;

    _showAdaptiveModal(
      context,
      maxWidth: 460,
      builder: (dlgCtx, isDialog) => StatefulBuilder(
        builder: (dlgCtx, setDialogState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr.isTaglish ? 'I-adjust ang E-Wallet / Cash Float' : 'Rebalance E-Wallet / Cash Float',
                    style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 17),
                  ),
                ),
                if (isDialog)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(dlgCtx),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('E-Wallet')),
                ButtonSegment(value: false, label: Text('Cash Drawer')),
              ],
              selected: {targetWallet},
              onSelectionChanged: (v) => setDialogState(() => targetWallet = v.first),
            ),
            const SizedBox(height: 10),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: true,
                  label: Text(tr.isTaglish ? 'Dagdag (+)' : 'Top-up (+)'),
                ),
                ButtonSegment(
                  value: false,
                  label: Text(tr.isTaglish ? 'Bawas (-)' : 'Withdraw (-)'),
                ),
              ],
              selected: {isTopUp},
              onSelectionChanged: (v) => setDialogState(() => isTopUp = v.first),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount (₱)',
                hintText: 'e.g. 2000',
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                if (amt <= 0) return;
                final signedAmt = isTopUp ? amt : -amt;
                await db.recordGcash(
                  transactionType: targetWallet ? 'FLOAT_ADJUSTMENT' : 'CASH_ADJUSTMENT',
                  amount: signedAmt,
                  feeCharged: 0.0,
                  notes: '${targetWallet ? 'E-Wallet' : 'Cash Drawer'} ${isTopUp ? 'Top-up' : 'Withdraw'}',
                );
                await FeedbackHelper.triggerSuccessFeedback();
                if (dlgCtx.mounted) Navigator.pop(dlgCtx);
              },
              child: Text(tr.isTaglish ? 'I-save' : 'Apply Adjustment'),
            ),
          ],
        ),
      ),
    );
  }

  void _showTransactionModal(
    BuildContext context,
    AppDatabase db,
    AppStrings tr, {
    required bool isCashIn,
    required DualFloatBalance currentBalance,
    String? initialPhone,
    String? initialName,
    double? initialAmount,
    String? initialProvider,
  }) async {
    final phoneCtrl = TextEditingController(text: initialPhone ?? '');
    final nameCtrl = TextEditingController(text: initialName ?? '');
    final amountCtrl = TextEditingController(
      text: initialAmount != null && initialAmount > 0
          ? initialAmount.toStringAsFixed(initialAmount % 1 == 0 ? 0 : 2)
          : '',
    );
    double calculatedFee = initialAmount != null && initialAmount > 0
        ? await db.calculateGcashFee(initialAmount)
        : 10.0;
    final feeCtrl = TextEditingController(text: calculatedFee.toStringAsFixed(2));
    final refCtrl = TextEditingController();

    bool isDuplicateRef = false;
    bool overrideDuplicate = false;
    bool deductFeeFromCashOut = false;
    String selectedProvider =
        (initialProvider == 'GCash' || initialProvider == 'Maya' || initialProvider == 'Other')
            ? initialProvider!
            : 'GCash';

    if (!context.mounted) return;

    _showAdaptiveModal(
      context,
      builder: (ctx, isDialog) {
        return StatefulBuilder(
          builder: (sheetContext, setModalState) {
            final currentAmount = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
            final lowFloatWarning = isCashIn
                ? (currentAmount > currentBalance.gcashFloat)
                : (currentAmount > currentBalance.cashDrawer);

            void updateFee(String val) async {
              final amt = double.tryParse(val.trim()) ?? 0.0;
              final fee = await db.calculateGcashFee(amt);
              setModalState(() {
                calculatedFee = fee;
                feeCtrl.text = fee.toStringAsFixed(2);
              });
            }

            void checkDuplicateRef(String val) async {
              if (val.trim().isEmpty) {
                setModalState(() {
                  isDuplicateRef = false;
                  overrideDuplicate = false;
                });
                return;
              }
              final isUsed = await db.isReferenceNumberUsed(val.trim());
              setModalState(() {
                isDuplicateRef = isUsed;
                if (!isUsed) overrideDuplicate = false;
              });
            }

            final customerCollectCash = currentAmount + calculatedFee;
            final cashOutHandToCustomer = deductFeeFromCashOut
                ? (currentAmount - calculatedFee).clamp(0.0, double.infinity)
                : currentAmount;
            final isLight = Theme.of(sheetContext).brightness == Brightness.light;
            final modalAccent = isLight ? AppColors.primary : AppColors.primaryDark;
            final headerAccent = isCashIn
                ? (isLight ? Colors.blue.shade600 : AppColors.gcashDark)
                : modalAccent;

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: headerAccent.withAlpha(24),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: headerAccent.withAlpha(55), width: 1.0),
                      ),
                      child: Icon(
                        isCashIn ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                        color: headerAccent,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isCashIn ? tr.cashInAction : tr.cashOutAction,
                        style: AppTheme.heading(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (isDialog)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                  ],
                ),
                const SizedBox(height: 12),

                Wrap(
                  spacing: 8,
                  children: _walletProviders.map((provider) {
                    final baseCol = _providerColor(provider);
                    final col = isLight
                        ? baseCol
                        : (provider == 'GCash'
                            ? AppColors.gcashDark
                            : (provider == 'Maya'
                                ? AppColors.successDark
                                : AppColors.primaryDark));
                    final isSelected = selectedProvider == provider;
                    return ChoiceChip(
                      label: Text(
                        provider,
                        style: AppTheme.body(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isSelected ? col : null,
                        ),
                      ),
                      selected: isSelected,
                      checkmarkColor: col,
                      selectedColor: col.withValues(alpha: 0.16),
                      side: BorderSide(
                        color: isSelected
                            ? col.withValues(alpha: 0.65)
                            : (isLight ? AppColors.borderLight : AppColors.borderDark),
                      ),
                      onSelected: (_) => setModalState(() => selectedProvider = provider),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),

                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: tr.isTaglish
                        ? 'Numero ng $selectedProvider (09xx...)'
                        : '$selectedProvider Phone Number',
                    prefixIcon: const Icon(Icons.phone_android_rounded, size: 20),
                  ),
                ),
                      const SizedBox(height: 10),

                      TextField(
                        controller: nameCtrl,
                        decoration: InputDecoration(
                          labelText: tr.isTaglish ? 'Pangalan ng Customer (Opsyonal)' : 'Customer Name (Optional)',
                          prefixIcon: const Icon(Icons.person_outline_rounded, size: 20),
                        ),
                      ),
                      const SizedBox(height: 10),

                      TextField(
                        controller: amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: updateFee,
                        decoration: InputDecoration(
                          labelText: tr.isTaglish ? 'Halaga (Halimbawa: 500)' : 'Amount (e.g. 500)',
                          prefixIcon: const Icon(Icons.attach_money_rounded, size: 20),
                        ),
                      ),
                      const SizedBox(height: 8),

                      Wrap(
                        spacing: 6,
                        children: [100.0, 300.0, 500.0, 1000.0, 2000.0, 5000.0].map((quickAmt) {
                          return ActionChip(
                            label: Text('₱${quickAmt.toStringAsFixed(0)}', style: AppTheme.body(fontSize: 11)),
                            onPressed: () {
                              amountCtrl.text = quickAmt.toStringAsFixed(0);
                              updateFee(quickAmt.toStringAsFixed(0));
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),

                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: refCtrl,
                              onChanged: checkDuplicateRef,
                              decoration: InputDecoration(
                                labelText: tr.isTaglish
                                    ? '13-digit Reference No. (Opsyonal)'
                                    : '13-digit Reference No. (Optional)',
                                prefixIcon: const Icon(Icons.receipt_rounded, size: 20),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: tr.isTaglish ? 'I-scan ang Resibo (OCR)' : 'Scan Receipt (OCR)',
                            icon: const Icon(Icons.camera_alt_outlined),
                            onPressed: () {
                              _showOcrScanDialog(sheetContext, (extractedRef, extractedAmt) {
                                if (extractedRef != null) {
                                  refCtrl.text = extractedRef;
                                  checkDuplicateRef(extractedRef);
                                }
                                if (extractedAmt != null && extractedAmt > 0) {
                                  amountCtrl.text = extractedAmt.toStringAsFixed(0);
                                  updateFee(extractedAmt.toStringAsFixed(0));
                                }
                              });
                            },
                          ),
                        ],
                      ),

                      if (lowFloatWarning) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: isLight
                                ? Colors.amber.shade50
                                : AppColors.warning.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isLight
                                  ? Colors.amber.shade400
                                  : AppColors.warning.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                color: isLight ? Colors.amber.shade900 : const Color(0xFFFBBF24),
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  isCashIn
                                      ? 'Amount exceeds E-Wallet float (₱${currentBalance.gcashFloat.toStringAsFixed(2)}).'
                                      : 'Amount exceeds Cash Drawer (₱${currentBalance.cashDrawer.toStringAsFixed(2)}).',
                                  style: AppTheme.body(
                                    fontSize: 11,
                                    color: isLight ? Colors.amber.shade900 : const Color(0xFFFBBF24),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      if (isDuplicateRef) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: isLight
                                ? Colors.red.shade50
                                : AppColors.alertDark.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isLight
                                  ? Colors.red.shade300
                                  : AppColors.alertDark.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.warning_amber_rounded,
                                    color: isLight ? Colors.red : AppColors.alertDark,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      tr.isTaglish
                                          ? 'Babala: Naitala na ang Reference No. na ito! Baka recycled screenshot.'
                                          : 'Warning: Duplicate Reference No. detected! Possible recycled screenshot.',
                                      style: AppTheme.body(
                                        fontSize: 11,
                                        color: isLight ? Colors.red.shade900 : AppColors.alertDark,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                controlAffinity: ListTileControlAffinity.leading,
                                value: overrideDuplicate,
                                onChanged: (v) => setModalState(() => overrideDuplicate = v ?? false),
                                title: Text(
                                  tr.isTaglish
                                      ? 'Sigurado akong lehitimo ito (I-override)'
                                      : 'I verified this receipt is legitimate (override)',
                                  style: AppTheme.body(
                                    fontSize: 11,
                                    color: isLight ? Colors.red.shade900 : AppColors.alertDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),

                      // Editable Fee + Clear Cash/GCash Breakdown
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isLight
                              ? AppColors.primaryLight.withAlpha(180)
                              : AppColors.surfaceMutedDark,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isLight
                                ? AppColors.primary.withAlpha(80)
                                : AppColors.borderDark,
                            width: 1.0,
                          ),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    tr.isTaglish ? 'Patong (Editable Fee):' : 'Convenience Fee (Editable):',
                                    style: AppTheme.body(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12,
                                      color: modalAccent,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 96,
                                  child: TextField(
                                    controller: feeCtrl,
                                    textAlign: TextAlign.right,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    style: AppTheme.heading(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                      color: modalAccent,
                                    ),
                                    decoration: const InputDecoration(
                                      prefixText: '₱',
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                    ),
                                    onChanged: (v) {
                                      setModalState(() {
                                        calculatedFee = double.tryParse(v.trim()) ?? 0.0;
                                      });
                                    },
                                  ),
                                ),
                              ],
                            ),
                            if (!isCashIn)
                              CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                value: deductFeeFromCashOut,
                                onChanged: (v) =>
                                    setModalState(() => deductFeeFromCashOut = v ?? false),
                                title: Text(
                                  tr.isTaglish
                                      ? 'Ibawas ang fee sa ibibigay na cash'
                                      : 'Deduct fee from cash payout',
                                  style: AppTheme.body(fontSize: 11),
                                ),
                              ),
                            if (currentAmount > 0) ...[
                              const Divider(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    isCashIn
                                        ? (tr.isTaglish ? 'Singilin sa Customer (Cash):' : 'Collect Cash from Customer:')
                                        : (tr.isTaglish ? 'Ibigay na Cash sa Customer:' : 'Hand Out Cash to Customer:'),
                                    style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    '₱ ${(isCashIn ? customerCollectCash : cashOutHandToCustomer).toStringAsFixed(2)}',
                                    style: AppTheme.heading(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: modalAccent,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      ElevatedButton(
                        onPressed: (isDuplicateRef && !overrideDuplicate)
                            ? null
                            : () async {
                                final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                                if (amt <= 0) {
                                  showTindaToast(
                                    context,
                                    tr.isTaglish
                                        ? 'Maglagay ng wastong halaga!'
                                        : 'Please enter a valid amount!',
                                    type: TindaToastType.error,
                                  );
                                  return;
                                }

                                final txType = isCashIn ? 'CASH_IN' : 'CASH_OUT';
                                final phone = phoneCtrl.text.trim();
                                final name = nameCtrl.text.trim();
                                final refNo = refCtrl.text.trim();

                                await db.recordGcash(
                                  transactionType: txType,
                                  amount: amt,
                                  feeCharged: calculatedFee,
                                  referenceNumber: refNo.isEmpty ? null : refNo,
                                  customerName: name.isEmpty ? null : name,
                                  customerPhone: phone.isEmpty ? null : phone,
                                  notes: '[$selectedProvider]',
                                );

                                await FeedbackHelper.triggerSuccessFeedback();

                                if (context.mounted) {
                                  Navigator.pop(ctx);
                                  showTindaToast(
                                    context,
                                    tr.isTaglish
                                        ? '$selectedProvider ${isCashIn ? "Cash-In" : "Cash-Out"} naitala! (+₱${calculatedFee.toStringAsFixed(2)} tubo)'
                                        : '$selectedProvider ${isCashIn ? "Cash-In" : "Cash-Out"} logged! (+₱${calculatedFee.toStringAsFixed(2)} fee)',
                                    type: TindaToastType.success,
                                  );
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isCashIn
                              ? (isLight ? AppColors.gcash : AppColors.gcashDark)
                              : (isLight ? AppColors.primary : AppColors.primaryDark),
                          foregroundColor: isLight ? Colors.white : const Color(0xFF09090B),
                          minimumSize: const Size.fromHeight(46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(
                          tr.isTaglish ? 'I-REHISTRO ANG TRANSAKSYON' : 'RECORD TRANSACTION',
                          style: AppTheme.heading(fontWeight: FontWeight.w700),
                        ),
                      ),
              ],
            );
          },
        );
      },
    );
  }

  // --------------------------------------------------------------------------
  // OCR SIMULATION & SCAN DIALOG
  // --------------------------------------------------------------------------

  void _showOcrScanDialog(BuildContext context, Function(String? ref, double? amt) onExtracted) {
    final tr = ref.read(stringsProvider);
    final pasteCtrl = TextEditingController();
    final picker = ImagePicker();

    Future<void> pickAndScan(BuildContext dlgCtx, ImageSource source) async {
      final picked = await picker.pickImage(source: source, imageQuality: 90);
      if (picked == null) return;
      final result = await GcashReceiptOcrService.processReceiptImage(picked.path);
      if (!dlgCtx.mounted) return;
      Navigator.pop(dlgCtx);
      onExtracted(result.referenceNumber, result.amount);
    }

    _showAdaptiveModal(
      context,
      maxWidth: 480,
      builder: (dlgCtx, isDialog) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.document_scanner_rounded, color: Colors.blue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr.isTaglish ? 'Scan / I-paste ang Resibo' : 'Scan / Paste Receipt',
                  style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
              if (isDialog)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(dlgCtx),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_supportsMobileOcr) ...[
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      minimumSize: const Size(0, 40),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.camera_alt_rounded, size: 15),
                    onPressed: () => pickAndScan(dlgCtx, ImageSource.camera),
                    label: const Text('Camera OCR'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.photo_library_outlined, size: 15),
                    onPressed: () => pickAndScan(dlgCtx, ImageSource.gallery),
                    label: const Text('Screenshot'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Text(
            tr.isTaglish
                ? 'O i-paste ang SMS resibo ng E-Wallet para kunin ang 13-digit Reference No. at halaga.'
                : 'Or paste E-Wallet SMS receipt text to extract 13-digit Reference No. and amount.',
            style: AppTheme.body(fontSize: 12, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: pasteCtrl,
            maxLines: 4,
            decoration: const InputDecoration(
              hintText: 'e.g. You have received PHP 500.00 of GCash... Ref. No. 1002 481 029412',
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              minimumSize: const Size.fromHeight(46),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              final result = GcashReceiptOcrService.parseRawText(pasteCtrl.text);
              Navigator.pop(dlgCtx);
              onExtracted(result.referenceNumber, result.amount);
            },
            child: Text(tr.isTaglish ? 'I-extract' : 'Extract'),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // PRINT RATE CARD DIALOG
  // --------------------------------------------------------------------------

  void _showPrintRateCardDialog(BuildContext context, AppDatabase db, AppStrings tr) async {
    final brackets = await db.getFeeBrackets();

    if (!context.mounted) return;

    _showAdaptiveModal(
      context,
      builder: (ctx, isDialog) {
        final isLight = Theme.of(ctx).brightness == Brightness.light;
        final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
        final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
        final accent = isLight ? AppColors.primary : AppColors.primaryDark;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr.isTaglish ? 'E-Wallet Rate Card' : 'E-Wallet Rate Card',
                    style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 18),
                  ),
                ),
                if (isDialog)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              tr.isTaglish
                  ? 'Preview ng fee schedule — i-share o i-print bilang PDF:'
                  : 'Fee schedule preview — share or print as PDF:',
              style: AppTheme.body(fontSize: 12, color: subColor),
            ),
            const SizedBox(height: 12),
            // Minimalist Tabular Fee Schedule Preview
            Container(
              decoration: BoxDecoration(
                color: isLight ? AppColors.surfaceLight : AppColors.surfaceDark,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor, width: 1.0),
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'AMOUNT RANGE',
                          style: AppTheme.body(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: subColor,
                          ),
                        ),
                        Text(
                          'FEE',
                          style: AppTheme.body(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: subColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (int i = 0; i < brackets.length; i++) ...[
                    Divider(height: 1, thickness: 1, color: borderColor),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '₱${brackets[i].minAmount.toStringAsFixed(0)} – ₱${brackets[i].maxAmount.toStringAsFixed(0)}',
                            style: AppTheme.mono(fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            brackets[i].percentageFee > 0
                                ? '${brackets[i].percentageFee.toStringAsFixed(1)}%'
                                : '₱${brackets[i].fixedFee.toStringAsFixed(2)}',
                            style: AppTheme.heading(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await RateCardPdfService.printOrShareRateCard(
                        storeName: ref.read(storeProfileProvider).storeName,
                        brackets: brackets,
                        format: RateCardFormat.a4Sheet,
                      );
                    },
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                    label: const Text('A4 PDF'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await RateCardPdfService.printOrShareRateCard(
                        storeName: ref.read(storeProfileProvider).storeName,
                        brackets: brackets,
                        format: RateCardFormat.a5HalfSheet,
                      );
                    },
                    child: const Text('A5 Flyer'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await RateCardPdfService.printOrShareRateCard(
                        storeName: ref.read(storeProfileProvider).storeName,
                        brackets: brackets,
                        format: RateCardFormat.posThermal80mm,
                      );
                    },
                    child: const Text('80mm'),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

}
