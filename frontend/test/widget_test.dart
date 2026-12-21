import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tindagrid/main.dart';

void main() {
  testWidgets('TindaGrid navigation, soft UI theme, and bilingual test', (WidgetTester tester) async {
    // Provide a standard phone screen size
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: TindaGridApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Verify Brand name and default English state on POS
    expect(find.text('TindaGrid'), findsOneWidget);
    expect(find.text('Synced'), findsOneWidget);

    // 2. Verify Android Navigation Bar destinations are present in English
    expect(find.text('POS'), findsOneWidget);
    expect(find.text('Inventory'), findsOneWidget);
    expect(find.text('Debts'), findsOneWidget);
    expect(find.text('GCash'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    // 3. Test 1-Tap Theme Toggle in AppBar (default Light -> Dark)
    final darkToggleIcon = find.byIcon(Icons.dark_mode_outlined);
    expect(darkToggleIcon, findsOneWidget);
    await tester.tap(darkToggleIcon);
    await tester.pumpAndSettle();

    // 4. Test 1-Tap Language Toggle in AppBar (English -> Taglish -> English)
    final langToggle = find.text('English');
    expect(langToggle, findsOneWidget);
    await tester.tap(langToggle);
    await tester.pumpAndSettle();

    expect(find.text('Naka-sync'), findsOneWidget);
    expect(find.text('Taglish'), findsOneWidget);
    expect(find.text('Paninda'), findsOneWidget);
    expect(find.text('Utang'), findsOneWidget);

    await tester.tap(find.text('Taglish'));
    await tester.pumpAndSettle();

    expect(find.text('Synced'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.text('Inventory'), findsOneWidget);
    expect(find.text('Debts'), findsOneWidget);

    // 5. Test Navigation Bar Switch to Settings Screen
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    // Settings screen should be visible with English labels & Theme controls
    expect(find.text('Store Settings'), findsOneWidget);
    expect(find.text('Display Theme'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('System'), findsOneWidget);
    expect(find.text('Display Language'), findsOneWidget);
    expect(find.text('Cloud Backup & Sync'), findsOneWidget);

    // Test Theme selection on Settings screen
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();

    // 6. Test Switching back to Taglish via Settings button
    await tester.tap(find.text('Taglish'));
    await tester.pumpAndSettle();

    // Settings screen should update to Taglish labels
    expect(find.text('Pag-aayos ng Tindahan'), findsOneWidget);
    expect(find.text('Tema (Anyo ng Screen)'), findsOneWidget);
    expect(find.text('Piliin ang Wika'), findsOneWidget);
    expect(find.text('Paninda'), findsOneWidget);
    expect(find.text('Utang'), findsOneWidget);

    // 7. Navigate back to POS
    await tester.tap(find.text('POS'));
    await tester.pumpAndSettle();

    expect(find.text('Naka-sync'), findsOneWidget);
    expect(find.text('MABILISANG TINGI (Walang Barcode — Pindutin Agad):'), findsOneWidget);
  });
}
