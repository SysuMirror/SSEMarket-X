import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sse_market_x/core/services/media_cache_service.dart';

class _FakeDownloader {
  final Map<String, List<int>> bodies = {};
  final List<Uri> requested = [];
  Completer<void>? gate;
  int failStatus = 0;
  bool throwError = false;

  Future<http.Response> call(Uri uri) async {
    requested.add(uri);
    final pending = gate;
    if (pending != null) await pending.future;
    if (throwError) throw const SocketException('offline');
    if (failStatus != 0) {
      return http.Response('error', failStatus);
    }
    final bytes = bodies[uri.toString()];
    if (bytes == null) return http.Response('not found', 404);
    return http.Response.bytes(bytes, 200);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('media_cache_test_');
  });

  tearDown(() async {
    try {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  MediaCacheService createService({
    required _FakeDownloader downloader,
    DateTime Function()? now,
    int maxFileSizeBytes = MediaCacheService.defaultMaxFileSizeBytes,
    int maxTotalSizeBytes = MediaCacheService.defaultMaxTotalSizeBytes,
    Duration maxAge = MediaCacheService.defaultMaxAge,
  }) {
    return MediaCacheService.forTesting(
      cacheDir: tempDir,
      downloader: downloader.call,
      now: now,
      maxFileSizeBytes: maxFileSizeBytes,
      maxTotalSizeBytes: maxTotalSizeBytes,
      maxAge: maxAge,
    );
  }

  test('下载后写入分类目录并命中缓存，不重复下载', () async {
    const url = 'https://image.example.com/a.jpg';
    final downloader = _FakeDownloader()
      ..bodies[url] = List<int>.filled(100, 1);
    final service = createService(downloader: downloader);
    await service.init();

    final first =
        await service.getOrDownload(url, category: CacheCategory.avatar);
    expect(first, isNotNull);
    expect(first!.path, contains('avatar'));
    expect(first.path, endsWith('.jpg'));
    expect(downloader.requested.length, 1);
    expect(await service.getCacheSize(), 100);
    expect(await service.getCacheFileCount(), 1);

    final files = await service.getCacheFiles();
    expect(files, hasLength(1));
    expect(files.single.category, CacheCategory.avatar);
    expect(files.single.url, url);

    final second =
        await service.getOrDownload(url, category: CacheCategory.avatar);
    expect(second!.path, first.path);
    expect(downloader.requested.length, 1);
  });

  test('同一 URL 并发请求只下载一次', () async {
    const url = 'https://image.example.com/concurrent.png';
    final downloader = _FakeDownloader()
      ..bodies[url] = List<int>.filled(32, 2)
      ..gate = Completer<void>();
    final service = createService(downloader: downloader);
    await service.init();

    final first = service.getOrDownload(url, category: CacheCategory.post);
    final second = service.getOrDownload(url, category: CacheCategory.post);
    await Future<void>.delayed(Duration.zero);
    downloader.gate!.complete();
    final results = await Future.wait([first, second]);

    expect(downloader.requested.length, 1);
    expect(results[0], isNotNull);
    expect(results[0]!.path, results[1]!.path);
  });

  test('下载失败/抛异常不写入脏缓存，后续可重试成功', () async {
    const url = 'https://image.example.com/retry.jpg';
    final downloader = _FakeDownloader()
      ..bodies[url] = List<int>.filled(16, 3)
      ..failStatus = 500;
    final service = createService(downloader: downloader);
    await service.init();

    expect(await service.getOrDownload(url), isNull);
    expect(await service.getCacheSize(), 0);
    expect(await service.getCacheFileCount(), 0);

    downloader.failStatus = 0;
    downloader.throwError = true;
    expect(await service.getOrDownload(url), isNull);
    expect(await service.getCacheSize(), 0);

    downloader.throwError = false;
    final file = await service.getOrDownload(url);
    expect(file, isNotNull);
    expect(downloader.requested.length, 3);
    expect(await service.getCacheSize(), 16);
  });

  test('超过单文件上限的内容不缓存', () async {
    const url = 'https://image.example.com/huge.jpg';
    final downloader = _FakeDownloader()
      ..bodies[url] = List<int>.filled(11, 4);
    final service = createService(downloader: downloader, maxFileSizeBytes: 10);
    await service.init();

    expect(await service.getOrDownload(url), isNull);
    expect(await service.getCacheFileCount(), 0);

    downloader.bodies[url] = List<int>.filled(10, 4);
    expect(await service.getOrDownload(url), isNotNull);
    expect(await service.getCacheSize(), 10);
  });

  test('总容量超限时按 LRU 淘汰最久未访问的文件', () async {
    var now = DateTime(2026, 1, 1, 12);
    final downloader = _FakeDownloader();
    const urlA = 'https://image.example.com/a.jpg';
    const urlB = 'https://image.example.com/b.jpg';
    const urlC = 'https://image.example.com/c.jpg';
    downloader.bodies[urlA] = List<int>.filled(100, 1);
    downloader.bodies[urlB] = List<int>.filled(100, 2);
    downloader.bodies[urlC] = List<int>.filled(100, 3);
    final service = createService(
      downloader: downloader,
      now: () => now,
      maxTotalSizeBytes: 250,
    );
    await service.init();

    await service.getOrDownload(urlA);
    now = now.add(const Duration(minutes: 1));
    await service.getOrDownload(urlB);
    now = now.add(const Duration(minutes: 1));
    // 访问 A，使其成为最近使用
    expect(await service.getOrDownload(urlA), isNotNull);
    now = now.add(const Duration(minutes: 1));
    await service.getOrDownload(urlC);

    expect(await service.getCacheFile(urlA), isNotNull);
    expect(await service.getCacheFile(urlB), isNull);
    expect(await service.getCacheFile(urlC), isNotNull);
    expect(await service.getCacheFileCount(), 2);
    expect(await service.getCacheSize(), 200);
  });

  test('初始化时清理超过最大保留时间的缓存', () async {
    var now = DateTime(2026, 1, 1);
    const url = 'https://image.example.com/old.jpg';
    final downloader = _FakeDownloader()
      ..bodies[url] = List<int>.filled(20, 5);
    final first = createService(
      downloader: downloader,
      now: () => now,
      maxAge: const Duration(days: 30),
    );
    await first.init();
    expect(await first.getOrDownload(url), isNotNull);
    expect(await first.getCacheFileCount(), 1);

    now = now.add(const Duration(days: 31));
    final second = createService(
      downloader: downloader,
      now: () => now,
      maxAge: const Duration(days: 30),
    );
    await second.init();
    expect(await second.getCacheFileCount(), 0);
    expect(await second.getCacheFile(url), isNull);
    expect(await second.getCacheSize(), 0);
  });

  test('空/损坏的缓存文件会被丢弃并重新下载', () async {
    const url = 'https://image.example.com/corrupt.jpg';
    final downloader = _FakeDownloader()
      ..bodies[url] = List<int>.filled(8, 6);
    final service = createService(downloader: downloader);
    await service.init();

    final file = await service.getOrDownload(url);
    expect(file, isNotNull);
    await file!.writeAsBytes([]);
    expect(await service.isCached(url), isFalse);

    final redownloaded = await service.getOrDownload(url);
    expect(redownloaded, isNotNull);
    expect(await redownloaded!.length(), 8);
    expect(downloader.requested.length, 2);
  });

  test('按 URL 删除缓存文件与元数据', () async {
    const url = 'https://image.example.com/remove.png';
    final downloader = _FakeDownloader()
      ..bodies[url] = List<int>.filled(12, 7);
    final service = createService(downloader: downloader);
    await service.init();

    final file =
        await service.getOrDownload(url, category: CacheCategory.product);
    expect(file, isNotNull);
    expect(await service.deleteByUrl(url), isTrue);
    expect(await file!.exists(), isFalse);
    expect(await service.isCached(url), isFalse);
    expect(await service.getCacheFiles(), isEmpty);
  });

  test('清理缓存会清空磁盘、临时文件与元数据', () async {
    const url = 'https://image.example.com/clear.jpg';
    final downloader = _FakeDownloader()
      ..bodies[url] = List<int>.filled(24, 8);
    final service = createService(downloader: downloader);
    await service.init();
    expect(await service.getOrDownload(url), isNotNull);

    final leftover = File('${tempDir.path}/leftover.tmp');
    await leftover.writeAsString('partial');
    expect(await leftover.exists(), isTrue);

    expect(await service.clearCache(), isTrue);
    expect(await service.getCacheSize(), 0);
    expect(await service.getCacheFileCount(), 0);
    expect(await service.getCacheFiles(), isEmpty);
    expect(await leftover.exists(), isFalse);
    expect(await tempDir.exists(), isTrue);

    // 清理后仍可正常重新下载
    expect(await service.getOrDownload(url), isNotNull);
    expect(downloader.requested.length, 2);
  });
}
