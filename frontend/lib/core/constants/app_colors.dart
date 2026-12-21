import 'package:flutter/material.dart';

/// Semantic Color Tokens for TindaGrid Soft UI
/// Follows modern soft minimalism with high-legibility typography
class AppColors {
  AppColors._();

  // Primary Emerald (Money In, Success, Cash, Safe Status)
  static const Color primary = Color(0xFF059669);
  static const Color primaryDark = Color(0xFF10B981);
  static const Color primaryLight = Color(0xFFD1FAE5);
  static const Color primarySubtle = Color(0xFFF0FDF4);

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

  // Brand Navy Accent (Matches TindaGrid App Icon)
  static const Color brandNavy = Color(0xFF123C7C);

  // Light Mode Surfaces & Text (Minimalist Selective Frost)
  static const Color backgroundLight = Color(0xFFF5F7FA);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceMutedLight = Color(0xFFEEF2F6);
  static const Color borderLight = Color(0xFFE4E9F1);
  static const Color textPrimaryLight = Color(0xFF0F1D3A);
  static const Color textSecondaryLight = Color(0xFF60708A);
  static const Color frostLight = Color(0xC8FFFFFF);
  static const Color frostSolidLight = Color(0xF5FFFFFF);
  static const Color frostBorderLight = Color(0xCCE4E9F1);

  // Dark Mode Surfaces & Text (OLED Battery-Saver Obsidian)
  static const Color backgroundDark = Color(0xFF05070B);
  static const Color surfaceDark = Color(0xFF101520);
  static const Color surfaceMutedDark = Color(0xFF171E2C);
  static const Color borderDark = Color(0x16FFFFFF);
  static const Color textPrimaryDark = Color(0xFFF8FAFC);
  static const Color textSecondaryDark = Color(0xFF94A3B8);
  static const Color frostDark = Color(0xBF101520);
  static const Color frostSolidDark = Color(0xF5101520);
  static const Color frostBorderDark = Color(0x22FFFFFF);

  // Zero-Shadow Tokens (Eliminates multi-pass GPU blur shadows on scrolling cards)
  static const List<BoxShadow> softShadowLight = [];

  static const List<BoxShadow> softShadowDark = [];
}
