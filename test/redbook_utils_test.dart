import 'package:flutter_test/flutter_test.dart';
import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/views/home/redbook/redbook_utils.dart';

PostModel _post({
  int id = 1,
  String title = '',
  String content = '',
  String photos = '',
  int userScore = 0,
  String userTitle = '',
  bool isAnonymous = false,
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
    userScore: userScore,
    userIdentity: 'student',
    userTitle: userTitle,
    isAnonymous: isAnonymous,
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
    expect(kRedbookImageCoverAspects.contains(meta.coverAspectRatio), isTrue);
  });

  test('extractRedbookImages 兼容逗号分隔与 HTML/裸图片链接', () {
    final post = _post(
      photos: 'https://img/a.png,https://img/b.webp',
      content: '<img src="https://img/c.gif"> 裸图 https://image.ssemarket.cn/x/y.jpg 结尾',
    );
    expect(extractRedbookImages(post), <String>[
      'https://img/a.png',
      'https://img/b.webp',
      'https://img/c.gif',
      'https://image.ssemarket.cn/x/y.jpg',
    ]);
  });

  test('redbookPlainText / excerpt 清理图片标记与链接', () {
    final post = _post(
      content: '![p.jpg](https://img/only.jpg)\n::music 12::\n这是正文。[链接](https://a.b) 第二句',
    );
    expect(redbookPlainText(post), '这是正文。[链接](https://a.b) 第二句');
    expect(redbookCoverMeta(post).excerpt, '这是正文。 第二句');
  });

  test('redbookCoverMeta 文字封面取正文短句，无正文时退回标题', () {
    final withContent = _post(
      title: '周末逛集市',
      content: '随便写点内容。第二句',
    );
    final meta = redbookCoverMeta(withContent);
    expect(meta.hasImages, isFalse);
    expect(meta.title, '周末逛集市');
    expect(meta.excerpt, '随便写点内容。第二句');
    expect(meta.coverText, '随便写点内容');
    expect(meta.coverAspectRatio, kRedbookTextCoverAspect);

    final titleOnly = _post(title: '周末逛集市');
    expect(redbookCoverMeta(titleOnly).coverText, '周末逛集市');

    final empty = _post(content: '');
    expect(redbookCoverMeta(empty).coverText, kRedbookEmptyCoverText);
  });

  test('redbookShortPhrase 优先取第一个够长的分句并截断 14 字', () {
    expect(redbookShortPhrase('你好，今天天气真不错。后面'), '今天天气真不错');
    expect(
      redbookShortPhrase('这是一个非常非常非常非常非常长的句子没有标点'),
      '这是一个非常非常非常非常非常…',
    );
  });

  test('redbookCoverMeta 有图封面比例随帖子 ID 稳定变化', () {
    final ratios = <double>{
      for (var id = 1; id <= 30; id++)
        redbookCoverMeta(_post(id: id, photos: 'https://img/a.jpg'))
            .coverAspectRatio,
    };
    expect(ratios, kRedbookImageCoverAspects.toSet());
    expect(
      redbookCoverMeta(_post(id: 7, photos: 'https://img/a.jpg'))
          .coverAspectRatio,
      redbookCoverMeta(_post(id: 7, photos: 'https://img/a.jpg'))
          .coverAspectRatio,
    );
  });

  test('redbookColumnCount 按 Web 阈值映射 2/3/4 列', () {
    expect(redbookColumnCount(390), 2);
    expect(redbookColumnCount(799), 2);
    expect(redbookColumnCount(800), 3);
    expect(redbookColumnCount(1119), 3);
    expect(redbookColumnCount(1120), 4);
  });

  test('redbookCardWeight 区分图片/文字封面与标题长度', () {
    final imageMeta = redbookCoverMeta(_post(
      title: '标题',
      photos: 'https://img/a.jpg',
    ));
    final textMeta = redbookCoverMeta(_post(title: '标题'));
    final longTitleMeta = redbookCoverMeta(_post(
      title: '这是一个非常非常非常非常非常非常非常非常长的帖子标题',
    ));

    final imageWeight = redbookCardWeight(imageMeta);
    final textWeight = redbookCardWeight(textMeta);
    final longTitleWeight = redbookCardWeight(longTitleMeta);

    expect(imageWeight, greaterThan(textWeight));
    expect(longTitleWeight, greaterThan(textWeight));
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

  test('formatRedbookCount 对齐 Web compact（k / w，一位小数）', () {
    expect(formatRedbookCount(0), '0');
    expect(formatRedbookCount(-3), '0');
    expect(formatRedbookCount(999), '999');
    expect(formatRedbookCount(1000), '1.0k');
    expect(formatRedbookCount(1200), '1.2k');
    expect(formatRedbookCount(10000), '1.0w');
    expect(formatRedbookCount(12345), '1.2w');
  });

  test('文字封面渐变配色确定性且与 Web 8 组色板一致', () {
    final post = _post(id: 42);
    final seed = redbookCoverSeed(post);
    expect(seed, 42);
    expect(redbookCoverSeed(_post(id: 43)), 43);
    expect(redbookCoverGradient(42).from, kRedbookCoverPalettes[42 % 8].from);

    final gradient = redbookCoverGradient(seed);
    expect(gradient, redbookCoverGradient(seed));
    expect(gradient.from, isNot(gradient.to));
    expect(kRedbookCoverPalettes.length, 8);
    final froms = {
      for (var i = 0; i < 16; i++) redbookCoverGradient(i).from,
    };
    expect(froms.length, 8);
    expect(kRedbookCoverInk.computeLuminance(), lessThan(0.05));
  });

  test('作者等级文案与色调阈值对齐 Web', () {
    expect(redbookAuthorLevel(_post(userScore: 1200)), 'Lv4 工程师');
    expect(redbookAuthorLevel(_post(userScore: 5200)), '祖师爷');
    expect(
      redbookAuthorLevel(_post(userScore: 5200, userTitle: '卷王')),
      '卷王',
    );
    expect(redbookAuthorLevel(_post(userScore: 5200, isAnonymous: true)), '');
    expect(redbookLevelTone(0), RedbookLevelTone.low);
    expect(redbookLevelTone(300), RedbookLevelTone.mid);
    expect(redbookLevelTone(1000), RedbookLevelTone.high);
    expect(redbookLevelTone(4000), RedbookLevelTone.top);
  });
}
