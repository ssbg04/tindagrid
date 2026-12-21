import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'core/constants/app_colors.dart';
import 'core/localization/language_provider.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/responsive_layout.dart';
import 'core/theme/theme_provider.dart';
import 'core/utils/web_storage_helper.dart';
import 'features/debts/debts_screen.dart';
import 'features/gcash/gcash_screen.dart';
import 'features/inventory/inventory_screen.dart';
import 'features/pos/pos_screen.dart';
import 'features/settings/settings_screen.dart';

export 'features/pos/cart_item.dart';
export 'features/pos/pos_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Storage Eviction Defense for Web PWA
  await WebStorageHelper.requestPersistentStorage();

  runApp(
    const ProviderScope(
      child: TindaGridApp(),
    ),
  );
}

class TindaGridApp extends ConsumerWidget {
  const TindaGridApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      title: 'TindaGrid',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      home: const MainNavigationShell(),
    );
  }
}

class MainNavigationShell extends ConsumerStatefulWidget {
  const MainNavigationShell({super.key});

  @override
  ConsumerState<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends ConsumerState<MainNavigationShell> {
  int _currentIndex = 0;

  final List<Widget> _screens = const [
    PosDashboardScreen(isEmbeddedInNav: true),
    InventoryScreen(),
    DebtsScreen(),
    GcashScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final tr = ref.watch(stringsProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final useRail = ResponsiveLayout.useNavigationRail(context);
    final isShortScreen =
        ResponsiveLayout.isShortLandscape(context) || MediaQuery.of(context).size.height < 520;

    if (useRail) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              backgroundColor: isLight ? AppColors.surfaceLight : AppColors.surfaceDark,
              selectedIndex: _currentIndex,
              onDestinationSelected: (index) => setState(() => _currentIndex = index),
              labelType:
                  isShortScreen ? NavigationRailLabelType.none : NavigationRailLabelType.all,
              minWidth: isShortScreen ? 60 : 78,
              leading: Padding(
                padding: EdgeInsets.symmetric(vertical: isShortScreen ? 8 : 14),
                child: isShortScreen
                    ? Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.storefront_rounded,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      )
                    : Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.primaryLight,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.storefront_rounded,
                              color: AppColors.primary,
                              size: 24,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'TindaGrid',
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
              ),
              destinations: [
                NavigationRailDestination(
                  icon: Tooltip(
                    message: tr.navPos,
                    child: const Icon(Icons.point_of_sale_outlined),
                  ),
                  selectedIcon: Tooltip(
                    message: tr.navPos,
                    child: const Icon(Icons.point_of_sale_rounded, color: AppColors.primary),
                  ),
                  label: Text(
                    tr.navPos,
                    style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
                NavigationRailDestination(
                  icon: Tooltip(
                    message: tr.navInventory,
                    child: const Icon(Icons.inventory_2_outlined),
                  ),
                  selectedIcon: Tooltip(
                    message: tr.navInventory,
                    child: const Icon(Icons.inventory_2_rounded, color: AppColors.primary),
                  ),
                  label: Text(
                    tr.navInventory,
                    style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
                NavigationRailDestination(
                  icon: Tooltip(
                    message: tr.navDebts,
                    child: const Icon(Icons.menu_book_outlined),
                  ),
                  selectedIcon: Tooltip(
                    message: tr.navDebts,
                    child: const Icon(Icons.menu_book_rounded, color: AppColors.primary),
                  ),
                  label: Text(
                    tr.navDebts,
                    style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
                NavigationRailDestination(
                  icon: Tooltip(
                    message: tr.navGcash,
                    child: const Icon(Icons.account_balance_wallet_outlined),
                  ),
                  selectedIcon: Tooltip(
                    message: tr.navGcash,
                    child: const Icon(
                      Icons.account_balance_wallet_rounded,
                      color: AppColors.primary,
                    ),
                  ),
                  label: Text(
                    tr.navGcash,
                    style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
                NavigationRailDestination(
                  icon: Tooltip(
                    message: tr.navSettings,
                    child: const Icon(Icons.settings_outlined),
                  ),
                  selectedIcon: Tooltip(
                    message: tr.navSettings,
                    child: const Icon(Icons.settings_rounded, color: AppColors.primary),
                  ),
                  label: Text(
                    tr.navSettings,
                    style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            VerticalDivider(thickness: 1, width: 1, color: borderColor),
            Expanded(
              child: IndexedStack(
                index: _currentIndex,
                children: _screens,
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: borderColor, width: 0.8)),
        ),
        child: NavigationBar(
          height: 68,
          selectedIndex: _currentIndex,
          onDestinationSelected: (index) => setState(() => _currentIndex = index),
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.point_of_sale_outlined),
              selectedIcon: const Icon(Icons.point_of_sale_rounded, color: AppColors.primary),
              label: tr.navPos,
            ),
            NavigationDestination(
              icon: const Icon(Icons.inventory_2_outlined),
              selectedIcon: const Icon(Icons.inventory_2_rounded, color: AppColors.primary),
              label: tr.navInventory,
            ),
            NavigationDestination(
              icon: const Icon(Icons.menu_book_outlined),
              selectedIcon: const Icon(Icons.menu_book_rounded, color: AppColors.primary),
              label: tr.navDebts,
            ),
            NavigationDestination(
              icon: const Icon(Icons.account_balance_wallet_outlined),
              selectedIcon:
                  const Icon(Icons.account_balance_wallet_rounded, color: AppColors.primary),
              label: tr.navGcash,
            ),
            NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: const Icon(Icons.settings_rounded, color: AppColors.primary),
              label: tr.navSettings,
            ),
          ],
        ),
      ),
    );
  }
}
