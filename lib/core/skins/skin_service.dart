import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sse_market_x/core/api/auth_http_client.dart';
import 'package:sse_market_x/core/skins/skin_models.dart';
import 'package:sse_market_x/core/services/storage_service.dart';
import 'package:sse_market_x/core/theme/theme_spec.dart';

/// 全站皮肤状态（对齐 web `useSkin.ts`）。
///
/// 判定顺序：
/// 1. `/auth/theme/state` 给出活动时间窗；
/// 2. 用户设置 themeMode：auto 跟随活动 / default 默认 / <skinID> 强制；
/// 3. 本地注册表 [skinList] 把 skinID 映射到资源。
class SkinService extends ChangeNotifier {
  static final SkinService _instance = SkinService._internal();
  factory SkinService() => _instance;
  SkinService._internal();

  static const String _baseUrl = 'https://ssemarket.cn/api';
  static const String _prefsKey = 'sse_theme_prefs_v1';

  ThemeEvent? _event;
  ThemeSettings _prefs = const ThemeSettings();
  ActiveCustomSkin? _customSkin;
  bool _ready = false;
  bool _loading = false;
  bool _saving = false;
  int _serverOffsetMs = 0;
  Timer? _ticker;
  bool _splashOpen = false;
  bool _splashSeen = false;
  bool? _lastTickerActive;

  ThemeEvent? get event => _event;
  ThemeSettings get prefs => _prefs;
  bool get ready => _ready;
  bool get loading => _loading;
  bool get saving => _saving;
  bool get splashOpen => _splashOpen;
  String get serverTimeIso => DateTime.now()
      .add(Duration(milliseconds: _serverOffsetMs))
      .toUtc()
      .toIso8601String();

  bool get eventActive {
    final e = _event;
    if (e == null) return false;
    final now = DateTime.now().millisecondsSinceEpoch + _serverOffsetMs;
    final start = DateTime.tryParse(e.startsAt)?.millisecondsSinceEpoch;
    final end = DateTime.tryParse(e.endsAt)?.millisecondsSinceEpoch;
    if (start != null && end != null) {
      return now >= start && now <= end;
    }
    return e.active;
  }

  String get effectiveThemeId {
    final mode = _prefs.themeMode;
    if (mode == 'default') return '';
    if (mode == 'auto') {
      return eventActive ? (_event?.themeId ?? '') : '';
    }
    return isSkinId(mode) ? mode : '';
  }

  SkinDefinition? get activeSkin => getSkin(effectiveThemeId);

  bool get skinActive => activeSkin != null;

  /// 当前生效的用户自定义皮肤（皮肤库中的一套双图皮肤）。
  ActiveCustomSkin? get activeCustomSkin =>
      _prefs.customSkinId > 0 ? _customSkin : null;

  bool get customSkinActive => activeCustomSkin != null;

  /// 当前首页信息流风格。
  HomeStyle get homeStyle => _prefs.homeStyle;

  /// 当前生效的主题配置：应用了自定义主题就取它的配置，否则用默认配置。
  ThemeSpec get activeThemeSpec =>
      activeCustomSkin?.spec ?? ThemeSpec.defaults;

  /// 切换首页信息流风格（本地立即生效并同步服务端）。
  Future<({bool ok, String msg})> setHomeStyle(HomeStyle style) {
    if (_prefs.homeStyle == style) return Future.value((ok: true, msg: ''));
    return updatePrefs(_prefs.copyWith(homeStyle: style));
  }

  /// 应用一套主题：选中它作为当前主题，并采用它推荐的首页风格。
  Future<({bool ok, String msg})> applyTheme(UserSkin skin) async {
    final next = _prefs.copyWith(
      customSkinId: skin.skinID,
      backgroundEnabled: true,
      homeStyle: skin.spec.style,
    );
    final previous = _customSkin;
    _customSkin = skin.toActive();
    final res = await updatePrefs(next);
    if (!res.ok) {
      _customSkin = previous;
      notifyListeners();
    }
    return res;
  }

  /// 取消当前自定义主题，回到默认外观。
  Future<({bool ok, String msg})> clearTheme() {
    if (_prefs.customSkinId <= 0) return Future.value((ok: true, msg: ''));
    return updatePrefs(_prefs.copyWith(customSkinId: 0));
  }

  /// 帖子卡片不透明度（0-1，仅在全站背景开启时生效）。
  double get postCardOpacity =>
      (_prefs.postCardOpacity.clamp(30, 100)) / 100.0;

  /// 直接写入服务端解析好的当前自定义皮肤（皮肤库应用/刷新时用）。
  void setActiveCustomSkin(ActiveCustomSkin? skin) {
    _customSkin = skin;
    notifyListeners();
  }

  /// 当前应展示的网络背景（自定义皮肤优先，其次用户自定义背景图）。
  String? networkBackgroundUrl({required bool wide}) {
    if (!_prefs.backgroundEnabled) return null;
    final cs = activeCustomSkin;
    if (cs != null) return wide ? cs.desktopUrl : cs.mobileUrl;
    return customBackgroundUrl;
  }

  /// 是否有可见背景（皮肤内置或合法自定义 URL），用于页面透明化。
  bool get hasBackgroundEnabled {
    if (!_prefs.backgroundEnabled) return false;
    if (activeCustomSkin != null) return true;
    if (_prefs.backgroundSource == 'custom') {
      final url = _prefs.customBackgroundUrl.trim();
      return url.startsWith('https://') || url.startsWith('http://');
    }
    return activeSkin != null;
  }

  /// 背景来源：皮肤内置或用户自定义；关闭背景时为 null。
  String? backgroundAsset({required bool wide}) {
    if (!_prefs.backgroundEnabled) return null;
    if (_prefs.backgroundSource == 'custom') return null; // 自定义走 URL
    final skin = activeSkin;
    if (skin == null) return null;
    return wide ? skin.backgroundDesktop : skin.backgroundMobile;
  }

  String? get customBackgroundUrl {
    if (!_prefs.backgroundEnabled || _prefs.backgroundSource != 'custom') {
      return null;
    }
    final url = _prefs.customBackgroundUrl.trim();
    if (!url.startsWith('https://') && !url.startsWith('http://')) return null;
    return url;
  }

  String? splashAsset({required bool wide}) {
    final skin = activeSkin;
    if (skin == null) return null;
    return wide ? skin.splashDesktop : skin.splashMobile;
  }

  Future<void> init() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_prefsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        _prefs = ThemeSettings.fromDynamic(jsonDecode(raw));
      } catch (_) {}
    }
    _ticker ??= Timer.periodic(const Duration(seconds: 30), (_) {
      // 跨零点自动结束活动：仅在生效状态真正变化时通知，避免周期性重建页面。
      if (_event == null) return;
      final active = eventActive;
      if (_lastTickerActive != active) {
        _lastTickerActive = active;
        notifyListeners();
      }
    });
    // 外观是弱功能：先把本地设置应用上，网络刷新放到后台，不阻塞首帧。
    unawaited(
      refresh().timeout(const Duration(seconds: 4)).catchError((_) {
        _ready = true;
        notifyListeners();
      }),
    );
  }

  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    notifyListeners();
    try {
      final token = StorageService().token;
      final response = await sharedAuthClient.get(
        Uri.parse('$_baseUrl/auth/theme/state'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      );
      if (response.statusCode == 200) {
        final dynamic json = jsonDecode(response.body);
        final data = json is Map ? json['data'] : null;
        if (data is Map) {
          final rawEvent = data['event'];
          _event = rawEvent == null ? null : ThemeEvent.fromDynamic(rawEvent);
          final serverTime =
              DateTime.tryParse(data['serverTime']?.toString() ?? '');
          if (serverTime != null) {
            _serverOffsetMs = serverTime.millisecondsSinceEpoch -
                DateTime.now().millisecondsSinceEpoch;
          }
          final rawSettings = data['settings'];
          if (rawSettings != null) {
            final parsed = ThemeSettings.fromDynamic(rawSettings);
            // 旧版服务端不下发 homeStyle 时保留本地选择。
            _prefs = rawSettings is Map && rawSettings['homeStyle'] != null
                ? parsed
                : parsed.copyWith(homeStyle: _prefs.homeStyle);
            await _persistPrefs();
          }
          final rawCustomSkin = data['customSkin'];
          _customSkin = rawCustomSkin == null
              ? null
              : ActiveCustomSkin.tryParse(rawCustomSkin);
        }
      }
    } catch (e) {
      debugPrint('加载皮肤设置失败: $e');
    } finally {
      _loading = false;
      _ready = true;
      _lastTickerActive = eventActive;
      _tryOpenSplash();
      notifyListeners();
    }
  }

  Future<void> _persistPrefs() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_prefsKey, jsonEncode(_prefs.toJson()));
    } catch (_) {}
  }

  void _tryOpenSplash() {
    final skin = activeSkin;
    if (skin == null || !_prefs.splashEnabled || _splashSeen) return;
    _splashSeen = true;
    _splashOpen = true;
  }

  void closeSplash() {
    if (!_splashOpen) return;
    _splashOpen = false;
    notifyListeners();
  }

  /// 设置页「预览开场画面」。
  void previewSplash() {
    if (activeSkin == null) return;
    _splashOpen = true;
    notifyListeners();
  }

  /// 更新外观设置：先乐观更新 UI，再写服务端；失败回滚。
  Future<({bool ok, String msg})> updatePrefs(ThemeSettings next) async {
    if (_saving) return (ok: false, msg: '正在保存，请稍候');
    final previous = _prefs;
    _prefs = next;
    await _persistPrefs();
    notifyListeners();

    if (!StorageService().isLoggedIn) return (ok: true, msg: '');

    _saving = true;
    notifyListeners();
    try {
      final response = await sharedAuthClient.post(
        Uri.parse('$_baseUrl/auth/theme/settings'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${StorageService().token}',
        },
        body: jsonEncode(next.toJson()),
      );
      final dynamic json = jsonDecode(response.body);
      if (response.statusCode != 200 || (json is Map && json['code'] != 200)) {
        _prefs = previous;
        await _persistPrefs();
        notifyListeners();
        return (
          ok: false,
          msg: json is Map ? (json['msg']?.toString() ?? '保存失败') : '保存失败'
        );
      }
      final data = json is Map ? json['data'] : null;
      final settings = data is Map ? data['settings'] : null;
      if (settings is Map) {
        final parsed = ThemeSettings.fromDynamic(settings);
        _prefs = settings['homeStyle'] != null
            ? parsed
            : parsed.copyWith(homeStyle: previous.homeStyle);
        await _persistPrefs();
      }
      notifyListeners();
      // 取消选择自定义皮肤后清掉已解析的皮肤；新选中的皮肤由服务端解析。
      if (_prefs.customSkinId <= 0) {
        _customSkin = null;
        notifyListeners();
      } else if (_customSkin == null || _customSkin!.skinID != _prefs.customSkinId) {
        unawaited(refresh());
      }
      return (ok: true, msg: '已保存');
    } catch (e) {
      _prefs = previous;
      await _persistPrefs();
      notifyListeners();
      return (ok: false, msg: '网络异常，请稍后重试');
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
