import 'package:flutter/material.dart';

import '../core/colors.dart';
import '../core/fonts.dart';

/// Builds the Spirex theme. Dark is the default and primary theme; light is
/// secondary. All Arabic text renders in Cairo, numbers in ChakraPetch.
ThemeData buildSpirexTheme({required bool dark}) {
  final base = ColorScheme.fromSeed(
    seedColor: AppColors.greenPrimary,
    brightness: dark ? Brightness.dark : Brightness.light,
  );
  final scheme = base.copyWith(
    primary: dark ? AppColors.greenPrimary : AppColors.greenDeep,
    onPrimary: AppColors.textOnGreen,
    primaryContainer: dark ? AppColors.greenGhost : const Color(0xFFD8F5E9),
    secondary: AppColors.goldPrimary,
    onSecondary: dark ? Colors.black : Colors.white,
    error: AppColors.redPrimary,
    surface: dark ? AppColors.bgCard : AppColors.lightBgCard,
    onSurface: dark ? AppColors.textPrimary : AppColors.lightTextPrimary,
    surfaceContainerHighest:
        dark ? AppColors.bgSurface : const Color(0xFFE8EDE2),
    outline: dark ? AppColors.border : AppColors.lightBorder,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? AppColors.bgBase : AppColors.lightBgBase,
    fontFamily: AppFonts.cairoRegular,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? AppColors.bgBase : AppColors.lightBgBase,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: AppFonts.cairoBold,
        fontSize: 20,
        color: dark ? AppColors.textPrimary : AppColors.lightTextPrimary,
      ),
    ),
    cardTheme: CardTheme(
      elevation: 0,
      color: dark ? AppColors.bgCard : AppColors.lightBgCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    dividerTheme: DividerThemeData(
      color: dark ? AppColors.border : AppColors.lightBorder,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? AppColors.bgRoot : AppColors.lightBgCard,
      indicatorColor: AppColors.greenGhost,
      labelTextStyle: WidgetStatePropertyAll(TextStyle(
        fontFamily: AppFonts.cairoSemiBold,
        fontSize: 12,
      )),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.greenPrimary,
        foregroundColor: AppColors.textOnGreen,
        textStyle: const TextStyle(
            fontFamily: AppFonts.cairoBold,
            fontSize: 18,
            fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: dark ? AppColors.bgElevated : AppColors.lightTextPrimary,
      contentTextStyle: const TextStyle(
          fontFamily: AppFonts.cairoRegular, color: Colors.white),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    textTheme: TextTheme(
      headlineSmall: TextStyle(
        fontFamily: AppFonts.cairoBold,
        color: dark ? AppColors.textPrimary : AppColors.lightTextPrimary,
      ),
      titleMedium: TextStyle(
        fontFamily: AppFonts.cairoBold,
        color: dark ? AppColors.textPrimary : AppColors.lightTextPrimary,
      ),
      bodyMedium: TextStyle(
        fontFamily: AppFonts.cairoRegular,
        color: dark ? AppColors.textPrimary : AppColors.lightTextPrimary,
      ),
      bodySmall: TextStyle(
        fontFamily: AppFonts.cairoRegular,
        color: dark ? AppColors.textMuted : AppColors.lightTextSecondary,
      ),
      labelSmall: TextStyle(
        fontFamily: AppFonts.cairoSemiBold,
        color: dark ? AppColors.textMuted : AppColors.lightTextSecondary,
      ),
    ),
  );
}

/// Style for numbers/prices: ChakraPetch, mono-feel, exact per spec.
TextStyle chakraStyle({
  double fontSize = 14,
  FontWeight weight = FontWeight.w700,
  Color color = AppColors.textPrimary,
  double? letterSpacing,
}) =>
    TextStyle(
      fontFamily: AppFonts.chakraBold,
      fontSize: fontSize,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
    );
