import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sse_market_x/core/skins/skin_models.dart';
import 'package:sse_market_x/core/theme/theme_spec.dart';

void main() {
  group('ThemeSpec', () {
    test('默认配置：极简、空配色、默认圆角', () {
      const spec = ThemeSpec.defaults;
      expect(spec.style, HomeStyle.minimal);
      expect(spec.light, ThemePalette.empty);
      expect(spec.dark, ThemePalette.empty);
      expect(spec.cardRadius, ThemeSpec.defaultCardRadius);
      expect(spec.hasPalette, isFalse);
    });

    test('JSON 往返保留风格、配色与圆角', () {
      const source = ThemeSpec(
        style: HomeStyle.redbook,
        light: ThemePalette(primary: Color(0xFF112233), background: Color(0xFFF5F6F7)),
        dark: ThemePalette(primary: Color(0xFF445566), surface: Color(0xFF101820)),
        cardRadius: 16,
      );
      final json = source.toJson();
      expect(json['version'], 1);
      expect(json['style'], 'redbook');
      expect((json['light'] as Map)['primary'], '#112233');
      expect((json['dark'] as Map)['surface'], '#101820');
      expect(json['cardRadius'], 16);

      final parsed = ThemeSpec.fromJson(json);
      expect(parsed, source);
      expect(parsed.paletteFor(Brightness.light).primary, const Color(0xFF112233));
      expect(parsed.paletteFor(Brightness.dark).surface, const Color(0xFF101820));
    });

    test('非法或缺省字段回退默认值，圆角夹在允许范围', () {
      expect(ThemeSpec.fromJson(null), ThemeSpec.defaults);
      expect(ThemeSpec.fromJson('oops'), ThemeSpec.defaults);

      final parsed = ThemeSpec.fromJson(<String, dynamic>{
        'style': 'redbook',
        'light': <String, dynamic>{'primary': 'red', 'surface': '#ABCDEF'},
        'cardRadius': 100,
      });
      expect(parsed.style, HomeStyle.redbook);
      expect(parsed.light.primary, isNull);
      expect(parsed.light.surface, const Color(0xFFABCDEF));
      expect(parsed.cardRadius, ThemeSpec.maxCardRadius);

      final small = ThemeSpec.fromJson(<String, dynamic>{'cardRadius': 1});
      expect(small.cardRadius, ThemeSpec.minCardRadius);
    });

    test('HomeStyle.fromWire 未知值落到极简', () {
      expect(HomeStyle.fromWire('redbook'), HomeStyle.redbook);
      expect(HomeStyle.fromWire('minimal'), HomeStyle.minimal);
      expect(HomeStyle.fromWire(null), HomeStyle.minimal);
      expect(HomeStyle.fromWire('other'), HomeStyle.minimal);
    });

    test('颜色与 hex 互转', () {
      expect(ThemeSpec.hexToColor('#007dff'), const Color(0xFF007DFF));
      expect(ThemeSpec.hexToColor('ffffff'), const Color(0xFFFFFFFF));
      expect(ThemeSpec.hexToColor('#12345'), isNull);
      expect(ThemeSpec.colorToHex(const Color(0xFF0A0B0C)), '#0a0b0c');
    });
  });

  group('ThemeSettings.homeStyle', () {
    test('JSON 往返保留首页风格', () {
      const settings = ThemeSettings(homeStyle: HomeStyle.redbook);
      expect(settings.toJson()['homeStyle'], 'redbook');
      final parsed = ThemeSettings.fromDynamic(settings.toJson());
      expect(parsed.homeStyle, HomeStyle.redbook);
      expect(const ThemeSettings().homeStyle, HomeStyle.minimal);
      expect(
        parsed.copyWith(homeStyle: HomeStyle.minimal).homeStyle,
        HomeStyle.minimal,
      );
    });
  });

  group('UserSkin 主题字段', () {
    test('解析 spec 与 addedCount', () {
      final skin = UserSkin.tryParse(<String, dynamic>{
        'skinID': 7,
        'name': '海盐',
        'desktopUrl': 'https://img.example.com/a.webp',
        'mobileUrl': 'https://img.example.com/b.webp',
        'addedCount': 12,
        'spec': <String, dynamic>{
          'version': 1,
          'style': 'redbook',
          'light': <String, dynamic>{'primary': '#336699'},
          'cardRadius': 14,
        },
      });
      expect(skin, isNotNull);
      expect(skin!.addedCount, 12);
      expect(skin.spec.style, HomeStyle.redbook);
      expect(skin.spec.light.primary, const Color(0xFF336699));
      expect(skin.spec.cardRadius, 14);
      expect(skin.toActive().spec.style, HomeStyle.redbook);
    });

    test('缺失 spec 时使用默认配置', () {
      final skin = UserSkin.tryParse(<String, dynamic>{
        'skinID': 8,
        'desktopUrl': 'https://img.example.com/a.webp',
        'mobileUrl': 'https://img.example.com/b.webp',
      });
      expect(skin!.spec, ThemeSpec.defaults);
      expect(skin.addedCount, 0);
    });
  });
}
