import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tindagrid/core/database/app_database.dart';
import 'package:tindagrid/features/pos/tingi_visual_grid.dart';

void main() {
  testWidgets('TingiVisualGrid shows only inventory tingi products and handles 1x, +5, +10 multipliers', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.forTesting(NativeDatabase.memory());

    final now = DateTime.now();
    await db.saveProduct(ProductsCompanion(
      id: const drift.Value('p-egg'),
      name: const drift.Value('Itlog (Fresh)'),
      category: const drift.Value('Tingi'),
      costPrice: const drift.Value(8.0),
      sellingPrice: const drift.Value(10.0),
      currentStock: const drift.Value(30.0),
      isTingi: const drift.Value(true),
      createdAt: drift.Value(now),
      updatedAt: drift.Value(now),
      isDeleted: const drift.Value(false),
    ));
    await db.saveProduct(ProductsCompanion(
      id: const drift.Value('p-ice'),
      name: const drift.Value('Yelo (Tube Ice)'),
      category: const drift.Value('Tingi'),
      costPrice: const drift.Value(3.0),
      sellingPrice: const drift.Value(5.0),
      currentStock: const drift.Value(20.0),
      isTingi: const drift.Value(true),
      createdAt: drift.Value(now),
      updatedAt: drift.Value(now),
      isDeleted: const drift.Value(false),
    ));
    await db.saveProduct(ProductsCompanion(
      id: const drift.Value('p-regular'),
      name: const drift.Value('Regular Non-Tingi'),
      category: const drift.Value('Snacks'),
      costPrice: const drift.Value(12.0),
      sellingPrice: const drift.Value(15.0),
      currentStock: const drift.Value(10.0),
      isTingi: const drift.Value(false),
      createdAt: drift.Value(now),
      updatedAt: drift.Value(now),
      isDeleted: const drift.Value(false),
    ));

    String? addedName;
    double? addedPrice;
    int? addedQty;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TingiVisualGrid(
                isTaglish: true,
                onAddTingi: (name, price, qty) {
                  addedName = name;
                  addedPrice = price;
                  addedQty = qty;
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Only inventory products with isTingi = true appear
    expect(find.text('Itlog (Fresh)'), findsOneWidget);
    expect(find.text('Yelo (Tube Ice)'), findsOneWidget);
    expect(find.text('Regular Non-Tingi'), findsNothing);
    expect(find.text('+ Tingi'), findsOneWidget);

    // 2. Default multiplier is 1x: tap Itlog
    await tester.tap(find.text('Itlog (Fresh)'));
    await tester.pumpAndSettle();

    expect(addedName, equals('Itlog (Fresh)'));
    expect(addedPrice, equals(10.0));
    expect(addedQty, equals(1));

    // 3. Tap +5 multiplier, then tap Yelo
    await tester.tap(find.text('+5'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Yelo (Tube Ice)'));
    await tester.pumpAndSettle();

    expect(addedName, equals('Yelo (Tube Ice)'));
    expect(addedPrice, equals(5.0));
    expect(addedQty, equals(5));

    // 4. Tap +10 multiplier, then tap Itlog
    await tester.tap(find.text('+10'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Itlog (Fresh)'));
    await tester.pumpAndSettle();

    expect(addedName, equals('Itlog (Fresh)'));
    expect(addedPrice, equals(10.0));
    expect(addedQty, equals(10));

    // Unmount widget and flush Drift's zero-duration stream cleanup timer
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.runAsync(() => db.close());
  });
}
