import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/constants/app_colors.dart';
import 'core/localization/language_provider.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/frost_surface.dart';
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

  // Keep POS mounted so cashier cart never resets; mount other tabs lazily to save RAM.
  static const Widget _posScreen = PosDashboardScreen(isEmbeddedInNav: true);

  Widget _buildActiveSecondaryScreen() {
    switch (_currentIndex) {
      case 1:
        return const InventoryScreen();
      case 2:
        return const DebtsScreen();
      case 3:
        return const GcashScreen();
      case 4:
        return const SettingsScreen();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildBody() {
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: _currentIndex != 0,
          child: TickerMode(
            enabled: _currentIndex == 0,
            child: _posScreen,
          ),
        ),
        if (_currentIndex != 0)
          Positioned.fill(
            child: _buildActiveSecondaryScreen(),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.watch(stringsProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final useRail = ResponsiveLayout.useNavigationRail(context);
    final isShortScreen =
        ResponsiveLayout.isShortLandscape(context) || MediaQuery.of(context).size.height < 520;

    final railLabelStyle = Theme.of(context).textTheme.titleSmall?.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w700,
    );

    if (useRail) {
      return Scaffold(
        body: Row(
          children: [
            FrostSurface(
              border: Border(right: BorderSide(color: borderColor, width: 1.0)),
              child: NavigationRail(
                backgroundColor: Colors.transparent,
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
                              style: railLabelStyle?.copyWith(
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
                    label: Text(tr.navPos, style: railLabelStyle),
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
                    label: Text(tr.navInventory, style: railLabelStyle),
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
                    label: Text(tr.navDebts, style: railLabelStyle),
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
                    label: Text(tr.navGcash, style: railLabelStyle),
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
                    label: Text(tr.navSettings, style: railLabelStyle),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _buildBody(),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: _buildBody(),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: FrostSurface(
            borderRadius: BorderRadius.circular(22),
            child: NavigationBar(
              height: 58,
              selectedIndex: _currentIndex,
              onDestinationSelected: (index) => setState(() => _currentIndex = index),
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.point_of_sale_outlined, size: 20),
                  selectedIcon: const Icon(Icons.point_of_sale_rounded, size: 20, color: AppColors.primary),
                  label: tr.navPos,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.inventory_2_outlined, size: 20),
                  selectedIcon: const Icon(Icons.inventory_2_rounded, size: 20, color: AppColors.primary),
                  label: tr.navInventory,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.menu_book_outlined, size: 20),
                  selectedIcon: const Icon(Icons.menu_book_rounded, size: 20, color: AppColors.primary),
                  label: tr.navDebts,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.account_balance_wallet_outlined, size: 20),
                  selectedIcon: const Icon(
                    Icons.account_balance_wallet_rounded,
                    size: 20,
                    color: AppColors.primary,
                  ),
                  label: tr.navGcash,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.settings_outlined, size: 20),
                  selectedIcon: const Icon(Icons.settings_rounded, size: 20, color: AppColors.primary),
                  label: tr.navSettings,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
