import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/islamic_ornaments.dart';

class CarModePage extends StatelessWidget {
  final ValueListenable<String> titleListenable;
  final ValueListenable<bool> isPlayingListenable;
  final Future<void> Function() onNext;
  final Future<void> Function() onPrev;
  final Future<void> Function() onToggle;

  const CarModePage({
    super.key,
    required this.titleListenable,
    required this.isPlayingListenable,
    required this.onNext,
    required this.onPrev,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.emeraldDeep,
      appBar: AppBar(
        flexibleSpace: const HeaderBackground(),
        shape: const Border(
          bottom: BorderSide(color: AppColors.gold, width: 1.5),
        ),
        title: Text(
          'Машина режими',
          style: AppText.appTitle.copyWith(fontSize: 20),
        ),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          const Positioned.fill(
            child: IslamicPattern(color: Color(0x12C9A646), cell: 64),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, c) {
                final isWide = c.maxWidth > 480;
                // Past ekranlarda (masalan, gorizontal holatda) sig'ishi uchun
                final mainSize = math
                    .min(170.0, (c.maxHeight - 290) / 1.5)
                    .clamp(90.0, 170.0);
                final sideSize = isWide ? 88.0 : 76.0;
                final titleSize = isWide ? 32.0 : 26.0;

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap:
                      onToggle, // ekranning istalgan joyini bosganda play/pause
                  child: Column(
                    children: [
                      const SizedBox(height: 28),
                      ValueListenableBuilder<String>(
                        valueListenable: titleListenable,
                        builder:
                            (_, title, __) => Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              child: Text(
                                title.isEmpty ? '—' : title,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.trackTitle.copyWith(
                                  color: AppColors.goldLight,
                                  fontSize: titleSize,
                                  height: 1.3,
                                  fontWeight: FontWeight.w700,
                                  fontVariations: const [
                                    FontVariation('wght', 700),
                                  ],
                                ),
                              ),
                            ),
                      ),
                      const SizedBox(height: 14),
                      const OrnamentDivider(width: 220),
                      const Spacer(),
                      // Katta tugma: oltin doira atrofida 8 qirrali yulduz
                      SizedBox.square(
                        dimension: mainSize * 1.5,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            const Positioned.fill(
                              child: CustomPaint(
                                painter: OctagramPainter(
                                  fill: AppColors.emerald,
                                  stroke: AppColors.gold,
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                            ValueListenableBuilder<bool>(
                              valueListenable: isPlayingListenable,
                              builder:
                                  (_, playing, __) => _RoundControl(
                                    icon:
                                        playing
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
                                    size: mainSize,
                                    onTap: onToggle,
                                    bg: AppColors.gold,
                                    iconColor: AppColors.emeraldDeep,
                                    border: AppColors.goldLight,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 36),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _RoundControl(
                              icon: Icons.skip_previous_rounded,
                              size: sideSize,
                              onTap: onPrev,
                              bg: AppColors.emerald,
                              iconColor: AppColors.goldLight,
                              border: AppColors.gold,
                            ),
                            _RoundControl(
                              icon: Icons.skip_next_rounded,
                              size: sideSize,
                              onTap: onNext,
                              bg: AppColors.emerald,
                              iconColor: AppColors.goldLight,
                              border: AppColors.gold,
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(height: 20),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundControl extends StatelessWidget {
  final IconData icon;
  final double size;
  final VoidCallback onTap;
  final Color bg;
  final Color iconColor;
  final Color border;

  const _RoundControl({
    required this.icon,
    required this.size,
    required this.onTap,
    required this.bg,
    required this.iconColor,
    required this.border,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      shape: CircleBorder(side: BorderSide(color: border, width: 2)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, color: iconColor, size: size * 0.5),
        ),
      ),
    );
  }
}
