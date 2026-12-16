import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/core/utils/level_utils.dart';

/// 小红书风格页面专用字体（Noto Sans SC 裁剪版，见 pubspec.yaml `fonts`）。
const String kRedbookFontFamily = 'NotoSansSC';

/// 无图帖封面文案完全为空时的兜底。
const String kRedbookEmptyCoverText = '分享一篇帖子';

/// 无图文字封面固定宽高比（对齐 Web `.redbook-card__cover:has(.redbook-card__cover-text)`）。
const double kRedbookTextCoverAspect = 4 / 3;

/// 有图封面的候选宽高比（对齐 Web `coverAspect`，按帖子 ID 稳定变化）。
const List<double> kRedbookImageCoverAspects = <double>[
  3 / 3.8,
  3 / 4,
  3 / 4.2,
];

/// 文字封面渐变底色（对齐 Web `coverPalettes` 的 8 组浅色渐变）。
const List<({Color from, Color to})> kRedbookCoverPalettes =
    <({Color from, Color to})>[
  (from: Color(0xFFFFF0F2), to: Color(0xFFFFE1E6)),
  (from: Color(0xFFEEF5FF), to: Color(0xFFDCE9FF)),
  (from: Color(0xFFEDF8F2), to: Color(0xFFDCEFE5)),
  (from: Color(0xFFFFF7E8), to: Color(0xFFF7E8C9)),
  (from: Color(0xFFF3EFFF), to: Color(0xFFE4DCFA)),
  (from: Color(0xFFFFF0E9), to: Color(0xFFF6DDD2)),
  (from: Color(0xFFEBF7F8), to: Color(0xFFD8ECEE)),
  (from: Color(0xFFFDF0F8), to: Color(0xFFF2DDEB)),
];

/// 文字封面墨色（对齐 Web `#1f2329`）。
const Color kRedbookCoverInk = Color(0xFF1F2329);

/// 小红书卡片封面解析结果。
class RedbookCoverMeta {
  /// 提取到的全部图片（photos 优先，正文 markdown/HTML/裸链接补齐，已去重）。
  final List<String> images;

  /// 卡片标题（原样取帖子标题）。
  final String title;

  /// 清洗后的正文摘要（用于卡片标题下方一行）。
  final String excerpt;

  /// 无图封面中央展示的短句（本地兜底，AI 概括优先由调用方叠加）。
  final String coverText;

  /// 封面宽高比。
  final double coverAspectRatio;

  const RedbookCoverMeta({
    required this.images,
    required this.title,
    required this.excerpt,
    required this.coverText,
    required this.coverAspectRatio,
  });

  bool get hasImages => images.isNotEmpty;

  /// 用于 AI 概括的正文（清洗后的完整纯文本）。
  String get plain => excerpt;
}

final RegExp _imageUrlRe = RegExp(
  r'https?://(?:image\.ssemarket\.cn/[^)\s]+|[^)\s]+\.(?:png|jpe?g|webp|gif)(?:\?[^)\s]*)?)',
  caseSensitive: false,
);
final RegExp _mdImageUrlRe =
    RegExp(r'!?\[[^\]]*\]\((https?://[^)\s]+)\)', caseSensitive: false);
final RegExp _htmlImgRe = RegExp(
  r'''<img[^>]+src=["'](https?://[^"']+)["'][^>]*>''',
  caseSensitive: false,
);
final RegExp _mdImageRe =
    RegExp(r'!\[[^\]]*?\]\(\s*([^\s)]+)\s*\)?', dotAll: true);
final RegExp _musicMarkerRe =
    RegExp(r'^::music\s+(\d+)::\s*$', multiLine: true);
final RegExp _whitespaceRe = RegExp(r'\s+');
final RegExp _sentenceRe = RegExp(r'^[^。！？!?\n]+[。！？!?]?');

/// 提取帖子图片（对齐 Web `extractPostImages`）：
/// photos 支持 JSON 数组与 `,` `，` `|` 分隔；正文补充 markdown / HTML / 裸图片链接。
List<String> extractRedbookImages(PostModel post) {
  const max = 9;
  final urls = <String>[];
  void add(String value) {
    final url = value.trim();
    if (url.isEmpty || urls.length >= max || urls.contains(url)) return;
    // 列表正文会被截断，可能再次提取出完整图片 URL 的前半段；不要渲染成第二张破图。
    if (urls.any((existing) => existing.startsWith(url))) return;
    final prefixIndex = urls.indexWhere((existing) => url.startsWith(existing));
    if (prefixIndex >= 0) {
      urls[prefixIndex] = url;
      return;
    }
    urls.add(url);
  }

  final photos = post.photos.trim();
  if (photos.startsWith('[') && photos.endsWith(']')) {
    try {
      final parsed = jsonDecode(photos);
      if (parsed is List) {
        for (final item in parsed) {
          if (item is String && item.trim().startsWith('http')) add(item);
        }
      }
    } catch (_) {
      // 非 JSON 数组时继续按分隔符解析。
    }
  }
  for (final raw in post.photos.split(RegExp(r'[,，|]'))) {
    if (raw.trim().startsWith('http')) add(raw);
  }

  final content = post.content;
  if (content.isNotEmpty) {
    for (final m in _mdImageUrlRe.allMatches(content)) {
      final url = m.group(1) ?? '';
      final check = _imageUrlRe.hasMatch(url);
      if (check) add(url);
    }
    for (final m in _htmlImgRe.allMatches(content)) {
      final url = m.group(1) ?? '';
      if (_imageUrlRe.hasMatch(url)) add(url);
    }
    for (final m in _imageUrlRe.allMatches(content)) {
      add(m.group(0) ?? '');
    }
  }
  return urls.take(max).toList();
}

/// 清理正文里的图片标记与裸图片链接（对齐 Web `stripPostImageMarkup` + 音乐标记）。
String stripRedbookImageMarkup(String content) {
  return content
      .replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*(?:\)|$)'), '')
      .replaceAll(RegExp(r'!\[[^\]]*$', multiLine: true), '')
      .replaceAll(_mdImageRe, '')
      .replaceAll(_musicMarkerRe, '')
      .replaceAll(RegExp(r'https?://image\.ssemarket\.cn/[^\s<>()]+',
          caseSensitive: false), '')
      .trim();
}

/// 去掉 markdown 图片与音乐标记后的正文纯文本。
String redbookPlainText(PostModel post) {
  return stripRedbookImageMarkup(post.content)
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

/// 卡片摘要（对齐 Web 卡片派生逻辑）：去掉链接、HTML 标签、URL 与 markdown 符号。
String redbookExcerpt(PostModel post) {
  return stripRedbookImageMarkup(post.content)
      .replaceAll(RegExp(r'!?\[[^\]]*\]\([^)]*\)'), '')
      .replaceAll(RegExp(r'\[[^\]]*\]\([^)]*$', multiLine: true), '')
      .replaceAllMapped(
          RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m.group(1) ?? '')
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll(RegExp(r'https?://\S+'), '')
      .replaceAll(RegExp(r'[#>*_`~-]'), ' ')
      .replaceAll(_whitespaceRe, ' ')
      .trim();
}

/// 取文本首句（最多 [maxLength] 字，超出截断加省略号）。
String redbookFirstSentence(String text, {int maxLength = 60}) {
  final normalized = text.replaceAll(_whitespaceRe, ' ').trim();
  if (normalized.isEmpty) return '';
  final match = _sentenceRe.firstMatch(normalized);
  var sentence = (match?.group(0) ?? normalized).trim();
  if (sentence.length > maxLength) {
    sentence = '${sentence.substring(0, maxLength)}…';
  }
  return sentence;
}

/// 纯文字封面的本地兜底短句（对齐 Web `shortPhrase`）：
/// 取正文第一句里第一个够长的分句，最多 14 个字。
String redbookShortPhrase(String text) {
  final parts = text
      .split(RegExp(r'[。！？!?\n；;]'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty);
  final first = parts.isNotEmpty ? parts.first : text;
  final clauses = first.split(RegExp(r'[，,、：:]')).map((p) => p.trim());
  String clause = first;
  for (final c in clauses) {
    if (c.length >= 4) {
      clause = c;
      break;
    }
  }
  return clause.length > 14 ? '${clause.substring(0, 14)}…' : clause;
}

/// 从帖子解析封面所需信息（图片、标题、摘要、封面文案与宽高比）。
RedbookCoverMeta redbookCoverMeta(PostModel post) {
  final images = extractRedbookImages(post);
  final excerpt = redbookExcerpt(post);
  final title = post.title.trim();
  final text = excerpt.isNotEmpty ? excerpt : title;
  final phrase = redbookShortPhrase(text);
  return RedbookCoverMeta(
    images: images,
    title: title,
    excerpt: excerpt,
    coverText: phrase.isNotEmpty ? phrase : kRedbookEmptyCoverText,
    coverAspectRatio: images.isNotEmpty
        ? kRedbookImageCoverAspects[redbookCoverSeed(post) %
            kRedbookImageCoverAspects.length]
        : kRedbookTextCoverAspect,
  );
}

/// 作者等级徽章文案（对齐 Web `authorLevelOf`）：匿名不展示；满级且自定义称号优先。
String redbookAuthorLevel(PostModel post) {
  if (post.isAnonymous) return '';
  return LevelUtils.getDisplayTitle(post.userScore, post.userTitle);
}

/// 等级色调：低灰 / 中蓝 / 高橙 / 顶级红（对齐 Web `levelToneHandler`）。
enum RedbookLevelTone { low, mid, high, top }

RedbookLevelTone redbookLevelTone(int score) {
  if (score >= 4000) return RedbookLevelTone.top;
  if (score >= 1000) return RedbookLevelTone.high;
  if (score >= 300) return RedbookLevelTone.mid;
  return RedbookLevelTone.low;
}

/// 按可用宽度计算瀑布流列数（对齐 Web 阈值）：>=1120 四列，>=800 三列，其余两列。
int redbookColumnCount(double width) {
  if (width >= 1120) return 4;
  if (width >= 800) return 3;
  return 2;
}

/// 估算卡片高度权重（对齐 Web `redbookWeight`），用于瀑布流分列。
double redbookCardWeight(
  RedbookCoverMeta meta, {
  bool hasValidCover = true,
}) {
  var weight = meta.images.isNotEmpty && hasValidCover ? 4.4 : 3.4;
  weight += math.min(60, meta.title.length) / 60;
  if (meta.excerpt.isNotEmpty) {
    weight += math.min(60, meta.excerpt.length) / 60 * 0.5;
  }
  return weight;
}

/// 瀑布流分列：按顺序把每条内容放入当前权重最小的列（并列取更靠左的列）。
/// 同列内保持原始先后顺序。
List<List<T>> distributeRedbookColumns<T>(
  List<T> items,
  int columnCount,
  double Function(T item) weightOf,
) {
  final count = columnCount < 1 ? 1 : columnCount;
  final columns = List<List<T>>.generate(count, (_) => <T>[]);
  final weights = List<double>.filled(count, 0);
  for (final item in items) {
    var target = 0;
    for (var i = 1; i < count; i++) {
      if (weights[i] < weights[target] - 1e-6) target = i;
    }
    columns[target].add(item);
    weights[target] += weightOf(item);
  }
  return columns;
}

/// 紧凑数字格式（对齐 Web `compact`）：>=1万 用 w，>=1000 用 k，保留 1 位小数。
String formatRedbookCount(int count) {
  final value = count <= 0 ? 0 : count;
  if (value >= 10000) return '${(value / 10000).toStringAsFixed(1)}w';
  if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}k';
  return '$value';
}

/// 帖子 ID 种子（对齐 Web `coverColor`/`coverAspect`：直接取数值 ID）。
int redbookCoverSeed(PostModel post) {
  if (post.id > 0) return post.id;
  return '${post.title}${post.createdAt}'.length;
}

/// 由种子取文字封面的渐变底色（确定性）。
({Color from, Color to}) redbookCoverGradient(int seed) =>
    kRedbookCoverPalettes[seed % kRedbookCoverPalettes.length];
