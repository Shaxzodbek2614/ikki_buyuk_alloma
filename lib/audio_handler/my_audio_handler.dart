import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';

import '../model/track.dart' show Track;

class MyAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  final AudioPlayer _player = AudioPlayer();
  final List<MediaItem> _items = <MediaItem>[];
  bool _sessionConfigured = false;

  MyAudioHandler() {
    _player.playbackEventStream.listen(
      _onPlaybackEvent,
      // Masalan, internet yo'qligida yuklash xatosi — ilovani yiqitmasin
      onError: (Object _, StackTrace __) => _broadcastState(),
    );
    _player.playingStream.listen((_) => _broadcastState());
    _player.currentIndexStream.listen(_onIndexChanged);
  }

  // Track -> MediaItem
  MediaItem _toItem(Track t) {
    final uri =
        (t.localPath != null && t.localPath!.isNotEmpty)
            ? Uri.file(t.localPath!).toString()
            : (t.url ?? '');
    return MediaItem(
      id: uri,
      title: t.title,
      artist: t.masterName ?? '',
      duration: t.duration,
      extras: {
        'trackId': t.id,
        'masterId': t.masterId,
        'local': (t.localPath ?? '').isNotEmpty,
      },
    );
  }

  Future<void> _ensureSession() async {
    if (_sessionConfigured) return;
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    _sessionConfigured = true;
  }

  bool _isSameQueue(List<MediaItem> other) {
    if (other.length != _items.length) return false;
    for (var i = 0; i < other.length; i++) {
      if (other[i].extras?['trackId'] != _items[i].extras?['trackId']) {
        return false;
      }
    }
    return true;
  }

  /// Navbatni o'rnatish. Navbat o'zgarmagan bo'lsa (o'sha ustozning
  /// ro'yxati) manba qayta yuklanmaydi — faqat kerakli trekka o'tiladi.
  Future<void> playQueue(
    List<Track> tracks, {
    int startIndex = 0,
    Duration? startPosition,
    bool autoplay = false,
  }) async {
    final newItems = tracks.map(_toItem).toList();

    // idle = to'xtatilgan yoki xato bilan tugagan — bunda manbani qayta yuklaymiz
    if (_isSameQueue(newItems) &&
        _player.audioSources.length == newItems.length &&
        _player.processingState != ProcessingState.idle) {
      await _player.seek(startPosition ?? Duration.zero, index: startIndex);
    } else {
      _items
        ..clear()
        ..addAll(newItems);
      queue.add(List.unmodifiable(_items));

      await _ensureSession();
      await _player.setAudioSources(
        [for (final m in _items) AudioSource.uri(Uri.parse(m.id))],
        initialIndex: startIndex,
        initialPosition: startPosition ?? Duration.zero,
      );
    }

    if (startIndex >= 0 && startIndex < _items.length) {
      mediaItem.add(_items[startIndex]);
    }
    if (autoplay) await play();
  }

  // ---------- BaseAudioHandler overrides ----------
  @override
  Future<void> play() async {
    if (_player.audioSources.isEmpty) return;
    await _ensureSession();
    final session = await AudioSession.instance;
    await session.setActive(true);

    if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero, index: _player.currentIndex ?? 0);
    }
    // just_audio'da play() Future'i pauza bo'lgunga qadar tugamaydi —
    // shuning uchun kutmaymiz, aks holda chaqiruvchi kod "osilib" qoladi.
    unawaited(_player.play().catchError((Object _) {}));
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    final session = await AudioSession.instance;
    await session.setActive(false);
  }

  @override
  Future<void> stop() async {
    // Pleyerni dispose QILMAYMIZ: avval bildirishnomadagi "stop" dan keyin
    // pleyer butunlay ishlamay qolardi. stop() resurslarni bo'shatadi,
    // navbat saqlanadi va keyin play() bilan davom etish mumkin.
    await _player.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() => _player.seekToNext();

  @override
  Future<void> skipToPrevious() => _player.seekToPrevious();

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= _items.length) return;
    await _player.seek(Duration.zero, index: index);
  }

  // ---------- Holatni tarqatish ----------
  void _onPlaybackEvent(PlaybackEvent event) {
    // Pleyer aniqlagan haqiqiy davomiylikni MediaItem ga yozamiz
    // (bildirishnomadagi va ilovadagi slayder uchun).
    final idx = event.currentIndex;
    final d = event.duration;
    if (d != null && idx != null && idx >= 0 && idx < _items.length) {
      final item = _items[idx];
      if (item.duration != d) {
        _items[idx] = item.copyWith(duration: d);
        if (_player.currentIndex == idx) mediaItem.add(_items[idx]);
      }
    }
    _broadcastState();
  }

  void _onIndexChanged(int? idx) {
    if (idx != null && idx >= 0 && idx < _items.length) {
      mediaItem.add(_items[idx]);
    }
  }

  void _broadcastState() {
    final playing = _player.playing;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        androidCompactActionIndices: const [0, 1, 2],
        systemActions: const {
          MediaAction.play,
          MediaAction.pause,
          MediaAction.playPause,
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
          MediaAction.skipToPrevious,
          MediaAction.skipToNext,
          MediaAction.stop,
        },
        processingState: _mapProcessingState(_player.processingState),
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _player.currentIndex,
      ),
    );
  }

  AudioProcessingState _mapProcessingState(ProcessingState s) {
    switch (s) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }

  /// Track yuklab bo'lingach, navbatdagi mos elementni fayl URI ga almashtirish.
  Future<void> promoteToLocalByTrackId(int trackId, String filePath) async {
    final i = _items.indexWhere((m) => m.extras?['trackId'] == trackId);
    if (i == -1) return;

    final fileUri = Uri.file(filePath).toString();
    if (_items[i].id == fileUri) return;

    _items[i] = _items[i].copyWith(
      id: fileUri,
      extras: {...?_items[i].extras, 'local': true},
    );
    queue.add(List.unmodifiable(_items));

    // Hozir ijro etilayotgan trekni almashtirmaymiz — aks holda ijro uzilib,
    // keyingi trekka o'tib ketardi. Keyingi safar navbat tuzilganda fayl ishlatiladi.
    if (i == _player.currentIndex || i >= _player.audioSources.length) return;

    try {
      await _player.removeAudioSourceAt(i);
      await _player.insertAudioSource(i, AudioSource.uri(Uri.file(filePath)));
    } catch (_) {}
  }

  // UI uchun oqim (umumiy BehaviorSubject — qayta yaratilmaydi)
  Stream<Duration> get positionStream => _player.positionStream;
}
