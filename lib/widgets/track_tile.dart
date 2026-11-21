// lib/widgets/track_tile.dart
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../model/track.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'islamic_ornaments.dart';

/// Ro'yxatdagi bitta trek kartasi.
///
/// Balandligi qat'iy ([extentFor]) — shunda ListView `itemExtent` bilan
/// tez ishlaydi va kerakli trekka aniq skroll qilinadi.
class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    required this.number,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
    required this.onDownload,
    this.progress,
    this.listIsNumbered = false,
  });

  final Track track;
  final int number;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onDownload;

  /// Yuklab olish jarayoni (0..1). null bo'lsa — yuklanmayapti.
  final ValueListenable<double>? progress;

  /// Ro'yxatdagi nomlarning ko'pchiligida o'z raqami bor. Bunda raqamsiz
  /// trekka (masalan, kirish so'zi) tartib raqami emas, belgi qo'yiladi —
  /// aks holda raqamlar takrorlanib qoladi.
  final bool listIsNumbered;

  /// Nom boshidagi raqam ("8. Мулла..." -> 8). Yo'q bo'lsa null.
  static int? ownNumberOf(String title) {
    final m = _leadingNumber.firstMatch(title);
    if (m == null || title.substring(m.end).trim().isEmpty) return null;
    return int.tryParse(m.group(1)!);
  }

  static const double _outerV = 4;
  static const double _innerV = 10;

  /// Matn kattaligi (accessibility) hisobga olingan karta balandligi.
  static double extentFor(BuildContext context) {
    final ts = MediaQuery.textScalerOf(context);
    final title = ts.scale(AppText.trackTitle.fontSize!) * 1.25 * 2;
    final meta = math.max(ts.scale(AppText.meta.fontSize!) * 1.3, 14.0);
    final h = title + 4 + meta + _innerV * 2 + _outerV * 2 + 2;
    return math.max(h, 84.0).ceilToDouble();
  }

  static final _shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
    side: const BorderSide(color: AppColors.border),
  );
  static final _activeShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
    side: const BorderSide(color: AppColors.gold, width: 1.5),
  );

  // "8. Мулла..." / "9.Қўшничилик" / "12) ..." — nom boshidagi raqam
  static final _leadingNumber = RegExp(r'^\s*(\d{1,4})\s*[.)\-–—:]\s*');

  @override
  Widget build(BuildContext context) {
    final shape = isCurrent ? _activeShape : _shape;
    // Nomda o'z raqami bo'lsa — yulduzda o'sha raqam, nomda esa takrorlanmaydi
    final own = ownNumberOf(track.title);
    final title =
        own == null
            ? track.title
            : track.title.substring(
              _leadingNumber.firstMatch(track.title)!.end,
            );
    // Raqamlangan ro'yxatdagi raqamsiz trek (boshidagi kirish audio) — belgi
    final int? badge = own ?? (listIsNumbered ? null : number);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: _outerV),
      child: Material(
        color: isCurrent ? AppColors.cardActive : AppColors.card,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, _innerV, 4, _innerV),
            child: Row(
              children: [
                StarMedallion(
                  size: 46,
                  active: isCurrent,
                  child:
                      isCurrent
                          ? Icon(
                            isPlaying
                                ? Icons.graphic_eq_rounded
                                : Icons.pause_rounded,
                            size: 20,
                            color: AppColors.goldLight,
                          )
                          : badge == null
                          ? const Icon(
                            Icons.menu_book_rounded,
                            size: 18,
                            color: AppColors.emerald,
                          )
                          : Text(
                            '$badge',
                            style: TextStyle(
                              fontSize: badge > 99 ? 11 : 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.emerald,
                            ),
                          ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style:
                            isCurrent
                                ? AppText.trackTitle.copyWith(
                                  color: AppColors.emeraldDark,
                                )
                                : AppText.trackTitle,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 13,
                            color: AppColors.inkSoft,
                          ),
                          const SizedBox(width: 4),
                          Text(fmtClock(track.duration), style: AppText.meta),
                          const SizedBox(width: 12),
                          const Icon(
                            Icons.sd_storage_outlined,
                            size: 13,
                            color: AppColors.inkSoft,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              fmtSize(track.sizeMb),
                              style: AppText.meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                _buildTrailing(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTrailing() {
    final p = progress;
    if (p != null) {
      // Faqat shu kichik vidjet qayta chiziladi, butun sahifa emas
      return SizedBox.square(
        dimension: 44,
        child: Center(
          child: ValueListenableBuilder<double>(
            valueListenable: p,
            builder:
                (_, v, __) => Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.square(
                      dimension: 30,
                      child: CircularProgressIndicator(
                        value: v,
                        strokeWidth: 2.5,
                        color: AppColors.gold,
                        backgroundColor: AppColors.border,
                      ),
                    ),
                    Text(
                      '${(v * 100).round()}',
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
          ),
        ),
      );
    }
    if (track.isDownloaded) {
      return const SizedBox.square(
        dimension: 44,
        child: Tooltip(
          message: 'Юклаб олинган',
          child: Icon(
            Icons.download_done_rounded,
            color: AppColors.emerald,
            size: 22,
          ),
        ),
      );
    }
    return IconButton(
      tooltip: 'Юклаб олиш',
      onPressed: onDownload,
      color: AppColors.inkSoft,
      icon: const Icon(Icons.file_download_outlined),
    );
  }
}
