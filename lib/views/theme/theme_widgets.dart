import 'package:flutter/material.dart';

import 'package:sse_market_x/core/theme/theme_spec.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';

/// 主题相关页面通用的圆角卡片容器。
class ThemeCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? borderColor;

  const ThemeCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: borderColor == null
            ? Border.all(color: context.dividerColor.withValues(alpha: 0.4))
            : Border.all(color: borderColor!, width: 1.4),
      ),
      child: child,
    );
  }
}

/// 小型标签。
class ThemePill extends StatelessWidget {
  final String text;
  final Color color;

  const ThemePill({super.key, required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

/// 亮/暗两套主题的主色圆点（未设置时展示默认主色）。
class PaletteDots extends StatelessWidget {
  final ThemePalette light;
  final ThemePalette dark;
  final double size;

  const PaletteDots({
    super.key,
    required this.light,
    required this.dark,
    this.size = 12,
  });

  @override
  Widget build(BuildContext context) {
    Widget dot(Color color) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: context.dividerColor.withValues(alpha: 0.8),
              width: 1,
            ),
          ),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dot(light.primary ?? AppColors.primary),
        const SizedBox(width: 4),
        dot(dark.primary ?? AppColors.primary),
      ],
    );
  }
}

/// 紧凑型操作按钮（与旧皮肤库页风格一致）。
class ThemeActionButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool danger;

  const ThemeActionButton({
    super.key,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? AppColors.error
        : (primary ? context.accentColor : context.textSecondaryColor);
    return SizedBox(
      height: 32,
      child: primary
          ? ElevatedButton(
              onPressed: onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: context.accentColor,
                foregroundColor: Colors.white,
                disabledBackgroundColor: context.dividerColor,
                disabledForegroundColor: context.textTertiaryColor,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(label, style: const TextStyle(fontSize: 12)),
            )
          : OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                foregroundColor: color,
                disabledForegroundColor: context.textTertiaryColor,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                side: BorderSide(color: color.withValues(alpha: 0.4)),
              ),
              child: Text(label, style: const TextStyle(fontSize: 12)),
            ),
    );
  }
}

/// 分区标题行。
class ThemeSectionTitle extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const ThemeSectionTitle({super.key, required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: context.textPrimaryColor,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// 背景图错误占位。
class ThemeImagePlaceholder extends StatelessWidget {
  final double? width;
  final double? height;
  final IconData icon;

  const ThemeImagePlaceholder({
    super.key,
    this.width,
    this.height,
    this.icon = Icons.image_not_supported_outlined,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      color: context.backgroundColor,
      alignment: Alignment.center,
      child: Icon(icon, color: context.textTertiaryColor, size: 22),
    );
  }
}
