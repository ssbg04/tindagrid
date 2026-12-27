import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/frost_surface.dart';
import '../utils/feedback_helper.dart';

/// Lightweight flat hairline card container using pure Material primitives.
class TindaCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Clip clipBehavior;

  const TindaCard({
    super.key,
    required this.child,
    this.padding,
    this.clipBehavior = Clip.none,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final bgColor = isLight ? AppColors.surfaceLight : AppColors.surfaceDark;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;

    Widget content = padding != null ? Padding(padding: padding!, child: child) : child;
    if (clipBehavior != Clip.none) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        clipBehavior: clipBehavior,
        child: content,
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: content,
    );
  }
}

/// Compact Bento KPI tile with tabular numerals.
class TindaStatCard extends StatelessWidget {
  final String title;
  final String value;
  final String? subtitle;
  final IconData icon;
  final Color color;

  const TindaStatCard({
    super.key,
    required this.title,
    required this.value,
    this.subtitle,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
    final bgColor = isLight ? AppColors.surfaceLight : AppColors.surfaceDark;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 14),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    style: AppTheme.body(
                      fontSize: 11,
                      color: subColor,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: AppTheme.heading(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: color,
                ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                maxLines: 1,
                style: AppTheme.body(fontSize: 10.5, color: subColor),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Flush zero-spacing grouped list container using lightweight flat hairline borders
/// (avoids superellipse path clipping overhead on budget GPUs).
class TindaGroupedList extends StatelessWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  const TindaGroupedList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final bgColor = isLight ? AppColors.surfaceLight : AppColors.surfaceDark;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      clipBehavior: Clip.hardEdge,
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: itemCount,
        separatorBuilder: (_, _) => Divider(height: 1, thickness: 1, color: borderColor),
        itemBuilder: itemBuilder,
      ),
    );
  }
}

/// Shared minimalist pagination bar using compact Material outline controls.
class TindaPaginationBar extends StatelessWidget {
  final int currentPage;
  final int totalPages;
  final int totalItems;
  final bool isTaglish;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  const TindaPaginationBar({
    super.key,
    required this.currentPage,
    required this.totalPages,
    required this.totalItems,
    this.isTaglish = false,
    this.onPrevious,
    this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final buttonStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 34),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      side: BorderSide(color: borderColor, width: 1.0),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        OutlinedButton.icon(
          style: buttonStyle,
          onPressed: onPrevious,
          icon: const Icon(Icons.chevron_left_rounded, size: 16),
          label: Text(isTaglish ? 'Nakaraan' : 'Prev'),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            'Page ${currentPage + 1} of $totalPages ($totalItems)',
            style: AppTheme.body(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: subColor,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
        OutlinedButton(
          style: buttonStyle,
          onPressed: onNext,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(isTaglish ? 'Susunod' : 'Next'),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded, size: 16),
            ],
          ),
        ),
      ],
    );
  }
}

/// Item descriptor for [TindaLiquidSegmentedBar].
class TindaSegmentItem {
  final String label;
  final IconData? icon;

  const TindaSegmentItem({
    required this.label,
    this.icon,
  });
}

/// Flat-Liquid segmented bar: zero blur, 1px hairline track, GPU-only morphing active pill
/// that stretches & glides on tap and supports hold/swipe scrubbing from the active segment.
class TindaLiquidSegmentedBar extends StatefulWidget {
  final List<TindaSegmentItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const TindaLiquidSegmentedBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  State<TindaLiquidSegmentedBar> createState() => _TindaLiquidSegmentedBarState();
}

class _TindaLiquidSegmentedBarState extends State<TindaLiquidSegmentedBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curve;

  bool _isScrubbing = false;
  double _fromFraction = 0.0;
  double _toFraction = 0.0;
  double _scrubFraction = 0.0;
  double _velocityStretch = 0.0;
  int _hoverIndex = 0;
  double _lastDragX = 0.0;

  @override
  void initState() {
    super.initState();
    final safeIdx = widget.selectedIndex.clamp(0, widget.items.length - 1);
    _fromFraction = safeIdx.toDouble();
    _toFraction = safeIdx.toDouble();
    _scrubFraction = safeIdx.toDouble();
    _hoverIndex = safeIdx;

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
    _controller.value = 1.0;
  }

  @override
  void didUpdateWidget(covariant TindaLiquidSegmentedBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final maxIdx = (widget.items.length - 1).clamp(0, 99);
    final safeIdx = widget.selectedIndex.clamp(0, maxIdx);
    if (!_isScrubbing &&
        (oldWidget.selectedIndex != widget.selectedIndex ||
            oldWidget.items.length != widget.items.length)) {
      _fromFraction = _currentFraction.clamp(0.0, maxIdx.toDouble());
      _toFraction = safeIdx.toDouble();
      _hoverIndex = safeIdx;
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double get _currentFraction {
    if (_isScrubbing) return _scrubFraction;
    return _fromFraction + (_toFraction - _fromFraction) * _curve.value;
  }

  int _slotForDx(double dx, double width) {
    if (width <= 0 || widget.items.isEmpty) return 0;
    final slot = width / widget.items.length;
    return (dx / slot).floor().clamp(0, widget.items.length - 1);
  }

  double _fractionForDx(double dx, double width) {
    if (width <= 0 || widget.items.isEmpty) return 0.0;
    final slot = width / widget.items.length;
    final clamped = dx.clamp(slot / 2, width - slot / 2);
    return ((clamped - slot / 2) / slot).clamp(0.0, (widget.items.length - 1).toDouble());
  }

  void _beginScrub(double dx, double width) {
    if (_slotForDx(dx, width) != widget.selectedIndex) return;
    FeedbackHelper.triggerSelectionClick();
    setState(() {
      _isScrubbing = true;
      _lastDragX = dx;
      _scrubFraction = widget.selectedIndex.toDouble();
      _hoverIndex = widget.selectedIndex;
      _velocityStretch = 0.22;
    });
  }

  void _updateScrub(double dx, double width) {
    if (!_isScrubbing) return;
    final delta = (dx - _lastDragX).abs();
    _lastDragX = dx;
    final nextFrac = _fractionForDx(dx, width);
    final nextHover = nextFrac.round().clamp(0, widget.items.length - 1);
    if (nextHover != _hoverIndex) {
      FeedbackHelper.triggerSelectionClick();
    }
    setState(() {
      _scrubFraction = nextFrac;
      _hoverIndex = nextHover;
      _velocityStretch = ((delta / 16.0).clamp(0.0, 1.0) * 0.7 + 0.2).clamp(0.18, 0.9);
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
    _controller.forward(from: 0.0);
    if (commit && target != widget.selectedIndex) {
      widget.onSelected(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final isLight = Theme.of(context).brightness == Brightness.light;
    final trackColor = isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark;
    final pillColor = isLight ? AppColors.surfaceLight : AppColors.surfaceDark;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final activeColor = isLight ? AppColors.primary : AppColors.primaryDark;
    final inactiveColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;

    return Container(
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final innerWidth = constraints.maxWidth;
          final innerHeight = constraints.maxHeight;
          final count = widget.items.length;
          final slotWidth = innerWidth / count;

          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onLongPressStart: (d) => _beginScrub(d.localPosition.dx, innerWidth),
            onLongPressMoveUpdate: (d) => _updateScrub(d.localPosition.dx, innerWidth),
            onLongPressEnd: (_) => _endScrub(commit: true),
            onLongPressCancel: () => _endScrub(commit: false),
            onHorizontalDragStart: (d) => _beginScrub(d.localPosition.dx, innerWidth),
            onHorizontalDragUpdate: (d) => _updateScrub(d.localPosition.dx, innerWidth),
            onHorizontalDragEnd: (_) => _endScrub(commit: true),
            onHorizontalDragCancel: () => _endScrub(commit: false),
            child: Stack(
              children: [
                // Morphing liquid pill
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _curve,
                      builder: (_, _) {
                        final frac = _currentFraction;
                        final span = (_toFraction - _fromFraction).abs();
                        final animMorph = !_isScrubbing && _controller.isAnimating
                            ? math.sin(math.pi * _curve.value) * (span.clamp(0.5, 2.0) * 0.4)
                            : 0.0;
                        final morph = _isScrubbing ? _velocityStretch : animMorph;

                        final pillW = (slotWidth + morph * 16.0).clamp(slotWidth, innerWidth);
                        final pillH = (innerHeight - morph * 3.5).clamp(24.0, innerHeight);
                        final centerX = (frac + 0.5) * slotWidth;
                        final left = (centerX - pillW / 2).clamp(0.0, innerWidth - pillW);
                        final top = (innerHeight - pillH) / 2;

                        return Stack(
                          children: [
                            Positioned(
                              left: left,
                              top: top,
                              width: pillW,
                              height: pillH,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: pillColor,
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: borderColor,
                                    width: 0.8,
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
                // Segment labels
                Row(
                  children: [
                    for (int i = 0; i < count; i++)
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(9),
                          onTap: () {
                            if (i == widget.selectedIndex) return;
                            FeedbackHelper.triggerSelectionClick();
                            widget.onSelected(i);
                          },
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (widget.items[i].icon != null) ...[
                                    Icon(
                                      widget.items[i].icon,
                                      size: 14,
                                      color: (_isScrubbing ? _hoverIndex : widget.selectedIndex) == i
                                          ? activeColor
                                          : inactiveColor,
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Flexible(
                                    child: Text(
                                      widget.items[i].label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.heading(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: (_isScrubbing ? _hoverIndex : widget.selectedIndex) == i
                                            ? activeColor
                                            : inactiveColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Option descriptor for [TindaDropdown].
class TindaDropdownOption<T> {
  final T value;
  final String label;

  const TindaDropdownOption({
    required this.value,
    required this.label,
  });
}

/// Flat minimalist dropdown with crisp 1px bordered elevated popup menu (light & dark safe).
class TindaDropdown<T> extends StatelessWidget {
  final T value;
  final List<TindaDropdownOption<T>> options;
  final ValueChanged<T> onChanged;
  final IconData icon;
  final double height;
  final bool expand;

  const TindaDropdown({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.icon = Icons.keyboard_arrow_down_rounded,
    this.height = 42,
    this.expand = false,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final bgColor = isLight ? AppColors.surfaceLight : AppColors.surfaceDark;
    final textColor = isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;
    final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
    final accent = isLight ? AppColors.primary : AppColors.primaryDark;

    final currentLabel = options
        .firstWhere(
          (o) => o.value == value,
          orElse: () => options.first,
        )
        .label;

    return PopupMenuButton<T>(
      initialValue: value,
      offset: Offset(0, height + 4),
      onSelected: onChanged,
      itemBuilder: (ctx) => options.map((opt) {
        final isSelected = opt.value == value;
        return PopupMenuItem<T>(
          value: opt.value,
          height: 42,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  opt.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected ? accent : textColor,
                  ),
                ),
              ),
              if (isSelected) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_rounded, size: 16, color: accent),
              ],
            ],
          ),
        );
      }).toList(),
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor, width: 1.0),
        ),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (expand)
              Expanded(
                child: Text(
                  currentLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              )
            else
              Flexible(
                child: Text(
                  currentLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
            const SizedBox(width: 8),
            Icon(icon, size: 17, color: subColor),
          ],
        ),
      ),
    );
  }
}

/// Zero-lag directional micro-slide + fade wrapper matching main tab transitions
/// (10px slide in segment direction, 160ms easeOutCubic, bypasses layers at rest).
class TindaDirectionalSwitch extends StatefulWidget {
  final int index;
  final Widget child;

  const TindaDirectionalSwitch({
    super.key,
    required this.index,
    required this.child,
  });

  @override
  State<TindaDirectionalSwitch> createState() => _TindaDirectionalSwitchState();
}

class _TindaDirectionalSwitchState extends State<TindaDirectionalSwitch>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curve;
  late final Animation<double> _fade;
  double _direction = 1.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
    )..value = 1.0;
    _curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
    _fade = Tween<double>(begin: 0.45, end: 1.0).animate(_curve);
  }

  @override
  void didUpdateWidget(covariant TindaDirectionalSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _direction = widget.index > oldWidget.index ? 1.0 : -1.0;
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
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) {
        if (!_controller.isAnimating) return child!;
        final dx = _direction * 10.0 * (1.0 - _curve.value);
        return Transform.translate(
          offset: Offset(dx, 0),
          child: FadeTransition(
            opacity: _fade,
            child: child,
          ),
        );
      },
    );
  }
}

/// Unified minimalist uppercase section header (`11px`, w700, letterSpacing 0.6).
class TindaSectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const TindaSectionHeader({
    super.key,
    required this.title,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.body(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: subColor,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Unified minimalist empty-state card shared across screens.
class TindaEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  const TindaEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: SoftDecorations.card(context, radius: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor, width: 1.0),
            ),
            child: Icon(icon, size: 22, color: subColor),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTheme.heading(fontSize: 14.5, fontWeight: FontWeight.w700),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: AppTheme.body(fontSize: 12, color: subColor),
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: 14),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Zero-ticker static flat placeholder bar for async loading states (no shimmer/spinner GPU load).
class TindaSkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;

  const TindaSkeletonBox({
    super.key,
    this.width,
    this.height = 14,
    this.radius = 8,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Zero-ticker static flat list skeleton for async list/card loading states.
class TindaListSkeleton extends StatelessWidget {
  final int count;
  final double itemHeight;

  const TindaListSkeleton({
    super.key,
    this.count = 3,
    this.itemHeight = 56,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(count, (i) {
        return Container(
          height: itemHeight,
          margin: EdgeInsets.only(bottom: i == count - 1 ? 0 : 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isLight ? AppColors.surfaceLight : AppColors.surfaceDark,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: 1.0),
          ),
          child: const Row(
            children: [
              TindaSkeletonBox(width: 34, height: 34, radius: 10),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TindaSkeletonBox(width: 130, height: 12, radius: 6),
                    SizedBox(height: 6),
                    TindaSkeletonBox(width: 84, height: 10, radius: 5),
                  ],
                ),
              ),
              TindaSkeletonBox(width: 48, height: 14, radius: 6),
            ],
          ),
        );
      }),
    );
  }
}

/// Toast severity for [showTindaToast].
enum TindaToastType { info, success, warning, error }

/// Standard auto-dismiss duration for all TindaGrid toasts.
const Duration kTindaToastDuration = Duration(seconds: 3);

/// Single unified floating toast: clears any existing toast, enforces high-contrast
/// colors in both light and dark themes, and reliably auto-dismisses after [duration].
void showTindaToast(
  BuildContext context,
  String message, {
  TindaToastType type = TindaToastType.info,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = kTindaToastDuration,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;

  final isLight = Theme.of(context).brightness == Brightness.light;
  final (Color bg, IconData icon) = switch (type) {
    TindaToastType.success => (const Color(0xFF065F46), Icons.check_circle_outline_rounded),
    TindaToastType.warning => (const Color(0xFF92400E), Icons.info_outline_rounded),
    TindaToastType.error => (const Color(0xFF991B1B), Icons.error_outline_rounded),
    TindaToastType.info => (
        isLight ? const Color(0xFF18181B) : const Color(0xFF27272A),
        Icons.notifications_none_rounded,
      ),
  };

  messenger
    ..hideCurrentSnackBar()
    ..clearSnackBars();

  final controller = messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      backgroundColor: bg,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: Colors.white.withValues(alpha: 0.12),
          width: 0.8,
        ),
      ),
      duration: duration,
      content: Row(
        children: [
          Icon(icon, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: AppTheme.body(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
      action: actionLabel != null && onAction != null
          ? SnackBarAction(
              label: actionLabel,
              textColor: const Color(0xFF93C5FD),
              onPressed: onAction,
            )
          : null,
    ),
  );

  // Guarantee auto-dismiss even when an action button (e.g. Undo) is attached.
  Future<void>.delayed(duration, () {
    try {
      controller.close();
    } catch (_) {
      // Already dismissed by user or replaced by a newer toast.
    }
  });
}

/// Adaptive frosted modal: centered Dialog on landscape/desktop, bottom sheet on portrait mobile.
Future<T?> showTindaAdaptiveModal<T>(
  BuildContext context, {
  required Widget Function(BuildContext ctx, bool isDialog) builder,
  double maxWidth = 520,
}) {
  final size = MediaQuery.of(context).size;
  final useDialog = size.width > size.height || size.width >= 600;

  if (useDialog) {
    return showDialog<T>(
      context: context,
      builder: (ctx) {
        final isLight = Theme.of(ctx).brightness == Brightness.light;
        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxWidth,
              maxHeight: MediaQuery.of(ctx).size.height * 0.88,
            ),
            child: FrostSurface(
              sigma: 12,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isLight ? AppColors.borderLight : AppColors.borderDark,
                width: 1,
              ),
              padding: const EdgeInsets.all(20),
              child: SingleChildScrollView(child: builder(ctx, true)),
            ),
          ),
        );
      },
    );
  }

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    elevation: 0,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final isLight = Theme.of(ctx).brightness == Brightness.light;
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.9),
          child: FrostSurface(
            sigma: 12,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
            border: Border(
              top: BorderSide(
                color: isLight ? AppColors.borderLight : AppColors.borderDark,
                width: 1,
              ),
            ),
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: isLight ? AppColors.borderLight : const Color(0xFF3F3F46),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(child: builder(ctx, false)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}


/// Shared zero-allocation currency formatter (hoisted RegExp instead of per-row compilation).
class TindaFormat {
  TindaFormat._();

  static final RegExp _thousandsRegex = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');

  static String peso(double value, {int decimals = 2}) {
    final isNeg = value < 0;
    final parts = value.abs().toStringAsFixed(decimals).split('.');
    final intPart = parts[0].replaceAllMapped(_thousandsRegex, (m) => '${m[1]},');
    final formatted = decimals > 0 ? '$intPart.${parts[1]}' : intPart;
    return '${isNeg ? '-' : ''}₱$formatted';
  }
}
