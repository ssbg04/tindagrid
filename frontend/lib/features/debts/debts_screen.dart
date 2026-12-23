import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' as drift;
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_colors.dart';
import '../../core/database/app_database.dart';
import '../../core/localization/language_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/frost_surface.dart';
import '../../core/utils/feedback_helper.dart';
import '../../core/widgets/tinda_ui.dart';

class DebtsScreen extends ConsumerStatefulWidget {
  const DebtsScreen({super.key});

  @override
  ConsumerState<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends ConsumerState<DebtsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  static const _uuid = Uuid();

  final TextEditingController _debtSearchCtrl = TextEditingController();
  final TextEditingController _payableSearchCtrl = TextEditingController();
  Timer? _debtSearchDebounce;
  Timer? _payableSearchDebounce;
  String _debtQuery = '';
  String _payableQuery = '';
  String _debtFilter = 'ACTIVE'; // 'ACTIVE', 'OVERDUE', 'PARTIAL', 'PAID'
  String _debtSort = 'NEWEST'; // 'NEWEST', 'BALANCE_DESC', 'DUE_ASC'
  bool _groupByCustomer = false;
  int _debtPage = 0;
  static const int _debtPageSize = 20;
  String _payableFilter = 'ACTIVE'; // 'ACTIVE', 'PAID'
  String _payableSort = 'DUE_ASC'; // 'DUE_ASC', 'BALANCE_DESC', 'NEWEST'
  int _payablePage = 0;
  late final Stream<List<Debt>> _debtsStream;
  late final Stream<List<Payable>> _payablesStream;
  late final Stream<List<Payable>> _urgentPayablesStream;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    final db = ref.read(databaseProvider);
    _debtsStream = db.watchAllDebts();
    _payablesStream = db.watchAllPayables();
    _urgentPayablesStream = db.watchPayablesDueSoon(threshold: const Duration(hours: 48));
    _debtSearchCtrl.addListener(() {
      _debtSearchDebounce?.cancel();
      _debtSearchDebounce = Timer(const Duration(milliseconds: 150), () {
        if (mounted) {
          setState(() {
            _debtQuery = _debtSearchCtrl.text.trim().toLowerCase();
            _debtPage = 0;
          });
        }
      });
    });
    _payableSearchCtrl.addListener(() {
      _payableSearchDebounce?.cancel();
      _payableSearchDebounce = Timer(const Duration(milliseconds: 150), () {
        if (mounted) {
          setState(() {
            _payableQuery = _payableSearchCtrl.text.trim().toLowerCase();
            _payablePage = 0;
          });
        }
      });
    });
  }

  @override
  void dispose() {
    _debtSearchDebounce?.cancel();
    _payableSearchDebounce?.cancel();
    _tabController.dispose();
    _debtSearchCtrl.dispose();
    _payableSearchCtrl.dispose();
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
          tr.debtsTitle,
          style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 20),
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: isLight ? AppColors.primary : AppColors.primaryDark,
          labelColor: isLight ? AppColors.primary : Colors.white,
          unselectedLabelColor: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark,
          tabs: [
            Tab(text: tr.isTaglish ? 'Pautang sa Tao' : 'Customer Debts'),
            Tab(text: tr.isTaglish ? 'Utang sa Bodega' : 'Supplier Payables'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: tr.recordNewDebt,
            icon: Icon(
              Icons.person_add_alt_1_rounded,
              color: isLight ? AppColors.primary : AppColors.primaryDark,
            ),
            onPressed: () {
              if (_tabController.index == 0) {
                _showAddCustomerDebtModal(context, db, tr);
              } else {
                _showAddSupplierPayableModal(context, db, tr);
              }
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildCustomerDebtsTab(db, tr, isLight, borderColor),
          _buildSupplierPayablesTab(db, tr, isLight, borderColor),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // TAB 1: PAUTANG SA TAO (RECEIVABLES)
  // --------------------------------------------------------------------------

  Widget _buildCustomerDebtsTab(AppDatabase db, AppStrings tr, bool isLight, Color borderColor) {
    return StreamBuilder<List<Debt>>(
      stream: _debtsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Database error: ${snapshot.error}',
                style: AppTheme.body(color: AppColors.alert),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        final allDebts = snapshot.data ?? [];
        final now = DateTime.now();
        final activeDebts = allDebts.where((d) => d.status != 'PAID').toList();
        final overdueCount = activeDebts
            .where((d) => d.dueDate != null && d.dueDate!.isBefore(now))
            .length;
        final paidCount = allDebts.where((d) => d.status == 'PAID').length;
        final totalCollectibles = activeDebts.fold(0.0, (sum, d) => sum + d.remainingBalance);

        final debtList = allDebts.where((d) {
          if (_debtQuery.isNotEmpty) {
            final matchesName = d.customerName.toLowerCase().contains(_debtQuery);
            final matchesPhone = (d.customerPhone ?? '').toLowerCase().contains(_debtQuery);
            final matchesNotes = (d.notes ?? '').toLowerCase().contains(_debtQuery);
            if (!matchesName && !matchesPhone && !matchesNotes) return false;
          }
          switch (_debtFilter) {
            case 'OVERDUE':
              return d.status != 'PAID' && d.dueDate != null && d.dueDate!.isBefore(now);
            case 'PARTIAL':
              return d.status == 'PARTIALLY_PAID';
            case 'PAID':
              return d.status == 'PAID';
            case 'ACTIVE':
            default:
              return d.status != 'PAID';
          }
        }).toList();

        switch (_debtSort) {
          case 'BALANCE_DESC':
            debtList.sort((a, b) => b.remainingBalance.compareTo(a.remainingBalance));
            break;
          case 'DUE_ASC':
            debtList.sort((a, b) {
              if (a.dueDate == null && b.dueDate == null) return 0;
              if (a.dueDate == null) return 1;
              if (b.dueDate == null) return -1;
              return a.dueDate!.compareTo(b.dueDate!);
            });
            break;
          case 'NEWEST':
          default:
            debtList.sort((a, b) => b.borrowedDate.compareTo(a.borrowedDate));
            break;
        }

        final totalPages =
            debtList.isEmpty ? 1 : ((debtList.length - 1) ~/ _debtPageSize) + 1;
        final safePage = _debtPage.clamp(0, totalPages - 1);
        final start = safePage * _debtPageSize;
        final end = (start + _debtPageSize).clamp(0, debtList.length);
        final pagedDebts = debtList.sublist(start, end);

        final Map<String, List<Debt>> groupedByCustomer = {};
        if (_groupByCustomer) {
          for (final d in debtList) {
            final key = d.customerName.trim().toLowerCase();
            groupedByCustomer.putIfAbsent(key, () => []).add(d);
          }
        }
        final customerGroups = groupedByCustomer.values.toList()
          ..sort((a, b) {
            final sumA = a.fold<double>(0.0, (s, e) => s + e.remainingBalance);
            final sumB = b.fold<double>(0.0, (s, e) => s + e.remainingBalance);
            return sumB.compareTo(sumA);
          });

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Collectibles Summary Card
                        TindaStatCard(
                          title: tr.totalCollectibles,
                          value: '₱ ${totalCollectibles.toStringAsFixed(2)}',
                          subtitle:
                              '${activeDebts.length} ${tr.activeDebtors}${overdueCount > 0 ? ' • $overdueCount overdue' : ''}',
                          icon: Icons.menu_book_rounded,
                          color: overdueCount > 0 ? AppColors.alert : AppColors.warning,
                        ),
                        const SizedBox(height: 14),

                        // Search, Sort & Group View Bar
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _debtSearchCtrl,
                                decoration: InputDecoration(
                                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                                  hintText: tr.isTaglish
                                      ? 'Hanapin ang suki o telepono...'
                                      : 'Search borrower, phone, or notes...',
                                  isDense: true,
                                  suffixIcon: _debtQuery.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear_rounded, size: 18),
                                          onPressed: () => _debtSearchCtrl.clear(),
                                        )
                                      : null,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              height: 44,
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(
                                color: isLight ? AppColors.surfaceLight : AppColors.surfaceDark,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: borderColor),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _debtSort,
                                  isDense: true,
                                  borderRadius: BorderRadius.circular(12),
                                  icon: const Icon(Icons.sort_rounded, size: 17),
                                  style: AppTheme.body(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isLight
                                        ? AppColors.textPrimaryLight
                                        : AppColors.textPrimaryDark,
                                  ),
                                  items: [
                                    DropdownMenuItem(
                                      value: 'NEWEST',
                                      child: Text(tr.isTaglish ? 'Pinakabago' : 'Newest'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'BALANCE_DESC',
                                      child: Text(tr.isTaglish ? 'Pinakamalaki' : 'Highest'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'DUE_ASC',
                                      child: Text(tr.isTaglish ? 'Malapit Due' : 'Soonest Due'),
                                    ),
                                  ],
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() {
                                        _debtSort = val;
                                        _debtPage = 0;
                                      });
                                    }
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _buildDebtFilterChip('ACTIVE', '${tr.isTaglish ? 'Aktibo' : 'Active'} (${activeDebts.length})'),
                              const SizedBox(width: 8),
                              _buildDebtFilterChip('OVERDUE', '${tr.isTaglish ? 'Lagpas Due' : 'Overdue'} ($overdueCount)'),
                              const SizedBox(width: 8),
                              _buildDebtFilterChip('PARTIAL', tr.isTaglish ? 'May Bawas' : 'Partial'),
                              const SizedBox(width: 8),
                              _buildDebtFilterChip('PAID', '${tr.isTaglish ? 'Bayad na' : 'Paid'} ($paidCount)'),
                              const SizedBox(width: 8),
                              FilterChip(
                                selected: _groupByCustomer,
                                label: Text(
                                  tr.isTaglish ? 'I-grupo bawat Suki' : 'By Customer',
                                  style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                                selectedColor: AppColors.primary.withValues(alpha: 0.18),
                                onSelected: (v) => setState(() {
                                  _groupByCustomer = v;
                                  _debtPage = 0;
                                }),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Quick Add Customer Debt & Copy Overdue Actions
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () => _showAddCustomerDebtModal(context, db, tr),
                                icon: const Icon(Icons.add_rounded, size: 20),
                                label: Text(
                                  tr.isTaglish ? 'Maglista ng Bagong Utang' : 'Record New Customer Debt',
                                  style: AppTheme.heading(fontWeight: FontWeight.w700),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ),
                            if (overdueCount > 0) ...[
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: () {
                                  final overdueList = activeDebts
                                      .where((d) => d.dueDate != null && d.dueDate!.isBefore(now))
                                      .toList();
                                  final buf = StringBuffer(
                                    tr.isTaglish
                                        ? 'OVERDUE UTANG (${overdueList.length}):\n'
                                        : 'OVERDUE DEBTS (${overdueList.length}):\n',
                                  );
                                  for (final d in overdueList) {
                                    final ph = (d.customerPhone != null && d.customerPhone!.isNotEmpty)
                                        ? ' (${d.customerPhone})'
                                        : '';
                                    buf.writeln('- ${d.customerName}$ph: ₱${d.remainingBalance.toStringAsFixed(2)}');
                                  }
                                  Clipboard.setData(ClipboardData(text: buf.toString().trim()));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        tr.isTaglish
                                            ? 'Nakopya ang ${overdueList.length} overdue na utang!'
                                            : 'Copied ${overdueList.length} overdue debts to clipboard!',
                                      ),
                                      backgroundColor: AppColors.primary,
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.copy_all_rounded, size: 18),
                                label: const Text('Overdue'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.alert,
                                  side: BorderSide(color: AppColors.alert.withValues(alpha: 0.4)),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                // Debtors List
                if (debtList.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
                    sliver: SliverToBoxAdapter(
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.check_circle_outline_rounded, size: 50, color: Colors.green.shade400),
                            const SizedBox(height: 10),
                            Text(
                              _debtFilter == 'PAID'
                                  ? (tr.isTaglish ? 'Wala pang bayad na talaan.' : 'No settled debts yet.')
                                  : (tr.isTaglish ? 'Walang aktibong pautang. Bayad lahat!' : 'No matching customer debts.'),
                              style: AppTheme.body(fontSize: 14, color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (_groupByCustomer)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    sliver: SliverList.builder(
                      addAutomaticKeepAlives: false,
                      addSemanticIndexes: false,
                      itemCount: customerGroups.length,
                      itemBuilder: (_, idx) {
                        final entries = customerGroups[idx];
                        final first = entries.first;
                        final combinedBalance = entries.fold<double>(
                          0.0,
                          (s, e) => s + e.remainingBalance,
                        );
                        final overdueCount = entries
                            .where(
                              (e) =>
                                  e.status != 'PAID' &&
                                  e.dueDate != null &&
                                  e.dueDate!.isBefore(now),
                            )
                            .length;
                        final hasOverdue = overdueCount > 0;
                        final dueSoon = !hasOverdue &&
                            entries.any(
                              (e) =>
                                  e.status != 'PAID' &&
                                  e.dueDate != null &&
                                  e.dueDate!.isBefore(now.add(const Duration(hours: 48))),
                            );
                        final allPaid = combinedBalance <= 0;
                        final latestUpdated = entries
                            .map((e) => e.updatedAt)
                            .reduce((a, b) => a.isAfter(b) ? a : b);
                        final lastActLabel =
                            '${latestUpdated.month}/${latestUpdated.day}/${latestUpdated.year}';
                        final Color? urgencyColor = allPaid
                            ? (isLight ? AppColors.success : AppColors.successDark)
                            : (hasOverdue
                                ? (isLight ? AppColors.alert : AppColors.alertDark)
                                : (dueSoon
                                    ? (isLight ? AppColors.warning : AppColors.warningDark)
                                    : null));

                        return _wrapLazyGroupedRow(
                          isLight: isLight,
                          borderColor: borderColor,
                          isFirst: idx == 0,
                          isLast: idx == customerGroups.length - 1,
                          urgencyColor: urgencyColor,
                          child: Theme(
                            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                            child: ExpansionTile(
                              tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      first.customerName,
                                      style: AppTheme.heading(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (hasOverdue) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: isLight
                                            ? AppColors.alertLight
                                            : AppColors.alertDark.withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '$overdueCount OVERDUE',
                                        style: AppTheme.body(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w800,
                                          color: isLight ? AppColors.alert : AppColors.alertDark,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              subtitle: Text(
                                '${entries.length} ${entries.length == 1 ? 'entry' : 'entries'}${first.customerPhone != null && first.customerPhone!.isNotEmpty ? ' • ${first.customerPhone}' : ''}',
                                style: AppTheme.body(fontSize: 11.5),
                              ),
                              trailing: Text(
                                '₱ ${combinedBalance.toStringAsFixed(2)}',
                                style: AppTheme.heading(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: hasOverdue
                                      ? (isLight ? AppColors.alert : AppColors.alertDark)
                                      : (isLight ? AppColors.primary : AppColors.primaryDark),
                                ),
                              ),
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: isLight
                                          ? AppColors.surfaceMutedLight
                                          : AppColors.surfaceMutedDark,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: borderColor, width: 1.0),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${tr.isTaglish ? 'Huling update' : 'Last payment/update'}: $lastActLabel',
                                                style: AppTheme.body(
                                                  fontSize: 11,
                                                  color: isLight
                                                      ? AppColors.textSecondaryLight
                                                      : AppColors.textSecondaryDark,
                                                ),
                                              ),
                                              if (hasOverdue)
                                                Text(
                                                  '$overdueCount ${tr.isTaglish ? 'lampas sa takdang petsa' : 'overdue'}',
                                                  style: AppTheme.body(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: isLight
                                                        ? AppColors.alert
                                                        : AppColors.alertDark,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        if (combinedBalance > 0)
                                          OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              minimumSize: const Size(0, 36),
                                              padding: const EdgeInsets.symmetric(horizontal: 10),
                                              side: BorderSide(color: borderColor, width: 1.0),
                                              shape: RoundedRectangleBorder(
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                            ),
                                            onPressed: () async {
                                              final activeEntries = entries
                                                  .where((e) =>
                                                      e.status != 'PAID' && e.remainingBalance > 0)
                                                  .toList();
                                              if (activeEntries.isEmpty) return;
                                              final ok = await showDialog<bool>(
                                                context: context,
                                                builder: (dCtx) => AlertDialog(
                                                  title: Text(
                                                    tr.isTaglish
                                                        ? 'Bayaran Lahat ng Utang?'
                                                        : 'Settle All Debts?',
                                                    style: AppTheme.heading(
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                  content: Text(
                                                    '${first.customerName}: ${activeEntries.length} ${activeEntries.length == 1 ? 'entry' : 'entries'} • ₱${combinedBalance.toStringAsFixed(2)}',
                                                    style: AppTheme.body(fontSize: 13),
                                                  ),
                                                  actions: [
                                                    TextButton(
                                                      onPressed: () => Navigator.pop(dCtx, false),
                                                      child: Text(tr.isTaglish ? 'Hindi' : 'Cancel'),
                                                    ),
                                                    ElevatedButton(
                                                      onPressed: () => Navigator.pop(dCtx, true),
                                                      child: Text(
                                                        tr.isTaglish ? 'Bayaran Lahat' : 'Pay All',
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              );
                                              if (ok != true) return;
                                              for (final entry in activeEntries) {
                                                await db.payDebt(
                                                  entry.id,
                                                  entry.remainingBalance,
                                                );
                                              }
                                              await FeedbackHelper.triggerSuccessFeedback();
                                              if (context.mounted) {
                                                showTindaToast(
                                                  context,
                                                  tr.isTaglish
                                                      ? 'Bayad na lahat ng utang ni ${first.customerName}!'
                                                      : 'Settled all debts for ${first.customerName}!',
                                                  type: TindaToastType.success,
                                                );
                                              }
                                            },
                                            icon: const Icon(Icons.done_all_rounded, size: 15),
                                            label: Text(
                                              tr.isTaglish ? 'Bayaran Lahat' : 'Pay All',
                                              style: AppTheme.heading(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                Divider(height: 1, color: borderColor),
                                for (int i = 0; i < entries.length; i++) ...[
                                  if (i > 0) Divider(height: 1, color: borderColor),
                                  _buildCustomerDebtCard(
                                    context,
                                    db,
                                    tr,
                                    entries[i],
                                    isLight,
                                    borderColor,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  )
                else ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                    sliver: SliverList.builder(
                      addAutomaticKeepAlives: false,
                      addSemanticIndexes: false,
                      itemCount: pagedDebts.length,
                      itemBuilder: (_, idx) {
                        final debt = pagedDebts[idx];
                        final isPaid = debt.status == 'PAID' || debt.remainingBalance <= 0;
                        final isOverdue = !isPaid && debt.dueDate != null && debt.dueDate!.isBefore(now);
                        final isDueSoon = !isPaid &&
                            !isOverdue &&
                            debt.dueDate != null &&
                            debt.dueDate!.isBefore(now.add(const Duration(hours: 48)));
                        final Color? urgencyColor = isPaid
                            ? (isLight ? AppColors.success : AppColors.successDark)
                            : (isOverdue
                                ? (isLight ? AppColors.alert : AppColors.alertDark)
                                : (isDueSoon
                                    ? (isLight ? AppColors.warning : AppColors.warningDark)
                                    : null));
                        return _wrapLazyGroupedRow(
                          isLight: isLight,
                          borderColor: borderColor,
                          isFirst: idx == 0,
                          isLast: idx == pagedDebts.length - 1,
                          urgencyColor: urgencyColor,
                          child: _buildCustomerDebtCard(
                            context,
                            db,
                            tr,
                            debt,
                            isLight,
                            borderColor,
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
                              totalItems: debtList.length,
                              isTaglish: tr.isTaglish,
                              onPrevious: safePage > 0
                                  ? () => setState(() => _debtPage = safePage - 1)
                                  : null,
                              onNext: safePage < totalPages - 1
                                  ? () => setState(() => _debtPage = safePage + 1)
                                  : null,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _wrapLazyGroupedRow({
    required bool isLight,
    required Color borderColor,
    required bool isFirst,
    required bool isLast,
    Color? urgencyColor,
    required Widget child,
  }) {
    final bgColor = isLight ? AppColors.surfaceLight : AppColors.surfaceDark;
    final radius = BorderRadius.vertical(
      top: isFirst ? const Radius.circular(12) : Radius.zero,
      bottom: isLast ? const Radius.circular(12) : Radius.zero,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: radius,
        border: Border(
          top: isFirst ? BorderSide(color: borderColor, width: 1.0) : BorderSide.none,
          left: BorderSide(
            color: urgencyColor ?? borderColor,
            width: urgencyColor != null ? 3.0 : 1.0,
          ),
          right: BorderSide(color: borderColor, width: 1.0),
          bottom: BorderSide(color: borderColor, width: 1.0),
        ),
      ),
      child: (isFirst || isLast)
          ? ClipRRect(borderRadius: radius, child: child)
          : child,
    );
  }

  Widget _buildDebtFilterChip(String key, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _debtFilter == key,
      onSelected: (_) => setState(() {
        _debtFilter = key;
        _debtPage = 0;
      }),
    );
  }

  Widget _buildCustomerDebtCard(
    BuildContext context,
    AppDatabase db,
    AppStrings tr,
    Debt debt,
    bool isLight,
    Color borderColor,
  ) {
    final isPaid = debt.status == 'PAID';
    final isOverdue = !isPaid && debt.dueDate != null && debt.dueDate!.isBefore(DateTime.now());
    final paidAmount = (debt.totalAmount - debt.remainingBalance).clamp(0.0, debt.totalAmount);
    final progress = debt.totalAmount > 0 ? (paidAmount / debt.totalAmount).clamp(0.0, 1.0) : 0.0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showDebtDetailsModal(context, db, tr, debt),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            debt.customerName,
                            style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 16),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isOverdue) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.red.shade100,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'OVERDUE',
                              style: AppTheme.body(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: Colors.red.shade800,
                              ),
                            ),
                          ),
                        ] else if (isPaid) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.green.shade100,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'PAID',
                              style: AppTheme.body(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: Colors.green.shade800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (debt.customerPhone != null && debt.customerPhone!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        debt.customerPhone!,
                        style: AppTheme.body(fontSize: 12, color: Colors.grey.shade600),
                      ),
                    ],
                    if (debt.dueDate != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${tr.dueDate}: ${debt.dueDate!.month}/${debt.dueDate!.day}/${debt.dueDate!.year}',
                        style: AppTheme.body(
                          fontSize: 11,
                          color: isOverdue ? Colors.red.shade700 : Colors.grey.shade600,
                          fontWeight: isOverdue ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    isPaid
                        ? '₱ ${debt.totalAmount.toStringAsFixed(2)}'
                        : '₱ ${debt.remainingBalance.toStringAsFixed(2)}',
                    style: AppTheme.heading(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: isPaid
                          ? Colors.green.shade700
                          : (isOverdue ? Colors.red.shade700 : AppColors.warningDark),
                    ),
                  ),
                  if (debt.status == 'PARTIALLY_PAID')
                    Text(
                      tr.isTaglish
                          ? 'Bayad na: ₱${paidAmount.toStringAsFixed(0)} / ₱${debt.totalAmount.toStringAsFixed(0)}'
                          : 'Paid ₱${paidAmount.toStringAsFixed(0)} / ₱${debt.totalAmount.toStringAsFixed(0)}',
                      style: AppTheme.body(
                        fontSize: 10,
                        color: Colors.orange.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (debt.status == 'PARTIALLY_PAID') ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: Colors.orange.withValues(alpha: 0.15),
                valueColor: AlwaysStoppedAnimation<Color>(Colors.orange.shade700),
              ),
            ),
          ],
          if (debt.notes != null && debt.notes!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              debt.notes!,
              style: AppTheme.body(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
          const SizedBox(height: 12),
          Divider(color: borderColor, height: 1),
          const SizedBox(height: 8),

          if (isPaid)
            Text(
              tr.isTaglish
                  ? 'Kumpletong nabayaran (${debt.updatedAt.month}/${debt.updatedAt.day}/${debt.updatedAt.year})'
                  : 'Settled on ${debt.updatedAt.month}/${debt.updatedAt.day}/${debt.updatedAt.year}',
              style: AppTheme.body(
                fontSize: 11,
                color: Colors.green.shade700,
                fontWeight: FontWeight.w600,
              ),
            )
          else
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton.icon(
                      onPressed: () => _shareDebtReminder(context, tr, debt, db),
                      icon: const Icon(Icons.send_rounded, size: 15),
                      label: Text(
                        tr.isTaglish ? 'I-remind' : 'Remind',
                        style: AppTheme.heading(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _showAddOnDebtModal(context, db, tr, debt),
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 15),
                      label: Text(
                        tr.isTaglish ? 'Dagdag' : 'Add',
                        style: AppTheme.heading(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                ElevatedButton(
                  onPressed: () => _showSettleDebtModal(context, db, tr, debt),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: Text(
                    tr.isTaglish ? 'Tingnan / Maningil' : 'Items & Settle',
                    style: AppTheme.heading(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
        ],
      ),
        ),
      ),
    );
  }

  // --------------------------------------------------------------------------
  // TAB 2: UTANG SA BODEGA (SUPPLIER PAYABLES)
  // --------------------------------------------------------------------------

  Widget _buildSupplierPayablesTab(AppDatabase db, AppStrings tr, bool isLight, Color borderColor) {
    return StreamBuilder<List<Payable>>(
      stream: _payablesStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Database error: ${snapshot.error}',
                style: AppTheme.body(color: AppColors.alert),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        final allPayables = snapshot.data ?? [];
        final activePayables = allPayables.where((p) => p.status != 'PAID').toList();
        final paidPayables = allPayables.where((p) => p.status == 'PAID').toList();
        final payablesList = allPayables.where((p) {
          if (_payableFilter == 'PAID' && p.status != 'PAID') return false;
          if (_payableFilter != 'PAID' && p.status == 'PAID') return false;
          if (_payableQuery.isEmpty) return true;
          return p.supplierName.toLowerCase().contains(_payableQuery) ||
              (p.contactNumber ?? '').toLowerCase().contains(_payableQuery) ||
              (p.reminderNotes ?? '').toLowerCase().contains(_payableQuery);
        }).toList();

        payablesList.sort((a, b) {
          switch (_payableSort) {
            case 'BALANCE_DESC':
              return (b.totalAmount - b.paidAmount).compareTo(a.totalAmount - a.paidAmount);
            case 'NEWEST':
              return b.createdAt.compareTo(a.createdAt);
            default:
              return a.dueDate.compareTo(b.dueDate);
          }
        });

        final payableTotalPages =
            (payablesList.length / _debtPageSize).ceil().clamp(1, 9999);
        final safePayablePage = _payablePage.clamp(0, payableTotalPages - 1);
        final payableStart = safePayablePage * _debtPageSize;
        final payableEnd = (payableStart + _debtPageSize).clamp(0, payablesList.length);
        final pagedPayables = payablesList.isEmpty
            ? const <Payable>[]
            : payablesList.sublist(payableStart, payableEnd);

        final totalPayables = activePayables.fold(
          0.0,
          (sum, p) => sum + (p.totalAmount - p.paidAmount),
        );

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 48-Hour Urgent Banner Alert
                        StreamBuilder<List<Payable>>(
                          stream: _urgentPayablesStream,
                          builder: (context, alertSnapshot) {
                            final urgentPayables = alertSnapshot.data ?? [];
                            if (urgentPayables.isEmpty) return const SizedBox.shrink();

                            final urgentTotal = urgentPayables.fold(
                              0.0,
                              (sum, p) => sum + (p.totalAmount - p.paidAmount),
                            );

                            return Container(
                              margin: const EdgeInsets.only(bottom: 14),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isLight
                                    ? AppColors.alertLight
                                    : AppColors.alertDark.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isLight
                                      ? AppColors.alert.withValues(alpha: 0.4)
                                      : AppColors.alertDark.withValues(alpha: 0.45),
                                  width: 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: isLight
                                          ? Colors.white.withValues(alpha: 0.7)
                                          : AppColors.alertDark.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      Icons.alarm_rounded,
                                      color: isLight ? AppColors.alert : AppColors.alertDark,
                                      size: 19,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          tr.isTaglish
                                              ? 'BABALA: Utang sa Bodega Due sa Loob ng 48 Oras!'
                                              : 'URGENT: Supplier Debts Due within 48 Hours!',
                                          style: AppTheme.heading(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13,
                                            color: isLight ? Colors.red.shade900 : AppColors.alertDark,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          tr.isTaglish
                                              ? '${urgentPayables.length} delivery van / bodega ang dapat bayaran (Kabuuang ₱${urgentTotal.toStringAsFixed(2)})'
                                              : '${urgentPayables.length} suppliers due (Total ₱${urgentTotal.toStringAsFixed(2)})',
                                          style: AppTheme.body(
                                            fontSize: 11,
                                            color: isLight
                                                ? Colors.red.shade800
                                                : AppColors.textPrimaryDark,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),

                        // Payables Summary Card
                        TindaStatCard(
                          title: tr.isTaglish ? 'Kabuuang Utang sa Bodega' : 'Total Supplier Payables',
                          value: '₱ ${totalPayables.toStringAsFixed(2)}',
                          subtitle:
                              '${activePayables.length} ${tr.isTaglish ? "nakabinbing bayarin sa bodega" : "pending supplier invoices"}',
                          icon: Icons.local_shipping_rounded,
                          color: Colors.blue.shade700,
                        ),
                        const SizedBox(height: 14),

                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _payableSearchCtrl,
                                decoration: InputDecoration(
                                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                                  hintText: tr.isTaglish ? 'Hanapin ang supplier o bodega...' : 'Search supplier, phone, or invoice...',
                                  isDense: true,
                                  suffixIcon: _payableQuery.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear_rounded, size: 18),
                                          onPressed: () => _payableSearchCtrl.clear(),
                                        )
                                      : null,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              height: 44,
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(
                                color: isLight ? AppColors.surfaceLight : AppColors.surfaceDark,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: borderColor),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _payableSort,
                                  isDense: true,
                                  borderRadius: BorderRadius.circular(12),
                                  icon: const Icon(Icons.sort_rounded, size: 17),
                                  style: AppTheme.body(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark,
                                  ),
                                  items: [
                                    DropdownMenuItem(
                                      value: 'DUE_ASC',
                                      child: Text(tr.isTaglish ? 'Pinakamalapit' : 'Soonest Due'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'BALANCE_DESC',
                                      child: Text(tr.isTaglish ? 'Pinakamalaki' : 'Highest'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'NEWEST',
                                      child: Text(tr.isTaglish ? 'Pinakabago' : 'Newest'),
                                    ),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() {
                                        _payableSort = v;
                                        _payablePage = 0;
                                      });
                                    }
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            ChoiceChip(
                              label: Text(
                                '${tr.isTaglish ? 'Aktibo' : 'Active'} (${activePayables.length})',
                              ),
                              selected: _payableFilter == 'ACTIVE',
                              onSelected: (_) => setState(() {
                                _payableFilter = 'ACTIVE';
                                _payablePage = 0;
                              }),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: Text(
                                '${tr.isTaglish ? 'Bayad na' : 'Paid'} (${paidPayables.length})',
                              ),
                              selected: _payableFilter == 'PAID',
                              onSelected: (_) => setState(() {
                                _payableFilter = 'PAID';
                                _payablePage = 0;
                              }),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Quick Add Supplier Payable Action
                        ElevatedButton.icon(
                          onPressed: () => _showAddSupplierPayableModal(context, db, tr),
                          icon: const Icon(Icons.add_rounded, size: 20),
                          label: Text(
                            tr.isTaglish ? 'Maglista ng Utang sa Bodega' : 'Add Supplier / Bodega Payable',
                            style: AppTheme.heading(fontWeight: FontWeight.w700),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue.shade700,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Payables List
                if (payablesList.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
                    sliver: SliverToBoxAdapter(
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.inventory_2_outlined, size: 50, color: Colors.grey.shade400),
                            const SizedBox(height: 10),
                            Text(
                              tr.isTaglish ? 'Walang nakabinbing utang sa bodega!' : 'No pending supplier payables!',
                              style: AppTheme.body(fontSize: 14, color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                    sliver: SliverList.builder(
                      addAutomaticKeepAlives: false,
                      addSemanticIndexes: false,
                      itemCount: pagedPayables.length,
                      itemBuilder: (_, idx) {
                        final payable = pagedPayables[idx];
                        final payableNow = DateTime.now();
                        final isPaid = payable.status == 'PAID';
                        final isOverdue = !isPaid && payable.dueDate.isBefore(payableNow);
                        final isDueSoon = !isPaid &&
                            !isOverdue &&
                            payable.dueDate.isBefore(payableNow.add(const Duration(hours: 48)));
                        final Color? urgencyColor = isPaid
                            ? (isLight ? AppColors.success : AppColors.successDark)
                            : (isOverdue
                                ? (isLight ? AppColors.alert : AppColors.alertDark)
                                : (isDueSoon
                                    ? (isLight ? AppColors.warning : AppColors.warningDark)
                                    : null));
                        return _wrapLazyGroupedRow(
                          isLight: isLight,
                          borderColor: borderColor,
                          isFirst: idx == 0,
                          isLast: idx == pagedPayables.length - 1,
                          urgencyColor: urgencyColor,
                          child: _buildSupplierPayableCard(
                            context,
                            db,
                            tr,
                            payable,
                            isLight,
                            borderColor,
                          ),
                        );
                      },
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        payableTotalPages > 1 ? 12 : 0,
                        16,
                        16,
                      ),
                      child: payableTotalPages > 1
                          ? TindaPaginationBar(
                              currentPage: safePayablePage,
                              totalPages: payableTotalPages,
                              totalItems: payablesList.length,
                              isTaglish: tr.isTaglish,
                              onPrevious: safePayablePage > 0
                                  ? () => setState(() => _payablePage = safePayablePage - 1)
                                  : null,
                              onNext: safePayablePage < payableTotalPages - 1
                                  ? () => setState(() => _payablePage = safePayablePage + 1)
                                  : null,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSupplierPayableCard(
    BuildContext context,
    AppDatabase db,
    AppStrings tr,
    Payable payable,
    bool isLight,
    Color borderColor,
  ) {
    final remaining = payable.totalAmount - payable.paidAmount;
    final now = DateTime.now();
    final differenceHours = payable.dueDate.difference(now).inHours;
    final isOverdue = payable.dueDate.isBefore(now) && remaining > 0;
    final isUrgent = !isOverdue && differenceHours <= 48 && remaining > 0;

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            payable.supplierName,
                            style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 16),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isOverdue || isUrgent) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: isOverdue ? Colors.red.shade700 : Colors.red.shade100,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              isOverdue ? 'OVERDUE' : '48H DUE',
                              style: AppTheme.body(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: isOverdue ? Colors.white : Colors.red.shade800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (payable.contactNumber != null && payable.contactNumber!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        payable.contactNumber!,
                        style: AppTheme.body(fontSize: 12, color: Colors.grey.shade600),
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '₱ ${remaining.toStringAsFixed(2)}',
                    style: AppTheme.heading(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: isUrgent ? Colors.red.shade700 : AppColors.primary,
                    ),
                  ),
                  Text(
                    'Due: ${payable.dueDate.month}/${payable.dueDate.day}/${payable.dueDate.year}',
                    style: AppTheme.body(
                      fontSize: 10,
                      color: isUrgent ? Colors.red.shade700 : Colors.grey.shade600,
                      fontWeight: isUrgent ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (payable.reminderNotes != null && payable.reminderNotes!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              payable.reminderNotes!,
              style: AppTheme.body(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
          const SizedBox(height: 12),
          Divider(color: borderColor, height: 1),
          const SizedBox(height: 8),

          // Supplier Contact & Settle Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (payable.contactNumber != null && payable.contactNumber!.isNotEmpty)
                Row(
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Call Supplier',
                      icon: const Icon(Icons.call_rounded, size: 18, color: AppColors.primary),
                      onPressed: () => _callPhone(context, payable.contactNumber!),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'SMS Supplier',
                      icon: const Icon(Icons.sms_outlined, size: 18, color: AppColors.primary),
                      onPressed: () async {
                        final clean = payable.contactNumber!.replaceAll(RegExp(r'[^0-9+]'), '');
                        final uri = Uri(scheme: 'sms', path: clean);
                        try {
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        } catch (_) {}
                      },
                    ),
                  ],
                )
              else
                const SizedBox.shrink(),
              if (payable.status == 'PAID')
                Text(
                  tr.isTaglish ? 'Bayad na' : 'Settled',
                  style: AppTheme.heading(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.success,
                  ),
                )
              else
                ElevatedButton(
                  onPressed: () => _showSettlePayableModal(context, db, tr, payable),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: (isOverdue || isUrgent) ? Colors.red.shade600 : Colors.blue.shade700,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: Text(
                    tr.isTaglish ? 'Magbayad sa Bodega' : 'Settle Supplier Payment',
                    style: AppTheme.heading(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // MODALS & ACTIONS
  // --------------------------------------------------------------------------

  Future<void> _showAdaptiveModal(
    BuildContext context, {
    required Widget Function(BuildContext ctx, bool isDialog) builder,
  }) =>
      showTindaAdaptiveModal<void>(context, maxWidth: 500, builder: builder);

  Future<void> _callPhone(BuildContext context, String rawPhone) async {
    final clean = rawPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (clean.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: clean);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: clean));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Phone copied: $clean')),
        );
      }
    }
  }

  Future<void> _showDebtDetailsModal(
    BuildContext context,
    AppDatabase db,
    AppStrings tr,
    Debt debt,
  ) async {
    final items = await db.getDebtItems(debt.id);
    if (!context.mounted) return;

    final paidAmount = (debt.totalAmount - debt.remainingBalance).clamp(0.0, debt.totalAmount);
    final progress = debt.totalAmount > 0 ? (paidAmount / debt.totalAmount).clamp(0.0, 1.0) : 0.0;
    final hasPhone = debt.customerPhone != null && debt.customerPhone!.trim().isNotEmpty;

    await _showAdaptiveModal(
      context,
      builder: (ctx, isDialog) {
        final isLight = Theme.of(ctx).brightness == Brightness.light;
        final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    debt.customerName,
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
            if (hasPhone)
              Text(
                debt.customerPhone!,
                style: AppTheme.body(fontSize: 12.5, color: Colors.grey.shade600),
              ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${tr.isTaglish ? 'Bayad' : 'Paid'}: ₱${paidAmount.toStringAsFixed(2)}',
                  style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.success),
                ),
                Text(
                  '${tr.isTaglish ? 'Balanse' : 'Remaining'}: ₱${debt.remainingBalance.toStringAsFixed(2)}',
                  style: AppTheme.heading(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.primary),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 7,
                backgroundColor: borderColor,
                valueColor: const AlwaysStoppedAnimation<Color>(AppColors.success),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              tr.isTaglish ? 'Mga Inutang (${items.length})' : 'Itemized Breakdown (${items.length})',
              style: AppTheme.heading(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            if (items.isEmpty)
              Text(
                tr.isTaglish ? 'Walang itemized na listahan.' : 'No itemized entries recorded.',
                style: AppTheme.body(fontSize: 12, color: Colors.grey.shade600),
              )
            else
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: [
                    for (int i = 0; i < items.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: borderColor),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${items[i].description}${items[i].quantity != 1 ? ' (x${items[i].quantity.toStringAsFixed(items[i].quantity % 1 == 0 ? 0 : 1)})' : ''}',
                                style: AppTheme.body(fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                            ),
                            Text(
                              '₱${items[i].amount.toStringAsFixed(2)}',
                              style: AppTheme.heading(fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (hasPhone)
                  OutlinedButton.icon(
                    onPressed: () => _callPhone(context, debt.customerPhone!),
                    icon: const Icon(Icons.call_rounded, size: 16),
                    label: Text(tr.isTaglish ? 'Tawagan' : 'Call'),
                  ),
                if (debt.remainingBalance > 0)
                  OutlinedButton.icon(
                    onPressed: () async {
                      final dueStr = debt.dueDate != null
                          ? '${debt.dueDate!.month}/${debt.dueDate!.day}/${debt.dueDate!.year}'
                          : null;
                      final msg = tr.isTaglish
                          ? 'Magandang araw po ${debt.customerName}! Paalala lang po sa natitirang balanse na ₱${debt.remainingBalance.toStringAsFixed(2)}${dueStr != null ? ' (due $dueStr)' : ''}. Salamat po!'
                          : 'Hi ${debt.customerName}, friendly reminder of your remaining balance of ₱${debt.remainingBalance.toStringAsFixed(2)}${dueStr != null ? ' (due $dueStr)' : ''}. Thank you!';
                      await Clipboard.setData(ClipboardData(text: msg));
                      if (context.mounted) {
                        showTindaToast(
                          context,
                          tr.isTaglish
                              ? 'Nakopya ang reminder para kay ${debt.customerName}!'
                              : 'Copied reminder for ${debt.customerName}!',
                          type: TindaToastType.success,
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: Text(tr.isTaglish ? 'Kopyahin Reminder' : 'Copy Reminder'),
                  ),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _shareDebtReminder(context, tr, debt, db);
                  },
                  icon: const Icon(Icons.sms_outlined, size: 16),
                  label: Text(tr.isTaglish ? 'I-remind' : 'Remind'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.alert,
                    side: BorderSide(color: AppColors.alert.withValues(alpha: 0.45)),
                  ),
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: ctx,
                      builder: (dCtx) => AlertDialog(
                        title: Text(
                          tr.isTaglish ? 'Burahin ang Utang?' : 'Delete Debt Entry?',
                          style: AppTheme.heading(fontWeight: FontWeight.w700),
                        ),
                        content: Text(
                          '${debt.customerName} • ₱${debt.remainingBalance.toStringAsFixed(2)}',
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
                            child: Text(tr.isTaglish ? 'Burahin' : 'Delete'),
                          ),
                        ],
                      ),
                    );
                    if (confirm != true) return;
                    await db.deleteDebt(debt.id);
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            tr.isTaglish ? 'Nabura ang rekord ng utang.' : 'Debt entry deleted.',
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: Text(tr.isTaglish ? 'Burahin' : 'Delete'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  void _showAddCustomerDebtModal(BuildContext context, AppDatabase db, AppStrings tr) {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    DateTime? selectedDueDate = DateTime.now().add(const Duration(days: 7));

    _showAdaptiveModal(
      context,
      builder: (ctx, isDialog) {
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr.isTaglish ? 'Maglista ng Bagong Utang (Pautang)' : 'Record New Customer Debt',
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
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: tr.isTaglish ? 'Pangalan ng Customer' : 'Customer Name',
                        prefixIcon: const Icon(Icons.person_rounded, size: 20),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: tr.isTaglish ? 'Numero ng Telepono (Opsyonal)' : 'Phone Number (Optional)',
                        prefixIcon: const Icon(Icons.phone_android_rounded, size: 20),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: tr.isTaglish ? 'Kabuuang Halaga (₱)' : 'Total Amount (₱)',
                        prefixIcon: const Icon(Icons.attach_money_rounded, size: 20),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesCtrl,
                      decoration: InputDecoration(
                        labelText: tr.isTaglish ? 'Mga Paninda (e.g. Bigas 2kg, Itlog 3pcs)' : 'Items Description',
                        prefixIcon: const Icon(Icons.notes_rounded, size: 20),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.calendar_today_rounded, color: AppColors.primary),
                      title: Text(
                        tr.isTaglish ? 'Petsa ng Bayaran (Due Date)' : 'Due Date',
                        style: AppTheme.body(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        selectedDueDate != null
                            ? '${selectedDueDate!.month}/${selectedDueDate!.day}/${selectedDueDate!.year}'
                            : (tr.isTaglish ? 'Walang takdang petsa' : 'No due date set'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: TextButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: sheetCtx,
                            initialDate: selectedDueDate ?? DateTime.now().add(const Duration(days: 7)),
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (picked != null) {
                            setSheetState(() => selectedDueDate = picked);
                          }
                        },
                        child: Text(tr.isTaglish ? 'Palitan' : 'Change'),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () async {
                        final name = nameCtrl.text.trim();
                        final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                        if (name.isEmpty || amt <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(tr.isTaglish ? 'Paki-kumpleto ang pangalan at halaga!' : 'Please enter name and valid amount!'),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                          return;
                        }

                        try {
                          final desc = notesCtrl.text.trim().isEmpty ? 'General Grocery Items' : notesCtrl.text.trim();
                          final items = [
                            DebtItemsCompanion.insert(
                              id: _uuid.v4(),
                              debtId: '',
                              description: desc,
                              quantity: const drift.Value(1.0),
                              amount: amt,
                            ),
                          ];

                          await db.recordDebt(
                            customerName: name,
                            customerPhone: phoneCtrl.text.trim().isEmpty ? null : phoneCtrl.text.trim(),
                            totalAmount: amt,
                            dueDate: selectedDueDate,
                            notes: desc,
                            items: items,
                          );

                          try {
                            await FeedbackHelper.triggerSuccessFeedback();
                          } catch (_) {}

                          if (ctx.mounted) {
                            Navigator.pop(ctx);
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(tr.isTaglish ? 'Naitala ang bagong pautang!' : 'New customer debt logged!'),
                                backgroundColor: AppColors.primary,
                              ),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Failed to save debt: $e'),
                                backgroundColor: AppColors.alert,
                              ),
                            );
                          }
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(tr.isTaglish ? 'I-REHISTRO ANG PAUTANG' : 'RECORD DEBT'),
                    ),
              ],
            );
          },
        );
      },
    );
  }

  void _showAddSupplierPayableModal(BuildContext context, AppDatabase db, AppStrings tr) {
    final supplierCtrl = TextEditingController();
    final contactCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    DateTime selectedDueDate = DateTime.now().add(const Duration(days: 3));

    _showAdaptiveModal(
      context,
      builder: (ctx, isDialog) {
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr.isTaglish ? 'Maglista ng Utang sa Bodega / Supplier' : 'Add Supplier / Bodega Payable',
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
                    TextField(
                      controller: supplierCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Supplier Name (e.g. San Miguel, URC, Delivery Van)',
                        prefixIcon: Icon(Icons.store_rounded, size: 20),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: contactCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Agent Contact Number',
                        prefixIcon: Icon(Icons.phone_rounded, size: 20),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: tr.isTaglish ? 'Halaga ng Invoice (₱)' : 'Invoice Amount (₱)',
                        prefixIcon: const Icon(Icons.attach_money_rounded, size: 20),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Notes / Invoice Number',
                        prefixIcon: Icon(Icons.receipt_long_rounded, size: 20),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_rounded, color: Colors.blue),
                      title: Text(
                        tr.isTaglish ? 'Petsa ng Pagkolekta ng Ahente' : 'Due Date for Delivery Van',
                        style: AppTheme.body(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${selectedDueDate.month}/${selectedDueDate.day}/${selectedDueDate.year}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: TextButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: sheetCtx,
                            initialDate: selectedDueDate,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (picked != null) {
                            setSheetState(() => selectedDueDate = picked);
                          }
                        },
                        child: Text(tr.isTaglish ? 'Palitan' : 'Change'),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () async {
                        final supplier = supplierCtrl.text.trim();
                        final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                        if (supplier.isEmpty || amt <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(tr.isTaglish ? 'Paki-lagay ang supplier at halaga!' : 'Please enter supplier and valid amount!'),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                          return;
                        }

                        try {
                          await db.recordPayable(
                            supplierName: supplier,
                            contactNumber: contactCtrl.text.trim().isEmpty ? null : contactCtrl.text.trim(),
                            totalAmount: amt,
                            dueDate: selectedDueDate,
                            reminderNotes: notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
                          );

                          try {
                            await FeedbackHelper.triggerSuccessFeedback();
                          } catch (_) {}

                          if (ctx.mounted) {
                            Navigator.pop(ctx);
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(tr.isTaglish ? 'Naitala ang utang sa bodega!' : 'Supplier payable recorded!'),
                                backgroundColor: Colors.blue.shade700,
                              ),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Failed to save payable: $e'),
                                backgroundColor: AppColors.alert,
                              ),
                            );
                          }
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue.shade700,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(tr.isTaglish ? 'I-REHISTRO ANG BAYARIN' : 'RECORD PAYABLE'),
                    ),
              ],
            );
          },
        );
      },
    );
  }

  void _showSettleDebtModal(BuildContext context, AppDatabase db, AppStrings tr, Debt debt) {
    final paymentCtrl = TextEditingController(text: debt.remainingBalance.toStringAsFixed(2));
    final quarterAmount = debt.remainingBalance * 0.25;
    final halfAmount = debt.remainingBalance * 0.5;

    _showAdaptiveModal(
      context,
      builder: (ctx, isDialog) {
        final isLight = Theme.of(ctx).brightness == Brightness.light;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr.isTaglish ? 'Singilin / Bawasan ang Utang' : 'Settle Customer Debt',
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
                      const SizedBox(height: 6),
                      Text(
                        '${debt.customerName} • ${tr.isTaglish ? 'Natitira' : 'Remaining'}: ₱${debt.remainingBalance.toStringAsFixed(2)}',
                        style: AppTheme.body(fontSize: 12, color: Colors.grey.shade600),
                      ),
                      const SizedBox(height: 12),

                      // Itemized Borrowed Goods Breakdown
                      FutureBuilder<List<DebtItem>>(
                        future: db.getDebtItems(debt.id),
                        builder: (context, snapshot) {
                          final items = snapshot.data ?? const <DebtItem>[];
                          if (items.isEmpty) return const SizedBox.shrink();
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isLight ? Colors.grey.shade100 : Colors.white10,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr.isTaglish ? 'Mga Inutang na Paninda:' : 'Itemized Goods:',
                                  style: AppTheme.body(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                ...items.map(
                                  (item) => Padding(
                                    padding: const EdgeInsets.only(bottom: 3),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${item.quantity == item.quantity.roundToDouble() ? item.quantity.toInt() : item.quantity}x ${item.description}',
                                            style: AppTheme.body(fontSize: 12),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        Text(
                                          '₱${item.amount.toStringAsFixed(2)}',
                                          style: AppTheme.heading(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),

                      // Quick Payment Chips
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (quarterAmount >= 1)
                            ActionChip(
                              label: const Text('25%'),
                              onPressed: () => paymentCtrl.text = quarterAmount.toStringAsFixed(2),
                            ),
                          if (halfAmount >= 1)
                            ActionChip(
                              label: const Text('50%'),
                              onPressed: () => paymentCtrl.text = halfAmount.toStringAsFixed(2),
                            ),
                          if (debt.remainingBalance > 100)
                            ActionChip(
                              label: const Text('₱100'),
                              onPressed: () => paymentCtrl.text = '100.00',
                            ),
                          if (debt.remainingBalance > 500)
                            ActionChip(
                              label: const Text('₱500'),
                              onPressed: () => paymentCtrl.text = '500.00',
                            ),
                          ActionChip(
                            label: Text(tr.isTaglish ? 'Buo' : 'Full'),
                            onPressed: () => paymentCtrl.text = debt.remainingBalance.toStringAsFixed(2),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: paymentCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: tr.isTaglish ? 'Halaga ng Ibinayad (₱)' : 'Payment Amount (₱)',
                          prefixIcon: const Icon(Icons.payments_rounded, size: 20),
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () async {
                          final payAmt = double.tryParse(paymentCtrl.text.trim()) ?? 0.0;
                          if (payAmt <= 0) return;

                          await db.payDebt(debt.id, payAmt);
                          await FeedbackHelper.triggerSuccessFeedback();

                          if (context.mounted) {
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  tr.isTaglish
                                      ? 'Naitala ang bayad na ₱${payAmt.toStringAsFixed(2)}!'
                                      : 'Payment of ₱${payAmt.toStringAsFixed(2)} recorded!',
                                ),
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
                        child: Text(tr.isTaglish ? 'KUMPIRMAHIN ANG BAYAD' : 'CONFIRM PAYMENT'),
                      ),
          ],
        );
      },
    );
  }

  void _showSettlePayableModal(BuildContext context, AppDatabase db, AppStrings tr, Payable payable) {
    final remaining = payable.totalAmount - payable.paidAmount;
    final paymentCtrl = TextEditingController(text: remaining.toStringAsFixed(2));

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
                    tr.isTaglish ? 'Magbayad sa Bodega / Delivery Van' : 'Pay Supplier Invoice',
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
              const SizedBox(height: 6),
              Text(
                '${payable.supplierName} • ${tr.isTaglish ? 'Natitirang Bayarin' : 'Remaining'}: ₱${remaining.toStringAsFixed(2)}',
                style: AppTheme.body(fontSize: 12, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: paymentCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: tr.isTaglish ? 'Halaga ng Ibinayad (₱)' : 'Payment Amount (₱)',
                  prefixIcon: const Icon(Icons.payments_rounded, size: 20),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () async {
                  final payAmt = double.tryParse(paymentCtrl.text.trim()) ?? 0.0;
                  if (payAmt <= 0) return;

                  await db.paySupplier(payable.id, payAmt);
                  await FeedbackHelper.triggerSuccessFeedback();

                  if (context.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          tr.isTaglish
                              ? '✅ Naitala ang bayad na ₱${payAmt.toStringAsFixed(2)} sa ${payable.supplierName}!'
                              : '✅ Payment of ₱${payAmt.toStringAsFixed(2)} to ${payable.supplierName} recorded!',
                        ),
                        backgroundColor: Colors.blue.shade700,
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue.shade700,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                ),
                child: Text(tr.isTaglish ? 'BAYARAN ANG SUPPLIER' : 'PAY SUPPLIER'),
              ),
          ],
        );
      },
    );
  }

  void _showAddOnDebtModal(BuildContext context, AppDatabase db, AppStrings tr, Debt debt) {
    final amountCtrl = TextEditingController();
    final descCtrl = TextEditingController();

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
                    tr.isTaglish ? 'Dagdag na Utang' : 'Add to Existing Debt',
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
            const SizedBox(height: 4),
            Text(
              '${debt.customerName} • ${tr.isTaglish ? 'Kasalukuyan' : 'Current'}: ₱${debt.remainingBalance.toStringAsFixed(2)}',
              style: AppTheme.body(fontSize: 12),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: amountCtrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: tr.isTaglish ? 'Dagdag na Halaga (₱) *' : 'Additional Amount (₱) *',
                prefixIcon: const Icon(Icons.add_circle_outline_rounded, size: 20),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: descCtrl,
              decoration: InputDecoration(
                labelText: tr.isTaglish ? 'Panindang Kinuha' : 'Item Description',
                hintText: tr.isTaglish ? 'hal. 2x Pancit Canton' : 'e.g. 2x Noodles',
                prefixIcon: const Icon(Icons.notes_rounded, size: 20),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () async {
                final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                if (amt <= 0) return;
                final desc = descCtrl.text.trim().isEmpty
                    ? (tr.isTaglish ? 'Dagdag na Utang' : 'Additional Items')
                    : descCtrl.text.trim();
                try {
                  await db.addAmountToDebt(
                    debtId: debt.id,
                    addedAmount: amt,
                    description: desc,
                  );
                  try {
                    await FeedbackHelper.triggerSuccessFeedback();
                  } catch (_) {}
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          tr.isTaglish
                              ? 'Naidagdag ang ₱${amt.toStringAsFixed(2)} kay ${debt.customerName}!'
                              : 'Added ₱${amt.toStringAsFixed(2)} to ${debt.customerName}!',
                        ),
                        backgroundColor: AppColors.primary,
                      ),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Failed to update debt: $e'),
                        backgroundColor: AppColors.alert,
                      ),
                    );
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(tr.isTaglish ? 'IDAGDAG SA UTANG' : 'ADD TO BALANCE'),
            ),
          ],
        );
      },
    );
  }

  // --------------------------------------------------------------------------
  // 1-TAP SHAREABLE DEBT REMINDER (SMS, MESSENGER, WHATSAPP)
  // --------------------------------------------------------------------------

  void _shareDebtReminder(BuildContext context, AppStrings tr, Debt debt, AppDatabase db) async {
    final items = await db.getDebtItems(debt.id);
    final msg = StringBuffer();

    if (tr.isTaglish) {
      msg.writeln('Magandang araw po, ${debt.customerName}!');
      msg.writeln('Paalala lang po mula sa ating Sari-Sari Store ukol sa inyong natitirang listahan/utang na ₱${debt.remainingBalance.toStringAsFixed(2)}.');
      if (debt.dueDate != null) {
        msg.writeln('Takdang araw ng bayaran: ${debt.dueDate!.month}/${debt.dueDate!.day}/${debt.dueDate!.year}.');
      }
      if (items.isNotEmpty) {
        msg.writeln('\nMga gamit na nakuha:');
        for (final item in items) {
          msg.writeln('- ${item.description}: ₱${item.amount.toStringAsFixed(2)}');
        }
      }
      msg.writeln('\nMaraming salamat po sa inyong tiwala at suporta!');
    } else {
      msg.writeln('Hello ${debt.customerName},');
      msg.writeln('Friendly reminder regarding your remaining store balance of ₱${debt.remainingBalance.toStringAsFixed(2)}.');
      if (debt.dueDate != null) {
        msg.writeln('Due date: ${debt.dueDate!.month}/${debt.dueDate!.day}/${debt.dueDate!.year}.');
      }
      if (items.isNotEmpty) {
        msg.writeln('\nItems:');
        for (final item in items) {
          msg.writeln('- ${item.description}: ₱${item.amount.toStringAsFixed(2)}');
        }
      }
      msg.writeln('\nThank you for your continued support!');
    }

    final fullMessage = msg.toString();

    if (!context.mounted) return;

    _showAdaptiveModal(
      context,
      builder: (ctx, isDialog) {
        final isLight = Theme.of(ctx).brightness == Brightness.light;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr.isTaglish ? 'I-share ang Paalala ng Bayarin' : 'Share Debt Reminder',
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
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isLight ? Colors.grey.shade100 : Colors.grey.shade900,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                fullMessage,
                style: AppTheme.body(fontSize: 12),
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: fullMessage));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(tr.isTaglish ? 'Nakopya sa clipboard!' : 'Copied to clipboard!'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: Text(tr.isTaglish ? 'Kopyahin' : 'Copy'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final phone = (debt.customerPhone ?? '').replaceAll(RegExp(r'[^0-9+]'), '');
                      final uri = Uri(
                        scheme: 'sms',
                        path: phone,
                        query: 'body=${Uri.encodeComponent(fullMessage)}',
                      );
                      bool launched = false;
                      try {
                        launched = await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                      } catch (_) {
                        launched = false;
                      }
                      if (!launched) {
                        await Clipboard.setData(ClipboardData(text: fullMessage));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                tr.isTaglish
                                    ? 'Hindi mabuksan ang SMS app. Nakopya sa clipboard!'
                                    : 'Could not launch SMS. Copied to clipboard!',
                              ),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.sms_rounded, size: 18),
                    label: const Text('SMS'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                    ),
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
