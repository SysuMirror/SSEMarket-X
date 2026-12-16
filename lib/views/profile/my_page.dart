import 'package:flutter/material.dart';
import 'dart:ui';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/models/user_model.dart';
import 'package:sse_market_x/core/services/app_update_service.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/core/services/storage_service.dart';
import 'package:sse_market_x/core/utils/annual_report_config.dart';
import 'package:sse_market_x/core/services/watch_later_service.dart';
import 'package:sse_market_x/core/services/blur_effect_service.dart';
import 'package:sse_market_x/core/skins/skin_service.dart';
import 'package:sse_market_x/core/theme/theme_spec.dart';
import 'package:sse_market_x/core/utils/level_utils.dart';
import 'package:sse_market_x/shared/components/layout/theme_mode_toggle_button.dart';
import 'package:sse_market_x/shared/components/lists/settings_list_item.dart';
import 'package:sse_market_x/shared/components/utils/snackbar_helper.dart';
import 'package:sse_market_x/shared/components/media/cached_image.dart';
import 'package:sse_market_x/shared/components/media/default_avatar.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';
import 'package:sse_market_x/views/profile/browse_history_page.dart';
import 'package:sse_market_x/views/profile/edit_profile_page.dart';
import 'package:sse_market_x/views/profile/favorites_page.dart';
import 'package:sse_market_x/views/profile/feedback_page.dart';
import 'package:sse_market_x/views/profile/post_history_page.dart';
import 'package:sse_market_x/views/profile/settings_page.dart';
import 'package:sse_market_x/views/coin/coin_center_page.dart';
import 'package:sse_market_x/views/profile/watch_later_page.dart';
import 'package:sse_market_x/views/home/annual_report_page.dart';
import 'package:sse_market_x/views/theme/theme_manage_page.dart';

class MyPage extends StatefulWidget {
  const MyPage({super.key, required this.apiService});

  final ApiService apiService;

  @override
  State<MyPage> createState() => _MyPageState();
}

class _MyPageState extends State<MyPage> {
  UserModel? _user;
  bool _isLoading = false;
  bool _isWatchLaterEnabled = false;
  final WatchLaterService _watchLaterService = WatchLaterService();

  // 检查更新：进入「我的」时静默查一次，之后可手动再查。
  static bool _autoUpdateCheckDone = false;
  String _appVersionLabel = '';
  String _updateHint = '';
  bool _updateChecking = false;

  @override
  void initState() {
    super.initState();
    _initUserData();
    _loadWatchLaterStatus();
    _loadAppVersion();
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoCheckUpdate());
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      final build = AppUpdateService.normalizeBuildNumber(
        info.buildNumber,
        platformKey: AppUpdateService.currentPlatformKey(),
      );
      setState(() {
        _appVersionLabel = '${info.version}+$build';
      });
    } catch (_) {}
  }

  Future<void> _autoCheckUpdate() async {
    if (_autoUpdateCheckDone) return;
    _autoUpdateCheckDone = true;
    final result = await AppUpdateService().check(widget.apiService);
    if (!mounted || !result.hasUpdate) return;
    setState(() {
      _updateHint = '发现新版本 v${result.latest!.versionLabel}';
    });
  }

  Future<void> _handleCheckUpdate() async {
    if (_updateChecking) return;
    setState(() => _updateChecking = true);
    late final AppUpdateCheck result;
    try {
      result = await AppUpdateService().check(widget.apiService);
    } finally {
      if (mounted) setState(() => _updateChecking = false);
    }
    if (!mounted) return;
    final latest = result.latest;
    setState(() {
      _appVersionLabel = result.currentLabel;
      _updateHint = latest != null && result.hasUpdate
          ? '发现新版本 v${latest.versionLabel}'
          : '';
    });
    if (latest == null) {
      SnackBarHelper.show(
        context,
        result.platformKey == 'web' ? '网页版无需更新' : '当前平台暂未提供安装包',
      );
      return;
    }
    if (!result.hasUpdate) {
      SnackBarHelper.show(context, '已是最新版本 v${result.currentLabel}');
      return;
    }
    await _showUpdateDialog(result);
  }

  Future<void> _showUpdateDialog(AppUpdateCheck result) async {
    final latest = result.latest!;
    final textPrimary = context.textPrimaryColor;
    final textSecondary = context.textSecondaryColor;
    final open = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: context.surfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.system_update_alt_rounded, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '发现新版本 v${latest.versionLabel}',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w700, color: textPrimary),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '当前版本 v${result.currentLabel}'
                '${result.publishedAt.isEmpty ? '' : ' · 发布于 ${result.publishedAt}'}',
                style: TextStyle(fontSize: 12, color: textSecondary),
              ),
              if (result.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  '更新内容',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600, color: textPrimary),
                ),
                const SizedBox(height: 6),
                for (final note in result.notes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('• ', style: TextStyle(fontSize: 13, color: textSecondary)),
                        Expanded(
                          child: Text(
                            note,
                            style: TextStyle(
                                fontSize: 13, color: textSecondary, height: 1.45),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('稍后再说'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('立即更新'),
          ),
        ],
      ),
    );
    if (open != true) return;
    final uri = Uri.tryParse(latest.url);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      SnackBarHelper.show(context, '无法打开浏览器，请手动访问 ${latest.url}');
    }
  }

  /// 初始化用户数据：先从缓存加载，再后台刷新
  void _initUserData() {
    // 1. 先从 StorageService 获取缓存的用户数据
    final cachedUser = StorageService().user;

    // 2. 判断缓存数据是否完整（包含 score 等详细信息）
    // 如果 score 为 0 且 intro 为空，可能是不完整的数据，显示骨架屏
    // 但如果用户确实是新用户（score 真的是 0），也应该显示
    // 所以我们采用更保守的策略：只要有缓存就先显示
    if (cachedUser != null) {
      setState(() {
        _user = cachedUser;
        _isLoading = false;
      });
      // 后台静默刷新最新数据
      _refreshUser();
    } else {
      // 如果没有缓存，显示骨架屏并加载
      setState(() {
        _isLoading = true;
      });
      _refreshUser();
    }
  }

  Future<void> _loadWatchLaterStatus() async {
    final enabled = await _watchLaterService.isEnabled();
    if (mounted) {
      setState(() {
        _isWatchLaterEnabled = enabled;
      });
    }
  }

  /// 刷新用户数据（后台静默更新）
  Future<void> _refreshUser() async {
    try {
      final basic = await widget.apiService.getUserInfo();
      UserModel detailed = basic;
      if (basic.phone.isNotEmpty) {
        final d = await widget.apiService.getDetailedUserInfo(basic.phone);
        detailed = basic.copyWith(score: d.score, intro: d.intro, customTitle: d.customTitle);
      }
      if (!mounted) return;
      setState(() {
        _user = detailed;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  /// 强制重新加载用户数据（用于编辑后刷新）
  Future<void> _loadUser() async {
    setState(() {
      _isLoading = true;
    });
    await _refreshUser();
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top + 56; // Header height
    final bottomPadding =
        kBottomNavigationBarHeight + MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: context.backgroundColor,
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          // Content Layer
          SingleChildScrollView(
            padding:
                EdgeInsets.only(top: topPadding, bottom: bottomPadding + 16),
            child: Column(
              children: [
                _buildUserInfoCard(context),
                _buildAppearanceSection(context),
                _buildAnnualReportSection(context),
                _buildMainMenu(context),
                _buildOtherOptions(context),
              ],
            ),
          ),
          // Blurred Header Layer
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildHeader(context),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final blurService = BlurEffectService();

    return ValueListenableBuilder<bool>(
      valueListenable: blurService.enabledNotifier,
      builder: (context, isBlurEnabled, _) {
        Widget content = Container(
          height: 56 + MediaQuery.of(context).padding.top,
          padding: EdgeInsets.only(
            top: MediaQuery.of(context).padding.top,
            left: 16,
            right: 16,
          ),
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
          child: Row(
            children: [
              Text(
                '我的',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: context.textPrimaryColor,
                ),
              ),
              const Spacer(),
              const ThemeModeToggleButton(),
            ],
          ),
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

  Widget _buildUserInfoCard(BuildContext context) {
    if (_isLoading) {
      return _buildUserInfoSkeleton(context);
    }

    if (_user == null) {
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: context.surfaceColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Text(
            '加载用户信息失败',
            style: TextStyle(
              fontSize: 14,
              color: context.textSecondaryColor,
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0xFF1E3A8A), Color(0xFF2563EB)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB).withOpacity(0.25),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () async {
            final result = await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => EditProfilePage(
                  apiService: widget.apiService,
                  initialUser: _user!,
                ),
              ),
            );
            if (result == true) {
              _loadUser();
            }
          },
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _buildAvatar(context),
                const SizedBox(width: 14),
                Expanded(child: _buildUserTextsAndExp(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(BuildContext context) {
    final hasAvatar = _user?.avatar.isNotEmpty ?? false;
    final defaultAvatar = DefaultAvatar(
      userId: _user?.userId,
      seed: (_user != null && _user!.phone.isNotEmpty)
          ? _user!.phone
          : _user?.name,
      width: 64,
      height: 64,
    );
    return Container(
      width: 68,
      height: 68,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withOpacity(0.85),
      ),
      child: ClipOval(
        child: hasAvatar
            ? CachedImage(
                imageUrl: _user!.avatar,
                width: 64,
                height: 64,
                fit: BoxFit.cover,
                category: CacheCategory.avatar,
                errorWidget: defaultAvatar,
              )
            : defaultAvatar,
      ),
    );
  }

  Widget _buildUserTextsAndExp(BuildContext context) {
    final name = _user?.name.isNotEmpty ?? false ? _user!.name : '匿名用户';
    final score = _user?.score ?? 0;
    final levelName = LevelUtils.getDisplayTitle(score, _user?.customTitle ?? '');
    final nextExp = LevelUtils.getNextLevelExp(score);
    final isMaxLevel = score >= 5000;
    final progress = LevelUtils.getExpProgressPercent(score);
    final intro = _user?.intro ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: 0.2,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                levelName,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const Spacer(),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: Colors.white.withOpacity(0.75),
            ),
          ],
        ),
        if (intro.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            intro,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withOpacity(0.78),
              height: 1.4,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            const Icon(Icons.bolt_rounded, size: 15, color: Colors.white),
            const SizedBox(width: 2),
            Text(
              isMaxLevel ? '$score' : '$score / $nextExp',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const Spacer(),
            Text(
              isMaxLevel ? '已满级' : '下一级 ${LevelUtils.getNextLevelName(score)}',
              style: TextStyle(
                fontSize: 10.5,
                color: Colors.white.withOpacity(0.7),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: Stack(
            children: [
              Container(height: 6, color: Colors.white.withOpacity(0.22)),
              FractionallySizedBox(
                widthFactor: progress.clamp(0.0, 1.0),
                child: Container(height: 6, color: Colors.white),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 外观与主题：快捷切换首页风格并进入主题管理。
  Widget _buildAppearanceSection(BuildContext context) {
    return AnimatedBuilder(
      animation: SkinService(),
      builder: (context, _) {
        final current = SkinService().homeStyle;
        final activeName = SkinService().activeCustomSkin?.name.trim() ?? '';
        final summary = activeName.isNotEmpty ? activeName : '默认主题';
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 4),
          decoration: BoxDecoration(
            color: context.surfaceColor,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text(
                  '外观与主题',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.textPrimaryColor,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Row(
                  children: [
                    Text(
                      '首页风格',
                      style: TextStyle(
                        fontSize: 13,
                        color: context.textSecondaryColor,
                      ),
                    ),
                    const Spacer(),
                    _homeStyleChip(context, HomeStyle.minimal, current),
                    const SizedBox(width: 6),
                    _homeStyleChip(context, HomeStyle.redbook, current),
                  ],
                ),
              ),
              Divider(
                height: 18,
                color: context.dividerColor.withValues(alpha: 0.4),
              ),
              InkWell(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          ThemeManagePage(apiService: widget.apiService),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8, right: 0),
                  child: Row(
                    children: [
                      Icon(
                        Icons.palette_outlined,
                        size: 18,
                        color: context.accentColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '主题管理',
                          style: TextStyle(
                            fontSize: 14,
                            color: context.textPrimaryColor,
                          ),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 96),
                        child: Text(
                          summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: context.textTertiaryColor,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: context.textTertiaryColor,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _homeStyleChip(
    BuildContext context,
    HomeStyle style,
    HomeStyle current,
  ) {
    final selected = style == current;
    return GestureDetector(
      onTap: () => _setHomeStyle(style),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? context.accentColor : context.backgroundColor,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? context.accentColor
                : context.dividerColor.withOpacity(0.6),
          ),
        ),
        child: Text(
          style.label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? Colors.white : context.textSecondaryColor,
          ),
        ),
      ),
    );
  }

  Future<void> _setHomeStyle(HomeStyle style) async {
    final res = await SkinService().setHomeStyle(style);
    if (!mounted) return;
    if (!res.ok) {
      SnackBarHelper.show(context, res.msg.isNotEmpty ? res.msg : '切换失败');
    }
  }

  /// 年度报告入口：独立成一组，仅在 newSSE router 规定的活动时间内展示
  Widget _buildAnnualReportSection(BuildContext context) {
    if (!AnnualReportConfig.isWithinAccessPeriod)
      return const SizedBox.shrink();
    return SettingsListGroup(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      children: [
        SettingsListItem(
          title: '年度报告',
          subtitle: '查看你的2025集市年度报告',
          leadingIcon: 'assets/icons/ic_document.svg',
          type: SettingsListItemType.navigation,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const AnnualReportPage(),
              ),
            );
          },
          isFirst: true,
          isLast: true,
        ),
      ],
    );
  }

  Widget _buildMainMenu(BuildContext context) {
    final menuItems = <Widget>[
      SettingsListItem(
        title: '币中心',
        subtitle: '余额、每日任务与币流水',
        leadingIcon: 'assets/icons/ic_coin.svg',
        type: SettingsListItemType.navigation,
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => CoinCenterPage(apiService: widget.apiService),
            ),
          );
        },
        isFirst: true,
      ),
      SettingsListItem(
        title: '浏览历史',
        leadingIcon: 'assets/icons/ic_history_view.svg',
        type: SettingsListItemType.navigation,
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => BrowseHistoryPage(apiService: widget.apiService),
            ),
          );
        },
      ),
      SettingsListItem(
        title: '我的收藏',
        leadingIcon: 'assets/icons/ic_favorite.svg',
        type: SettingsListItemType.navigation,
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => FavoritesPage(apiService: widget.apiService),
            ),
          );
        },
      ),
      SettingsListItem(
        title: '我的发帖',
        leadingIcon: 'assets/icons/ic_article.svg',
        type: SettingsListItemType.navigation,
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PostHistoryPage(apiService: widget.apiService),
            ),
          );
        },
        isLast: !_isWatchLaterEnabled,
      ),
    ];

    if (_isWatchLaterEnabled) {
      menuItems.add(
        SettingsListItem(
          title: '稍后再看',
          leadingIcon: 'assets/icons/ic_watch_later.svg',
          type: SettingsListItemType.navigation,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => WatchLaterPage(apiService: widget.apiService),
              ),
            );
          },
          isLast: true,
        ),
      );
    }

    return SettingsListGroup(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      children: menuItems,
    );
  }

  Widget _buildOtherOptions(BuildContext context) {
    return SettingsListGroup(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      children: [
        SettingsListItem(
          title: '设置',
          leadingIcon: 'assets/icons/ic_settings.svg',
          type: SettingsListItemType.navigation,
          onTap: () async {
            await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => SettingsPage(
                  apiService: widget.apiService,
                  userEmail: _user?.email ?? '',
                ),
              ),
            );
            // 从设置页面返回后，重新加载稍后再看状态
            _loadWatchLaterStatus();
          },
          isFirst: true,
        ),
        SettingsListItem(
          title: '检查更新',
          subtitle: _updateChecking
              ? '正在检查…'
              : (_updateHint.isNotEmpty
                  ? _updateHint
                  : (_appVersionLabel.isEmpty
                      ? '检查是否有新版本'
                      : '当前版本 v$_appVersionLabel')),
          leadingIcon: 'assets/icons/ic_update.svg',
          type: SettingsListItemType.navigation,
          onTap: _handleCheckUpdate,
        ),
        SettingsListItem(
          title: '反馈',
          leadingIcon: 'assets/icons/ic_feedback.svg',
          type: SettingsListItemType.navigation,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => FeedbackPage(apiService: widget.apiService),
              ),
            );
          },
          isLast: true,
        ),
      ],
    );
  }

  Widget _buildUserInfoSkeleton(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 头像骨架
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.backgroundColor,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 用户名和等级骨架
                Row(
                  children: [
                    Container(
                      width: 100,
                      height: 18,
                      decoration: BoxDecoration(
                        color: context.backgroundColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 40,
                      height: 14,
                      decoration: BoxDecoration(
                        color: context.backgroundColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // 经验文本骨架
                Container(
                  width: 120,
                  height: 12,
                  decoration: BoxDecoration(
                    color: context.backgroundColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 4),
                // 经验条骨架
                Container(
                  width: double.infinity,
                  height: 6,
                  decoration: BoxDecoration(
                    color: context.backgroundColor,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 4),
                // 下一级文本骨架
                Container(
                  width: 80,
                  height: 12,
                  decoration: BoxDecoration(
                    color: context.backgroundColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
