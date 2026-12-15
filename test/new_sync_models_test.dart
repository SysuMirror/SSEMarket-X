import 'package:flutter_test/flutter_test.dart';
import 'package:sse_market_x/core/models/badge_model.dart';
import 'package:sse_market_x/core/models/lottery_model.dart';
import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/core/models/recommendation_model.dart';
import 'package:sse_market_x/core/models/user_search_model.dart';
import 'package:sse_market_x/core/services/mention_service.dart';

void main() {
  group('PostModel 新版本字段解析', () {
    test('解析 hotComment / photos / 私密 / 置顶 / 抽奖标记', () {
      final post = PostModel.fromDynamic(<String, dynamic>{
        'PostID': 100,
        'UserID': 278,
        'Title': '测试帖',
        'Content': '正文',
        'Partition': '主页',
        'Photos': 'https://a.com/1.jpg|https://a.com/2.jpg',
        'IsPrivate': true,
        'isPinned': true,
        'isOwner': true,
        'IsLottery': true,
        'hotComment': <String, dynamic>{
          'id': 9,
          'userID': 3,
          'userName': '听雨',
          'userAvatar': 'https://a.com/avatar.jpg',
          'userScore': 1200,
          'content': '热评内容 ![img](https://a.com/h.jpg)',
          'likeNum': 5,
        },
      });
      expect(post.authorId, 278);
      expect(post.photos, 'https://a.com/1.jpg|https://a.com/2.jpg');
      expect(post.isPrivate, isTrue);
      expect(post.isPinned, isTrue);
      expect(post.isOwner, isTrue);
      expect(post.isLottery, isTrue);
      expect(post.hotComment, isNotNull);
      expect(post.hotComment!.userName, '听雨');
      expect(post.hotComment!.userAvatar, 'https://a.com/avatar.jpg');
      expect(post.hotComment!.userScore, 1200);
      expect(post.hotComment!.likeNum, 5);

      final pinned = post.copyWithPinned(false);
      expect(pinned.isPinned, isFalse);
      expect(pinned.photos, post.photos);
      expect(pinned.hotComment?.content, post.hotComment!.content);

      final liked = post.copyWithLike(isLiked: true, likeCount: 1);
      expect(liked.photos, post.photos);
      expect(liked.isLottery, isTrue);
    });
  });

  group('RecommendationSettings', () {
    test('解析设置与提示文案', () {
      final settings = RecommendationSettings.fromDynamic(<String, dynamic>{
        'mode': 'on',
        'effective': 'recommend',
        'grayMatched': true,
        'available': true,
        'reason': '',
      });
      expect(settings.isRecommend, isTrue);
      expect(settings.hint, contains('为你推荐'));

      final unavailable = RecommendationSettings.fromDynamic(<String, dynamic>{
        'mode': 'auto',
        'effective': 'time',
        'available': false,
      });
      expect(unavailable.hint, contains('构建中'));
    });
  });

  group('LotteryDetail', () {
    test('解析奖品、中奖名单与许愿人次', () {
      final detail = LotteryDetail.tryParse(<String, dynamic>{
        'lotteryID': 12,
        'postID': 100,
        'mode': 'wish',
        'status': 'active',
        'drawAt': '2026-12-20 12:00:00',
        'participantCount': 3,
        'participated': true,
        'prizes': [
          {'prizeID': 1, 'name': '书签', 'quantity': 2, 'wishKeyword': '许愿', 'participantCount': 4, 'participated': true},
          {'prizeID': 2, 'name': '笔记本', 'quantity': 1, 'wishKeyword': '学习', 'participantCount': 2},
        ],
        'winners': [
          {'userID': 1, 'userName': '甲', 'prizeID': 1, 'prizeName': '书签'},
        ],
      });
      expect(detail, isNotNull);
      expect(detail!.isWish, isTrue);
      expect(detail.isActive, isTrue);
      expect(detail.totalParticipants, 6);
      expect(detail.prizes.length, 2);
      expect(detail.prizes.first.participated, isTrue);
      expect(detail.winners.first.userName, '甲');
      expect(detail.drawAtDate, DateTime(2026, 12, 20, 12));

      expect(LotteryDetail.tryParse(<String, dynamic>{'isLottery': false}), isNull);
    });
  });

  group('Badge / UserSearch 解析', () {
    test('MyBadges 解析并过滤主页展示范围', () {
      final badges = MyBadges.tryParse(<String, dynamic>{
        'wornBadgeId': 2,
        'profileBadgeIds': [2],
        'badges': [
          {'badgeID': 1, 'name': '一周年', 'imageURL': 'https://a.com/1.png'},
          {'badgeID': 2, 'name': '二周年', 'imageURL': 'https://a.com/2.png'},
        ],
      });
      expect(badges, isNotNull);
      expect(badges!.wornBadge?.name, '二周年');
      expect(badges.displayedBadges.map((b) => b.badgeID), [2]);

      final publicBadges = MyBadges.tryParse(<String, dynamic>{
        'wornBadgeId': 0,
        'profileBadgeIds': null,
        'badges': [
          {'badgeID': 3, 'name': '三周年', 'imageURL': 'https://a.com/3.png'},
        ],
      });
      expect(publicBadges!.displayedBadges.length, 1);
    });

    test('UserSearchUser 解析匹配原因与帖子卡片', () {
      final user = UserSearchUser.fromDynamic(<String, dynamic>{
        'userID': 7,
        'name': '小秋',
        'avatarURL': 'https://a.com/a.jpg',
        'score': 1234,
        'postCount': 3,
        'receivedLikeNum': 9,
        'matchType': 'semantic',
        'relevance': 0.86,
        'posts': [
          {
            'postID': 11,
            'title': '帖子',
            'partition': '学习交流',
            'photos': 'https://a.com/p.jpg|https://a.com/q.jpg',
            'browseNum': 20,
          },
        ],
      });
      expect(user.userID, 7);
      expect(user.reasonText, '资料相关度 86%');
      expect(user.posts.single.coverUrl, 'https://a.com/p.jpg');
    });

    test('WornBadge 解析过滤非法地址', () {
      expect(
        WornBadge.tryParse({'userID': 1, 'badgeID': 2, 'name': 'x', 'imageURL': 'badge.png'}),
        isNull,
      );
      final ok = WornBadge.tryParse({
        'userID': 1,
        'badgeID': 2,
        'name': 'x',
        'imageURL': 'https://a.com/x.png',
      });
      expect(ok?.badgeID, 2);
    });
  });

  group('MentionService', () {
    test('parseMentionTokens 支持含空格昵称与标点剥离', () {
      final tokens = parseMentionTokens('你好 @Donald J. Trump 你好，看看 @小秋!');
      expect(tokens, contains('Donald J. Trump'));
      expect(tokens, contains('小秋'));
      expect(tokens, contains('小秋!'));
    });

    test('applyMentionLinks 只替换已知昵称并跳过代码块', () {
      final service = MentionService();
      service.clear();
      service.prime('小秋', 42);
      expect(
        service.applyMentionLinks('你好 @小秋 和 @路人'),
        '你好 [@小秋](sse-mention://42) 和 @路人',
      );
      expect(
        service.applyMentionLinks('`@小秋` 代码'),
        '`@小秋` 代码',
      );
      expect(
        service.applyMentionLinks('```\n@小秋\n```\n@小秋'),
        '```\n@小秋\n```\n[@小秋](sse-mention://42)',
      );
      service.clear();
    });
  });
}
