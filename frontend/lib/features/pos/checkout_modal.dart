import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/app_database.dart';
import '../../core/localization/language_provider.dart';
import '../../core/theme/frost_surface.dart';
import '../../core/utils/feedback_helper.dart';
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
  String paymentMethod = 'CASH'; // 'CASH', 'GCASH', or 'UTANG'
  final tenderController = TextEditingController(
    text: tendered.toStringAsFixed(tendered % 1 == 0 ? 0 : 2),
  );
  final gcashRefController = TextEditingController();
  final customerNameController = TextEditingController();
  final customerPhoneController = TextEditingController();
  final debtNotesController = TextEditingController();

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    elevation: 0,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setModalState) {
          final sukli = tendered - totalPrice;
          final isLight = Theme.of(context).brightness == Brightness.light;
          final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
          final maxHeight = MediaQuery.of(context).size.height * 0.92;
          final customerName = customerNameController.text.trim();
          final canComplete = paymentMethod == 'CASH'
              ? sukli >= 0
              : (paymentMethod == 'UTANG' ? customerName.isNotEmpty : true);

          final accentColor = paymentMethod == 'GCASH'
              ? const Color(0xFF007DFE)
              : (paymentMethod == 'UTANG' ? Colors.deepOrange : AppColors.primary);

          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 520, maxHeight: maxHeight),
              child: FrostSurface(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
                border: Border(top: BorderSide(color: borderColor, width: 1.0)),
                padding: EdgeInsets.only(
                  left: 22,
                  right: 22,
                  top: 22,
                  bottom: 22 + MediaQuery.of(context).viewInsets.bottom,
                ),
                child: SafeArea(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              tr.checkoutModalTitle,
                              style: AppTheme.heading(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(ctx),
                              icon: const Icon(Icons.close_rounded, size: 22),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // 3-Mode Payment Selector: Cash, GCash, Utang
                        Row(
                          children: [
                            Expanded(
                              child: _PaymentModeTab(
                                label: 'Cash',
                                icon: Icons.payments_rounded,
                                selected: paymentMethod == 'CASH',
                                activeColor: AppColors.primary,
                                onTap: () => setModalState(() => paymentMethod = 'CASH'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _PaymentModeTab(
                                label: 'GCash',
                                icon: Icons.account_balance_wallet_rounded,
                                selected: paymentMethod == 'GCASH',
                                activeColor: const Color(0xFF007DFE),
                                onTap: () => setModalState(() {
                                  paymentMethod = 'GCASH';
                                  tendered = totalPrice;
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
                        const SizedBox(height: 16),

                        // Total Payable and Estimated Profit
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr.totalPayable,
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
                                  '₱ ${totalPrice.toStringAsFixed(2)}',
                                  style: AppTheme.heading(
                                    fontSize: 34,
                                    fontWeight: FontWeight.w800,
                                    color: accentColor,
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.green.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${tr.isTaglish ? 'Tubo' : 'Profit'}: ₱${totalProfit.toStringAsFixed(2)}',
                                style: AppTheme.heading(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.green.shade800,
                                  fontSize: 13,
                                ),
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
                              _buildQuickBillChip(tr.exactBill, totalPrice, tendered, (val) {
                                setModalState(() {
                                  tendered = val;
                                  tenderController.text =
                                      val.toStringAsFixed(val % 1 == 0 ? 0 : 2);
                                });
                              }),
                              _buildQuickBillChip('₱20', 20.0, tendered, (val) {
                                setModalState(() {
                                  tendered = val;
                                  tenderController.text = '20';
                                });
                              }),
                              _buildQuickBillChip('₱50', 50.0, tendered, (val) {
                                setModalState(() {
                                  tendered = val;
                                  tenderController.text = '50';
                                });
                              }),
                              _buildQuickBillChip('₱100', 100.0, tendered, (val) {
                                setModalState(() {
                                  tendered = val;
                                  tenderController.text = '100';
                                });
                              }),
                              _buildQuickBillChip('₱200', 200.0, tendered, (val) {
                                setModalState(() {
                                  tendered = val;
                                  tenderController.text = '200';
                                });
                              }),
                              _buildQuickBillChip('₱500', 500.0, tendered, (val) {
                                setModalState(() {
                                  tendered = val;
                                  tenderController.text = '500';
                                });
                              }),
                              _buildQuickBillChip('₱1,000', 1000.0, tendered, (val) {
                                setModalState(() {
                                  tendered = val;
                                  tenderController.text = '1000';
                                });
                              }),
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
                                  ? AppColors.primaryLight.withAlpha(200)
                                  : AppColors.alertLight.withAlpha(200),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: sukli >= 0
                                    ? AppColors.primary.withAlpha(120)
                                    : AppColors.alert.withAlpha(120),
                                width: 1.0,
                              ),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  sukli >= 0 ? tr.customerChange : tr.insufficientCash,
                                  style: AppTheme.body(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: sukli >= 0 ? AppColors.primary : AppColors.alert,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '₱ ${sukli.abs().toStringAsFixed(2)}',
                                  style: AppTheme.heading(
                                    fontSize: 34,
                                    fontWeight: FontWeight.w800,
                                    color: sukli >= 0 ? AppColors.primary : AppColors.alert,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else if (paymentMethod == 'GCASH') ...[
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFF007DFE).withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFF007DFE).withValues(alpha: 0.3),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.qr_code_2_rounded,
                                      color: Color(0xFF007DFE),
                                      size: 20,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'GCash E-Wallet Payment',
                                      style: AppTheme.heading(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                        color: const Color(0xFF007DFE),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  tr.isTaglish
                                      ? 'I-scan ng customer ang Tindahan QR o i-send sa GCash. Eksaktong ₱${totalPrice.toStringAsFixed(2)} ang papasok sa e-wallet.'
                                      : 'Customer scans Store GCash QR. Exactly ₱${totalPrice.toStringAsFixed(2)} arrives in e-wallet.',
                                  style: AppTheme.body(
                                    fontSize: 12,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: gcashRefController,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText: 'GCash Reference No. (Optional)',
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
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 20),

                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                            backgroundColor: accentColor,
                            foregroundColor: Colors.white,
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
                                      totalAmount: totalPrice,
                                      notes: notes.isEmpty ? null : notes,
                                      items: debtItems,
                                    );
                                  }

                                  final saleId = await db.recordSale(
                                    paymentMethod: paymentMethod,
                                    totalAmount: totalPrice,
                                    amountReceived: paymentMethod == 'CASH'
                                        ? tendered
                                        : (paymentMethod == 'GCASH' ? totalPrice : 0.0),
                                    sukliAmount: paymentMethod == 'CASH' ? sukli : 0.0,
                                    items: saleItems,
                                    isDebt: paymentMethod == 'UTANG',
                                    debtId: debtId,
                                  );

                                  if (paymentMethod == 'GCASH') {
                                    final refNo = gcashRefController.text.trim();
                                    await db.recordGcash(
                                      transactionType: 'STORE_PAYMENT',
                                      amount: totalPrice,
                                      feeCharged: 0.0,
                                      referenceNumber: refNo.isEmpty ? null : refNo,
                                      notes: 'POS Sale #$saleId',
                                    );
                                  }

                                  await FeedbackHelper.triggerSuccessFeedback();
                                  onCompleted();

                                  if (context.mounted) {
                                    Navigator.pop(ctx);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          paymentMethod == 'UTANG'
                                              ? (tr.isTaglish
                                                  ? 'Nailista sa utang ni $customerName (₱${totalPrice.toStringAsFixed(2)}).'
                                                  : 'Charged ₱${totalPrice.toStringAsFixed(2)} to $customerName.')
                                              : (tr.isTaglish
                                                  ? 'Benta naitala! Ligtas sa lokal database ($paymentMethod).'
                                                  : 'Sale recorded! Saved to local database ($paymentMethod).'),
                                        ),
                                        backgroundColor: accentColor,
                                        duration: const Duration(seconds: 3),
                                      ),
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
                    ),
                  ),
                ),
              ),
            ),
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? activeColor : Colors.grey.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: selected ? Colors.white : Colors.grey.shade700,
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
                  color: selected ? Colors.white : Colors.grey.shade700,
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
    label: Text(
      label,
      style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 13),
    ),
    selected: isSelected,
    selectedColor: AppColors.primary,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    labelStyle: TextStyle(
      color: isSelected ? Colors.white : AppColors.textPrimaryLight,
    ),
    onSelected: (_) => onSelected(value),
  );
}
