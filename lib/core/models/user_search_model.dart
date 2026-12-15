/// 搜索页「相关用户」卡片数据（对齐后端 domain.UserSearchResult）。
class UserSearchPostCard {
  final int postID;
  final String title;
  final String partition;
  final String photos;
  final int likeNum;
  final int browseNum;
  final String postTime;

  const UserSearchPostCard({
    this.postID = 0,
    this.title = '',
    this.partition = '',
    this.photos = '',
    this.likeNum = 0,
    this.browseNum = 0,
    this.postTime = '',
  });

  /// 帖子配图字段是 `url1|url2`，封面取第一张。
  String get coverUrl {
    for (final part in photos.split('|')) {
      final url = part.trim();
      if (url.isNotEmpty) return url;
    }
    return '';
  }

  factory UserSearchPostCard.fromDynamic(dynamic raw) {
    if (raw is! Map) return const UserSearchPostCard();
    final map = raw.cast<String, dynamic>();
    int readInt(String key) {
      final v = map[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    String readStr(String key) {
      final v = map[key];
      return v is String ? v : '';
    }

    return UserSearchPostCard(
      postID: readInt('postID'),
      title: readStr('title'),
      partition: readStr('partition'),
      photos: readStr('photos'),
      likeNum: readInt('likeNum'),
      browseNum: readInt('browseNum'),
      postTime: readStr('postTime'),
    );
  }
}

class UserSearchUser {
  final int userID;
  final String name;
  final String avatarURL;
  final String identity;
  final String intro;
  final int score;
  final String customTitle;
  final int receivedLikeNum;
  final int postCount;

  /// 用户开启了「在个人主页隐藏发帖」；为 true 时 posts 恒为空。
  final bool hidden;
  final String matchType;
  final double relevance;
  final List<UserSearchPostCard> posts;

  const UserSearchUser({
    this.userID = 0,
    this.name = '',
    this.avatarURL = '',
    this.identity = '',
    this.intro = '',
    this.score = 0,
    this.customTitle = '',
    this.receivedLikeNum = 0,
    this.postCount = 0,
    this.hidden = false,
    this.matchType = 'name',
    this.relevance = 0,
    this.posts = const <UserSearchPostCard>[],
  });

  /// 匹配原因文案：semantic 显示相关度，intro 显示简介匹配。
  String get reasonText {
    if (matchType == 'semantic') {
      return '资料相关度 ${(relevance * 100).round()}%';
    }
    if (matchType == 'intro') return '简介匹配';
    return '';
  }

  factory UserSearchUser.fromDynamic(dynamic raw) {
    if (raw is! Map) return const UserSearchUser();
    final map = raw.cast<String, dynamic>();
    int readInt(String key) {
      final v = map[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    String readStr(String key) {
      final v = map[key];
      return v is String ? v : '';
    }

    final dynamic rawPosts = map['posts'];
    final posts = rawPosts is List
        ? rawPosts
            .map((e) => UserSearchPostCard.fromDynamic(e))
            .where((p) => p.postID > 0)
            .toList()
        : const <UserSearchPostCard>[];

    final dynamic rawRelevance = map['relevance'];
    final relevance = rawRelevance is num
        ? rawRelevance.toDouble()
        : double.tryParse(rawRelevance.toString()) ?? 0;

    return UserSearchUser(
      userID: readInt('userID'),
      name: readStr('name'),
      avatarURL: readStr('avatarURL'),
      identity: readStr('identity'),
      intro: readStr('intro'),
      score: readInt('score'),
      customTitle: readStr('customTitle'),
      receivedLikeNum: readInt('receivedLikeNum'),
      postCount: readInt('postCount'),
      hidden: map['hidden'] == true,
      matchType: readStr('matchType'),
      relevance: relevance,
      posts: posts,
    );
  }
}
