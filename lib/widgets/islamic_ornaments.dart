// lib/widgets/islamic_ornaments.dart
//
// Islomiy bezaklar: 8 qirrali yulduz (Rub al-hizb), geometrik naqsh,
// bezakli ajratgich va logotip medalyoni.
//
// Hammasi CustomPainter bilan chiziladi (rasm yuklanmaydi) va statik —
// RepaintBoundary ichida bir marta chizilib, keshdan olinadi.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Ikki kvadratning ustma-ust tushishidan hosil bo'lgan 8 qirrali yulduz
/// konturini [path] ga qo'shadi.
void addOctagram(Path path, Offset c, double r) {
  // Ichki burchaklar radiusi: r * cos(45°) / cos(22.5°)
  final inner = r * 0.7653668647;
  for (var i = 0; i < 16; i++) {
    final a = -math.pi / 2 + i * math.pi / 8;
    final rr = i.isEven ? r : inner;
    final x = c.dx + rr * math.cos(a);
    final y = c.dy + rr * math.sin(a);
    if (i == 0) {
      path.moveTo(x, y);
    } else {
      path.lineTo(x, y);
    }
  }
  path.close();
}

// ---------------------------------------------------------------------------
// Geometrik naqsh (fon uchun)
// ---------------------------------------------------------------------------

class IslamicPatternPainter extends CustomPainter {
  const IslamicPatternPainter({
    required this.color,
    this.cell = 40,
    this.strokeWidth = 1,
  });

  final Color color;
  final double cell;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    // Yulduzlar chetdan chiqib, qo'shni vidjetlar ustiga chizilmasin
    canvas.clipRect(Offset.zero & size);
    final paint =
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth;

    // Katta yulduzlar qo'shnilari bilan uchlari tegib turadi,
    // oradagi kichik yulduzlar esa diagonal uchlarga tegadi.
    final big = cell * 0.5;
    final small = cell * 0.207;
    final cols = (size.width / cell).ceil() + 1;
    final rows = (size.height / cell).ceil() + 1;

    final path = Path();
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final o = Offset(c * cell, r * cell);
        addOctagram(path, o, big);
        addOctagram(path, o, big * 0.42);
        addOctagram(path, o + Offset(cell / 2, cell / 2), small);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant IslamicPatternPainter old) =>
      old.color != color || old.cell != cell || old.strokeWidth != strokeWidth;
}

/// Butun maydonni to'ldiruvchi statik naqsh.
class IslamicPattern extends StatelessWidget {
  const IslamicPattern({
    super.key,
    this.color = const Color(0x24C9A646),
    this.cell = 40,
  });

  final Color color;
  final double cell;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        isComplex: true,
        willChange: false,
        painter: IslamicPatternPainter(color: color, cell: cell),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// AppBar va sarlavhalar foni: yashil gradient + oltin naqsh.
class HeaderBackground extends StatelessWidget {
  const HeaderBackground({super.key, this.cell = 36});

  final double cell;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.emerald, AppColors.emeraldDark],
        ),
      ),
      child: IslamicPattern(color: const Color(0x26C9A646), cell: cell),
    );
  }
}

// ---------------------------------------------------------------------------
// 8 qirrali yulduz medalyon (raqam yoki ikonka uchun)
// ---------------------------------------------------------------------------

class OctagramPainter extends CustomPainter {
  const OctagramPainter({
    this.fill,
    this.stroke,
    this.strokeWidth = 1.2,
    this.innerRing,
  });

  final Color? fill;
  final Color? stroke;
  final double strokeWidth;

  /// Ichki doira chizig'i rangi (ixtiyoriy)
  final Color? innerRing;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - strokeWidth;
    final path = Path();
    addOctagram(path, c, r);

    if (fill != null) {
      canvas.drawPath(path, Paint()..color = fill!);
    }
    if (stroke != null) {
      canvas.drawPath(
        path,
        Paint()
          ..color = stroke!
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeJoin = StrokeJoin.miter,
      );
    }
    if (innerRing != null) {
      canvas.drawCircle(
        c,
        r * 0.62,
        Paint()
          ..color = innerRing!
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
    }
  }

  @override
  bool shouldRepaint(covariant OctagramPainter old) =>
      old.fill != fill ||
      old.stroke != stroke ||
      old.strokeWidth != strokeWidth ||
      old.innerRing != innerRing;
}

class StarMedallion extends StatelessWidget {
  const StarMedallion({
    super.key,
    required this.size,
    this.active = false,
    this.child,
  });

  final double size;
  final bool active;
  final Widget? child;

  static const _idle = OctagramPainter(
    fill: AppColors.medallion,
    stroke: AppColors.gold,
    innerRing: Color(0x80C9A646),
  );
  static const _active = OctagramPainter(
    fill: AppColors.emerald,
    stroke: AppColors.gold,
    strokeWidth: 1.6,
  );

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: active ? _active : _idle,
        child: Center(child: child),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bezakli ajratgich:  ———— ✦ ————
// ---------------------------------------------------------------------------

class OrnamentDivider extends StatelessWidget {
  const OrnamentDivider({
    super.key,
    this.width = 160,
    this.color = AppColors.gold,
  });

  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final fade = color.withValues(alpha: 0);
    return SizedBox(
      width: width,
      height: 12,
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [fade, color]),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: SizedBox.square(
              dimension: 11,
              child: CustomPaint(painter: OctagramPainter(fill: color)),
            ),
          ),
          Expanded(
            child: SizedBox(
              height: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [color, fade]),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Logotip medalyoni (masjid belgisi oltin rangda)
// ---------------------------------------------------------------------------

class LogoMedallion extends StatelessWidget {
  const LogoMedallion({super.key, this.size = 44});

  final double size;

  // asosiy.jpg — binafsha fonda oq belgi. Yashil rang (G) kanalidan
  // shaffoflik olinadi: oq -> oltin, binafsha -> shaffof.
  static const _goldFromWhite = ColorFilter.matrix(<double>[
    0, 0, 0, 0, 235, //
    0, 0, 0, 0, 213, //
    0, 0, 0, 0, 150, //
    0, 1.6, 0, 0, -60, //
  ]);

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.12),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.emeraldDeep,
        border: Border.all(color: AppColors.gold, width: 1.5),
      ),
      child: ColorFiltered(
        colorFilter: _goldFromWhite,
        child: Image.asset(
          'assets/icons/asosiy.jpg',
          // Rasmni kerakli o'lchamda dekodlaymiz (512px emas) — xotira tejaladi
          cacheWidth: (size * dpr).round(),
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }
}
