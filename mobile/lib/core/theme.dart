import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Palet warna PilahIn, disalin dari versi web (`frontend/constants.ts` dan komponen).
abstract final class AppColors {
  static const Color brand = Color(0xFF16A34A);
  static const Color brandDark = Color(0xFF15803D);
  static const Color heading = Color(0xFF14532D);
  static const Color page = Color(0xFFF0FDF4);
  static const Color mint = Color(0xFFBBF7D0);
  static const Color mintBorder = Color(0xFFDCFCE7);

  static const Color text = Color(0xFF1F2937);
  static const Color textStrong = Color(0xFF374151);
  static const Color textBody = Color(0xFF4B5563);
  static const Color textMuted = Color(0xFF6B7280);
  static const Color border = Color(0xFFE5E7EB);
  static const Color borderStrong = Color(0xFFD1D5DB);
  static const Color surfaceMuted = Color(0xFFF3F4F6);

  static const Color errorBorder = Color(0xFFFECACA);
  static const Color errorSoft = Color(0xFFFEF2F2);
  static const Color errorIcon = Color(0xFFDC2626);
  static const Color errorHead = Color(0xFF991B1B);
  static const Color errorText = Color(0xFF7F1D1D);

  static const Color tipBg = Color(0xFFFEF9C3);
  static const Color tipIcon = Color(0xFFCA8A04);

  static const Color warnSoft = Color(0xFFFEF3C7);
  static const Color warnBorder = Color(0xFFFDE68A);
  static const Color warnText = Color(0xFF92400E);

  static const Color infoBg = Color(0xFFE0F2FE);
  static const Color infoIcon = Color(0xFF0369A1);

  static const Color craftBg = Color(0xFFF3E8FF);
  static const Color craftIcon = Color(0xFF7E22CE);

  static const Color b3Bg = Color(0xFFFFF7ED);
  static const Color b3Border = Color(0xFFF97316);
  static const Color b3Text = Color(0xFF9A3412);
}

/// Membuat tema aplikasi. [useGoogleFonts] dimatikan di tes agar tidak mengunduh font.
ThemeData buildTheme({bool useGoogleFonts = true}) {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.brand,
      primary: AppColors.brand,
      surface: Colors.white,
    ),
    scaffoldBackgroundColor: AppColors.page,
  );

  final textTheme = useGoogleFonts
      ? GoogleFonts.plusJakartaSansTextTheme(base.textTheme)
      : base.textTheme;

  return base.copyWith(
    textTheme: textTheme.apply(
      bodyColor: AppColors.text,
      displayColor: AppColors.text,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.mintBorder,
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(color: selected ? AppColors.heading : AppColors.textMuted);
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? AppColors.heading : AppColors.textMuted,
        );
      }),
    ),
  );
}
