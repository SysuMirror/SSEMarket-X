import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';

import 'package:sse_market_x/core/theme/theme_spec.dart';
import 'package:sse_market_x/views/theme/theme_presets.dart';

void main() {
  test('预设列表包含默认 + 4 套完整亮暗配色且 id 唯一', () {
    expect(themePalettePresets.length, 5);
    final ids = themePalettePresets.map((p) => p.id).toSet();
    expect(ids.length, themePalettePresets.length);

    final first = themePalettePresets.first;
    expect(first.isEmpty, isTrue);
    expect(first.light, ThemePalette.empty);
    expect(first.dark, ThemePalette.empty);

    for (final preset in themePalettePresets.skip(1)) {
      for (final palette in <ThemePalette>[preset.light, preset.dark]) {
        expect(palette.primary, isNotNull, reason: preset.id);
        expect(palette.background, isNotNull, reason: preset.id);
        expect(palette.surface, isNotNull, reason: preset.id);
        expect(palette.textPrimary, isNotNull, reason: preset.id);
        expect(palette.textSecondary, isNotNull, reason: preset.id);
        expect(palette.textTertiary, isNotNull, reason: preset.id);
        expect(palette.divider, isNotNull, reason: preset.id);
      }
      expect(preset.light, isNot(preset.dark), reason: preset.id);
    }
  });

  test('toSpec 输出合法 hex 颜色并能回环解析', () {
    for (final preset in themePalettePresets) {
      final spec = preset.toSpec(style: HomeStyle.redbook, cardRadius: 18);
      final json = spec.toJson();
      expect(json['style'], 'redbook');
      expect(json['cardRadius'], 18);

      final light = json['light'] as Map<String, dynamic>;
      final dark = json['dark'] as Map<String, dynamic>;
      expect(light.length, preset.light.toJson().length);
      expect(dark.length, preset.dark.toJson().length);
      for (final value in <dynamic>[...light.values, ...dark.values]) {
        expect(
          RegExp(r'^#[0-9a-f]{6}$').hasMatch(value as String),
          isTrue,
          reason: '${preset.id}: $value',
        );
      }
      expect(ThemePalette.fromJson(light), preset.light, reason: preset.id);
      expect(ThemePalette.fromJson(dark), preset.dark, reason: preset.id);
      expect(ThemeSpec.fromJson(json), spec, reason: preset.id);
    }
  });

  test('自定义主色只覆盖亮暗两套的 primary', () {
    final preset = presetById('sea-salt');
    const custom = Color(0xFFFF8A3D);
    final spec = preset.toSpec(primaryOverride: custom);
    expect(spec.light.primary, custom);
    expect(spec.dark.primary, custom);
    expect(spec.light.background, preset.light.background);
    expect(spec.dark.surface, preset.dark.surface);
    expect(spec.light.textPrimary, preset.light.textPrimary);
  });

  test('findMatchingPreset 忽略主色覆盖', () {
    final preset = presetById('twilight');
    expect(findMatchingPreset(preset.light, preset.dark)?.id, 'twilight');
    expect(
      findMatchingPreset(
        preset.light.copyWith(primary: const Color(0xFFFF0000)),
        preset.dark.copyWith(primary: const Color(0xFFFF0000)),
      )?.id,
      'twilight',
    );
    expect(
      findMatchingPreset(ThemePalette.empty, ThemePalette.empty)?.id,
      'default',
    );
    expect(presetById('missing').id, 'default');
  });
}
