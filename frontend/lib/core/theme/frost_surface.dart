import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../constants/app_colors.dart';
import 'theme_provider.dart';

/// Low-power frosted glass surface for static chrome (AppBar, NavBar, Modals).
/// Avoid placing inside scrolling ListView/GridView items to preserve battery & RAM.
class FrostSurface extends ConsumerWidget {
  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final BoxBorder? border;
  final double sigma;
  final Color? color;

  const FrostSurface({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
    this.border,
    this.sigma = 10.0,
    this.color,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reduceBlur = ref.watch(reduceBlurProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final radius = borderRadius ?? BorderRadius.zero;

    final fillColor = color ??
        (reduceBlur
            ? (isLight ? AppColors.frostSolidLight : AppColors.frostSolidDark)
            : (isLight ? AppColors.frostLight : AppColors.frostDark));

    final effectiveBorder = border ??
        Border.all(
          color: isLight ? AppColors.frostBorderLight : AppColors.frostBorderDark,
          width: 1.0,
        );

    final content = DecoratedBox(
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: radius,
        border: effectiveBorder,
      ),
      child: padding != null ? Padding(padding: padding!, child: child) : child,
    );

    if (reduceBlur || sigma <= 0) {
      return ClipRRect(
        borderRadius: radius,
        child: content,
      );
    }

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: content,
        ),
      ),
    );
  }
}

/// Minimalist translucent frosted AppBar (1 lightweight blur pass, obeys Reduce Blur).
class FrostAppBar extends StatelessWidget implements PreferredSizeWidget {
  final Widget? title;
  final Widget? leading;
  final double? leadingWidth;
  final double? titleSpacing;
  final List<Widget>? actions;
  final bool centerTitle;
  final PreferredSizeWidget? bottom;
  final double sigma;

  const FrostAppBar({
    super.key,
    this.title,
    this.leading,
    this.leadingWidth,
    this.titleSpacing,
    this.actions,
    this.centerTitle = false,
    this.bottom,
    this.sigma = 8.0,
  });

  @override
  Size get preferredSize => Size.fromHeight(
        kToolbarHeight + (bottom?.preferredSize.height ?? 0.0),
      );

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;

    return FrostSurface(
      sigma: sigma,
      border: Border(bottom: BorderSide(color: borderColor, width: 1.0)),
      child: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        shape: const Border(),
        title: title,
        leading: leading,
        leadingWidth: leadingWidth,
        titleSpacing: titleSpacing,
        actions: actions,
        centerTitle: centerTitle,
        bottom: bottom,
      ),
    );
  }
}

/// Shows a minimalist frosted modal bottom sheet that respects [reduceBlurProvider].
Future<T?> showFrostModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  double sigma = 10.0,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (ctx) {
      final isLight = Theme.of(ctx).brightness == Brightness.light;
      return FrostSurface(
        sigma: sigma,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 4),
              decoration: BoxDecoration(
                color: isLight ? AppColors.borderLight : const Color(0xFF3F3F46),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Flexible(child: builder(ctx)),
          ],
        ),
      );
    },
  );
}

/// Shows a centered frosted modal dialog that respects [reduceBlurProvider].
Future<T?> showFrostDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double sigma = 10.0,
  double maxWidth = 480,
}) {
  return showDialog<T>(
    context: context,
    barrierColor: Colors.black.withAlpha(110),
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: FrostSurface(
          sigma: sigma,
          borderRadius: BorderRadius.circular(20),
          child: builder(ctx),
        ),
      ),
    ),
  );
}
