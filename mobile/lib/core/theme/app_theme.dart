import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Visual identity: "ink & parchment" with a gold seal.
/// Inspired by printed diplomas (serif titles, guilloche patterns) and by
/// wallet-pass UIs (Google Wallet / Apple Wallet cards), on top of Material 3.
class AppColors {
  static const ink = Color(0xFF0B1F3A);
  static const inkSoft = Color(0xFF1C3358);
  static const parchment = Color(0xFFF4F1EA);
  static const paper = Color(0xFFFFFFFF);
  static const gold = Color(0xFFC9A227);
  static const goldSoft = Color(0xFFF3E7C1);
  static const mint = Color(0xFF0E9F6E);
  static const coral = Color(0xFFC2410C);
  static const crimson = Color(0xFFB91C1C);
  static const amber = Color(0xFFB45309);
  static const slate = Color(0xFF5B6B82);
  static const line = Color(0xFFE6E1D6);

  static Color verdict(String v) => switch (v) {
        'authentic' => mint,
        'revoked' => crimson,
        'tampered' => coral,
        'issuer_suspended' => amber,
        _ => slate,
      };
}

class AppTheme {
  static TextStyle display(double size, {Color color = AppColors.ink, FontWeight weight = FontWeight.w600}) =>
      GoogleFonts.fraunces(fontSize: size, color: color, fontWeight: weight, height: 1.15);

  static TextStyle mono(double size, {Color color = AppColors.slate}) =>
      GoogleFonts.jetBrainsMono(fontSize: size, color: color);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.ink,
      primary: AppColors.ink,
      secondary: AppColors.gold,
      surface: AppColors.parchment,
      brightness: Brightness.light,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme, scaffoldBackgroundColor: AppColors.parchment);
    final text = GoogleFonts.interTextTheme(base.textTheme).apply(bodyColor: AppColors.ink, displayColor: AppColors.ink);
    return base.copyWith(
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.parchment,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: display(22),
      ),
      cardTheme: CardThemeData(
        color: AppColors.paper,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: AppColors.line)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.ink,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(54),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 16),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          minimumSize: const Size.fromHeight(52),
          side: const BorderSide(color: AppColors.ink, width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.paper,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.line)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.ink, width: 1.4)),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: AppColors.paper,
        side: const BorderSide(color: AppColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.paper,
        indicatorColor: AppColors.goldSoft,
        labelTextStyle: WidgetStatePropertyAll(GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600)),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: AppColors.ink),
    );
  }
}
