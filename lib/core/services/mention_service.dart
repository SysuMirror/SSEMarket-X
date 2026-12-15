import 'package:flutter/foundation.dart';

import 'package:sse_market_x/core/api/api_service.dart';

final RegExp _punctRe = RegExp(r'[，。！？、；：“”‘’（）【】《》…～·,.!?;:\])}:]');
final RegExp _trailingPunctRe =
    RegExp(r'[，。！？、；：“”‘’（）【】《》…～·,.!?;:\])}:]+$');
final RegExp _cjkRe = RegExp(r'[一-鿿㐀-䶿]');

bool _isBoundaryChar(String? ch) {
  if (ch == null || ch.isEmpty) return true;
  if (ch == '<' || ch == '>') return true;
  if (RegExp(r'\s').hasMatch(ch)) return true;
  if (_punctRe.hasMatch(ch)) return true;
  return _cjkRe.hasMatch(ch);
}

/// 解析出内容里全部待查询的候选昵称（对齐 web `src/utils/mention.ts`）。
/// 兼容含空格昵称：取 @ 后至多 4 个空格分隔的词，逐级累积拼接为候选，
/// 并对每个累积候选追加「剥尾部标点」变体（应对紧贴标点）。
List<String> parseMentionTokens(String content) {
  final seen = <String>{};
  final out = <String>[];
  void push(String s) {
    final t = s.trim();
    if (t.isNotEmpty && seen.add(t)) out.add(t);
  }

  var i = 0;
  while ((i = content.indexOf('@', i)) != -1) {
    var j = i + 1;
    if (j < content.length && content[j] == ' ') j++;
    if (j >= content.length) break;
    final words = content
        .substring(j)
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(4)
        .toList();
    for (var n = 1; n <= words.length; n++) {
      final joined = words.take(n).join(' ');
      push(joined);
      final cut = joined.replaceAll(_trailingPunctRe, '');
      if (cut != joined) push(cut);
    }
    i = j;
  }
  return out;
}

/// 全局 @提及解析缓存（昵称 → userID），供 Markdown 渲染把 @昵称 变成可点击链接。
class MentionService extends ChangeNotifier {
  static final MentionService _instance = MentionService._internal();
  factory MentionService() => _instance;
  MentionService._internal();

  final Map<String, int> _cache = <String, int>{};
  final Set<String> _attempted = <String>{};
  final Set<String> _inflight = <String>{};

  void prime(String name, int userId) {
    final n = name.trim();
    if (n.isEmpty || userId <= 0) return;
    final prev = _cache[n];
    _cache[n] = userId;
    _attempted.add(n);
    if (prev != userId) notifyListeners();
  }

  int? userIdFor(String name) => _cache[name.trim()];

  /// 已知昵称按长度降序（最长前缀优先命中）。
  List<String> get _knownNames {
    final names = _cache.keys.where((n) => n.isNotEmpty && (_cache[n] ?? 0) > 0).toList();
    names.sort((a, b) => b.length.compareTo(a.length));
    return names;
  }

  /// 扫描文本，异步解析缺失的候选昵称；有新结果时通知监听者重绘。
  void resolveFor(String content) {
    if (!content.contains('@')) return;
    final candidates = parseMentionTokens(content);
    if (candidates.isEmpty) return;
    final missing = candidates
        .where((n) => !(_cache[n] != null && _cache[n]! > 0))
        .where((n) => !_attempted.contains(n) && !_inflight.contains(n))
        .toList();
    if (missing.isEmpty) return;
    _attempted.addAll(missing);
    _inflight.addAll(missing);
    ApiService().resolveMentions(missing).then((users) {
      _inflight.removeAll(missing);
      if (users.isEmpty) return;
      for (final entry in users.entries) {
        _cache[entry.key] = entry.value;
      }
      notifyListeners();
    });
  }

  /// 把文本里命中的 `@昵称` 替换为 markdown 链接 `[@昵称](sse-mention://userID)`，
  /// 跳过 ``` 围栏代码块与行内 `code`，避免误改代码片段。
  String applyMentionLinks(String text) {
    if (!text.contains('@') || _cache.isEmpty) return text;
    final known = _knownNames;
    if (known.isEmpty) return text;

    final out = StringBuffer();
    var i = 0;
    var inFence = false;
    while (i < text.length) {
      // 处理行首 ``` 代码围栏
      if ((i == 0 || text.codeUnitAt(i - 1) == 0x0A) &&
          text.startsWith('```', i)) {
        inFence = !inFence;
        final lineEnd = text.indexOf('\n', i);
        final end = lineEnd == -1 ? text.length : lineEnd + 1;
        out.write(text.substring(i, end));
        i = end;
        continue;
      }
      if (inFence) {
        final lineEnd = text.indexOf('\n', i);
        final end = lineEnd == -1 ? text.length : lineEnd + 1;
        out.write(text.substring(i, end));
        i = end;
        continue;
      }
      // 行内 code：原样跳过
      if (text.codeUnitAt(i) == 0x60) {
        final close = text.indexOf('`', i + 1);
        if (close != -1) {
          out.write(text.substring(i, close + 1));
          i = close + 1;
          continue;
        }
      }
      if (text.codeUnitAt(i) == 0x40) {
        var j = i + 1;
        if (j < text.length && text.codeUnitAt(j) == 0x20) j++;
        String matched = '';
        int matchedId = 0;
        for (final name in known) {
          if (text.startsWith(name, j)) {
            final nextIndex = j + name.length;
            final next = nextIndex < text.length ? text[nextIndex] : null;
            if (_isBoundaryChar(next)) {
              matched = name;
              matchedId = _cache[name] ?? 0;
              break;
            }
          }
        }
        if (matched.isNotEmpty && matchedId > 0) {
          final display = text.substring(i, j + matched.length);
          out.write('[$display](sse-mention://$matchedId)');
          i = j + matched.length;
          continue;
        }
      }
      out.write(text[i]);
      i++;
    }
    return out.toString();
  }

  void clear() {
    _cache.clear();
    _attempted.clear();
    _inflight.clear();
    notifyListeners();
  }
}
