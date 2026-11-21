// model/track.dart
class Track {
  final int id;
  final String title;
  final String? assetPath;
  final String? url;
  String? localPath;

  final int? masterId;
  final String? masterName;

  // Oldin `late final` edi — keyinroq qiymat berilganda
  // LateInitializationError chiqib, oflayn kesh yuklanmay qolardi.
  Duration? duration;
  final double? sizeMb;

  Track(
    this.title,
    this.assetPath, {
    this.id = 0,
    this.url,
    this.localPath,
    this.masterId,
    this.masterName,
    this.duration,
    this.sizeMb,
  });

  bool get isDownloaded => localPath != null && localPath!.isNotEmpty;
}
