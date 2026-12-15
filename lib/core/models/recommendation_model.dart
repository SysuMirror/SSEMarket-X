import 'package:sse_market_x/core/models/post_model.dart';

/// 推荐流设置（对应 web `src/api/recommendation.ts`）。
///
/// mode：auto=跟随默认/灰度，on=开启，off=关闭；
/// effective：本次列表请求实际生效的推流模式（time / recommend）。
class RecommendationSettings {
  final String mode;
  final String effective;
  final bool grayMatched;
  final bool available;
  final String reason;

  const RecommendationSettings({
    required this.mode,
    required this.effective,
    this.grayMatched = false,
    this.available = false,
    this.reason = '',
  });

  bool get isRecommend => effective == 'recommend';

  /// 设置页提示文案（对齐 web OptionsView `recHint`）。
  String get hint {
    if (!available) {
      return '兴趣画像还在构建中，暂时按时间排序；构建完成后自动生效。';
    }
    if (effective == 'recommend') {
      return '当前：为你推荐（按浏览、点赞、评论等兴趣排序，优先展示没看过的帖子）。';
    }
    if (mode == 'off') {
      return '当前：按时间排序（你已关闭个性化推荐）。';
    }
    if (mode == 'auto' && grayMatched) {
      return '当前：按时间排序（已在灰度范围内，但尚未开启）。';
    }
    return '当前：按时间排序（默认）。开启后按你的兴趣推荐。';
  }

  factory RecommendationSettings.fromDynamic(Map<String, dynamic> json) {
    return RecommendationSettings(
      mode: (json['mode'] ?? 'auto').toString(),
      effective: (json['effective'] ?? 'time').toString(),
      grayMatched: json['grayMatched'] == true,
      available: json['available'] == true,
      reason: (json['reason'] ?? '').toString(),
    );
  }
}

/// `/auth/browse` 的完整返回：分页帖子 + 置顶帖 + 总数 + 实际推流模式。
class PostsFeedResult {
  final List<PostModel> posts;
  final List<PostModel> pinned;
  final int total;
  final String feedMode;

  const PostsFeedResult({
    required this.posts,
    this.pinned = const <PostModel>[],
    this.total = 0,
    this.feedMode = 'time',
  });

  bool get isRecommend => feedMode == 'recommend';
}
