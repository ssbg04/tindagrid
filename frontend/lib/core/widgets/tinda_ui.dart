import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import '../constants/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/frost_surface.dart';

/// Compact Bento KPI tile built on Forui's [FCard] with tabular numerals.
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

    return FCard(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: color, size: 16),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: AppTheme.body(
                      fontSize: 11.5,
                      color: subColor,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: AppTheme.heading(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: color,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              overflow: TextOverflow.ellipsis,
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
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

/// Flush zero-spacing grouped list container built on Forui's [FCard] and [FDivider].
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
    return FCard(
      clipBehavior: Clip.antiAlias,
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: itemCount,
        separatorBuilder: (_, _) => const FDivider(
          style: .delta(padding: .value(EdgeInsets.zero)),
        ),
        itemBuilder: itemBuilder,
      ),
    );
  }
}

/// Shared minimalist pagination bar using Forui [FButton] outline controls.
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

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FButton(
          variant: .outline,
          size: .sm,
          mainAxisSize: .min,
          prefix: const Icon(Icons.chevron_left_rounded, size: 16),
          onPress: onPrevious,
          child: Text(isTaglish ? 'Nakaraan' : 'Prev'),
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
        FButton(
          variant: .outline,
          size: .sm,
          mainAxisSize: .min,
          suffix: const Icon(Icons.chevron_right_rounded, size: 16),
          onPress: onNext,
          child: Text(isTaglish ? 'Susunod' : 'Next'),
        ),
      ],
    );
  }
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
              sigma: 16,
              borderRadius: BorderRadius.circular(20),
              color: isLight
                  ? Colors.white.withValues(alpha: 0.94)
                  : AppColors.surfaceDark.withValues(alpha: 0.92),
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
            sigma: 14,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            color: isLight
                ? Colors.white.withValues(alpha: 0.95)
                : AppColors.surfaceDark.withValues(alpha: 0.94),
            border: Border(
              top: BorderSide(
                color: isLight ? AppColors.borderLight : AppColors.borderDark,
                width: 1,
              ),
            ),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(child: builder(ctx, false)),
            ),
          ),
        ),
      );
    },
  );
}
