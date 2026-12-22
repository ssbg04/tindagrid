import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/catalog/catalog_client.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/app_database.dart';
import '../../core/localization/language_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/frost_surface.dart';
import '../../core/utils/feedback_helper.dart';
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

  final TextEditingController _searchController = TextEditingController();
  final CatalogClient _catalogClient = CatalogClient();

  String _searchQuery = '';
  String _activeFilter = 'ALL'; // 'ALL', 'LOW_STOCK', 'TINGI', or category name

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      if (mounted) {
        setState(() => _searchQuery = _searchController.text.trim().toLowerCase());
      }
    });
  }

  @override
  void dispose() {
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

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            existing == null
                ? tr.addProduct
                : (tr.isTaglish ? 'I-edit ang Paninda' : 'Edit Product'),
            style: AppTheme.heading(fontWeight: FontWeight.w700),
          ),
          content: SizedBox(
            width: 420,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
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
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        tr.isTaglish ? 'Tingi / Sachet Item' : 'Tingi / Sachet Item',
                        style: AppTheme.body(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      value: isTingi,
                      onChanged: (v) => setDialogState(() => isTingi = v),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(tr.isTaglish ? 'Kanselahin' : 'Cancel'),
            ),
            ElevatedButton(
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
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        existing == null
                            ? (tr.isTaglish ? 'Naidagdag ang paninda!' : 'Product added!')
                            : (tr.isTaglish ? 'Na-update ang paninda!' : 'Product updated!'),
                      ),
                      backgroundColor: AppColors.primary,
                    ),
                  );
                }
              },
              child: Text(tr.isTaglish ? 'I-save' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showProductActionSheet(Product product, AppStrings tr) async {
    final qtyController = TextEditingController(text: '10');
    final notesController = TextEditingController();
    String reason = 'RESTOCK';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final isLight = Theme.of(ctx).brightness == Brightness.light;
          final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Container(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 20,
                  bottom: 20 + MediaQuery.of(ctx).viewInsets.bottom,
                ),
                decoration: BoxDecoration(
                  color: isLight ? Colors.white : AppColors.surfaceDark,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                  border: Border(top: BorderSide(color: borderColor)),
                ),
                child: SafeArea(
                  child: SingleChildScrollView(
                    child: Column(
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
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              tooltip: 'Edit',
                              onPressed: () {
                                Navigator.of(ctx).pop();
                                _showProductFormDialog(existing: product, tr: tr);
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline_rounded, color: AppColors.alert),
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
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  String _formatQty(double qty) {
    return qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.watch(stringsProvider);
    final db = ref.watch(databaseProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;

    return Scaffold(
      appBar: FrostAppBar(
        title: Text(
          tr.inventoryTitle,
          style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 20),
        ),
        actions: [
          IconButton(
            tooltip: tr.isTaglish ? 'I-scan ang Barcode' : 'Scan Barcode',
            icon: const Icon(Icons.qr_code_scanner_rounded, color: AppColors.primary, size: 22),
            onPressed: () => _scanAndAddOrRestock(tr),
          ),
          IconButton(
            tooltip: tr.addProduct,
            icon: const Icon(Icons.add_circle_outline_rounded, color: AppColors.primary, size: 24),
            onPressed: () => _showProductFormDialog(tr: tr),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: StreamBuilder<List<Product>>(
        stream: db.watchAllProducts(),
        builder: (context, snapshot) {
          final allProducts = snapshot.data ?? const <Product>[];
          final lowStockCount =
              allProducts.where((p) => p.currentStock <= _lowStockThreshold).length;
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
            if (_activeFilter == 'LOW_STOCK') {
              return p.currentStock <= _lowStockThreshold;
            }
            if (_activeFilter == 'TINGI') {
              return p.isTingi;
            }
            if (_activeFilter != 'ALL') {
              return p.category.toLowerCase() == _activeFilter.toLowerCase();
            }
            return true;
          }).toList();

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _buildSoftSummaryCard(
                          context,
                          title: tr.totalProducts,
                          value: '${allProducts.length}',
                          icon: Icons.inventory_2_outlined,
                          color: AppColors.primary,
                          onTap: () => setState(() => _activeFilter = 'ALL'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildSoftSummaryCard(
                          context,
                          title: tr.lowStockWarning,
                          value: '$lowStockCount',
                          icon: Icons.warning_amber_rounded,
                          color: AppColors.alert,
                          onTap: () => setState(() {
                            _activeFilter = _activeFilter == 'LOW_STOCK' ? 'ALL' : 'LOW_STOCK';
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
                          color: Colors.teal.shade700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded, color: AppColors.primary, size: 22),
                      hintText: tr.searchPlaceholder,
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () => _searchController.clear(),
                            )
                          : IconButton(
                              icon: const Icon(
                                Icons.qr_code_scanner_rounded,
                                color: AppColors.primary,
                                size: 20,
                              ),
                              onPressed: () => _scanAndAddOrRestock(tr),
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterChip('ALL', tr.isTaglish ? 'Lahat' : 'All'),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          'LOW_STOCK',
                          '${tr.lowStockWarning} ($lowStockCount)',
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip('TINGI', 'Tingi'),
                        for (final cat in categories) ...[
                          const SizedBox(width: 8),
                          _buildFilterChip(cat, cat),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (filtered.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
                      decoration: SoftDecorations.card(context, radius: 16),
                      child: Column(
                        children: [
                          Icon(
                            Icons.inventory_2_outlined,
                            size: 42,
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
                                icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                                label: Text(tr.isTaglish ? 'I-scan' : 'Scan Barcode'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _showProductFormDialog(tr: tr),
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: Text(tr.addProduct),
                              ),
                            ],
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      decoration: SoftDecorations.card(context, radius: 14),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => Divider(
                            height: 1,
                            color: isLight ? AppColors.borderLight : AppColors.borderDark,
                          ),
                          itemBuilder: (_, idx) {
                            final p = filtered[idx];
                            final isLow = p.currentStock <= _lowStockThreshold;
                            final margin = p.sellingPrice - p.costPrice;
                            final marginPct =
                                p.sellingPrice > 0 ? (margin / p.sellingPrice) * 100 : 0.0;

                            return Material(
                              color: Colors.transparent,
                              child: ListTile(
                                dense: true,
                                onTap: () => _showProductActionSheet(p, tr),
                                contentPadding:
                                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                leading: CircleAvatar(
                                  radius: 19,
                                  backgroundColor:
                                      isLow ? AppColors.alertLight : AppColors.primaryLight,
                                  child: Icon(
                                    p.isTingi
                                        ? Icons.grain_rounded
                                        : Icons.shopping_bag_outlined,
                                    color: isLow ? AppColors.alert : AppColors.primary,
                                    size: 19,
                                  ),
                                ),
                                title: Text(
                                  p.name,
                                  style: AppTheme.body(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${p.barcode ?? p.category} • ${tr.costPrice}: ₱${p.costPrice.toStringAsFixed(2)}',
                                      style: AppTheme.body(
                                        fontSize: 11,
                                        color: isLight
                                            ? AppColors.textSecondaryLight
                                            : AppColors.textSecondaryDark,
                                      ),
                                    ),
                                    if (p.costPrice > 0)
                                      Text(
                                        'Margin: +₱${margin.toStringAsFixed(2)} (${marginPct.toStringAsFixed(0)}%)',
                                        style: AppTheme.body(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: margin >= 0
                                              ? Colors.green.shade700
                                              : AppColors.alert,
                                        ),
                                      ),
                                  ],
                                ),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '₱${p.sellingPrice.toStringAsFixed(2)}',
                                      style: AppTheme.heading(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isLow
                                            ? AppColors.alertLight
                                            : (isLight
                                                ? AppColors.surfaceMutedLight
                                                : Colors.white10),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        '${_formatQty(p.currentStock)} ${p.unit}',
                                        style: AppTheme.body(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: isLow ? AppColors.alert : null,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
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

  Widget _buildFilterChip(String key, String label) {
    final selected = _activeFilter == key;
    return ChoiceChip(
      label: Text(
        label,
        style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      selected: selected,
      selectedColor: AppColors.primary.withValues(alpha: 0.18),
      onSelected: (_) => setState(() => _activeFilter = key),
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: SoftDecorations.card(context, radius: 14),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: color.withAlpha(25),
              radius: 17,
              child: Icon(icon, color: color, size: 17),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(
                      fontSize: 10,
                      color: isLight
                          ? AppColors.textSecondaryLight
                          : AppColors.textSecondaryDark,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.heading(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
