import 'dart:async';
import 'dart:convert';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';
import '../../core/catalog/catalog_client.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/app_database.dart';
import '../../core/localization/language_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/frost_surface.dart';
import '../../core/utils/feedback_helper.dart';
import '../../core/widgets/tinda_ui.dart';
import '../pos/scanner_screen.dart';
import '../pos/webcam_scanner_dialog.dart';
import 'quick_add_product_dialog.dart';

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  static const double _lowStockThreshold = 5.0;
  static const int _pageSize = 20;
  static const _expiryStorage = FlutterSecureStorage();
  static const _expiryKey = 'tg_product_expiry_v1';

  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;
  final CatalogClient _catalogClient = CatalogClient();

  late final Stream<List<Product>> _productsStream;
  String _searchQuery = '';
  String _activeFilter = 'ALL'; // 'ALL', 'OUT_OF_STOCK', 'LOW_STOCK', 'EXPIRING', 'TINGI', or category
  String _sortBy = 'NAME'; // 'NAME', 'STOCK_ASC', 'PRICE_DESC', 'MARGIN_DESC'
  int _page = 0;
  final Set<String> _selectedIds = <String>{};
  Map<String, DateTime> _expiryDates = <String, DateTime>{};

  bool get _isBulkMode => _selectedIds.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _productsStream = ref.read(databaseProvider).watchAllProducts();
    _loadExpiryDates();
    _searchController.addListener(() {
      _searchDebounce?.cancel();
      _searchDebounce = Timer(const Duration(milliseconds: 150), () {
        if (mounted) {
          setState(() {
            _searchQuery = _searchController.text.trim().toLowerCase();
            _page = 0;
          });
        }
      });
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

  Future<void> _saveExpiryDate(String productId, DateTime? date) async {
    final next = Map<String, DateTime>.from(_expiryDates);
    if (date == null) {
      next.remove(productId);
    } else {
      next[productId] = DateTime(date.year, date.month, date.day);
    }
    setState(() => _expiryDates = next);
    try {
      final serialized = next.map((k, v) => MapEntry(k, v.toIso8601String()));
      await _expiryStorage.write(key: _expiryKey, value: jsonEncode(serialized));
    } catch (_) {}
  }

  int? _daysUntilExpiry(String productId) {
    final dt = _expiryDates[productId];
    if (dt == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return dt.difference(today).inDays;
  }

  Future<void> _quickRestock(Product p, double qty, AppStrings tr) async {
    final db = ref.read(databaseProvider);
    await db.adjustStock(
      productId: p.id,
      changeQuantity: qty,
      reason: 'RESTOCK',
      notes: 'Quick +${qty.toInt()} restock',
    );
    await FeedbackHelper.triggerSuccessFeedback();
    if (!mounted) return;
    showTindaToast(
      context,
      '+${qty.toInt()} ${p.name}',
      type: TindaToastType.success,
    );
  }

  Future<void> _bulkRestock(List<Product> allProducts, AppStrings tr) async {
    final db = ref.read(databaseProvider);
    final targets = allProducts.where((p) => _selectedIds.contains(p.id)).toList();
    if (targets.isEmpty) return;
    for (final p in targets) {
      await db.adjustStock(
        productId: p.id,
        changeQuantity: 10,
        reason: 'RESTOCK',
        notes: 'Batch +10 restock',
      );
    }
    await FeedbackHelper.triggerSuccessFeedback();
    if (!mounted) return;
    setState(() => _selectedIds.clear());
    showTindaToast(
      context,
      tr.isTaglish
          ? 'Nadagdagan ng +10 ang ${targets.length} paninda.'
          : 'Restocked +10 on ${targets.length} products.',
      type: TindaToastType.success,
    );
  }

  Future<void> _bulkChangeCategory(List<Product> allProducts, AppStrings tr) async {
    final ctrl = TextEditingController();
    final newCat = await showFrostDialog<String>(
      context: context,
      maxWidth: 360,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr.isTaglish ? 'Palitan ang Kategorya' : 'Change Category',
              style: AppTheme.heading(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: tr.isTaglish ? 'Bagong Kategorya' : 'New Category',
                hintText: 'e.g. Beverages, Medicine, Snacks',
              ),
              onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                  child: const Text('Apply'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (newCat == null || newCat.isEmpty || !mounted) return;
    final db = ref.read(databaseProvider);
    final targets = allProducts.where((p) => _selectedIds.contains(p.id)).toList();
    for (final p in targets) {
      await db.saveProduct(
        p.toCompanion(true).copyWith(
              category: drift.Value(newCat),
              updatedAt: drift.Value(DateTime.now()),
            ),
      );
    }
    await FeedbackHelper.triggerSuccessFeedback();
    if (!mounted) return;
    setState(() => _selectedIds.clear());
    showTindaToast(
      context,
      'Updated ${targets.length} items to "$newCat".',
      type: TindaToastType.success,
    );
  }

  Future<void> _bulkDelete(List<Product> allProducts, AppStrings tr) async {
    final count = _selectedIds.length;
    if (count == 0) return;
    final confirmed = await showFrostDialog<bool>(
      context: context,
      maxWidth: 360,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr.isTaglish ? 'Burahin ang $count paninda?' : 'Delete $count products?',
              style: AppTheme.heading(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              tr.isTaglish
                  ? 'Hindi na maibabalik ang mga napiling paninda.'
                  : 'Selected products will be removed from inventory.',
              style: AppTheme.body(fontSize: 12.5),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.alert,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Delete'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final db = ref.read(databaseProvider);
    final targets = allProducts.where((p) => _selectedIds.contains(p.id)).toList();
    for (final p in targets) {
      await db.saveProduct(
        p.toCompanion(true).copyWith(
              isDeleted: const drift.Value(true),
              updatedAt: drift.Value(DateTime.now()),
            ),
      );
    }
    await FeedbackHelper.triggerSuccessFeedback();
    if (!mounted) return;
    setState(() => _selectedIds.clear());
    showTindaToast(
      context,
      'Deleted ${targets.length} products.',
      type: TindaToastType.info,
    );
  }

  Future<void> _copyRestockList(List<Product> items, AppStrings tr) async {
    if (items.isEmpty) return;
    final buf = StringBuffer()
      ..writeln('TindaGrid Restock List (${items.length} items)')
      ..writeln('---');
    for (final p in items) {
      final status = p.currentStock <= 0 ? 'OUT' : '${_formatQty(p.currentStock)} ${p.unit} left';
      buf.writeln('• ${p.name} ($status) — Cost: ₱${p.costPrice.toStringAsFixed(2)}');
    }
    await Clipboard.setData(ClipboardData(text: buf.toString()));
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          tr.isTaglish
              ? 'Nakopya ang restock list (${items.length} items)!'
              : 'Copied restock list (${items.length} items)!',
        ),
        backgroundColor: AppColors.primary,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(milliseconds: 1800),
      ),
    );
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _scanAndAddOrRestock(AppStrings tr) async {
    String? scannedCode;
    if (kIsWeb) {
      await showDialog<void>(
        context: context,
        builder: (_) => WebcamScannerDialog(
          isTaglish: tr.isTaglish,
          onBarcodeScanned: (code) => scannedCode = code,
          onOpenCompanionMode: () {},
        ),
      );
    } else {
      scannedCode = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
      );
    }

    if (scannedCode == null || scannedCode!.trim().isEmpty || !mounted) return;

    final cleanCode = scannedCode!.trim();
    final db = ref.read(databaseProvider);
    final existing = await db.getProductByBarcode(cleanCode);

    if (!mounted) return;

    if (existing != null) {
      await FeedbackHelper.triggerSuccessFeedback();
      _showProductActionSheet(existing, tr);
      return;
    }

    final catalogMatch = await _catalogClient.lookupBarcode(cleanCode);
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (_) => QuickAddProductDialog(
        barcode: cleanCode,
        initialMatch: catalogMatch,
        isTaglish: tr.isTaglish,
        onProductSaved: (saved) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  tr.isTaglish
                      ? 'Naidagdag sa paninda: ${saved.name}'
                      : 'Added to inventory: ${saved.name}',
                ),
                backgroundColor: AppColors.primary,
              ),
            );
          }
        },
      ),
    );
  }

  Future<void> _showProductFormDialog({Product? existing, required AppStrings tr}) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final barcodeCtrl = TextEditingController(text: existing?.barcode ?? '');
    final categoryCtrl = TextEditingController(text: existing?.category ?? 'General');
    final unitCtrl = TextEditingController(text: existing?.unit ?? 'pcs');
    final costCtrl = TextEditingController(
      text: existing != null && existing.costPrice > 0
          ? existing.costPrice.toStringAsFixed(2)
          : '',
    );
    final priceCtrl = TextEditingController(
      text: existing != null && existing.sellingPrice > 0
          ? existing.sellingPrice.toStringAsFixed(2)
          : '',
    );
    final stockCtrl = TextEditingController(
      text: existing != null
          ? existing.currentStock.toStringAsFixed(
              existing.currentStock == existing.currentStock.roundToDouble() ? 0 : 1,
            )
          : '12',
    );
    bool isTingi = existing?.isTingi ?? false;

    await showTindaAdaptiveModal<void>(
      context,
      maxWidth: 460,
      builder: (ctx, isDialog) => StatefulBuilder(
        builder: (ctx, setDialogState) => Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      existing == null
                          ? tr.addProduct
                          : (tr.isTaglish ? 'I-edit ang Paninda' : 'Edit Product'),
                      style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 18),
                    ),
                  ),
                  if (isDialog)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: tr.isTaglish ? 'Pangalan ng Paninda *' : 'Product Name *',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: barcodeCtrl,
                decoration: InputDecoration(
                  labelText: tr.isTaglish ? 'Barcode (Optional)' : 'Barcode (Optional)',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: categoryCtrl,
                      decoration: const InputDecoration(labelText: 'Category'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: unitCtrl,
                      decoration: const InputDecoration(labelText: 'Unit (pcs/sachet)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: costCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: '${tr.costPrice} (₱)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: priceCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: '${tr.sellingPrice} (₱) *'),
                      validator: (v) {
                        final val = double.tryParse((v ?? '').trim());
                        if (val == null || val < 0) return 'Invalid';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: stockCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: tr.isTaglish ? 'Stock Quantity' : 'Current Stock',
                ),
              ),
              const SizedBox(height: 6),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    tr.isTaglish ? 'Tingi / Sachet Item' : 'Tingi / Sachet Item',
                    style: AppTheme.body(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  value: isTingi,
                  onChanged: (v) => setDialogState(() => isTingi = v),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: Text(tr.isTaglish ? 'Kanselahin' : 'Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        if (!formKey.currentState!.validate()) return;
                        final db = ref.read(databaseProvider);
                        final now = DateTime.now();
                        final barcode = barcodeCtrl.text.trim();
                        final category = categoryCtrl.text.trim().isEmpty
                            ? 'General'
                            : categoryCtrl.text.trim();
                        final unit = unitCtrl.text.trim().isEmpty ? 'pcs' : unitCtrl.text.trim();
                        final cost = double.tryParse(costCtrl.text.trim()) ?? 0.0;
                        final price = double.tryParse(priceCtrl.text.trim()) ?? 0.0;
                        final stock = double.tryParse(stockCtrl.text.trim()) ?? 0.0;

                        await db.saveProduct(
                          ProductsCompanion(
                            id: drift.Value(existing?.id ?? const Uuid().v4()),
                            barcode: drift.Value(barcode.isEmpty ? null : barcode),
                            name: drift.Value(nameCtrl.text.trim()),
                            category: drift.Value(category),
                            costPrice: drift.Value(cost),
                            sellingPrice: drift.Value(price),
                            currentStock: drift.Value(stock),
                            unit: drift.Value(unit),
                            isTingi: drift.Value(isTingi),
                            createdAt: drift.Value(existing?.createdAt ?? now),
                            updatedAt: drift.Value(now),
                            isDeleted: const drift.Value(false),
                          ),
                        );

                        await FeedbackHelper.triggerSuccessFeedback();
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) {
                          showTindaToast(
                            context,
                            existing == null
                                ? (tr.isTaglish ? 'Naidagdag ang paninda!' : 'Product added!')
                                : (tr.isTaglish ? 'Na-update ang paninda!' : 'Product updated!'),
                            type: TindaToastType.success,
                          );
                        }
                      },
                      child: Text(tr.isTaglish ? 'I-save' : 'Save'),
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

  Future<void> _showProductActionSheet(Product product, AppStrings tr) async {
    final qtyController = TextEditingController(text: '10');
    final notesController = TextEditingController();
    String reason = 'RESTOCK';

    await showTindaAdaptiveModal<void>(
      context,
      maxWidth: 480,
      builder: (ctx, isDialog) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.name,
                        style: AppTheme.heading(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Stock: ${_formatQty(product.currentStock)} ${product.unit} • ₱${product.sellingPrice.toStringAsFixed(2)}',
                        style: AppTheme.body(
                          fontSize: 12,
                          color: Theme.of(ctx).brightness == Brightness.light
                              ? AppColors.textSecondaryLight
                              : AppColors.textSecondaryDark,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.event_outlined,
                    size: 19,
                    color: _expiryDates.containsKey(product.id)
                        ? AppColors.warning
                        : null,
                  ),
                  tooltip: tr.isTaglish ? 'Petsa ng Expiry (FEFO)' : 'Set Expiry Date (FEFO)',
                  onPressed: () async {
                    final current = _expiryDates[product.id];
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: current ?? DateTime.now().add(const Duration(days: 30)),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                      helpText: tr.isTaglish ? 'Piliin ang Expiry Date' : 'Select Expiry Date',
                    );
                    if (picked != null) {
                      await _saveExpiryDate(product.id, picked);
                      setModalState(() {});
                      if (mounted) {
                        showTindaToast(
                          context,
                          'Expiry set: ${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}',
                          type: TindaToastType.success,
                        );
                      }
                    }
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  tooltip: 'Edit',
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _showProductFormDialog(existing: product, tr: tr);
                  },
                ),
                IconButton(
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: Theme.of(ctx).brightness == Brightness.light
                        ? AppColors.alert
                        : AppColors.alertDark,
                  ),
                  tooltip: 'Delete',
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: ctx,
                      builder: (dCtx) => AlertDialog(
                        title: Text(
                          tr.isTaglish ? 'Burahin ang Paninda?' : 'Delete Product?',
                          style: AppTheme.heading(fontWeight: FontWeight.w700),
                        ),
                        content: Text(product.name),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(dCtx).pop(false),
                            child: Text(tr.isTaglish ? 'Hindi' : 'Cancel'),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.alert,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 40),
                            ),
                            onPressed: () => Navigator.of(dCtx).pop(true),
                            child: Text(tr.isTaglish ? 'Burahin' : 'Delete'),
                          ),
                        ],
                      ),
                    );

                    if (confirm == true) {
                      final db = ref.read(databaseProvider);
                      await db.saveProduct(
                        product.toCompanion(true).copyWith(
                              isDeleted: const drift.Value(true),
                              updatedAt: drift.Value(DateTime.now()),
                            ),
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    }
                  },
                ),
                if (isDialog)
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              tr.isTaglish ? 'Mabilisang Restock:' : 'Quick Restock:',
              style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [1, 5, 10, 24].map((delta) {
                return ActionChip(
                  label: Text(
                    '+$delta',
                    style: AppTheme.heading(fontWeight: FontWeight.w700),
                  ),
                  onPressed: () async {
                    await ref.read(databaseProvider).adjustStock(
                          productId: product.id,
                          changeQuantity: delta.toDouble(),
                          reason: 'RESTOCK',
                          notes: 'Quick restock +$delta',
                        );
                    await FeedbackHelper.triggerSuccessFeedback();
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 14),
            Text(
              tr.isTaglish ? 'Stock Adjustment (Audit Log):' : 'Custom Stock Adjustment:',
              style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: ['RESTOCK', 'DAMAGE', 'AUDIT'].map((r) {
                final selected = reason == r;
                return ChoiceChip(
                  label: Text(r),
                  selected: selected,
                  onSelected: (_) => setModalState(() => reason = r),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: qtyController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: InputDecoration(
                      labelText: reason == 'DAMAGE' ? 'Qty Removed' : 'Quantity',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: notesController,
                    decoration: const InputDecoration(
                      labelText: 'Notes (Optional)',
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: () async {
                final rawQty = double.tryParse(qtyController.text.trim()) ?? 0.0;
                if (rawQty == 0) return;
                final delta = reason == 'DAMAGE' ? -rawQty.abs() : rawQty;
                await ref.read(databaseProvider).adjustStock(
                      productId: product.id,
                      changeQuantity: delta,
                      reason: reason,
                      notes: notesController.text.trim().isEmpty
                          ? null
                          : notesController.text.trim(),
                    );
                await FeedbackHelper.triggerSuccessFeedback();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: Text(
                tr.isTaglish ? 'I-apply ang Stock Change' : 'Apply Stock Adjustment',
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatQty(double qty) {
    return qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.watch(stringsProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;

    return Scaffold(
      appBar: FrostAppBar(
        leading: _isBulkMode
            ? IconButton(
                tooltip: 'Exit Selection',
                icon: Icon(Icons.close_rounded, color: accentColor, size: 21),
                onPressed: () => setState(() => _selectedIds.clear()),
              )
            : null,
        title: Text(
          _isBulkMode ? '${_selectedIds.length} selected' : tr.inventoryTitle,
          style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 20),
        ),
        actions: _isBulkMode
            ? [
                StreamBuilder<List<Product>>(
                  stream: _productsStream,
                  builder: (_, snap) {
                    final all = snap.data ?? const <Product>[];
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: '+10 Restock',
                          icon: Icon(Icons.add_box_outlined, color: accentColor, size: 20),
                          onPressed: () => _bulkRestock(all, tr),
                        ),
                        IconButton(
                          tooltip: 'Change Category',
                          icon: Icon(Icons.label_outline_rounded, color: accentColor, size: 20),
                          onPressed: () => _bulkChangeCategory(all, tr),
                        ),
                        IconButton(
                          tooltip: 'Delete Selected',
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: isLight ? AppColors.alert : AppColors.alertDark,
                            size: 20,
                          ),
                          onPressed: () => _bulkDelete(all, tr),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(width: 6),
              ]
            : [
                IconButton(
                  tooltip: tr.isTaglish ? 'I-scan ang Barcode' : 'Scan Barcode',
                  icon: Icon(Icons.qr_code_scanner_rounded, color: accentColor, size: 20),
                  onPressed: () => _scanAndAddOrRestock(tr),
                ),
                IconButton(
                  tooltip: tr.addProduct,
                  icon: Icon(Icons.add_circle_outline_rounded, color: accentColor, size: 21),
                  onPressed: () => _showProductFormDialog(tr: tr),
                ),
                const SizedBox(width: 8),
              ],
      ),
      body: StreamBuilder<List<Product>>(
        stream: _productsStream,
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

          final allProducts = snapshot.data ?? const <Product>[];
          final outOfStockItems =
              allProducts.where((p) => p.currentStock <= 0).toList();
          final lowStockItems =
              allProducts.where((p) => p.currentStock <= _lowStockThreshold).toList();
          final outOfStockCount = outOfStockItems.length;
          final lowStockCount = lowStockItems.length;
          final expiringCount = allProducts.where((p) {
            final days = _daysUntilExpiry(p.id);
            return days != null && days <= 30;
          }).length;
          final totalStockValue = allProducts.fold<double>(
            0.0,
            (sum, p) => sum + (p.costPrice * p.currentStock),
          );

          final categories = allProducts
              .map((p) => p.category.trim())
              .where((c) => c.isNotEmpty)
              .toSet()
              .toList()
            ..sort();

          final filtered = allProducts.where((p) {
            if (_searchQuery.isNotEmpty) {
              final matchesName = p.name.toLowerCase().contains(_searchQuery);
              final matchesBarcode = (p.barcode ?? '').toLowerCase().contains(_searchQuery);
              final matchesCat = p.category.toLowerCase().contains(_searchQuery);
              if (!matchesName && !matchesBarcode && !matchesCat) return false;
            }
            if (_activeFilter == 'OUT_OF_STOCK') {
              return p.currentStock <= 0;
            }
            if (_activeFilter == 'LOW_STOCK') {
              return p.currentStock <= _lowStockThreshold;
            }
            if (_activeFilter == 'EXPIRING') {
              final days = _daysUntilExpiry(p.id);
              return days != null && days <= 30;
            }
            if (_activeFilter == 'TINGI') {
              return p.isTingi;
            }
            if (_activeFilter != 'ALL') {
              return p.category.toLowerCase() == _activeFilter.toLowerCase();
            }
            return true;
          }).toList();

          switch (_sortBy) {
            case 'STOCK_ASC':
              filtered.sort((a, b) => a.currentStock.compareTo(b.currentStock));
              break;
            case 'PRICE_DESC':
              filtered.sort((a, b) => b.sellingPrice.compareTo(a.sellingPrice));
              break;
            case 'MARGIN_DESC':
              filtered.sort(
                (a, b) => (b.sellingPrice - b.costPrice)
                    .compareTo(a.sellingPrice - a.costPrice),
              );
              break;
            case 'NAME':
            default:
              filtered.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
              break;
          }

          final totalPages =
              filtered.isEmpty ? 1 : ((filtered.length - 1) ~/ _pageSize) + 1;
          final safePage = _page.clamp(0, totalPages - 1);
          final start = safePage * _pageSize;
          final end = (start + _pageSize).clamp(0, filtered.length);
          final pageItems = filtered.sublist(start, end);
          final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
          final isWide = MediaQuery.of(context).size.width >= 760;

          final searchField = TextField(
            controller: _searchController,
            decoration: InputDecoration(
              prefixIcon: Icon(Icons.search_rounded, color: accentColor, size: 19),
              hintText: tr.searchPlaceholder,
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 17),
                      onPressed: () => _searchController.clear(),
                    )
                  : IconButton(
                      icon: Icon(
                        Icons.qr_code_scanner_rounded,
                        color: accentColor,
                        size: 19,
                      ),
                      onPressed: () => _scanAndAddOrRestock(tr),
                    ),
            ),
          );

          final sortDropdown = Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: isLight ? AppColors.surfaceLight : AppColors.surfaceDark,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _sortBy,
                isDense: true,
                borderRadius: BorderRadius.circular(12),
                icon: const Icon(Icons.sort_rounded, size: 18),
                style: AppTheme.body(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: isLight
                      ? AppColors.textPrimaryLight
                      : AppColors.textPrimaryDark,
                ),
                items: [
                  DropdownMenuItem(
                    value: 'NAME',
                    child: Text(tr.isTaglish ? 'Pangalan A–Z' : 'Name A–Z'),
                  ),
                  DropdownMenuItem(
                    value: 'STOCK_ASC',
                    child: Text(tr.isTaglish ? 'Pinaka-kaunting Stock' : 'Lowest Stock'),
                  ),
                  DropdownMenuItem(
                    value: 'PRICE_DESC',
                    child: Text(tr.isTaglish ? 'Pinakamahal' : 'Highest Price'),
                  ),
                  DropdownMenuItem(
                    value: 'MARGIN_DESC',
                    child: Text(tr.isTaglish ? 'Pinakamalaking Tubo' : 'Best Margin'),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() {
                      _sortBy = val;
                      _page = 0;
                    });
                  }
                },
              ),
            ),
          );

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                    children: [
                      Expanded(
                        child: _buildSoftSummaryCard(
                          context,
                          title: tr.totalProducts,
                          value: '${allProducts.length}',
                          icon: Icons.inventory_2_outlined,
                          color: accentColor,
                          onTap: () => setState(() {
                            _activeFilter = 'ALL';
                            _page = 0;
                          }),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildSoftSummaryCard(
                          context,
                          title: tr.lowStockWarning,
                          value: '$lowStockCount',
                          icon: Icons.warning_amber_rounded,
                          color: isLight ? AppColors.alert : AppColors.alertDark,
                          onTap: () => setState(() {
                            _activeFilter = _activeFilter == 'LOW_STOCK' ? 'ALL' : 'LOW_STOCK';
                            _page = 0;
                          }),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildSoftSummaryCard(
                          context,
                          title: tr.isTaglish ? 'Halaga ng Stock' : 'Stock Value',
                          value: '₱${totalStockValue.toStringAsFixed(0)}',
                          icon: Icons.account_balance_wallet_outlined,
                          color: isLight ? AppColors.success : AppColors.successDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (isWide)
                    Row(
                      children: [
                        Expanded(child: searchField),
                        const SizedBox(width: 10),
                        SizedBox(height: 48, child: sortDropdown),
                        if (lowStockCount > 0) ...[
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            onPressed: () => _copyRestockList(lowStockItems, tr),
                            icon: const Icon(Icons.copy_all_rounded, size: 18),
                            label: Text(
                              tr.isTaglish
                                  ? 'Restock List ($lowStockCount)'
                                  : 'Restock List ($lowStockCount)',
                            ),
                          ),
                        ],
                      ],
                    )
                  else ...[
                    searchField,
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: SizedBox(height: 40, child: sortDropdown)),
                        if (lowStockCount > 0) ...[
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                            ),
                            onPressed: () => _copyRestockList(lowStockItems, tr),
                            icon: const Icon(Icons.copy_all_rounded, size: 16),
                            label: Text(
                              tr.isTaglish ? 'Restock ($lowStockCount)' : 'Restock ($lowStockCount)',
                              style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                        ],
                      ),
                    ),
                  ),
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _StickyInventoryFilterDelegate(
                      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                      borderColor: borderColor,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            _buildFilterChip('ALL', tr.isTaglish ? 'Lahat' : 'All'),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'OUT_OF_STOCK',
                              '${tr.isTaglish ? 'Ubos' : 'Out of Stock'} ($outOfStockCount)',
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'LOW_STOCK',
                              '${tr.lowStockWarning} ($lowStockCount)',
                            ),
                            if (expiringCount > 0) ...[
                              const SizedBox(width: 8),
                              _buildFilterChip(
                                'EXPIRING',
                                '${tr.isTaglish ? 'Malapit Ma-expire' : 'Expiring'} ($expiringCount)',
                              ),
                            ],
                            const SizedBox(width: 8),
                            _buildFilterChip('TINGI', 'Tingi'),
                            for (final cat in categories) ...[
                              const SizedBox(width: 8),
                              _buildFilterChip(cat, cat),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 10)),
                  if (pageItems.isEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      sliver: SliverToBoxAdapter(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
                          decoration: SoftDecorations.card(context, radius: 16),
                          child: Column(
                            children: [
                              Icon(
                                Icons.inventory_2_outlined,
                                size: 40,
                                color: Colors.grey.shade400,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                allProducts.isEmpty
                                    ? (tr.isTaglish
                                        ? 'Wala pang paninda sa imbentaryo.'
                                        : 'No products in inventory yet.')
                                    : (tr.isTaglish
                                        ? 'Walang tumugmang paninda.'
                                        : 'No matching products.'),
                                style: AppTheme.heading(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 10,
                                children: [
                                  ElevatedButton.icon(
                                    onPressed: () => _scanAndAddOrRestock(tr),
                                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 17),
                                    label: Text(tr.isTaglish ? 'I-scan' : 'Scan Barcode'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () => _showProductFormDialog(tr: tr),
                                    icon: const Icon(Icons.add_rounded, size: 17),
                                    label: Text(tr.addProduct),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else ...[
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList.builder(
                        addAutomaticKeepAlives: false,
                        addSemanticIndexes: false,
                        itemCount: pageItems.length,
                        itemBuilder: (_, idx) {
                          final p = pageItems[idx];
                          final isFirst = idx == 0;
                          final isLast = idx == pageItems.length - 1;
                          final isLow = p.currentStock <= _lowStockThreshold;
                          final isSelected = _selectedIds.contains(p.id);
                          final daysLeft = _daysUntilExpiry(p.id);
                          final showInlineRestock = !_isBulkMode &&
                              (_activeFilter == 'LOW_STOCK' || _activeFilter == 'OUT_OF_STOCK');
                          final margin = p.sellingPrice - p.costPrice;
                          final marginPct =
                              p.sellingPrice > 0 ? (margin / p.sellingPrice) * 100 : 0.0;
                          final Color marginColor = marginPct >= 20
                              ? (isLight ? AppColors.success : AppColors.successDark)
                              : (marginPct >= 10
                                  ? (isLight
                                      ? AppColors.textSecondaryLight
                                      : AppColors.textSecondaryDark)
                                  : (marginPct > 0
                                      ? (isLight ? AppColors.warning : AppColors.warningDark)
                                      : (isLight ? AppColors.alert : AppColors.alertDark)));
                          final surfaceColor = isSelected
                              ? accentColor.withValues(alpha: 0.08)
                              : (isLight ? AppColors.surfaceLight : AppColors.surfaceDark);
                          final rowRadius = BorderRadius.vertical(
                            top: isFirst ? const Radius.circular(12) : Radius.zero,
                            bottom: isLast ? const Radius.circular(12) : Radius.zero,
                          );

                          return DecoratedBox(
                              decoration: BoxDecoration(
                                color: surfaceColor,
                                borderRadius: rowRadius,
                                border: Border(
                                  top: isFirst
                                      ? BorderSide(color: borderColor, width: 1)
                                      : BorderSide.none,
                                  left: BorderSide(color: borderColor, width: 1),
                                  right: BorderSide(color: borderColor, width: 1),
                                  bottom: BorderSide(color: borderColor, width: 1),
                                ),
                              ),
                              child: Material(
                                type: MaterialType.transparency,
                                child: InkWell(
                                  borderRadius: rowRadius,
                                  onLongPress: () {
                                    FeedbackHelper.triggerSelectionClick();
                                    setState(() {
                                      if (isSelected) {
                                        _selectedIds.remove(p.id);
                                      } else {
                                        _selectedIds.add(p.id);
                                      }
                                    });
                                  },
                                  onTap: () {
                                    if (_isBulkMode) {
                                      setState(() {
                                        if (isSelected) {
                                          _selectedIds.remove(p.id);
                                        } else {
                                          _selectedIds.add(p.id);
                                        }
                                      });
                                      return;
                                    }
                                    _showProductActionSheet(p, tr);
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 38,
                                          height: 38,
                                          decoration: BoxDecoration(
                                            color: isSelected
                                                ? accentColor
                                                : (isLow
                                                    ? (isLight
                                                        ? AppColors.alertLight
                                                        : AppColors.alertDark
                                                            .withValues(alpha: 0.14))
                                                    : (isLight
                                                        ? AppColors.surfaceMutedLight
                                                        : AppColors.surfaceMutedDark)),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(
                                              color: isSelected
                                                  ? accentColor
                                                  : (isLow
                                                      ? (isLight
                                                          ? AppColors.alert.withValues(alpha: 0.25)
                                                          : AppColors.alertDark
                                                              .withValues(alpha: 0.35))
                                                      : borderColor),
                                              width: 1.0,
                                            ),
                                          ),
                                          child: Icon(
                                            isSelected
                                                ? Icons.check_rounded
                                                : (p.isTingi
                                                    ? Icons.inventory_2_outlined
                                                    : Icons.shopping_bag_outlined),
                                            color: isSelected
                                                ? (isLight
                                                    ? Colors.white
                                                    : const Color(0xFF09090B))
                                                : (isLow
                                                    ? (isLight
                                                        ? AppColors.alert
                                                        : AppColors.alertDark)
                                                    : accentColor),
                                            size: 18,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                p.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTheme.body(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 14,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '${p.barcode ?? p.category} • ${tr.costPrice}: ₱${p.costPrice.toStringAsFixed(2)}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTheme.body(
                                                  fontSize: 11,
                                                  color: isLight
                                                      ? AppColors.textSecondaryLight
                                                      : AppColors.textSecondaryDark,
                                                ),
                                              ),
                                              if (p.costPrice > 0)
                                                Text(
                                                  'Margin: ${margin >= 0 ? '+' : ''}₱${margin.toStringAsFixed(2)} (${marginPct.toStringAsFixed(0)}%)',
                                                  style: AppTheme.body(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w600,
                                                    color: marginColor,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              '₱${p.sellingPrice.toStringAsFixed(2)}',
                                              style: AppTheme.heading(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w800,
                                                color: accentColor,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (daysLeft != null) ...[
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: daysLeft <= 0
                                                          ? (isLight
                                                              ? AppColors.alertLight
                                                              : AppColors.alertDark
                                                                  .withValues(alpha: 0.16))
                                                          : (daysLeft <= 30
                                                              ? AppColors.warning
                                                                  .withValues(alpha: 0.14)
                                                              : (isLight
                                                                  ? AppColors.surfaceMutedLight
                                                                  : AppColors.surfaceMutedDark)),
                                                      borderRadius: BorderRadius.circular(8),
                                                      border: Border.all(
                                                        color: daysLeft <= 0
                                                            ? (isLight
                                                                    ? AppColors.alert
                                                                    : AppColors.alertDark)
                                                                .withValues(alpha: 0.4)
                                                            : (daysLeft <= 30
                                                                ? AppColors.warning
                                                                    .withValues(alpha: 0.4)
                                                                : borderColor),
                                                        width: 0.8,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      daysLeft <= 0
                                                          ? 'Expired'
                                                          : 'Exp ${daysLeft}d',
                                                      style: AppTheme.body(
                                                        fontSize: 9.5,
                                                        fontWeight: FontWeight.w700,
                                                        color: daysLeft <= 0
                                                            ? (isLight
                                                                ? AppColors.alert
                                                                : AppColors.alertDark)
                                                            : (daysLeft <= 30
                                                                ? (isLight
                                                                    ? AppColors.warning
                                                                    : AppColors.warningDark)
                                                                : (isLight
                                                                    ? AppColors.textSecondaryLight
                                                                    : AppColors.textSecondaryDark)),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                ],
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 7,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: isLow
                                                        ? (isLight
                                                            ? AppColors.alertLight
                                                            : AppColors.alertDark
                                                                .withValues(alpha: 0.16))
                                                        : (isLight
                                                            ? AppColors.surfaceMutedLight
                                                            : AppColors.surfaceMutedDark),
                                                    borderRadius: BorderRadius.circular(8),
                                                  ),
                                                  child: Text(
                                                    '${_formatQty(p.currentStock)} ${p.unit.split(':').first.trim()}',
                                                    style: AppTheme.body(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w700,
                                                      color: isLow
                                                          ? (isLight
                                                              ? AppColors.alert
                                                              : AppColors.alertDark)
                                                          : null,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                        if (showInlineRestock) ...[
                                          const SizedBox(width: 8),
                                          OutlinedButton(
                                            style: OutlinedButton.styleFrom(
                                              minimumSize: const Size(44, 34),
                                              padding: const EdgeInsets.symmetric(horizontal: 8),
                                              visualDensity: VisualDensity.compact,
                                              side: BorderSide(color: borderColor, width: 1.0),
                                              shape: RoundedRectangleBorder(
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                            ),
                                            onPressed: () => _quickRestock(p, 10, tr),
                                            child: Text(
                                              '+10',
                                              style: AppTheme.mono(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: accentColor,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          );
                        },
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      sliver: SliverToBoxAdapter(
                        child: totalPages > 1
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 38),
                                      padding: const EdgeInsets.symmetric(horizontal: 12),
                                    ),
                                    onPressed: safePage > 0
                                        ? () => setState(() => _page = safePage - 1)
                                        : null,
                                    icon: const Icon(Icons.chevron_left_rounded, size: 18),
                                    label: Text(tr.isTaglish ? 'Nakaraan' : 'Prev'),
                                  ),
                                  Text(
                                    'Page ${safePage + 1} / $totalPages (${filtered.length})',
                                    style: AppTheme.body(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isLight
                                          ? AppColors.textSecondaryLight
                                          : AppColors.textSecondaryDark,
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 38),
                                      padding: const EdgeInsets.symmetric(horizontal: 12),
                                    ),
                                    onPressed: safePage < totalPages - 1
                                        ? () => setState(() => _page = safePage + 1)
                                        : null,
                                    icon: const Icon(Icons.chevron_right_rounded, size: 18),
                                    label: Text(tr.isTaglish ? 'Susunod' : 'Next'),
                                  ),
                                ],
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
      ),
    );
  }

  Widget _buildFilterChip(String key, String label) {
    final selected = _activeFilter == key;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() {
        _activeFilter = key;
        _page = 0;
      }),
    );
  }

  Widget _buildSoftSummaryCard(
    BuildContext context, {
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    VoidCallback? onTap,
  }) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final effectiveColor = (!isLight && color == AppColors.primary)
        ? AppColors.primaryDark
        : color;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        decoration: SoftDecorations.card(context, radius: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: effectiveColor, size: 15),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(
                      fontSize: 10.5,
                      color: isLight
                          ? AppColors.textSecondaryLight
                          : AppColors.textSecondaryDark,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: AppTheme.heading(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: effectiveColor,
                ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StickyInventoryFilterDelegate extends SliverPersistentHeaderDelegate {
  final Color backgroundColor;
  final Color borderColor;
  final Widget child;

  const _StickyInventoryFilterDelegate({
    required this.backgroundColor,
    required this.borderColor,
    required this.child,
  });

  @override
  double get minExtent => 46;

  @override
  double get maxExtent => 46;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      height: 46,
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: backgroundColor,
        border: overlapsContent
            ? Border(bottom: BorderSide(color: borderColor, width: 1.0))
            : null,
      ),
      child: child,
    );
  }

  @override
  bool shouldRebuild(covariant _StickyInventoryFilterDelegate oldDelegate) => true;
}
