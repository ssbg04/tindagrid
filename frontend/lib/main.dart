import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/auth/auth_provider.dart';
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
      // Skip expensive per-frame ThemeData.lerp() rebuilds; _SmoothThemeTransition
      // handles a single GPU-only 150ms cross-fade veil at locked 90/120fps.
      themeAnimationDuration: Duration.zero,
      builder: (context, child) {
        final brightness = Theme.of(context).brightness;
        final isLight = brightness == Brightness.light;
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
          child: _SmoothThemeTransition(
            brightness: brightness,
            child: _AppSecurityGate(
              child: _GlobalUnfocusWrapper(
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
      home: const MainNavigationShell(),
    );
  }
}

/// Zero-lag Telegram-style circular reveal from the user's last touch point.
/// Swaps ThemeData in 1 frame (no ThemeData.lerp, no duplicate widget tree) and
/// expands a smooth 340ms circular opening from the tap coordinates, unmounting at rest.
class _SmoothThemeTransition extends StatefulWidget {
  final Brightness brightness;
  final Widget child;

  const _SmoothThemeTransition({
    required this.brightness,
    required this.child,
  });

  @override
  State<_SmoothThemeTransition> createState() => _SmoothThemeTransitionState();
}

class _SmoothThemeTransitionState extends State<_SmoothThemeTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progress;
  Color? _veilColor;
  Offset? _lastTouchPos;
  Offset? _revealOrigin;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _veilColor = null);
        }
      });
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void didUpdateWidget(covariant _SmoothThemeTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.brightness != widget.brightness) {
      _veilColor = oldWidget.brightness == Brightness.light
          ? AppColors.backgroundLight
          : AppColors.backgroundDark;
      _revealOrigin = _lastTouchPos;
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) => _lastTouchPos = event.position,
      child: _veilColor == null
          ? widget.child
          : Stack(
              fit: StackFit.expand,
              children: [
                widget.child,
                IgnorePointer(
                  child: RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: _progress,
                      builder: (context, _) {
                        return CustomPaint(
                          painter: _CircularRevealVeilPainter(
                            progress: _progress.value,
                            origin: _revealOrigin,
                            color: _veilColor!,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _CircularRevealVeilPainter extends CustomPainter {
  final double progress;
  final Offset? origin;
  final Color color;

  const _CircularRevealVeilPainter({
    required this.progress,
    required this.origin,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress >= 1.0) return;
    final center = origin ?? Offset(size.width / 2, size.height / 2);
    final dx = math.max(center.dx, size.width - center.dx);
    final dy = math.max(center.dy, size.height - center.dy);
    final maxRadius = math.sqrt(dx * dx + dy * dy);
    final currentRadius = maxRadius * progress;

    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(center: center, radius: currentRadius));

    // Gentle fade on the trailing 25% for a soft finish
    final alpha = progress > 0.75
        ? (1.0 - ((progress - 0.75) / 0.25)).clamp(0.0, 1.0)
        : 1.0;

    final paint = Paint()
      ..color = color.withValues(alpha: alpha)
      ..style = PaintingStyle.fill;

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CircularRevealVeilPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.origin != origin ||
        oldDelegate.color != color;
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
    final shouldShowLock = ref.watch(
      securityProvider.select((s) => s.hasPin && s.isLocked),
    );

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
      onPointerDown: (_) => _resetInactivityTimer(ref.read(securityProvider)),
      child: Stack(
        children: [
          widget.child,
          if (shouldShowLock)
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

class _MainNavigationShellState extends ConsumerState<MainNavigationShell>
    with TickerProviderStateMixin {
  int _currentIndex = 0;
  double _navDirection = 1.0;

  // Lazy-keep-alive tab cache: mount each tab on first visit, keep warm in Offstage
  // with TickerMode disabled so switching back has zero StreamBuilder/layout twitch.
  static const Widget _posScreen = PosDashboardScreen(isEmbeddedInNav: true);
  final List<Widget?> _mountedTabs = List<Widget?>.filled(5, null);

  late final Stream<bool> _hasLowStockStream;
  late final Stream<bool> _hasOverdueDebtStream;
  late final AnimationController _tabAnimController;
  late final Animation<double> _tabCurve;
  late final Animation<double> _tabFade;
  final ValueNotifier<int> _pillHoverNotifier = ValueNotifier<int>(0);
  late final AnimationController _splashController;
  bool _showSplash = true;
  bool _splashOpaque = true;

  @override
  void initState() {
    super.initState();
    _mountedTabs[0] = _posScreen;
    // Eagerly hydrate saved sound/haptics toggles on cold start before Settings is opened.
    ref.read(storeProfileProvider);
    final db = ref.read(databaseProvider);
    _hasLowStockStream = db.watchHasLowStock();
    _hasOverdueDebtStream = db.watchHasOverdueDebt();

    _splashController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted && _splashOpaque) {
          setState(() => _splashOpaque = false);
        }
      });

    // Hydrate all core SQLite StreamProviders while the 96x96 logo fills smoothly bottom-to-top.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _splashController.forward();
      _hydrateStartupData();
    });

    _tabAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
    )..value = 1.0;
    _tabCurve = CurvedAnimation(
      parent: _tabAnimController,
      curve: Curves.easeOutCubic,
    );
    _tabFade = Tween<double>(begin: 0.45, end: 1.0).animate(_tabCurve);
  }

  Future<void> _hydrateStartupData() async {
    try {
      await Future.wait<Object?>([
        ref.read(authProvider.notifier).ensureLoaded(),
        ref.read(storeProfileProvider.notifier).ensureLoaded(),
        ref.read(allProductsStreamProvider.future),
        ref.read(tingiProductsStreamProvider.future),
        ref.read(topSellingProductsStreamProvider.future),
        ref.read(todaySalesStreamProvider.future),
        ref.read(allDebtsStreamProvider.future),
        ref.read(allPayablesStreamProvider.future),
        ref.read(urgentPayablesStreamProvider.future),
        ref.read(dualFloatBalanceStreamProvider.future),
        ref.read(gcashTransactionsStreamProvider.future),
        ref.read(gcashFeeBracketsStreamProvider.future),
        ref.read(localTableCountsProvider.future),
      ]);
    } catch (_) {}
  }

  static const ColorFilter _grayscaleFilter = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0,      0,      0,      1, 0,
  ]);

  Widget _withStartupSplash(Widget child, bool isLight) {
    if (!_showSplash) return child;
    final bg = isLight ? AppColors.backgroundLight : AppColors.backgroundDark;
    final textPrimary = isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;

    final logoImage = ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Image.asset(
        'assets/logo.png',
        width: 96,
        height: 96,
        cacheWidth: 288,
      ),
    );

    return Stack(
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !_splashOpaque,
            child: AnimatedOpacity(
              opacity: _splashOpaque ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              onEnd: () {
                if (!_splashOpaque && mounted) {
                  setState(() => _showSplash = false);
                }
              },
              child: Material(
                color: bg,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedBuilder(
                        animation: _splashController,
                        builder: (_, _) {
                          final fill = Curves.easeOutCubic.transform(_splashController.value);
                          final scale = 0.94 + (0.06 * fill);
                          return Transform.scale(
                            scale: scale,
                            child: SizedBox(
                              width: 96,
                              height: 96,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Opacity(
                                    opacity: 0.35,
                                    child: ColorFiltered(
                                      colorFilter: _grayscaleFilter,
                                      child: logoImage,
                                    ),
                                  ),
                                  Align(
                                    alignment: Alignment.bottomCenter,
                                    child: ClipRect(
                                      child: Align(
                                        alignment: Alignment.bottomCenter,
                                        heightFactor: fill.clamp(0.0, 1.0),
                                        child: logoImage,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'TindaGrid',
                        style: AppTheme.heading(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: textPrimary,
                        ).copyWith(decoration: TextDecoration.none),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _splashController.dispose();
    _tabAnimController.dispose();
    _pillHoverNotifier.dispose();
    super.dispose();
  }

  Widget _createTab(int index) {
    switch (index) {
      case 0:
        return _posScreen;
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

  void _selectTab(int index) {
    if (index == _currentIndex) return;
    FeedbackHelper.triggerSelectionClick();
    _navDirection = index > _currentIndex ? 1.0 : -1.0;
    _pillHoverNotifier.value = index;
    _mountedTabs[index] ??= _createTab(index);
    setState(() => _currentIndex = index);
    _tabAnimController.forward(from: 0.0);
  }

  Widget _buildBody() {
    final stack = Stack(
      fit: StackFit.expand,
      children: [
        for (int i = 0; i < _mountedTabs.length; i++)
          if (_mountedTabs[i] != null)
            Offstage(
              offstage: _currentIndex != i,
              child: TickerMode(
                enabled: _currentIndex == i,
                child: RepaintBoundary(child: _mountedTabs[i]!),
              ),
            ),
      ],
    );

    return AnimatedBuilder(
      animation: _tabCurve,
      child: stack,
      builder: (context, child) {
        if (!_tabAnimController.isAnimating) return child!;
        final dx = _navDirection * 10.0 * (1.0 - _tabCurve.value);
        return Transform.translate(
          offset: Offset(dx, 0),
          child: FadeTransition(
            opacity: _tabFade,
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Keep all shared SQLite StreamProviders actively subscribed for the app lifetime
    // without rebuilding MainNavigationShell, so every tab has synchronous AsyncData on frame 0.
    ref.listen(allProductsStreamProvider, (_, _) {});
    ref.listen(tingiProductsStreamProvider, (_, _) {});
    ref.listen(topSellingProductsStreamProvider, (_, _) {});
    ref.listen(todaySalesStreamProvider, (_, _) {});
    ref.listen(allDebtsStreamProvider, (_, _) {});
    ref.listen(allPayablesStreamProvider, (_, _) {});
    ref.listen(urgentPayablesStreamProvider, (_, _) {});
    ref.listen(dualFloatBalanceStreamProvider, (_, _) {});
    ref.listen(gcashTransactionsStreamProvider, (_, _) {});
    ref.listen(gcashFeeBracketsStreamProvider, (_, _) {});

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
      return _withStartupSplash(
        Scaffold(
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
                onDestinationSelected: _selectTab,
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
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.asset(
                                'assets/logo.png',
                                width: 28,
                                height: 28,
                                cacheWidth: 96,
                                fit: BoxFit.cover,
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
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.asset(
                                'assets/logo.png',
                                width: 28,
                                height: 28,
                                cacheWidth: 96,
                                fit: BoxFit.cover,
                              ),
                            )
                          : Column(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(9),
                                  child: Image.asset(
                                    'assets/logo.png',
                                    width: 32,
                                    height: 32,
                                    cacheWidth: 96,
                                    fit: BoxFit.cover,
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
        ),
        isLight,
      );
    }

    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 100;
    final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;

    return _withStartupSplash(
      Scaffold(
        body: RepaintBoundary(child: _buildBody()),
      bottomNavigationBar: keyboardOpen
          ? null
          : RepaintBoundary(
              child: FrostSurface(
                border: Border(top: BorderSide(color: borderColor, width: 1.0)),
                child: _MorphingNavBarHost(
                  selectedIndex: _currentIndex,
                  itemCount: 5,
                  pillColor: isLight
                      ? AppColors.primaryLight
                      : AppColors.surfaceMutedDark,
                  pillBorderColor: isLight
                      ? AppColors.primary.withValues(alpha: 0.22)
                      : AppColors.borderDark,
                  onSelected: _selectTab,
                  onHoverChanged: (idx) => _pillHoverNotifier.value = idx,
                  child: NavigationBar(
                    height: 60,
                    elevation: 0,
                    animationDuration: Duration.zero,
                    backgroundColor: Colors.transparent,
                    surfaceTintColor: Colors.transparent,
                    indicatorColor: Colors.transparent,
                    selectedIndex: _currentIndex,
                    onDestinationSelected: _selectTab,
                    labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                    destinations: [
                    NavigationDestination(
                      icon: _PopNavIcon(
                        index: 0,
                        activeIndexListenable: _pillHoverNotifier,
                        child: const Icon(Icons.point_of_sale_outlined, size: 21),
                      ),
                      selectedIcon: _PopNavIcon(
                        index: 0,
                        activeIndexListenable: _pillHoverNotifier,
                        child: Icon(Icons.point_of_sale_rounded, size: 21, color: accentColor),
                      ),
                      label: tr.navPos,
                    ),
                    NavigationDestination(
                      icon: _PopNavIcon(
                        index: 1,
                        activeIndexListenable: _pillHoverNotifier,
                        child: StreamBuilder<bool>(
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
                      ),
                      selectedIcon: _PopNavIcon(
                        index: 1,
                        activeIndexListenable: _pillHoverNotifier,
                        child: StreamBuilder<bool>(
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
                      ),
                      label: tr.navInventory,
                    ),
                    NavigationDestination(
                      icon: _PopNavIcon(
                        index: 2,
                        activeIndexListenable: _pillHoverNotifier,
                        child: StreamBuilder<bool>(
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
                      ),
                      selectedIcon: _PopNavIcon(
                        index: 2,
                        activeIndexListenable: _pillHoverNotifier,
                        child: StreamBuilder<bool>(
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
                      ),
                      label: tr.navDebts,
                    ),
                    NavigationDestination(
                      icon: _PopNavIcon(
                        index: 3,
                        activeIndexListenable: _pillHoverNotifier,
                        child: const Icon(Icons.account_balance_wallet_outlined, size: 21),
                      ),
                      selectedIcon: _PopNavIcon(
                        index: 3,
                        activeIndexListenable: _pillHoverNotifier,
                        child: Icon(
                          Icons.account_balance_wallet_rounded,
                          size: 21,
                          color: accentColor,
                        ),
                      ),
                      label: tr.navGcash,
                    ),
                    NavigationDestination(
                      icon: _PopNavIcon(
                        index: 4,
                        activeIndexListenable: _pillHoverNotifier,
                        child: Consumer(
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
                      ),
                      selectedIcon: _PopNavIcon(
                        index: 4,
                        activeIndexListenable: _pillHoverNotifier,
                        child: Consumer(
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
                      ),
                      label: tr.navSettings,
                    ),
                  ],
                ),
                ),
              ),
            ),
      ),
      isLight,
    );
  }
}

/// Interactive bottom-nav active-pill host:
/// - Hold or swipe horizontally starting ONLY on the currently active tab to scrub
///   the morphing active indicator across tabs without switching screens mid-drag.
/// - Releasing snaps the pill into the hovered tab and opens that screen.
/// - Normal taps glide & morph the pill smoothly into the tapped tab.
class _MorphingNavBarHost extends StatefulWidget {
  final int selectedIndex;
  final int itemCount;
  final Color pillColor;
  final Color pillBorderColor;
  final ValueChanged<int> onSelected;
  final ValueChanged<int>? onHoverChanged;
  final Widget child;

  const _MorphingNavBarHost({
    required this.selectedIndex,
    required this.itemCount,
    required this.pillColor,
    required this.pillBorderColor,
    required this.onSelected,
    this.onHoverChanged,
    required this.child,
  });

  @override
  State<_MorphingNavBarHost> createState() => _MorphingNavBarHostState();
}

class _MorphingNavBarHostState extends State<_MorphingNavBarHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _snapController;
  late final Animation<double> _snapCurve;

  bool _isScrubbing = false;
  double _fromFraction = 0.0; // 0.0 .. (itemCount - 1)
  double _toFraction = 0.0;
  double _scrubFraction = 0.0;
  double _velocityStretch = 0.0; // 0.0 .. 1.0 liquid morph intensity
  int _hoverIndex = 0;
  double _lastDragX = 0.0;

  @override
  void initState() {
    super.initState();
    _fromFraction = widget.selectedIndex.toDouble();
    _toFraction = widget.selectedIndex.toDouble();
    _scrubFraction = widget.selectedIndex.toDouble();
    _hoverIndex = widget.selectedIndex;

    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _snapCurve = CurvedAnimation(
      parent: _snapController,
      curve: Curves.easeOutCubic,
    );
    _snapController.value = 1.0;
  }

  @override
  void didUpdateWidget(covariant _MorphingNavBarHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex && !_isScrubbing) {
      _fromFraction = _currentPillFraction;
      _toFraction = widget.selectedIndex.toDouble();
      _hoverIndex = widget.selectedIndex;
      _snapController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _snapController.dispose();
    super.dispose();
  }

  double get _currentPillFraction {
    if (_isScrubbing) return _scrubFraction;
    return _fromFraction + (_toFraction - _fromFraction) * _snapCurve.value;
  }

  int _slotForDx(double dx, double maxWidth) {
    if (maxWidth <= 0) return widget.selectedIndex;
    final slotWidth = maxWidth / widget.itemCount;
    return (dx / slotWidth).floor().clamp(0, widget.itemCount - 1);
  }

  double _fractionForDx(double dx, double maxWidth) {
    if (maxWidth <= 0) return widget.selectedIndex.toDouble();
    final slotWidth = maxWidth / widget.itemCount;
    final clamped = dx.clamp(slotWidth / 2, maxWidth - slotWidth / 2);
    return ((clamped - slotWidth / 2) / slotWidth).clamp(0.0, (widget.itemCount - 1).toDouble());
  }

  void _beginScrub(double localDx, double maxWidth) {
    if (_slotForDx(localDx, maxWidth) != widget.selectedIndex) return;
    FeedbackHelper.triggerSelectionClick();
    setState(() {
      _isScrubbing = true;
      _lastDragX = localDx;
      _scrubFraction = widget.selectedIndex.toDouble();
      _hoverIndex = widget.selectedIndex;
      _velocityStretch = 0.25;
    });
  }

  void _updateScrub(double localDx, double maxWidth) {
    if (!_isScrubbing) return;
    final delta = (localDx - _lastDragX).abs();
    _lastDragX = localDx;
    final nextFraction = _fractionForDx(localDx, maxWidth);
    final nextHover = nextFraction.round().clamp(0, widget.itemCount - 1);
    if (nextHover != _hoverIndex) {
      FeedbackHelper.triggerSelectionClick();
      widget.onHoverChanged?.call(nextHover);
    }
    setState(() {
      _scrubFraction = nextFraction;
      _hoverIndex = nextHover;
      _velocityStretch = ((delta / 16.0).clamp(0.0, 1.0) * 0.75 + 0.25).clamp(0.2, 1.0);
    });
  }

  void _endScrub({bool commit = true}) {
    if (!_isScrubbing) return;
    final target = commit ? _hoverIndex : widget.selectedIndex;
    setState(() {
      _isScrubbing = false;
      _fromFraction = _scrubFraction;
      _toFraction = target.toDouble();
      _velocityStretch = 0.0;
    });
    _snapController.forward(from: 0.0);
    widget.onHoverChanged?.call(target);
    if (commit && target != widget.selectedIndex) {
      widget.onSelected(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final slotWidth = maxWidth / widget.itemCount;

        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onLongPressStart: (d) => _beginScrub(d.localPosition.dx, maxWidth),
          onLongPressMoveUpdate: (d) => _updateScrub(d.localPosition.dx, maxWidth),
          onLongPressEnd: (_) => _endScrub(commit: true),
          onLongPressCancel: () => _endScrub(commit: false),
          onHorizontalDragStart: (d) => _beginScrub(d.localPosition.dx, maxWidth),
          onHorizontalDragUpdate: (d) => _updateScrub(d.localPosition.dx, maxWidth),
          onHorizontalDragEnd: (_) => _endScrub(commit: true),
          onHorizontalDragCancel: () => _endScrub(commit: false),
          child: Stack(
            alignment: Alignment.topLeft,
            children: [
              // Morphing active indicator pill positioned behind NavigationBar icon
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _snapCurve,
                    builder: (context, _) {
                      final frac = _currentPillFraction;
                      final travelSpan = (_toFraction - _fromFraction).abs();
                      final animMorph = !_isScrubbing && _snapController.isAnimating
                          ? math.sin(math.pi * _snapCurve.value) * (travelSpan.clamp(0.5, 2.0) * 0.45)
                          : 0.0;
                      final morph = _isScrubbing ? _velocityStretch : animMorph;

                      const baseWidth = 60.0;
                      const baseHeight = 32.0;
                      final width = (baseWidth + morph * 22.0).clamp(baseWidth, slotWidth - 6);
                      final height = (baseHeight - morph * 5.0).clamp(25.0, baseHeight);
                      final centerX = (frac + 0.5) * slotWidth;
                      final left = (centerX - width / 2).clamp(4.0, maxWidth - width - 4.0);
                      // Align pill vertically behind the lifted 21px icon in the 60px NavigationBar
                      final top = 5.0 + (baseHeight - height) / 2;

                      return Stack(
                        children: [
                          Positioned(
                            left: left,
                            top: top,
                            width: width,
                            height: height,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: widget.pillColor,
                                borderRadius: BorderRadius.circular(height / 2),
                                border: Border.all(
                                  color: widget.pillBorderColor,
                                  width: _isScrubbing ? 1.3 : 1.0,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              widget.child,
            ],
          ),
        );
      },
    );
  }
}

/// Pure GPU transform icon lift: pops up (-3px) & scales (1.14x) with easeOutBack
/// whenever the liquid pill is resting on or gliding over this tab index.
class _PopNavIcon extends StatelessWidget {
  final int index;
  final ValueListenable<int> activeIndexListenable;
  final Widget child;

  const _PopNavIcon({
    required this.index,
    required this.activeIndexListenable,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: activeIndexListenable,
      child: child,
      builder: (context, activeIndex, iconChild) {
        final lifted = activeIndex == index;
        return AnimatedSlide(
          offset: lifted ? const Offset(0, -0.08) : Offset.zero,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutBack,
          child: AnimatedScale(
            scale: lifted ? 1.10 : 1.0,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutBack,
            child: iconChild,
          ),
        );
      },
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
          top: -1,
          right: -2,
          child: Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
              border: Border.all(
                color: Theme.of(context).scaffoldBackgroundColor,
                width: 1.0,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
