import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// 缓存分类
enum CacheCategory {
  avatar('avatar', '头像'),
  post('post', '帖子'),
  product('product', '闲置'),
  chat('chat', '聊天'),
  other('other', '其他');

  final String prefix;
  final String label;
  const CacheCategory(this.prefix, this.label);

  static CacheCategory fromString(String? value) {
    if (value == null) return CacheCategory.other;
    for (final cat in CacheCategory.values) {
      if (cat.prefix == value) return cat;
    }
    return CacheCategory.other;
  }
}

/// 媒体缓存服务
/// 用于缓存网络图片和视频，以 URL 为 key 进行缓存管理。
///
/// 策略：
/// - 按 [CacheCategory] 分目录存放；
/// - 单文件超过 [_maxFileSizeBytes]、总容量超过 [_maxTotalSizeBytes] 时拒绝/按 LRU 淘汰；
/// - 超过 [_maxAge] 未访问的缓存会在初始化时清理；
/// - 同一 URL 并发请求只触发一次下载；
/// - 先写临时文件再原子重命名，失败/中断不会留下脏缓存；
/// - 文件缓存不可用时（Web / 无权限 / 磁盘满）静默降级，不影响调用方主流程。
class MediaCacheService {
  static final MediaCacheService _instance = MediaCacheService._internal();
  factory MediaCacheService() => _instance;

  static const int defaultMaxFileSizeBytes = 32 * 1024 * 1024;
  static const int defaultMaxTotalSizeBytes = 256 * 1024 * 1024;
  static const Duration defaultMaxAge = Duration(days: 30);
  static const Duration defaultDownloadTimeout = Duration(seconds: 30);

  final Directory? _cacheDirOverride;
  final Future<http.Response> Function(Uri uri)? _downloader;
  final DateTime Function() _now;
  final int _maxFileSizeBytes;
  final int _maxTotalSizeBytes;
  final Duration _maxAge;
  final Duration _downloadTimeout;

  MediaCacheService._internal()
      : _cacheDirOverride = null,
        _downloader = null,
        _now = DateTime.now,
        _maxFileSizeBytes = defaultMaxFileSizeBytes,
        _maxTotalSizeBytes = defaultMaxTotalSizeBytes,
        _maxAge = defaultMaxAge,
        _downloadTimeout = defaultDownloadTimeout;

  /// 测试用：独立实例 + 临时目录 + 可注入下载函数/时钟。
  @visibleForTesting
  MediaCacheService.forTesting({
    required Directory cacheDir,
    Future<http.Response> Function(Uri uri)? downloader,
    DateTime Function()? now,
    int maxFileSizeBytes = defaultMaxFileSizeBytes,
    int maxTotalSizeBytes = defaultMaxTotalSizeBytes,
    Duration maxAge = defaultMaxAge,
    Duration downloadTimeout = defaultDownloadTimeout,
  })  : _cacheDirOverride = cacheDir,
        _downloader = downloader,
        _now = now ?? DateTime.now,
        _maxFileSizeBytes = maxFileSizeBytes,
        _maxTotalSizeBytes = maxTotalSizeBytes,
        _maxAge = maxAge,
        _downloadTimeout = downloadTimeout;

  Directory? _cacheDir;
  File? _metadataFile;
  Map<String, CacheMetadata> _metadata = {};
  bool _initialized = false;
  int? _approxTotalBytes;
  int _generation = 0;
  final Map<String, Future<File?>> _inFlight = {};
  Future<void> _metadataWrite = Future<void>.value();

  /// 初始化缓存服务
  Future<void> init() async {
    if (_initialized) return;

    // Web 端不支持文件缓存
    if (kIsWeb) {
      _initialized = true;
      return;
    }

    try {
      final Directory cacheDir;
      if (_cacheDirOverride != null) {
        cacheDir = _cacheDirOverride;
      } else {
        final appDir = await getApplicationDocumentsDirectory();
        cacheDir = Directory('${appDir.path}/media_cache');
      }
      if (!await cacheDir.exists()) {
        await cacheDir.create(recursive: true);
      }
      _cacheDir = cacheDir;
      _metadataFile = File('${cacheDir.path}/.metadata.json');
      await _loadMetadata();
      await _cleanupTempFiles();
      await _pruneCache(enforceAge: true);
    } catch (e) {
      // 无权限 / 目录异常时降级为不缓存
      debugPrint('MediaCacheService init error: $e');
      _cacheDir = null;
      _metadataFile = null;
    } finally {
      _initialized = true;
    }
  }

  /// 加载元数据
  Future<void> _loadMetadata() async {
    try {
      if (_metadataFile != null && await _metadataFile!.exists()) {
        final content = await _metadataFile!.readAsString();
        final Map<String, dynamic> json = jsonDecode(content);
        _metadata = json.map((key, value) =>
            MapEntry(key, CacheMetadata.fromJson(value as Map<String, dynamic>)));
      }
    } catch (e) {
      debugPrint('MediaCache: Load metadata error: $e');
      _metadata = {};
    }
  }

  /// 保存元数据（串行写入，避免并发下载互相覆盖）
  Future<void> _saveMetadata() {
    final next = _metadataWrite
        .then((_) => _writeMetadata())
        .catchError((Object e) {
      debugPrint('MediaCache: Save metadata error: $e');
    });
    _metadataWrite = next;
    return next;
  }

  Future<void> _writeMetadata() async {
    final file = _metadataFile;
    if (file == null) return;
    final json = _metadata.map((key, value) => MapEntry(key, value.toJson()));
    final content = jsonEncode(json);
    final temp = File('${file.path}.tmp');
    try {
      await temp.writeAsString(content, flush: true);
      try {
        if (await file.exists()) await file.delete();
        await temp.rename(file.path);
      } catch (_) {
        await file.writeAsString(content);
        await _safeDelete(temp);
      }
    } catch (e) {
      await _safeDelete(temp);
      rethrow;
    }
  }

  String _basename(String path) => path.split(RegExp(r'[\\/]')).last;

  Future<void> _safeDelete(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  /// 根据 URL 生成缓存文件名
  String _getCacheFileName(String url) {
    final bytes = utf8.encode(url);
    final digest = md5.convert(bytes);
    final extension = _getFileExtension(url);
    return '${digest.toString()}$extension';
  }

  /// 获取文件扩展名
  String _getFileExtension(String url) {
    try {
      final uri = Uri.parse(url);
      final path = uri.path.toLowerCase();
      if (path.endsWith('.jpg') || path.endsWith('.jpeg')) return '.jpg';
      if (path.endsWith('.png')) return '.png';
      if (path.endsWith('.gif')) return '.gif';
      if (path.endsWith('.webp')) return '.webp';
      if (path.endsWith('.mp4')) return '.mp4';
      if (path.endsWith('.mov')) return '.mov';
      if (path.endsWith('.avi')) return '.avi';
      return '.cache';
    } catch (e) {
      return '.cache';
    }
  }

  Directory _categoryDir(CacheCategory category) {
    return Directory(
        '${_cacheDir!.path}${Platform.pathSeparator}${category.prefix}');
  }

  String _joinPath(String dir, String name) =>
      '$dir${Platform.pathSeparator}$name';

  Future<File?> _findExistingFile(String fileName) async {
    final cacheDir = _cacheDir;
    if (cacheDir == null) return null;
    final dirs = <Directory>[];
    final metadata = _metadata[fileName];
    if (metadata != null) dirs.add(_categoryDir(metadata.category));
    dirs.add(cacheDir);
    for (final cat in CacheCategory.values) {
      dirs.add(_categoryDir(cat));
    }
    final seen = <String>{};
    for (final dir in dirs) {
      if (!seen.add(dir.path)) continue;
      final file = File(_joinPath(dir.path, fileName));
      if (await file.exists()) return file;
    }
    return null;
  }

  bool _isMetadataOrTemp(String fileName) {
    return fileName == '.metadata.json' ||
        fileName.startsWith('.') ||
        fileName.endsWith('.tmp');
  }

  Future<List<File>> _listCacheFiles() async {
    final result = <File>[];
    final cacheDir = _cacheDir;
    if (cacheDir == null) return result;
    try {
      if (await cacheDir.exists()) {
        await for (final entity in cacheDir.list(recursive: true)) {
          if (entity is! File) continue;
          if (_isMetadataOrTemp(_basename(entity.path))) continue;
          result.add(entity);
        }
      }
    } catch (e) {
      debugPrint('MediaCache: List files error: $e');
    }
    return result;
  }

  Future<void> _cleanupTempFiles() async {
    final cacheDir = _cacheDir;
    if (cacheDir == null) return;
    try {
      if (!await cacheDir.exists()) return;
      await for (final entity in cacheDir.list(recursive: true)) {
        if (entity is File && _basename(entity.path).endsWith('.tmp')) {
          await _safeDelete(entity);
        }
      }
    } catch (e) {
      debugPrint('MediaCache: Cleanup temp error: $e');
    }
  }

  /// 按 LRU / 过期时间清理缓存
  Future<void> _pruneCache({bool enforceAge = false}) async {
    final cacheDir = _cacheDir;
    if (cacheDir == null) return;
    try {
      if (!await cacheDir.exists()) return;
      final entries = <_CacheEntry>[];
      final existingNames = <String>{};
      await for (final entity in cacheDir.list(recursive: true)) {
        if (entity is! File) continue;
        final name = _basename(entity.path);
        if (_isMetadataOrTemp(name)) continue;
        existingNames.add(name);
        try {
          final stat = await entity.stat();
          entries.add(_CacheEntry(entity, stat.size, stat.modified));
        } catch (_) {}
      }

      final beforeCount = _metadata.length;
      _metadata.removeWhere((key, _) => !existingNames.contains(key));
      var metadataChanged = _metadata.length != beforeCount;

      entries.sort((a, b) => a.modified.compareTo(b.modified));
      final now = _now();
      final remaining = <_CacheEntry>[];
      final toDelete = <_CacheEntry>[];
      var total = 0;
      for (final entry in entries) {
        if (enforceAge && now.difference(entry.modified) > _maxAge) {
          toDelete.add(entry);
        } else {
          remaining.add(entry);
          total += entry.size;
        }
      }
      while (total > _maxTotalSizeBytes && remaining.isNotEmpty) {
        final oldest = remaining.removeAt(0);
        toDelete.add(oldest);
        total -= oldest.size;
      }
      for (final entry in toDelete) {
        await _safeDelete(entry.file);
        if (_metadata.remove(_basename(entry.file.path)) != null) {
          metadataChanged = true;
        }
      }
      _approxTotalBytes = total < 0 ? 0 : total;
      if (metadataChanged) await _saveMetadata();
    } catch (e) {
      debugPrint('MediaCache: Prune error: $e');
    }
  }

  /// 获取缓存文件路径
  Future<File?> getCacheFile(String url) async {
    if (!_initialized) await init();
    if (_cacheDir == null) return null;

    final fileName = _getCacheFileName(url);
    final file = await _findExistingFile(fileName);
    if (file == null) return null;
    try {
      final length = await file.length();
      if (length <= 0) {
        // 空的/损坏的缓存文件直接丢弃，下次调用会重新下载
        await _safeDelete(file);
        await _removeMetadataEntry(fileName);
        return null;
      }
    } catch (_) {
      return null;
    }
    return file;
  }

  Future<void> _removeMetadataEntry(String fileName) async {
    if (_metadata.remove(fileName) != null) {
      await _saveMetadata();
    }
  }

  Future<File?> _getValidCachedFile(String url) async {
    final file = await getCacheFile(url);
    if (file == null) return null;
    try {
      // 更新 mtime 作为 LRU 依据
      await file.setLastModified(_now());
    } catch (_) {}
    return file;
  }

  /// 检查是否已缓存
  Future<bool> isCached(String url) async {
    final file = await getCacheFile(url);
    return file != null;
  }

  /// 获取或下载媒体文件
  /// [category] 指定缓存来源分类
  Future<File?> getOrDownload(String url,
      {CacheCategory category = CacheCategory.other}) async {
    if (url.trim().isEmpty) return null;
    if (!_initialized) await init();
    if (_cacheDir == null) return null;

    final cached = await _getValidCachedFile(url);
    if (cached != null) return cached;

    final fileName = _getCacheFileName(url);
    final pending = _inFlight[fileName];
    if (pending != null) return pending;

    final future = _downloadAndCache(url, fileName, category);
    _inFlight[fileName] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight[fileName], future)) {
        _inFlight.remove(fileName);
      }
    }
  }

  Future<File?> _downloadAndCache(
    String url,
    String fileName,
    CacheCategory category,
  ) async {
    if (_cacheDir == null) return null;
    final generation = _generation;
    File? tempFile;
    try {
      final uri = Uri.tryParse(url);
      if (uri == null || !uri.hasScheme) return null;

      final response = await _download(uri);
      if (response.statusCode != 200) return null;
      final bytes = response.bodyBytes;
      if (bytes.isEmpty || bytes.length > _maxFileSizeBytes) return null;
      if (generation != _generation) return null;

      final categoryDir = _categoryDir(category);
      if (!await categoryDir.exists()) {
        await categoryDir.create(recursive: true);
      }
      final targetFile = File(_joinPath(categoryDir.path, fileName));
      tempFile = File(
          '${targetFile.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
      await tempFile.writeAsBytes(bytes, flush: true);
      if (await tempFile.length() != bytes.length) {
        await _safeDelete(tempFile);
        return null;
      }
      if (generation != _generation) {
        await _safeDelete(tempFile);
        return null;
      }
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await tempFile.rename(targetFile.path);
      tempFile = null;
      if (generation != _generation) {
        await _safeDelete(targetFile);
        return null;
      }
      try {
        // 用服务时钟写入 mtime，作为 LRU / 过期清理的依据
        await targetFile.setLastModified(_now());
      } catch (_) {}

      _metadata[fileName] = CacheMetadata(
        url: url,
        category: category,
        cachedAt: _now(),
      );
      await _saveMetadata();
      _approxTotalBytes = (_approxTotalBytes ?? 0) + bytes.length;
      if ((_approxTotalBytes ?? 0) > _maxTotalSizeBytes) {
        await _pruneCache();
      }
      if (!await targetFile.exists()) return null;
      return targetFile;
    } catch (e) {
      debugPrint('MediaCache: Download error for $url: $e');
      if (tempFile != null) await _safeDelete(tempFile);
      return null;
    }
  }

  Future<http.Response> _download(Uri uri) {
    final downloader = _downloader;
    if (downloader != null) {
      return downloader(uri).timeout(_downloadTimeout);
    }
    return http.get(uri).timeout(_downloadTimeout);
  }

  /// 获取缓存大小（字节）
  Future<int> getCacheSize() async {
    if (!_initialized) await init();
    if (_cacheDir == null) return 0;

    int totalSize = 0;
    try {
      for (final file in await _listCacheFiles()) {
        try {
          totalSize += await file.length();
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('MediaCache: Get size error: $e');
    }
    return totalSize;
  }

  /// 格式化缓存大小显示
  String formatCacheSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  /// 清除所有缓存（磁盘文件、元数据、临时文件及 Flutter 内存图片缓存）
  Future<bool> clearCache() async {
    if (!_initialized) await init();
    _generation++;
    _inFlight.clear();
    _approxTotalBytes = 0;
    _metadata.clear();

    try {
      final imageCache = PaintingBinding.instance.imageCache;
      imageCache.clear();
      imageCache.clearLiveImages();
    } catch (e) {
      debugPrint('MediaCache: Clear memory cache error: $e');
    }

    final cacheDir = _cacheDir;
    if (cacheDir == null) return false;

    try {
      var cleared = false;
      try {
        if (await cacheDir.exists()) {
          await cacheDir.delete(recursive: true);
          cleared = true;
        }
      } catch (e) {
        debugPrint('MediaCache: Clear dir error: $e');
      }
      if (!cleared) {
        // 目录整体删除失败（例如 Windows 文件占用）时退化为逐个删除
        for (final file in await _listCacheFiles()) {
          await _safeDelete(file);
        }
        if (_metadataFile != null) await _safeDelete(_metadataFile!);
      }
      if (!await cacheDir.exists()) {
        await cacheDir.create(recursive: true);
      }
      await _saveMetadata();
      return true;
    } catch (e) {
      debugPrint('MediaCache: Clear cache error: $e');
    }
    return false;
  }

  /// 删除某个 URL 对应的缓存（用于清理损坏文件）
  Future<bool> deleteByUrl(String url) async {
    if (!_initialized) await init();
    if (_cacheDir == null) return false;

    final fileName = _getCacheFileName(url);
    var deleted = false;
    try {
      for (final file in await _listCacheFiles()) {
        if (_basename(file.path) != fileName) continue;
        final length = await _safeLength(file);
        _evictMemoryFile(file);
        await _safeDelete(file);
        _adjustApproxTotal(-length);
        deleted = true;
      }
      if (_metadata.remove(fileName) != null) deleted = true;
      if (deleted) await _saveMetadata();
    } catch (e) {
      debugPrint('MediaCache: Delete by url error: $e');
    }
    return deleted;
  }

  Future<int> _safeLength(File file) async {
    try {
      return await file.length();
    } catch (_) {
      return 0;
    }
  }

  void _adjustApproxTotal(int delta) {
    final current = _approxTotalBytes;
    if (current == null) return;
    final next = current + delta;
    _approxTotalBytes = next < 0 ? 0 : next;
  }

  void _evictMemoryFile(File file) {
    try {
      PaintingBinding.instance.imageCache.evict(FileImage(file));
    } catch (_) {}
  }

  /// 获取缓存文件数量
  Future<int> getCacheFileCount() async {
    if (!_initialized) await init();
    if (_cacheDir == null) return 0;
    return (await _listCacheFiles()).length;
  }

  /// 获取所有缓存文件信息
  Future<List<CacheFileInfo>> getCacheFiles() async {
    if (!_initialized) await init();
    if (_cacheDir == null) return [];

    final List<CacheFileInfo> files = [];
    try {
      for (final entity in await _listCacheFiles()) {
        try {
          final stat = await entity.stat();
          final fileName = _basename(entity.path);
          final metadata = _metadata[fileName];
          files.add(CacheFileInfo(
            file: entity,
            size: stat.size,
            modifiedTime: stat.modified,
            category: metadata?.category ??
                CacheCategory.fromString(_basename(entity.parent.path)),
            url: metadata?.url,
          ));
        } catch (_) {}
      }
      // 按修改时间降序排序（最新的在前）
      files.sort((a, b) => b.modifiedTime.compareTo(a.modifiedTime));
    } catch (e) {
      debugPrint('MediaCache: Get files error: $e');
    }
    return files;
  }

  /// 删除指定缓存文件
  Future<bool> deleteFile(File file) async {
    try {
      final fileName = _basename(file.path);
      if (await file.exists()) {
        final length = await _safeLength(file);
        _evictMemoryFile(file);
        await file.delete();
        _metadata.remove(fileName);
        _adjustApproxTotal(-length);
        await _saveMetadata();
        return true;
      }
      await _removeMetadataEntry(fileName);
    } catch (e) {
      debugPrint('MediaCache: Delete file error: $e');
    }
    return false;
  }

  /// 批量删除缓存文件
  Future<int> deleteFiles(List<File> files) async {
    int deletedCount = 0;
    for (final file in files) {
      final fileName = _basename(file.path);
      try {
        if (await file.exists()) {
          final length = await _safeLength(file);
          _evictMemoryFile(file);
          await file.delete();
          _metadata.remove(fileName);
          _adjustApproxTotal(-length);
          deletedCount++;
        }
      } catch (e) {
        debugPrint('MediaCache: Delete file error: $e');
      }
    }
    if (deletedCount > 0) {
      await _saveMetadata();
    }
    return deletedCount;
  }
}

class _CacheEntry {
  final File file;
  final int size;
  final DateTime modified;

  _CacheEntry(this.file, this.size, this.modified);
}

/// 缓存元数据
class CacheMetadata {
  final String url;
  final CacheCategory category;
  final DateTime cachedAt;

  CacheMetadata({
    required this.url,
    required this.category,
    required this.cachedAt,
  });

  factory CacheMetadata.fromJson(Map<String, dynamic> json) {
    return CacheMetadata(
      url: json['url'] ?? '',
      category: CacheCategory.fromString(json['category']),
      cachedAt: DateTime.tryParse(json['cachedAt'] ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'url': url,
        'category': category.prefix,
        'cachedAt': cachedAt.toIso8601String(),
      };
}

/// 缓存文件信息
class CacheFileInfo {
  final File file;
  final int size;
  final DateTime modifiedTime;
  final CacheCategory category;
  final String? url;

  CacheFileInfo({
    required this.file,
    required this.size,
    required this.modifiedTime,
    required this.category,
    this.url,
  });

  /// 获取文件名
  String get fileName => file.path.split(RegExp(r'[\\/]')).last;

  /// 判断是否为图片
  bool get isImage {
    final ext = fileName.toLowerCase();
    return ext.endsWith('.jpg') ||
        ext.endsWith('.jpeg') ||
        ext.endsWith('.png') ||
        ext.endsWith('.gif') ||
        ext.endsWith('.webp');
  }

  /// 判断是否为视频
  bool get isVideo {
    final ext = fileName.toLowerCase();
    return ext.endsWith('.mp4') || ext.endsWith('.mov') || ext.endsWith('.avi');
  }
}
