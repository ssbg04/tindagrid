import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/catalog/catalog_client.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/app_database.dart';
import '../../core/localization/language_provider.dart';
import '../../core/sync/companion_scanner_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/frost_surface.dart';
import '../../core/theme/responsive_layout.dart';
import '../../core/utils/barcode_keyboard_listener.dart';
import '../../core/utils/feedback_helper.dart';
import '../../core/widgets/tinda_ui.dart';
import '../assistant/assistant_drawer.dart';
import '../inventory/quick_add_product_dialog.dart';
import '../reports/reports_screen.dart';
import '../settings/store_profile_provider.dart';
import 'cart_item.dart';
import 'checkout_modal.dart';
import 'companion_scanner_dialog.dart';
import 'scanner_screen.dart';
import 'tingi_visual_grid.dart';
import 'webcam_scanner_dialog.dart';

class PosDashboardScreen extends ConsumerStatefulWidget {
  final bool isEmbeddedInNav;

  const PosDashboardScreen({super.key, this.isEmbeddedInNav = false});

  @override
  ConsumerState<PosDashboardScreen> createState() => _PosDashboardScreenState();
}

class _PosDashboardScreenState extends ConsumerState<PosDashboardScreen> {
  final List<CartItem> _cart = [];
  final List<({DateTime heldAt, List<CartItem> items})> _heldCarts = [];
  bool _hideProfit = false;
  bool _isMobileCartExpanded = false;
  int _catalogTabIndex = 0; // 0 = Quick Tingi, 1 = All Items
  String _catalogCategory = 'All';
  int _catalogPage = 0;
  static const int _catalogPageSize = 20;

  late final BarcodeKeyboardListener _hardwareKeyboardListener;
  final CompanionScannerService _companionService = CompanionScannerService();
  final CatalogClient _catalogClient = CatalogClient();

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  Timer? _searchDebounce;
  List<Product> _predictiveSearchResults = [];
  ({String name, double price})? _matchedPlu;

  late final Stream<List<Sale>> _todaySalesStream;
  late final Stream<List<Product>> _topSellingStream;
  late final Stream<List<Product>> _allProductsStream;

  static const Map<String, ({String name, double price})> _pluShortcuts = {
    '01': (name: 'Itlog (Fresh Egg)', price: 10.0),
    '02': (name: 'Yelo (Tube Ice)', price: 5.0),
    '03': (name: 'Kopiko 78 / Black 3in1', price: 14.0),
    '04': (name: 'Lucky Me Pancit Canton', price: 18.0),
    '05': (name: 'Bear Brand Fortified 33g', price: 15.0),
    '06': (name: 'Datu Puti Vinegar Sachet', price: 6.0),
    '07': (name: 'Silver Swan Soy Sauce', price: 6.0),
    '08': (name: 'Alaska Evaporada 250ml', price: 32.0),
    '09': (name: 'Lucky Me Beef / Chicken', price: 16.0),
    '10': (name: 'Marlboro Red (1 stick)', price: 10.0),
  };

  @override
  void initState() {
    super.initState();
    final db = ref.read(databaseProvider);
    _todaySalesStream = db.watchTodaySales();
    _topSellingStream = db.watchTopSellingProducts(limit: 12);
    _allProductsStream = db.watchAllProducts();

    _hardwareKeyboardListener = BarcodeKeyboardListener(
      shouldIgnore: () => !mounted || !(ModalRoute.of(context)?.isCurrent ?? true),
      onBarcodeScanned: (barcode) {
        final tr = AppStrings(ref.read(languageProvider));
        _handleBarcodeDetected(barcode, tr);
      },
    );
    _hardwareKeyboardListener.start();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _hardwareKeyboardListener.stop();
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchController.text.trim();

    // Instant O(1) PLU shortcut check (zero debounce so 2-digit PLU + Enter is immediate)
    final matchedPlu = query.length == 2 ? _pluShortcuts[query] : null;
    if (matchedPlu != _matchedPlu && mounted) {
      setState(() => _matchedPlu = matchedPlu);
    }

    _searchDebounce?.cancel();
    if (query.isEmpty) {
      if ((_predictiveSearchResults.isNotEmpty || _catalogPage != 0) && mounted) {
        setState(() {
          _predictiveSearchResults = [];
          _catalogPage = 0;
        });
      }
      return;
    }

    _searchDebounce = Timer(const Duration(milliseconds: 150), () async {
      if (!mounted) return;
      final latestQuery = _searchController.text.trim();
      if (_catalogPage != 0) {
        setState(() => _catalogPage = 0);
      }
      if (latestQuery.length >= 2) {
        final db = ref.read(databaseProvider);
        final results = await db.searchProducts(latestQuery);
        if (mounted && _searchController.text.trim() == latestQuery) {
          setState(() => _predictiveSearchResults = results);
        }
      } else if (_predictiveSearchResults.isNotEmpty) {
        setState(() => _predictiveSearchResults = []);
      }
    });
  }

  double get _totalPrice => _cart.fold(0.0, (sum, item) => sum + item.subtotal);

  double get _totalProfit => _cart.fold(0.0, (sum, item) => sum + item.profit);

  int get _totalItems => _cart.fold(0, (sum, item) => sum + item.quantity);

  Map<String, int> get _cartQuantityMap => {
        for (final item in _cart) item.name: item.quantity,
      };

  void _showPosToast(
    String message, {
    Color? backgroundColor,
    SnackBarAction? action,
    Duration duration = kTindaToastDuration,
  }) {
    if (!mounted) return;
    TindaToastType type = TindaToastType.info;
    if (backgroundColor == AppColors.success || backgroundColor == Colors.green) {
      type = TindaToastType.success;
    } else if (backgroundColor == AppColors.warning || backgroundColor == Colors.orange) {
      type = TindaToastType.warning;
    } else if (backgroundColor == AppColors.alert ||
        backgroundColor == Colors.red ||
        backgroundColor == Colors.redAccent) {
      type = TindaToastType.error;
    }
    showTindaToast(
      context,
      message,
      type: type,
      actionLabel: action?.label,
      onAction: action?.onPressed,
      duration: duration,
    );
  }

  void _decrementTingiItem(String name) {
    final index = _cart.indexWhere((item) => item.name == name);
    if (index < 0) return;
    setState(() {
      if (_cart[index].quantity > 1) {
        _cart[index].quantity -= 1;
      } else {
        _cart.removeAt(index);
        if (_cart.isEmpty) _isMobileCartExpanded = false;
      }
    });
  }

  void _holdCurrentCart(AppStrings tr) {
    if (_cart.isEmpty) return;
    if (_heldCarts.length >= 3) {
      _showPosToast(
        tr.isTaglish
            ? 'Hanggang 3 held carts lang. I-resume muna ang isa.'
            : 'Max 3 held carts. Resume or clear one first.',
        backgroundColor: AppColors.warning,
      );
      return;
    }

    final snapshot = _cart
        .map(
          (i) => CartItem(
            productId: i.productId,
            name: i.name,
            price: i.price,
            costPrice: i.costPrice,
            quantity: i.quantity,
          ),
        )
        .toList();

    setState(() {
      _heldCarts.insert(0, (heldAt: DateTime.now(), items: snapshot));
      _cart.clear();
      _isMobileCartExpanded = false;
    });
    _showPosToast(
      tr.isTaglish
          ? 'Na-hold ang order (${snapshot.length} items).'
          : 'Order parked (${snapshot.length} items).',
      backgroundColor: AppColors.primary,
    );
  }

  Future<void> _showHeldCartsSheet(AppStrings tr) async {
    if (_heldCarts.isEmpty) return;
    await showTindaAdaptiveModal<void>(
      context,
      maxWidth: 500,
      builder: (ctx, isDialog) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final isLight = Theme.of(ctx).brightness == Brightness.light;
          final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    tr.isTaglish
                        ? 'Mga Naka-Hold (${_heldCarts.length})'
                        : 'Held Orders (${_heldCarts.length})',
                    style: AppTheme.heading(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...List.generate(_heldCarts.length, (idx) {
                final held = _heldCarts[idx];
                final count = held.items.fold<int>(0, (s, e) => s + e.quantity);
                final sum = held.items.fold<double>(0.0, (s, e) => s + e.subtotal);
                final hh = held.heldAt.hour.toString().padLeft(2, '0');
                final mm = held.heldAt.minute.toString().padLeft(2, '0');
                final preview = held.items.take(2).map((e) => e.name).join(', ');

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$count items • ₱${sum.toStringAsFixed(2)}',
                              style: AppTheme.heading(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                            Text(
                              '$hh:$mm • $preview${held.items.length > 2 ? '…' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.body(fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline_rounded,
                            color: AppColors.alert, size: 20),
                        onPressed: () {
                          setState(() => _heldCarts.removeAt(idx));
                          setSheetState(() {});
                          if (_heldCarts.isEmpty) Navigator.of(ctx).pop();
                        },
                      ),
                      FilledButton.tonal(
                        onPressed: () {
                          setState(() {
                            final restored = _heldCarts.removeAt(idx);
                            if (_cart.isNotEmpty && _heldCarts.length < 3) {
                              _heldCarts.add((
                                heldAt: DateTime.now(),
                                items: List<CartItem>.from(_cart),
                              ));
                            }
                            _cart
                              ..clear()
                              ..addAll(restored.items);
                            _isMobileCartExpanded = true;
                          });
                          Navigator.of(ctx).pop();
                        },
                        child: Text(tr.isTaglish ? 'I-resume' : 'Resume'),
                      ),
                    ],
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showQuickMiscItemDialog(AppStrings tr) async {
    final result = await showDialog<({String name, double price})>(
      context: context,
      builder: (_) => _QuickMiscItemDialog(isTaglish: tr.isTaglish),
    );
    if (result != null && mounted) {
      _addTingiItem(result.name, result.price, 1);
      FeedbackHelper.triggerSuccessFeedback();
      _showPosToast(
        '+1 ${result.name} • ₱${result.price.toStringAsFixed(2)}',
        backgroundColor: AppColors.success,
      );
    }
  }

  Future<void> _showTodayReceiptsSheet(List<Sale> sales, AppStrings tr) async {
    final db = ref.read(databaseProvider);
    final profile = ref.read(storeProfileProvider);
    final mutableSales = List<Sale>.from(sales);
    String methodFilter = 'ALL';

    await showTindaAdaptiveModal<void>(
      context,
      maxWidth: 540,
      builder: (ctx, isDialog) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final isLight = Theme.of(ctx).brightness == Brightness.light;
          final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
          final visibleSales = methodFilter == 'ALL'
              ? mutableSales
              : mutableSales.where((s) => s.paymentMethod == methodFilter).toList();
          final totalRev = visibleSales.fold<double>(0.0, (s, e) => s + e.totalAmount);
          final totalProf = visibleSales.fold<double>(0.0, (s, e) => s + e.totalProfit);

          Widget filterPill(String key, String label) {
            final selected = methodFilter == key;
            return ChoiceChip(
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              label: Text(
                label,
                style: AppTheme.body(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? (isLight ? Colors.white : const Color(0xFF09090B))
                      : (isLight ? AppColors.textSecondaryLight : AppColors.textPrimaryDark),
                ),
              ),
              selected: selected,
              onSelected: (_) => setSheetState(() => methodFilter = key),
            );
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr.isTaglish
                            ? 'Mga Resibo Ngayon (${visibleSales.length})'
                            : "Today's Receipts (${visibleSales.length})",
                        style: AppTheme.heading(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '₱${totalRev.toStringAsFixed(2)} • ${tr.isTaglish ? 'Tubo' : 'Profit'}: ₱${totalProf.toStringAsFixed(2)}',
                        style: AppTheme.body(fontSize: 12),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const StoreReportsScreen(),
                            ),
                          );
                        },
                        icon: const Icon(Icons.bar_chart_rounded, size: 15),
                        label: Text(
                          tr.isTaglish ? 'Ulat' : 'Reports',
                          style: AppTheme.body(fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    filterPill('ALL', tr.isTaglish ? 'Lahat' : 'All'),
                    const SizedBox(width: 6),
                    filterPill('CASH', 'Cash'),
                    const SizedBox(width: 6),
                    filterPill('GCASH', 'E-Wallet'),
                    const SizedBox(width: 6),
                    filterPill('UTANG', 'Utang'),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Divider(color: borderColor, height: 1),
              const SizedBox(height: 8),
              if (visibleSales.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    tr.isTaglish ? 'Wala pang benta sa filter na ito.' : 'No matching sales today.',
                    textAlign: TextAlign.center,
                    style: AppTheme.body(fontSize: 13),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.52,
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: visibleSales.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final sale = visibleSales[idx];
                      final hh = sale.createdAt.hour.toString().padLeft(2, '0');
                      final mm = sale.createdAt.minute.toString().padLeft(2, '0');
                      final methodLabel =
                          sale.paymentMethod == 'GCASH' ? 'E-WALLET' : sale.paymentMethod;
                      final badgeColor = sale.paymentMethod == 'GCASH'
                          ? AppColors.gcash
                          : (sale.paymentMethod == 'UTANG'
                              ? Colors.deepOrange
                              : AppColors.success);

                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: borderColor),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: badgeColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                methodLabel,
                                style: AppTheme.heading(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: badgeColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '₱${sale.totalAmount.toStringAsFixed(2)}',
                                    style: AppTheme.heading(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: isLight ? AppColors.primary : AppColors.primaryDark,
                                    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                                  ),
                                  Text(
                                    '$hh:$mm • ${tr.isTaglish ? 'Tubo' : 'Profit'}: ₱${sale.totalProfit.toStringAsFixed(2)}',
                                    style: AppTheme.body(fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: tr.isTaglish ? 'Kopyahin' : 'Copy Receipt',
                              icon: const Icon(Icons.copy_rounded, size: 18),
                              onPressed: () {
                                final footer = profile.receiptFooter.isNotEmpty
                                    ? '\n${profile.receiptFooter}'
                                    : '';
                                final text =
                                    '${profile.storeName} ($hh:$mm)\n$methodLabel • Total: ₱${sale.totalAmount.toStringAsFixed(2)}$footer';
                                Clipboard.setData(ClipboardData(text: text));
                                _showPosToast(
                                  tr.isTaglish ? 'Nakopya ang resibo!' : 'Receipt copied!',
                                  backgroundColor: AppColors.primary,
                                );
                              },
                            ),
                            IconButton(
                              tooltip: tr.isTaglish ? 'I-void / Refund' : 'Void / Refund',
                              icon: const Icon(Icons.undo_rounded, size: 18, color: AppColors.alert),
                              onPressed: () async {
                                final confirm = await showDialog<bool>(
                                  context: ctx,
                                  builder: (dCtx) => AlertDialog(
                                    title: Text(
                                      tr.isTaglish ? 'I-void ang Benta?' : 'Void & Refund Sale?',
                                      style: AppTheme.heading(fontWeight: FontWeight.w700),
                                    ),
                                    content: Text(
                                      tr.isTaglish
                                          ? 'Babalik ang stock ng mga biniling paninda at mabubura ang ₱${sale.totalAmount.toStringAsFixed(2)} sa benta ngayon.'
                                          : 'Stock for sold items will be restored and ₱${sale.totalAmount.toStringAsFixed(2)} removed from today\'s sales.',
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
                                        child: Text(tr.isTaglish ? 'I-void' : 'Void Sale'),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm != true) return;
                                await db.voidSale(sale.id);
                                setSheetState(() => mutableSales.removeWhere((s) => s.id == sale.id));
                                _showPosToast(
                                  tr.isTaglish
                                      ? 'Na-void ang benta at naibalik ang stock.'
                                      : 'Sale voided & stock restored.',
                                  backgroundColor: AppColors.alert,
                                );
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  bool _addTingiItem(
    String name,
    double price,
    int qty, {
    String? productId,
    double? costPrice,
    double? availableStock,
  }) {
    final index = _cart.indexWhere(
      (item) => (productId != null && item.productId == productId) || item.name == name,
    );
    final existingQty = index >= 0 ? _cart[index].quantity : 0;
    int qtyToAdd = qty;

    if (availableStock != null) {
      if (availableStock <= 0) {
        FeedbackHelper.triggerFailureFeedback();
        _showPosToast(
          'Out of stock: $name',
          backgroundColor: AppColors.alert,
        );
        return false;
      }

      final remaining = (availableStock - existingQty).floor();
      if (remaining <= 0) {
        FeedbackHelper.triggerFailureFeedback();
        _showPosToast(
          'Only ${availableStock.toInt()} left in stock: $name',
          backgroundColor: AppColors.warning,
        );
        return false;
      }

      if (qtyToAdd > remaining) {
        qtyToAdd = remaining;
        _showPosToast(
          'Capped at ${availableStock.toInt()} left in stock: $name',
          backgroundColor: AppColors.warning,
        );
      } else {
        final afterAddLeft = availableStock - (existingQty + qtyToAdd);
        if (afterAddLeft > 0 && afterAddLeft <= 5) {
          _showPosToast(
            'Low stock: ${afterAddLeft.toInt()} left ($name)',
            backgroundColor: AppColors.warning,
          );
        }
      }
    }

    setState(() {
      if (index >= 0) {
        _cart[index].quantity += qtyToAdd;
      } else {
        _cart.add(
          CartItem(
            productId: productId,
            name: name,
            price: price,
            costPrice: costPrice ?? (price * 0.8),
            maxStock: availableStock,
            quantity: qtyToAdd,
          ),
        );
      }
    });
    return true;
  }

  void _clearCartWithUndo(AppStrings tr) {
    if (_cart.isEmpty) return;
    final backup = _cart
        .map(
          (i) => CartItem(
            productId: i.productId,
            name: i.name,
            price: i.price,
            costPrice: i.costPrice,
            quantity: i.quantity,
          ),
        )
        .toList();

    setState(() {
      _cart.clear();
      _isMobileCartExpanded = false;
    });
    _showPosToast(
      tr.isTaglish ? 'Na-clear ang kart.' : 'Cart cleared.',
      duration: const Duration(milliseconds: 2400),
      action: SnackBarAction(
        label: tr.isTaglish ? 'Ibalik' : 'Undo',
        onPressed: () {
          if (mounted) {
            setState(() {
              _cart
                ..clear()
                ..addAll(backup);
            });
          }
        },
      ),
    );
  }

  Future<String?> _handleBarcodeDetected(
    String scannedCode,
    AppStrings tr, {
    bool showSnackBar = true,
  }) async {
    final db = ref.read(databaseProvider);
    final product = await db.getProductByBarcode(scannedCode);

    if (product != null) {
      final added = _addTingiItem(
        product.name,
        product.sellingPrice,
        1,
        productId: product.id,
        costPrice: product.costPrice,
        availableStock: product.currentStock,
      );
      if (!added) {
        return tr.isTaglish
            ? 'Ubos na: ${product.name}'
            : 'Out of stock: ${product.name}';
      }
      await FeedbackHelper.triggerSuccessFeedback();
      final label = '+1 ${product.name} • ₱${product.sellingPrice.toStringAsFixed(2)}';
      if (mounted && showSnackBar) {
        _showPosToast(
          tr.isTaglish
              ? 'Naidagdag sa Kart: ${product.name} (₱${product.sellingPrice.toStringAsFixed(2)})'
              : 'Added to Cart: ${product.name} (₱${product.sellingPrice.toStringAsFixed(2)})',
          backgroundColor: AppColors.success,
        );
      }
      return label;
    } else {
      await FeedbackHelper.triggerFailureFeedback();
      final catalogMatch = await _catalogClient.lookupBarcode(scannedCode);

      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (_) => QuickAddProductDialog(
            barcode: scannedCode,
            initialMatch: catalogMatch,
            isTaglish: tr.isTaglish,
            onProductSaved: (newProduct) {
              _addTingiItem(
                newProduct.name,
                newProduct.sellingPrice,
                1,
                productId: newProduct.id,
                costPrice: newProduct.costPrice,
              );
              if (mounted && showSnackBar) {
                _showPosToast(
                  tr.isTaglish
                      ? 'Narehistro at naidagdag sa Kart: ${newProduct.name}'
                      : 'Registered & added to Cart: ${newProduct.name}',
                  backgroundColor: AppColors.success,
                  duration: const Duration(milliseconds: 2000),
                );
              }
            },
          ),
        );
      }
      return tr.isTaglish ? 'Bagong barcode: $scannedCode' : 'New barcode: $scannedCode';
    }
  }

  Future<void> _openScanner(AppStrings tr) async {
    if (kIsWeb) {
      _openWebcamScanner(tr);
      return;
    }

    final scannedCode = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => BarcodeScannerScreen(
          initialContinuousMode: true,
          onBarcodeScanned: (code) => _handleBarcodeDetected(code, tr, showSnackBar: false),
        ),
      ),
    );

    if (scannedCode != null && mounted) {
      await _handleBarcodeDetected(scannedCode, tr);
    }
  }

  void _openCompanionScanner(AppStrings tr) {
    showDialog(
      context: context,
      builder: (_) => CompanionScannerDialog(
        service: _companionService,
        isTaglish: tr.isTaglish,
        onBarcodeReceived: (code) => _handleBarcodeDetected(code, tr),
      ),
    );
  }

  void _openWebcamScanner(AppStrings tr) {
    showDialog(
      context: context,
      builder: (_) => WebcamScannerDialog(
        isTaglish: tr.isTaglish,
        onBarcodeScanned: (code) => _handleBarcodeDetected(code, tr),
        onOpenCompanionMode: () => _openCompanionScanner(tr),
      ),
    );
  }

  void _showCheckoutDialog(AppStrings tr) {
    showPosCheckoutModal(
      context: context,
      db: ref.read(databaseProvider),
      tr: tr,
      cart: _cart,
      totalPrice: _totalPrice,
      totalProfit: _totalProfit,
      onCompleted: () {
        if (mounted) {
          setState(() {
            _cart.clear();
            _isMobileCartExpanded = false;
          });
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.watch(stringsProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final screenWidth = MediaQuery.of(context).size.width;
    final hasRail = widget.isEmbeddedInNav && ResponsiveLayout.useNavigationRail(context);
    final subTextColor =
        isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.f2): () {
          _searchFocusNode.requestFocus();
        },
        const SingleActivator(LogicalKeyboardKey.f4): () {
          if (_cart.isNotEmpty) {
            setState(() => _isMobileCartExpanded = false);
            _showCheckoutDialog(tr);
          }
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_searchController.text.isNotEmpty) {
            _searchController.clear();
          } else if (_isMobileCartExpanded) {
            setState(() => _isMobileCartExpanded = false);
          }
        },
      },
      child: Scaffold(
        appBar: FrostAppBar(
          titleSpacing: hasRail ? 16 : 0,
          leadingWidth: hasRail ? 0 : 36,
          leading: hasRail
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.storefront_rounded,
                    color: isLight ? AppColors.primary : AppColors.primaryDark,
                    size: 21,
                  ),
                ),
          title: Text(
            hasRail ? (tr.isTaglish ? 'Kahera (POS)' : 'Point of Sale') : tr.appName,
            style: AppTheme.heading(
              fontWeight: FontWeight.w800,
              fontSize: 18,
              letterSpacing: -0.3,
            ),
          ),
          actions: [
            if (screenWidth >= 1024) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderColor, width: 0.8),
                ),
                child: Text(
                  'F2 Search  •  F4 Pay  •  Esc Clear',
                  style: AppTheme.mono(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: subTextColor,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            IconButton(
              icon: Icon(
                Icons.bar_chart_rounded,
                color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark,
                size: 20,
              ),
              tooltip: tr.isTaglish ? 'Ulat ng Tindahan' : 'Store Overview & Reports',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const StoreReportsScreen(),
                ),
              ),
            ),
            IconButton(
              icon: Icon(
                Icons.add_shopping_cart_rounded,
                color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark,
                size: 19,
              ),
              tooltip: tr.isTaglish ? 'Custom na Presyo (+ ₱)' : 'Quick Misc Price (+ ₱)',
              onPressed: () => _showQuickMiscItemDialog(tr),
            ),
            IconButton(
              icon: Icon(
                Icons.qr_code_scanner_rounded,
                color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark,
                size: 20,
              ),
              tooltip: 'Camera / Webcam Scanner',
              onPressed: () => _openScanner(tr),
            ),
            IconButton(
              icon: Icon(
                Icons.smartphone_rounded,
                color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark,
                size: 19,
              ),
              tooltip: tr.isTaglish ? 'I-pair ang Smartphone' : 'Pair Smartphone Scanner',
              onPressed: () => _openCompanionScanner(tr),
            ),
            const SizedBox(width: 2),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => AssistantDrawer.show(context),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      color: isLight ? AppColors.primary : AppColors.primaryDark,
                      size: 14,
                    ),
                    if (screenWidth >= 440) ...[
                      const SizedBox(width: 4),
                      Text(
                        'AI Bot',
                        style: AppTheme.body(
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                          color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
        ),
        body: ResponsiveLayout(
          mobile: _buildMobileLayout(tr, borderColor),
          desktop: _buildDesktopLayout(tr, borderColor),
        ),
        bottomNavigationBar: ResponsiveLayout.showTwoPaneStation(context)
            ? null
            : _buildMobileCartBottomBar(tr, borderColor),
      ),
    );
  }

  Widget _buildTodaySummaryStrip(AppStrings tr, Color borderColor) {
    final isLight = Theme.of(context).brightness == Brightness.light;

    return StreamBuilder<List<Sale>>(
      stream: _todaySalesStream,
      builder: (context, snapshot) {
        final todaySales = snapshot.data ?? const <Sale>[];
        final revenue = todaySales.fold<double>(0.0, (s, e) => s + e.totalAmount);
        final profit = todaySales.fold<double>(0.0, (s, e) => s + e.totalProfit);
        final txCount = todaySales.length;

        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _showTodayReceiptsSheet(todaySales, tr),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isLight ? AppColors.surfaceLight : AppColors.surfaceDark,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor, width: 0.8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr.isTaglish ? 'Benta Ngayon ($txCount)' : "Today's Sales ($txCount)",
                        style: AppTheme.body(
                          fontSize: 11,
                          color: isLight
                              ? AppColors.textSecondaryLight
                              : AppColors.textSecondaryDark,
                        ),
                      ),
                      Text(
                        '₱${revenue.toStringAsFixed(2)}',
                        style: AppTheme.heading(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: isLight ? AppColors.primary : AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(width: 1, height: 28, color: borderColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr.isTaglish ? 'Tinatayang Tubo' : 'Est. Profit',
                        style: AppTheme.body(
                          fontSize: 11,
                          color: isLight
                              ? AppColors.textSecondaryLight
                              : AppColors.textSecondaryDark,
                        ),
                      ),
                      Text(
                        _hideProfit ? '₱ ••••' : '₱${profit.toStringAsFixed(2)}',
                        style: AppTheme.heading(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.success,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_heldCarts.isNotEmpty) ...[
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _showHeldCartsSheet(tr),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.warningLight,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
                      ),
                      child: Text(
                        'Held (${_heldCarts.length})',
                        style: AppTheme.heading(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.warning,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: _hideProfit
                      ? (tr.isTaglish ? 'Ipakita ang tubo' : 'Show profit')
                      : (tr.isTaglish ? 'Itago ang tubo' : 'Hide profit'),
                  icon: Icon(
                    _hideProfit ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                    size: 17,
                    color: isLight ? Colors.grey.shade600 : AppColors.textSecondaryDark,
                  ),
                  onPressed: () => setState(() => _hideProfit = !_hideProfit),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMobileLayout(AppStrings tr, Color borderColor) {
    return Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTodaySummaryStrip(tr, borderColor),
              const SizedBox(height: 12),
              _buildSearchBar(tr),
              if (_matchedPlu != null || _predictiveSearchResults.isNotEmpty) ...[
                const SizedBox(height: 8),
                _buildPredictiveSuggestions(tr),
              ],
              const SizedBox(height: 14),
              _buildCatalogSwitcher(tr, borderColor),
              SizedBox(height: _cart.isEmpty ? 16 : 24),
            ],
          ),
        ),
        if (_isMobileCartExpanded && _cart.isNotEmpty)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _isMobileCartExpanded = false),
              child: ColoredBox(color: Colors.black.withAlpha(75)),
            ),
          ),
      ],
    );
  }

  Widget _buildDesktopLayout(AppStrings tr, Color borderColor) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final subTextColor =
        isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isShort = constraints.maxHeight < 520;
        final cartWidth = (constraints.maxWidth * 0.34).clamp(280.0, 400.0);
        final leftPaneWidth = constraints.maxWidth - cartWidth;
        final pairTopRow = leftPaneWidth >= 740 && !isShort;
        final contentPadding = isShort ? 12.0 : 20.0;
        final cartPadding = isShort ? 12.0 : 18.0;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(contentPadding),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (pairTopRow)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(flex: 6, child: _buildSearchBar(tr)),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 4,
                                child: _buildTodaySummaryStrip(tr, borderColor),
                              ),
                            ],
                          )
                        else ...[
                          _buildTodaySummaryStrip(tr, borderColor),
                          SizedBox(height: isShort ? 10 : 14),
                          _buildSearchBar(tr),
                        ],
                        if (_matchedPlu != null || _predictiveSearchResults.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          _buildPredictiveSuggestions(tr),
                        ],
                        SizedBox(height: isShort ? 10 : 16),
                        _buildCatalogSwitcher(tr, borderColor),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Container(
              width: cartWidth,
              decoration: BoxDecoration(
                color: isLight ? AppColors.surfaceLight : AppColors.surfaceDark,
                border: Border(left: BorderSide(color: borderColor, width: 1.0)),
              ),
              padding: EdgeInsets.all(cartPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          tr.liveTicketTitle,
                          style: AppTheme.heading(
                            fontSize: isShort ? 14 : 16,
                            fontWeight: FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (_cart.isNotEmpty) ...[
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => _holdCurrentCart(tr),
                          child: Text(
                            'Hold',
                            style: AppTheme.body(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.warning,
                            ),
                          ),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => _clearCartWithUndo(tr),
                          child: Text(
                            'Clear',
                            style: AppTheme.body(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.alert,
                            ),
                          ),
                        ),
                      ] else
                        Text(
                          '$_totalItems ${tr.itemsCountLabel}',
                          style: AppTheme.body(
                            fontSize: isShort ? 12 : 13,
                            fontWeight: FontWeight.w500,
                            color: subTextColor,
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: isShort ? 8 : 12),
                  Divider(color: borderColor, height: 1),
                  SizedBox(height: isShort ? 8 : 12),
                  Expanded(child: _buildCartItemsList(tr, true)),
                  SizedBox(height: isShort ? 8 : 12),
                  Divider(color: borderColor, height: 1),
                  SizedBox(height: isShort ? 8 : 12),
                  if (!isShort) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          tr.isTaglish ? 'Bilang ng Items' : 'Items',
                          style: AppTheme.body(fontSize: 12, color: subTextColor),
                        ),
                        Text(
                          '$_totalItems',
                          style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          tr.isTaglish ? 'Tinatayang Tubo' : 'Est. Profit',
                          style: AppTheme.body(fontSize: 12, color: subTextColor),
                        ),
                        Text(
                          _hideProfit ? '₱ ••••' : '₱${_totalProfit.toStringAsFixed(2)}',
                          style: AppTheme.body(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.success,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${tr.totalLabel}:',
                        style: AppTheme.body(
                          fontSize: isShort ? 13 : 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Flexible(
                        child: Text(
                          '₱ ${_totalPrice.toStringAsFixed(2)}',
                          style: AppTheme.heading(
                            color: isLight ? AppColors.primary : AppColors.primaryDark,
                            fontWeight: FontWeight.w800,
                            fontSize: isShort ? 20 : 24,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: isShort ? 10 : 14),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.symmetric(vertical: isShort ? 10 : 14),
                    ),
                    onPressed: _cart.isEmpty ? null : () => _showCheckoutDialog(tr),
                    icon: const Icon(Icons.point_of_sale_rounded, size: 20),
                    label: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          tr.checkoutButton,
                          style: AppTheme.heading(
                            fontSize: isShort ? 13 : 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (MediaQuery.of(context).size.width >= 1024) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: (isLight ? Colors.white : const Color(0xFF09090B))
                                  .withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              'F4',
                              style: AppTheme.mono(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: isLight ? Colors.white : const Color(0xFF09090B),
                              ),
                            ),
                          ),
                        ],
                      ],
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

  Widget _buildCatalogSwitcher(AppStrings tr, Color borderColor) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final subTextColor =
        isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
    final activeAccent = isLight ? AppColors.primary : AppColors.primaryDark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 0.8),
          ),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _catalogTabIndex = 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    decoration: BoxDecoration(
                      color: _catalogTabIndex == 0
                          ? (isLight ? AppColors.surfaceLight : AppColors.surfaceDark)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.grid_view_rounded,
                          size: 14,
                          color: _catalogTabIndex == 0 ? activeAccent : subTextColor,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            tr.isTaglish ? 'Tingi' : 'Quick Tingi',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.heading(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _catalogTabIndex == 0 ? activeAccent : subTextColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _catalogTabIndex = 1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    decoration: BoxDecoration(
                      color: _catalogTabIndex == 1
                          ? (isLight ? AppColors.surfaceLight : AppColors.surfaceDark)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 14,
                          color: _catalogTabIndex == 1 ? activeAccent : subTextColor,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            tr.isTaglish ? 'Lahat' : 'All Items',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.heading(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _catalogTabIndex == 1 ? activeAccent : subTextColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _catalogTabIndex = 2),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    decoration: BoxDecoration(
                      color: _catalogTabIndex == 2
                          ? (isLight ? AppColors.surfaceLight : AppColors.surfaceDark)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.local_fire_department_outlined,
                          size: 14,
                          color: _catalogTabIndex == 2 ? activeAccent : subTextColor,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            tr.isTaglish ? 'Mabenta' : 'Top',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.heading(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _catalogTabIndex == 2 ? activeAccent : subTextColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_catalogTabIndex == 0)
          TingiVisualGrid(
            isTaglish: tr.isTaglish,
            cartQuantities: _cartQuantityMap,
            onAddTingi: (name, price, qty) => _addTingiItem(name, price, qty),
            onAddTingiItem: (name, price, qty, {productId, costPrice, availableStock}) =>
                _addTingiItem(
              name,
              price,
              qty,
              productId: productId,
              costPrice: costPrice,
              availableStock: availableStock,
            ),
            onDecrementTingi: _decrementTingiItem,
          )
        else if (_catalogTabIndex == 1)
          _buildPaginatedInventoryCatalog(tr, borderColor)
        else
          _buildTopSellersCatalog(tr, borderColor),
      ],
    );
  }

  Widget _buildTopSellersCatalog(AppStrings tr, Color borderColor) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final subTextColor =
        isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;

    return StreamBuilder<List<Product>>(
      stream: _topSellingStream,
      builder: (context, snapshot) {
        final topProducts = snapshot.data ?? const <Product>[];
        if (topProducts.isEmpty) {
          return Container(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            decoration: SoftDecorations.card(context, radius: 14),
            child: Column(
              children: [
                Icon(Icons.local_fire_department_outlined, size: 32, color: subTextColor),
                const SizedBox(height: 8),
                Text(
                  tr.isTaglish
                      ? 'Wala pang top sellers. Magbenta muna sa POS.'
                      : 'No top sellers yet. Complete a few sales first.',
                  style: AppTheme.body(fontSize: 13, color: subTextColor),
                ),
              ],
            ),
          );
        }

        return TindaGroupedList(
          itemCount: topProducts.length,
          itemBuilder: (context, idx) {
            final p = topProducts[idx];
            final inCart = _cartQuantityMap[p.id] ?? _cartQuantityMap[p.name] ?? 0;
            final isOut = p.currentStock <= 0;
            final isLow = !isOut && p.currentStock <= 5;
            final stockText = p.currentStock % 1 == 0
                ? '${p.currentStock.toInt()} ${p.unit}'
                : '${p.currentStock.toStringAsFixed(1)} ${p.unit}';

            return Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  final added = _addTingiItem(
                    p.name,
                    p.sellingPrice,
                    1,
                    productId: p.id,
                    costPrice: p.costPrice,
                    availableStock: p.currentStock,
                  );
                  if (added) {
                    FeedbackHelper.triggerSuccessFeedback();
                  }
                },
                onLongPress: inCart > 0 ? () => _decrementTingiItem(p.name) : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: (isLight ? AppColors.primary : AppColors.primaryDark)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '#${idx + 1}',
                          style: AppTheme.heading(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: isLight ? AppColors.primary : AppColors.primaryDark,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    p.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.heading(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: isOut ? subTextColor : null,
                                    ),
                                  ),
                                ),
                                if (inCart > 0) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: isLight ? AppColors.primary : AppColors.primaryDark,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      'x$inCart',
                                      style: AppTheme.heading(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: isLight ? Colors.white : const Color(0xFF09090B),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${p.category} • ${isOut ? 'Out of stock' : stockText}',
                              style: AppTheme.body(
                                fontSize: 11,
                                color: isOut
                                    ? AppColors.alert
                                    : (isLow ? AppColors.warning : subTextColor),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '₱${p.sellingPrice.toStringAsFixed(2)}',
                        style: AppTheme.heading(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: isOut
                              ? subTextColor
                              : (isLight ? AppColors.primary : AppColors.primaryDark),
                        ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPaginatedInventoryCatalog(AppStrings tr, Color borderColor) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final subTextColor =
        isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
    final query = _searchController.text.trim().toLowerCase();

    return StreamBuilder<List<Product>>(
      stream: _allProductsStream,
      builder: (context, snapshot) {
        final allProducts = snapshot.data ?? const <Product>[];
        if (allProducts.isEmpty) {
          return Container(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            decoration: SoftDecorations.card(context, radius: 14),
            child: Column(
              children: [
                Icon(Icons.inventory_2_outlined, size: 32, color: subTextColor),
                const SizedBox(height: 8),
                Text(
                  tr.isTaglish
                      ? 'Wala pang paninda sa imbentaryo.'
                      : 'No products in inventory yet.',
                  style: AppTheme.body(fontSize: 13, color: subTextColor),
                ),
              ],
            ),
          );
        }

        final categories = <String>{'All'};
        for (final p in allProducts) {
          if (p.category.trim().isNotEmpty) categories.add(p.category.trim());
        }
        final sortedCategories = ['All', ...categories.where((c) => c != 'All').toList()..sort()];
        final activeCategory =
            sortedCategories.contains(_catalogCategory) ? _catalogCategory : 'All';

        final filtered = allProducts.where((p) {
          if (activeCategory != 'All' && p.category.trim() != activeCategory) {
            return false;
          }
          if (query.isNotEmpty) {
            final matchName = p.name.toLowerCase().contains(query);
            final matchBarcode = (p.barcode ?? '').toLowerCase().contains(query);
            final matchCat = p.category.toLowerCase().contains(query);
            return matchName || matchBarcode || matchCat;
          }
          return true;
        }).toList();

        final totalPages = filtered.isEmpty
            ? 1
            : ((filtered.length - 1) ~/ _catalogPageSize) + 1;
        final safePage = _catalogPage.clamp(0, totalPages - 1);
        final start = safePage * _catalogPageSize;
        final end = (start + _catalogPageSize).clamp(0, filtered.length);
        final pageItems = filtered.sublist(start, end);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Category Filter Chips
            SizedBox(
              height: 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: sortedCategories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, idx) {
                  final cat = sortedCategories[idx];
                  final selected = cat == activeCategory;
                  return ChoiceChip(
                    label: Text(
                      cat,
                      style: AppTheme.body(
                        fontSize: 12,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected
                            ? (isLight ? Colors.white : const Color(0xFF09090B))
                            : (isLight ? AppColors.textSecondaryLight : AppColors.textPrimaryDark),
                      ),
                    ),
                    selected: selected,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onSelected: (_) => setState(() {
                      _catalogCategory = cat;
                      _catalogPage = 0;
                    }),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),

            if (pageItems.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                decoration: SoftDecorations.card(context, radius: 14),
                child: Text(
                  tr.isTaglish ? 'Walang tumugmang paninda.' : 'No matching products.',
                  textAlign: TextAlign.center,
                  style: AppTheme.body(fontSize: 13, color: subTextColor),
                ),
              )
            else if (MediaQuery.of(context).size.width >= 1024)
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: pageItems.length,
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 340,
                  mainAxisExtent: 74,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemBuilder: (_, idx) {
                  final p = pageItems[idx];
                  final qtyInCart = _cartQuantityMap[p.name] ?? 0;
                  final isOut = p.currentStock <= 0;
                  final isLow = !isOut && p.currentStock <= 5;
                  final remaining = p.currentStock - qtyInCart;
                  final isLowRemaining = !isOut && qtyInCart > 0 && remaining >= 0 && remaining <= 3;
                  final stockText = isOut
                      ? (tr.isTaglish ? 'Ubos' : 'Out')
                      : (isLowRemaining
                          ? '${remaining.toInt()} left'
                          : '${p.currentStock == p.currentStock.roundToDouble() ? p.currentStock.toInt() : p.currentStock.toStringAsFixed(1)} ${p.unit.split(':').first.trim()}');

                  final cardAccent = isLight ? AppColors.primary : AppColors.primaryDark;
                  return Container(
                    decoration: SoftDecorations.card(
                      context,
                      radius: 12,
                      color: isOut
                          ? (isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark)
                          : null,
                      borderColor: qtyInCart > 0
                          ? cardAccent.withValues(alpha: 0.7)
                          : null,
                    ),
                    child: Material(
                      color: qtyInCart > 0
                          ? cardAccent.withValues(alpha: 0.05)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          final added = _addTingiItem(
                            p.name,
                            p.sellingPrice,
                            1,
                            productId: p.id,
                            costPrice: p.costPrice,
                            availableStock: p.currentStock,
                          );
                          if (added) FeedbackHelper.triggerSuccessFeedback();
                        },
                        onLongPress: qtyInCart > 0
                            ? () {
                                _decrementTingiItem(p.name);
                                FeedbackHelper.triggerSuccessFeedback();
                              }
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            p.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTheme.body(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13.5,
                                              color: isOut ? subTextColor : null,
                                            ),
                                          ),
                                        ),
                                        if (qtyInCart > 0) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: cardAccent,
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              'x$qtyInCart',
                                              style: AppTheme.heading(
                                                color: isLight ? Colors.white : const Color(0xFF09090B),
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            p.category,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTheme.body(
                                              fontSize: 11,
                                              color: subTextColor,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isOut
                                                ? (isLight
                                                    ? AppColors.alertLight
                                                    : AppColors.alertDark.withValues(alpha: 0.14))
                                                : ((isLow || isLowRemaining)
                                                    ? AppColors.warning.withValues(alpha: 0.14)
                                                    : AppColors.success.withValues(alpha: 0.1)),
                                            borderRadius: BorderRadius.circular(6),
                                            border: isOut
                                                ? Border.all(
                                                    color: (isLight
                                                            ? AppColors.alert
                                                            : AppColors.alertDark)
                                                        .withValues(alpha: 0.4),
                                                    width: 0.8,
                                                  )
                                                : null,
                                          ),
                                          child: Text(
                                            stockText,
                                            style: AppTheme.body(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              color: isOut
                                                  ? (isLight ? AppColors.alert : AppColors.alertDark)
                                                  : ((isLow || isLowRemaining)
                                                      ? (isLight
                                                          ? AppColors.warning
                                                          : AppColors.warningDark)
                                                      : (isLight
                                                          ? AppColors.success
                                                          : AppColors.successDark)),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '₱${p.sellingPrice.toStringAsFixed(2)}',
                                style: AppTheme.heading(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: isOut
                                      ? subTextColor
                                      : (isLight ? AppColors.primary : AppColors.primaryDark),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              )
            else
              Container(
                decoration: SoftDecorations.card(context, radius: 14),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: pageItems.length,
                    separatorBuilder: (_, _) => Divider(height: 1, color: borderColor),
                    itemBuilder: (_, idx) {
                      final p = pageItems[idx];
                      final qtyInCart = _cartQuantityMap[p.name] ?? 0;
                      final isOut = p.currentStock <= 0;
                      final isLow = !isOut && p.currentStock <= 5;
                      final stockText = isOut
                          ? (tr.isTaglish ? 'Ubos' : 'Out')
                          : '${p.currentStock == p.currentStock.roundToDouble() ? p.currentStock.toInt() : p.currentStock.toStringAsFixed(1)} ${p.unit.split(':').first.trim()}';

                      return Material(
                        color: qtyInCart > 0
                            ? AppColors.primary.withValues(alpha: 0.04)
                            : Colors.transparent,
                        child: InkWell(
                          onTap: () {
                            final added = _addTingiItem(
                              p.name,
                              p.sellingPrice,
                              1,
                              productId: p.id,
                              costPrice: p.costPrice,
                              availableStock: p.currentStock,
                            );
                            if (added) {
                              FeedbackHelper.triggerSuccessFeedback();
                            }
                          },
                          onLongPress: qtyInCart > 0
                              ? () {
                                  _decrementTingiItem(p.name);
                                  FeedbackHelper.triggerSuccessFeedback();
                                }
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              p.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTheme.body(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13.5,
                                                color: isOut ? subTextColor : null,
                                              ),
                                            ),
                                          ),
                                          if (qtyInCart > 0) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 1.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: isLight ? AppColors.primary : AppColors.primaryDark,
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                'x$qtyInCart',
                                                style: AppTheme.heading(
                                                  color: isLight ? Colors.white : const Color(0xFF09090B),
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Row(
                                        children: [
                                          Text(
                                            p.category,
                                            style: AppTheme.body(
                                              fontSize: 11,
                                              color: subTextColor,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isOut
                                                  ? AppColors.alert.withValues(alpha: 0.12)
                                                  : (isLow
                                                      ? AppColors.warning.withValues(alpha: 0.12)
                                                      : AppColors.success.withValues(alpha: 0.1)),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              stockText,
                                              style: AppTheme.body(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color: isOut
                                                    ? AppColors.alert
                                                    : (isLow
                                                        ? AppColors.warning
                                                        : AppColors.success),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  '₱${p.sellingPrice.toStringAsFixed(2)}',
                                  style: AppTheme.heading(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    color: isOut
                                        ? subTextColor
                                        : (isLight ? AppColors.primary : AppColors.primaryDark),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),

            // Pagination Bar
            if (totalPages > 1) ...[
              const SizedBox(height: 12),
              TindaPaginationBar(
                currentPage: safePage,
                totalPages: totalPages,
                totalItems: filtered.length,
                isTaglish: tr.isTaglish,
                onPrevious: safePage > 0
                    ? () => setState(() => _catalogPage = safePage - 1)
                    : null,
                onNext: safePage < totalPages - 1
                    ? () => setState(() => _catalogPage = safePage + 1)
                    : null,
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildSearchBar(AppStrings tr) {
    final hasText = _searchController.text.isNotEmpty;
    final isWide = MediaQuery.of(context).size.width >= 1024;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;

    return TextField(
      controller: _searchController,
      focusNode: _searchFocusNode,
      decoration: InputDecoration(
        hintText: tr.isTaglish
            ? 'Maghanap, i-scan, o 2-digit PLU (hal. 01)...'
            : 'Search items, barcode, or 2-digit PLU (01)...',
        prefixIcon: const Icon(Icons.search_rounded, size: 19),
        suffixIcon: hasText
            ? IconButton(
                icon: const Icon(Icons.close_rounded, size: 17),
                onPressed: () => _searchController.clear(),
              )
            : (isWide
                ? Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isLight ? AppColors.surfaceLight : AppColors.surfaceDark,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: borderColor, width: 1.0),
                          ),
                          child: Text(
                            'F2',
                            style: AppTheme.mono(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: subColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : null),
      ),
      onSubmitted: (val) async {
        final query = val.trim();
        if (query.isEmpty) return;

        if (_matchedPlu != null) {
          _addTingiItem(_matchedPlu!.name, _matchedPlu!.price, 1);
          await FeedbackHelper.triggerSuccessFeedback();
          _showPosToast(
            'PLU Shortcut: ${_matchedPlu!.name} (₱${_matchedPlu!.price.toStringAsFixed(2)})',
            backgroundColor: AppColors.primary,
          );
          _searchController.clear();
        } else if (_predictiveSearchResults.isNotEmpty) {
          final top = _predictiveSearchResults.first;
          final added = _addTingiItem(
            top.name,
            top.sellingPrice,
            1,
            productId: top.id,
            costPrice: top.costPrice,
            availableStock: top.currentStock,
          );
          if (added) {
            await FeedbackHelper.triggerSuccessFeedback();
            _showPosToast(
              tr.isTaglish
                  ? 'Naidagdag: ${top.name} (₱${top.sellingPrice.toStringAsFixed(2)})'
                  : 'Added: ${top.name} (₱${top.sellingPrice.toStringAsFixed(2)})',
              backgroundColor: AppColors.success,
            );
          }
          _searchController.clear();
        } else {
          await _handleBarcodeDetected(query, tr);
          _searchController.clear();
        }
      },
    );
  }

  Widget _buildPredictiveSuggestions(AppStrings tr) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;
    final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isLight ? AppColors.primary.withValues(alpha: 0.3) : AppColors.borderDark,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_matchedPlu != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isLight ? Colors.amber.shade100 : AppColors.warning.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.bolt_rounded, color: Colors.amber, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'PLU ${_searchController.text}: ${_matchedPlu!.name} — ₱${_matchedPlu!.price.toStringAsFixed(2)}',
                      style: AppTheme.heading(
                        color: isLight ? Colors.brown.shade900 : const Color(0xFFFBBF24),
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () {
                      _addTingiItem(_matchedPlu!.name, _matchedPlu!.price, 1);
                      FeedbackHelper.triggerSuccessFeedback();
                      _searchController.clear();
                    },
                    child: Text(tr.isTaglish ? '+ Idagdag (Enter)' : '+ Add (Enter)'),
                  ),
                ],
              ),
            ),
            if (_predictiveSearchResults.isNotEmpty) const SizedBox(height: 8),
          ],
          if (_predictiveSearchResults.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 6),
              child: Text(
                tr.isTaglish ? 'Mungkahing Paninda (Hit Enter):' : 'Suggested Items (Hit Enter):',
                style: AppTheme.body(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: subColor,
                ),
              ),
            ),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _predictiveSearchResults.length > 3 ? 3 : _predictiveSearchResults.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final p = _predictiveSearchResults[i];
                return ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                  leading: Icon(Icons.inventory_2_outlined, color: accentColor, size: 19),
                  title: Text(
                    p.name,
                    style: AppTheme.body(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  subtitle: Text(
                    '${p.category} • Stock: ${p.currentStock.toInt()}',
                    style: TextStyle(fontSize: 11, color: subColor),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '₱${p.sellingPrice.toStringAsFixed(2)}',
                        style: AppTheme.heading(
                          fontWeight: FontWeight.w700,
                          color: accentColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: Icon(
                          Icons.add_circle_outline_rounded,
                          color: accentColor,
                          size: 19,
                        ),
                        onPressed: () {
                          final added = _addTingiItem(
                            p.name,
                            p.sellingPrice,
                            1,
                            productId: p.id,
                            costPrice: p.costPrice,
                            availableStock: p.currentStock,
                          );
                          if (added) {
                            FeedbackHelper.triggerSuccessFeedback();
                            _searchController.clear();
                          }
                        },
                      ),
                    ],
                  ),
                  onTap: () {
                    _addTingiItem(
                      p.name,
                      p.sellingPrice,
                      1,
                      productId: p.id,
                      costPrice: p.costPrice,
                    );
                    FeedbackHelper.triggerSuccessFeedback();
                    _searchController.clear();
                  },
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCartItemsList([AppStrings? tr, bool isScrollable = false]) {
    if (_cart.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.shopping_bag_outlined,
                size: 36,
                color: Colors.grey.withValues(alpha: 0.45),
              ),
              const SizedBox(height: 10),
              Text(
                tr?.emptyCartPrompt ?? 'Cart is empty. Select products.',
                textAlign: TextAlign.center,
                style: AppTheme.body(color: Colors.grey, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;

    return Container(
      decoration: SoftDecorations.card(context, radius: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ListView.separated(
          shrinkWrap: !isScrollable,
          physics: isScrollable
              ? const AlwaysScrollableScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          itemCount: _cart.length,
          separatorBuilder: (_, _) => Divider(height: 1, color: borderColor),
          itemBuilder: (context, index) {
            final item = _cart[index];
            return Dismissible(
              key: ValueKey('cart_${item.name}_$index'),
              direction: DismissDirection.endToStart,
              background: Container(
                color: isLight ? AppColors.alert : AppColors.alertDark,
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Icon(
                  Icons.delete_outline_rounded,
                  color: isLight ? Colors.white : const Color(0xFF09090B),
                  size: 20,
                ),
              ),
              onDismissed: (_) {
                final removed = item;
                final removedIdx = index;
                setState(() {
                  _cart.removeAt(removedIdx);
                  if (_cart.isEmpty) _isMobileCartExpanded = false;
                });
                showTindaToast(
                  context,
                  'Removed ${removed.name}',
                  actionLabel: 'Undo',
                  onAction: () {
                    if (!mounted) return;
                    setState(() {
                      final safeIdx = removedIdx.clamp(0, _cart.length);
                      _cart.insert(safeIdx, removed);
                    });
                  },
                );
              },
              child: Material(
                color: Colors.transparent,
                child: ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.only(left: 12, right: 4),
                  title: Text(
                    item.name,
                    style: AppTheme.body(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  subtitle: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _showEditCartQuantityDialog(item),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: isLight
                                  ? AppColors.surfaceMutedLight
                                  : AppColors.surfaceMutedDark,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: borderColor, width: 0.8),
                            ),
                            child: Text(
                              'x${item.quantity}',
                              style: AppTheme.mono(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: isLight
                                    ? AppColors.textPrimaryLight
                                    : AppColors.textPrimaryDark,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              '@ ₱${item.price.toStringAsFixed(2)} ${tr?.eachPrice ?? ''}',
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.body(fontSize: 11),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '₱${item.subtotal.toStringAsFixed(2)}',
                        style: AppTheme.heading(
                          fontWeight: FontWeight.w800,
                          color: isLight ? AppColors.primary : AppColors.primaryDark,
                          fontSize: 14,
                        ),
                      ),
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.remove_circle_outline_rounded,
                          color: isLight ? AppColors.alert : AppColors.alertDark,
                          size: 20,
                        ),
                        onPressed: () {
                          setState(() {
                            if (item.quantity > 1) {
                              item.quantity--;
                            } else {
                              _cart.removeAt(index);
                              if (_cart.isEmpty) _isMobileCartExpanded = false;
                            }
                          });
                        },
                      ),
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.add_circle_outline_rounded,
                          color: isLight ? AppColors.primary : AppColors.primaryDark,
                          size: 20,
                        ),
                        onPressed: () {
                          if (item.maxStock != null && item.quantity + 1 > item.maxStock!) {
                            FeedbackHelper.triggerFailureFeedback();
                            _showPosToast(
                              'Only ${item.maxStock!.toInt()} left in stock: ${item.name}',
                              backgroundColor: AppColors.warning,
                            );
                            return;
                          }
                          setState(() => item.quantity++);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _showEditCartQuantityDialog(CartItem item) async {
    final ctrl = TextEditingController(text: '${item.quantity}');
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;

    final nextQty = await showFrostDialog<int>(
      context: context,
      maxWidth: 340,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.heading(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [1, 5, 10, 12, 24].map((preset) {
                return OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    side: BorderSide(color: borderColor),
                  ),
                  onPressed: () => Navigator.pop(ctx, preset),
                  child: Text('x$preset', style: AppTheme.mono(fontSize: 12, fontWeight: FontWeight.w700)),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Custom Quantity',
                helperText: item.maxStock != null ? 'Max stock: ${item.maxStock!.toInt()}' : null,
              ),
              onSubmitted: (v) => Navigator.pop(ctx, int.tryParse(v.trim())),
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
                  onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text.trim())),
                  child: const Text('Apply'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();

    if (nextQty == null || nextQty <= 0 || !mounted) return;
    if (item.maxStock != null && nextQty > item.maxStock!) {
      FeedbackHelper.triggerFailureFeedback();
      _showPosToast(
        'Only ${item.maxStock!.toInt()} left in stock: ${item.name}',
        backgroundColor: AppColors.warning,
      );
      return;
    }
    setState(() => item.quantity = nextQty);
    FeedbackHelper.triggerSuccessFeedback();
  }

  Widget _buildMobileCartBottomBar(AppStrings tr, Color borderColor) {
    if (_cart.isEmpty) return const SizedBox.shrink();
    final maxDrawerHeight = (MediaQuery.of(context).size.height * 0.42).clamp(180.0, 340.0);
    final itemsSummary = tr.isTaglish
        ? '$_totalItems ${tr.itemsCountLabel} sa ${tr.cartLabel.toLowerCase()}'
        : '$_totalItems ${tr.itemsCountLabel.toLowerCase()} in ${tr.cartLabel.toLowerCase()}';

    return FrostSurface(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      border: Border(top: BorderSide(color: borderColor, width: 1.0)),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag / Expand Handle (Tap or Swipe Up/Down)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _isMobileCartExpanded = !_isMobileCartExpanded),
              onVerticalDragEnd: (details) {
                final v = details.primaryVelocity ?? 0;
                if (v < -120 && !_isMobileCartExpanded) {
                  setState(() => _isMobileCartExpanded = true);
                } else if (v > 120 && _isMobileCartExpanded) {
                  setState(() => _isMobileCartExpanded = false);
                }
              },
              child: Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: borderColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),

            // Expandable Upwards Cart Drawer
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.bottomCenter,
              child: _isMobileCartExpanded
                  ? ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: maxDrawerHeight),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 12, 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  tr.liveTicketTitle,
                                  style: AppTheme.heading(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 8),
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      onPressed: () => _holdCurrentCart(tr),
                                      child: Text(
                                        'Hold',
                                        style: AppTheme.body(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.warning,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 8),
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      onPressed: () => _clearCartWithUndo(tr),
                                      child: Text(
                                        'Clear',
                                        style: AppTheme.body(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.alert,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Divider(color: borderColor, height: 1),
                          Flexible(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                              child: _buildCartItemsList(tr, true),
                            ),
                          ),
                          Divider(color: borderColor, height: 1),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),

            // Pinned Collect / Pay Row (Tap or Swipe Up/Down)
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onVerticalDragEnd: (details) {
                final v = details.primaryVelocity ?? 0;
                if (v < -120 && !_isMobileCartExpanded) {
                  setState(() => _isMobileCartExpanded = true);
                } else if (v > 120 && _isMobileCartExpanded) {
                  setState(() => _isMobileCartExpanded = false);
                }
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () =>
                            setState(() => _isMobileCartExpanded = !_isMobileCartExpanded),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).brightness == Brightness.light
                                          ? AppColors.surfaceMutedLight
                                          : AppColors.surfaceMutedDark,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: borderColor, width: 0.8),
                                    ),
                                    child: Text(
                                      itemsSummary,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.body(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  _isMobileCartExpanded
                                      ? Icons.keyboard_arrow_down_rounded
                                      : Icons.keyboard_arrow_up_rounded,
                                  size: 16,
                                  color: Theme.of(context).brightness == Brightness.light
                                      ? AppColors.primary
                                      : AppColors.primaryDark,
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '₱ ${_totalPrice.toStringAsFixed(2)}',
                                maxLines: 1,
                                style: AppTheme.heading(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                  color: Theme.of(context).brightness == Brightness.light
                                      ? AppColors.primary
                                      : AppColors.primaryDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                      tooltip: tr.isTaglish ? 'I-clear ang Cart' : 'Clear Cart',
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                        color: Theme.of(context).brightness == Brightness.light
                            ? AppColors.textSecondaryLight
                            : AppColors.textSecondaryDark,
                      ),
                      onPressed: () {
                        final backup = List<CartItem>.from(_cart);
                        setState(() {
                          _cart.clear();
                          _isMobileCartExpanded = false;
                        });
                        showTindaToast(
                          context,
                          tr.isTaglish ? 'Na-clear ang cart.' : 'Cart cleared.',
                          actionLabel: 'Undo',
                          onAction: () {
                            if (!mounted) return;
                            setState(() => _cart.addAll(backup));
                          },
                        );
                      },
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () {
                          setState(() => _isMobileCartExpanded = false);
                          _showCheckoutDialog(tr);
                        },
                        child: Text(
                          tr.checkoutButton,
                          style: AppTheme.heading(fontSize: 14, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickMiscItemDialog extends StatefulWidget {
  final bool isTaglish;

  const _QuickMiscItemDialog({required this.isTaglish});

  @override
  State<_QuickMiscItemDialog> createState() => _QuickMiscItemDialogState();
}

class _QuickMiscItemDialogState extends State<_QuickMiscItemDialog> {
  final TextEditingController _priceCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();

  @override
  void dispose() {
    _priceCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final price = double.tryParse(_priceCtrl.text.trim());
    if (price == null || price <= 0) return;
    final name = _nameCtrl.text.trim().isEmpty
        ? (widget.isTaglish ? 'Tingi / Misc' : 'Misc Item')
        : _nameCtrl.text.trim();
    Navigator.of(context).pop((name: name, price: price));
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.isTaglish;
    return AlertDialog(
      title: Text(
        tr ? 'Custom na Presyo (+ ₱)' : 'Quick Misc Item (+ ₱)',
        style: AppTheme.heading(fontWeight: FontWeight.w700),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _priceCtrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              prefixText: '₱ ',
              labelText: tr ? 'Presyo *' : 'Price *',
              hintText: '15',
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _nameCtrl,
            decoration: InputDecoration(
              labelText: tr ? 'Pangalan (Optional)' : 'Label (Optional)',
              hintText: tr ? 'hal. Bawang, Load' : 'e.g. Garlic, Load',
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: Text(tr ? 'Idagdag' : 'Add'),
        ),
      ],
    );
  }
}
