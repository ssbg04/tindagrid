import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/catalog/catalog_client.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/app_database.dart';
import '../../core/localization/language_provider.dart';
import '../../core/sync/companion_scanner_service.dart';
import '../../core/sync/sync_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/responsive_layout.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/utils/barcode_keyboard_listener.dart';
import '../../core/utils/feedback_helper.dart';
import '../assistant/assistant_drawer.dart';
import '../inventory/quick_add_product_dialog.dart';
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
  bool _hideProfit = false;

  late final BarcodeKeyboardListener _hardwareKeyboardListener;
  final CompanionScannerService _companionService = CompanionScannerService();
  final CatalogClient _catalogClient = CatalogClient();

  final TextEditingController _searchController = TextEditingController();
  List<Product> _predictiveSearchResults = [];
  ({String name, double price})? _matchedPlu;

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
    _hardwareKeyboardListener = BarcodeKeyboardListener(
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
    _hardwareKeyboardListener.stop();
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      if (mounted) {
        setState(() {
          _predictiveSearchResults = [];
          _matchedPlu = null;
        });
      }
      return;
    }

    if (query.length == 2 && _pluShortcuts.containsKey(query)) {
      setState(() => _matchedPlu = _pluShortcuts[query]);
    } else if (_matchedPlu != null) {
      setState(() => _matchedPlu = null);
    }

    if (query.length >= 2) {
      final db = ref.read(databaseProvider);
      final results = await db.searchProducts(query);
      if (mounted) {
        setState(() => _predictiveSearchResults = results);
      }
    } else if (_predictiveSearchResults.isNotEmpty) {
      setState(() => _predictiveSearchResults = []);
    }
  }

  double get _totalPrice => _cart.fold(0.0, (sum, item) => sum + item.subtotal);

  double get _totalProfit => _cart.fold(0.0, (sum, item) => sum + item.profit);

  int get _totalItems => _cart.fold(0, (sum, item) => sum + item.quantity);

  void _addTingiItem(
    String name,
    double price,
    int qty, {
    String? productId,
    double? costPrice,
  }) {
    setState(() {
      final index = _cart.indexWhere(
        (item) => (productId != null && item.productId == productId) || item.name == name,
      );
      if (index >= 0) {
        _cart[index].quantity += qty;
      } else {
        _cart.add(
          CartItem(
            productId: productId,
            name: name,
            price: price,
            costPrice: costPrice ?? (price * 0.8),
            quantity: qty,
          ),
        );
      }
    });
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

    setState(() => _cart.clear());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tr.isTaglish ? 'Na-clear ang kart.' : 'Cart cleared.'),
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
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _handleBarcodeDetected(String scannedCode, AppStrings tr) async {
    final db = ref.read(databaseProvider);
    final product = await db.getProductByBarcode(scannedCode);

    if (product != null) {
      _addTingiItem(
        product.name,
        product.sellingPrice,
        1,
        productId: product.id,
        costPrice: product.costPrice,
      );
      await FeedbackHelper.triggerSuccessFeedback();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr.isTaglish
                  ? 'Naidagdag sa Kart: ${product.name} (₱${product.sellingPrice.toStringAsFixed(2)})'
                  : 'Added to Cart: ${product.name} (₱${product.sellingPrice.toStringAsFixed(2)})',
            ),
            backgroundColor: AppColors.primary,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } else {
      await FeedbackHelper.triggerFailureFeedback();
      final catalogMatch = await _catalogClient.lookupBarcode(scannedCode);

      if (mounted) {
        showDialog(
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
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      tr.isTaglish
                          ? 'Narehistro at naidagdag sa Kart: ${newProduct.name}'
                          : 'Registered & added to Cart: ${newProduct.name}',
                    ),
                    backgroundColor: AppColors.primary,
                    duration: const Duration(seconds: 3),
                  ),
                );
              }
            },
          ),
        );
      }
    }
  }

  Future<void> _openScanner(AppStrings tr) async {
    if (kIsWeb) {
      _openWebcamScanner(tr);
      return;
    }

    final scannedCode = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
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
          setState(() => _cart.clear());
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.watch(stringsProvider);
    final currentLang = ref.watch(languageProvider);
    final syncState = ref.watch(syncProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final screenWidth = MediaQuery.of(context).size.width;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        leadingWidth: 36,
        leading: const Padding(
          padding: EdgeInsets.only(left: 6),
          child: Icon(Icons.storefront_rounded, color: AppColors.primary, size: 22),
        ),
        title: Text(
          tr.appName,
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.w800,
            fontSize: 18,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => ref.read(themeModeProvider.notifier).toggleTheme(),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor, width: 0.8),
              ),
              child: Icon(
                isLight ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                size: 16,
                color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark,
              ),
            ),
          ),
          const SizedBox(width: 5),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => ref.read(languageProvider.notifier).toggleLanguage(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
              decoration: BoxDecoration(
                color: isLight ? AppColors.primaryLight : AppColors.primaryDark.withAlpha(35),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.primary.withAlpha(50), width: 0.8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    currentLang == AppLanguage.taglish ? '🇵🇭' : '🇺🇸',
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    currentLang == AppLanguage.taglish ? 'Taglish' : 'English',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                      color: isLight ? AppColors.primary : AppColors.primaryDark,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 5),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: syncState.isSyncing
                ? null
                : () async {
                    final scaffold = ScaffoldMessenger.of(context);
                    try {
                      final success = await ref.read(syncProvider.notifier).syncNow();
                      scaffold.showSnackBar(
                        SnackBar(
                          content: Text(
                            success
                                ? (tr.isTaglish
                                    ? 'Naka-sync sa Neon Cloud!'
                                    : 'Cloud Sync Complete!')
                                : (tr.isTaglish
                                    ? 'Naka-offline. Ligtas ang lahat sa lokal SQLite.'
                                    : 'Offline. All data safely saved locally.'),
                          ),
                          backgroundColor: success ? AppColors.primary : Colors.amber.shade800,
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    } catch (e) {
                      scaffold.showSnackBar(
                        SnackBar(
                          content: Text('Sync Error: $e'),
                          backgroundColor: Colors.red.shade700,
                        ),
                      );
                    }
                  },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: BoxDecoration(
                color: syncState.isSyncing
                    ? AppColors.primaryLight.withValues(alpha: 0.5)
                    : (syncState.pendingCount > 0
                        ? Colors.amber.withValues(alpha: 0.2)
                        : (isLight
                            ? AppColors.primaryLight
                            : AppColors.primaryDark.withAlpha(35))),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: syncState.pendingCount > 0
                      ? Colors.amber.shade700.withValues(alpha: 0.5)
                      : AppColors.primary.withAlpha(50),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (syncState.isSyncing)
                    const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: AppColors.primary,
                      ),
                    )
                  else if (syncState.pendingCount > 0)
                    Icon(Icons.cloud_upload_rounded, color: Colors.amber.shade900, size: 13)
                  else
                    Icon(
                      Icons.cloud_done_rounded,
                      color: isLight ? AppColors.primary : AppColors.primaryDark,
                      size: 13,
                    ),
                  const SizedBox(width: 4),
                  Text(
                    syncState.isSyncing
                        ? (tr.isTaglish ? 'Nagsi-sync...' : 'Syncing...')
                        : (syncState.pendingCount > 0
                            ? '${syncState.pendingCount} ${tr.isTaglish ? "bago" : "pending"}'
                            : (tr.isTaglish ? 'Naka-sync' : 'Synced')),
                    style: GoogleFonts.inter(
                      color: syncState.pendingCount > 0
                          ? Colors.amber.shade900
                          : (isLight ? AppColors.primary : AppColors.primaryDark),
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 5),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => AssistantDrawer.show(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.purple.withAlpha(25),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.purple.withAlpha(60), width: 0.8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.auto_awesome_rounded, color: Colors.purple, size: 14),
                  if (screenWidth >= 440) ...[
                    const SizedBox(width: 4),
                    Text(
                      'AI Bot',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                        color: Colors.purple.shade700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ResponsiveLayout(
        mobile: _buildMobileLayout(tr, borderColor),
        desktop: _buildDesktopLayout(tr, borderColor),
      ),
      bottomNavigationBar: ResponsiveLayout.showTwoPaneStation(context)
          ? null
          : _buildMobileCartBottomBar(tr, borderColor),
    );
  }

  Widget _buildTodaySummaryStrip(AppStrings tr, Color borderColor) {
    final db = ref.watch(databaseProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;

    return StreamBuilder<List<Sale>>(
      stream: db.watchTodaySales(),
      builder: (context, snapshot) {
        final todaySales = snapshot.data ?? const <Sale>[];
        final revenue = todaySales.fold<double>(0.0, (s, e) => s + e.totalAmount);
        final profit = todaySales.fold<double>(0.0, (s, e) => s + e.totalProfit);
        final txCount = todaySales.length;

        return Container(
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
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: isLight
                            ? AppColors.textSecondaryLight
                            : AppColors.textSecondaryDark,
                      ),
                    ),
                    Text(
                      '₱${revenue.toStringAsFixed(2)}',
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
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
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: isLight
                            ? AppColors.textSecondaryLight
                            : AppColors.textSecondaryDark,
                      ),
                    ),
                    Text(
                      _hideProfit ? '₱ ••••' : '₱${profit.toStringAsFixed(2)}',
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.green.shade700,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: _hideProfit
                    ? (tr.isTaglish ? 'Ipakita ang tubo' : 'Show profit')
                    : (tr.isTaglish ? 'Itago ang tubo' : 'Hide profit'),
                icon: Icon(
                  _hideProfit ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  size: 18,
                  color: Colors.grey.shade600,
                ),
                onPressed: () => setState(() => _hideProfit = !_hideProfit),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMobileLayout(AppStrings tr, Color borderColor) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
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
          const SizedBox(height: 18),
          TingiVisualGrid(
            isTaglish: tr.isTaglish,
            onAddTingi: (name, price, qty) => _addTingiItem(name, price, qty),
          ),
          const SizedBox(height: 22),
          _buildRecentCartList(tr),
          SizedBox(height: _cart.isEmpty ? 16 : 84),
        ],
      ),
    );
  }

  Widget _buildDesktopLayout(AppStrings tr, Color borderColor) {
    final isLight = Theme.of(context).brightness == Brightness.light;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isShort = constraints.maxHeight < 520;
        final cartWidth = (constraints.maxWidth * 0.36).clamp(250.0, 350.0);
        final contentPadding = isShort ? 12.0 : 20.0;
        final cartPadding = isShort ? 12.0 : 18.0;

        return Row(
          children: [
            Expanded(
              flex: 6,
              child: SingleChildScrollView(
                padding: EdgeInsets.all(contentPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildTodaySummaryStrip(tr, borderColor),
                    SizedBox(height: isShort ? 10 : 14),
                    _buildSearchBar(tr),
                    if (_matchedPlu != null || _predictiveSearchResults.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _buildPredictiveSuggestions(tr),
                    ],
                    SizedBox(height: isShort ? 12 : 20),
                    TingiVisualGrid(
                      isTaglish: tr.isTaglish,
                      onAddTingi: (name, price, qty) => _addTingiItem(name, price, qty),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              width: cartWidth,
              decoration: BoxDecoration(
                color: isLight ? AppColors.surfaceLight : AppColors.surfaceDark,
                border: Border(left: BorderSide(color: borderColor, width: 1.0)),
                boxShadow: [
                  BoxShadow(
                    color: isLight ? const Color(0x060F172A) : const Color(0x1F000000),
                    blurRadius: 12,
                    offset: const Offset(-2, 0),
                  ),
                ],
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
                          style: GoogleFonts.outfit(
                            fontSize: isShort ? 14 : 16,
                            fontWeight: FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (_cart.isNotEmpty)
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => _clearCartWithUndo(tr),
                          child: Text(
                            tr.isTaglish ? 'Clear' : 'Clear',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.alert,
                            ),
                          ),
                        )
                      else
                        Text(
                          '$_totalItems ${tr.itemsCountLabel}',
                          style: GoogleFonts.inter(
                            fontSize: isShort ? 12 : 13,
                            fontWeight: FontWeight.w500,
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${tr.totalLabel}:',
                        style: GoogleFonts.inter(
                          fontSize: isShort ? 13 : 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Flexible(
                        child: Text(
                          '₱ ${_totalPrice.toStringAsFixed(2)}',
                          style: GoogleFonts.outfit(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800,
                            fontSize: isShort ? 20 : 24,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: isShort ? 10 : 16),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.symmetric(vertical: isShort ? 10 : 14),
                    ),
                    onPressed: _cart.isEmpty ? null : () => _showCheckoutDialog(tr),
                    icon: const Icon(Icons.point_of_sale_rounded, size: 20),
                    label: Text(
                      tr.checkoutButton,
                      style: GoogleFonts.outfit(
                        fontSize: isShort ? 13 : 14,
                        fontWeight: FontWeight.w700,
                      ),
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

  Widget _buildSearchBar(AppStrings tr) {
    final hasText = _searchController.text.isNotEmpty;

    return TextField(
      controller: _searchController,
      decoration: InputDecoration(
        hintText: tr.isTaglish
            ? 'Maghanap, i-scan, o mag-type ng 2-digit PLU (hal. 01)...'
            : 'Search items, scan barcode, or type 2-digit PLU (e.g. 01)...',
        prefixIcon: const Icon(Icons.search_rounded, size: 22),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasText)
              IconButton(
                icon: const Icon(Icons.clear_rounded, size: 18),
                onPressed: () => _searchController.clear(),
              ),
            IconButton(
              icon: const Icon(Icons.qr_code_scanner_rounded, color: AppColors.primary, size: 22),
              tooltip: 'Camera / Webcam Scanner',
              onPressed: () => _openScanner(tr),
            ),
            IconButton(
              icon: const Icon(Icons.phonelink_ring_rounded, color: AppColors.primary, size: 20),
              tooltip: tr.isTaglish ? 'I-pair ang Smartphone' : 'Pair Smartphone Scanner',
              onPressed: () => _openCompanionScanner(tr),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
      onSubmitted: (val) async {
        final query = val.trim();
        if (query.isEmpty) return;

        if (_matchedPlu != null) {
          _addTingiItem(_matchedPlu!.name, _matchedPlu!.price, 1);
          await FeedbackHelper.triggerSuccessFeedback();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'PLU Shortcut: ${_matchedPlu!.name} (₱${_matchedPlu!.price.toStringAsFixed(2)})',
                ),
                backgroundColor: AppColors.primary,
                duration: const Duration(seconds: 2),
              ),
            );
          }
          _searchController.clear();
        } else if (_predictiveSearchResults.isNotEmpty) {
          final top = _predictiveSearchResults.first;
          _addTingiItem(
            top.name,
            top.sellingPrice,
            1,
            productId: top.id,
            costPrice: top.costPrice,
          );
          await FeedbackHelper.triggerSuccessFeedback();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  tr.isTaglish
                      ? 'Naidagdag: ${top.name} (₱${top.sellingPrice.toStringAsFixed(2)})'
                      : 'Added: ${top.name} (₱${top.sellingPrice.toStringAsFixed(2)})',
                ),
                backgroundColor: AppColors.primary,
                duration: const Duration(seconds: 2),
              ),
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
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_matchedPlu != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.amber.shade100,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.bolt_rounded, color: Colors.amber, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'PLU ${_searchController.text}: ${_matchedPlu!.name} — ₱${_matchedPlu!.price.toStringAsFixed(2)}',
                      style: GoogleFonts.outfit(
                        color: Colors.brown.shade900,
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
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey.shade600,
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
                  leading: const Icon(Icons.inventory_2_rounded, color: AppColors.primary, size: 20),
                  title: Text(
                    p.name,
                    style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  subtitle: Text(
                    '${p.category} • Stock: ${p.currentStock.toInt()}',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '₱${p.sellingPrice.toStringAsFixed(2)}',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(
                          Icons.add_circle_outline_rounded,
                          color: AppColors.primary,
                          size: 20,
                        ),
                        onPressed: () {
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

  Widget _buildRecentCartList(AppStrings tr) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                tr.recentCartTitle,
                style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w700),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (_cart.isNotEmpty)
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => _clearCartWithUndo(tr),
                child: Text(
                  tr.isTaglish ? 'Clear' : 'Clear',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.alert,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _buildCartItemsList(tr),
      ],
    );
  }

  Widget _buildCartItemsList([AppStrings? tr, bool isScrollable = false]) {
    if (_cart.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            tr?.emptyCartPrompt ?? 'Cart is empty. Select products.',
            style: GoogleFonts.inter(color: Colors.grey, fontStyle: FontStyle.italic),
          ),
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: !isScrollable,
      physics: isScrollable
          ? const AlwaysScrollableScrollPhysics()
          : const NeverScrollableScrollPhysics(),
      itemCount: _cart.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = _cart[index];
        return Container(
          decoration: SoftDecorations.card(context, radius: 12),
          child: Material(
            color: Colors.transparent,
            child: ListTile(
              dense: true,
              contentPadding: const EdgeInsets.only(left: 12, right: 4),
              title: Text(
                item.name,
                style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              subtitle: Text(
                '${item.quantity}x @ ₱${item.price.toStringAsFixed(2)} ${tr?.eachPrice ?? ''}',
                style: GoogleFonts.inter(fontSize: 11),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '₱${item.subtotal.toStringAsFixed(2)}',
                    style: GoogleFonts.outfit(
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                      fontSize: 14,
                    ),
                  ),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.remove_circle_outline_rounded,
                      color: AppColors.alert,
                      size: 18,
                    ),
                    onPressed: () {
                      setState(() {
                        if (item.quantity > 1) {
                          item.quantity--;
                        } else {
                          _cart.removeAt(index);
                        }
                      });
                    },
                  ),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.add_circle_outline_rounded,
                      color: AppColors.primary,
                      size: 18,
                    ),
                    onPressed: () => setState(() => item.quantity++),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMobileCartBottomBar(AppStrings tr, Color borderColor) {
    if (_cart.isEmpty) return const SizedBox.shrink();
    final isLight = Theme.of(context).brightness == Brightness.light;
    final itemsSummary = tr.isTaglish
        ? '$_totalItems ${tr.itemsCountLabel} sa ${tr.cartLabel.toLowerCase()}'
        : '$_totalItems ${tr.itemsCountLabel.toLowerCase()} in ${tr.cartLabel.toLowerCase()}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isLight ? AppColors.surfaceLight : AppColors.surfaceDark,
        border: Border(top: BorderSide(color: borderColor, width: 1.0)),
        boxShadow: [
          BoxShadow(
            color: isLight ? const Color(0x0A0F172A) : const Color(0x28000000),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    itemsSummary,
                    style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '₱ ${_totalPrice.toStringAsFixed(2)}',
                    style: GoogleFonts.outfit(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => _showCheckoutDialog(tr),
                child: Text(
                  tr.checkoutButton,
                  style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
