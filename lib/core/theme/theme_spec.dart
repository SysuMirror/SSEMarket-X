import 'package:flutter/material.dart';

/// 首页信息流风格。
enum HomeStyle {
  minimal('minimal', '极简'),
  redbook('redbook', '小红书');

  const HomeStyle(this.wire, this.label);

  /// 与后端约定的取值。
  final String wire;

  /// 展示名。
  final String label;

  static HomeStyle fromWire(String? raw) =>
      raw == 'redbook' ? HomeStyle.redbook : HomeStyle.minimal;
}

/// 主题在某个明暗模式下的配色；未设置的项沿用应用默认色。
class ThemePalette {
  final Color? primary;
  final Color? background;
  final Color? surface;
  final Color? textPrimary;
  final Color? textSecondary;
  final Color? textTertiary;
  final Color? divider;

  const ThemePalette({
    this.primary,
    this.background,
    this.surface,
    this.textPrimary,
    this.textSecondary,
    this.textTertiary,
    this.divider,
  });

  static const ThemePalette empty = ThemePalette();

  bool get isEmpty =>
      primary == null &&
      background == null &&
      surface == null &&
      textPrimary == null &&
      textSecondary == null &&
      textTertiary == null &&
      divider == null;

  bool get isNotEmpty => !isEmpty;

  ThemePalette copyWith({
    Color? primary,
    Color? background,
    Color? surface,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? divider,
  }) {
    return ThemePalette(
      primary: primary ?? this.primary,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      divider: divider ?? this.divider,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (primary != null) 'primary': ThemeSpec.colorToHex(primary!),
      if (background != null) 'background': ThemeSpec.colorToHex(background!),
      if (surface != null) 'surface': ThemeSpec.colorToHex(surface!),
      if (textPrimary != null) 'textPrimary': ThemeSpec.colorToHex(textPrimary!),
      if (textSecondary != null)
        'textSecondary': ThemeSpec.colorToHex(textSecondary!),
      if (textTertiary != null)
        'textTertiary': ThemeSpec.colorToHex(textTertiary!),
      if (divider != null) 'divider': ThemeSpec.colorToHex(divider!),
    };
  }

  factory ThemePalette.fromJson(dynamic raw) {
    if (raw is! Map) return empty;
    Color? read(String key) => ThemeSpec.hexToColor(raw[key]);
    return ThemePalette(
      primary: read('primary'),
      background: read('background'),
      surface: read('surface'),
      textPrimary: read('textPrimary'),
      textSecondary: read('textSecondary'),
      textTertiary: read('textTertiary'),
      divider: read('divider'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThemePalette &&
      other.primary == primary &&
      other.background == background &&
      other.surface == surface &&
      other.textPrimary == textPrimary &&
      other.textSecondary == textSecondary &&
      other.textTertiary == textTertiary &&
      other.divider == divider;

  @override
  int get hashCode => Object.hash(primary, background, surface, textPrimary,
      textSecondary, textTertiary, divider);
}

/// 一套主题的样式配置（对应后端 `user_skins.spec` 的 JSON）。
///
/// 主题 = 推荐的首页信息流风格 + 亮/暗两套配色 + 卡片圆角；
/// 背景图仍由皮肤本身的桌面/手机两张图提供，背景开关与不透明度是用户级设置。
class ThemeSpec {
  final HomeStyle style;
  final ThemePalette light;
  final ThemePalette dark;
  final double cardRadius;

  const ThemeSpec({
    this.style = HomeStyle.minimal,
    this.light = ThemePalette.empty,
    this.dark = ThemePalette.empty,
    this.cardRadius = defaultCardRadius,
  });

  static const ThemeSpec defaults = ThemeSpec();

  static const double defaultCardRadius = 12;
  static const double minCardRadius = 6;
  static const double maxCardRadius = 24;

  bool get hasPalette => light.isNotEmpty || dark.isNotEmpty;

  ThemePalette paletteFor(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  /// 解析服务端下发的主题配置；缺失或非法字段回退默认值。
  factory ThemeSpec.fromJson(dynamic raw) {
    if (raw is! Map) return defaults;
    final map = raw.cast<String, dynamic>();
    final radius = map['cardRadius'];
    final r = radius is num
        ? radius.toDouble()
        : double.tryParse(radius?.toString() ?? '') ?? defaultCardRadius;
    return ThemeSpec(
      style: HomeStyle.fromWire(map['style']?.toString()),
      light: ThemePalette.fromJson(map['light']),
      dark: ThemePalette.fromJson(map['dark']),
      cardRadius: r.clamp(minCardRadius, maxCardRadius).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'version': 1,
      'style': style.wire,
      'light': light.toJson(),
      'dark': dark.toJson(),
      'cardRadius': cardRadius.round(),
    };
  }

  ThemeSpec copyWith({
    HomeStyle? style,
    ThemePalette? light,
    ThemePalette? dark,
    double? cardRadius,
  }) {
    return ThemeSpec(
      style: style ?? this.style,
      light: light ?? this.light,
      dark: dark ?? this.dark,
      cardRadius: (cardRadius ?? this.cardRadius)
          .clamp(minCardRadius, maxCardRadius)
          .toDouble(),
    );
  }

  /// 解析 `#rrggbb` 形式的颜色；非法返回 null。
  static Color? hexToColor(dynamic raw) {
    if (raw is! String) return null;
    var text = raw.trim().toLowerCase();
    if (text.startsWith('#')) text = text.substring(1);
    if (!RegExp(r'^[0-9a-f]{6}$').hasMatch(text)) return null;
    return Color(0xFF000000 | int.parse(text, radix: 16));
  }

  static String colorToHex(Color color) {
    // ignore: deprecated_member_use
    final rgb = color.value & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0')}';
  }

  @override
  bool operator ==(Object other) =>
      other is ThemeSpec &&
      other.style == style &&
      other.light == light &&
      other.dark == dark &&
      other.cardRadius == cardRadius;

  @override
  int get hashCode => Object.hash(style, light, dark, cardRadius);
}
