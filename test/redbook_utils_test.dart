import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/views/home/redbook/redbook_utils.dart';

PostModel _post({
  int id = 1,
  String title = '',
  String content = '',
  String photos = '',
}) {
  return PostModel(
    id: id,
    title: title,
    content: content,
    partition: '主页',
    authorName: 'tester',
    authorAvatar: '',
    authorPhone: '000',
    createdAt: '2026-12-15T10:00:00+08:00',
    likeCount: 0,
    commentCount: 0,
    saveCount: 0,
    viewCount: 0,
    userScore: 0,
    userIdentity: 'student',
    photos: photos,
  );
}

void main() {
  test('extractRedbookImages 优先 photos，并从正文 markdown 去重补齐', () {
    final post = _post(
      photos: 'https://img/a.jpg| https://img/b.jpg ||https://img/a.jpg',
      content: '![x](https://img/c.jpg)\n正文文字 ![y](https://img/b.jpg)',
    );

    final images = extractRedbookImages(post);
    expect(images, <String>[
      'https://img/a.jpg',
      'https://img/b.jpg',
      'https://img/c.jpg',
    ]);

    final meta = redbookCoverMeta(post);
    expect(meta.hasImages, isTrue);
    expect(meta.coverAspectRatio, kRedbookImageCoverAspect);
  });

  test('extractRedbookImages 仅 markdown 图片时也能提取，并清理摘要', () {
    final post = _post(
      content: '![p.jpg](https://img/only.jpg)\n这是正文。第二句',
    );

    expect(extractRedbookImages(post), <String>['https://img/only.jpg']);
    expect(redbookPlainText(post), '这是正文。第二句');
    expect(redbookCoverMeta(post).excerpt, '这是正文。');
  });

  test('redbookCoverMeta 无图帖使用标题或首句作为文字封面', () {
    final withTitle = _post(
      title: '周末逛集市',
      content: '随便写点内容。第二句',
    );
    final metaTitle = redbookCoverMeta(withTitle);
    expect(metaTitle.hasImages, isFalse);
    expect(metaTitle.coverText, '周末逛集市');
    expect(metaTitle.coverAspectRatio, kRedbookTextCoverAspect);

    final noTitle = _post(content: '第一句话在这里！第二句不该出现');
    final metaSentence = redbookCoverMeta(noTitle);
    expect(metaSentence.coverText, '第一句话在这里！');
    expect(metaSentence.title, '第一句话在这里！');

    final empty = _post(content: '');
    expect(redbookCoverMeta(empty).coverText, kRedbookEmptyCoverText);
  });

  test('redbookColumnCount 按宽度映射 2/3/4 列', () {
    expect(redbookColumnCount(390), 2);
    expect(redbookColumnCount(799), 2);
    expect(redbookColumnCount(800), 3);
    expect(redbookColumnCount(1099), 3);
    expect(redbookColumnCount(1100), 4);
  });

  test('estimateRedbookCardHeight 区分图片/文字封面与标题行数', () {
    final imageMeta = redbookCoverMeta(_post(
      title: '标题',
      photos: 'https://img/a.jpg',
    ));
    final textMeta = redbookCoverMeta(_post(title: '标题'));
    final longTitleMeta = redbookCoverMeta(_post(
      title: '这是一个非常非常非常非常非常非常非常非常长的帖子标题',
    ));

    final imageHeight = estimateRedbookCardHeight(imageMeta, columnWidth: 200);
    final textHeight = estimateRedbookCardHeight(textMeta, columnWidth: 200);
    final longTitleHeight =
        estimateRedbookCardHeight(longTitleMeta, columnWidth: 200);

    expect(imageHeight, greaterThan(textHeight));
    expect(longTitleHeight, greaterThan(textHeight));
  });

  test('distributeRedbookColumns 均衡列高并保持列内原始顺序', () {
    const heights = <double>[100, 60, 80, 40, 70, 50];
    final columns = distributeRedbookColumns<int>(
      <int>[0, 1, 2, 3, 4, 5],
      2,
      (i) => heights[i],
    );

    // 贪心放入当前最矮列（并列取更靠左的列）。
    expect(columns[0], <int>[0, 3, 4]);
    expect(columns[1], <int>[1, 2, 5]);

    double columnHeight(List<int> col) =>
        col.fold(0.0, (sum, i) => sum + heights[i]);
    final h0 = columnHeight(columns[0]);
    final h1 = columnHeight(columns[1]);
    expect((h0 - h1).abs(),
        lessThanOrEqualTo(heights.reduce((a, b) => a > b ? a : b)));

    for (final col in columns) {
      for (var i = 1; i < col.length; i++) {
        expect(col[i], greaterThan(col[i - 1]));
      }
    }

    final three = distributeRedbookColumns<int>(
      <int>[0, 1, 2, 3, 4, 5],
      3,
      (i) => heights[i],
    );
    expect(three.length, 3);
    expect(three.expand((c) => c).toSet(), <int>{0, 1, 2, 3, 4, 5});
    expect(three[0], <int>[0, 5]);
    expect(three[1], <int>[1, 3]);
    expect(three[2], <int>[2, 4]);
  });

  test('formatRedbookCount 紧凑格式化', () {
    expect(formatRedbookCount(0), '0');
    expect(formatRedbookCount(-3), '0');
    expect(formatRedbookCount(999), '999');
    expect(formatRedbookCount(1000), '1k');
    expect(formatRedbookCount(1200), '1.2k');
    expect(formatRedbookCount(10000), '1万');
    expect(formatRedbookCount(12345), '1.2万');
    expect(formatRedbookCount(100000000), '1亿');
    expect(formatRedbookCount(150000000), '1.5亿');
  });

  test('redbookGradientSeed 与文字封面渐变确定性', () {
    final post = _post(id: 42);
    final seed = redbookGradientSeed(post);
    expect(seed, redbookGradientSeed(_post(id: 42)));
    expect(seed, greaterThanOrEqualTo(0));
    expect(redbookGradientSeed(_post(id: 43)), isNot(seed));

    const accent = Color(0xFF007DFF);
    final lightA =
        redbookCoverGradient(accent: accent, isDark: false, seed: seed);
    final lightB =
        redbookCoverGradient(accent: accent, isDark: false, seed: seed);
    final dark = redbookCoverGradient(accent: accent, isDark: true, seed: seed);
    expect(lightA.length, 2);
    expect(lightA, lightB);
    expect(dark.length, 2);
    expect(dark, isNot(lightA));
  });
}
