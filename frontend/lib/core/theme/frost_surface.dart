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
    builder: (ctx) => FrostSurface(
      sigma: sigma,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      child: builder(ctx),
    ),
  );
}
