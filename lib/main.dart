import 'package:flutter/material.dart';

import 'package:flutter_web_plugins/url_strategy.dart'; // Import for web URL strategy
import 'package:sse_market_x/shared/theme/app_colors.dart';
import 'package:sse_market_x/core/services/storage_service.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/core/services/blur_effect_service.dart';
import 'package:sse_market_x/core/services/desktop_layout_preference_service.dart';
import 'package:sse_market_x/core/services/new_posts_service.dart';
import 'package:sse_market_x/core/services/mini_program_history_service.dart';
import 'package:sse_market_x/core/services/theme_mode_service.dart';
import 'package:sse_market_x/core/skins/skin_service.dart';
import 'package:sse_market_x/shared/components/skin/skin_background.dart';
import 'package:sse_market_x/shared/components/music/music_mini_bar.dart';
import 'package:sse_market_x/views/miniprogram/mini_program_host.dart';
import 'package:sse_market_x/views/miniprogram/mini_program_media_bar.dart';
import 'package:sse_market_x/core/router/app_router.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy(); // Use path URL strategy for web
  await StorageService().init();
  // 其余本地初始化互不依赖，并行执行以缩短冷启动时间。
  await Future.wait<void>([
    MediaCacheService().init(),
    BlurEffectService().init(),
    DesktopLayoutPreferenceService().init(),
    // 本地通知初始化（HarmonyOS 走原生通道，Web 自动跳过）
    NewPostsService().init(),
    MiniProgramHistoryService().init(),
    ThemeModeService().init(),
    SkinService().init(),
  ]);
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    final themeService = ThemeModeService();
    final skinService = SkinService();
    return ListenableBuilder(
      listenable: Listenable.merge([themeService, skinService]),
      builder: (context, _) {
        final spec = skinService.activeThemeSpec;
        return MaterialApp.router(
          title: '软工集市',
          theme: AppTheme.light(spec),
          darkTheme: AppTheme.dark(spec),
          themeMode: themeService.mode, // 跟随系统 / 日间 / 夜间
          routerConfig: appRouter,
          builder: (context, child) {
        // 限制系统字体缩放范围，避免 UI 布局异常
        final mediaQuery = MediaQuery.of(context);
        final scale = mediaQuery.textScaler.scale(1.0).clamp(0.85, 1.15);
        return MediaQuery(
          data: mediaQuery.copyWith(
            textScaler: TextScaler.linear(scale),
          ),
          child: SkinBackground(
            child: Stack(
              children: [
                child!,
                const Positioned.fill(child: MiniProgramHost()),
                const MusicMiniBar(),
                const MiniProgramMediaBar(),
              ],
            ),
          ),
        );
          },
        );
      },
    );
  }
}
