import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 应用外观模式：跟随系统 / 日间 / 夜间（本地持久化）。
class ThemeModeService extends ChangeNotifier {
  static final ThemeModeService _instance = ThemeModeService._internal();
  factory ThemeModeService() => _instance;
  ThemeModeService._internal();

  static const String _key = 'app_theme_mode';

  /// 默认日间模式；用户在设置中主动选择「跟随系统 / 夜间」时才持久化覆盖。
  ThemeMode _mode = ThemeMode.light;
  ThemeMode get mode => _mode;

  Future<void> init() async {
    try {
      final sp = await SharedPreferences.getInstance();
      _mode = _parse(sp.getString(_key));
    } catch (_) {
      _mode = ThemeMode.light;
    }
  }

  static ThemeMode _parse(String? raw) {
    switch (raw) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      default:
        return ThemeMode.light;
    }
  }

  static String _serialize(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_key, _serialize(mode));
    } catch (_) {}
  }
}
