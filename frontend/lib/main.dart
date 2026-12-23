import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/auth/security_provider.dart';
import 'core/constants/app_colors.dart';
import 'core/database/app_database.dart';
import 'core/localization/language_provider.dart';
import 'core/sync/sync_provider.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/frost_surface.dart';
import 'core/theme/responsive_layout.dart';
import 'core/theme/theme_provider.dart';
import 'core/utils/feedback_helper.dart';
import 'core/utils/web_storage_helper.dart';
import 'features/debts/debts_screen.dart';
import 'features/gcash/gcash_screen.dart';
import 'features/inventory/inventory_screen.dart';
import 'features/pos/pos_screen.dart';
import 'features/settings/pin_lock_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/settings/store_profile_provider.dart';

export 'features/pos/cart_item.dart';
export 'features/pos/pos_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Unlock native 90Hz/120Hz display refresh rate & edge-to-edge system bars on Android
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } catch (_) {}
    try {
      await FlutterDisplayMode.setHighRefreshRate();
    } catch (_) {
      // Fallback safely on unsupported devices / emulators
    }
  }

  // Cap decoded bitmap RAM for low/midrange Android devices (default is 100 MB / 1000 images)
  PaintingBinding.instance.imageCache
    ..maximumSize = 40
    ..maximumSizeBytes = 20 << 20; // 20 MB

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
      builder: (context, child) {
        final isLight = Theme.of(context).brightness == Brightness.light;
        final overlayStyle = SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
          statusBarBrightness: isLight ? Brightness.light : Brightness.dark,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
          systemNavigationBarContrastEnforced: false,
        );
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: _AppSecurityGate(
            child: _GlobalUnfocusWrapper(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
      home: const MainNavigationShell(),
    );
  }
}

/// App-level security gate:
/// 1. Locks on cold launch & app resume from background when Store PIN is enabled.
/// 2. Tracks user pointer inactivity and auto-locks after configured timeout.
/// 3. Keeps underlying [MainNavigationShell] mounted so active POS cart is never lost.
class _AppSecurityGate extends ConsumerStatefulWidget {
  final Widget child;

  const _AppSecurityGate({required this.child});

  @override
  ConsumerState<_AppSecurityGate> createState() => _AppSecurityGateState();
}

class _AppSecurityGateState extends ConsumerState<_AppSecurityGate>
    with WidgetsBindingObserver {
  Timer? _inactivityTimer;
  bool _wasBackgrounded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _inactivityTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _resetInactivityTimer(SecurityState sec) {
    _inactivityTimer?.cancel();
    if (!sec.hasPin || sec.isLocked || sec.timeoutMinutes <= 0) return;
    _inactivityTimer = Timer(Duration(minutes: sec.timeoutMinutes), () {
      if (!mounted) return;
      ref.read(securityProvider.notifier).lockNow();
    });
  }

  @override
  void didHaveMemoryPressure() {
    // Release decoded bitmap cache immediately when Android OS reports low memory
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final sec = ref.read(securityProvider);
    if (!sec.hasPin) return;

    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (!sec.isAuthenticatingBiometrics) {
        _wasBackgrounded = true;
        _inactivityTimer?.cancel();
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_wasBackgrounded && !sec.isAuthenticatingBiometrics) {
        _wasBackgrounded = false;
        ref.read(securityProvider.notifier).lockNow();
      } else {
        _resetInactivityTimer(ref.read(securityProvider));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sec = ref.watch(securityProvider);

    ref.listen<SecurityState>(securityProvider, (prev, next) {
      if (!next.hasPin || next.isLocked || next.timeoutMinutes <= 0) {
        _inactivityTimer?.cancel();
      } else if (prev == null ||
          prev.isLocked != next.isLocked ||
          prev.timeoutMinutes != next.timeoutMinutes ||
          prev.hasPin != next.hasPin) {
        _resetInactivityTimer(next);
      }
    });

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _resetInactivityTimer(sec),
      child: Stack(
        children: [
          widget.child,
          if (sec.hasPin && sec.isLocked)
            const Positioned.fill(
              child: PinLockScreen(),
            ),
        ],
      ),
    );
  }
}

/// Global Android/Mobile focus manager:
/// 1. Tapping anywhere outside the active TextField immediately unfocuses & hides cursor.
/// 2. Dismissing soft keyboard (Android Back) or pressing Back while editing unfocuses cursor.
class _GlobalUnfocusWrapper extends StatefulWidget {
  final Widget child;

  const _GlobalUnfocusWrapper({required this.child});

  @override
  State<_GlobalUnfocusWrapper> createState() => _GlobalUnfocusWrapperState();
}

class _GlobalUnfocusWrapperState extends State<_GlobalUnfocusWrapper>
    with WidgetsBindingObserver {
  bool _wasKeyboardOpen = false;
  Timer? _keyboardCloseDebounce;
  Offset? _pointerDownPos;
  DateTime? _pointerDownTime;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _keyboardCloseDebounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool _hasEditableFocus() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null || focus.context == null) return false;
    final widget = focus.context!.widget;
    if (widget is EditableText) return true;
    return focus.context!.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  void didChangeMetrics() {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return;
    final bottomInset = views.first.viewInsets.bottom;

    if (bottomInset > 100) {
      _wasKeyboardOpen = true;
      _keyboardCloseDebounce?.cancel();
    } else if (bottomInset == 0 && _wasKeyboardOpen) {
      _keyboardCloseDebounce?.cancel();
      // Wait for Android keyboard hide animation to settle before unfocusing.
      _keyboardCloseDebounce = Timer(const Duration(milliseconds: 180), () {
        if (!mounted) return;
        final currentViews = WidgetsBinding.instance.platformDispatcher.views;
        if (currentViews.isNotEmpty && currentViews.first.viewInsets.bottom == 0) {
          _wasKeyboardOpen = false;
          if (_hasEditableFocus()) {
            FocusManager.instance.primaryFocus?.unfocus();
          }
        }
      });
    }
  }

  @override
  Future<bool> didPopRoute() async {
    if (_hasEditableFocus()) {
      FocusManager.instance.primaryFocus?.unfocus();
      return true;
    }
    return false;
  }

  void _handlePointerDown(PointerDownEvent event) {
    _pointerDownPos = event.position;
    _pointerDownTime = DateTime.now();
  }

  void _handlePointerUp(PointerUpEvent event) {
    final downPos = _pointerDownPos;
    final downTime = _pointerDownTime;
    _pointerDownPos = null;
    _pointerDownTime = null;

    if (!_hasEditableFocus() || downPos == null || downTime == null) return;

    // Never unfocus on long-press (selecting letters) or drag (moving selection handles / scrolling).
    final moved = (event.position - downPos).distance;
    final heldMs = DateTime.now().difference(downTime).inMilliseconds;
    if (moved > 12.0 || heldMs > 260) return;

    // Ignore taps inside the focused TextField or its selection handles / toolbar area.
    final focusCtx = FocusManager.instance.primaryFocus?.context;
    final focusRender = focusCtx?.findRenderObject();
    if (focusRender is RenderBox && focusRender.hasSize) {
      final topLeft = focusRender.localToGlobal(Offset.zero);
      final rect = (topLeft & focusRender.size).inflate(44.0);
      if (rect.contains(event.position)) {
        return;
      }
    }

    // Hit-test the view to avoid unfocusing when tapping another TextField / RenderEditable
    // or a TextSelectionToolbar overlay button (Copy / Cut / Paste / Select All).
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, event.position, event.viewId);
    for (final entry in result.path) {
      if (entry.target is RenderEditable) {
        return;
      }
      final debugName = entry.target.runtimeType.toString();
      if (debugName.contains('Selection') || debugName.contains('Toolbar')) {
        return;
      }
    }

    FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handlePointerDown,
      onPointerUp: _handlePointerUp,
      child: widget.child,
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

  late final Stream<bool> _hasLowStockStream;
  late final Stream<bool> _hasOverdueDebtStream;

  @override
  void initState() {
    super.initState();
    // Eagerly hydrate saved sound/haptics toggles on cold start before Settings is opened.
    ref.read(storeProfileProvider);
    final db = ref.read(databaseProvider);
    _hasLowStockStream = db.watchHasLowStock();
    _hasOverdueDebtStream = db.watchHasOverdueDebt();
  }

  void _selectTab(int index) {
    if (index == _currentIndex) return;
    FeedbackHelper.triggerSelectionClick();
    setState(() => _currentIndex = index);
  }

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
      fontSize: 12,
      fontWeight: FontWeight.w700,
    );
    final isExtendedRail = MediaQuery.of(context).size.width >= 1280 && !isShortScreen;

    if (useRail) {
      return Scaffold(
        body: Row(
          children: [
            FrostSurface(
              border: Border(right: BorderSide(color: borderColor, width: 1.0)),
              child: NavigationRail(
                extended: isExtendedRail,
                minExtendedWidth: 184,
                backgroundColor: Colors.transparent,
                indicatorColor: isLight
                    ? AppColors.primaryLight
                    : AppColors.primaryDark.withAlpha(42),
                selectedIndex: _currentIndex,
                onDestinationSelected: (index) => setState(() => _currentIndex = index),
                labelType: isExtendedRail
                    ? NavigationRailLabelType.none
                    : (isShortScreen
                        ? NavigationRailLabelType.none
                        : NavigationRailLabelType.all),
                minWidth: isShortScreen ? 60 : 78,
                leading: Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: isShortScreen ? 8 : 14,
                    horizontal: isExtendedRail ? 12 : 0,
                  ),
                  child: isExtendedRail
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: isLight
                                    ? AppColors.primaryLight
                                    : AppColors.surfaceMutedDark,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.storefront_rounded,
                                color: isLight ? AppColors.primary : AppColors.primaryDark,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'TindaGrid',
                              style: railLabelStyle?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                color: isLight ? AppColors.primary : AppColors.primaryDark,
                              ),
                            ),
                          ],
                        )
                      : isShortScreen
                          ? Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: isLight
                                    ? AppColors.primaryLight
                                    : AppColors.surfaceMutedDark,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.storefront_rounded,
                                color: isLight ? AppColors.primary : AppColors.primaryDark,
                                size: 20,
                              ),
                            )
                          : Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: isLight
                                        ? AppColors.primaryLight
                                        : AppColors.surfaceMutedDark,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    Icons.storefront_rounded,
                                    color: isLight ? AppColors.primary : AppColors.primaryDark,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'TindaGrid',
                                  style: railLabelStyle?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                    color: isLight ? AppColors.primary : AppColors.primaryDark,
                                  ),
                                ),
                              ],
                            ),
                ),
                destinations: [
                  NavigationRailDestination(
                    icon: const Icon(Icons.point_of_sale_outlined, size: 20),
                    selectedIcon: Icon(
                      Icons.point_of_sale_rounded,
                      size: 20,
                      color: isLight ? AppColors.primary : AppColors.primaryDark,
                    ),
                    label: Text(tr.navPos, style: railLabelStyle),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.inventory_2_outlined, size: 20),
                    selectedIcon: Icon(
                      Icons.inventory_2_rounded,
                      size: 20,
                      color: isLight ? AppColors.primary : AppColors.primaryDark,
                    ),
                    label: Text(tr.navInventory, style: railLabelStyle),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.menu_book_outlined, size: 20),
                    selectedIcon: Icon(
                      Icons.menu_book_rounded,
                      size: 20,
                      color: isLight ? AppColors.primary : AppColors.primaryDark,
                    ),
                    label: Text(tr.navDebts, style: railLabelStyle),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.account_balance_wallet_outlined, size: 20),
                    selectedIcon: Icon(
                      Icons.account_balance_wallet_rounded,
                      size: 20,
                      color: isLight ? AppColors.primary : AppColors.primaryDark,
                    ),
                    label: Text(tr.navGcash, style: railLabelStyle),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.settings_outlined, size: 20),
                    selectedIcon: Icon(
                      Icons.settings_rounded,
                      size: 20,
                      color: isLight ? AppColors.primary : AppColors.primaryDark,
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

    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 100;
    final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;

    return Scaffold(
      body: RepaintBoundary(child: _buildBody()),
      bottomNavigationBar: keyboardOpen
          ? null
          : RepaintBoundary(
              child: FrostSurface(
                border: Border(top: BorderSide(color: borderColor, width: 1.0)),
                child: NavigationBar(
                  height: 60,
                  elevation: 0,
                  animationDuration: Duration.zero,
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  indicatorColor: isLight
                      ? AppColors.primaryLight
                      : AppColors.surfaceMutedDark,
                  selectedIndex: _currentIndex,
                  onDestinationSelected: _selectTab,
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                  destinations: [
                    NavigationDestination(
                      icon: const Icon(Icons.point_of_sale_outlined, size: 21),
                      selectedIcon: Icon(Icons.point_of_sale_rounded, size: 21, color: accentColor),
                      label: tr.navPos,
                    ),
                    NavigationDestination(
                      icon: StreamBuilder<bool>(
                        stream: _hasLowStockStream,
                        initialData: false,
                        builder: (_, snap) {
                          return _NavBadgeIcon(
                            icon: Icons.inventory_2_outlined,
                            showDot: snap.data ?? false,
                            dotColor: AppColors.warning,
                          );
                        },
                      ),
                      selectedIcon: StreamBuilder<bool>(
                        stream: _hasLowStockStream,
                        initialData: false,
                        builder: (_, snap) {
                          return _NavBadgeIcon(
                            icon: Icons.inventory_2_rounded,
                            color: accentColor,
                            showDot: snap.data ?? false,
                            dotColor: AppColors.warning,
                          );
                        },
                      ),
                      label: tr.navInventory,
                    ),
                    NavigationDestination(
                      icon: StreamBuilder<bool>(
                        stream: _hasOverdueDebtStream,
                        initialData: false,
                        builder: (_, snap) {
                          return _NavBadgeIcon(
                            icon: Icons.menu_book_outlined,
                            showDot: snap.data ?? false,
                            dotColor: AppColors.alert,
                          );
                        },
                      ),
                      selectedIcon: StreamBuilder<bool>(
                        stream: _hasOverdueDebtStream,
                        initialData: false,
                        builder: (_, snap) {
                          return _NavBadgeIcon(
                            icon: Icons.menu_book_rounded,
                            color: accentColor,
                            showDot: snap.data ?? false,
                            dotColor: AppColors.alert,
                          );
                        },
                      ),
                      label: tr.navDebts,
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.account_balance_wallet_outlined, size: 21),
                      selectedIcon: Icon(
                        Icons.account_balance_wallet_rounded,
                        size: 21,
                        color: accentColor,
                      ),
                      label: tr.navGcash,
                    ),
                    NavigationDestination(
                      icon: Consumer(
                        builder: (_, badgeRef, _) {
                          final hasPendingSync = badgeRef.watch(
                            syncProvider.select((s) => s.pendingCount > 0),
                          );
                          return _NavBadgeIcon(
                            icon: Icons.settings_outlined,
                            showDot: hasPendingSync,
                            dotColor: AppColors.warning,
                          );
                        },
                      ),
                      selectedIcon: Consumer(
                        builder: (_, badgeRef, _) {
                          final hasPendingSync = badgeRef.watch(
                            syncProvider.select((s) => s.pendingCount > 0),
                          );
                          return _NavBadgeIcon(
                            icon: Icons.settings_rounded,
                            color: accentColor,
                            showDot: hasPendingSync,
                            dotColor: AppColors.warning,
                          );
                        },
                      ),
                      label: tr.navSettings,
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _NavBadgeIcon extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final bool showDot;
  final Color dotColor;

  const _NavBadgeIcon({
    required this.icon,
    this.color,
    required this.showDot,
    required this.dotColor,
  });

  @override
  Widget build(BuildContext context) {
    if (!showDot) return Icon(icon, size: 21, color: color);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(icon, size: 21, color: color),
        Positioned(
          top: -2,
          right: -4,
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
              border: Border.all(
                color: Theme.of(context).scaffoldBackgroundColor,
                width: 1.2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
