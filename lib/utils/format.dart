// lib/utils/format.dart

String _two(int n) => n.toString().padLeft(2, '0');

/// 1:05:09 yoki 05:09 ko'rinishida. Davomiylik noma'lum bo'lsa — "—".
String fmtClock(Duration? d) {
  if (d == null || d <= Duration.zero) return '—';
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60);
  return h > 0 ? '$h:${_two(m)}:${_two(s)}' : '${_two(m)}:${_two(s)}';
}

/// Slayder yonidagi vaqt (har doim raqam ko'rsatadi).
String fmtPosition(Duration d) {
  if (d.isNegative) d = Duration.zero;
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60);
  return h > 0 ? '$h:${_two(m)}:${_two(s)}' : '${_two(m)}:${_two(s)}';
}

String fmtSize(double? mb) =>
    mb == null ? '—' : '${mb.toStringAsFixed(1).replaceAll('.', ',')} Мб';
