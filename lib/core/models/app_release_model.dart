/// App 安装包发布信息（对应后端 `GET /api/app/releases/latest`）。
class AppReleasePlatform {
  final String version;
  final int build;
  final String url;
  final String fileName;
  final int size;
  final String sha256;
  final String publishedAt;

  const AppReleasePlatform({
    required this.version,
    this.build = 0,
    required this.url,
    this.fileName = '',
    this.size = 0,
    this.sha256 = '',
    this.publishedAt = '',
  });

  String get versionLabel => '$version+$build';

  static int _readInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  static AppReleasePlatform? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    final url = map['url']?.toString() ?? '';
    if (url.isEmpty) return null;
    return AppReleasePlatform(
      version: map['version']?.toString() ?? '',
      build: _readInt(map['build']),
      url: url,
      fileName: map['fileName']?.toString() ?? '',
      size: _readInt(map['size']),
      sha256: map['sha256']?.toString() ?? '',
      publishedAt: map['publishedAt']?.toString() ?? '',
    );
  }
}

class AppRelease {
  final String version;
  final String publishedAt;
  final List<String> notes;
  final bool mandatory;
  final Map<String, AppReleasePlatform> platforms;

  const AppRelease({
    required this.version,
    this.publishedAt = '',
    this.notes = const <String>[],
    this.mandatory = false,
    this.platforms = const <String, AppReleasePlatform>{},
  });

  static AppRelease? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    final rawNotes = map['notes'];
    final rawPlatforms = map['platforms'];
    final platforms = <String, AppReleasePlatform>{};
    if (rawPlatforms is Map) {
      rawPlatforms.forEach((key, value) {
        final platform = AppReleasePlatform.fromJson(value);
        if (platform != null) platforms[key.toString()] = platform;
      });
    }
    if (platforms.isEmpty) return null;
    return AppRelease(
      version: map['version']?.toString() ?? '',
      publishedAt: map['publishedAt']?.toString() ?? '',
      notes: rawNotes is List
          ? rawNotes.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
          : const <String>[],
      mandatory: map['mandatory'] == true,
      platforms: platforms,
    );
  }
}
