import 'package:flutter/material.dart';

/// Colour tokens. Every colour used by the app comes from here so that the
/// palette can be changed in one place.
class AppColors {
  const AppColors._();

  static const Color primary = Color(0xFF635BFF);
  static const Color primaryDark = Color(0xFF4F46E5);
  static const Color secondary = Color(0xFF8B7CFF);
  static const Color accent = Color(0xFF20C997);

  static const Color background = Color(0xFFF7F8FC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF1F2F8);

  static const Color textPrimary = Color(0xFF20243A);
  static const Color textSecondary = Color(0xFF777F91);

  static const Color error = Color(0xFFE5484D);
  static const Color warning = Color(0xFFF5A524);
  static const Color success = Color(0xFF17A673);
  static const Color info = Color(0xFF3B82F6);

  static const Color border = Color(0xFFE3E6EF);

  // Dark theme tokens, contrast checked against their surfaces.
  static const Color darkBackground = Color(0xFF101223);
  static const Color darkSurface = Color(0xFF191C32);
  static const Color darkSurfaceMuted = Color(0xFF232743);
  static const Color darkTextPrimary = Color(0xFFF2F3F9);
  static const Color darkTextSecondary = Color(0xFFA7AEC4);
  static const Color darkBorder = Color(0xFF2F3453);
  static const Color darkPrimary = Color(0xFF9D96FF);
  static const Color darkAccent = Color(0xFF3DDBA6);
  static const Color darkError = Color(0xFFFF8086);
}
