import 'package:sse_market_x/core/theme/theme_spec.dart';

/// 全站皮肤定义（对齐 web `src/skins/types.ts`）。
class SkinDefinition {
  final String id;
  final String name;
  final String description;
  final String splashMobile;
  final String splashDesktop;
  final String backgroundMobile;
  final String backgroundDesktop;
  final List<SkinSticker> stickers;

  const SkinDefinition({
    required this.id,
    required this.name,
    required this.description,
    required this.splashMobile,
    required this.splashDesktop,
    required this.backgroundMobile,
    required this.backgroundDesktop,
    this.stickers = const <SkinSticker>[],
  });
}

class SkinSticker {
  final String id;
  final String file;
  final String label;
  final String note;

  const SkinSticker({
    required this.id,
    required this.file,
    required this.label,
    this.note = '',
  });
}

const String skinAssetRoot = 'assets/skins';

const SkinDefinition programmersDay2026 = SkinDefinition(
  id: 'programmers-day-2026',
  name: '2026 程序员节',
  description: '致敬每一位用代码创造更好世界的你',
  splashMobile: '$skinAssetRoot/programmers-day-2026/splash-mobile.webp',
  splashDesktop: '$skinAssetRoot/programmers-day-2026/splash-desktop.webp',
  backgroundMobile: '$skinAssetRoot/programmers-day-2026/bg-mobile.webp',
  backgroundDesktop: '$skinAssetRoot/programmers-day-2026/bg-desktop.webp',
  stickers: <SkinSticker>[
    SkinSticker(
        id: 'grumpy',
        file: 'stickers/01.webp',
        label: '气鼓鼓',
        note: 'Bug 怎么又回来了'),
    SkinSticker(
        id: 'surrender',
        file: 'stickers/02.webp',
        label: '举手投降',
        note: '这需求做不了'),
    SkinSticker(
        id: 'shock', file: 'stickers/03.webp', label: '震惊', note: '产品经理又改需求了'),
    SkinSticker(
        id: 'fired-up', file: 'stickers/04.webp', label: '握拳', note: '今天必须上线'),
    SkinSticker(
        id: 'giggle', file: 'stickers/05.webp', label: '偷笑', note: '代码一次跑通'),
    SkinSticker(
        id: 'cpu-burn', file: 'stickers/06.webp', label: '混乱', note: 'CPU 已烧'),
    SkinSticker(
        id: 'selfie',
        file: 'stickers/07.webp',
        label: '自拍',
        note: '记录第 100 次提交'),
    SkinSticker(
        id: 'heart', file: 'stickers/08.webp', label: '比心', note: '谢谢你的 Star'),
    SkinSticker(
        id: 'why', file: 'stickers/09.webp', label: '疑惑', note: '为什么本地能跑'),
    SkinSticker(
        id: 'sleepy', file: 'stickers/10.webp', label: '困倦', note: '再改一行就睡'),
    SkinSticker(
        id: 'lgtm', file: 'stickers/11.webp', label: '点赞', note: 'LGTM'),
    SkinSticker(id: 'yay', file: 'stickers/12.webp', label: '欢呼', note: '下班！'),
  ],
);

const List<SkinDefinition> skinList = <SkinDefinition>[programmersDay2026];

SkinDefinition? getSkin(String? id) {
  if (id == null || id.isEmpty) return null;
  for (final skin in skinList) {
    if (skin.id == id) return skin;
  }
  return null;
}

bool isSkinId(String id) => getSkin(id) != null;

/// 皮肤接口返回的活动时间窗。
class ThemeEvent {
  final String themeId;
  final String name;
  final bool active;
  final String startsAt;
  final String endsAt;
  final String serverTime;

  const ThemeEvent({
    required this.themeId,
    required this.name,
    required this.active,
    required this.startsAt,
    required this.endsAt,
    this.serverTime = '',
  });

  factory ThemeEvent.fromDynamic(dynamic raw) {
    if (raw is! Map) {
      return const ThemeEvent(
        themeId: '',
        name: '',
        active: false,
        startsAt: '',
        endsAt: '',
      );
    }
    return ThemeEvent(
      themeId: raw['themeId']?.toString() ?? '',
      name: raw['name']?.toString() ?? '',
      active: raw['active'] == true,
      startsAt: raw['startsAt']?.toString() ?? '',
      endsAt: raw['endsAt']?.toString() ?? '',
      serverTime: raw['serverTime']?.toString() ?? '',
    );
  }
}

class ThemeSettings {
  final String themeMode; // auto | default | <skinID>
  final bool splashEnabled;
  final bool backgroundEnabled;
  final String backgroundSource; // default | custom
  final String customBackgroundUrl;

  /// 当前选中的用户自定义皮肤 ID（皮肤库中）；0 = 不覆盖。
  final int customSkinId;

  /// 帖子卡片不透明度 0-100；仅在全站背景开启时生效，默认 70。
  final int postCardOpacity;

  /// 首页信息流风格（极简 / 小红书）。
  final HomeStyle homeStyle;

  const ThemeSettings({
    this.themeMode = 'auto',
    this.splashEnabled = true,
    this.backgroundEnabled = true,
    this.backgroundSource = 'default',
    this.customBackgroundUrl = '',
    this.customSkinId = 0,
    this.postCardOpacity = 70,
    this.homeStyle = HomeStyle.minimal,
  });

  ThemeSettings copyWith({
    String? themeMode,
    bool? splashEnabled,
    bool? backgroundEnabled,
    String? backgroundSource,
    String? customBackgroundUrl,
    int? customSkinId,
    int? postCardOpacity,
    HomeStyle? homeStyle,
  }) {
    return ThemeSettings(
      themeMode: themeMode ?? this.themeMode,
      splashEnabled: splashEnabled ?? this.splashEnabled,
      backgroundEnabled: backgroundEnabled ?? this.backgroundEnabled,
      backgroundSource: backgroundSource ?? this.backgroundSource,
      customBackgroundUrl: customBackgroundUrl ?? this.customBackgroundUrl,
      customSkinId: customSkinId ?? this.customSkinId,
      postCardOpacity: postCardOpacity ?? this.postCardOpacity,
      homeStyle: homeStyle ?? this.homeStyle,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'themeMode': themeMode,
        'splashEnabled': splashEnabled,
        'backgroundEnabled': backgroundEnabled,
        'backgroundSource': backgroundSource,
        'customBackgroundUrl': customBackgroundUrl,
        'customSkinId': customSkinId,
        'postCardOpacity': postCardOpacity,
        'homeStyle': homeStyle.wire,
      };

  static int _clampOpacity(dynamic raw) {
    final n = raw is num
        ? raw.toInt()
        : (int.tryParse(raw?.toString() ?? '') ?? 70);
    return n.clamp(30, 100);
  }

  factory ThemeSettings.fromDynamic(dynamic raw) {
    if (raw is! Map) return const ThemeSettings();
    final source = raw['backgroundSource']?.toString() ?? 'default';
    final rawCustomSkinId = raw['customSkinId'];
    final customSkinId = rawCustomSkinId is num
        ? rawCustomSkinId.toInt()
        : (int.tryParse(rawCustomSkinId?.toString() ?? '') ?? 0);
    return ThemeSettings(
      themeMode: raw['themeMode']?.toString() ?? 'auto',
      splashEnabled:
          raw['splashEnabled'] is bool ? raw['splashEnabled'] as bool : true,
      backgroundEnabled: raw['backgroundEnabled'] is bool
          ? raw['backgroundEnabled'] as bool
          : true,
      backgroundSource: source == 'custom' ? 'custom' : 'default',
      customBackgroundUrl: raw['customBackgroundUrl']?.toString() ?? '',
      customSkinId: customSkinId < 0 ? 0 : customSkinId,
      postCardOpacity: _clampOpacity(raw['postCardOpacity']),
      homeStyle: HomeStyle.fromWire(raw['homeStyle']?.toString()),
    );
  }
}

bool _isHttpUrl(String value) {
  final url = value.trim();
  return RegExp(r'^https?://', caseSensitive: false).hasMatch(url);
}

/// 用户自定义皮肤/主题（皮肤库条目，对齐 web `src/api/skin/userSkin.ts`）。
///
/// 桌面/手机两张图是主题背景；[spec] 是主题的样式配置（风格、配色、卡片圆角）。
class UserSkin {
  final int skinID;
  final String name;
  final String description;
  final String desktopUrl;
  final String mobileUrl;
  final bool isPublic;
  final int ownerID;
  final String ownerName;
  final bool isOwner;
  final bool inLibrary;
  final String shareToken;
  final String createdAt;
  final ThemeSpec spec;

  /// 热度：有多少用户把它加进了主题库。
  final int addedCount;

  const UserSkin({
    required this.skinID,
    this.name = '',
    this.description = '',
    this.desktopUrl = '',
    this.mobileUrl = '',
    this.isPublic = false,
    this.ownerID = 0,
    this.ownerName = '',
    this.isOwner = false,
    this.inLibrary = false,
    this.shareToken = '',
    this.createdAt = '',
    this.spec = ThemeSpec.defaults,
    this.addedCount = 0,
  });

  ActiveCustomSkin toActive() => ActiveCustomSkin(
        skinID: skinID,
        name: name,
        desktopUrl: desktopUrl,
        mobileUrl: mobileUrl,
        ownerName: ownerName,
        spec: spec,
      );

  static UserSkin? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    int numOf(String key) {
      final v = map[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    String strOf(String key) => map[key] is String ? map[key] as String : '';
    final skinID = numOf('skinID');
    final desktopUrl = strOf('desktopUrl').trim();
    final mobileUrl = strOf('mobileUrl').trim();
    if (skinID <= 0 || !_isHttpUrl(desktopUrl) || !_isHttpUrl(mobileUrl)) {
      return null;
    }
    return UserSkin(
      skinID: skinID,
      name: strOf('name'),
      description: strOf('description'),
      desktopUrl: desktopUrl,
      mobileUrl: mobileUrl,
      isPublic: map['isPublic'] == true,
      ownerID: numOf('ownerID'),
      ownerName: strOf('ownerName'),
      isOwner: map['isOwner'] == true,
      inLibrary: map['inLibrary'] == true,
      shareToken: strOf('shareToken'),
      createdAt: strOf('createdAt'),
      spec: ThemeSpec.fromJson(map['spec']),
      addedCount: numOf('addedCount'),
    );
  }
}

/// 服务端解析好的当前自定义皮肤（桌面/手机双图 + 主题配置）。
class ActiveCustomSkin {
  final int skinID;
  final String name;
  final String desktopUrl;
  final String mobileUrl;
  final String ownerName;
  final ThemeSpec spec;

  const ActiveCustomSkin({
    required this.skinID,
    this.name = '',
    this.desktopUrl = '',
    this.mobileUrl = '',
    this.ownerName = '',
    this.spec = ThemeSpec.defaults,
  });

  static ActiveCustomSkin? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    int numOf(String key) {
      final v = map[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    String strOf(String key) => map[key] is String ? map[key] as String : '';
    final skinID = numOf('skinID');
    final desktopUrl = strOf('desktopUrl').trim();
    final mobileUrl = strOf('mobileUrl').trim();
    if (skinID <= 0 || !_isHttpUrl(desktopUrl) || !_isHttpUrl(mobileUrl)) {
      return null;
    }
    return ActiveCustomSkin(
      skinID: skinID,
      name: strOf('name'),
      desktopUrl: desktopUrl,
      mobileUrl: mobileUrl,
      ownerName: strOf('ownerName'),
      spec: ThemeSpec.fromJson(map['spec']),
    );
  }
}
