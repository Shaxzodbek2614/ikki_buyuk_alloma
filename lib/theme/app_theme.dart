// lib/theme/app_theme.dart
//
// Islomiy uslubdagi ranglar: zumrad yashil, oltin va pergament (qog'oz) rangi.
import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Yashil (zumrad) — asosiy rang
  static const emerald = Color(0xFF0F4C3A);
  static const emeraldDark = Color(0xFF0A3529);
  static const emeraldDeep = Color(0xFF06231B);

  // Oltin — bezak va urg'u uchun
  static const gold = Color(0xFFC9A646);
  static const goldLight = Color(0xFFEBD596);

  // Pergament — fon va kartalar
  static const parchment = Color(0xFFF5EEDC);
  static const card = Color(0xFFFFFBF1);
  static const cardActive = Color(0xFFF3E8C8);
  static const medallion = Color(0xFFF1E6C6);
  static const border = Color(0xFFE2D3AA);

  // Matn
  static const ink = Color(0xFF2F2A21);
  static const inkSoft = Color(0xFF7D705A);
}

class AppText {
  AppText._();

  static const fontTitle = 'Yotiq';

  /// Playfair Display'da o'zbekcha "Ҳ ҳ" harflari yo'q. Ular boshqa (sans)
  /// shriftda chiqib qolmasligi uchun tizimdagi serif shriftga yo'naltiramiz.
  static const titleFallback = ['serif', 'Noto Serif'];

  /// Ilova nomi (AppBar va splash uchun)
  static const appTitle = TextStyle(
    fontFamily: fontTitle,
    fontFamilyFallback: titleFallback,
    fontStyle: FontStyle.italic,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    fontSize: 22,
    color: AppColors.goldLight,
  );

  /// Ro'yxatdagi trek nomi
  static const trackTitle = TextStyle(
    fontFamily: fontTitle,
    fontFamilyFallback: titleFallback,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    fontSize: 15,
    height: 1.25,
    color: AppColors.ink,
  );

  static const meta = TextStyle(
    fontSize: 12,
    height: 1.3,
    color: AppColors.inkSoft,
  );
}

class AppTheme {
  AppTheme._();

  /// Bir marta hisoblanadi (ColorScheme.fromSeed arzon emas).
  static final ThemeData light = _build();

  static ThemeData _build() {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.emerald,
      brightness: Brightness.light,
    ).copyWith(
      primary: AppColors.emerald,
      onPrimary: Colors.white,
      secondary: AppColors.gold,
      onSecondary: AppColors.emeraldDeep,
      surface: AppColors.parchment,
      onSurface: AppColors.ink,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.parchment,
      // InkSparkle (M3 standarti) birinchi bosishda shader kompilyatsiya qiladi
      // va eski telefonlarda qotish beradi — oddiy ripple yengilroq.
      splashFactory: InkRipple.splashFactory,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.emerald,
        foregroundColor: AppColors.goldLight,
        elevation: 0,
        // Ro'yxat skroll bo'lganda AppBar rangini animatsiya qilmasin
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.gold,
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AppColors.emeraldDark,
        contentTextStyle: TextStyle(color: AppColors.goldLight, fontSize: 14),
        behavior: SnackBarBehavior.floating,
      ),
      tooltipTheme: const TooltipThemeData(
        decoration: BoxDecoration(
          color: AppColors.emeraldDark,
          borderRadius: BorderRadius.all(Radius.circular(6)),
        ),
        textStyle: TextStyle(color: AppColors.goldLight, fontSize: 12),
      ),
    );
  }
}
