// lib/pages/home_page.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio_handler/my_audio_handler.dart';
import '../model/track.dart';
import '../services/lecture_reminders.dart';
import '../theme/app_theme.dart';
import '../widgets/islamic_ornaments.dart';
import '../widgets/now_playing_bar.dart';
import '../widgets/splash_view.dart';
import '../widgets/track_tile.dart';
import 'now_playing_page.dart';

class HomePage extends StatefulWidget {
  final MyAudioHandler audioHandler;
  const HomePage({super.key, required this.audioHandler});

  @override
  State<HomePage> createState() => _HomePageState();
}

// Ustoz (master) bo'yicha guruh
class MasterGroup {
  final int id;
  final String name;
  final List<Track> tracks;
  MasterGroup({required this.id, required this.name, required this.tracks});

  /// Nomlarning kamida yarmi raqam bilan boshlanadimi (bir marta hisoblanadi)
  late final bool titlesNumbered =
      tracks.isNotEmpty &&
      tracks.where((t) => TrackTile.ownNumberOf(t.title) != null).length * 2 >=
          tracks.length;
}

/// Katta JSON'ni fon isolate'da o'qish uchun (UI qotmasligi uchun).
List<Map<String, dynamic>> _decodeJsonList(String s) =>
    List<Map<String, dynamic>>.from(jsonDecode(s) as List);

class _HomePageState extends State<HomePage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  // === Services
  MyAudioHandler get audioHandler => widget.audioHandler;

  // === API
  // Build paytida almashtirish mumkin (masalan, server ko'chsa yoki sinov uchun):
  //   flutter build appbundle --dart-define=API_URL=https://.../api/audios/
  static const String apiUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://138.197.209.42/api/audios/',
  );
  final Dio _dio = Dio(
    BaseOptions(connectTimeout: const Duration(seconds: 15)),
  );

  // === Persist keys
  static const _prefKeyLastState = 'last_playback_state';
  static const _prefKeyMasters = 'cached_masters_map'; // id->name
  static const _prefKeyDurations = 'cached_durations_ms'; // trackId -> ms
  static const _prefKeyRawTracks = 'cached_tracks_raw_list'; // API xom ro'yxat

  late final Future<SharedPreferences> _prefs = SharedPreferences.getInstance();

  // CarMode uchun VN'lar
  final ValueNotifier<String> _titleVN = ValueNotifier<String>('');
  final ValueNotifier<bool> _playingVN = ValueNotifier<bool>(false);

  // === UI / Net
  bool _loaded = false;
  bool _refreshing = false; // serverdan yangilanmoqda
  bool _online = true;
  String? _error;

  // === Data
  final Map<int, String> _masters = {};
  List<MasterGroup> _groups = [];

  // === Playback mirrors
  StreamSubscription<PlaybackState>? _psSub;
  StreamSubscription<MediaItem?>? _miSub;
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  StreamSubscription<int>? _reminderTapSub;

  // === Ma'ruza tavsiyalari (bildirishnoma)
  final LectureReminders _reminders = LectureReminders.instance;
  bool _remindersOn = true;

  bool isPlaying = false;
  Duration duration = Duration.zero;
  String nowTitle = '';
  String nowArtist = '';
  int _playingTab = 0;
  int? _currentTrackId;
  final Map<int, int> _currentIndexMap = {}; // tab -> index

  // === Scroll per tab
  final Map<int, ScrollController> _tabScrollCtrls = {};
  TabController? _tabCtrl;
  double _tileExtent = 86;

  // === Downloads (har trek uchun alohida notifier — butun sahifa qayta chizilmaydi)
  final Map<int, ValueNotifier<double>> _progress = {};
  String? _tracksDir;

  // === Saqlash
  Timer? _debounceSaver;
  Timer? _periodicSaver;
  bool _restoring = false;

  // === Duration cache
  Map<String, int> _durationCache = {};
  Timer? _durationSaver;

  // ==== Utils
  String _safe(String s) =>
      s
          .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

  Duration? _parseDuration(String? s) {
    if (s == null || s.isEmpty) return null;
    final p = s.split(':');
    int h = 0, m = 0;
    double sec = 0;
    if (p.length == 3) {
      h = int.tryParse(p[0]) ?? 0;
      m = int.tryParse(p[1]) ?? 0;
      sec = double.tryParse(p[2]) ?? 0;
    } else if (p.length == 2) {
      m = int.tryParse(p[0]) ?? 0;
      sec = double.tryParse(p[1]) ?? 0;
    } else {
      sec = double.tryParse(p[0]) ?? 0;
    }
    final ms = (h * 3600 + m * 60) * 1000 + (sec * 1000).round();
    return ms > 0 ? Duration(milliseconds: ms) : null;
  }

  bool _isOnline(List<ConnectivityResult> r) =>
      r.any((x) => x != ConnectivityResult.none);

  /// Telefonda internet bor, lekin server javob bermasa — buni aniq aytamiz
  /// ("internetni tekshiring" deyish foydalanuvchini chalg'itadi).
  String _netErrorText(Object e) {
    if (!_online) return 'Интернетга уланинг';
    if (e is DioException) {
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.connectionError:
        case DioExceptionType.receiveTimeout:
          return 'Сервер жавоб бермаяпти, кейинроқ уриниб кўринг';
        case DioExceptionType.badResponse:
          return 'Сервер хатоси (${e.response?.statusCode})';
        default:
          break;
      }
    }
    return 'Сервер билан боғланиб бўлмади, кейинроқ уриниб кўринг';
  }

  void _showSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  // ==== Disk paths (yo'l bir marta aniqlanadi)
  Future<String> _tracksDirPath() async {
    final cached = _tracksDir;
    if (cached != null) return cached;
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/tracks');
    if (!await folder.exists()) await folder.create(recursive: true);
    return _tracksDir = folder.path;
  }

  String _fileNameFor(Track t) => '${t.masterId}_${t.id}_${_safe(t.title)}.mp3';

  Future<File> _localFileFor(Track t) async =>
      File('${await _tracksDirPath()}/${_fileNameFor(t)}');

  /// Papkani BIR MARTA o'qiymiz. Avval har bir trek uchun alohida
  /// `getApplicationDocumentsDirectory` + `exists()` chaqirilardi.
  Future<Set<String>> _listDownloadedNames() async {
    final names = <String>{};
    try {
      final dir = Directory(await _tracksDirPath());
      await for (final e in dir.list()) {
        if (e is! File) continue;
        final name = e.path.split('/').last;
        if (name.toLowerCase().endsWith('.mp3')) {
          names.add(name);
        } else if (name.endsWith('.part') && _progress.isEmpty) {
          // Yarim qolgan yuklamalar (ilova yopilib qolgan bo'lsa)
          unawaited(e.delete().then((_) {}, onError: (_) {}));
        }
      }
    } catch (_) {}
    return names;
  }

  // ==== Duration cache helpers
  void _loadDurationCache(SharedPreferences prefs) {
    final raw = prefs.getString(_prefKeyDurations);
    if (raw == null) return;
    try {
      final m = (jsonDecode(raw) as Map).cast<String, dynamic>();
      _durationCache = m.map((k, v) => MapEntry(k, (v as num).toInt()));
    } catch (_) {}
  }

  Duration? _cachedDuration(int trackId) {
    final ms = _durationCache['$trackId'];
    return (ms != null && ms > 0) ? Duration(milliseconds: ms) : null;
  }

  /// Pleyer aniqlagan davomiylikni (API bermagan bo'lsa) eslab qolamiz.
  void _rememberDuration(int trackId, Duration d) {
    var changed = false;
    for (final g in _groups) {
      for (final t in g.tracks) {
        if (t.id == trackId && t.duration == null) {
          t.duration = d;
          changed = true;
        }
      }
    }
    if (!changed) return;
    _durationCache['$trackId'] = d.inMilliseconds;
    _durationSaver?.cancel();
    _durationSaver = Timer(const Duration(seconds: 3), () async {
      final prefs = await _prefs;
      await prefs.setString(_prefKeyDurations, jsonEncode(_durationCache));
    });
  }

  void _loadMastersCache(SharedPreferences prefs) {
    final saved = prefs.getString(_prefKeyMasters);
    if (saved == null) return;
    try {
      final map = (jsonDecode(saved) as Map).cast<String, dynamic>();
      for (final e in map.entries) {
        final id = int.tryParse(e.key);
        if (id != null) _masters[id] = e.value.toString();
      }
    } catch (_) {}
  }

  // ==== Ma'lumotlardan guruhlar tuzish
  List<MasterGroup> _buildGroups(
    List<Map<String, dynamic>> raw,
    Set<String> downloaded,
    String dir,
  ) {
    final map = <int, MasterGroup>{};
    final order = <int>[];

    for (final j in raw) {
      try {
        final master = j['master'] as Map<String, dynamic>;
        final mid = (master['id'] as num).toInt();
        final mname =
            (master['name'] as String?) ?? _masters[mid] ?? 'Устоз $mid';
        _masters[mid] = mname;

        final g = map.putIfAbsent(mid, () {
          order.add(mid);
          return MasterGroup(id: mid, name: mname, tracks: []);
        });

        final id = (j['id'] as num).toInt();
        final t = Track(
          (j['name'] as String?) ?? 'Трек $id',
          null,
          id: id,
          url: j['file'] as String?,
          masterId: mid,
          masterName: mname,
          duration:
              _parseDuration(j['duration'] as String?) ?? _cachedDuration(id),
          sizeMb: (j['size'] as num?)?.toDouble(),
        );

        final name = _fileNameFor(t);
        if (downloaded.contains(name)) t.localPath = '$dir/$name';
        g.tracks.add(t);
      } catch (_) {
        // Noto'g'ri yozuvni tashlab ketamiz, qolganlari ishlayveradi
      }
    }
    return [for (final id in order) map[id]!];
  }

  Future<List<MasterGroup>?> _groupsFromCachedRaw() async {
    try {
      final prefs = await _prefs;
      final saved = prefs.getString(_prefKeyRawTracks);
      if (saved == null) return null;
      final raw =
          saved.length > 50000
              ? await compute(_decodeJsonList, saved)
              : _decodeJsonList(saved);
      final dir = await _tracksDirPath();
      final names = await _listDownloadedNames();
      final groups = _buildGroups(raw, names, dir);
      return groups.isEmpty ? null : groups;
    } catch (_) {
      return null;
    }
  }

  Future<List<MasterGroup>?> _groupsFromDisk() async {
    try {
      final dir = await _tracksDirPath();
      final names = await _listDownloadedNames();
      if (names.isEmpty) return null;

      final map = <int, MasterGroup>{};
      var fallbackId = -1;
      for (final name in names) {
        final base = name.substring(0, name.length - 4);
        final parts = base.split('_'); // masterId_trackId_title
        int? masterId;
        int? trackId;
        var title = base;
        if (parts.length >= 3) {
          masterId = int.tryParse(parts[0]);
          trackId = int.tryParse(parts[1]);
          title = parts.sublist(2).join('_');
        }
        final mid = masterId ?? -1;
        final tid = trackId ?? fallbackId--;
        final mname =
            _masters[mid] ?? (mid == -1 ? 'Юклаб олинганлар' : 'Устоз $mid');
        _masters[mid] = mname;

        final path = '$dir/$name';
        double? sizeMb;
        try {
          sizeMb = (await File(path).length()) / (1024 * 1024);
        } catch (_) {}

        map
            .putIfAbsent(
              mid,
              () => MasterGroup(id: mid, name: mname, tracks: []),
            )
            .tracks
            .add(
              Track(
                title,
                null,
                id: tid,
                masterId: mid,
                masterName: mname,
                duration: _cachedDuration(tid),
                sizeMb: sizeMb,
              )..localPath = path,
            );
      }

      final groups =
          map.values.toList()..sort((a, b) => a.name.compareTo(b.name));
      for (final g in groups) {
        g.tracks.sort((a, b) => a.id.compareTo(b.id));
      }
      return groups;
    } catch (_) {
      return null;
    }
  }

  /// Serverdan yangilash. Muvaffaqiyatli bo'lsa ro'yxat almashtiriladi.
  Future<bool> _refreshFromApi() async {
    if (_refreshing) return false;
    _refreshing = true;
    if (mounted && _loaded) setState(() {});
    try {
      final res = await _dio.get<dynamic>(
        apiUrl,
        options: Options(receiveTimeout: const Duration(seconds: 20)),
      );
      // Dio katta JSON'ni o'zi fon isolate'da o'qiydi
      final data =
          res.data is String ? jsonDecode(res.data as String) : res.data;
      if (data is! List) throw const FormatException('Нотўғри JSON');
      final raw = List<Map<String, dynamic>>.from(data);

      final dir = await _tracksDirPath();
      final names = await _listDownloadedNames();
      final groups = _buildGroups(raw, names, dir);

      // Kesh: ustoz nomlari + xom ro'yxat
      final prefs = await _prefs;
      final names2 = _masters.map((k, v) => MapEntry(k.toString(), v));
      unawaited(prefs.setString(_prefKeyMasters, jsonEncode(names2)));
      unawaited(prefs.setString(_prefKeyRawTracks, jsonEncode(raw)));

      if (!mounted) return true;
      _error = null;
      _applyGroups(groups);
      unawaited(_reminders.reschedule(_allTracks));
      return true;
    } catch (_) {
      _error = 'Сервер билан боғланиб бўлмади';
      return false;
    } finally {
      _refreshing = false;
      if (mounted && _loaded) setState(() {});
    }
  }

  void _applyGroups(List<MasterGroup> groups) {
    final oldLen = _groups.length;
    _groups = groups;
    _syncPlayingIndex();

    if (_loaded && groups.length != oldLen) {
      final old = _tabCtrl;
      _tabCtrl = _makeTabController(old?.index ?? _playingTab);
      // Eski kontrollerni vidjetlar undan uzilgandan keyin yo'q qilamiz
      WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
    }
    setState(() {});
  }

  TabController? _makeTabController(int initial) {
    if (_groups.isEmpty) return null;
    return TabController(
      length: _groups.length,
      vsync: this,
      initialIndex: initial.clamp(0, _groups.length - 1),
    );
  }

  /// Hozirgi trek qaysi tab/indeksdaligini topish.
  void _syncPlayingIndex() {
    final id = _currentTrackId;
    if (id == null || _groups.isEmpty) return;
    final tabs = [
      if (_playingTab >= 0 && _playingTab < _groups.length) _playingTab,
      for (var i = 0; i < _groups.length; i++)
        if (i != _playingTab) i,
    ];
    for (final tab in tabs) {
      final idx = _groups[tab].tracks.indexWhere((t) => t.id == id);
      if (idx != -1) {
        _playingTab = tab;
        _currentIndexMap[tab] = idx;
        return;
      }
    }
  }

  // ==== Downloads
  void _markDownloaded(int trackId, String path) {
    for (final g in _groups) {
      for (final t in g.tracks) {
        if (t.id == trackId) t.localPath = path;
      }
    }
  }

  Future<void> _downloadTrack(Track t, {bool silent = false}) async {
    if (t.isDownloaded || _progress.containsKey(t.id)) return;
    if (!_online) {
      if (!silent) _showSnack('Интернетга уланинг');
      return;
    }
    final url = t.url;
    if (url == null || url.isEmpty) {
      if (!silent) _showSnack('URL топилмади');
      return;
    }

    final progress = ValueNotifier<double>(0);
    setState(() => _progress[t.id] = progress);

    final file = await _localFileFor(t);
    // Avval .part faylga yozamiz: yuklash uzilsa, chala fayl
    // "yuklab olingan" deb hisoblanib qolmaydi.
    final tmp = File('${file.path}.part');
    try {
      await _dio.download(
        url,
        tmp.path,
        onReceiveProgress: (r, total) {
          if (total <= 0) return;
          final v = r / total;
          // 1% qadam bilan yangilaymiz (avval har paketda butun sahifa qayta chizilardi)
          if (v - progress.value >= 0.01 || v >= 1) progress.value = v;
        },
      );
      await tmp.rename(file.path);
      _markDownloaded(t.id, file.path);
      t.localPath = file.path;
      await audioHandler.promoteToLocalByTrackId(t.id, file.path);
      if (!silent) _showSnack('Юклаб олинди');
    } catch (e) {
      try {
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}
      if (!silent) _showSnack('Юклаб бўлмади. ${_netErrorText(e)}');
    } finally {
      _progress.remove(t.id)?.dispose();
      if (mounted) setState(() {});
    }
  }

  /// Navbatdagi keyingi trekni jim (SnackBar'siz) oldindan yuklab qo'yish.
  void _prefetchNext() {
    if (!_online) return;
    final tab = _playingTab;
    if (tab < 0 || tab >= _groups.length) return;
    final list = _groups[tab].tracks;
    final idx = _currentIndexMap[tab];
    if (idx == null || list.isEmpty) return;
    final next = list[(idx + 1) % list.length];
    if (!next.isDownloaded) _downloadTrack(next, silent: true);
  }

  // ==== Player helpers
  Future<void> _onItemTap(int tab, int index) async {
    if (tab < 0 || tab >= _groups.length) return;
    final list = _groups[tab].tracks;
    if (index < 0 || index >= list.length) return;
    final t = list[index];

    // Hozirgi trekni bosish — pauza/davom (boshidan qayta boshlamaydi)
    if (t.id == _currentTrackId && tab == _playingTab) {
      await _togglePlay();
      return;
    }
    if (!t.isDownloaded && !_online) {
      _showSnack('Бу трек юклаб олинмаган. Интернетга уланинг');
      return;
    }

    setState(() {
      _playingTab = tab;
      _currentIndexMap[tab] = index;
      _currentTrackId = t.id;
      nowTitle = t.title;
      nowArtist = t.masterName ?? '';
      duration = t.duration ?? Duration.zero;
    });

    try {
      await audioHandler.playQueue(list, startIndex: index);
      await audioHandler.play();
    } catch (e) {
      _showSnack('Трекни очиб бўлмади. ${_netErrorText(e)}');
    }
    _prefetchNext();
  }

  Future<void> _togglePlay() async {
    if (isPlaying) {
      await audioHandler.pause();
      return;
    }
    if (_currentTrackId == null) {
      // Hali hech narsa tanlanmagan — joriy tabdagi birinchi trek
      final tab = _tabCtrl?.index ?? 0;
      if (tab < _groups.length && _groups[tab].tracks.isNotEmpty) {
        await _onItemTap(tab, 0);
      }
      return;
    }
    await audioHandler.play();
  }

  Future<void> _next() => audioHandler.skipToNext();
  Future<void> _prev() => audioHandler.skipToPrevious();

  Future<void> _seekRelativeSeconds(int d) async {
    final base = audioHandler.playbackState.value.position;
    var tgt = base + Duration(seconds: d);
    if (tgt.isNegative) tgt = Duration.zero;
    if (duration > Duration.zero && tgt > duration) tgt = duration;
    await audioHandler.seek(tgt);
  }

  // ==== Persist & restore
  Future<void> _savePlaybackState() async {
    if (_restoring) return;
    final id = _trackIdFromMediaItem(audioHandler.mediaItem.value);
    if (id == null) return;
    final ps = audioHandler.playbackState.value;
    final prefs = await _prefs;
    await prefs.setString(
      _prefKeyLastState,
      jsonEncode({
        'playingTab': _playingTab,
        'trackId': id,
        'positionMillis': ps.position.inMilliseconds,
      }),
    );
  }

  void _scheduleSave() {
    _debounceSaver?.cancel();
    _debounceSaver = Timer(const Duration(seconds: 1), _savePlaybackState);
  }

  Future<void> _restorePlaybackState() async {
    // Pleyer allaqachon nimanidir ijro etayotgan bo'lsa — tegmaymiz
    if (audioHandler.mediaItem.value != null) return;

    final prefs = await _prefs;
    final savedJson = prefs.getString(_prefKeyLastState);
    if (savedJson == null) return;

    Map<String, dynamic> saved;
    try {
      saved = jsonDecode(savedJson) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final trackId = (saved['trackId'] as num?)?.toInt();
    final posMs = (saved['positionMillis'] as num?)?.toInt() ?? 0;
    if (trackId == null) return;

    _playingTab = (saved['playingTab'] as num?)?.toInt() ?? 0;
    _currentTrackId = trackId;
    _syncPlayingIndex();
    final tab = _playingTab;
    if (tab < 0 || tab >= _groups.length) return;
    final index = _currentIndexMap[tab];
    if (index == null) {
      _currentTrackId = null;
      return;
    }
    final list = _groups[tab].tracks;
    final sel = list[index];

    if (_tabCtrl != null && _tabCtrl!.index != tab) _tabCtrl!.index = tab;
    if (mounted) {
      setState(() {
        nowTitle = sel.title;
        nowArtist = sel.masterName ?? '';
        duration = sel.duration ?? Duration.zero;
      });
    }
    _jumpToIndex(tab, index);

    _restoring = true;
    try {
      await audioHandler.playQueue(
        list,
        startIndex: index,
        startPosition: Duration(milliseconds: posMs),
      );
    } catch (_) {
      // Oflayn va trek yuklanmagan bo'lsa — bosilganda navbat qayta tuziladi
      _currentTrackId = null;
    } finally {
      _restoring = false;
    }
  }

  /// Ro'yxatni berilgan trekka skroll qilish (qat'iy balandlik tufayli aniq).
  void _jumpToIndex(int tab, int index, [int attempts = 10]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final c = _tabScrollCtrls[tab];
      if (c == null || !c.hasClients) {
        // Tab hali qurilmagan (animatsiya ketmoqda) — keyingi kadrda urinamiz
        if (attempts > 0) {
          _jumpToIndex(tab, index, attempts - 1);
          WidgetsBinding.instance.scheduleFrame();
        }
        return;
      }
      final pos = c.position;
      final target = (index * _tileExtent -
              pos.viewportDimension / 2 +
              _tileExtent / 2)
          .clamp(0.0, pos.maxScrollExtent);
      if ((target - pos.pixels).abs() < pos.viewportDimension * 2) {
        c.animateTo(
          target,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
      } else {
        c.jumpTo(target);
      }
    });
  }

  void _openCurrentTrackInList() {
    if (_groups.isEmpty) return;
    var tab = _playingTab;
    if (tab < 0 || tab >= _groups.length) tab = 0;
    var index = _currentIndexMap[tab] ?? 0;
    if (index < 0 || index >= _groups[tab].tracks.length) index = 0;

    if (_tabCtrl != null && _tabCtrl!.index != tab) _tabCtrl!.animateTo(tab);
    _jumpToIndex(tab, index);
  }

  int? _trackIdFromMediaItem(MediaItem? mi) {
    final v = mi?.extras?['trackId'];
    if (v is int) return v;
    if (v is num) return v.toInt();
    return null;
  }

  void _openCarMode() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => CarModePage(
              titleListenable: _titleVN,
              isPlayingListenable: _playingVN,
              onNext: _next,
              onPrev: _prev,
              onToggle: _togglePlay,
            ),
      ),
    );
  }

  // ==== Lifecycle
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // PlaybackState: faqat play/pause o'zgarganda qayta quramiz
    _psSub = audioHandler.playbackState.listen((ps) {
      _playingVN.value = ps.playing;
      if (!mounted || ps.playing == isPlaying) return;
      setState(() => isPlaying = ps.playing);
      _scheduleSave();
    });

    _miSub = audioHandler.mediaItem.listen((mi) {
      _titleVN.value = mi?.title ?? '';
      if (!mounted || mi == null) return;

      final id = _trackIdFromMediaItem(mi);
      final d = mi.duration;
      if (id != null && d != null && d > Duration.zero) {
        _rememberDuration(id, d);
      }
      final changed = id != _currentTrackId;
      setState(() {
        nowTitle = mi.title;
        nowArtist = mi.artist ?? '';
        duration = d ?? Duration.zero;
        _currentTrackId = id;
        _syncPlayingIndex();
      });
      if (changed) {
        _scheduleSave();
        _prefetchNext();
      }
    });

    // Uzoq ma'ruzalarda joriy pozitsiya yo'qolmasligi uchun
    _periodicSaver = Timer.periodic(const Duration(seconds: 15), (_) {
      if (isPlaying) _savePlaybackState();
    });

    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final connF = Connectivity().checkConnectivity();
    final prefs = await _prefs;
    _loadDurationCache(prefs);
    _loadMastersCache(prefs);

    // 1) Avval keshdan — ro'yxat darhol ko'rinadi, serverni kutmaymiz
    final cached = await _groupsFromCachedRaw() ?? await _groupsFromDisk();

    try {
      _online = _isOnline(await connF);
    } catch (_) {}
    _connSub = Connectivity().onConnectivityChanged.listen(_onConnChanged);

    // Bildirishnoma bosilib ochilganmi?
    final launchTrackId = await _reminders.init();
    _remindersOn = await _reminders.isEnabled();
    _reminderTapSub = _reminders.taps.listen(_openTrackById);

    if (cached != null) {
      _groups = cached;
      _finishLoading();
      await _startPlaybackOrOpen(launchTrackId);
      // 2) Keyin fonda serverdan yangilaymiz
      if (_online) unawaited(_refreshFromApi());
    } else {
      // Kesh yo'q (birinchi ishga tushirish) — serverni kutamiz
      if (_online) {
        await _refreshFromApi();
      } else {
        _error = 'Интернет йўқ ва ҳали ҳеч нарса юклаб олинмаган';
      }
      _finishLoading();
      await _startPlaybackOrOpen(launchTrackId);
    }
    unawaited(_reminders.reschedule(_allTracks));
  }

  Future<void> _startPlaybackOrOpen(int? launchTrackId) async {
    if (launchTrackId != null && _findTrack(launchTrackId) != null) {
      await _openTrackById(launchTrackId);
    } else {
      await _restorePlaybackState();
    }
  }

  List<Track> get _allTracks => [for (final g in _groups) ...g.tracks];

  ({int tab, int index})? _findTrack(int trackId) {
    for (var tab = 0; tab < _groups.length; tab++) {
      final i = _groups[tab].tracks.indexWhere((t) => t.id == trackId);
      if (i != -1) return (tab: tab, index: i);
    }
    return null;
  }

  /// Tavsiya bildirishnomasi bosilganda: trekni ro'yxatda ko'rsatib, ijro etamiz.
  Future<void> _openTrackById(int trackId) async {
    final pos = _findTrack(trackId);
    if (pos == null || !mounted) return;
    if (_tabCtrl != null && _tabCtrl!.index != pos.tab) {
      _tabCtrl!.animateTo(pos.tab);
    }
    _jumpToIndex(pos.tab, pos.index);
    if (trackId == _currentTrackId && pos.tab == _playingTab) {
      if (!isPlaying) await audioHandler.play();
    } else {
      await _onItemTap(pos.tab, pos.index);
    }
  }

  Future<void> _toggleReminders() async {
    final on = !_remindersOn;
    if (on && await Permission.notification.isDenied) {
      final st = await Permission.notification.request();
      if (!st.isGranted) {
        _showSnack('Билдиришномаларга рухсат берилмаган');
        return;
      }
    }
    setState(() => _remindersOn = on);
    await _reminders.setEnabled(on, _allTracks);
    _showSnack(
      on
          ? 'Маъруза тавсиялари ёқилди: жума куни ва ҳар 2–3 кунда'
          : 'Маъруза тавсиялари ўчирилди',
    );
  }

  void _finishLoading() {
    if (!mounted) return;
    _tabCtrl ??= _makeTabController(_playingTab);
    setState(() => _loaded = true);
  }

  void _onConnChanged(List<ConnectivityResult> r) {
    final was = _online;
    _online = _isOnline(r);
    if (_online == was || !mounted) return;
    setState(() {});
    if (_online) _refreshFromApi();
  }

  Future<void> _retry() async {
    setState(() => _error = null);
    final ok = await _refreshFromApi();
    if (!ok && mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _savePlaybackState();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounceSaver?.cancel();
    _periodicSaver?.cancel();
    _durationSaver?.cancel();
    _savePlaybackState();
    _psSub?.cancel();
    _miSub?.cancel();
    _connSub?.cancel();
    _reminderTapSub?.cancel();
    _titleVN.dispose();
    _playingVN.dispose();
    for (final p in _progress.values) {
      p.dispose();
    }
    for (final c in _tabScrollCtrls.values) {
      c.dispose();
    }
    _tabCtrl?.dispose();
    _dio.close();
    super.dispose();
  }

  // ==== UI
  Widget _buildList(int tab) {
    final list = _groups[tab].tracks;
    if (list.isEmpty) {
      return const _EmptyState(
        icon: Icons.library_music_outlined,
        text: 'Бу устоз учун треклар топилмади',
      );
    }

    final controller = _tabScrollCtrls.putIfAbsent(tab, ScrollController.new);
    final playingIdx =
        tab == _playingTab && _currentTrackId != null
            ? _currentIndexMap[tab]
            : null;

    return ListView.builder(
      key: PageStorageKey<String>('tab-${_groups[tab].id}'),
      controller: controller,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemExtent: _tileExtent,
      itemCount: list.length,
      itemBuilder: (context, i) {
        final t = list[i];
        return TrackTile(
          key: ValueKey<int>(t.id),
          track: t,
          number: i + 1,
          isCurrent: i == playingIdx,
          isPlaying: isPlaying,
          progress: _progress[t.id],
          listIsNumbered: _groups[tab].titlesNumbered,
          onTap: () => _onItemTap(tab, i),
          onDownload: () => _downloadTrack(t),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(int tabCount) {
    return AppBar(
      toolbarHeight: 64,
      leadingWidth: 68,
      leading: const Padding(
        padding: EdgeInsets.only(left: 14),
        child: Center(child: LogoMedallion(size: 44)),
      ),
      titleSpacing: 6,
      title: const Text('Икки буюк Аллома', style: AppText.appTitle),
      flexibleSpace: const HeaderBackground(),
      shape: const Border(
        bottom: BorderSide(color: AppColors.gold, width: 1.5),
      ),
      actions: [
        if (!_online)
          const Tooltip(
            message: 'Интернет йўқ — фақат юклаб олинганлар',
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Icon(Icons.wifi_off_rounded, color: AppColors.goldLight),
            ),
          ),
        // Bosish — yoqish/o'chirish, uzoq bosish — hozir namunasini ko'rsatish
        // (Tooltip ishlatilmaydi — u uzoq bosishni o'ziga olib qo'yadi)
        Semantics(
          button: true,
          label:
              _remindersOn
                  ? 'Маъруза тавсиялари ёқилган'
                  : 'Маъруза тавсиялари ўчирилган',
          child: InkResponse(
            onTap: _toggleReminders,
            onLongPress: () async {
              await _reminders.showPreview(_allTracks);
              _showSnack('Намуна билдиришнома юборилди');
            },
            radius: 22,
            child: SizedBox.square(
              dimension: 44,
              child: Icon(
                _remindersOn
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_off_outlined,
                color: AppColors.goldLight,
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Машина режими',
          onPressed: _openCarMode,
          icon: Image.asset(
            'assets/icons/wheel.png',
            width: 26,
            height: 26,
            cacheWidth: 96,
            color: AppColors.goldLight,
          ),
        ),
        const SizedBox(width: 6),
      ],
      bottom:
          tabCount > 1
              ? TabBar(
                controller: _tabCtrl,
                labelColor: AppColors.goldLight,
                unselectedLabelColor: Colors.white70,
                indicatorColor: AppColors.gold,
                indicatorWeight: 3,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                overlayColor: const WidgetStatePropertyAll(Color(0x1FC9A646)),
                labelPadding: const EdgeInsets.symmetric(horizontal: 8),
                labelStyle: const TextStyle(
                  fontFamily: AppText.fontTitle,
                  fontFamilyFallback: AppText.titleFallback,
                  fontWeight: FontWeight.w700,
                  fontVariations: [FontVariation('wght', 700)],
                  fontSize: 14,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontFamily: AppText.fontTitle,
                  fontFamilyFallback: AppText.titleFallback,
                  fontWeight: FontWeight.w500,
                  fontVariations: [FontVariation('wght', 500)],
                  fontSize: 14,
                ),
                tabs: [
                  for (final g in _groups)
                    Tab(
                      height: 50,
                      child: Text(
                        g.name,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              )
              : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SplashView();

    _tileExtent = TrackTile.extentFor(context);
    final tabCount = _groups.length;

    Widget body;
    if (tabCount == 0 && _refreshing) {
      body = const Center(
        child: SizedBox.square(
          dimension: 28,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      );
    } else if (tabCount == 0) {
      body = _EmptyState(
        icon: _online ? Icons.cloud_off_rounded : Icons.wifi_off_rounded,
        text: _error ?? 'Треклар топилмади',
        actionLabel: _online ? 'Қайта уриниш' : null,
        onAction: _online ? _retry : null,
      );
    } else if (tabCount > 1) {
      body = TabBarView(
        controller: _tabCtrl,
        children: [for (int i = 0; i < tabCount; i++) _buildList(i)],
      );
    } else {
      body = _buildList(0);
    }

    return Scaffold(
      appBar: _buildAppBar(tabCount),
      body: Column(
        children: [
          Expanded(child: body),
          if (tabCount > 0)
            NowPlayingBar(
              title: nowTitle,
              subtitle: nowArtist,
              isPlaying: isPlaying,
              duration: duration,
              positionStream: () => audioHandler.positionStream,
              onTogglePlay: _togglePlay,
              onPrev: _prev,
              onNext: _next,
              onSeek: audioHandler.seek,
              onSeekRelative: _seekRelativeSeconds,
              onTitleTap: _openCurrentTrackInList,
            ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StarMedallion(
              size: 84,
              child: Icon(icon, color: AppColors.emerald, size: 30),
            ),
            const SizedBox(height: 18),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, color: AppColors.inkSoft),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(actionLabel!),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.emerald,
                  side: const BorderSide(color: AppColors.gold),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
