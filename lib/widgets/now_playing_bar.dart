// lib/widgets/now_playing_bar.dart
import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'islamic_ornaments.dart';

/// Pastki pleyer paneli.
///
/// Muhim: pozitsiya (slayder) faqat ichki [_ProgressRow] da yangilanadi.
/// Avval har 200 ms da butun HomePage qayta qurilardi — ilova og'irlashishining
/// asosiy sababi shu edi.
class NowPlayingBar extends StatelessWidget {
  const NowPlayingBar({
    super.key,
    required this.title,
    required this.subtitle,
    required this.isPlaying,
    required this.duration,
    required this.positionStream,
    required this.onTogglePlay,
    required this.onPrev,
    required this.onNext,
    required this.onSeek,
    required this.onSeekRelative,
    required this.onTitleTap,
  });

  final String title;
  final String subtitle;
  final bool isPlaying;
  final Duration duration;
  final Stream<Duration> Function() positionStream;
  final VoidCallback onTogglePlay;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<int> onSeekRelative;
  final VoidCallback onTitleTap;

  @override
  Widget build(BuildContext context) {
    final hasTrack = title.isNotEmpty;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.emerald, AppColors.emeraldDeep],
        ),
        border: Border(top: BorderSide(color: AppColors.gold, width: 1.5)),
      ),
      child: Stack(
        children: [
          const Positioned.fill(
            child: IslamicPattern(color: Color(0x14C9A646), cell: 30),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    onTap: hasTrack ? onTitleTap : null,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          const SizedBox.square(
                            dimension: 14,
                            child: CustomPaint(
                              painter: OctagramPainter(fill: AppColors.gold),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  hasTrack
                                      ? title
                                      : 'Тинглаш учун рўйхатдан танланг',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.trackTitle.copyWith(
                                    color: AppColors.goldLight,
                                    fontSize: 16,
                                  ),
                                ),
                                if (subtitle.isNotEmpty)
                                  Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.white60,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  RepaintBoundary(
                    child: _ProgressRow(
                      positionStream: positionStream,
                      duration: duration,
                      onSeek: onSeek,
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _CtrlButton(
                        icon: Icons.skip_previous_rounded,
                        tooltip: 'Олдинги',
                        size: 32,
                        onPressed: onPrev,
                      ),
                      _CtrlButton(
                        icon: Icons.replay_5_rounded,
                        tooltip: '5 сония орқага',
                        size: 28,
                        onPressed: () => onSeekRelative(-5),
                      ),
                      _PlayButton(isPlaying: isPlaying, onTap: onTogglePlay),
                      _CtrlButton(
                        icon: Icons.forward_5_rounded,
                        tooltip: '5 сония олдинга',
                        size: 28,
                        onPressed: () => onSeekRelative(5),
                      ),
                      _CtrlButton(
                        icon: Icons.skip_next_rounded,
                        tooltip: 'Кейинги',
                        size: 32,
                        onPressed: onNext,
                      ),
                    ],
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

class _CtrlButton extends StatelessWidget {
  const _CtrlButton({
    required this.icon,
    required this.tooltip,
    required this.size,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final double size;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      iconSize: size,
      color: Colors.white,
      onPressed: onPressed,
      icon: Icon(icon),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.isPlaying, required this.onTap});

  final bool isPlaying;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      shape: const CircleBorder(
        side: BorderSide(color: AppColors.goldLight, width: 1.5),
      ),
      color: AppColors.gold,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(
          dimension: 56,
          child: Icon(
            isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
            size: 34,
            color: AppColors.emeraldDeep,
          ),
        ),
      ),
    );
  }
}

/// Slayder + vaqtlar. Pozitsiya oqimiga faqat shu vidjet obuna bo'ladi
/// va soniya o'zgargandagina qayta chiziladi.
class _ProgressRow extends StatefulWidget {
  const _ProgressRow({
    required this.positionStream,
    required this.duration,
    required this.onSeek,
  });

  final Stream<Duration> Function() positionStream;
  final Duration duration;
  final ValueChanged<Duration> onSeek;

  @override
  State<_ProgressRow> createState() => _ProgressRowState();
}

class _ProgressRowState extends State<_ProgressRow> {
  StreamSubscription<Duration>? _sub;
  Duration _pos = Duration.zero;
  double? _dragMs;

  @override
  void initState() {
    super.initState();
    _sub = widget.positionStream().listen((p) {
      if (!mounted || _dragMs != null) return;
      // Soniya o'zgarmagan bo'lsa qayta chizmaymiz
      if (p.inSeconds == _pos.inSeconds) {
        _pos = p;
        return;
      }
      setState(() => _pos = p);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxMs = widget.duration.inMilliseconds.toDouble();
    final enabled = maxMs > 0;
    final curMs = _dragMs ?? _pos.inMilliseconds.toDouble();
    final value = enabled ? curMs.clamp(0.0, maxMs) : 0.0;
    const timeStyle = TextStyle(
      fontSize: 12,
      color: Colors.white70,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    return Row(
      children: [
        Text(
          fmtPosition(Duration(milliseconds: value.round())),
          style: timeStyle,
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              activeTrackColor: AppColors.gold,
              inactiveTrackColor: Colors.white24,
              thumbColor: AppColors.goldLight,
              overlayColor: const Color(0x33C9A646),
              disabledActiveTrackColor: Colors.white24,
              disabledInactiveTrackColor: Colors.white12,
              disabledThumbColor: Colors.white38,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: Slider(
              min: 0,
              max: enabled ? maxMs : 1,
              value: value,
              onChangeStart:
                  enabled ? (v) => setState(() => _dragMs = v) : null,
              onChanged: enabled ? (v) => setState(() => _dragMs = v) : null,
              onChangeEnd:
                  enabled
                      ? (v) {
                        final target = Duration(milliseconds: v.round());
                        widget.onSeek(target);
                        setState(() {
                          _pos = target;
                          _dragMs = null;
                        });
                      }
                      : null,
            ),
          ),
        ),
        Text(
          enabled ? fmtPosition(widget.duration) : '--:--',
          style: timeStyle,
        ),
      ],
    );
  }
}
