import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';

import '../constants/app_colors.dart';

/// Cached Forui theme data mapped to TindaGrid's Navy & Emerald minimalist tokens.
class TindaForuiTheme {
  TindaForuiTheme._();

  static final FColors _lightColors = FColors(
    brightness: Brightness.light,
    systemOverlayStyle: SystemUiOverlayStyle.dark,
    barrier: const Color(0x33000000),
    background: AppColors.backgroundLight,
    foreground: AppColors.textPrimaryLight,
    primary: AppColors.primary,
    primaryForeground: Colors.white,
    secondary: AppColors.surfaceMutedLight,
    secondaryForeground: AppColors.textPrimaryLight,
    muted: AppColors.surfaceMutedLight,
    mutedForeground: AppColors.textSecondaryLight,
    destructive: AppColors.alert,
    destructiveForeground: Colors.white,
    error: AppColors.alert,
    errorForeground: Colors.white,
    card: AppColors.surfaceLight,
    border: AppColors.borderLight,
  );

  static final FColors _darkColors = FColors(
    brightness: Brightness.dark,
    systemOverlayStyle: SystemUiOverlayStyle.light,
    barrier: const Color(0x7A000000),
    background: AppColors.backgroundDark,
    foreground: AppColors.textPrimaryDark,
    primary: AppColors.primaryDark,
    primaryForeground: const Color(0xFF09090B),
    secondary: AppColors.surfaceMutedDark,
    secondaryForeground: AppColors.textPrimaryDark,
    muted: AppColors.surfaceMutedDark,
    mutedForeground: AppColors.textSecondaryDark,
    destructive: AppColors.alertDark,
    destructiveForeground: Colors.white,
    error: AppColors.alertDark,
    errorForeground: Colors.white,
    card: AppColors.surfaceDark,
    border: AppColors.borderDark,
  );

  static final FThemeData lightTouch = FThemeData(
    touch: true,
    debugLabel: 'TindaGrid Light Touch',
    colors: _lightColors,
  );

  static final FThemeData lightDesktop = FThemeData(
    touch: false,
    debugLabel: 'TindaGrid Light Desktop',
    colors: _lightColors,
  );

  static final FThemeData darkTouch = FThemeData(
    touch: true,
    debugLabel: 'TindaGrid Dark Touch',
    colors: _darkColors,
  );

  static final FThemeData darkDesktop = FThemeData(
    touch: false,
    debugLabel: 'TindaGrid Dark Desktop',
    colors: _darkColors,
  );

  static FThemeData resolve({
    required Brightness brightness,
    required bool isDesktop,
  }) {
    if (brightness == Brightness.dark) {
      return isDesktop ? darkDesktop : darkTouch;
    }
    return isDesktop ? lightDesktop : lightTouch;
  }
}
