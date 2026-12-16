/// 浏览列表里的热门评论预览（对应后端 `hotComment` 字段）。
class HotCommentModel {
  final int id;
  final int userId;
  final String userName;
  final String userAvatar;
  final String userIdentity;
  final String userTitle;
  final int userScore;
  final String content;
  final int likeNum;
  final String createdAt;

  const HotCommentModel({
    this.id = 0,
    this.userId = 0,
    this.userName = '',
    this.userAvatar = '',
    this.userIdentity = '',
    this.userTitle = '',
    this.userScore = 0,
    this.content = '',
    this.likeNum = 0,
    this.createdAt = '',
  });

  factory HotCommentModel.fromDynamic(dynamic raw) {
    if (raw is! Map) return const HotCommentModel();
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

    return HotCommentModel(
      id: readInt('id'),
      userId: readInt('userID'),
      userName: readStr('userName'),
      userAvatar: readStr('userAvatar'),
      userIdentity: readStr('userIdentity'),
      userTitle: readStr('userTitle'),
      userScore: readInt('userScore'),
      content: readStr('content'),
      likeNum: readInt('likeNum'),
      createdAt: readStr('createdAt'),
    );
  }
}

class PostModel {
  final int id;
  final int authorId;
  final String title;
  final String content;
  final String partition;
  final String authorName;
  final String authorAvatar;
  final String authorPhone;
  final String createdAt;
  final int likeCount;
  final int commentCount;
  final int saveCount;
  final int viewCount;
  final int userScore;
  final String userIdentity;
  final String userTitle; // 作者自定义称号（满级展示）
  final bool isAnonymous; // 是否匿名帖
  final bool isLiked;
  final bool isSaved;
  final double rating;
  final List<int> stars;
  final int userRating;
  final int heat; // 热度值，用于热榜排名
  final int coinCount; // 内容收到的币数
  final int myCoins; // 我投在这个内容上的币数（0-2）
  final HotCommentModel? hotComment; // 热门评论预览（列表接口返回）
  final bool isPrivate; // 仅自己可见
  final bool isPinned; // 当前是否置顶态
  final bool isOwner; // 当前登录用户是否作者
  final bool isLottery; // 是否抽奖帖
  final String photos; // 帖子配图字段：url1|url2

  const PostModel({
    required this.id,
    this.authorId = 0,
    required this.title,
    required this.content,
    required this.partition,
    required this.authorName,
    required this.authorAvatar,
    required this.authorPhone,
    required this.createdAt,
    required this.likeCount,
    required this.commentCount,
    required this.saveCount,
    required this.viewCount,
    required this.userScore,
    required this.userIdentity,
    this.userTitle = '',
    this.isAnonymous = false,
    this.isLiked = false,
    this.isSaved = false,
    this.rating = 0.0,
    this.stars = const [],
    this.userRating = 0,
    this.heat = 0,
    this.coinCount = 0,
    this.myCoins = 0,
    this.hotComment,
    this.isPrivate = false,
    this.isPinned = false,
    this.isOwner = false,
    this.isLottery = false,
    this.photos = '',
  });

  PostModel copyWithPrivacy(bool isPrivate) {
    return PostModel(
      id: id,
      authorId: authorId,
      title: title,
      content: content,
      partition: partition,
      authorName: authorName,
      authorAvatar: authorAvatar,
      authorPhone: authorPhone,
      createdAt: createdAt,
      likeCount: likeCount,
      commentCount: commentCount,
      saveCount: saveCount,
      viewCount: viewCount,
      userScore: userScore,
      userIdentity: userIdentity,
      userTitle: userTitle,
      isAnonymous: isAnonymous,
      isLiked: isLiked,
      isSaved: isSaved,
      rating: rating,
      stars: stars,
      userRating: userRating,
      heat: heat,
      coinCount: coinCount,
      myCoins: myCoins,
      hotComment: hotComment,
      isPrivate: isPrivate,
      isPinned: isPinned,
      isOwner: isOwner,
      isLottery: isLottery,
      photos: photos,
    );
  }

  PostModel copyWithPinned(bool isPinned) {
    return PostModel(
      id: id,
      authorId: authorId,
      title: title,
      content: content,
      partition: partition,
      authorName: authorName,
      authorAvatar: authorAvatar,
      authorPhone: authorPhone,
      createdAt: createdAt,
      likeCount: likeCount,
      commentCount: commentCount,
      saveCount: saveCount,
      viewCount: viewCount,
      userScore: userScore,
      userIdentity: userIdentity,
      userTitle: userTitle,
      isAnonymous: isAnonymous,
      isLiked: isLiked,
      isSaved: isSaved,
      rating: rating,
      stars: stars,
      userRating: userRating,
      heat: heat,
      coinCount: coinCount,
      myCoins: myCoins,
      hotComment: hotComment,
      isPrivate: isPrivate,
      isPinned: isPinned,
      isOwner: isOwner,
      isLottery: isLottery,
      photos: photos,
    );
  }

  /// 复制并修改点赞状态
  PostModel copyWithLike({required bool isLiked, required int likeCount}) {
    return PostModel(
      id: id,
      authorId: authorId,
      title: title,
      content: content,
      partition: partition,
      authorName: authorName,
      authorAvatar: authorAvatar,
      authorPhone: authorPhone,
      createdAt: createdAt,
      likeCount: likeCount,
      commentCount: commentCount,
      saveCount: saveCount,
      viewCount: viewCount,
      userScore: userScore,
      userIdentity: userIdentity,
      userTitle: userTitle,
      isAnonymous: isAnonymous,
      isLiked: isLiked,
      isSaved: isSaved,
      rating: rating,
      stars: stars,
      userRating: userRating,
      heat: heat,
      coinCount: coinCount,
      myCoins: myCoins,
      hotComment: hotComment,
      isPrivate: isPrivate,
      isPinned: isPinned,
      isOwner: isOwner,
      isLottery: isLottery,
      photos: photos,
    );
  }

  factory PostModel.empty() {
    return const PostModel(
      id: 0,
      title: '',
      content: '',
      partition: '',
      authorName: '',
      authorAvatar: '',
      authorPhone: '',
      createdAt: '',
      likeCount: 0,
      commentCount: 0,
      saveCount: 0,
      viewCount: 0,
      userScore: 0,
      userIdentity: '',
      isLiked: false,
      isSaved: false,
      rating: 0.0,
      stars: [],
      userRating: 0,
      heat: 0,
      coinCount: 0,
      myCoins: 0,
    );
  }

  /// 转换为 JSON Map
  Map<String, dynamic> toJson() {
    return {
      'PostID': id,
      'UserID': authorId,
      'Title': title,
      'Content': content,
      'Partition': partition,
      'UserName': authorName,
      'UserAvatar': authorAvatar,
      'UserTelephone': authorPhone,
      'PostTime': createdAt,
      'LikeNum': likeCount,
      'CommentNum': commentCount,
      'SaveNum': saveCount,
      'Browse': viewCount,
      'UserScore': userScore,
      'UserIdentity': userIdentity,
      'UserTitle': userTitle,
      'IsAnonymous': isAnonymous,
      'IsLiked': isLiked,
      'IsSaved': isSaved,
      'Rating': rating,
      'Stars': stars,
      'UserRating': userRating,
      'Heat': heat,
      'Coin': coinCount,
      'MyCoins': myCoins,
      'Photos': photos,
    };
  }

  factory PostModel.fromDynamic(dynamic raw) {
    if (raw is! Map) {
      return PostModel.empty();
    }
    final map = raw.cast<String, dynamic>();

    int _readInt(List<String> keys) {
      for (final key in keys) {
        final v = map[key];
        if (v is int) return v;
        if (v is num) return v.toInt();
        if (v is String) {
          final parsed = int.tryParse(v);
          if (parsed != null) return parsed;
        }
      }
      return 0;
    }

    String _readString(List<String> keys) {
      for (final key in keys) {
        final v = map[key];
        if (v is String) return v;
      }
      return '';
    }

    bool _readBool(List<String> keys) {
      for (final key in keys) {
        final v = map[key];
        if (v is bool) return v;
        if (v is int) return v != 0;
        if (v is String) return v.toLowerCase() == 'true' || v == '1';
      }
      return false;
    }

    List<int> _readListInt(List<String> keys) {
      for (final key in keys) {
        final v = map[key];
        if (v is List) {
          return v.map((e) {
            if (e is int) return e;
            if (e is num) return e.toInt();
            if (e is String) return int.tryParse(e) ?? 0;
            return 0;
          }).toList();
        }
      }
      return [];
    }

    double _readDouble(List<String> keys) {
      for (final key in keys) {
        final v = map[key];
        if (v is double) return v;
        if (v is num) return v.toDouble();
        if (v is String) return double.tryParse(v) ?? 0.0;
      }
      return 0.0;
    }

    return PostModel(
      id: _readInt(['PostID', 'postID', 'id', 'ratingPostID', 'RatingPostID']),
      authorId: _readInt(['UserID', 'userID', 'userId', 'UserId']),
      title: _readString(['Title', 'title']),
      content: _readString(['Content', 'content']),
      partition: _readString(
          ['Partition', 'partition', 'CategoryName', 'categoryName']),
      authorName: _readString(['UserName', 'userName', 'Name']),
      authorAvatar: _readString([
        'UserAvatar',
        'userAvatar',
        'Avatar',
        'avatar',
        'AvatarURL',
        'avatarURL'
      ]),
      authorPhone:
          _readString(['UserTelephone', 'userTelephone', 'Phone', 'phone']),
      createdAt: _readString(
          ['PostTime', 'postTime', 'CreatedAt', 'createdAt', 'CreateTime']),
      likeCount:
          _readInt(['LikeNum', 'likeNum', 'LikeCount', 'likeCount', 'Like']),
      commentCount: _readInt([
        'CommentNum',
        'commentNum',
        'CommentCount',
        'commentCount',
        'Comment'
      ]),
      saveCount: _readInt(['SaveNum', 'saveNum', 'SaveCount', 'saveCount']),
      viewCount: _readInt(['Browse', 'browse', 'ViewNum', 'viewNum']),
      userScore: _readInt(['UserScore', 'userScore', 'Score']),
      userIdentity: _readString(['UserIdentity', 'userIdentity', 'Identity']),
      userTitle: _readString(['UserTitle', 'userTitle']),
      isAnonymous: _readBool(['IsAnonymous', 'isAnonymous']),
      isLiked: _readBool(['IsLiked', 'isLiked']),
      isSaved: _readBool(['IsSaved', 'isSaved']),
      rating:
          _readDouble(['Rating', 'rating', 'AverageRating', 'averageRating']),
      stars: _readListInt(['Stars', 'stars']),
      userRating:
          _readInt(['UserRating', 'userRating', 'UserStar', 'userStar']),
      heat: _readInt(['Heat', 'heat']),
      coinCount: _readInt(['Coin', 'coin', 'CoinNum', 'coinNum']),
      myCoins: _readInt(['MyCoins', 'myCoins']),
      hotComment: _readHotComment(map),
      isPrivate: _readBool(['IsPrivate', 'isPrivate']),
      isPinned: _readBool(['isPinned', 'IsPinned']),
      isOwner: _readBool(['isOwner', 'IsOwner']),
      isLottery: _readBool(['IsLottery', 'isLottery']),
      photos: _readString(['Photos', 'photos']),
    );
  }

  static HotCommentModel? _readHotComment(Map<String, dynamic> map) {
    final dynamic raw = map['hotComment'] ?? map['HotComment'];
    if (raw is! Map) return null;
    final hc = HotCommentModel.fromDynamic(raw);
    return hc.content.isNotEmpty ? hc : null;
  }
}
