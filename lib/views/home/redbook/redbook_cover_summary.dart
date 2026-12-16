import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sse_market_x/core/services/storage_service.dart';
import 'package:sse_market_x/core/services/xiao_qiu_service.dart';

/// 纯文字帖封面的「一句话概括」（≤10 字），对齐 Web `useCoverSummary`。
///
/// 调用小秋同步接口把正文压成 10 字以内，按「帖子 ID + 正文指纹」缓存 30 天；
/// 接口不可用时退回本地短句，不阻塞渲染。每次进入信息流最多概括 6 条、串行执行。
class RedbookCoverSummary {
  RedbookCoverSummary._();

  static final RedbookCoverSummary instance = RedbookCoverSummary._();

  static const _cacheKey = 'nova-cover-summary-v1';
  static const _sessionKey = 'nova-cover-summary-session';
  static const _maxLen = 10;
  static const _maxPerLoad = 6;
  static const _ttlMs = 30 * 24 * 60 * 60 * 1000;
  static const _maxInput = 240;

  /// 每次拿到新概括后自增，供卡片列表重建。
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  final Map<int, String> _summaries = <int, String>{};
  final Set<int> _pending = <int>{};
  Map<String, ({String text, int at})> _cache = <String, ({String text, int at})>{};
  bool _loaded = false;
  int _budget = 0;
  String? _sessionId;
  Future<void> _chain = Future<void>.value();

  void addListener(VoidCallback listener) => revision.addListener(listener);
  void removeListener(VoidCallback listener) => revision.removeListener(listener);

  /// 已拿到的概括（没有则空串，调用方用本地短句兜底）。
  String summaryFor(int postId) => _summaries[postId] ?? '';

  /// 信息流重新加载（切页签 / 刷新）时重置本次额度。
  void resetBudget() {
    _budget = 0;
  }

  Future<void> _loadCache() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final out = <String, ({String text, int at})>{};
          decoded.forEach((key, value) {
            if (value is Map) {
              final text = value['t']?.toString() ?? '';
              final at = value['at'];
              if (text.isNotEmpty && at is num) {
                out[key.toString()] = (text: text, at: at.toInt());
              }
            }
          });
          _cache = out;
        }
      }
      _sessionId = prefs.getString(_sessionKey);
    } catch (_) {
      _cache = <String, ({String text, int at})>{};
    }
  }

  Future<String> _session() async {
    final saved = _sessionId;
    if (saved != null && saved.isNotEmpty) return saved;
    final fresh =
        'cover-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}-${(DateTime.now().microsecondsSinceEpoch & 0xFFFFF).toRadixString(36)}';
    _sessionId = fresh;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sessionKey, fresh);
    } catch (_) {}
    return fresh;
  }

  String _fingerprint(String text) {
    var hash = 0x811c9dc5;
    for (final unit in text.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return (hash >>> 0).toRadixString(36);
  }

  /// 模型输出清洗：只留第一行，去掉引号 / 标点，超过 10 个字截断。
  String _clean(String raw) {
    final lines = raw
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty);
    final first = lines.isNotEmpty ? lines.first : '';
    final cleaned = first
        .replaceAll(RegExp(r'''^[\s"'“”‘’「」【】\[\]()（）:：\-—•*]+'''), '')
        .replaceAll(RegExp(r'''[\s"'“”‘’「」【】\[\]()（）:：。.!！?？,，、;；\-—•*]+$'''), '')
        .replaceAll(RegExp(r'[。.!！?？,，、;；:：]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.length > _maxLen ? cleaned.substring(0, _maxLen) : cleaned;
  }

  Future<void> _run(int postId, String key, String text) async {
    try {
      if (StorageService().token.isEmpty) return;
      final session = await _session();
      final answer = await XiaoQiuService().quickTask(
        sessionId: session,
        task:
            '请用不超过$_maxLen个汉字概括下面这段帖子的主题。只输出概括本身，不要标点、引号或解释，也不要调用任何工具。\n\n$text',
      );
      final summary = _clean(answer);
      if (summary.isNotEmpty) {
        _summaries[postId] = summary;
        _cache[key] = (text: summary, at: DateTime.now().millisecondsSinceEpoch);
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            _cacheKey,
            jsonEncode(_cache.map((k, v) => MapEntry(k, {'t': v.text, 'at': v.at}))),
          );
        } catch (_) {}
        revision.value++;
      }
    } catch (_) {
      // 接口不可用：保持本地短句兜底。
    } finally {
      _pending.remove(postId);
    }
  }

  /// 为一条纯文字帖申请概括；命中缓存直接回填，超出额度或太短的正文直接跳过。
  void request(int postId, String content) {
    if (_summaries.containsKey(postId) || _pending.contains(postId)) return;
    final text = content.replaceAll(RegExp(r'\s+'), ' ').trim();
    final input = text.length > _maxInput ? text.substring(0, _maxInput) : text;
    if (input.length < 12) return;
    final key = '$postId:${_fingerprint(input)}';
    _chain = _chain.timeout(const Duration(seconds: 25), onTimeout: () {}).then((_) async {
      await _loadCache();
      if (_summaries.containsKey(postId) || _pending.contains(postId)) return;
      final hit = _cache[key];
      final now = DateTime.now().millisecondsSinceEpoch;
      if (hit != null && now - hit.at < _ttlMs) {
        _summaries[postId] = hit.text;
        revision.value++;
        return;
      }
      if (_budget >= _maxPerLoad) return;
      _budget += 1;
      _pending.add(postId);
      await _run(postId, key, input);
    }).catchError((_) {});
  }
}

