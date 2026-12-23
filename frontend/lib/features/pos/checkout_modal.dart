import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/app_database.dart';
import '../../core/localization/language_provider.dart';
import '../../core/utils/feedback_helper.dart';
import '../../core/widgets/tinda_ui.dart';
import 'cart_item.dart';

Future<void> showPosCheckoutModal({
  required BuildContext context,
  required AppDatabase db,
  required AppStrings tr,
  required List<CartItem> cart,
  required double totalPrice,
  required double totalProfit,
  required VoidCallback onCompleted,
}) async {
  double tendered = totalPrice > 0 ? totalPrice : 100.0;
  String paymentMethod = 'CASH'; // 'CASH', 'GCASH' (E-Wallet), or 'UTANG'
  String ewalletProvider = 'GCash'; // 'GCash', 'Maya', 'Other'
  String discountType = 'NONE'; // 'NONE', 'PESO', 'PERCENT'
  DateTime? dueDate;

  final tenderController = TextEditingController(
    text: tendered.toStringAsFixed(tendered % 1 == 0 ? 0 : 2),
  );
  final discountController = TextEditingController();
  final gcashRefController = TextEditingController();
  final customerNameController = TextEditingController();
  final customerPhoneController = TextEditingController();
  final debtNotesController = TextEditingController();

  await showTindaAdaptiveModal<void>(
    context,
    maxWidth: 520,
    builder: (ctx, isDialog) {
      return StatefulBuilder(
        builder: (context, setModalState) {
          final rawDiscount = double.tryParse(discountController.text.trim()) ?? 0.0;
          final discountAmount = discountType == 'PESO'
              ? rawDiscount.clamp(0.0, totalPrice)
              : (discountType == 'PERCENT'
                  ? (totalPrice * (rawDiscount.clamp(0.0, 100.0) / 100.0))
                  : 0.0);
          final netTotal = (totalPrice - discountAmount).clamp(0.0, double.infinity);
          final netProfit = totalProfit - discountAmount;
          final sukli = tendered - netTotal;
          final isLight = Theme.of(context).brightness == Brightness.light;
          final customerName = customerNameController.text.trim();
          final canComplete = paymentMethod == 'CASH'
              ? sukli >= 0
              : (paymentMethod == 'UTANG' ? customerName.isNotEmpty : true);

          final accentColor = paymentMethod == 'GCASH'
              ? (isLight ? const Color(0xFF007DFE) : AppColors.gcashDark)
              : (paymentMethod == 'UTANG'
                  ? (isLight ? Colors.deepOrange : const Color(0xFFFB923C))
                  : (isLight ? AppColors.primary : AppColors.primaryDark));

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    tr.checkoutModalTitle,
                    style: AppTheme.heading(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, size: 22),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 3-Mode Payment Selector: Cash, E-Wallet, Utang
              Row(
                children: [
                  Expanded(
                    child: _PaymentModeTab(
                      label: 'Cash',
                      icon: Icons.payments_rounded,
                      selected: paymentMethod == 'CASH',
                      activeColor: isLight ? AppColors.primary : AppColors.primaryDark,
                      onTap: () => setModalState(() => paymentMethod = 'CASH'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _PaymentModeTab(
                      label: 'E-Wallet',
                      icon: Icons.account_balance_wallet_rounded,
                      selected: paymentMethod == 'GCASH',
                      activeColor: const Color(0xFF007DFE),
                      onTap: () => setModalState(() {
                        paymentMethod = 'GCASH';
                        tendered = netTotal;
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _PaymentModeTab(
                      label: tr.isTaglish ? 'Utang' : 'Credit',
                      icon: Icons.receipt_long_rounded,
                      selected: paymentMethod == 'UTANG',
                      activeColor: Colors.deepOrange,
                      onTap: () => setModalState(() => paymentMethod = 'UTANG'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Suki Discount Row
              Row(
                children: [
                  Text(
                    tr.isTaglish ? 'Diskwento:' : 'Discount:',
                    style: AppTheme.body(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isLight
                          ? AppColors.textSecondaryLight
                          : AppColors.textSecondaryDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(tr.isTaglish ? 'Wala' : 'None', style: AppTheme.body(fontSize: 11)),
                    selected: discountType == 'NONE',
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setModalState(() {
                      discountType = 'NONE';
                      discountController.clear();
                      tendered = totalPrice;
                      tenderController.text = totalPrice.toStringAsFixed(totalPrice % 1 == 0 ? 0 : 2);
                    }),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: Text('₱ Off', style: AppTheme.body(fontSize: 11)),
                    selected: discountType == 'PESO',
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setModalState(() => discountType = 'PESO'),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: Text('% Off', style: AppTheme.body(fontSize: 11)),
                    selected: discountType == 'PERCENT',
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setModalState(() => discountType = 'PERCENT'),
                  ),
                  if (discountType != 'NONE') ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: discountController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          isDense: true,
                          prefixText: discountType == 'PESO' ? '₱' : null,
                          suffixText: discountType == 'PERCENT' ? '%' : null,
                          hintText: '0',
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        ),
                        onChanged: (_) => setModalState(() {
                          final raw = double.tryParse(discountController.text.trim()) ?? 0.0;
                          final d = discountType == 'PESO'
                              ? raw.clamp(0.0, totalPrice)
                              : (totalPrice * (raw.clamp(0.0, 100.0) / 100.0));
                          final nextNet = (totalPrice - d).clamp(0.0, double.infinity);
                          tendered = nextNet;
                          tenderController.text = nextNet.toStringAsFixed(nextNet % 1 == 0 ? 0 : 2);
                        }),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),

              // Total Payable and Estimated Profit
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        discountAmount > 0
                            ? '${tr.totalPayable} (-₱${discountAmount.toStringAsFixed(2)})'
                            : tr.totalPayable,
                        style: AppTheme.body(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                          color: isLight
                              ? AppColors.textSecondaryLight
                              : AppColors.textSecondaryDark,
                        ),
                      ),
                      Text(
                        '₱ ${netTotal.toStringAsFixed(2)}',
                        style: AppTheme.heading(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          color: accentColor,
                        ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: (isLight ? Colors.green : AppColors.successDark).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${tr.isTaglish ? 'Tubo' : 'Profit'}: ₱${netProfit.toStringAsFixed(2)}',
                      style: AppTheme.heading(
                        fontWeight: FontWeight.w700,
                        color: isLight ? Colors.green.shade800 : AppColors.successDark,
                        fontSize: 13,
                      ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              if (paymentMethod == 'CASH') ...[
                Text(
                  tr.cashTendered,
                  style: AppTheme.body(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: isLight
                        ? AppColors.textSecondaryLight
                        : AppColors.textSecondaryDark,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildQuickBillChip(tr.exactBill, netTotal, tendered, (val) {
                      setModalState(() {
                        tendered = val;
                        tenderController.text = val.toStringAsFixed(val % 1 == 0 ? 0 : 2);
                      });
                    }),
                    for (final bill in _computeSmartCashBills(netTotal))
                      _buildQuickBillChip(
                        '₱${bill >= 1000 ? '1,000' : bill.toInt()}',
                        bill,
                        tendered,
                        (val) {
                          setModalState(() {
                            tendered = val;
                            tenderController.text = val.toInt().toString();
                          });
                        },
                      ),
                  ],
                ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: tenderController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              isDense: true,
                              prefixText: '₱ ',
                              labelText: tr.isTaglish
                                  ? 'Custom na Bayad (Cash)'
                                  : 'Custom Cash Received',
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                            ),
                            onChanged: (raw) {
                              final parsed = double.tryParse(raw.trim());
                              setModalState(() => tendered = parsed ?? 0.0);
                            },
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                            decoration: BoxDecoration(
                              color: sukli >= 0
                                  ? (isLight
                                      ? AppColors.primaryLight.withAlpha(200)
                                      : AppColors.surfaceMutedDark)
                                  : (isLight
                                      ? AppColors.alertLight.withAlpha(200)
                                      : AppColors.alertDark.withValues(alpha: 0.14)),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: sukli >= 0
                                    ? (isLight
                                        ? AppColors.primary.withAlpha(120)
                                        : AppColors.borderDark)
                                    : (isLight
                                        ? AppColors.alert.withAlpha(120)
                                        : AppColors.alertDark.withValues(alpha: 0.45)),
                                width: 1.0,
                              ),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  sukli >= 0 ? tr.customerChange : tr.insufficientCash,
                                  style: AppTheme.body(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: sukli >= 0
                                        ? (isLight ? AppColors.primary : AppColors.textSecondaryDark)
                                        : (isLight ? AppColors.alert : AppColors.alertDark),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '₱ ${sukli.abs().toStringAsFixed(2)}',
                                  style: AppTheme.heading(
                                    fontSize: 36,
                                    fontWeight: FontWeight.w800,
                                    color: sukli >= 0
                                        ? (isLight ? AppColors.primary : AppColors.successDark)
                                        : (isLight ? AppColors.alert : AppColors.alertDark),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else if (paymentMethod == 'GCASH') ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: (isLight ? AppColors.gcash : AppColors.gcashDark)
                                  .withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: (isLight ? AppColors.gcash : AppColors.gcashDark)
                                    .withValues(alpha: 0.3),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.qr_code_2_rounded,
                                      color: isLight ? AppColors.gcash : AppColors.gcashDark,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '$ewalletProvider E-Wallet Payment',
                                      style: AppTheme.heading(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                        color: isLight ? AppColors.gcash : AppColors.gcashDark,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  children: ['GCash', 'Maya', 'Other'].map((p) {
                                    final isPicked = ewalletProvider == p;
                                    return ChoiceChip(
                                      showCheckmark: false,
                                      label: Text(
                                        p,
                                        style: AppTheme.body(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: isPicked
                                              ? (isLight ? Colors.white : const Color(0xFF09090B))
                                              : (isLight
                                                  ? AppColors.textPrimaryLight
                                                  : AppColors.textPrimaryDark),
                                        ),
                                      ),
                                      selected: isPicked,
                                      visualDensity: VisualDensity.compact,
                                      onSelected: (_) => setModalState(() => ewalletProvider = p),
                                    );
                                  }).toList(),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  tr.isTaglish
                                      ? 'I-scan ng customer ang Tindahan QR o i-send sa $ewalletProvider. Eksaktong ₱${netTotal.toStringAsFixed(2)} ang papasok sa e-wallet.'
                                      : 'Customer pays via $ewalletProvider QR. Exactly ₱${netTotal.toStringAsFixed(2)} arrives in e-wallet.',
                                  style: AppTheme.body(
                                    fontSize: 12,
                                    color: isLight
                                        ? Colors.grey.shade700
                                        : AppColors.textSecondaryDark,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: gcashRefController,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText: '$ewalletProvider Reference No. (Optional)',
                                    hintText: 'e.g. 1004 8492 1849',
                                    prefixIcon: const Icon(Icons.tag_rounded, size: 18),
                                    isDense: true,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          // Utang (Customer Credit) Mode
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.deepOrange.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Colors.deepOrange.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.receipt_long_rounded,
                                      color: Colors.deepOrange,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      tr.isTaglish
                                          ? 'Ilista sa Utang (Pautang Ledger)'
                                          : 'Charge to Customer Debt Ledger',
                                      style: AppTheme.heading(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                        color: Colors.deepOrange.shade800,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: customerNameController,
                                  textCapitalization: TextCapitalization.words,
                                  onChanged: (_) => setModalState(() {}),
                                  decoration: InputDecoration(
                                    labelText: tr.isTaglish
                                        ? 'Pangalan ng Suki *'
                                        : 'Customer Name *',
                                    hintText: 'e.g. Aling Maria',
                                    prefixIcon: const Icon(Icons.person_outline_rounded, size: 18),
                                    isDense: true,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: customerPhoneController,
                                  keyboardType: TextInputType.phone,
                                  decoration: InputDecoration(
                                    labelText: tr.isTaglish
                                        ? 'Mobile No. (Optional)'
                                        : 'Phone Number (Optional)',
                                    hintText: '09171234567',
                                    prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                                    isDense: true,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: debtNotesController,
                                  decoration: InputDecoration(
                                    labelText: tr.isTaglish
                                        ? 'Paalala (Optional)'
                                        : 'Notes (Optional)',
                                    hintText: tr.isTaglish
                                        ? 'hal. Bayad sa sahod'
                                        : 'e.g. Pay on payday',
                                    prefixIcon: const Icon(Icons.notes_rounded, size: 18),
                                    isDense: true,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      tr.isTaglish ? 'Bayaran sa:' : 'Due:',
                                      style: AppTheme.body(fontSize: 11.5, fontWeight: FontWeight.w600),
                                    ),
                                    ActionChip(
                                      label: const Text('+7d', style: TextStyle(fontSize: 11)),
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => setModalState(
                                        () => dueDate = DateTime.now().add(const Duration(days: 7)),
                                      ),
                                    ),
                                    ActionChip(
                                      label: const Text('+15d', style: TextStyle(fontSize: 11)),
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => setModalState(
                                        () => dueDate = DateTime.now().add(const Duration(days: 15)),
                                      ),
                                    ),
                                    ActionChip(
                                      label: Text(
                                        dueDate == null
                                            ? (tr.isTaglish ? 'Pumili ng Petsa' : 'Pick Date')
                                            : '${dueDate!.month}/${dueDate!.day}/${dueDate!.year}',
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () async {
                                        final picked = await showDatePicker(
                                          context: context,
                                          initialDate: dueDate ?? DateTime.now().add(const Duration(days: 7)),
                                          firstDate: DateTime.now(),
                                          lastDate: DateTime.now().add(const Duration(days: 365)),
                                        );
                                        if (picked != null) {
                                          setModalState(() => dueDate = picked);
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 20),

                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                            backgroundColor: accentColor,
                            foregroundColor: accentColor.computeLuminance() > 0.5
                                ? const Color(0xFF09090B)
                                : Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: !canComplete
                              ? null
                              : () async {
                                  const uuid = Uuid();
                                  final saleItems = cart.map((item) {
                                    return SaleItemsCompanion(
                                      id: drift.Value(uuid.v4()),
                                      saleId: const drift.Value(''),
                                      productId: drift.Value(
                                        item.productId ?? 'tingi-${item.name.hashCode}',
                                      ),
                                      productName: drift.Value(item.name),
                                      quantity: drift.Value(item.quantity.toDouble()),
                                      costPrice: drift.Value(item.costPrice),
                                      unitPrice: drift.Value(item.price),
                                      subtotal: drift.Value(item.subtotal),
                                      profit: drift.Value(item.profit),
                                    );
                                  }).toList();

                                  String? debtId;
                                  if (paymentMethod == 'UTANG') {
                                    final debtItems = cart.map((item) {
                                      return DebtItemsCompanion(
                                        id: drift.Value(uuid.v4()),
                                        debtId: const drift.Value(''),
                                        productId: drift.Value(item.productId),
                                        description: drift.Value(item.name),
                                        quantity: drift.Value(item.quantity.toDouble()),
                                        amount: drift.Value(item.subtotal),
                                      );
                                    }).toList();

                                    final phone = customerPhoneController.text.trim();
                                    final notes = debtNotesController.text.trim();
                                    debtId = await db.recordDebt(
                                      customerName: customerName,
                                      customerPhone: phone.isEmpty ? null : phone,
                                      totalAmount: netTotal,
                                      dueDate: dueDate,
                                      notes: notes.isEmpty ? null : notes,
                                      items: debtItems,
                                    );
                                  }

                                  final saleId = await db.recordSale(
                                    paymentMethod: paymentMethod,
                                    totalAmount: netTotal,
                                    amountReceived: paymentMethod == 'CASH'
                                        ? tendered
                                        : (paymentMethod == 'GCASH' ? netTotal : 0.0),
                                    sukliAmount: paymentMethod == 'CASH' ? sukli : 0.0,
                                    items: saleItems,
                                    isDebt: paymentMethod == 'UTANG',
                                    debtId: debtId,
                                  );

                                  if (paymentMethod == 'GCASH') {
                                    final refNo = gcashRefController.text.trim();
                                    await db.recordGcash(
                                      transactionType: 'STORE_PAYMENT',
                                      amount: netTotal,
                                      feeCharged: 0.0,
                                      referenceNumber: refNo.isEmpty ? null : refNo,
                                      notes: '[$ewalletProvider] POS Sale #$saleId',
                                    );
                                  }

                                  final receiptItems = List<CartItem>.from(cart);
                                  final methodDisplay = paymentMethod == 'GCASH'
                                      ? ewalletProvider
                                      : paymentMethod;
                                  final changeDue = paymentMethod == 'CASH' ? sukli : 0.0;
                                  final customerLabel = customerName;

                                  await FeedbackHelper.triggerSuccessFeedback();
                                  onCompleted();

                                  if (context.mounted) {
                                    Navigator.pop(ctx);
                                    await _showPostSaleSummarySheet(
                                      context: context,
                                      tr: tr,
                                      paymentMethod: paymentMethod,
                                      methodDisplay: methodDisplay,
                                      netTotal: netTotal,
                                      tendered: tendered,
                                      changeDue: changeDue,
                                      customerName: customerLabel,
                                      items: receiptItems,
                                    );
                                  }
                                },
                          child: Text(
                            paymentMethod == 'UTANG'
                                ? (tr.isTaglish ? 'ILISTA SA UTANG' : 'RECORD TO DEBT LEDGER')
                                : tr.completeSale,
                          ),
                        ),
            ],
          );
        },
      );
    },
  );
}

class _PaymentModeTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  const _PaymentModeTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final activeFg = activeColor.computeLuminance() > 0.5
        ? const Color(0xFF09090B)
        : Colors.white;
    final inactiveFg = isLight ? Colors.grey.shade700 : AppColors.textSecondaryDark;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: selected
              ? activeColor
              : (isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? activeColor
                : (isLight ? AppColors.borderLight : AppColors.borderDark),
            width: 1.0,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: selected ? activeFg : inactiveFg,
              size: 16,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.heading(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: selected ? activeFg : inactiveFg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _buildQuickBillChip(
  String label,
  double value,
  double selected,
  ValueChanged<double> onSelected,
) {
  final isSelected = selected == value;
  return ChoiceChip(
    elevation: 0,
    pressElevation: 0,
    showCheckmark: false,
    visualDensity: VisualDensity.compact,
    label: Text(label),
    selected: isSelected,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    onSelected: (_) => onSelected(value),
  );
}

List<double> _computeSmartCashBills(double netTotal) {
  final candidates = <double>{};
  if (netTotal > 0) {
    final next10 = ((netTotal / 10).ceil() * 10).toDouble();
    final next50 = ((netTotal / 50).ceil() * 50).toDouble();
    final next100 = ((netTotal / 100).ceil() * 100).toDouble();
    if (next10 > netTotal) candidates.add(next10);
    if (next50 > netTotal) candidates.add(next50);
    if (next100 > netTotal) candidates.add(next100);
  }
  for (final std in const [20.0, 50.0, 100.0, 200.0, 500.0, 1000.0]) {
    if (std > netTotal) candidates.add(std);
  }
  final sorted = candidates.toList()..sort();
  return sorted.take(5).toList();
}

Future<void> _showPostSaleSummarySheet({
  required BuildContext context,
  required AppStrings tr,
  required String paymentMethod,
  required String methodDisplay,
  required double netTotal,
  required double tendered,
  required double changeDue,
  required String customerName,
  required List<CartItem> items,
}) async {
  await showTindaAdaptiveModal<void>(
    context,
    maxWidth: 420,
    builder: (ctx, isDialog) {
      final isLight = Theme.of(ctx).brightness == Brightness.light;
      final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
      final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
      final successColor = isLight ? AppColors.success : AppColors.successDark;
      final accent = isLight ? AppColors.primary : AppColors.primaryDark;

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
                  color: successColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.check_rounded, color: successColor, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr.isTaglish ? 'Naitala ang Benta' : 'Sale Complete',
                      style: AppTheme.heading(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      paymentMethod == 'UTANG'
                          ? '${tr.isTaglish ? 'Utang ni' : 'Charged to'} $customerName'
                          : '$methodDisplay • ${items.length} ${items.length == 1 ? 'item' : 'items'}',
                      style: AppTheme.body(fontSize: 11.5, color: subColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              color: isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor, width: 1.0),
            ),
            child: Column(
              children: [
                Text(
                  paymentMethod == 'CASH'
                      ? (tr.isTaglish ? 'SUKLI SA CUSTOMER' : 'CHANGE DUE')
                      : (tr.isTaglish ? 'KABUUANG BAYAD' : 'TOTAL PAID'),
                  style: AppTheme.body(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: subColor,
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '₱ ${(paymentMethod == 'CASH' ? changeDue : netTotal).toStringAsFixed(2)}',
                    style: AppTheme.heading(
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                      color: paymentMethod == 'CASH' ? successColor : accent,
                    ),
                  ),
                ),
                if (paymentMethod == 'CASH') ...[
                  const SizedBox(height: 4),
                  Text(
                    'Total ₱${netTotal.toStringAsFixed(2)}  •  Cash ₱${tendered.toStringAsFixed(2)}',
                    style: AppTheme.mono(fontSize: 11.5, color: subColor),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final buf = StringBuffer()
                      ..writeln('TindaGrid Receipt ($methodDisplay)')
                      ..writeln('------------------------');
                    for (final item in items) {
                      buf.writeln(
                        '${item.quantity}x ${item.name}  ₱${item.subtotal.toStringAsFixed(2)}',
                      );
                    }
                    buf
                      ..writeln('------------------------')
                      ..writeln('TOTAL: ₱${netTotal.toStringAsFixed(2)}');
                    if (paymentMethod == 'CASH') {
                      buf
                        ..writeln('CASH: ₱${tendered.toStringAsFixed(2)}')
                        ..writeln('CHANGE: ₱${changeDue.toStringAsFixed(2)}');
                    }
                    await Clipboard.setData(ClipboardData(text: buf.toString().trim()));
                    if (context.mounted) {
                      showTindaToast(
                        context,
                        tr.isTaglish ? 'Nakopya ang resibo!' : 'Receipt copied!',
                        type: TindaToastType.success,
                      );
                    }
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: Text(tr.isTaglish ? 'Kopyahin' : 'Copy Receipt'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(tr.isTaglish ? 'Tapos' : 'Done'),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}
