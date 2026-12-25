import 'package:material_ui/material_ui.dart';

class AppTheme {
  // OLED Pure Dark IM palette
  static const Color bgDark = Color(0xFF000000);
  static const Color chromeDark = Color(0xFF0D0D0F);
  static const Color surfaceDark = Color(0xFF1A1A1E);
  static const Color surfaceElevated = Color(0xFF24252A);
  static const Color inputFill = Color(0xFF1C1C20);
  static const Color bubbleLeft = Color(0xFF1E1F23);
  static const Color bubbleRightTop = Color(0xFF1B93FF);
  static const Color bubbleRight = Color(0xFF007DFC);
  static const Color accentBlue = Color(0xFF4CA8FF);
  static const Color accentCyan = Color(0xFF34D399);
  static const Color onlineGreen = Color(0xFF32D74B);
  static const Color textPrimary = Color(0xFFF3F4F6);
  static const Color textSecondary = Color(0xFF8A8D96);
  static const Color dangerRed = Color(0xFFFF5A5F);
  static const Color hairline = Color(0x16FFFFFF);

  static ThemeData buildDarkTheme() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      textTheme: base.textTheme.apply(fontFamily: 'HarmonyOS'),
      primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'HarmonyOS'),
      scaffoldBackgroundColor: bgDark,
      colorScheme: const ColorScheme.dark(
        primary: bubbleRight,
        secondary: accentBlue,
        surface: surfaceDark,
        error: dangerRed,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: chromeDark,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 16.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: hairline,
        thickness: 0.6,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: surfaceDark,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: hairline),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceElevated,
        contentTextStyle: const TextStyle(color: textPrimary, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}
