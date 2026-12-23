import 'package:flutter/material.dart';
import '../constants/app_colors.dart';

/// Pure flat opaque hairline surface for chrome (AppBar, NavBar, Modals).
/// Zero blur, zero BackdropFilter, zero alpha overdraw — locked high-FPS rendering.
class FrostSurface extends StatelessWidget {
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
    this.sigma = 0.0,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final radius = borderRadius ?? BorderRadius.zero;

    final fillColor = color ?? (isLight ? AppColors.surfaceLight : AppColors.surfaceDark);
    final effectiveBorder = border ??
        Border.all(
          color: isLight ? AppColors.borderLight : AppColors.borderDark,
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

    if (borderRadius == null || borderRadius == BorderRadius.zero) {
      return content;
    }

    return ClipRRect(
      borderRadius: radius,
      child: content,
    );
  }
}

/// Pure flat opaque AppBar with crisp 1px bottom hairline border.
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
    this.sigma = 0.0,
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

/// Shows a pure flat opaque modal bottom sheet with top drag handle.
Future<T?> showFrostModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  double sigma = 0.0,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (ctx) {
      final isLight = Theme.of(ctx).brightness == Brightness.light;
      return FrostSurface(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        border: Border(
          top: BorderSide(
            color: isLight ? AppColors.borderLight : AppColors.borderDark,
            width: 1.0,
          ),
        ),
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

/// Shows a centered pure flat opaque modal dialog with 1px hairline border.
Future<T?> showFrostDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double sigma = 0.0,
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
          borderRadius: BorderRadius.circular(18),
          child: builder(ctx),
        ),
      ),
    ),
  );
}
