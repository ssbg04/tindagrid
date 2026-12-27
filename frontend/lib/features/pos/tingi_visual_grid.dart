import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/app_database.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/feedback_helper.dart';

class TingiItemData {
  final String id;
  final String emoji;
  final String name;
  final double price;
  final double? costPrice;
  final double? currentStock;
  final bool isFromDb;
  final Product? product;

  const TingiItemData({
    required this.id,
    required this.emoji,
    required this.name,
    required this.price,
    this.costPrice,
    this.currentStock,
    this.isFromDb = false,
    this.product,
  });
}

class TingiVisualGrid extends ConsumerStatefulWidget {
  final void Function(String name, double price, int quantity) onAddTingi;
  final void Function(
    String name,
    double price,
    int quantity, {
    String? productId,
    double? costPrice,
    double? availableStock,
  })? onAddTingiItem;
  final void Function(String name)? onDecrementTingi;
  final Map<String, int> cartQuantities;
  final bool isTaglish;

  const TingiVisualGrid({
    super.key,
    required this.onAddTingi,
    this.onAddTingiItem,
    this.onDecrementTingi,
    this.cartQuantities = const {},
    this.isTaglish = true,
  });

  @override
  ConsumerState<TingiVisualGrid> createState() => _TingiVisualGridState();
}

class _TingiVisualGridState extends ConsumerState<TingiVisualGrid> {
  int _selectedMultiplier = 1;
  bool _isEditMode = false;
  bool _isCompactGrid = false;
  late final Stream<List<Product>> _tingiProductsStream;

  String _monogram(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return 'TG';
    if (parts.length == 1) {
      final w = parts.first.toUpperCase();
      return w.length >= 2 ? w.substring(0, 2) : w;
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  @override
  void initState() {
    super.initState();
    _tingiProductsStream = ref.read(databaseProvider).watchTingiProducts();
  }

  static const String _emojiUnitPrefix = 'tingi:';

  String _resolveEmoji(Product p) {
    if (p.unit.startsWith(_emojiUnitPrefix)) {
      final saved = p.unit.substring(_emojiUnitPrefix.length).trim();
      if (saved.isNotEmpty) return saved;
    }
    return _detectEmoji(p.name);
  }

  String _detectEmoji(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('itlog') || lower.contains('egg')) return '🥚';
    if (lower.contains('yelo') || lower.contains('ice')) return '🧊';
    if (lower.contains('kape') || lower.contains('coffee') || lower.contains('kopiko')) return '☕';
    if (lower.contains('kendi') || lower.contains('candy')) return '🍬';
    if (lower.contains('pancit') || lower.contains('noodle') || lower.contains('mami')) return '🍜';
    if (lower.contains('yosi') || lower.contains('sigarilyo') || lower.contains('marlboro')) return '🚬';
    if (lower.contains('asukal') || lower.contains('sugar')) return '🍚';
    if (lower.contains('shampoo') || lower.contains('conditioner')) return '🧴';
    if (lower.contains('sabon') || lower.contains('soap')) return '🧼';
    if (lower.contains('tinapay') || lower.contains('bread') || lower.contains('pandesal')) return '🍞';
    if (lower.contains('tubig') || lower.contains('water') || lower.contains('juice')) return '🥤';
    if (lower.contains('biskwit') || lower.contains('biscuit')) return '🍪';
    return '📦';
  }

  Future<void> _showTingiFormDialog({TingiItemData? existing}) async {
    final result = await showDialog<_TingiFormResult>(
      context: context,
      builder: (_) => _TingiFormDialog(
        isTaglish: widget.isTaglish,
        existing: existing,
      ),
    );
    if (result == null || !mounted) return;

    final db = ref.read(databaseProvider);
    if (result.delete && existing != null && existing.product != null) {
      await db.saveProduct(
        existing.product!.toCompanion(true).copyWith(
              isDeleted: const drift.Value(true),
              updatedAt: drift.Value(DateTime.now()),
            ),
      );
      await FeedbackHelper.triggerSuccessFeedback();
      return;
    }

    final now = DateTime.now();
    final id = (existing != null && existing.isFromDb) ? existing.id : const Uuid().v4();
    await db.saveProduct(
      ProductsCompanion(
        id: drift.Value(id),
        name: drift.Value(result.name),
        category: const drift.Value('Tingi'),
        unit: drift.Value('$_emojiUnitPrefix${result.emoji}'),
        costPrice: drift.Value(result.costPrice ?? (result.price * 0.8)),
        sellingPrice: drift.Value(result.price),
        currentStock: drift.Value(existing?.currentStock ?? 100.0),
        isTingi: const drift.Value(true),
        createdAt: drift.Value(now),
        updatedAt: drift.Value(now),
        isDeleted: const drift.Value(false),
      ),
    );
    await FeedbackHelper.triggerSuccessFeedback();
  }

  void _emitAdd(TingiItemData item, int qty) {
    if (widget.onAddTingiItem != null) {
      widget.onAddTingiItem!(
        item.name,
        item.price,
        qty,
        productId: item.isFromDb ? item.id : null,
        costPrice: item.costPrice,
        availableStock: item.isFromDb ? item.currentStock : null,
      );
    } else {
      widget.onAddTingi(item.name, item.price, qty);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.isTaglish;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;
    final subColor = isLight ? Colors.grey.shade700 : AppColors.textSecondaryDark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Header with Edit Toggle + Quantity Multipliers (1x, +5, +10)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                tr ? 'TINGI' : 'QUICK TINGI',
                style: AppTheme.heading(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: subColor,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _isCompactGrid = !_isCompactGrid),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                decoration: BoxDecoration(
                  color: _isCompactGrid
                      ? accentColor.withValues(alpha: 0.14)
                      : (isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _isCompactGrid
                        ? accentColor.withValues(alpha: 0.5)
                        : (isLight ? AppColors.borderLight : AppColors.borderDark),
                    width: 1.0,
                  ),
                ),
                child: Text(
                  _isCompactGrid ? '4×' : '3×',
                  style: AppTheme.mono(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _isCompactGrid ? accentColor : subColor,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _isEditMode = !_isEditMode),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: _isEditMode
                      ? AppColors.warning.withValues(alpha: 0.16)
                      : Colors.grey.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _isEditMode ? AppColors.warning : Colors.transparent,
                    width: 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _isEditMode ? Icons.check_rounded : Icons.edit_outlined,
                      size: 13,
                      color: _isEditMode ? AppColors.warning : subColor,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      _isEditMode ? 'Done' : 'Edit',
                      style: AppTheme.heading(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _isEditMode ? AppColors.warning : subColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),

            // Quick Quantity Multipliers (1x, +5, +10)
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [1, 5, 10].map((multiplier) {
                  final isSelected = _selectedMultiplier == multiplier;
                  return InkWell(
                    onTap: () {
                      setState(() => _selectedMultiplier = multiplier);
                      FeedbackHelper.triggerSuccessFeedback();
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: isSelected ? accentColor : Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        multiplier == 1 ? '1x' : '+$multiplier',
                        style: AppTheme.heading(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: isSelected
                              ? (isLight ? Colors.white : const Color(0xFF09090B))
                              : subColor,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 2. StreamBuilder from SQLite Drift (Only Inventory Products with isTingi = true)
        StreamBuilder<List<Product>>(
          stream: _tingiProductsStream,
          initialData: ref.read(tingiProductsStreamProvider).asData?.value,
          builder: (context, snapshot) {
            final dbProducts = snapshot.data ?? const <Product>[];
            final List<TingiItemData> displayItems = [
              for (final p in dbProducts)
                TingiItemData(
                  id: p.id,
                  emoji: _resolveEmoji(p),
                  name: p.name,
                  price: p.sellingPrice,
                  costPrice: p.costPrice,
                  currentStock: p.currentStock,
                  isFromDb: true,
                  product: p,
                ),
            ];

            final isShortLandscape =
                MediaQuery.of(context).orientation == Orientation.landscape &&
                    MediaQuery.of(context).size.height < 520;

            if (displayItems.isEmpty) {
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                decoration: SoftDecorations.card(context, radius: 14),
                child: Column(
                  children: [
                    Icon(
                      Icons.grid_view_rounded,
                      size: 28,
                      color: AppColors.primary.withValues(alpha: 0.7),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tr
                          ? 'Wala pang tingi items. Magdagdag dito o i-enable ang Tingi sa Paninda.'
                          : 'No tingi items yet. Add one here or enable Tingi on a product in Inventory.',
                      textAlign: TextAlign.center,
                      style: AppTheme.body(fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      onPressed: () => _showTingiFormDialog(),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(tr ? 'Magdagdag ng Tingi' : 'Add Tingi'),
                    ),
                  ],
                ),
              );
            }

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: displayItems.length + 1,
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: _isCompactGrid
                    ? (isShortLandscape ? 92 : 98)
                    : (isShortLandscape ? 130 : 140),
                crossAxisSpacing: _isCompactGrid ? 7 : (isShortLandscape ? 8 : 10),
                mainAxisSpacing: _isCompactGrid ? 7 : (isShortLandscape ? 8 : 10),
                childAspectRatio: _isCompactGrid ? 0.92 : (isShortLandscape ? 1.05 : 0.95),
              ),
              itemBuilder: (context, index) {
                if (index == displayItems.length) {
                  return Container(
                    decoration: BoxDecoration(
                      color: isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isLight ? AppColors.borderLight : AppColors.borderDark,
                        width: 1.0,
                      ),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _showTingiFormDialog(),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.add_circle_outline_rounded,
                              color: subColor,
                              size: isShortLandscape ? 22 : 24,
                            ),
                            SizedBox(height: isShortLandscape ? 4 : 6),
                            Text(
                              tr ? '+ Tingi' : '+ Custom',
                              style: AppTheme.heading(
                                fontSize: isShortLandscape ? 11 : 12,
                                fontWeight: FontWeight.w700,
                                color: subColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                final item = displayItems[index];
                final qtyInCart = widget.cartQuantities[item.name] ?? 0;
                final isOut = item.isFromDb && (item.currentStock ?? 0) <= 0;
                final isLow = item.isFromDb && !isOut && (item.currentStock ?? 0) <= 5;

                return Container(
                  decoration: SoftDecorations.card(
                    context,
                    radius: 12,
                    color: isOut
                        ? (isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark)
                        : null,
                    borderColor: _isEditMode
                        ? AppColors.warning.withValues(alpha: 0.7)
                        : (qtyInCart > 0
                            ? accentColor.withValues(alpha: 0.7)
                            : null),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        if (_isEditMode) {
                          _showTingiFormDialog(existing: item);
                          return;
                        }
                        final qty = _selectedMultiplier;
                        _emitAdd(item, qty);
                        FeedbackHelper.triggerSuccessFeedback();
                        if (_selectedMultiplier != 1) {
                          setState(() => _selectedMultiplier = 1);
                        }
                      },
                      onLongPress: !_isEditMode && qtyInCart > 0 && widget.onDecrementTingi != null
                          ? () {
                              widget.onDecrementTingi!(item.name);
                              FeedbackHelper.triggerSuccessFeedback();
                            }
                          : null,
                      child: Stack(
                        children: [
                          Center(
                            child: Padding(
                              padding: EdgeInsets.all(_isCompactGrid ? 5 : (isShortLandscape ? 6 : 8)),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: _isCompactGrid ? 28 : 34,
                                    height: _isCompactGrid ? 28 : 34,
                                    decoration: BoxDecoration(
                                      color: isOut
                                          ? (isLight
                                              ? AppColors.alertLight
                                              : AppColors.alertDark.withValues(alpha: 0.14))
                                          : (isLight
                                              ? AppColors.surfaceMutedLight
                                              : AppColors.surfaceMutedDark),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: isLight
                                            ? AppColors.borderLight
                                            : AppColors.borderDark,
                                        width: 1.0,
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      _monogram(item.name),
                                      style: AppTheme.mono(
                                        fontSize: _isCompactGrid ? 10.5 : 12,
                                        fontWeight: FontWeight.w800,
                                        color: isOut
                                            ? (isLight ? AppColors.alert : AppColors.alertDark)
                                            : accentColor,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    item.name,
                                    style: AppTheme.body(
                                      fontWeight: FontWeight.w600,
                                      fontSize: _isCompactGrid ? 10.5 : (isShortLandscape ? 11 : 12),
                                      color: isOut ? subColor : null,
                                    ),
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '₱${item.price.toStringAsFixed(item.price % 1 == 0 ? 0 : 2)}',
                                    style: AppTheme.heading(
                                      color: accentColor,
                                      fontWeight: FontWeight.w800,
                                      fontSize: isShortLandscape ? 12 : 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (item.isFromDb && !_isEditMode && (isOut || isLow))
                            Positioned(
                              top: 6,
                              left: 6,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: isOut ? AppColors.alert : AppColors.warning,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          if (_isEditMode)
                            Positioned(
                              top: 5,
                              right: 5,
                              child: Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: AppColors.warning,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(
                                  Icons.edit_rounded,
                                  color: Colors.white,
                                  size: 11,
                                ),
                              ),
                            )
                          else if (qtyInCart > 0)
                            Positioned(
                              top: 6,
                              right: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'x$qtyInCart',
                                  style: AppTheme.heading(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }
}

class _TingiFormResult {
  final String name;
  final double price;
  final double? costPrice;
  final String emoji;
  final bool delete;

  const _TingiFormResult({
    required this.name,
    required this.price,
    required this.emoji,
    this.costPrice,
    this.delete = false,
  });
}

class _TingiFormDialog extends StatefulWidget {
  final bool isTaglish;
  final TingiItemData? existing;

  const _TingiFormDialog({
    required this.isTaglish,
    this.existing,
  });

  @override
  State<_TingiFormDialog> createState() => _TingiFormDialogState();
}

class _TingiFormDialogState extends State<_TingiFormDialog> {
  static const List<String> _emojis = [
    '🥚', '🧊', '☕', '🍬', '🍜', '🚬', '🍚',
    '🧴', '🧼', '🍞', '🥤', '🍪', '🧃', '📦',
  ];

  late final TextEditingController _nameCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _costCtrl;
  late String _selectedEmoji;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _priceCtrl = TextEditingController(
      text: ex != null ? ex.price.toStringAsFixed(ex.price % 1 == 0 ? 0 : 2) : '',
    );
    _costCtrl = TextEditingController(
      text: ex?.costPrice != null
          ? ex!.costPrice!.toStringAsFixed(ex.costPrice! % 1 == 0 ? 0 : 2)
          : '',
    );
    _selectedEmoji = ex?.emoji ?? '🥚';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _costCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final name = _nameCtrl.text.trim();
    final price = double.tryParse(_priceCtrl.text.trim()) ?? 0.0;
    if (name.isEmpty || price <= 0) return;
    final cost = double.tryParse(_costCtrl.text.trim());
    Navigator.of(context).pop(
      _TingiFormResult(
        name: name,
        price: price,
        costPrice: (cost != null && cost > 0) ? cost : null,
        emoji: _selectedEmoji,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.isTaglish;
    final isEditing = widget.existing != null;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Icon(
            isEditing ? Icons.edit_rounded : Icons.add_circle_outline_rounded,
            color: AppColors.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isEditing
                  ? (tr ? 'I-edit ang Tingi' : 'Edit Tingi Item')
                  : (tr ? 'Magdagdag ng Tingi' : 'Add Custom Tingi'),
              style: AppTheme.heading(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr ? 'Pumili ng Icon / Emoji:' : 'Select Emoji:',
              style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _emojis.map((e) {
                final isSelected = e == _selectedEmoji;
                return InkWell(
                  onTap: () => setState(() => _selectedEmoji = e),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primary.withValues(alpha: 0.15)
                          : Colors.grey.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected ? AppColors.primary : Colors.transparent,
                        width: 1.5,
                      ),
                    ),
                    child: Text(e, style: const TextStyle(fontSize: 20)),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: tr ? 'Pangalan ng Paninda *' : 'Item Name *',
                hintText: tr ? 'hal. Pandesal / Fishball' : 'e.g. Bread / Candy',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _priceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: tr ? 'Presyo (₱) *' : 'Sell Price (₱) *',
                      prefixText: '₱ ',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _costCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: tr ? 'Puhunan (Opt)' : 'Cost (Opt)',
                      prefixText: '₱ ',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        if (widget.existing?.isFromDb == true)
          TextButton(
            onPressed: () => Navigator.of(context).pop(
              _TingiFormResult(
                name: widget.existing!.name,
                price: widget.existing!.price,
                emoji: _selectedEmoji,
                delete: true,
              ),
            ),
            child: Text(
              tr ? 'Burahin' : 'Delete',
              style: const TextStyle(color: AppColors.alert),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr ? 'Kanselahin' : 'Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
          onPressed: _save,
          child: Text(tr ? 'I-save' : 'Save'),
        ),
      ],
    );
  }
}
