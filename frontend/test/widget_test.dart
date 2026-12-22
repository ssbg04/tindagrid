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

    // 1. Verify Brand name and default English state on POS (without quick theme/lang/sync buttons)
    expect(find.text('TindaGrid'), findsOneWidget);
    expect(find.byIcon(Icons.dark_mode_outlined), findsNothing);
    expect(find.text('Synced'), findsNothing);

    // 2. Verify Android Navigation Bar destinations are present in English
    expect(find.text('POS'), findsOneWidget);
    expect(find.text('Inventory'), findsOneWidget);
    expect(find.text('Debts'), findsOneWidget);
    expect(find.text('E-Wallet'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    // 3. Test Navigation Bar Switch to Settings Screen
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

    // 4. Test Switching to Taglish via Settings button
    await tester.tap(find.text('Taglish'));
    await tester.pumpAndSettle();

    // Settings screen should update to Taglish labels
    expect(find.text('Pag-aayos ng Tindahan'), findsOneWidget);
    expect(find.text('Tema (Anyo ng Screen)'), findsOneWidget);
    expect(find.text('Piliin ang Wika'), findsOneWidget);
    expect(find.text('Paninda'), findsOneWidget);
    expect(find.text('Utang'), findsOneWidget);

    // 5. Navigate back to POS
    await tester.tap(find.text('POS'));
    await tester.pumpAndSettle();

    expect(find.text('MABILISANG TINGI (Walang Barcode — Pindutin Agad):'), findsOneWidget);
  });
}
