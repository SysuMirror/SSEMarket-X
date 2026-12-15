import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sse_market_x/core/models/app_release_model.dart';
import 'package:sse_market_x/core/services/app_update_service.dart';

void main() {
  group('AppUpdateService.isNewer', () {
    test('版本号更大即更新，忽略 build', () {
      expect(AppUpdateService.isNewer('0.6.8', 1, '0.6.7', 18), isTrue);
      expect(AppUpdateService.isNewer('0.7.0', 1, '0.6.99', 99), isTrue);
      expect(AppUpdateService.isNewer('0.6.7', 99, '0.6.8', 1), isFalse);
    });

    test('版本号相同时比较 build', () {
      expect(AppUpdateService.isNewer('0.6.7', 19, '0.6.7', 18), isTrue);
      expect(AppUpdateService.isNewer('0.6.7', 18, '0.6.7', 18), isFalse);
      expect(AppUpdateService.isNewer('0.6.7', 17, '0.6.7', 18), isFalse);
    });
  });

  group('AppUpdateService.normalizeBuildNumber', () {
    test('Android 的 split-per-abi versionCode 还原为构建号', () {
      expect(
        AppUpdateService.normalizeBuildNumber('2019', platformKey: 'android'),
        '19',
      );
      expect(
        AppUpdateService.normalizeBuildNumber('1019', platformKey: 'android'),
        '19',
      );
      expect(
        AppUpdateService.normalizeBuildNumber('19', platformKey: 'android'),
        '19',
      );
    });

    test('其他平台与非数字保持原样', () {
      expect(
        AppUpdateService.normalizeBuildNumber('2019', platformKey: 'windows'),
        '2019',
      );
      expect(
        AppUpdateService.normalizeBuildNumber('abc', platformKey: 'android'),
        'abc',
      );
    });
  });

  group('AppUpdateCheck', () {
    AppUpdateCheck androidCheck(String version, String build, int latestBuild) {
      return AppUpdateCheck(
        current: PackageInfo(
          appName: '集市',
          packageName: 'com.susse.market',
          version: version,
          buildNumber: build,
        ),
        platformKey: 'android',
        latest: AppReleasePlatform(
          version: '0.6.8',
          build: latestBuild,
          url: 'https://x/a.apk',
        ),
      );
    }

    test('已安装 split-per-abi 包：版本显示为真实构建号', () {
      expect(androidCheck('0.6.8', '2019', 20).currentLabel, '0.6.8+19');
    });

    test('同版本只升构建号时也能发现更新', () {
      expect(androidCheck('0.6.8', '2019', 20).hasUpdate, isTrue);
      expect(androidCheck('0.6.8', '2019', 19).hasUpdate, isFalse);
      expect(androidCheck('0.6.8', '2019', 18).hasUpdate, isFalse);
    });
  });

  group('AppRelease 解析', () {
    test('过滤无下载地址的平台并保留备注', () {
      final release = AppRelease.fromJson(<String, dynamic>{
        'version': '0.6.7',
        'publishedAt': '2026-11-16',
        'notes': <String>['第一条', ''],
        'mandatory': false,
        'platforms': <String, dynamic>{
          'android': <String, dynamic>{
            'version': '0.6.7',
            'build': 18,
            'url': 'https://x/a.apk',
          },
          'ios': <String, dynamic>{'version': '0.6.7', 'url': ''},
        },
      });
      expect(release, isNotNull);
      expect(release!.platforms.keys, <String>['android']);
      expect(release.platforms['android']!.versionLabel, '0.6.7+18');
      expect(release.notes, <String>['第一条']);
    });

    test('没有任何平台时返回 null', () {
      expect(
        AppRelease.fromJson(<String, dynamic>{
          'version': '0.6.7',
          'platforms': <String, dynamic>{},
        }),
        isNull,
      );
    });
  });
}
