import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:package_info_plus/package_info_plus.dart';

import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/models/app_release_model.dart';

/// 一次「检查更新」的结果。
class AppUpdateCheck {
  final PackageInfo current;
  final String platformKey;
  final AppReleasePlatform? latest;
  final List<String> notes;
  final String publishedAt;

  const AppUpdateCheck({
    required this.current,
    required this.platformKey,
    this.latest,
    this.notes = const <String>[],
    this.publishedAt = '',
  });

  /// 与 manifest 的 `build` 同口径的本机构建号。
  String get buildLabel => AppUpdateService.normalizeBuildNumber(
        current.buildNumber,
        platformKey: platformKey,
      );

  String get currentLabel => '${current.version}+$buildLabel';

  /// 当前系统是否有对应的安装包（iOS / macOS / 鸿蒙 NEXT 等可能还没发布）。
  bool get platformSupported => latest != null;

  bool get hasUpdate {
    final latest = this.latest;
    if (latest == null) return false;
    return AppUpdateService.isNewer(
      latest.version,
      latest.build,
      current.version,
      int.tryParse(buildLabel) ?? 0,
    );
  }
}

/// App「检查更新」：读取服务器 manifest，与本机 `package_info_plus` 的版本比较。
class AppUpdateService {
  static final AppUpdateService _instance = AppUpdateService._internal();
  factory AppUpdateService() => _instance;
  AppUpdateService._internal();

  /// 当前系统对应后端 manifest 里的平台 key；没有对应平台的返回 null。
  static String? currentPlatformKey() {
    if (kIsWeb) return null;
    switch (Platform.operatingSystem) {
      case 'android':
        return 'android';
      case 'ios':
        return 'ios';
      case 'windows':
        return 'windows';
      case 'linux':
        return 'linux';
      case 'macos':
        return 'macos';
      case 'ohos':
        return 'harmony';
      default:
        return null;
    }
  }

  static List<int> _parseVersion(String version) {
    final parts = version
        .split(RegExp(r'[.+_-]'))
        .map((e) => int.tryParse(e) ?? 0)
        .toList();
    if (parts.length < 3) {
      parts.addAll(List<int>.filled(3 - parts.length, 0));
    }
    return parts;
  }

  /// 纯函数：candidate 是否比 current 新（先比 version，再比 build）。
  static bool isNewer(
      String candidateVersion, int candidateBuild, String currentVersion, int currentBuild) {
    final a = _parseVersion(candidateVersion);
    final b = _parseVersion(currentVersion);
    final len = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < len; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av != bv) return av > bv;
    }
    return candidateBuild > currentBuild;
  }

  /// 把本机的构建号还原成和 manifest 的 `build` 同一个口径。
  ///
  /// Android 用 `flutter build apk --split-per-abi` 打包时，Flutter 会把 versionCode 改写成
  /// `ABI 编码 * 1000 + 构建号`（arm64-v8a 是 2xxx），package_info_plus 读到的就是它。
  /// 所以约定构建号小于 1000，超过 1000 的按这个规则取余。
  static String normalizeBuildNumber(String buildNumber,
      {required String? platformKey}) {
    final raw = int.tryParse(buildNumber);
    if (raw == null || platformKey != 'android' || raw < 1000) {
      return buildNumber;
    }
    return '${raw % 1000}';
  }

  Future<AppUpdateCheck> check(ApiService api) async {
    final info = await PackageInfo.fromPlatform();
    final key = currentPlatformKey();
    if (key == null) {
      return AppUpdateCheck(current: info, platformKey: 'web');
    }
    AppRelease? release;
    try {
      release = await api.fetchLatestAppRelease(platform: key);
    } catch (_) {
      release = null;
    }
    return AppUpdateCheck(
      current: info,
      platformKey: key,
      latest: release?.platforms[key],
      notes: release?.notes ?? const <String>[],
      publishedAt: release?.publishedAt ?? '',
    );
  }
}
