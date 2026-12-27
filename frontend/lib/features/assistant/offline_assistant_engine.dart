import 'dart:async';
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../core/database/app_database.dart';

enum AssistantIntent {
  storeOverview,
  topSellers,
  slowMovers,
  inventoryValue,
  expiringItems,
  topDebtors,
  lowStock,
  salesSummary,
  gcashProfit,
  supplierPayables,
  generalHelp,
  unknown,
}

class AssistantResponse {
  final AssistantIntent intent;
  final String title;
  final String answer;
  final List<String> bulletPoints;
  final String rawQuery;
  final bool isDeterministic;

  const AssistantResponse({
    required this.intent,
    required this.title,
    required this.answer,
    this.bulletPoints = const [],
    required this.rawQuery,
    this.isDeterministic = true,
  });
}

class OfflineAssistantEngine {
  final AppDatabase db;
  static const _expiryStorage = FlutterSecureStorage();
  static const _expiryStorageKey = 'tg_product_expiry_v1';

  OfflineAssistantEngine({required this.db});

  static String _peso(double value, {int decimals = 2}) {
    final isNeg = value < 0;
    final parts = value.abs().toStringAsFixed(decimals).split('.');
    final intPart = parts[0].replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    final formatted = decimals > 0 ? '$intPart.${parts[1]}' : intPart;
    return '${isNeg ? '-' : ''}₱$formatted';
  }

  static bool _matchesAny(String text, List<String> keywords) {
    for (final k in keywords) {
      if (text.contains(k)) return true;
    }
    return false;
  }

  /// Classify natural language Filipino/Taglish & English prompt into structured intent
  static AssistantIntent classifyIntent(String prompt) {
    final lower = prompt.toLowerCase().trim();

    // 1. Full Store Overview / Quick Analytics
    if (_matchesAny(lower, const [
      'overview',
      'summary',
      'report',
      'analytics',
      'dashboard',
      'all stats',
      'store status',
      'how is my store',
      'business status',
      'buod',
      'kabuuang ulat',
      'ulat',
      'kumusta ang tindahan',
      'kamusta ang tindahan',
      'kumusta tindahan',
      'kamusta tindahan',
      'lahat ng stats',
      'lahat ng ulat',
      'status ng tindahan',
    ])) {
      return AssistantIntent.storeOverview;
    }

    // 2. Expiring / FEFO items
    if (_matchesAny(lower, const [
      'expir',
      'spoiling',
      'shelf life',
      'best before',
      'fefo',
      'mapapanis',
      'panis',
      'paso',
      'malapit ma-expire',
      'malapit maexpire',
    ])) {
      return AssistantIntent.expiringItems;
    }

    // 3. Top Sellers / Best Sellers
    if (_matchesAny(lower, const [
      'top seller',
      'top selling',
      'best seller',
      'bestseller',
      'most sold',
      'highest sales',
      'fast moving',
      'top product',
      'top item',
      'popular',
      'trending',
      'pinakamabenta',
      'mabenta',
      'malakas',
      'patok',
      'pinakamaraming benta',
      'top na paninda',
    ])) {
      return AssistantIntent.topSellers;
    }

    // 4. Slow Movers / Least Sold
    if (_matchesAny(lower, const [
      'slow mover',
      'slow moving',
      'least sold',
      'lowest sales',
      'not selling',
      'dead stock',
      'unsold',
      'worst seller',
      'matumal',
      'hindi mabenta',
      'di mabenta',
      'pinakamababa',
      'mabagal',
      'walang bumibili',
    ])) {
      return AssistantIntent.slowMovers;
    }

    // 5. Inventory Value / Capital / Catalog count / Margin
    if (_matchesAny(lower, const [
      'stock value',
      'inventory value',
      'total products',
      'how many products',
      'how many items',
      'store worth',
      'capital',
      'catalog',
      'best margin',
      'highest margin',
      'halaga ng stock',
      'halaga ng paninda',
      'puhunan',
      'ilan ang paninda',
      'ilang paninda',
      'kabuuang paninda',
    ])) {
      return AssistantIntent.inventoryValue;
    }

    // 6. Supplier / Bodega / Delivery Van / Payables
    if (_matchesAny(lower, const [
      'bodega',
      'supplier',
      'vendor',
      'delivery',
      'ahente',
      'agent',
      'distributor',
      'payable',
      'invoice',
      'bayarin',
      'utang sa supplier',
    ])) {
      return AssistantIntent.supplierPayables;
    }

    // 7. Debts / Utang / Pautang / Overdue
    if (_matchesAny(lower, const [
      'utang',
      'pautang',
      'sino may utang',
      'sisingilin',
      'singil',
      'debt',
      'owe',
      'credit',
      'unpaid',
      'overdue',
      'collectible',
      'receivable',
      'borrower',
      'suki',
    ])) {
      return AssistantIntent.topDebtors;
    }

    // 8. E-Wallet / GCash / Maya / E-Load / Float / Cash Drawer
    if (_matchesAny(lower, const [
      'gcash',
      'maya',
      'e-wallet',
      'ewallet',
      'wallet',
      'e-load',
      'eload',
      'cash-in',
      'cash-out',
      'cash in',
      'cash out',
      'fee',
      'patong',
      'float',
      'cash drawer',
      'drawer',
      'kaha',
    ])) {
      return AssistantIntent.gcashProfit;
    }

    // 9. Low Stock / Out of Stock / Restock
    if (_matchesAny(lower, const [
      'low stock',
      'out of stock',
      'restock',
      'reorder',
      'running low',
      'shortage',
      'stock',
      'kulang',
      'paubos',
      'ubos',
      'walang stock',
      'bibilhin',
      'inventory',
      'paninda',
    ])) {
      return AssistantIntent.lowStock;
    }

    // 10. Sales / Benta / Kita / Profit / Weekly / Monthly
    if (_matchesAny(lower, const [
      'benta',
      'sales',
      'sale',
      'kita',
      'kinita',
      'tubo',
      'profit',
      'income',
      'earn',
      'revenue',
      'margin',
      'sold',
      'kahapon',
      'yesterday',
      'ngayon',
      'today',
      'this week',
      'weekly',
      'linggo',
      'this month',
      'monthly',
      'buwan',
    ])) {
      return AssistantIntent.salesSummary;
    }

    // 11. Help / Greetings
    if (_matchesAny(lower, const [
      'help',
      'tulong',
      'paano',
      'ano magagawa',
      'what can you do',
      'features',
      'commands',
      'sino ka',
      'who are you',
      'hello',
      'hi',
      'hey',
      'kumusta',
      'kamusta',
      'magandang araw',
      'magandang umaga',
      'magandang gabi',
    ])) {
      return AssistantIntent.generalHelp;
    }

    return AssistantIntent.unknown;
  }

  /// Builds a concise live SQLite store snapshot for quick context.
  Future<String> buildStoreSnapshot({bool isTaglish = false}) async {
    final results = await Future.wait([
      _handleSalesSummary('sales', isTaglish: isTaglish),
      _handleLowStock('stock', isTaglish: isTaglish),
      _handleTopDebtors('utang', isTaglish: isTaglish),
      _handleGcashProfit('gcash', isTaglish: isTaglish),
      _handleSupplierPayables('bodega', isTaglish: isTaglish),
    ]);

    final buf = StringBuffer();
    for (final r in results) {
      buf.writeln('${r.title}: ${r.answer}');
      for (final b in r.bulletPoints.take(3)) {
        buf.writeln('  - $b');
      }
    }
    return buf.toString();
  }

  /// Process user query and return deterministic, zero-hallucination answer
  /// in Filipino/Taglish or English based on Settings language.
  Future<AssistantResponse> ask(String prompt, {bool isTaglish = false}) async {
    final intent = classifyIntent(prompt);

    switch (intent) {
      case AssistantIntent.storeOverview:
        return _handleStoreOverview(prompt, isTaglish: isTaglish);
      case AssistantIntent.topSellers:
        return _handleTopSellers(prompt, isTaglish: isTaglish);
      case AssistantIntent.slowMovers:
        return _handleSlowMovers(prompt, isTaglish: isTaglish);
      case AssistantIntent.inventoryValue:
        return _handleInventoryValue(prompt, isTaglish: isTaglish);
      case AssistantIntent.expiringItems:
        return _handleExpiringItems(prompt, isTaglish: isTaglish);
      case AssistantIntent.topDebtors:
        return _handleTopDebtors(prompt, isTaglish: isTaglish);
      case AssistantIntent.lowStock:
        return _handleLowStock(prompt, isTaglish: isTaglish);
      case AssistantIntent.salesSummary:
        return _handleSalesSummary(prompt, isTaglish: isTaglish);
      case AssistantIntent.gcashProfit:
        return _handleGcashProfit(prompt, isTaglish: isTaglish);
      case AssistantIntent.supplierPayables:
        return _handleSupplierPayables(prompt, isTaglish: isTaglish);
      case AssistantIntent.generalHelp:
        return _handleGeneralHelp(prompt, isTaglish: isTaglish);
      case AssistantIntent.unknown:
        return _handleUnknown(prompt, isTaglish: isTaglish);
    }
  }

  ({DateTime start, DateTime? end, String labelEn, String labelFil}) _parsePeriod(String prompt) {
    final lower = prompt.toLowerCase();
    final now = DateTime.now();

    if (_matchesAny(lower, const ['month', 'monthly', '30 days', 'buwan'])) {
      final start = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 29));
      return (start: start, end: null, labelEn: 'Last 30 Days', labelFil: 'Huling 30 Araw');
    }
    if (_matchesAny(lower, const ['week', 'weekly', '7 days', 'linggo'])) {
      final start = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6));
      return (start: start, end: null, labelEn: 'Last 7 Days', labelFil: 'Huling 7 Araw');
    }
    if (_matchesAny(lower, const ['yesterday', 'kahapon'])) {
      final y = now.subtract(const Duration(days: 1));
      return (
        start: DateTime(y.year, y.month, y.day),
        end: DateTime(y.year, y.month, y.day, 23, 59, 59),
        labelEn: 'Yesterday',
        labelFil: 'Kahapon',
      );
    }
    return (
      start: DateTime(now.year, now.month, now.day),
      end: DateTime(now.year, now.month, now.day, 23, 59, 59),
      labelEn: 'Today',
      labelFil: 'Ngayong Araw',
    );
  }

  Future<AssistantResponse> _handleStoreOverview(String prompt, {required bool isTaglish}) async {
    final period = _parsePeriod(prompt);
    final snap = await db.getStoreReportSnapshot(startDate: period.start);
    final margin = snap.totalRevenue > 0 ? (snap.totalProfit / snap.totalRevenue) * 100 : 0.0;
    final topName = snap.topSellers.isNotEmpty
        ? '${snap.topSellers.first.name} (${snap.topSellers.first.unitsSold.toStringAsFixed(0)} sold)'
        : (isTaglish ? 'Wala pa' : 'None yet');

    if (isTaglish) {
      return AssistantResponse(
        intent: AssistantIntent.storeOverview,
        title: 'Kabuuang Ulat ng Tindahan (${period.labelFil})',
        answer: 'Narito ang mabilisang analytics ng iyong tindahan para sa ${period.labelFil}:',
        bulletPoints: [
          'Benta: ${_peso(snap.totalRevenue)} (${snap.txCount} transaksyon) • Tubo: ${_peso(snap.totalProfit)} (${margin.toStringAsFixed(1)}%)',
          'Pinakamabenta: $topName',
          'Imbentaryo: ${snap.totalProducts} paninda • Halaga: ${_peso(snap.totalStockValue, decimals: 0)} (${snap.outOfStockProducts.length} ubos, ${snap.lowStockProducts.length} paubos)',
          'Utang ng Suki: ${_peso(snap.totalUnpaidUtang)} (${snap.overdueUtangCount} overdue) • Bayarin sa Bodega: ${_peso(snap.totalSupplierPayables)}',
          'E-Wallet Float: ${_peso(snap.ewalletFloat)} • Cash Drawer: ${_peso(snap.cashDrawer)} • Fees: +${_peso(snap.periodEwalletFees)}',
        ],
        rawQuery: prompt,
      );
    }

    return AssistantResponse(
      intent: AssistantIntent.storeOverview,
      title: 'Store Overview (${period.labelEn})',
      answer: 'Here is your quick store analytics snapshot for ${period.labelEn}:',
      bulletPoints: [
        'Sales: ${_peso(snap.totalRevenue)} (${snap.txCount} txns) • Profit: ${_peso(snap.totalProfit)} (${margin.toStringAsFixed(1)}%)',
        'Top Seller: $topName',
        'Inventory: ${snap.totalProducts} items • Value: ${_peso(snap.totalStockValue, decimals: 0)} (${snap.outOfStockProducts.length} out, ${snap.lowStockProducts.length} low)',
        'Customer Debts: ${_peso(snap.totalUnpaidUtang)} (${snap.overdueUtangCount} overdue) • Supplier Payables: ${_peso(snap.totalSupplierPayables)}',
        'E-Wallet Float: ${_peso(snap.ewalletFloat)} • Cash Drawer: ${_peso(snap.cashDrawer)} • Fees: +${_peso(snap.periodEwalletFees)}',
      ],
      rawQuery: prompt,
    );
  }

  Future<AssistantResponse> _handleTopSellers(String prompt, {required bool isTaglish}) async {
    final lower = prompt.toLowerCase();
    final hasExplicitPeriod = _matchesAny(lower, const ['today', 'ngayon', 'yesterday', 'kahapon', 'month', 'buwan']);
    final period = hasExplicitPeriod
        ? _parsePeriod(prompt)
        : (
            start: DateTime.now().subtract(const Duration(days: 6)),
            end: null,
            labelEn: 'Last 7 Days',
            labelFil: 'Huling 7 Araw',
          );
    final snap = await db.getStoreReportSnapshot(startDate: period.start);

    if (snap.topSellers.isEmpty) {
      return AssistantResponse(
        intent: AssistantIntent.topSellers,
        title: isTaglish ? 'Pinakamabentang Paninda (${period.labelFil})' : 'Top Sellers (${period.labelEn})',
        answer: isTaglish
            ? 'Wala pang naitalang benta para sa ${period.labelFil}.'
            : 'No product sales recorded yet for ${period.labelEn}.',
        rawQuery: prompt,
      );
    }

    final bullets = snap.topSellers.take(5).toList().asMap().entries.map((entry) {
      final i = entry.key + 1;
      final item = entry.value;
      return isTaglish
          ? '#$i ${item.name} — ${item.unitsSold.toStringAsFixed(0)} nabenta (${_peso(item.revenue)})'
          : '#$i ${item.name} — ${item.unitsSold.toStringAsFixed(0)} sold (${_peso(item.revenue)})';
    }).toList();

    return AssistantResponse(
      intent: AssistantIntent.topSellers,
      title: isTaglish ? 'Pinakamabentang Paninda (${period.labelFil})' : 'Top Sellers (${period.labelEn})',
      answer: isTaglish
          ? 'Narito ang top ${bullets.length} na pinakamabenta sa ${period.labelFil}:'
          : 'Here are your top ${bullets.length} best-selling items for ${period.labelEn}:',
      bulletPoints: bullets,
      rawQuery: prompt,
    );
  }

  Future<AssistantResponse> _handleSlowMovers(String prompt, {required bool isTaglish}) async {
    final start = DateTime.now().subtract(const Duration(days: 29));
    final snap = await db.getStoreReportSnapshot(startDate: start);

    if (snap.slowMovers.isEmpty) {
      return AssistantResponse(
        intent: AssistantIntent.slowMovers,
        title: isTaglish ? 'Matumal na Paninda (30 Araw)' : 'Slow Movers (Last 30 Days)',
        answer: isTaglish
            ? 'Maganda ang galaw ng lahat ng paninda sa nakaraang 30 araw.'
            : 'All stocked products have healthy movement over the last 30 days.',
        rawQuery: prompt,
      );
    }

    final bullets = snap.slowMovers.take(5).map((item) {
      return isTaglish
          ? '${item.name} — ${item.unitsSold.toStringAsFixed(0)} lang nabenta (${_peso(item.revenue)})'
          : '${item.name} — ${item.unitsSold.toStringAsFixed(0)} sold (${_peso(item.revenue)})';
    }).toList();

    return AssistantResponse(
      intent: AssistantIntent.slowMovers,
      title: isTaglish ? 'Matumal na Paninda (30 Araw)' : 'Slow Movers (Last 30 Days)',
      answer: isTaglish
          ? 'Ito ang ${bullets.length} na pinakamatumal sa nakaraang 30 araw (maaaring i-promo o bawasan ang restock):'
          : 'These ${bullets.length} items had the lowest sales in the last 30 days (consider discounting or ordering less):',
      bulletPoints: bullets,
      rawQuery: prompt,
    );
  }

  Future<AssistantResponse> _handleInventoryValue(String prompt, {required bool isTaglish}) async {
    final snap = await db.getStoreReportSnapshot(startDate: DateTime.now());
    final products = snap.allProducts;

    double totalCostValue = 0.0;
    Product? bestMarginProduct;
    double bestMarginPct = -1;

    for (final p in products) {
      totalCostValue += p.costPrice * p.currentStock;
      if (p.sellingPrice > 0 && p.costPrice > 0) {
        final pct = ((p.sellingPrice - p.costPrice) / p.sellingPrice) * 100;
        if (pct > bestMarginPct) {
          bestMarginPct = pct;
          bestMarginProduct = p;
        }
      }
    }

    final estPotentialProfit = snap.totalStockValue - totalCostValue;

    if (isTaglish) {
      return AssistantResponse(
        intent: AssistantIntent.inventoryValue,
        title: 'Halaga ng Imbentaryo at Puhunan',
        answer: 'May kabuuang ${snap.totalProducts} paninda sa iyong catalog ngayon:',
        bulletPoints: [
          'Kabuuang Halaga (Retail): ${_peso(snap.totalStockValue)}',
          'Kabuuang Puhunan (Cost): ${_peso(totalCostValue)}',
          'Potensyal na Tubo kapag naubos: ${_peso(estPotentialProfit)}',
          'Stock Alerts: ${snap.outOfStockProducts.length} ubos • ${snap.lowStockProducts.length} paubos',
          if (bestMarginProduct != null)
            'Pinakamataas na Margin: ${bestMarginProduct.name} (${bestMarginPct.toStringAsFixed(0)}%)',
        ],
        rawQuery: prompt,
      );
    }

    return AssistantResponse(
      intent: AssistantIntent.inventoryValue,
      title: 'Inventory Valuation & Capital',
      answer: 'You currently have ${snap.totalProducts} products in your catalog:',
      bulletPoints: [
        'Total Stock Value (Retail): ${_peso(snap.totalStockValue)}',
        'Total Capital Invested (Cost): ${_peso(totalCostValue)}',
        'Potential Gross Profit: ${_peso(estPotentialProfit)}',
        'Stock Alerts: ${snap.outOfStockProducts.length} out of stock • ${snap.lowStockProducts.length} low stock',
        if (bestMarginProduct != null)
          'Highest Margin Item: ${bestMarginProduct.name} (${bestMarginPct.toStringAsFixed(0)}%)',
      ],
      rawQuery: prompt,
    );
  }

  Future<AssistantResponse> _handleExpiringItems(String prompt, {required bool isTaglish}) async {
    Map<String, String> expiryMap = {};
    try {
      final raw = await _expiryStorage.read(key: _expiryStorageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        expiryMap = decoded.map((k, v) => MapEntry(k, v.toString()));
      }
    } catch (_) {}

    if (expiryMap.isEmpty) {
      return AssistantResponse(
        intent: AssistantIntent.expiringItems,
        title: isTaglish ? 'Walang Naka-set na Expiry Date' : 'No Expiry Dates Tracked',
        answer: isTaglish
            ? 'Wala pang paninda na may naka-set na expiry date. Maaari kang maglagay ng expiry sa Inventory -> Edit Product.'
            : 'No products have expiry dates set yet. Add expiry dates via Inventory -> Edit Product to enable FEFO alerts.',
        rawQuery: prompt,
      );
    }

    final products = await db.watchAllProducts().first;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final alerts = <(Product, int)>[];

    for (final p in products) {
      final iso = expiryMap[p.id];
      if (iso == null) continue;
      final dt = DateTime.tryParse(iso);
      if (dt == null) continue;
      final daysLeft = DateTime(dt.year, dt.month, dt.day).difference(today).inDays;
      if (daysLeft <= 14) {
        alerts.add((p, daysLeft));
      }
    }

    alerts.sort((a, b) => a.$2.compareTo(b.$2));

    if (alerts.isEmpty) {
      return AssistantResponse(
        intent: AssistantIntent.expiringItems,
        title: isTaglish ? 'Ligtas ang Expiry ng Lahat ✅' : 'No Expiring Items Soon ✅',
        answer: isTaglish
            ? 'Walang paninda na malapit ma-expire sa loob ng susunod na 14 araw.'
            : 'No tracked products are expiring within the next 14 days.',
        rawQuery: prompt,
      );
    }

    final bullets = alerts.take(8).map((entry) {
      final p = entry.$1;
      final d = entry.$2;
      if (d < 0) {
        return isTaglish
            ? '${p.name}: EXPIRED na (${d.abs()} araw na nakalipas) • ${p.currentStock.toStringAsFixed(0)} ${p.unit}'
            : '${p.name}: EXPIRED (${d.abs()}d ago) • ${p.currentStock.toStringAsFixed(0)} ${p.unit}';
      }
      if (d == 0) {
        return isTaglish
            ? '${p.name}: Mag-e-expire NGAYON • ${p.currentStock.toStringAsFixed(0)} ${p.unit}'
            : '${p.name}: Expires TODAY • ${p.currentStock.toStringAsFixed(0)} ${p.unit}';
      }
      return isTaglish
          ? '${p.name}: $d araw na lang • ${p.currentStock.toStringAsFixed(0)} ${p.unit}'
          : '${p.name}: ${d}d left • ${p.currentStock.toStringAsFixed(0)} ${p.unit}';
    }).toList();

    return AssistantResponse(
      intent: AssistantIntent.expiringItems,
      title: isTaglish ? 'Mga Panindang Malapit Ma-expire (FEFO)' : 'Expiring Items Alert (FEFO)',
      answer: isTaglish
          ? 'May ${alerts.length} na paninda na expired o malapit nang ma-expire (unahing ibenta):'
          : '${alerts.length} tracked item(s) are expired or expiring within 14 days (sell first):',
      bulletPoints: bullets,
      rawQuery: prompt,
    );
  }

  Future<AssistantResponse> _handleTopDebtors(String prompt, {required bool isTaglish}) async {
    final debtors = await db.getTopDebtors(limit: 5);
    if (debtors.isEmpty) {
      return AssistantResponse(
        intent: AssistantIntent.topDebtors,
        title: isTaglish ? 'Walang May Utang' : 'No Active Debts',
        answer: isTaglish
            ? 'Magandang balita! Walang aktibong may utang sa iyong talaan ngayon.'
            : 'Great news! You have no unpaid customer debts right now.',
        rawQuery: prompt,
      );
    }

    final totalDue = debtors.fold(0.0, (sum, d) => sum + d.remainingBalance);
    final bullets = debtors.map((d) {
      final phone = d.customerPhone != null && d.customerPhone!.isNotEmpty
          ? ' (${d.customerPhone})'
          : '';
      return '${d.customerName}: ${_peso(d.remainingBalance)}$phone';
    }).toList();

    return AssistantResponse(
      intent: AssistantIntent.topDebtors,
      title: isTaglish ? 'Mga May Pinakamalaking Utang' : 'Top Customer Debts',
      answer: isTaglish
          ? 'May kabuuang ${_peso(totalDue)} ang sisingilin sa top ${debtors.length} na may utang:'
          : 'Total collectible of ${_peso(totalDue)} across your top ${debtors.length} borrowers:',
      bulletPoints: bullets,
      rawQuery: prompt,
    );
  }

  Future<AssistantResponse> _handleLowStock(String prompt, {required bool isTaglish}) async {
    final lowStock = await db.getLowStockProducts(threshold: 5.0);
    if (lowStock.isEmpty) {
      return AssistantResponse(
        intent: AssistantIntent.lowStock,
        title: isTaglish ? 'Sapat ang Lahat ng Stock' : 'All Stock Levels Healthy',
        answer: isTaglish
            ? 'Walang paninda na mababa sa 5 piraso. Kumpleto ang supply ng tindahan!'
            : 'No products are below 5 units. Your store shelves are well-stocked!',
        rawQuery: prompt,
      );
    }

    final outCount = lowStock.where((p) => p.currentStock <= 0).length;
    final bullets = lowStock.take(8).map((p) {
      if (p.currentStock <= 0) {
        return isTaglish ? '${p.name}: UBOS NA (0 ${p.unit})' : '${p.name}: OUT OF STOCK (0 ${p.unit})';
      }
      return isTaglish
          ? '${p.name}: ${p.currentStock.toStringAsFixed(0)} ${p.unit} na lang'
          : '${p.name}: ${p.currentStock.toStringAsFixed(0)} ${p.unit} left';
    }).toList();

    return AssistantResponse(
      intent: AssistantIntent.lowStock,
      title: isTaglish ? 'Mababang Stock na Paninda' : 'Low & Out-of-Stock Items',
      answer: isTaglish
          ? 'May ${lowStock.length} paninda na kailangan i-restock ($outCount ubos na):'
          : '${lowStock.length} item(s) need restocking ($outCount out of stock):',
      bulletPoints: bullets,
      rawQuery: prompt,
    );
  }

  Future<AssistantResponse> _handleSalesSummary(String prompt, {required bool isTaglish}) async {
    final period = _parsePeriod(prompt);
    final summary = await db.getSalesSummaryForAssistant(
      startDate: period.start,
      endDate: period.end ?? DateTime.now(),
    );
    final periodName = isTaglish ? period.labelFil : period.labelEn;

    if (summary.totalSalesCount == 0) {
      return AssistantResponse(
        intent: AssistantIntent.salesSummary,
        title: isTaglish ? 'Buod ng Benta ($periodName)' : 'Sales Summary ($periodName)',
        answer: isTaglish
            ? 'Wala pang naitalang benta para sa $periodName.'
            : 'No sales recorded yet for $periodName.',
        rawQuery: prompt,
      );
    }

    final margin = summary.totalRevenue > 0
        ? (summary.totalProfit / summary.totalRevenue) * 100
        : 0.0;

    final bullets = isTaglish
        ? [
            'Kabuuang Benta: ${_peso(summary.totalRevenue)} (${summary.totalSalesCount} transaksyon)',
            'Tinatayang Tubo: ${_peso(summary.totalProfit)} (${margin.toStringAsFixed(1)}% margin)',
            'Benta sa Cash: ${_peso(summary.cashRevenue)}',
            'Benta sa E-Wallet: ${_peso(summary.gcashRevenue)}',
          ]
        : [
            'Total Revenue: ${_peso(summary.totalRevenue)} (${summary.totalSalesCount} transactions)',
            'Estimated Profit: ${_peso(summary.totalProfit)} (${margin.toStringAsFixed(1)}% margin)',
            'Cash Sales: ${_peso(summary.cashRevenue)}',
            'E-Wallet Sales: ${_peso(summary.gcashRevenue)}',
          ];

    return AssistantResponse(
      intent: AssistantIntent.salesSummary,
      title: isTaglish ? 'Buod ng Benta ($periodName)' : 'Sales Summary ($periodName)',
      answer: isTaglish
          ? 'Narito ang buod ng benta at tubo para sa $periodName:'
          : 'Here is your sales and profit breakdown for $periodName:',
      bulletPoints: bullets,
      rawQuery: prompt,
    );
  }

  Future<AssistantResponse> _handleGcashProfit(String prompt, {required bool isTaglish}) async {
    final period = _parsePeriod(prompt);
    final summary = await db.getGcashProfitSummaryForAssistant(startDate: period.start);
    final balance = await db.watchDualFloatBalance().first;
    final periodName = isTaglish ? period.labelFil : period.labelEn;

    final bullets = isTaglish
        ? [
            'E-Wallet Float: ${_peso(balance.gcashFloat)} • Cash Drawer: ${_peso(balance.cashDrawer)}',
            'Kinita sa Service Fee ($periodName): +${_peso(summary.totalFees)}',
            'Cash-In: ${summary.cashInCount} (${_peso(summary.cashInVolume)})',
            'Cash-Out: ${summary.cashOutCount} (${_peso(summary.cashOutVolume)})',
            'Store QR Payments: ${summary.storePaymentCount} (${_peso(summary.storePaymentVolume)})',
          ]
        : [
            'E-Wallet Float: ${_peso(balance.gcashFloat)} • Cash Drawer: ${_peso(balance.cashDrawer)}',
            'Service Fees Earned ($periodName): +${_peso(summary.totalFees)}',
            'Cash-In: ${summary.cashInCount} (${_peso(summary.cashInVolume)})',
            'Cash-Out: ${summary.cashOutCount} (${_peso(summary.cashOutVolume)})',
            'Store QR Payments: ${summary.storePaymentCount} (${_peso(summary.storePaymentVolume)})',
          ];

    return AssistantResponse(
      intent: AssistantIntent.gcashProfit,
      title: isTaglish ? 'E-Wallet Float & Fees ($periodName)' : 'E-Wallet Float & Fees ($periodName)',
      answer: isTaglish
          ? 'Kabuuang +${_peso(summary.totalFees)} ang kinita sa E-Wallet fees ($periodName):'
          : 'You earned +${_peso(summary.totalFees)} in E-Wallet service fees ($periodName):',
      bulletPoints: bullets,
      rawQuery: prompt,
    );
  }

  Future<AssistantResponse> _handleSupplierPayables(String prompt, {required bool isTaglish}) async {
    final payables = await db.getUpcomingPayables(limit: 5);
    if (payables.isEmpty) {
      return AssistantResponse(
        intent: AssistantIntent.supplierPayables,
        title: isTaglish ? 'Walang Utang sa Bodega' : 'No Supplier Payables',
        answer: isTaglish
            ? 'Walang nakabinbing bayarin sa mga delivery van o ahente.'
            : 'You have no pending supplier or delivery invoices right now.',
        rawQuery: prompt,
      );
    }

    final totalUnpaid = payables.fold(0.0, (sum, p) => sum + (p.totalAmount - p.paidAmount));
    final bullets = payables.map((p) {
      final rem = p.totalAmount - p.paidAmount;
      return '${p.supplierName}: ${_peso(rem)} (Due: ${p.dueDate.month}/${p.dueDate.day}/${p.dueDate.year})';
    }).toList();

    return AssistantResponse(
      intent: AssistantIntent.supplierPayables,
      title: isTaglish ? 'Mga Bayarin sa Bodega / Supplier' : 'Supplier Payables',
      answer: isTaglish
          ? 'May kabuuang ${_peso(totalUnpaid)} na dapat bayaran sa darating na mga araw:'
          : 'You have ${_peso(totalUnpaid)} in upcoming supplier invoices:',
      bulletPoints: bullets,
      rawQuery: prompt,
    );
  }

  Future<AssistantResponse> _handleGeneralHelp(String prompt, {required bool isTaglish}) async {
    if (isTaglish) {
      return AssistantResponse(
        intent: AssistantIntent.generalHelp,
        title: 'TindaBot AI (100% Offline)',
        answer: 'Maaari mo akong tanungin sa Taglish o Ingles tungkol sa iyong tindahan:',
        bulletPoints: const [
          '"Kumusta ang tindahan?" — Kabuuang ulat at analytics',
          '"Benta ngayon / kahapon / linggo / buwan" — Sales at tubo',
          '"Pinakamabenta" o "Matumal" — Top sellers at slow movers',
          '"Halaga ng stock" o "Kulang na stock" — Inventory at puhunan',
          '"Malapit ma-expire" — FEFO expiry alerts',
          '"Sino may utang?" o "Utang sa bodega" — Collectibles at payables',
          '"Tubo sa GCash" — E-Wallet float, cash drawer at fees',
        ],
        rawQuery: prompt,
      );
    }

    return AssistantResponse(
      intent: AssistantIntent.generalHelp,
      title: 'TindaBot AI (100% Offline)',
      answer: 'Ask me anything about your store in English or Filipino:',
      bulletPoints: const [
        '"Store overview" — Full quick analytics snapshot',
        '"Sales today / yesterday / this week / this month" — Revenue & profit',
        '"Top sellers" or "Slow movers" — Best & least selling items',
        '"Stock value" or "Low stock" — Inventory capital & restock alerts',
        '"Expiring items" — FEFO expiry alerts',
        '"Who owes me?" or "Supplier payables" — Debts & invoices',
        '"GCash fees" or "E-Wallet float" — Float, drawer & fee profit',
      ],
      rawQuery: prompt,
    );
  }

  Future<AssistantResponse> _handleUnknown(String prompt, {required bool isTaglish}) async {
    if (isTaglish) {
      return AssistantResponse(
        intent: AssistantIntent.unknown,
        title: 'Paumanhin, paki-linaw ang tanong',
        answer: 'Pumili sa mga quick chip sa itaas o subukan ang isa sa mga ito:',
        bulletPoints: const [
          'Subukan: "Kumusta ang tindahan?"',
          'Subukan: "Benta ngayon" o "Benta ngayong linggo"',
          'Subukan: "Pinakamabenta" o "Matumal"',
          'Subukan: "Kulang na stock" o "Malapit ma-expire"',
          'Subukan: "Sino may utang?" o "Tubo sa GCash"',
        ],
        rawQuery: prompt,
      );
    }

    return AssistantResponse(
      intent: AssistantIntent.unknown,
      title: 'I didn’t quite catch that',
      answer: 'Tap a quick suggestion chip above or try asking:',
      bulletPoints: const [
        'Try: "Store overview"',
        'Try: "Sales today" or "Sales this week"',
        'Try: "Top sellers" or "Slow movers"',
        'Try: "Low stock" or "Expiring items"',
        'Try: "Who owes me?" or "GCash fees"',
      ],
      rawQuery: prompt,
    );
  }
}
