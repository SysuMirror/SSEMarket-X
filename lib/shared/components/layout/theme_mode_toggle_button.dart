import 'package:flutter/material.dart';

import 'package:sse_market_x/core/services/theme_mode_service.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';

/// 顶栏/侧栏通用的日间 / 夜间模式切换按钮。
class ThemeModeToggleButton extends StatelessWidget {
  final Color? color;
  final double size;

  const ThemeModeToggleButton({
    super.key,
    this.color,
    this.size = 22,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = color ?? context.textPrimaryColor;
    return IconButton(
      tooltip: isDark ? '切换到日间模式' : '切换到夜间模式',
      onPressed: () {
        ThemeModeService().setMode(isDark ? ThemeMode.light : ThemeMode.dark);
      },
      icon: Icon(
        isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        size: size,
        color: iconColor,
      ),
    );
  }
}
