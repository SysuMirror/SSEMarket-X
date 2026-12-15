import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/models/badge_model.dart';
import 'package:sse_market_x/core/models/user_model.dart';
import 'package:sse_market_x/core/services/storage_service.dart';
import 'package:sse_market_x/core/services/worn_badge_service.dart';
import 'package:sse_market_x/core/utils/level_utils.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/shared/components/badges/worn_badge_image.dart';
import 'package:sse_market_x/shared/components/media/cached_image.dart';
import 'package:sse_market_x/shared/components/loading/skeleton_loader.dart';
import 'package:sse_market_x/shared/components/utils/snackbar_helper.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';
import 'package:sse_market_x/views/chat/chat_detail_page.dart';

class UserProfilePage extends StatefulWidget {
  final ApiService apiService;
  final int userId;
  final String? userPhone;
  final bool isEmbedded;
  final Function(UserModel user)? onStartChat;

  const UserProfilePage({
    super.key,
    required this.apiService,
    required this.userId,
    this.userPhone,
    this.isEmbedded = false,
    this.onStartChat,
  });

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  UserModel? _user;
  bool _isLoading = true;
  MyBadges? _myBadges;
  MyBadges? _publicBadges;
  bool _badgesLoading = false;

  // 主页栏板背景：图片原始宽高比缓存（url -> ratio）
  final Map<String, double> _bannerRatioCache = <String, double>{};
  double _bannerRatio = 0;
  String _bannerRatioUrl = '';

  bool get _isSelf {
    final current = StorageService().user;
    return current != null &&
        _user != null &&
        _user!.userId > 0 &&
        current.userId == _user!.userId;
  }

  @override
  void initState() {
    super.initState();
    _loadUserInfo();
  }

  Future<void> _loadUserInfo() async {
    if (widget.userPhone != null && widget.userPhone!.isNotEmpty) {
      // Use phone to get detailed info if available
      final user =
          await widget.apiService.getDetailedUserInfo(widget.userPhone!);
      if (mounted) {
        setState(() {
          _user = user;
          _isLoading = false;
        });
        _loadBadges();
      }
    } else {
      // Use ID to get detailed info
      final user = await widget.apiService.getInfoById(widget.userId);
      if (mounted) {
        setState(() {
          _user = user;
          _isLoading = false;
        });
        _loadBadges();
      }
    }
  }

  Future<void> _loadBadges() async {
    final id = _user?.userId ?? 0;
    if (id <= 0) return;
    final isSelf = _isSelf;
    setState(() => _badgesLoading = true);
    final data = isSelf
        ? await widget.apiService.fetchMyBadges()
        : await widget.apiService.fetchUserBadges(id);
    if (!mounted) return;
    setState(() {
      if (isSelf) {
        _myBadges = data;
      } else {
        _publicBadges = data;
      }
      _badgesLoading = false;
    });
    if (isSelf && data != null) {
      final worn = data.wornBadge;
      WornBadgeService().prime(
        id,
        worn == null
            ? null
            : WornBadge(
                userID: id,
                badgeID: worn.badgeID,
                name: worn.name,
                imageURL: worn.imageURL,
              ),
      );
    }
  }

  void _handleStartChat() {
    if (_user == null) return;

    final currentUser = StorageService().user;
    if (currentUser?.userId == _user!.userId) {
      SnackBarHelper.show(context, '不能和自己聊天哦');
      return;
    }

    if (widget.onStartChat != null) {
      widget.onStartChat!(_user!);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatDetailPage(
            apiService: widget.apiService,
            targetUser: _user!,
            isEmbedded: false,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.backgroundColor,
      appBar: AppBar(
        backgroundColor: context.surfaceColor,
        elevation: 0,
        automaticallyImplyLeading: false,
        leading: widget.isEmbedded
            ? null
            : IconButton(
                icon: Icon(Icons.arrow_back, color: context.textPrimaryColor),
                onPressed: () => Navigator.of(context).pop(),
              ),
        title: Text(
          '用户详情',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: context.textPrimaryColor,
          ),
        ),
        centerTitle: false,
        titleSpacing: 0,
      ),
      body: _isLoading
          ? _buildProfileSkeleton()
          : _user == null || _user!.userId == 0
              ? const Center(child: Text('获取用户信息失败'))
              : SingleChildScrollView(
                  child: Column(
                    children: [
                      _buildBanner(),
                      _buildUserInfoCard(context),
                      if (_user != null && _user!.userId > 0)
                        _buildBadgeWall(),
                      const SizedBox(height: 24),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton.icon(
                            onPressed: _handleStartChat,
                            icon: const Icon(Icons.chat_bubble_outline,
                                color: Colors.white),
                            label: const Text(
                              '发私信',
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 0,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }

  // ===== 主页栏板背景（对齐 web UserProfileView） =====

  Future<void> _probeBannerRatio(String url) async {
    if (url.isEmpty) return;
    try {
      ImageProvider provider;
      if (kIsWeb) {
        provider = NetworkImage(url);
      } else {
        // 复用本地缓存文件探测宽高比，避免与 CachedImage 重复下载
        final file = await MediaCacheService().getOrDownload(
          url,
          category: CacheCategory.other,
        );
        provider = file != null ? FileImage(file) : NetworkImage(url);
      }
      final stream = provider.resolve(ImageConfiguration.empty);
      late ImageStreamListener listener;
      listener = ImageStreamListener((info, _) {
        stream.removeListener(listener);
        final ratio = info.image.width / info.image.height;
        if (!ratio.isFinite || ratio <= 0) return;
        _bannerRatioCache[url] = ratio;
        if (mounted && (_user?.profileBannerUrl.trim() ?? '') == url) {
          setState(() => _bannerRatio = ratio);
        }
      }, onError: (_, __) {
        stream.removeListener(listener);
      });
      stream.addListener(listener);
    } catch (_) {
      // 探测失败时保持默认 16:9，不影响背景图展示
    }
  }

  Widget _defaultBanner() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1E3A5F), Color(0xFF2B5A8C), Color(0xFF3B78B0)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );
  }

  Widget _imageBanner(String url) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: SizedBox.expand(
            child: CachedImage(
              imageUrl: url,
              fit: BoxFit.cover,
              category: CacheCategory.other,
              errorWidget: _defaultBanner(),
            ),
          ),
        ),
        SizedBox.expand(
          child: CachedImage(
            imageUrl: url,
            fit: BoxFit.contain,
            category: CacheCategory.other,
            errorWidget: const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }

  Widget _buildBanner() {
    final user = _user;
    if (user == null) return const SizedBox.shrink();
    final url = user.profileBannerUrl.trim();
    final opacity = user.profileBannerOpacity.clamp(0, 100) / 100.0;
    if (url.isNotEmpty && !_bannerRatioCache.containsKey(url)) {
      if (_bannerRatioUrl != url) {
        _bannerRatioUrl = url;
        _bannerRatio = 0;
        WidgetsBinding.instance.addPostFrameCallback((_) => _probeBannerRatio(url));
      }
    }
    final ratio = url.isEmpty
        ? 0.0
        : (_bannerRatioCache[url] ?? _bannerRatio);
    final clampedRatio = ratio > 0 ? ratio.clamp(1.5, 2.6) : 16 / 9;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AspectRatio(
          aspectRatio: clampedRatio,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: url.isEmpty ? 1.0 : opacity,
                child: url.isEmpty ? _defaultBanner() : _imageBanner(url),
              ),
              if (_isSelf)
                Positioned(
                  top: 8,
                  right: 8,
                  child: GestureDetector(
                    onTap: _openBannerSettings,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.45),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.image_outlined,
                              size: 13, color: Colors.white),
                          SizedBox(width: 4),
                          Text(
                            '设置背景',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.white,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openBannerSettings() async {
    final user = _user;
    if (user == null) return;
    var draftUrl = user.profileBannerUrl.trim();
    var draftOpacity = user.profileBannerOpacity.clamp(0, 100);
    var uploading = false;
    var saving = false;
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.surfaceColor,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            Future<void> pickAndUpload() async {
              final picker = ImagePicker();
              final file = await picker.pickImage(
                source: ImageSource.gallery,
                maxWidth: 1920,
                imageQuality: 85,
              );
              if (file == null) return;
              setSheetState(() => uploading = true);
              try {
                final bytes = await file.readAsBytes();
                final name =
                    file.name.isNotEmpty ? file.name : 'profile_banner.jpg';
                final url = await widget.apiService.uploadPhoto(bytes, name);
                if (!mounted) return;
                if (url != null && url.trim().isNotEmpty) {
                  setSheetState(() {
                    draftUrl = url.trim();
                    uploading = false;
                  });
                } else {
                  setSheetState(() => uploading = false);
                  SnackBarHelper.show(context, '上传失败，请稍后重试');
                }
              } catch (e) {
                if (mounted) {
                  setSheetState(() => uploading = false);
                  SnackBarHelper.show(context, '上传失败，请稍后重试');
                }
              }
            }

            return SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                    bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            '主页背景',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: context.textPrimaryColor,
                            ),
                          ),
                          const Spacer(),
                          if (!saving && !uploading)
                            IconButton(
                              onPressed: () =>
                                  Navigator.of(sheetContext).pop(false),
                              icon: Icon(Icons.close,
                                  size: 20, color: context.textSecondaryColor),
                            ),
                        ],
                      ),
                      Text(
                        '上传图床上图片；拖动不透明度时上方栏板实时预览，访客看到的是同一效果。',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.textSecondaryColor,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Opacity(
                                opacity: draftOpacity / 100.0,
                                child: draftUrl.isEmpty
                                    ? _defaultBanner()
                                    : _imageBanner(draftUrl),
                              ),
                              if (draftUrl.isEmpty)
                                const Center(
                                  child: Text(
                                    '默认渐变背景',
                                    style: TextStyle(
                                        fontSize: 12, color: Colors.white70),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ElevatedButton.icon(
                            onPressed: (uploading || saving)
                                ? null
                                : pickAndUpload,
                            icon: uploading
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.upload_outlined, size: 16),
                            label: Text(
                              uploading
                                  ? '上传中…'
                                  : (draftUrl.isNotEmpty ? '更换图片' : '上传图片'),
                              style: const TextStyle(fontSize: 13),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                          if (draftUrl.isNotEmpty)
                            TextButton(
                              onPressed: (uploading || saving)
                                  ? null
                                  : () => setSheetState(() => draftUrl = ''),
                              child: const Text('移除图片',
                                  style: TextStyle(fontSize: 13)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Text(
                            '背景不透明度',
                            style: TextStyle(
                                fontSize: 13, color: context.textPrimaryColor),
                          ),
                          const Spacer(),
                          Text(
                            '$draftOpacity%',
                            style: TextStyle(
                                fontSize: 12,
                                color: context.textSecondaryColor),
                          ),
                        ],
                      ),
                      Slider(
                        value: draftOpacity.toDouble(),
                        min: 0,
                        max: 100,
                        divisions: 100,
                        activeColor: AppColors.primary,
                        onChanged: saving
                            ? null
                            : (v) => setSheetState(
                                () => draftOpacity = v.round()),
                      ),
                      Text(
                        '横图效果最好（3:2 ~ 2.6:1），图片会按原比例完整显示，不会裁掉主体；竖图两侧自动用模糊底衬补足。支持 JPG / PNG / WebP，≤15MB。',
                        style: TextStyle(
                          fontSize: 11,
                          color: context.textTertiaryColor,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: (uploading || saving)
                                  ? null
                                  : () =>
                                      Navigator.of(sheetContext).pop(false),
                              child: const Text('取消'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: (uploading || saving)
                                  ? null
                                  : () async {
                                      setSheetState(() => saving = true);
                                      final res = await widget.apiService
                                          .saveProfileBanner(
                                        draftUrl.trim(),
                                        draftOpacity,
                                      );
                                      if (!mounted) return;
                                      if (res.ok) {
                                        setState(() {
                                          _user = _user!.copyWith(
                                            profileBannerUrl: res.url,
                                            profileBannerOpacity: res.opacity,
                                          );
                                        });
                                        Navigator.of(sheetContext).pop(true);
                                        SnackBarHelper.show(context, res.msg);
                                      } else {
                                        setSheetState(() => saving = false);
                                        SnackBarHelper.show(context, res.msg);
                                      }
                                    },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: saving
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Text('保存'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// 勋章墙：本人展示全部已获得（按其主页展示偏好过滤），他人按服务端过滤结果。
  Widget _buildBadgeWall() {
    final isSelf = _isSelf;
    final state = isSelf ? _myBadges : _publicBadges;
    final displayed = state == null
        ? const <BadgeModel>[]
        : (isSelf ? state.displayedBadges : state.badges);
    if (!isSelf && !_badgesLoading && displayed.isEmpty) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.military_tech_outlined,
                  size: 18, color: context.textSecondaryColor),
              const SizedBox(width: 6),
              Text(
                '勋章墙',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: context.textPrimaryColor,
                ),
              ),
              const Spacer(),
              if (isSelf && state != null)
                TextButton(
                  onPressed: _openBadgeManager,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 30),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('管理', style: TextStyle(fontSize: 13)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (_badgesLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (displayed.isEmpty)
            Text(
              isSelf && state == null ? '勋章加载失败' : '还没有获得勋章',
              style: TextStyle(fontSize: 12, color: context.textTertiaryColor),
            )
          else
            Wrap(
              spacing: 14,
              runSpacing: 12,
              children: [for (final b in displayed) _buildBadgeTile(b)],
            ),
        ],
      ),
    );
  }

  Widget _buildBadgeTile(BadgeModel badge) {
    return Tooltip(
      message: badge.description.isNotEmpty
          ? '${badge.name}：${badge.description}'
          : badge.name,
      child: SizedBox(
        width: 56,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CachedImage(
              imageUrl: badge.imageURL,
              width: 44,
              height: 44,
              fit: BoxFit.contain,
              category: CacheCategory.other,
              errorWidget: Icon(
                Icons.workspace_premium_outlined,
                size: 40,
                color: context.textTertiaryColor,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              badge.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                color: context.textSecondaryColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openBadgeManager() async {
    final state = _myBadges;
    if (state == null || state.badges.isEmpty) {
      SnackBarHelper.show(context, '还没有获得勋章');
      return;
    }
    var draftWorn = state.wornBadgeId;
    List<int>? draftProfile = state.profileBadgeIds == null
        ? null
        : List<int>.from(state.profileBadgeIds!);
    var saving = false;
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.surfaceColor,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final isProfileSelected =
                (int id) => draftProfile == null || draftProfile!.contains(id);
            final sectionTitleStyle = TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.textPrimaryColor,
            );
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(sheetContext).size.height * 0.72,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                      child: Row(
                        children: [
                          Text(
                            '管理勋章',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: context.textPrimaryColor,
                            ),
                          ),
                          const Spacer(),
                          if (!saving)
                            IconButton(
                              onPressed: () =>
                                  Navigator.of(sheetContext).pop(false),
                              icon: Icon(Icons.close,
                                  size: 20, color: context.textSecondaryColor),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        children: [
                          Text('对外挂载（显示在昵称旁）',
                              style: sectionTitleStyle),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                label: const Text('不挂',
                                    style: TextStyle(fontSize: 12)),
                                selected: draftWorn == 0,
                                onSelected: saving
                                    ? null
                                    : (_) =>
                                        setSheetState(() => draftWorn = 0),
                              ),
                              for (final b in state.badges)
                                ChoiceChip(
                                  avatar: CachedImage(
                                    imageUrl: b.imageURL,
                                    width: 20,
                                    height: 20,
                                    fit: BoxFit.contain,
                                    category: CacheCategory.other,
                                    errorWidget: const SizedBox.shrink(),
                                  ),
                                  label: Text(b.name,
                                      style: const TextStyle(fontSize: 12)),
                                  selected: draftWorn == b.badgeID,
                                  onSelected: saving
                                      ? null
                                      : (_) => setSheetState(
                                          () => draftWorn = b.badgeID),
                                ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          Text('个人主页展示', style: sectionTitleStyle),
                          const SizedBox(height: 4),
                          Text(
                            '点击切换是否在主页勋章墙展示',
                            style: TextStyle(
                              fontSize: 11,
                              color: context.textTertiaryColor,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final b in state.badges)
                                FilterChip(
                                  label: Text(b.name,
                                      style: const TextStyle(fontSize: 12)),
                                  selected: isProfileSelected(b.badgeID),
                                  onSelected: saving
                                      ? null
                                      : (selected) {
                                          setSheetState(() {
                                            if (draftProfile == null) {
                                              draftProfile = state.badges
                                                  .map((e) => e.badgeID)
                                                  .where((id) =>
                                                      id != b.badgeID)
                                                  .toList();
                                            } else if (selected) {
                                              draftProfile = <int>[
                                                ...draftProfile!,
                                                b.badgeID,
                                              ];
                                            } else {
                                              draftProfile = draftProfile!
                                                  .where((id) =>
                                                      id != b.badgeID)
                                                  .toList();
                                            }
                                          });
                                        },
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: ElevatedButton(
                          onPressed: saving
                              ? null
                              : () async {
                                  setSheetState(() => saving = true);
                                  final res = await widget.apiService
                                      .saveBadgePreferences(
                                    wornBadgeId: draftWorn,
                                    profileBadgeIds: draftProfile,
                                  );
                                  if (!mounted) return;
                                  if (res.ok) {
                                    final next = res.data;
                                    if (next != null) {
                                      setState(() => _myBadges = next);
                                      final worn = next.wornBadge;
                                      final uid = _user?.userId ?? 0;
                                      WornBadgeService().prime(
                                        uid,
                                        worn == null
                                            ? null
                                            : WornBadge(
                                                userID: uid,
                                                badgeID: worn.badgeID,
                                                name: worn.name,
                                                imageURL: worn.imageURL,
                                              ),
                                      );
                                    }
                                    Navigator.of(sheetContext).pop(true);
                                    SnackBarHelper.show(context, res.msg);
                                  } else {
                                    setSheetState(() => saving = false);
                                    SnackBarHelper.show(context, res.msg);
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  '保存',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildUserInfoCard(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildAvatar(),
          const SizedBox(width: 16),
          Expanded(child: _buildUserTextsAndExp()),
        ],
      ),
    );
  }

  Widget _buildAvatar() {
    final hasAvatar = _user!.avatar.isNotEmpty;
    final defaultAvatar = SvgPicture.asset(
      'assets/icons/default_avatar.svg',
      fit: BoxFit.cover,
    );
    return SizedBox(
      width: 64,
      height: 64,
      child: Stack(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.backgroundColor,
            ),
            clipBehavior: Clip.antiAlias,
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
          if (_user!.identity == 'teacher' || _user!.identity == 'organization')
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: LevelUtils.getIdentityBackgroundColor(_user!.identity),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildUserTextsAndExp() {
    final score = _user!.score;
    final levelName = LevelUtils.getDisplayTitle(score, _user?.customTitle ?? '');
    final nextExp = LevelUtils.getNextLevelExp(score);
    final progress = LevelUtils.getExpProgressPercent(score);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              _user!.name,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: context.textPrimaryColor,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              levelName,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: LevelUtils.getLevelColor(score),
              ),
            ),
            if (_user!.userId > 0) ...[
              const SizedBox(width: 4),
              WornBadgeImage(userId: _user!.userId, size: 18),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text(
          _user!.intro.isNotEmpty ? _user!.intro : '暂无简介',
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            color: context.textSecondaryColor,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 12),
        // Experience Bar
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 6,
            backgroundColor: context.dividerColor,
            valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFF4D4D)),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '经验：$score / $nextExp',
          style: TextStyle(fontSize: 12, color: context.textSecondaryColor),
        ),
      ],
    );
  }

  /// 用户资料骨架屏
  Widget _buildProfileSkeleton() {
    return SingleChildScrollView(
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: context.surfaceColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonLoader(
                  width: 64,
                  height: 64,
                  borderRadius: BorderRadius.circular(32),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 用户名和等级
                      Row(
                        children: [
                          SkeletonLoader(
                            width: 100,
                            height: 18,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          const SizedBox(width: 6),
                          SkeletonLoader(
                            width: 40,
                            height: 14,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // 简介 - 两行
                      SkeletonLoader(
                        width: double.infinity,
                        height: 13,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      const SizedBox(height: 4),
                      SkeletonLoader(
                        width: MediaQuery.of(context).size.width * 0.5,
                        height: 13,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      const SizedBox(height: 12),
                      // 经验条
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: SkeletonLoader(
                          width: double.infinity,
                          height: 6,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(height: 4),
                      SkeletonLoader(
                        width: 80,
                        height: 12,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SkeletonLoader(
              width: double.infinity,
              height: 48,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ],
      ),
    );
  }
}
