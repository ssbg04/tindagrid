import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/catalog/catalog_client.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/feedback_helper.dart';
import '../../core/widgets/tinda_ui.dart';
import '../settings/store_profile_provider.dart';

class QuickAddProductDialog extends ConsumerStatefulWidget {
  final String barcode;
  final CatalogBarcodeResult? initialMatch;
  final bool isTaglish;
  final void Function(Product product) onProductSaved;

  const QuickAddProductDialog({
    super.key,
    required this.barcode,
    this.initialMatch,
    this.isTaglish = true,
    required this.onProductSaved,
  });

  @override
  ConsumerState<QuickAddProductDialog> createState() => _QuickAddProductDialogState();
}

class _QuickAddProductDialogState extends ConsumerState<QuickAddProductDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _categoryController;
  late final TextEditingController _costPriceController;
  late final TextEditingController _sellingPriceController;
  late final TextEditingController _stockController;

  bool _isTingi = false;
  bool _isSaving = false;

  double get _costPrice => double.tryParse(_costPriceController.text.trim()) ?? 0.0;
  double get _sellingPrice => double.tryParse(_sellingPriceController.text.trim()) ?? 0.0;
  double get _estimatedProfit => _sellingPrice - _costPrice;
  double get _profitMargin => _sellingPrice > 0 ? (_estimatedProfit / _sellingPrice) * 100 : 0.0;

  @override
  void initState() {
    super.initState();
    final match = widget.initialMatch;
    final defaultPrice = match?.defaultPrice ?? 0.0;
    // Estimate standard retail wholesale cost (~80% of SRP)
    final estimatedCost = defaultPrice > 0 ? (defaultPrice * 0.8).roundToDouble() : 0.0;

    _nameController = TextEditingController(text: match?.name ?? '');
    _categoryController = TextEditingController(text: match?.category ?? 'General');
    _costPriceController = TextEditingController(
      text: estimatedCost > 0 ? estimatedCost.toStringAsFixed(2) : '',
    );
    _sellingPriceController = TextEditingController(
      text: defaultPrice > 0 ? defaultPrice.toStringAsFixed(2) : '',
    );
    _stockController = TextEditingController(text: '12');

    _costPriceController.addListener(() => setState(() {}));
    _sellingPriceController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _categoryController.dispose();
    _costPriceController.dispose();
    _sellingPriceController.dispose();
    _stockController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;

    setState(() => _isSaving = true);
    final db = ref.read(databaseProvider);
    final productId = const Uuid().v4();
    final stock = double.tryParse(_stockController.text.trim()) ?? 10.0;

    final companion = ProductsCompanion(
      id: drift.Value(productId),
      barcode: drift.Value(widget.barcode.trim()),
      name: drift.Value(_nameController.text.trim()),
      category: drift.Value(_categoryController.text.trim().isEmpty ? 'General' : _categoryController.text.trim()),
      costPrice: drift.Value(_costPrice),
      sellingPrice: drift.Value(_sellingPrice),
      currentStock: drift.Value(stock),
      isTingi: drift.Value(_isTingi),
      createdAt: drift.Value(DateTime.now()),
      updatedAt: drift.Value(DateTime.now()),
      isDeleted: const drift.Value(false),
    );

    try {
      await db.saveProduct(companion);
      final saved = await db.getProductByBarcode(widget.barcode.trim());

      // Anonymously contribute barcode only if store owner opted in (Settings -> Security)
      if (ref.read(storeProfileProvider).shareAnonymousCatalog &&
          widget.barcode.trim().isNotEmpty) {
        final catalogClient = CatalogClient();
        catalogClient.contributeBarcode(
          barcode: widget.barcode.trim(),
          name: _nameController.text.trim(),
          category: _categoryController.text.trim(),
          defaultPrice: _sellingPrice,
        );
      }

      await FeedbackHelper.triggerSuccessFeedback();

      if (mounted) {
        Navigator.of(context).pop();
        if (saved != null) {
          widget.onProductSaved(saved);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        showTindaToast(
          context,
          'Error saving product: $e',
          type: TindaToastType.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.isTaglish;
    final isAutoFilled = widget.initialMatch?.found == true;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final surfaceColor = isLight ? AppColors.surfaceLight : AppColors.surfaceDark;
    final surfaceMuted = isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final textPrimary = isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;
    final textSecondary = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
    final primaryBg = isLight ? AppColors.primary : AppColors.primaryDark;
    final primaryFg = isLight ? Colors.white : const Color(0xFF09090B);
    final successColor = isLight ? AppColors.success : AppColors.successDark;
    final alertColor = isLight ? AppColors.alert : AppColors.alertDark;
    final warningColor = isLight ? AppColors.warning : AppColors.warningDark;

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor, width: 1.0),
      ),
      elevation: 0,
      backgroundColor: surfaceColor,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: primaryBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.add_shopping_cart_rounded,
                        color: primaryFg,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr ? 'Mabilisang Dagdag-Paninda' : 'Quick-Add Product',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.heading(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                          Text(
                            tr
                                ? 'Pre-filled mula sa na-scan na barcode'
                                : 'Auto-filled from scanned barcode',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.body(fontSize: 12, color: textSecondary),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.close_rounded, color: textSecondary),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Scanned Barcode Banner
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: surfaceMuted,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor, width: 1.0),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.qr_code_rounded, size: 18, color: textPrimary),
                      const SizedBox(width: 8),
                      Text(
                        'Barcode: ',
                        style: AppTheme.body(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: textSecondary,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          widget.barcode,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.mono(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Auto-fill Celebratory Banner
                if (isAutoFilled)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: isLight ? AppColors.warningLight : surfaceMuted,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isLight
                            ? AppColors.warning.withValues(alpha: 0.35)
                            : warningColor.withValues(alpha: 0.45),
                        width: 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.auto_awesome_rounded, color: warningColor, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            tr
                                ? 'Nahanap sa Philippine Master Catalog! Na-auto-fill ang pangalan at SRP.'
                                : 'Found in Philippine Master Catalog! Name and SRP auto-filled.',
                            style: AppTheme.body(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isLight ? const Color(0xFF78350F) : textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Product Name Field
                TextFormField(
                  controller: _nameController,
                  decoration: InputDecoration(
                    labelText: tr ? 'Pangalan ng Paninda *' : 'Product Name *',
                    hintText: tr ? 'hal. Lucky Me Pancit Canton Original' : 'e.g. Lucky Me Pancit Canton',
                    prefixIcon: const Icon(Icons.label_outline_rounded, size: 20),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? (tr ? 'Kailangan ang pangalan ng paninda' : 'Product name is required')
                      : null,
                ),
                const SizedBox(height: 12),

                // Category Field
                TextFormField(
                  controller: _categoryController,
                  decoration: InputDecoration(
                    labelText: tr ? 'Kategorya' : 'Category',
                    hintText: tr ? 'hal. Noodles, Inumin, Sabon' : 'e.g. Noodles, Beverage, Soap',
                    prefixIcon: const Icon(Icons.category_outlined, size: 20),
                  ),
                ),
                const SizedBox(height: 12),

                // Cost Price and Selling Price Row
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _costPriceController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: tr ? 'Puhunan (₱)' : 'Cost Price (₱)',
                          prefixText: '₱ ',
                          hintText: '0.00',
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return null;
                          if (double.tryParse(v.trim()) == null) return tr ? 'Numero lang' : 'Number only';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _sellingPriceController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: tr ? 'Presyo ng Tinda (₱) *' : 'Selling Price (₱) *',
                          prefixText: '₱ ',
                          hintText: '0.00',
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return tr ? 'Kailangan' : 'Required';
                          }
                          final p = double.tryParse(v.trim());
                          if (p == null || p <= 0) return tr ? 'Invalid' : 'Invalid';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Real-time Profit / Tubo Pill
                if (_sellingPrice > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: surfaceMuted,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _estimatedProfit >= 0
                            ? successColor.withValues(alpha: 0.4)
                            : alertColor.withValues(alpha: 0.4),
                        width: 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          tr ? 'Tinatayang Tubo (Kita):' : 'Estimated Profit:',
                          style: AppTheme.body(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: textSecondary,
                          ),
                        ),
                        Text(
                          '₱${_estimatedProfit.toStringAsFixed(2)} (${_profitMargin.toStringAsFixed(1)}%)',
                          style: AppTheme.heading(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: _estimatedProfit >= 0 ? successColor : alertColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),

                // Initial Stock & Tingi Switch Row
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _stockController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: tr ? 'Panimulang Stock (pcs)' : 'Initial Stock (pcs)',
                          hintText: '12',
                          prefixIcon: const Icon(Icons.inventory_rounded, size: 20),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Row(
                      children: [
                        Text(
                          tr ? 'Tingi?' : 'Tingi?',
                          style: AppTheme.body(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                          ),
                        ),
                        Switch(
                          value: _isTingi,
                          activeThumbColor: primaryBg,
                          onChanged: (val) => setState(() => _isTingi = val),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Save & Add Button
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryBg,
                    foregroundColor: primaryFg,
                    disabledBackgroundColor: primaryBg.withValues(alpha: 0.5),
                    disabledForegroundColor: primaryFg.withValues(alpha: 0.7),
                    elevation: 0,
                    shadowColor: Colors.transparent,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _isSaving ? null : _handleSave,
                  icon: _isSaving
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: primaryFg,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline_rounded, size: 20),
                  label: Text(
                    _isSaving
                        ? (tr ? 'I-nirehistro...' : 'Saving...')
                        : (tr ? 'I-save at Idagdag sa Kart' : 'Save & Add to Cart'),
                    style: AppTheme.heading(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: primaryFg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
