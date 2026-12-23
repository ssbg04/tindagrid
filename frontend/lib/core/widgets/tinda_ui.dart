import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/frost_surface.dart';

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
