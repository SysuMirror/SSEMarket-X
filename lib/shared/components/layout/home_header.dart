import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:sse_market_x/core/models/user_model.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/core/services/blur_effect_service.dart';
import 'package:sse_market_x/shared/components/layout/theme_mode_toggle_button.dart';
import 'package:sse_market_x/shared/components/presence/presence_icon_button.dart';
import 'package:sse_market_x/shared/components/media/cached_image.dart';
import 'package:sse_market_x/shared/components/media/default_avatar.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';

class HomeHeader extends StatelessWidget {
  final UserModel user;
  final String currentPartition;
  final List<String> displayPartitions;
  final ScrollController tabScrollController;
  final Map<String, GlobalKey> tabKeys;
  final Function(String) onPartitionTap;
  final VoidCallback onSearchTap;
  final VoidCallback onAddPostTap;
  final VoidCallback? onRefreshTap;
  final VoidCallback? onMiniProgramsTap;
  final VoidCallback? onXiaoQiuTap;
  final VoidCallback? onAvatarTap;
  final VoidCallback? onMessagesTap;
  final bool showAvatar;
  final bool showAddButton;

  const HomeHeader({
    super.key,
    required this.user,
    required this.currentPartition,
    required this.displayPartitions,
    required this.tabScrollController,
    required this.tabKeys,
    required this.onPartitionTap,
    required this.onSearchTap,
    required this.onAddPostTap,
    this.onRefreshTap,
    this.onMiniProgramsTap,
    this.onXiaoQiuTap,
    this.onAvatarTap,
    this.onMessagesTap,
    this.showAvatar = true,
    this.showAddButton = true,
  });

  @override
  Widget build(BuildContext context) {
    // Calculate horizontal padding based on visible elements
    final horizontalPadding = showAvatar && showAddButton ? 12.0 : 16.0;
    // Adjust vertical padding when elements are hidden for better visual balance
    final verticalPaddingTop = showAvatar && showAddButton ? 4.0 : 8.0;
    final verticalPaddingBottom = showAvatar && showAddButton ? 4.0 : 8.0;

    final blurService = BlurEffectService();

    return ValueListenableBuilder<bool>(
      valueListenable: blurService.enabledNotifier,
      builder: (context, isBlurEnabled, child) {
        Widget content = Container(
          decoration: BoxDecoration(
            color: isBlurEnabled
                ? context.blurBackgroundColor.withOpacity(0.82)
                : context.surfaceColor,
            border: Border(
              bottom: BorderSide(
                color: context.dividerColor.withOpacity(0.3),
                width: 0.5,
              ),
            ),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
                // Remove solid color, use transparency from parent
                padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    verticalPaddingTop +
                        MediaQuery.of(context)
                            .padding
                            .top, // Add SafeArea top padding
                    horizontalPadding,
                    verticalPaddingBottom),
                child: Row(children: [
                  if (showAvatar) ...[
                    GestureDetector(
                      onTap: onAvatarTap,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: context.backgroundColor,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: user.avatar.isNotEmpty
                            ? CachedImage(
                                imageUrl: user.avatar,
                                width: 32,
                                height: 32,
                                fit: BoxFit.cover,
                                category: CacheCategory.avatar,
                                errorWidget: DefaultAvatar(
                                  userId: user.userId,
                                  seed: user.phone.isNotEmpty
                                      ? user.phone
                                      : user.name,
                                  width: 32,
                                  height: 32,
                                ),
                              )
                            : DefaultAvatar(
                                userId: user.userId,
                                seed: user.phone.isNotEmpty
                                    ? user.phone
                                    : user.name,
                                width: 32,
                                height: 32,
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  // 标题区改为在线人数入口；空间不足时整体等比缩小。
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: const PresenceHeaderButton(),
                      ),
                    ),
                  ),
                  // 通讯录（消息列表）入口。
                  IconButton(
                    tooltip: '通讯录',
                    onPressed: onMessagesTap,
                    icon: Icon(
                      Icons.contacts_outlined,
                      size: 22,
                      color: context.textPrimaryColor,
                    ),
                  ),
                  if (onMiniProgramsTap != null)
                    IconButton(
                      tooltip: '小程序',
                      onPressed: onMiniProgramsTap,
                      icon: Icon(
                        Icons.widgets_outlined,
                        size: 22,
                        color: context.textPrimaryColor,
                      ),
                    ),
                  if (onRefreshTap != null)
                    IconButton(
                      tooltip: '刷新',
                      onPressed: onRefreshTap,
                      icon: Icon(
                        Icons.refresh_rounded,
                        size: 22,
                        color: context.textPrimaryColor,
                      ),
                    ),
                  const ThemeModeToggleButton(),
                  IconButton(
                    tooltip: '搜索',
                    onPressed: onSearchTap,
                    icon: SvgPicture.asset(
                      'assets/icons/ic_search.svg',
                      width: 22,
                      height: 22,
                      colorFilter: ColorFilter.mode(
                        context.textPrimaryColor,
                        BlendMode.srcIn,
                      ),
                    ),
                  ),
                  if (showAddButton) ...[
                    const SizedBox(width: 2),
                    IconButton(
                      icon: Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/icons/add_icon.svg',
                            width: 20,
                            height: 20,
                          ),
                        ),
                      ),
                      onPressed: onAddPostTap,
                    ),
                  ],
                ])),
            // Tabs Container
            Container(
              height: 36,
              // Remove solid color
              padding: EdgeInsets.fromLTRB(
                  horizontalPadding - 4,
                  0,
                  horizontalPadding - 4,
                  0), // Adjust padding for underline style
              child: SingleChildScrollView(
                controller: tabScrollController,
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: displayPartitions.asMap().entries.map((entry) {
                    final p = entry.value;
                    final selected = p == currentPartition;
                    return GestureDetector(
                      key: tabKeys[p],
                      onTap: () => onPartitionTap(p),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text(
                                p,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: selected
                                      ? context.accentColor
                                      : context.textSecondaryColor,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                            // Indicator
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              height: 3,
                              width: selected ? 20 : 0,
                              decoration: BoxDecoration(
                                color: context.accentColor,
                                borderRadius: BorderRadius.circular(1.5),
                              ),
                              margin: const EdgeInsets.only(bottom: 1),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ]),
        );

        if (isBlurEnabled) {
          return ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: content,
            ),
          );
        } else {
          return content;
        }
      },
    );
  }
}
