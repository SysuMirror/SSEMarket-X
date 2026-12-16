import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sse_market_x/core/skins/skin_service.dart';
import 'package:sse_market_x/core/theme/theme_spec.dart';
import 'package:sse_market_x/shared/components/transitions/page_transitions.dart';

/// 让依赖皮肤状态的颜色在皮肤异步加载/变化时自动重建（不重建 Navigator 状态）。
class SkinScope extends InheritedNotifier<SkinService> {
  const SkinScope({
    super.key,
    required super.notifier,
    required super.child,
  });
}

bool _skinBackgroundEnabled(BuildContext context) {
  final scope = context.dependOnInheritedWidgetOfExactType<SkinScope>();
  return scope?.notifier?.hasBackgroundEnabled ??
      SkinService().hasBackgroundEnabled;
}

/// 当前生效的主题配置，由 AppTheme 注入 ThemeData.extensions。
class AppThemeExtension extends ThemeExtension<AppThemeExtension> {
  const AppThemeExtension(this.spec);

  final ThemeSpec spec;

  @override
  AppThemeExtension copyWith({ThemeSpec? spec}) =>
      AppThemeExtension(spec ?? this.spec);

  @override
  AppThemeExtension lerp(ThemeExtension<AppThemeExtension>? other, double t) =>
      other is AppThemeExtension ? other : this;
}

ThemeSpec _specOf(BuildContext context) =>
    Theme.of(context).extension<AppThemeExtension>()?.spec ??
    ThemeSpec.defaults;

/// BuildContext 扩展，方便获取主题相关颜色
extension AppColorsExtension on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  /// 当前主题在明/暗模式下的配色覆盖（未设置的项为 null）。
  ThemePalette get palette => _specOf(this).paletteFor(
      Theme.of(this).brightness == Brightness.dark
          ? Brightness.dark
          : Brightness.light);

  /// 主题强调色（主题未指定时用默认品牌蓝）。
  Color get accentColor => AppColors.getPrimary(this);

  /// 主题卡片圆角。
  double get cardRadius => _specOf(this).cardRadius;

  Color get backgroundColor => AppColors.getBackground(this);
  Color get surfaceColor => AppColors.getSurface(this);

  /// 页面级背景：皮肤激活时透明（露出 SkinBackground），否则用 surface。
  Color get pageColor => _skinBackgroundEnabled(this)
      ? Colors.transparent
      : AppColors.getSurface(this);
  Color get textPrimaryColor => AppColors.getTextPrimary(this);
  Color get textSecondaryColor => AppColors.getTextSecondary(this);
  Color get textTertiaryColor => AppColors.getTextTertiary(this);
  Color get dividerColor => AppColors.getDivider(this);
  Color get inputFillColor => AppColors.getInputFill(this);
  Color get blurBackgroundColor => AppColors.getBlurBackground(this);
}

/// 应用颜色配置
/// 默认亮色/深色配色；主题（ThemeSpec）可在其上覆盖任意项。
class AppColors {
  /// 应用界面字体：随包附带的 Noto Sans SC 裁剪版（见 pubspec.yaml `fonts`）。
  static const String fontFamily = 'NotoSansSC';

  /// 中文界面字体回退链：iOS/macOS 苹方 → 鸿蒙/小米 → Android Noto →
  /// Windows 微软雅黑。仅在不打包字体文件的前提下贴近小红书的字体观感。
  static const List<String> fontFallback = <String>[
    'PingFang SC',
    'HarmonyOS Sans SC',
    'MiSans',
    'Noto Sans SC',
    'Noto Sans CJK SC',
    'Source Han Sans SC',
    'Microsoft YaHei UI',
    'Microsoft YaHei',
  ];

  // 默认强调色 - 两种模式共用
  static const Color primary = Color(0xFF007DFF);
  static const Color secondary = Color(0xFF4CAF50);
  static const Color error = Color(0xFFE53935);
  static const Color warning = Color(0xFFFF9800);

  // ===== 亮色模式颜色（与 web `mode.css` 的 slate 中性色对齐）=====
  static const Color _lightBackground = Color(0xFFF5F6F7);
  static const Color _lightSurface = Color(0xFFFFFFFF);
  static const Color _lightTextPrimary = Color(0xFF1E293B);
  static const Color _lightTextSecondary = Color(0xFF475569);
  static const Color _lightTextTertiary = Color(0xFF94A3B8);
  static const Color _lightDivider = Color(0xFFE2E8F0);

  // ===== 深色模式颜色（slate 深色，对齐 web dark-mode）=====
  static const Color _darkBackground = Color(0xFF0F172A);
  static const Color _darkSurface = Color(0xFF1E293B);
  static const Color _darkTextPrimary = Color(0xFFE2E8F0);
  static const Color _darkTextSecondary = Color(0xFFCBD5E1);
  static const Color _darkTextTertiary = Color(0xFF64748B);
  static const Color _darkDivider = Color(0xFF334155);

  // ===== 静态颜色（向后兼容，默认亮色） =====
  static const Color background = _lightBackground;
  static const Color surface = _lightSurface;
  static const Color textPrimary = _lightTextPrimary;
  static const Color textSecondary = _lightTextSecondary;
  static const Color textTertiary = _lightTextTertiary;
  static const Color divider = _lightDivider;

  // Rating Colors
  static const Color ratingStar = primary;
  static const Color ratingText = primary;
  static Color ratingBg = primary.withOpacity(0.1);

  static bool _isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static ThemePalette _palette(BuildContext context) =>
      context.palette;

  // ===== 根据亮度（及当前主题）获取颜色的方法 =====
  static Color getPrimary(BuildContext context) {
    return _palette(context).primary ?? primary;
  }

  static Color getBackground(BuildContext context) {
    // 皮肤背景激活时页面透明，露出 MaterialApp 底层的 SkinBackground。
    if (_skinBackgroundEnabled(context)) return Colors.transparent;
    return _palette(context).background ??
        (_isDark(context) ? _darkBackground : _lightBackground);
  }

  static Color getSurface(BuildContext context) {
    final dark = _isDark(context);
    final base =
        _palette(context).surface ?? (dark ? _darkSurface : _lightSurface);
    if (_skinBackgroundEnabled(context)) {
      // 皮肤激活时让页面/卡片略微透明，背景图能透出来。
      return base.withOpacity(dark ? 0.9 : 0.85);
    }
    return base;
  }

  static Color getTextPrimary(BuildContext context) {
    return _palette(context).textPrimary ??
        (_isDark(context) ? _darkTextPrimary : _lightTextPrimary);
  }

  static Color getTextSecondary(BuildContext context) {
    return _palette(context).textSecondary ??
        (_isDark(context) ? _darkTextSecondary : _lightTextSecondary);
  }

  static Color getTextTertiary(BuildContext context) {
    return _palette(context).textTertiary ??
        (_isDark(context) ? _darkTextTertiary : _lightTextTertiary);
  }

  static Color getDivider(BuildContext context) {
    return _palette(context).divider ??
        (_isDark(context) ? _darkDivider : _lightDivider);
  }

  static Color getRatingBg(BuildContext context) {
    return primary.withOpacity(_isDark(context) ? 0.2 : 0.1);
  }

  // ===== 输入框填充色 =====
  static Color getInputFill(BuildContext context) {
    final dark = _isDark(context);
    return _palette(context).surface ??
        (dark ? const Color(0xFF334155) : _lightSurface);
  }

  // ===== 模糊背景色（用于毛玻璃效果）=====
  static Color getBlurBackground(BuildContext context) {
    final dark = _isDark(context);
    return _palette(context).surface ??
        (dark ? _darkSurface : _lightSurface);
  }

  // ===== 卡片阴影色 =====
  static Color getCardShadow(BuildContext context) {
    return _isDark(context)
        ? Colors.black.withOpacity(0.3)
        : Colors.black.withOpacity(0.08);
  }
}

/// 主题数据：根据当前主题配置构建 Material ThemeData。
class AppTheme {
  static ThemeData light(ThemeSpec spec) => _build(Brightness.light, spec);

  static ThemeData dark(ThemeSpec spec) => _build(Brightness.dark, spec);

  static ThemeData _build(Brightness brightness, ThemeSpec spec) {
    final isDark = brightness == Brightness.dark;
    final palette = spec.paletteFor(brightness);
    final primary = palette.primary ?? AppColors.primary;
    final surface =
        palette.surface ?? (isDark ? AppColors._darkSurface : AppColors._lightSurface);
    final textPrimary = palette.textPrimary ??
        (isDark ? AppColors._darkTextPrimary : AppColors._lightTextPrimary);
    final divider =
        palette.divider ?? (isDark ? AppColors._darkDivider : AppColors._lightDivider);

    return ThemeData(
      brightness: brightness,
      primaryColor: primary,
      scaffoldBackgroundColor: Colors.transparent,
      // 统一使用随包的 Noto Sans SC（小红书风），缺字回退系统字体链。
      fontFamily: AppColors.fontFamily,
      fontFamilyFallback: AppColors.fontFallback,
      colorScheme: isDark
          ? ColorScheme.dark(
              primary: primary,
              secondary: AppColors.secondary,
              surface: surface,
              error: AppColors.error,
            )
          : ColorScheme.light(
              primary: primary,
              secondary: AppColors.secondary,
              surface: surface,
              error: AppColors.error,
            ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: textPrimary,
        elevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark, // 状态栏图标对比
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light, // iOS
        ),
      ),
      dividerColor: divider,
      cardColor: surface,
      // 页面切换动画
      pageTransitionsTheme: AppPageTransitionsTheme.theme,
      // 文字选择样式
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: primary,
        selectionColor: primary.withOpacity(isDark ? 0.4 : 0.3),
        selectionHandleColor: primary,
      ),
      extensions: <ThemeExtension<dynamic>>[AppThemeExtension(spec)],
    );
  }
}
