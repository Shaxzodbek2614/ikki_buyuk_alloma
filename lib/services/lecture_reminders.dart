// lib/services/lecture_reminders.dart
//
// Ma'ruza tavsiyalari (mahalliy bildirishnomalar):
//  • har juma kuni ertalab — jumaga oid ma'ruza (bo'lmasa ixtiyoriysi);
//  • har 2–3 kunda kechqurun — o'sha kunga mos ma'ruza (Ramazon, Hayit,
//    Mavlid, Ashuro ...), mos kelmasa — ixtiyoriy ma'ruza.
//
// Bildirishnomalar ~4 hafta oldinga rejalashtiriladi va ilova har ochilganda
// yangilanadi. Kunlar jadvali deterministik (sanaga bog'liq), shuning uchun
// ilovani tez-tez ochish "2–3 kunda bir" ritmini buzmaydi.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../model/track.dart';

/// Kun mavzusi: kalit so'zlar bo'yicha mos ma'ruza qidiriladi.
class DayTheme {
  const DayTheme(this.title, this.keywords);

  /// Bildirishnoma sarlavhasi (masalan, "Жума муборак!")
  final String title;
  final List<String> keywords;

  bool matches(Track t) {
    final s = t.title.toLowerCase();
    return keywords.any(s.contains);
  }
}

class LectureReminders {
  LectureReminders._();
  static final LectureReminders instance = LectureReminders._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<int> _taps = StreamController<int>.broadcast();
  bool _initialized = false;

  /// Bildirishnoma bosilganda — trek id si.
  Stream<int> get taps => _taps.stream;

  static const _prefEnabled = 'reminders_enabled';

  // Faqat o'zimizning id oralig'imiz (audio_service bildirishnomasiga tegmaymiz)
  static const _idFrom = 7000;
  static const _previewId = 7199;

  static const _horizonDays = 28;
  static const _fridayHour = 10; // juma namozidan oldin
  static const _regularHour = 20; // kechqurun

  static const _juma = DayTheme('Жума муборак!', [
    'жума',
    'жумъа',
    "juma",
    "jum'a",
  ]);

  // ---------------------------------------------------------------------------
  // Ishga tushirish
  // ---------------------------------------------------------------------------

  /// Ilova bildirishnoma bosilib ochilgan bo'lsa — o'sha trek id sini qaytaradi.
  Future<int?> init() async {
    if (_initialized) return null;
    _initialized = true;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
        ),
        onDidReceiveNotificationResponse: (r) {
          final id = int.tryParse(r.payload ?? '');
          if (id != null) _taps.add(id);
        },
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        return int.tryParse(launch?.notificationResponse?.payload ?? '');
      }
    } catch (e) {
      debugPrint('LectureReminders.init: $e');
    }
    return null;
  }

  Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefEnabled) ?? true;
  }

  Future<void> setEnabled(bool value, List<Track> tracks) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefEnabled, value);
    await reschedule(tracks);
  }

  // ---------------------------------------------------------------------------
  // Rejalashtirish
  // ---------------------------------------------------------------------------

  Future<void> reschedule(List<Track> tracks) async {
    if (!_initialized) return;
    try {
      await _cancelScheduled();
      if (tracks.isEmpty || !await isEnabled()) return;

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final rnd = math.Random();
      final used = <int>{};
      var nextId = _idFrom;

      for (var d = 0; d <= _horizonDays && nextId < _previewId; d++) {
        final day = today.add(Duration(days: d));
        final isFriday = day.weekday == DateTime.friday;
        if (!isFriday && !_isRegularDay(day)) continue;

        final at = DateTime(
          day.year,
          day.month,
          day.day,
          isFriday ? _fridayHour : _regularHour,
        );
        if (!at.isAfter(now.add(const Duration(minutes: 1)))) continue;

        final s = suggestFor(day, tracks, rnd: rnd, exclude: used);
        if (s == null) continue;
        used.add(s.track.id);

        await _plugin.zonedSchedule(
          id: nextId++,
          // Qurilma vaqti bo'yicha aniq lahza (UTC orqali) — tz bazasi shart emas
          scheduledDate: tz.TZDateTime.from(at, tz.UTC),
          notificationDetails: _details(s.body),
          // Aniq budilnik ruxsati kerak emas; Android bir necha daqiqaga surishi mumkin
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: s.title,
          body: s.body,
          payload: '${s.track.id}',
        );
      }
    } catch (e) {
      debugPrint('LectureReminders.reschedule: $e');
    }
  }

  /// Hozir bitta namunaviy tavsiya ko'rsatish (tugmani uzoq bosganda).
  Future<void> showPreview(List<Track> tracks) async {
    if (!_initialized || tracks.isEmpty) return;
    final s = suggestFor(DateTime.now(), tracks);
    if (s == null) return;
    await _plugin.show(
      id: _previewId,
      title: s.title,
      body: s.body,
      notificationDetails: _details(s.body),
      payload: '${s.track.id}',
    );
  }

  Future<void> _cancelScheduled() async {
    final pending = await _plugin.pendingNotificationRequests();
    for (final p in pending) {
      if (p.id >= _idFrom && p.id < _previewId) {
        await _plugin.cancel(id: p.id);
      }
    }
  }

  NotificationDetails _details(String body) => NotificationDetails(
    android: AndroidNotificationDetails(
      'lecture_suggestions',
      'Маъруза тавсиялари',
      channelDescription:
          'Жума куни ва ҳар 2–3 кунда тинглаш учун маъруза тавсия қилади',
      icon: 'ic_notification',
      color: const Color(0xFF0F4C3A),
      styleInformation: BigTextStyleInformation(body),
      category: AndroidNotificationCategory.recommendation,
    ),
  );

  /// Kunlar jadvali: 2, 3, 2, 3 ... kun oraliq bilan (sanaga bog'liq, barqaror).
  static bool _isRegularDay(DateTime day) {
    final n =
        DateTime.utc(
          day.year,
          day.month,
          day.day,
        ).difference(DateTime.utc(2024, 1, 1)).inDays;
    final r = n % 5;
    // Juma oldi va ertasi kuni oddiy tavsiya yubormaymiz — ketma-ket bo'lmasin
    final nearFriday =
        day.weekday == DateTime.thursday || day.weekday == DateTime.saturday;
    return (r == 0 || r == 2) && !nearFriday;
  }

  // ---------------------------------------------------------------------------
  // Ma'ruza tanlash
  // ---------------------------------------------------------------------------

  /// Berilgan kun uchun tavsiya: avval kun mavzusiga mos, bo'lmasa ixtiyoriy.
  static Suggestion? suggestFor(
    DateTime day,
    List<Track> tracks, {
    math.Random? rnd,
    Set<int> exclude = const {},
  }) {
    if (tracks.isEmpty) return null;
    rnd ??= math.Random();
    final isFriday = day.weekday == DateTime.friday;

    final themes = <DayTheme>[if (isFriday) _juma, ...hijriThemesFor(day)];
    for (final theme in themes) {
      var pool = tracks.where(theme.matches).toList();
      if (pool.isEmpty) continue;
      final fresh = pool.where((t) => !exclude.contains(t.id)).toList();
      if (fresh.isNotEmpty) pool = fresh;
      final t = pool[rnd.nextInt(pool.length)];
      return Suggestion(
        track: t,
        title: theme.title,
        body: '«${_clean(t.title)}» маърузасини тинглаб олинг.${_by(t)}',
      );
    }

    var pool = tracks.where((t) => !exclude.contains(t.id)).toList();
    if (pool.isEmpty) pool = tracks;
    final t = pool[rnd.nextInt(pool.length)];
    return Suggestion(
      track: t,
      title: isFriday ? 'Жума муборак!' : 'Бугунги маъруза',
      body: '«${_clean(t.title)}»${_by(t)}\nТинглаш учун босинг.',
    );
  }

  static String _by(Track t) {
    final m = t.masterName;
    return (m == null || m.isEmpty) ? '' : '\n$m';
  }

  /// Nom boshidagi "12." kabi raqamni olib tashlash.
  static String _clean(String title) =>
      title.replaceFirst(RegExp(r'^\s*\d{1,4}\s*[.)\-–—:]\s*'), '').trim();

  // ---------------------------------------------------------------------------
  // Hijriy taqvim (Kuwaiti algoritmi, ±1 kun aniqlik — mavzu uchun yetarli)
  // ---------------------------------------------------------------------------

  static List<DayTheme> hijriThemesFor(DateTime day) {
    final h = toHijri(day);
    final m = h.month, d = h.day;
    return [
      if (m == 9)
        const DayTheme('Муборак Рамазон ойи', [
          'рамазон',
          'рўза',
          'руза',
          'таровеҳ',
          'ифтор',
          'саҳарлик',
          'қадр',
          'ramazon',
          "ro'za",
        ]),
      if (m == 10 && d <= 3)
        const DayTheme('Рамазон ҳайити муборак!', ['ҳайит', 'фитр', 'hayit']),
      if (m == 12 && d <= 13)
        const DayTheme('Зулҳижжа ойининг муборак кунлари', [
          'қурбон',
          'ҳаж',
          'арафа',
          'зулҳижжа',
          'ҳайит',
          'qurbon',
          'haj',
        ]),
      if (m == 1 && d <= 10)
        const DayTheme('Муҳаррам ойи', [
          'муҳаррам',
          'ашуро',
          'ашура',
          'ҳижрат',
          'muharram',
        ]),
      if (m == 3)
        const DayTheme('Мавлид ойи', [
          'мавлид',
          'сийрат',
          'пайғамбар',
          'расулуллоҳ',
          'набий',
          'mavlid',
          'siyrat',
        ]),
      if (m == 7)
        const DayTheme('Ражаб ойи', ['ражаб', 'меърож', 'исро', 'rajab']),
      if (m == 8) const DayTheme('Шаъбон ойи', ['шаъбон', 'барот', "sha'bon"]),
    ];
  }

  static ({int year, int month, int day}) toHijri(DateTime date) {
    var y = date.year, m = date.month;
    final d = date.day;
    if (m < 3) {
      y -= 1;
      m += 12;
    }
    final a = (y / 100).floor();
    final b = 2 - a + (a / 4).floor();
    final jd =
        (365.25 * (y + 4716)).floor() +
        (30.6001 * (m + 1)).floor() +
        d +
        b -
        1524;

    const iyear = 10631 / 30;
    const epoch = 1948084;
    const shift = 8.01 / 60;
    var z = jd - epoch;
    final cyc = (z / 10631).floor();
    z -= 10631 * cyc;
    final j = ((z - shift) / iyear).floor();
    final iy = 30 * cyc + j;
    z -= (j * iyear + shift).floor();
    var im = ((z + 28.5001) / 29.5).floor();
    if (im == 13) im = 12;
    final id = z - (29.5001 * im - 29).floor();
    return (year: iy, month: im, day: id);
  }
}

class Suggestion {
  const Suggestion({
    required this.track,
    required this.title,
    required this.body,
  });

  final Track track;
  final String title;
  final String body;
}
