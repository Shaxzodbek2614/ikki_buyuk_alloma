// lib/main.dart
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'audio_handler/my_audio_handler.dart';
import 'pages/home_page.dart';
import 'theme/app_theme.dart';
import 'widgets/splash_view.dart';

// Config: assertga mos
Future<MyAudioHandler> initAudioService() async {
  return await AudioService.init(
    builder: () => MyAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'uz.aloma.player.channel.audio',
      androidNotificationChannelName: 'Music playback',
      androidNotificationIcon: 'drawable/ic_notification',
      androidNotificationOngoing: false,
      androidStopForegroundOnPause: false,
      preloadArtwork: true,
    ),
  );
}

Future<void> _askNotificationPermission() async {
  try {
    if (await Permission.notification.isDenied) {
      await Permission.notification.request();
    }
  } catch (_) {}
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // ❶ Faqat bir marta yaratiladi:
  final handlerFuture = initAudioService();
  runApp(MyApp(audioHandlerFuture: handlerFuture));
  // Ruxsat so'rovi endi birinchi kadrni to'xtatib turmaydi
  // (avval foydalanuvchi javob bermaguncha ilova ochilmasdi).
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => _askNotificationPermission(),
  );
}

class MyApp extends StatefulWidget {
  final Future<MyAudioHandler> audioHandlerFuture;
  const MyApp({super.key, required this.audioHandlerFuture});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  // ❷ Memoize: Future qayta yaratilmaydi
  late final Future<MyAudioHandler> _future = widget.audioHandlerFuture;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Икки буюк Аллома',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: FutureBuilder<MyAudioHandler>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SplashView();
          }
          if (snap.hasError) {
            return SplashView(
              message: 'Ишга туширишда хатолик:\n${snap.error}',
            );
          }
          return HomePage(audioHandler: snap.data!);
        },
      ),
    );
  }
}
