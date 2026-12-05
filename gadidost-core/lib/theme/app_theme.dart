import 'package:flutter/material.dart';

import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/theme/app_type.dart';

class AppTheme {
  static const Color seedGreen = Color(0xFF2FA56E);
  static const Color seedBlue = Color(0xFF1F88C9);
  static const Color background = Colors.white;
  static const String fontFamily = 'Inter';

  /// Client app themes: [light] / [dark] with Porter's component defaults
  /// (8 radius 48 high buttons in 14 bold, 8 radius fields, 20 radius
  /// sheets, 12 radius dialogs). The partner app keeps [light] / [dark].
  static ThemeData get clientLight => _porter(light);
  static ThemeData get clientDark => _porter(dark);

  static ThemeData _porter(ThemeData base) {
    const buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppSpace.buttonRadius)),
    );
    const buttonText = TextStyle(
      fontFamily: fontFamily,
      fontSize: 14,
      fontWeight: FontWeight.w700,
    );
    const minSize = Size(64, AppSpace.buttonHeight);
    OutlineInputBorder? field(InputBorder? border) {
      if (border is! OutlineInputBorder) return null;
      return border.copyWith(
        borderRadius: const BorderRadius.all(
          Radius.circular(AppSpace.buttonRadius),
        ),
      );
    }

    final input = base.inputDecorationTheme;
    final t = base.textTheme;
    // Porter's scale: only 400 / 600 / 700, nothing heavier, and titles at
    // 16 / 14 rather than 20+. Anything that falls back to the theme picks
    // these up instead of the partner app's 800 / 900 headings.
    TextStyle? w(TextStyle? s, double size, FontWeight weight) =>
        s?.copyWith(fontSize: size, fontWeight: weight, letterSpacing: 0);
    final textTheme = t.copyWith(
      displayLarge: w(t.displayLarge, 32, FontWeight.w700),
      displayMedium: w(t.displayMedium, 28, FontWeight.w700),
      displaySmall: w(t.displaySmall, 24, FontWeight.w700),
      headlineLarge: w(t.headlineLarge, 24, FontWeight.w700),
      headlineMedium: w(t.headlineMedium, 20, FontWeight.w700),
      headlineSmall: w(t.headlineSmall, 18, FontWeight.w700),
      titleLarge: w(t.titleLarge, 16, FontWeight.w600),
      titleMedium: w(t.titleMedium, 14, FontWeight.w600),
      titleSmall: w(t.titleSmall, 14, FontWeight.w600),
      bodyLarge: w(t.bodyLarge, 14, FontWeight.w400),
      bodyMedium: w(t.bodyMedium, 14, FontWeight.w400),
      bodySmall: w(t.bodySmall, 12, FontWeight.w400),
      labelLarge: w(t.labelLarge, 14, FontWeight.w600),
      labelMedium: w(t.labelMedium, 12, FontWeight.w600),
      labelSmall: w(t.labelSmall, 10, FontWeight.w600),
    );
    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: base.appBarTheme.copyWith(
        titleTextStyle: base.appBarTheme.titleTextStyle?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: base.filledButtonTheme.style?.copyWith(
          shape: const WidgetStatePropertyAll(buttonShape),
          textStyle: const WidgetStatePropertyAll(buttonText),
          minimumSize: const WidgetStatePropertyAll(minSize),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: base.outlinedButtonTheme.style?.copyWith(
          shape: const WidgetStatePropertyAll(buttonShape),
          textStyle: WidgetStatePropertyAll(
            buttonText.copyWith(fontWeight: FontWeight.w600),
          ),
          minimumSize: const WidgetStatePropertyAll(minSize),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: buttonShape,
          textStyle: buttonText.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: input.copyWith(
        border: field(input.border),
        enabledBorder: field(input.enabledBorder),
        focusedBorder: field(input.focusedBorder),
        errorBorder: field(input.errorBorder),
        focusedErrorBorder: field(input.focusedErrorBorder),
        disabledBorder: field(input.disabledBorder),
      ),
      bottomSheetTheme: base.bottomSheetTheme.copyWith(
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppSpace.sheetRadius),
          ),
        ),
      ),
      // Dark floating toast with rounded corners, inset from the edges.
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Color(0xFF1D2939),
        elevation: 0,
        insetPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(AppSpace.buttonRadius),
          ),
        ),
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          height: 1.33,
          color: Colors.white,
        ),
        actionTextColor: Color(0xFF6CE9A6),
      ),
      dialogTheme: base.dialogTheme.copyWith(
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppSpace.cardRadius)),
        ),
      ),
    );
  }

  static ThemeData get light {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedGreen,
      primary: AppColors.brand,
      secondary: AppColors.brand,
      surface: AppColors.surface,
      error: AppColors.dangerText,
    );

    return _build(
      colorScheme: colorScheme,
      appColors: AppColorScheme.light,
      brightness: Brightness.light,
    );
  }

  /// Uber-subtle dark theme for the client flow: charcoal canvas, slightly
  /// lifted charcoal surfaces, off-white text, same green brand (brightened).
  static ThemeData get dark {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedGreen,
      brightness: Brightness.dark,
      primary: AppDarkColors.brand,
      secondary: AppDarkColors.brand,
      surface: AppDarkColors.surface,
      error: const Color(0xFFFF8A80),
    );

    return _build(
      colorScheme: colorScheme,
      appColors: AppColorScheme.dark,
      brightness: Brightness.dark,
    );
  }

  static ThemeData _build({
    required ColorScheme colorScheme,
    required AppColorScheme appColors,
    required Brightness brightness,
  }) {
    final isDark = brightness == Brightness.dark;
    final textPrimary = appColors.textPrimary;
    final fillColor = appColors.fillSubtle;
    final lineColor = appColors.line;
    final brandColor = isDark ? AppDarkColors.brand : AppColors.brand;

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: appColors.canvas,
      extensions: <ThemeExtension<dynamic>>[appColors],
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: Colors.transparent,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        foregroundColor: textPrimary,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          fontFamily: fontFamily,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: brandColor,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonRadius),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: brandColor,
          side: BorderSide(color: appColors.brandBorder),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonRadius),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fillColor,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        hintStyle: TextStyle(
          color: appColors.textTertiary,
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
        border: OutlineInputBorder(
          borderRadius: AppRadius.fieldRadius,
          borderSide: BorderSide(color: lineColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.fieldRadius,
          borderSide: BorderSide(color: lineColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.fieldRadius,
          borderSide: BorderSide(color: brandColor, width: 1.4),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.surface,
        actionTextColor: brandColor,
        closeIconColor: AppColors.textSecondary,
        contentTextStyle: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
        elevation: 10,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark
            ? AppDarkColors.surfaceElevated
            : AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? AppDarkColors.surface : AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      dividerColor: appColors.divider,
      textTheme: TextTheme(
        headlineLarge: TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w800,
          letterSpacing: 0,
          color: textPrimary,
        ),
        headlineMedium: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
          color: textPrimary,
        ),
        headlineSmall: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w900,
          color: textPrimary,
        ),
        titleLarge: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: textPrimary,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        titleSmall: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        bodyLarge: TextStyle(fontSize: 16, height: 1.35, color: textPrimary),
        bodyMedium: TextStyle(fontSize: 14, height: 1.35, color: textPrimary),
        bodySmall: TextStyle(
          fontSize: 12,
          height: 1.35,
          color: appColors.textSecondary,
        ),
        labelLarge: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        labelMedium: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        labelSmall: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: appColors.textSecondary,
        ),
      ),
    );
  }
}
