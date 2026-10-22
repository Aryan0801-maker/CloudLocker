import 'package:flutter/material.dart';

class AppColors {
  // Primary: Blue
  static const Color primary = Color(0xFF2F80ED);
  static const Color primaryDark = Color(0xFF1A5BB5);

  // Secondary: Light Blue/Cyan
  static const Color secondary = Color(0xFF56CCF2);

  // Background dark
  static const Color backgroundDark = Color(0xFF0D0D14);
  
  // Surface dark
  static const Color surfaceDark = Color(0xFF1C1C28);
  
  // Card dark
  static const Color cardDark = Color(0xFF1C1C28);

  // Background light
  static const Color backgroundLight = Color(0xFFF4F5F7);
  
  // Surface light
  static const Color surfaceLight = Color(0xFFFFFFFF);

  // Feedback colors
  static const Color error = Color(0xFFEF4444);
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);

  // Text
  static const Color textPrimaryDark = Color(0xFFF1F5F9);
  static const Color textSecondary = Color(0xFF94A3B8);

  static const Color textPrimaryLight = Color(0xFF1E293B);

  // Gradient
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primaryDark, primary, secondary],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
