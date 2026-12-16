import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/models/badge_model.dart';
import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/core/models/user_model.dart';
import 'package:sse_market_x/core/services/storage_service.dart';
import 'package:sse_market_x/core/services/worn_badge_service.dart';
import 'package:sse_market_x/core/utils/level_utils.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/shared/components/badges/worn_badge_image.dart';
import 'package:sse_market_x/shared/components/media/cached_image.dart';
import 'package:sse_market_x/shared/components/media/default_avatar.dart';
import 'package:sse_market_x/shared/components/loading/skeleton_loader.dart';
import 'package:sse_market_x/shared/components/utils/snackbar_helper.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';
import 'package:sse_market_x/shared/components/cards/post_card.dart';
import 'package:sse_market_x/views/chat/chat_detail_page.dart';
import 'package:sse_market_x/views/post/post_detail_page.dart';
import 'package:sse_market_x/views/profile/edit_profile_page.dart';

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

  // 主页动态（历史发帖）
  static const int _profilePageSize = 10;
  final ScrollController _scrollController = ScrollController();
  List<PostModel> _profilePosts = <PostModel>[];
  bool _profilePostsLoading = false;
  bool _profileHasMore = true;
  int _profileOffset = 0;
  int _profileTotal = 0;
  bool _profilePostsStarted = false;

  bool get _showPostHistory {
    final user = _user;
    if (user == null || user.userId <= 0) return false;
    if (_isSelf) return true;
    return !user.hideProfilePosts;
  }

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
    _scrollController.addListener(_onProfileScroll);
    _loadUserInfo();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onProfileScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onProfileScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 240) {
      _loadMoreProfilePosts();
    }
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
        _resetAndLoadProfilePosts();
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
        _resetAndLoadProfilePosts();
      }
    }
  }

  Future<void> _resetAndLoadProfilePosts() async {
    if (!mounted) return;
    setState(() {
      _profilePosts = <PostModel>[];
      _profileOffset = 0;
      _profileTotal = 0;
      _profileHasMore = true;
      _profilePostsLoading = false;
      _profilePostsStarted = true;
    });
    if (!_showPostHistory) return;
    final userId = _user?.userId ?? 0;
    if (userId <= 0) return;
    final total = await widget.apiService.fetchUserProfilePostNum(userId);
    if (!mounted) return;
    setState(() => _profileTotal = total);
    if (total == 0) {
      setState(() => _profileHasMore = false);
      return;
    }
    await _loadMoreProfilePosts();
  }

  Future<void> _loadMoreProfilePosts() async {
    if (_profilePostsLoading || !_profileHasMore || !_showPostHistory) return;
    final userId = _user?.userId ?? 0;
    if (userId <= 0) return;
    setState(() => _profilePostsLoading = true);
    final batch = await widget.apiService.fetchUserProfilePosts(
      targetUserID: userId,
      limit: _profilePageSize,
      offset: _profileOffset,
    );
    if (!mounted) return;
    setState(() {
      _profilePosts = <PostModel>[..._profilePosts, ...batch];
      _profileOffset += batch.length;
      _profilePostsLoading = false;
      _profileHasMore = batch.length >= _profilePageSize &&
          (_profileTotal <= 0 || _profilePosts.length < _profileTotal);
    });
  }

  void _openProfilePost(PostModel post) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PostDetailPage(
          postId: post.id,
          apiService: widget.apiService,
          initialPost: post,
        ),
      ),
    );
  }

  Widget _buildProfilePostsSection() {
    final isSelf = _isSelf;
    if (!_showPostHistory) {
      return Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
        decoration: BoxDecoration(
          color: context.surfaceColor,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            Icon(Icons.visibility_off_outlined,
                size: 32, color: context.textTertiaryColor),
            const SizedBox(height: 8),
            Text(
              '发帖记录已隐藏',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: context.textPrimaryColor,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '该用户关闭了动态展示',
              style: TextStyle(fontSize: 12, color: context.textTertiaryColor),
            ),
          ],
        ),
      );
    }
    final title = isSelf ? '我的动态' : 'TA 的动态';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: context.accentColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.dynamic_feed_rounded,
                  size: 16,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: context.textPrimaryColor,
                ),
              ),
              if (_profileTotal > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: context.surfaceColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$_profileTotal 条',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: context.textSecondaryColor,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (!_profilePostsStarted ||
            (_profilePostsLoading && _profilePosts.isEmpty))
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else if (_profilePosts.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 28),
            decoration: BoxDecoration(
              color: context.surfaceColor,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                Icon(Icons.notes_rounded,
                    size: 32, color: context.textTertiaryColor),
                const SizedBox(height: 8),
                Text(
                  '还没有帖子',
                  style:
                      TextStyle(fontSize: 13, color: context.textTertiaryColor),
                ),
              ],
            ),
          )
        else ...[
          for (final post in _profilePosts)
            PostCard(
              post: post,
              isDense: true,
              onTap: () => _openProfilePost(post),
              onLikeTap: () => widget.apiService
                  .likePost(post.id, StorageService().user?.phone ?? ''),
            ),
          if (_profilePostsLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          if (_profileHasMore && !_profilePostsLoading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Center(
                child: TextButton(
                  onPressed: _loadMoreProfilePosts,
                  child: const Text('加载更多', style: TextStyle(fontSize: 13)),
                ),
              ),
            )
          else if (!_profileHasMore && _profilePosts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Center(
                child: Text(
                  '已经到底啦',
                  style: TextStyle(
                      fontSize: 12, color: context.textTertiaryColor),
                ),
              ),
            ),
        ],
      ],
    );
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
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        automaticallyImplyLeading: false,
        leading: widget.isEmbedded
            ? null
            : IconButton(
                icon: Icon(Icons.arrow_back_ios_new_rounded,
                    size: 18, color: context.textPrimaryColor),
                onPressed: () => Navigator.of(context).pop(),
              ),
        title: Text(
          '个人主页',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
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
                  controller: _scrollController,
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Column(
                    children: [
                      _buildBanner(),
                      Transform.translate(
                        offset: const Offset(0, -24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              child: Column(
                                children: [
                                  _buildUserInfoCard(context),
                                  if (_user != null && _user!.userId > 0) ...[
                                    const SizedBox(height: 10),
                                    _buildBadgeWall(),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            if (_user != null && _user!.userId > 0)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                child: _buildProfilePostsSection(),
                              ),
                          ],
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
          colors: [Color(0xFF1D4ED8), Color(0xFF2563EB), Color(0xFF38BDF8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -34,
            top: -34,
            child: Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withOpacity(0.09),
              ),
            ),
          ),
          Positioned(
            left: -28,
            bottom: -46,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withOpacity(0.07),
              ),
            ),
          ),
        ],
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
    final clampedRatio = url.isEmpty
        ? 3.0
        : (ratio > 0 ? ratio.clamp(2.0, 3.0) : 2.6);
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
      child: AspectRatio(
        aspectRatio: clampedRatio.toDouble(),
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
                              backgroundColor: context.accentColor,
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
                        activeColor: context.accentColor,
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
                                backgroundColor: context.accentColor,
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
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(context.isDark ? 0.28 : 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withOpacity(0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  size: 16,
                  color: Color(0xFFD97706),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '勋章墙',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: context.textPrimaryColor,
                ),
              ),
              if (displayed.isNotEmpty) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: context.backgroundColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${displayed.length}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: context.textSecondaryColor,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              if (isSelf && state != null)
                GestureDetector(
                  onTap: _openBadgeManager,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: context.accentColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.tune_rounded,
                            size: 13, color: AppColors.primary),
                        SizedBox(width: 3),
                        Text(
                          '管理',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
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
            Row(
              children: [
                Icon(Icons.emoji_events_outlined,
                    size: 18, color: context.textTertiaryColor),
                const SizedBox(width: 6),
                Text(
                  isSelf && state == null ? '勋章加载失败' : '还没有获得勋章',
                  style: TextStyle(
                      fontSize: 12, color: context.textTertiaryColor),
                ),
              ],
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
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
        width: 64,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: context.backgroundColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: context.dividerColor.withOpacity(0.35),
                ),
              ),
              child: CachedImage(
                imageUrl: badge.imageURL,
                width: 42,
                height: 42,
                fit: BoxFit.contain,
                category: CacheCategory.other,
                errorWidget: Icon(
                  Icons.workspace_premium_outlined,
                  size: 38,
                  color: context.textTertiaryColor,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              badge.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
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
                            backgroundColor: context.accentColor,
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
    final user = _user!;
    final score = user.score;
    final nextExp = LevelUtils.getNextLevelExp(score);
    final isMaxLevel = score >= 5000;
    final progress = LevelUtils.getExpProgressPercent(score);
    final levelName = LevelUtils.getDisplayTitle(score, user.customTitle);
    final levelColor = LevelUtils.getLevelColor(score);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(context.isDark ? 0.32 : 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildAvatar(),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            user.name.isNotEmpty ? user.name : '匿名用户',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: context.textPrimaryColor,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        WornBadgeImage(userId: user.userId, size: 20),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _buildPill(
                          text: levelName,
                          color: levelColor,
                          icon: Icons.workspace_premium_rounded,
                        ),
                        if (user.identity == 'teacher')
                          _buildPill(
                            text: '教师',
                            color:
                                LevelUtils.getIdentityBackgroundColor('teacher'),
                            icon: Icons.school_rounded,
                          ),
                        if (user.identity == 'organization')
                          _buildPill(
                            text: '组织',
                            color: LevelUtils.getIdentityBackgroundColor(
                                'organization'),
                            icon: Icons.verified_rounded,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      user.intro.isNotEmpty ? user.intro : '这个人很懒，还没有写简介',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: user.intro.isNotEmpty
                            ? context.textSecondaryColor
                            : context.textTertiaryColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: _buildCompactActionButton(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(
              color: context.backgroundColor,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.bolt_rounded,
                        size: 16, color: AppColors.primary),
                    const SizedBox(width: 4),
                    Text(
                      '经验值',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.textSecondaryColor,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      isMaxLevel ? '$score' : '$score / $nextExp',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: context.textPrimaryColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: Stack(
                    children: [
                      Container(
                        height: 8,
                        color: context.dividerColor.withOpacity(0.45),
                      ),
                      FractionallySizedBox(
                        widthFactor: progress.clamp(0.0, 1.0),
                        child: Container(
                          height: 8,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFF2563EB), Color(0xFF38BDF8)],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isMaxLevel
                      ? '已达到最高等级'
                      : '下一级：${LevelUtils.getNextLevelName(score)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: context.textTertiaryColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPill({
    required String text,
    required Color color,
    IconData? icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatar() {
    final hasAvatar = _user!.avatar.isNotEmpty;
    final defaultAvatar = DefaultAvatar(
      userId: _user?.userId,
      seed: (_user != null && _user!.phone.isNotEmpty)
          ? _user!.phone
          : _user?.name,
      width: 70,
      height: 70,
    );
    return SizedBox(
      width: 76,
      height: 76,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [Color(0xFF60A5FA), Color(0xFF2563EB)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          Positioned(
            left: 3,
            top: 3,
            right: 3,
            bottom: 3,
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.surfaceColor,
              ),
              child: ClipOval(
                child: hasAvatar
                    ? CachedImage(
                        imageUrl: _user!.avatar,
                        width: 70,
                        height: 70,
                        fit: BoxFit.cover,
                        category: CacheCategory.avatar,
                        errorWidget: defaultAvatar,
                      )
                    : defaultAvatar,
              ),
            ),
          ),
          if (_user!.identity == 'teacher' ||
              _user!.identity == 'organization')
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: LevelUtils.getIdentityBackgroundColor(_user!.identity),
                  shape: BoxShape.circle,
                  border: Border.all(color: context.surfaceColor, width: 2),
                ),
                child: Icon(
                  _user!.identity == 'teacher'
                      ? Icons.school_rounded
                      : Icons.verified_rounded,
                  size: 11,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCompactActionButton() {
    final isSelf = _isSelf;
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          color: context.accentColor,
          borderRadius: BorderRadius.circular(999),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: isSelf ? _handleEditProfile : _handleStartChat,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isSelf
                      ? Icons.edit_outlined
                      : Icons.chat_bubble_outline_rounded,
                  size: 14,
                  color: Colors.white,
                ),
                const SizedBox(width: 4),
                Text(
                  isSelf ? '编辑' : '私信',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleEditProfile() async {
    final user = _user;
    if (user == null) return;
    final result = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EditProfilePage(
          apiService: widget.apiService,
          initialUser: user,
        ),
      ),
    );
    if (result == true) {
      _loadUserInfo();
    }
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
