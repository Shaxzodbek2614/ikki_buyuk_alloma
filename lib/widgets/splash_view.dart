// lib/widgets/splash_view.dart
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'islamic_ornaments.dart';

/// Ilova ishga tushayotganda ko'rinadigan ekran.
class SplashView extends StatelessWidget {
  const SplashView({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.parchment,
      body: Stack(
        children: [
          const Positioned.fill(
            child: IslamicPattern(color: Color(0x1FC9A646), cell: 52),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ',
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 26,
                      height: 1.7,
                      color: AppColors.emerald,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const OrnamentDivider(width: 200),
                  const SizedBox(height: 24),
                  const LogoMedallion(size: 96),
                  const SizedBox(height: 18),
                  Text(
                    'Икки буюк Аллома',
                    textAlign: TextAlign.center,
                    style: AppText.appTitle.copyWith(
                      color: AppColors.emeraldDark,
                      fontSize: 28,
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (message == null)
                    const SizedBox.square(
                      dimension: 26,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  else
                    Text(
                      message!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.inkSoft),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
