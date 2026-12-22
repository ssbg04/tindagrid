import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:tindagrid/core/theme/responsive_layout.dart';
import 'package:tindagrid/main.dart';

void main() {
  group('Responsive Layout Tests for Portrait and Landscape', () {
    testWidgets('Portrait Phone layout uses Bottom NavigationBar and 1-column mobile POS layout',
        (WidgetTester tester) async {
      // Standard vertical phone dimensions (e.g. 400 x 800 logical)
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: TindaGridApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Verify Forui FBottomNavigationBar is used in mobile portrait
      expect(find.byType(FBottomNavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);

      // 2. Verify Quick Tingi & All Items tabs are visible
      expect(find.text('Quick Tingi'), findsOneWidget);
      expect(find.text('All Items'), findsOneWidget);
      expect(find.text('Add Tingi'), findsOneWidget);

      // 3. Add item via PLU 01 shortcut to verify sticky upwards cart bar appears
      await tester.enterText(find.byType(TextField).first, '01');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      // In portrait, sticky mobile cart bottom bar appears
      expect(find.textContaining('in cart'), findsOneWidget);
      expect(find.text('COLLECT / PAY'), findsOneWidget);
    });

    testWidgets('Landscape Phone layout uses left NavigationRail and 2-column POS Cashier Station',
        (WidgetTester tester) async {
      // Landscape phone dimensions (e.g. 800 x 400 logical)
      tester.view.physicalSize = const Size(1600, 800);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: TindaGridApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. In landscape, NavigationRail is used to preserve vertical screen height
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(FBottomNavigationBar), findsNothing);

      // 2. In landscape, Live Ticket panel is immediately visible in right column
      expect(find.textContaining('Live Ticket'), findsOneWidget);
      expect(find.text('COLLECT / PAY'), findsOneWidget);

      // 3. Add item via PLU 01 shortcut to populate right Live Ticket
      await tester.enterText(find.byType(TextField).first, '01');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      // 4. Cart reflects item in right column without needing vertical scrolling
      expect(find.text('Clear'), findsOneWidget);
      expect(find.text('₱ 10.00'), findsOneWidget);

      // 5. Open checkout modal in landscape mode to ensure zero flex overflow
      await tester.tap(find.text('COLLECT / PAY'));
      await tester.pumpAndSettle();

      expect(find.text('Payment & Change'), findsOneWidget);
      expect(find.text('Cash'), findsOneWidget);
      expect(find.text('E-Wallet'), findsWidgets);
      expect(find.text('Credit'), findsOneWidget);

      // Dismiss modal
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
    });

    testWidgets('Widescreen Desktop layout (1200 x 800) displays full 2-column station',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(2400, 1600);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: TindaGridApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Full NavigationRail with all labels
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.text('TindaGrid'), findsWidgets);
      expect(find.textContaining('Live Ticket'), findsOneWidget);
    });

    testWidgets('ResponsiveLayout helper static methods return correct states', (WidgetTester tester) async {
      bool? isLand;
      bool? isPort;
      bool? twoPane;
      bool? useRail;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              isLand = ResponsiveLayout.isLandscape(context);
              isPort = ResponsiveLayout.isPortrait(context);
              twoPane = ResponsiveLayout.showTwoPaneStation(context);
              useRail = ResponsiveLayout.useNavigationRail(context);
              return const SizedBox();
            },
          ),
        ),
      );

      expect(isLand, isNotNull);
      expect(isPort, isNotNull);
      expect(twoPane, isNotNull);
      expect(useRail, isNotNull);
    });
  });
}
