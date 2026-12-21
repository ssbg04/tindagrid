import 'package:flutter/material.dart';

/// Semantic Color Tokens for TindaGrid — Tinda Navy + Emerald Selective Frost
/// Unified with the #123C7C app icon, high daylight legibility, OLED dark battery saver
class AppColors {
  AppColors._();

  // Primary Tinda Navy (Brand CTA, Active Navigation, Focus Rings)
  static const Color primary = Color(0xFF123C7C);
  static const Color primaryDark = Color(0xFF3B82F6);
  static const Color primaryLight = Color(0xFFE0ECFF);
  static const Color primarySubtle = Color(0xFFF0F5FF);
  static const Color brandNavy = Color(0xFF123C7C);

  // Success Emerald (Cash In, Profit, Paid, Safe Stock)
  static const Color success = Color(0xFF059669);
  static const Color successDark = Color(0xFF10B981);
  static const Color successLight = Color(0xFFD1FAE5);

  // GCash Blue (E-Wallet, Digital Payments, Floats, OCR)
  static const Color gcash = Color(0xFF007DFE);
  static const Color gcashDark = Color(0xFF38BDF8);
  static const Color gcashLight = Color(0xFFE0F2FE);

  // Utang Coral / Red (Receivables, Supplier Payables, Low Stock Alert)
  static const Color alert = Color(0xFFDC2626);
  static const Color alertDark = Color(0xFFF87171);
  static const Color alertLight = Color(0xFFFEE2E2);

  // Suki Amber (Pending, Caution, Due Soon)
  static const Color warning = Color(0xFFD97706);
  static const Color warningDark = Color(0xFFFBBF24);
  static const Color warningLight = Color(0xFFFEF3C7);

  // Light Mode Surfaces & Text (Minimalist Selective Frost)
  static const Color backgroundLight = Color(0xFFF4F7FB);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceMutedLight = Color(0xFFEDF2F8);
  static const Color borderLight = Color(0xFFE2E8F2);
  static const Color textPrimaryLight = Color(0xFF0F1D3A);
  static const Color textSecondaryLight = Color(0xFF5B6B84);
  static const Color frostLight = Color(0xCCFFFFFF);
  static const Color frostSolidLight = Color(0xF5FFFFFF);
  static const Color frostBorderLight = Color(0xCCE2E8F2);

  // Dark Mode Surfaces & Text (OLED Battery-Saver Deep Navy Obsidian)
  static const Color backgroundDark = Color(0xFF04070D);
  static const Color surfaceDark = Color(0xFF0E1525);
  static const Color surfaceMutedDark = Color(0xFF162036);
  static const Color borderDark = Color(0x1AFFFFFF);
  static const Color textPrimaryDark = Color(0xFFF8FAFC);
  static const Color textSecondaryDark = Color(0xFF94A3B8);
  static const Color frostDark = Color(0xBF0E1525);
  static const Color frostSolidDark = Color(0xF50E1525);
  static const Color frostBorderDark = Color(0x24FFFFFF);

  // Zero-Shadow Tokens (Eliminates multi-pass GPU blur shadows on scrolling cards)
  static const List<BoxShadow> softShadowLight = [];

  static const List<BoxShadow> softShadowDark = [];
}
