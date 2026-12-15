/// 勋章系统数据模型（对齐 web `src/api/badge/badge.ts` 与后端 domain）。
class BadgeModel {
  final int badgeID;
  final String code;
  final String name;
  final String description;
  final String imageURL;
  final String category;
  final String awardedAt;

  const BadgeModel({
    this.badgeID = 0,
    this.code = '',
    this.name = '',
    this.description = '',
    this.imageURL = '',
    this.category = '',
    this.awardedAt = '',
  });

  static BadgeModel? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    int numOf(String key) {
      final v = map[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    final badgeID = numOf('badgeID');
    final imageURL =
        map['imageURL'] is String ? (map['imageURL'] as String).trim() : '';
    if (badgeID <= 0 || !RegExp(r'^https?://', caseSensitive: false).hasMatch(imageURL)) {
      return null;
    }
    String strOf(String key) => map[key] is String ? map[key] as String : '';
    return BadgeModel(
      badgeID: badgeID,
      code: strOf('code'),
      name: strOf('name'),
      description: strOf('description'),
      imageURL: imageURL,
      category: strOf('category'),
      awardedAt: strOf('awardedAt'),
    );
  }
}

/// 我的/某用户的勋章集合与展示偏好。
class MyBadges {
  final List<BadgeModel> badges;

  /// 对外（帖子/评论昵称旁）挂载的勋章；0 = 不挂。
  final int wornBadgeId;

  /// 主页展示范围：null = 默认全部展示；[] = 明确不展示。
  final List<int>? profileBadgeIds;

  const MyBadges({
    this.badges = const <BadgeModel>[],
    this.wornBadgeId = 0,
    this.profileBadgeIds,
  });

  BadgeModel? get wornBadge {
    if (wornBadgeId <= 0) return null;
    for (final b in badges) {
      if (b.badgeID == wornBadgeId) return b;
    }
    return null;
  }

  /// 主页实际展示的勋章（本人也按自己的选择过滤，所见即所得）。
  List<BadgeModel> get displayedBadges {
    final selected = profileBadgeIds;
    if (selected == null) return badges;
    final keep = selected.toSet();
    return badges.where((b) => keep.contains(b.badgeID)).toList();
  }

  static MyBadges? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    int numOf(String key) {
      final v = map[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    final rawBadges = map['badges'];
    final badges = <BadgeModel>[];
    if (rawBadges is List) {
      for (final item in rawBadges) {
        final b = BadgeModel.tryParse(item);
        if (b != null) badges.add(b);
      }
    }
    List<int>? profileIds;
    final rawIds = map['profileBadgeIds'];
    if (rawIds is List) {
      final ids = <int>[];
      for (final v in rawIds) {
        final id = v is int ? v : (v is num ? v.toInt() : int.tryParse(v.toString()) ?? 0);
        if (id > 0 && !ids.contains(id)) ids.add(id);
      }
      profileIds = ids;
    }
    return MyBadges(
      badges: badges,
      wornBadgeId: numOf('wornBadgeId'),
      profileBadgeIds: profileIds,
    );
  }
}

/// 批量查询返回的对外挂载勋章。
class WornBadge {
  final int userID;
  final int badgeID;
  final String name;
  final String imageURL;

  const WornBadge({
    required this.userID,
    required this.badgeID,
    required this.name,
    required this.imageURL,
  });

  static WornBadge? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    int numOf(String key) {
      final v = map[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    final userID = numOf('userID');
    final badgeID = numOf('badgeID');
    final imageURL =
        map['imageURL'] is String ? (map['imageURL'] as String).trim() : '';
    if (userID <= 0 ||
        badgeID <= 0 ||
        !RegExp(r'^https?://', caseSensitive: false).hasMatch(imageURL)) {
      return null;
    }
    return WornBadge(
      userID: userID,
      badgeID: badgeID,
      name: map['name'] is String ? map['name'] as String : '',
      imageURL: imageURL,
    );
  }
}
