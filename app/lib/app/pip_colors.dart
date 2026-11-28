import 'package:flutter/material.dart';
import 'package:orbitnest_ui_kit/orbitnest_ui_kit.dart' show AppColorOverrides;

/// Pip's palette, copied from Pip (lib/config/themes/splitmate_colors.dart).
/// Colours only: no config, keys or project settings come from Pip.
class PipColors {
  PipColors._();

  // Mascot palette
  static const Color pea = Color(0xFF5BD473);
  static const Color peaDark = Color(0xFF1F9A3F);
  static const Color peaDarker = Color(0xFF13702E);
  static const Color peaLight = Color(0xFFB4F0BE);
  static const Color peaPale = Color(0xFFE8FAEB);
  static const Color ink = Color(0xFF0E2B16);

  // Accents
  static const Color violet = Color(0xFF7B5BFF);
  static const Color violetSoft = Color(0xFFECE6FF);
  static const Color cyan = Color(0xFF34C4FF);
  static const Color amber = Color(0xFFFFB23A);
  static const Color coral = Color(0xFFFF6B5C);
  static const Color pink = Color(0xFFFF3B8A);

  // Neutrals
  static const Color white = Color(0xFFFFFFFF);
  static const Color group = Color(0xFFF4F5F7);
  static const Color gray200 = Color(0xFFE5EAF2);
  static const Color gray400 = Color(0xFFA4ADBE);
  static const Color gray500 = Color(0xFF6B7388);
  static const Color gray900 = Color(0xFF0F1424);

  // Roles
  static const Color primary = peaDark;
  static const Color owed = peaDark; // the household owes you
  static const Color owes = coral; // you owe the household

  static const AppColorOverrides overrides = AppColorOverrides(
    primaryLight: primary,
    primaryDark: primary,
    accentLight: violet,
    accentDark: violet,
    backgroundLight: group,
    backgroundDark: Color(0xFF0A0A0B),
    surfaceLight: white,
    surfaceDark: Color(0xFF131316),
    successLight: peaDark,
    successDark: pea,
    errorLight: coral,
    errorDark: Color(0xFFFF8A7A),
    warningLight: amber,
    warningDark: Color(0xFFFFC766),
    infoLight: cyan,
    infoDark: Color(0xFF6AD3FF),
    dividerLight: gray200,
    dividerDark: Color(0xFF24242A),
    textPrimaryLight: gray900,
    textPrimaryDark: white,
    textSecondaryLight: gray500,
    textSecondaryDark: gray400,
  );
}
