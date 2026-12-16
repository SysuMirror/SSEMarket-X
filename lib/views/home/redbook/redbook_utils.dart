import 'dart:ui' show Color;

import 'package:sse_market_x/core/models/post_model.dart';

/// 小红书卡片无图时的默认封面文案。
const String kRedbookEmptyCoverText = '分享一篇帖子';

/// 有图封面的宽高比（1:1 方形，稳定瀑布流估算高度）。
const double kRedbookImageCoverAspect = 1.0;

/// 无图文字封面的宽高比（4:3）。
const double kRedbookTextCoverAspect = 4 / 3;

/// 小红书卡片封面解析结果。
class RedbookCoverMeta {
  /// 提取到的全部图片（photos 优先，markdown 图片补齐，已去重）。
  final List<String> images;

  /// 卡片标题：优先帖子标题，无标题时回退为摘要首句。
  final String title;

  /// 去除图片/音乐标记后的纯文本摘要（首句）。
  final String excerpt;

  /// 无图封面中央展示的标题/摘要句。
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
}

final RegExp _mdImageRe =
    RegExp(r'!\[[^\]]*?\]\(\s*([^\s)]+)\s*\)?', dotAll: true);
final RegExp _musicMarkerRe =
    RegExp(r'^::music\s+(\d+)::\s*$', multiLine: true);
final RegExp _whitespaceRe = RegExp(r'\s+');
final RegExp _sentenceRe = RegExp(r'^[^。！？!?\n]+[。！？!?]?');

/// 提取帖子图片：优先 `photos`（`|` 分隔），不足 9 张时从正文 markdown 图片补齐。
List<String> extractRedbookImages(PostModel post) {
  final imgs = <String>[];
  for (final part in post.photos.split('|')) {
    final url = part.trim();
    if (url.isNotEmpty && !imgs.contains(url)) imgs.add(url);
    if (imgs.length >= 9) break;
  }
  if (imgs.length < 9 && post.content.isNotEmpty) {
    for (final m in _mdImageRe.allMatches(post.content)) {
      final url = (m.group(1) ?? '').trim().replaceAll(_whitespaceRe, '');
      if (url.isNotEmpty && !imgs.contains(url)) imgs.add(url);
      if (imgs.length >= 9) break;
    }
  }
  return imgs;
}

/// 去掉 markdown 图片与音乐标记后的正文纯文本。
String redbookPlainText(PostModel post) {
  return post.content
      .replaceAll(_mdImageRe, '')
      .replaceAll(_musicMarkerRe, '')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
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

/// 无图封面的标题/摘要句：优先标题，否则正文首句，再无则回退默认文案。
String redbookCoverText(PostModel post, [String? plainText]) {
  final title = post.title.trim();
  if (title.isNotEmpty) return title;
  final sentence = redbookFirstSentence(plainText ?? redbookPlainText(post));
  return sentence.isNotEmpty ? sentence : kRedbookEmptyCoverText;
}

/// 从帖子解析封面所需信息（图片、标题、摘要、封面文案与宽高比）。
RedbookCoverMeta redbookCoverMeta(PostModel post) {
  final images = extractRedbookImages(post);
  final plain = redbookPlainText(post);
  final excerpt = redbookFirstSentence(plain);
  final titleText = post.title.trim();
  final title = titleText.isNotEmpty ? titleText : excerpt;
  final coverText = titleText.isNotEmpty
      ? titleText
      : (excerpt.isNotEmpty ? excerpt : kRedbookEmptyCoverText);
  return RedbookCoverMeta(
    images: images,
    title: title,
    excerpt: excerpt,
    coverText: coverText,
    coverAspectRatio:
        images.isNotEmpty ? kRedbookImageCoverAspect : kRedbookTextCoverAspect,
  );
}

/// 按可用宽度计算瀑布流列数：>=1100 四列，>=800 三列，其余两列。
int redbookColumnCount(double width) {
  if (width >= 1100) return 4;
  if (width >= 800) return 3;
  return 2;
}

/// 估算卡片高度（纯函数，输入列宽与封面元信息），用于瀑布流分列。
double estimateRedbookCardHeight(
  RedbookCoverMeta meta, {
  required double columnWidth,
}) {
  final width = columnWidth > 0 ? columnWidth : 160.0;
  final coverHeight = width / meta.coverAspectRatio;
  const bodyPadding = 10.0;
  final textWidth = (width - bodyPadding * 2).clamp(40.0, double.infinity);
  final title = meta.title.trim();
  final charsPerLine = (textWidth / 14.0).floor().clamp(1, 999).toDouble();
  final titleLines =
      (title.length / charsPerLine).ceil().clamp(1, 2).toDouble();
  final titleHeight = title.isEmpty ? 0.0 : titleLines * 20.0;
  final titleGap = title.isEmpty ? 0.0 : 8.0;
  const authorHeight = 24.0;
  const footerHeight = 18.0;
  // 封面 + 上下内边距 + 标题（最多两行）+ 作者行 + 底部统计行。
  return coverHeight +
      bodyPadding * 2 +
      titleHeight +
      titleGap +
      authorHeight +
      8.0 +
      footerHeight;
}

/// 瀑布流分列：按顺序把每条内容放入当前估算高度最矮的列（并列取更靠左的列）。
/// 同列内保持原始先后顺序。
List<List<T>> distributeRedbookColumns<T>(
  List<T> items,
  int columnCount,
  double Function(T item) heightOf,
) {
  final count = columnCount < 1 ? 1 : columnCount;
  final columns = List<List<T>>.generate(count, (_) => <T>[]);
  final heights = List<double>.filled(count, 0);
  for (final item in items) {
    var target = 0;
    for (var i = 1; i < count; i++) {
      if (heights[i] < heights[target] - 1e-6) target = i;
    }
    columns[target].add(item);
    heights[target] += heightOf(item);
  }
  return columns;
}

String _compactUnit(double value) {
  final text = value.toStringAsFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

/// 紧凑数字格式：<1000 原样，<1万 用 k，<1亿 用 万，其余用 亿。
String formatRedbookCount(int count) {
  if (count <= 0) return '0';
  if (count < 1000) return '$count';
  if (count < 10000) return '${_compactUnit(count / 1000)}k';
  if (count < 100000000) return '${_compactUnit(count / 10000)}万';
  return '${_compactUnit(count / 100000000)}亿';
}

/// 根据帖子 id（无 id 时回退标题+创建时间）计算稳定的封面配色种子。
int redbookCoverSeed(PostModel post) {
  final key = post.id > 0 ? '${post.id}' : '${post.title}|${post.createdAt}';
  var hash = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash & 0x7FFFFFFF;
}

/// 无图文字封面的纯色卡配色：浅色底 + 同色系深墨字，小清新风格，按种子稳定分配。
const List<({Color background, Color ink})> _coverPalette =
    <({Color background, Color ink})>[
  (background: Color(0xFFCDEFE3), ink: Color(0xFF1E4D3F)), // 薄荷
  (background: Color(0xFFCFE3F9), ink: Color(0xFF1D3F5C)), // 天空
  (background: Color(0xFFFBE8B8), ink: Color(0xFF5C4720)), // 奶黄
  (background: Color(0xFFFBD5DC), ink: Color(0xFF6A2C3A)), // 樱花
  (background: Color(0xFFE3DAF8), ink: Color(0xFF3F3269)), // 薰衣草
  (background: Color(0xFFFDD9C4), ink: Color(0xFF6A3A22)), // 蜜桃
  (background: Color(0xFFE0F0C3), ink: Color(0xFF3F5520)), // 青柠
  (background: Color(0xFFD9E3EC), ink: Color(0xFF2E3F4E)), // 雾蓝
  (background: Color(0xFFF4E9D8), ink: Color(0xFF56442F)), // 奶油
  (background: Color(0xFFCDEDEA), ink: Color(0xFF1C4A46)), // 薄荷青
];

/// 由配色种子取文字封面的纯色底与文字墨色（确定性）。
({Color background, Color ink}) redbookCoverTone(int seed) =>
    _coverPalette[seed % _coverPalette.length];
