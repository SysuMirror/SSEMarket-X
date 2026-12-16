import 'dart:ui' show Color;

import 'package:sse_market_x/core/theme/theme_spec.dart';

/// 主题编辑器内置的配色预设：每套包含完整的亮/暗两套配色。
///
/// 「默认」预设的调色板为空，表示沿用应用默认色。
class ThemePalettePreset {
  final String id;
  final String name;
  final ThemePalette light;
  final ThemePalette dark;

  const ThemePalettePreset({
    required this.id,
    required this.name,
    this.light = ThemePalette.empty,
    this.dark = ThemePalette.empty,
  });

  bool get isEmpty => light.isEmpty && dark.isEmpty;

  /// 生成主题配置；[primaryOverride] 只覆盖亮/暗两套的主色。
  ThemeSpec toSpec({
    HomeStyle style = HomeStyle.minimal,
    double cardRadius = ThemeSpec.defaultCardRadius,
    Color? primaryOverride,
  }) {
    return ThemeSpec(
      style: style,
      light: primaryOverride == null
          ? light
          : light.copyWith(primary: primaryOverride),
      dark: primaryOverride == null ? dark : dark.copyWith(primary: primaryOverride),
      cardRadius: cardRadius,
    );
  }
}

const List<ThemePalettePreset> themePalettePresets = <ThemePalettePreset>[
  ThemePalettePreset(id: 'default', name: '默认'),
  ThemePalettePreset(
    id: 'sea-salt',
    name: '海盐蓝',
    light: ThemePalette(
      primary: Color(0xFF2B7FD9),
      background: Color(0xFFF3F7FB),
      surface: Color(0xFFFFFFFF),
      textPrimary: Color(0xFF1B2A3A),
      textSecondary: Color(0xFF4A5B6E),
      textTertiary: Color(0xFF8FA0B3),
      divider: Color(0xFFDCE6F0),
    ),
    dark: ThemePalette(
      primary: Color(0xFF6FB3F2),
      background: Color(0xFF0D1824),
      surface: Color(0xFF152435),
      textPrimary: Color(0xFFE3EEF9),
      textSecondary: Color(0xFFB7C8D9),
      textTertiary: Color(0xFF6E8296),
      divider: Color(0xFF253A4F),
    ),
  ),
  ThemePalettePreset(
    id: 'forest',
    name: '森林绿',
    light: ThemePalette(
      primary: Color(0xFF2E8B57),
      background: Color(0xFFF2F7F2),
      surface: Color(0xFFFFFFFF),
      textPrimary: Color(0xFF1D2B22),
      textSecondary: Color(0xFF44584B),
      textTertiary: Color(0xFF8FA395),
      divider: Color(0xFFDCE8DD),
    ),
    dark: ThemePalette(
      primary: Color(0xFF5FC28B),
      background: Color(0xFF0C1712),
      surface: Color(0xFF14231B),
      textPrimary: Color(0xFFE1EFE6),
      textSecondary: Color(0xFFB5CABB),
      textTertiary: Color(0xFF6C8576),
      divider: Color(0xFF23382C),
    ),
  ),
  ThemePalettePreset(
    id: 'sakura',
    name: '樱花粉',
    light: ThemePalette(
      primary: Color(0xFFE0648E),
      background: Color(0xFFFBF4F6),
      surface: Color(0xFFFFFFFF),
      textPrimary: Color(0xFF33232A),
      textSecondary: Color(0xFF6B5560),
      textTertiary: Color(0xFFA8909B),
      divider: Color(0xFFF0DFE5),
    ),
    dark: ThemePalette(
      primary: Color(0xFFF08FB2),
      background: Color(0xFF1A1014),
      surface: Color(0xFF271A20),
      textPrimary: Color(0xFFF7E9EE),
      textSecondary: Color(0xFFD4BCC6),
      textTertiary: Color(0xFF967A86),
      divider: Color(0xFF3E2A33),
    ),
  ),
  ThemePalettePreset(
    id: 'twilight',
    name: '暮光紫',
    light: ThemePalette(
      primary: Color(0xFF7C5CD6),
      background: Color(0xFFF5F3FB),
      surface: Color(0xFFFFFFFF),
      textPrimary: Color(0xFF241F36),
      textSecondary: Color(0xFF544D6E),
      textTertiary: Color(0xFF9891B0),
      divider: Color(0xFFE4DFF2),
    ),
    dark: ThemePalette(
      primary: Color(0xFFA58BF2),
      background: Color(0xFF120E1F),
      surface: Color(0xFF1D1730),
      textPrimary: Color(0xFFECE7FA),
      textSecondary: Color(0xFFC3BBDD),
      textTertiary: Color(0xFF7D7499),
      divider: Color(0xFF332B4D),
    ),
  ),
];

/// 主题编辑器中可选的「自定义主色」色板。
const List<Color> themePrimarySwatches = <Color>[
  Color(0xFF007DFF),
  Color(0xFF2B7FD9),
  Color(0xFF2E8B57),
  Color(0xFFE0648E),
  Color(0xFF7C5CD6),
  Color(0xFFFF8A3D),
  Color(0xFF00A6A6),
  Color(0xFFE53935),
];

bool _sameExceptPrimary(ThemePalette a, ThemePalette b) =>
    a.background == b.background &&
    a.surface == b.surface &&
    a.textPrimary == b.textPrimary &&
    a.textSecondary == b.textSecondary &&
    a.textTertiary == b.textTertiary &&
    a.divider == b.divider;

/// 找出与给定亮/暗配色匹配的预设（忽略主色，允许自定义主色覆盖）。
ThemePalettePreset? findMatchingPreset(ThemePalette light, ThemePalette dark) {
  for (final preset in themePalettePresets) {
    if (_sameExceptPrimary(preset.light, light) &&
        _sameExceptPrimary(preset.dark, dark)) {
      return preset;
    }
  }
  return null;
}

/// 按 id 获取预设，找不到时回退「默认」。
ThemePalettePreset presetById(String? id) {
  for (final preset in themePalettePresets) {
    if (preset.id == id) return preset;
  }
  return themePalettePresets.first;
}
