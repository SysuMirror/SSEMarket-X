import 'dart:async';
import 'package:flutter/material.dart';
import 'dart:ui';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/models/comment_model.dart';
import 'package:sse_market_x/core/models/lottery_model.dart';
import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/core/models/user_model.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/core/services/watch_later_service.dart';
import 'package:sse_market_x/core/services/blur_effect_service.dart';
import 'package:sse_market_x/core/utils/level_utils.dart';
import 'package:sse_market_x/core/utils/time_utils.dart';
import 'package:sse_market_x/shared/components/cards/comment_card.dart';
import 'package:sse_market_x/shared/components/feedback/comment_input.dart';
import 'package:sse_market_x/shared/components/loading/skeleton_loader.dart';
import 'package:sse_market_x/shared/components/markdown/latex_markdown.dart';
import 'package:sse_market_x/shared/components/media/cached_image.dart';
import 'package:sse_market_x/shared/components/media/default_avatar.dart';
import 'package:sse_market_x/shared/components/overlays/custom_dialog.dart';
import 'package:sse_market_x/shared/components/overlays/reply_modal.dart';
import 'package:sse_market_x/shared/components/overlays/share_modal.dart';
import 'package:sse_market_x/shared/components/presence/presence_badge.dart';
import 'package:sse_market_x/shared/components/coin/coin_throw_dialog.dart';
import 'package:sse_market_x/core/models/coin_model.dart';
import 'package:sse_market_x/shared/components/utils/snackbar_helper.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';
import 'package:sse_market_x/views/profile/user_profile_page.dart';

class PostDetailPage extends StatefulWidget {
  final int postId;
  final ApiService apiService;
  final bool isEmbedded;
  final PostModel? previewPost; // 预览模式或初始数据
  final PostModel? initialPost; // 从列表传递的初始数据（用于优化加载体验）
  final Widget? extraContent; // Displayed below content
  final Widget? topContent; // Displayed above content (below title)
  final Future<bool> Function(String content)?
      onSendComment; // Custom comment send handler
  final String postType; // 'post' or 'rating'

  // 打分帖子使用独立接口（/auth/rating/*）；为空时走普通帖子接口。
  final Future<PostModel> Function(int postId, String userPhone)? loadPost;
  final Future<List<CommentModel>> Function(int postId, String userPhone)?
      loadComments;
  final Future<bool> Function(int postId, String userPhone)? likePost;
  final Future<bool> Function(int commentId, String userPhone)? likeComment;

  const PostDetailPage({
    super.key,
    required this.postId,
    required this.apiService,
    this.isEmbedded = false,
    this.previewPost,
    this.initialPost,
    this.extraContent,
    this.topContent,
    this.onSendComment,
    this.postType = 'post',
    this.loadPost,
    this.loadComments,
    this.likePost,
    this.likeComment,
  });

  @override
  State<PostDetailPage> createState() => _PostDetailPageState();
}

class _PostDetailPageState extends State<PostDetailPage>
    with SingleTickerProviderStateMixin {
  late PostModel _post;
  UserModel _user = UserModel.empty();
  List<CommentModel> _comments = [];
  late bool _isLoading;
  bool _isCommentsLoading = false;
  late bool _isLiked;
  late int _likeCount;
  late int _coinCount;
  late int _myCoins;
  late bool _isSaved;
  bool _hasChanges = false; // 标记是否有变化需要刷新上一页
  bool _isInWatchLater = false; // 是否已添加到稍后再看
  bool _isWatchLaterEnabled = false; // 稍后再看功能是否启用
  bool _hasError = false; // 加载失败标记
  final GlobalKey _commentSectionKey = GlobalKey();

  // 滚动监听相关
  final ScrollController _scrollController = ScrollController();
  bool _showPostTitle = false;
  final WatchLaterService _watchLaterService = WatchLaterService();

  // 抽奖详情（仅抽奖帖）
  LotteryDetail? _lottery;
  Timer? _lotteryTicker;
  DateTime _lotteryNow = DateTime.now();
  DateTime? _lastLotteryRefresh;
  bool _lotterySubmitting = false;

  /// 是否是自己的帖子
  bool get _isOwnPost =>
      _post.isOwner ||
      (_user.phone.isNotEmpty && _user.phone == _post.authorPhone);

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);

    // 初始化状态 - 如果有初始数据，直接使用；否则显示 loading
    if (widget.initialPost != null) {
      _post = widget.initialPost!;
      _isLiked = widget.initialPost!.isLiked;
      _likeCount = widget.initialPost!.likeCount;
      _coinCount = widget.initialPost!.coinCount;
      _myCoins = widget.initialPost!.myCoins;
      _isSaved = widget.initialPost!.isSaved;
      _isLoading = false; // 有初始数据时不显示 loading
      _isCommentsLoading = true; // 评论正在加载，显示骨架屏
    } else {
      _post = PostModel.empty();
      _isLiked = false;
      _likeCount = 0;
      _coinCount = 0;
      _myCoins = 0;
      _isSaved = false;
      _isLoading = true; // 没有初始数据时显示 loading
      _isCommentsLoading = false; // 整个页面都在 loading，不需要单独显示评论 loading
    }

    _loadPostDetail();
  }

  Widget _buildBottomBar() {
    return ValueListenableBuilder<bool>(
      valueListenable: BlurEffectService().enabledNotifier,
      builder: (context, isBlurEnabled, _) {
        final commentLabel = '${_post.commentCount}';

        final barContent = Container(
          decoration: BoxDecoration(
            color: isBlurEnabled
                ? context.blurBackgroundColor.withOpacity(0.82)
                : context.surfaceColor,
            border: Border(
              top: BorderSide(
                color:
                    context.dividerColor.withOpacity(isBlurEnabled ? 0.3 : 0.2),
                width: 0.5,
              ),
            ),
            boxShadow: isBlurEnabled
                ? null
                : [
                    BoxShadow(
                      color:
                          Colors.black.withOpacity(context.isDark ? 0.4 : 0.06),
                      blurRadius: 12,
                      offset: const Offset(0, -2),
                    ),
                  ],
          ),
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: _isLoading ? null : _openReplyComposer,
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: context.backgroundColor,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: context.dividerColor.withOpacity(0.4),
                          width: 1,
                        ),
                      ),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '说点什么…',
                        style: TextStyle(
                          fontSize: 14,
                          color: context.textSecondaryColor,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 0),
                _buildBottomAction(
                  icon: SvgPicture.asset(
                    _isLiked
                        ? 'assets/icons/ic_like_filled.svg'
                        : 'assets/icons/ic_like.svg',
                    width: 20,
                    height: 20,
                    colorFilter: ColorFilter.mode(
                      _isLiked ? Colors.red : context.textSecondaryColor,
                      BlendMode.srcIn,
                    ),
                  ),
                  text: '$_likeCount',
                  textColor: _isLiked ? Colors.red : null,
                  onTap: _isLoading ? null : _onLikeTap,
                ),
                const SizedBox(width: 0),
                _buildBottomAction(
                  icon: Icon(
                    _isSaved ? Icons.bookmark : Icons.bookmark_border,
                    size: 22,
                    color: _isSaved
                        ? context.accentColor
                        : context.textSecondaryColor,
                  ),
                  text: _isSaved ? '已收藏' : '收藏',
                  textColor: _isSaved ? context.accentColor : null,
                  onTap: _isLoading ? null : _onSavePost,
                ),
                const SizedBox(width: 0),
                _buildBottomAction(
                  icon: SvgPicture.asset(
                    'assets/icons/ic_comment.svg',
                    width: 20,
                    height: 20,
                    colorFilter: ColorFilter.mode(
                      context.textSecondaryColor,
                      BlendMode.srcIn,
                    ),
                  ),
                  text: commentLabel,
                  onTap: _isLoading ? null : _scrollToComments,
                ),
              ],
            ),
          ),
        );

        if (isBlurEnabled) {
          return ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: barContent,
            ),
          );
        }

        return barContent;
      },
    );
  }

  Widget _buildBottomAction({
    required Widget icon,
    required String text,
    Color? textColor,
    VoidCallback? onTap,
  }) {
    final enabled = onTap != null;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 56,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(height: 4),
            Text(
              text,
              style: TextStyle(
                fontSize: 11,
                color: textColor ??
                    (enabled
                        ? context.textSecondaryColor
                        : context.textTertiaryColor),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openReplyComposer() {
    if (widget.previewPost != null) return;
    final replyToName = _post.authorName.isNotEmpty ? _post.authorName : '楼主';
    _showReplyModal(replyToName, null);
  }

  void _scrollToComments() {
    if (widget.previewPost != null) return;
    if (!_scrollController.hasClients) return;

    final sectionContext = _commentSectionKey.currentContext;
    if (sectionContext == null) return;

    final box = sectionContext.findRenderObject() as RenderBox?;
    if (box == null) return;

    final offset = box.localToGlobal(Offset.zero);
    final topPadding = MediaQuery.of(context).padding.top + kToolbarHeight;
    final target = (_scrollController.offset + offset.dy - topPadding - 16)
        .clamp(0.0, _scrollController.position.maxScrollExtent);

    _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _lotteryTicker?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant PostDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Update preview content when previewPost changes
    if (widget.previewPost != null &&
        widget.previewPost != oldWidget.previewPost) {
      setState(() {
        _post = widget.previewPost!;
      });
    }
  }

  void _onScroll() {
    const threshold = 100.0; // 滚动超过100时显示帖子标题
    final shouldShowTitle = _scrollController.offset > threshold;

    if (_showPostTitle != shouldShowTitle) {
      setState(() {
        _showPostTitle = shouldShowTitle;
      });
    }
  }

  Future<void> _loadPostDetail() async {
    // 如果没有初始数据，显示 loading
    if (widget.initialPost == null) {
      setState(() {
        _isLoading = true;
      });
    }

    try {
      if (widget.previewPost != null) {
        // Preview mode - use provided post data
        final user = await widget.apiService.getUserInfo();

        if (!mounted) return;

        setState(() {
          _user = user;
          _post = widget.previewPost!;
          _isLiked = false;
          _likeCount = 0;
          _isSaved = false;
          _isLoading = false;
        });

        // Don't load comments in preview mode
        return;
      }

      // Normal mode - fetch from API
      final user = await widget.apiService.getUserInfo();

      // 如果有初始数据，先更新用户信息，不重新获取帖子详情
      if (widget.initialPost != null && mounted) {
        setState(() {
          _user = user;
          // 保持使用初始数据，不覆盖
        });
      }

      final post = widget.loadPost != null
          ? await widget.loadPost!(widget.postId, user.phone)
          : await widget.apiService.getPostDetail(widget.postId, user.phone);

      if (!mounted) return;

      // 检查是否获取到有效的帖子数据
      if (post.id == 0) {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
        return;
      }

      // 点进详情才标记已读（默认未读），供推荐流降权轮换，静默失败。
      widget.apiService.reportRecommendationRead(widget.postId);

      // 检查稍后再看功能是否启用
      final isWatchLaterEnabled = await _watchLaterService.isEnabled();

      // 如果启用了，检查是否已添加到稍后再看
      bool isInWatchLater = false;
      if (isWatchLaterEnabled) {
        isInWatchLater = await _watchLaterService.hasPost(widget.postId);
      }

      setState(() {
        _user = user;
        _post = post;
        _isLiked = post.isLiked;
        _likeCount = post.likeCount;
        _coinCount = post.coinCount;
        _myCoins = post.myCoins;
        _isSaved = post.isSaved;
        _isWatchLaterEnabled = isWatchLaterEnabled;
        _isInWatchLater = isInWatchLater;
        _isLoading = false;
      });

      // 加载评论
      _loadComments();
      // 加载抽奖详情（仅抽奖帖）
      _loadLottery();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _hasError = true;
      });
    }
  }

  Future<void> _loadComments() async {
    if (_user.phone.isEmpty) return;

    setState(() {
      _isCommentsLoading = true;
    });

    try {
      final comments = widget.loadComments != null
          ? await widget.loadComments!(widget.postId, _user.phone)
          : await widget.apiService.getComments(
              widget.postId,
              _user.phone,
              postType: widget.postType,
            );
      if (!mounted) return;

      setState(() {
        _comments = comments.reversed.toList(); // 参考原项目，反转评论列表
        _isCommentsLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isCommentsLoading = false;
      });
    }
  }

  Future<void> _onLikeTap() async {
    if (_isLoading) return;

    // 乐观更新 UI
    final wasLiked = _isLiked;
    final oldCount = _likeCount;

    setState(() {
      _isLiked = !_isLiked;
      _likeCount = _isLiked
          ? _likeCount + 1
          : (_likeCount - 1).clamp(0, double.infinity).toInt();
    });

    try {
      final success = widget.likePost != null
          ? await widget.likePost!(_post.id, _user.phone)
          : await widget.apiService.likePost(_post.id, _user.phone);

      if (success) {
        _hasChanges = true; // 标记有变化
      } else if (mounted) {
        // 回滚
        setState(() {
          _isLiked = wasLiked;
          _likeCount = oldCount;
        });
      }
    } catch (e) {
      if (!mounted) return;
      // 回滚
      setState(() {
        _isLiked = wasLiked;
        _likeCount = oldCount;
      });
    }
  }

  /// 分享帖子
  void _onSharePost() {
    if (_isLoading) return;

    final authorName = _post.authorName.isNotEmpty ? _post.authorName : '匿名用户';

    showShareModal(
      context: context,
      postId: _post.id,
      postTitle: _post.title,
      postContent: _post.content,
      authorName: authorName,
      authorAvatar: _post.authorAvatar,
      createdAt: _post.createdAt,
    );
  }

  /// 收藏/取消收藏
  Future<void> _onSavePost() async {
    try {
      final success = await widget.apiService.savePost(_post.id, _user.phone);
      if (success && mounted) {
        setState(() {
          _isSaved = !_isSaved;
          _hasChanges = true;
        });
        SnackBarHelper.show(context, _isSaved ? '已收藏' : '已取消收藏');
      }
    } catch (e) {
      debugPrint('收藏失败: $e');
    }
  }

  /// 添加到稍后再看
  Future<void> _onAddToWatchLater() async {
    try {
      final added = await _watchLaterService.addPost(_post);
      if (added && mounted) {
        setState(() {
          _isInWatchLater = true;
        });
        // 显示提示
        if (mounted) {
          SnackBarHelper.show(
            context,
            '已添加到稍后再看，可在"我的"页面查看',
          );
        }
      } else if (!added && mounted) {
        SnackBarHelper.show(context, '该帖子已在稍后再看列表中');
      }
    } catch (e) {
      if (mounted) {
        SnackBarHelper.show(context, '添加失败');
      }
    }
  }

  /// 帖子主人操作菜单（私密 / 置顶 / 删除）。
  void _onOwnerAction(String action) {
    switch (action) {
      case 'privacy':
        _onTogglePrivacy();
        break;
      case 'pin':
        _onTogglePin();
        break;
      case 'delete':
        _onDeletePost();
        break;
    }
  }

  Future<void> _onTogglePrivacy() async {
    final next = !_post.isPrivate;
    final ok = await widget.apiService
        .updatePostPrivacy(_post.id, _user.phone, next);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _post = _post.copyWithPrivacy(next);
        _hasChanges = true;
      });
      SnackBarHelper.show(context, next ? '已设为仅自己可见' : '已公开');
    } else {
      SnackBarHelper.show(context, '操作失败，请稍后重试');
    }
  }

  Future<void> _onTogglePin() async {
    final wasPinned = _post.isPinned;
    final res = wasPinned
        ? await widget.apiService.unpinPost(_post.id)
        : await widget.apiService.pinPost(_post.id);
    if (!mounted) return;
    if (res.ok) {
      setState(() {
        _post = _post.copyWithPinned(!wasPinned);
        _hasChanges = true;
      });
      SnackBarHelper.show(context, wasPinned ? '已取消置顶' : '已置顶 1 小时');
    } else {
      SnackBarHelper.show(
        context,
        res.msg.isNotEmpty ? res.msg : (wasPinned ? '取消置顶失败' : '置顶失败'),
      );
    }
  }

  /// 删除帖子
  Future<void> _onDeletePost() async {
    // 显示确认对话框
    final confirm = await showCustomDialog(
      context: context,
      title: '确认删除',
      content: '确定要删除这个帖子吗？此操作不可撤销。',
      cancelText: '取消',
      confirmText: '删除',
      confirmColor: AppColors.error,
    );

    if (confirm != true) return;

    try {
      final success = await widget.apiService.deletePost(_post.id);
      if (success && mounted) {
        SnackBarHelper.show(context, '已删除');
        Navigator.of(context).pop({'deleted': true}); // 返回删除标记
      } else if (mounted) {
        SnackBarHelper.show(context, '删除失败');
      }
    } catch (e) {
      debugPrint('删除失败: $e');
      if (mounted) {
        SnackBarHelper.show(context, '删除失败');
      }
    }
  }

  void _onBack() {
    // 检查是否可以返回，如果不能（如深层链接直接打开），则跳转到首页
    if (!Navigator.of(context).canPop()) {
      context.go('/');
      return;
    }

    // 返回变化的数据：是否删除、点赞状态、点赞数
    if (_hasChanges) {
      Navigator.of(context).pop({
        'deleted': false,
        'isLiked': _isLiked,
        'likeCount': _likeCount,
        'isSaved': _isSaved,
        'isPrivate': _post.isPrivate,
        'isPinned': _post.isPinned,
      });
    } else {
      Navigator.of(context).pop(null);
    }
  }

  void _onUserTap(int userId, String userName, String userAvatar) {
    // Navigate to UserProfilePage
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UserProfilePage(
          apiService: widget.apiService,
          userId: userId,
          isEmbedded: false,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top + kToolbarHeight;

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (!didPop) {
          _onBack();
        }
      },
      child: Scaffold(
        backgroundColor: context.backgroundColor,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor:
              Colors.transparent, // Important: Transparency for blur
          flexibleSpace: ValueListenableBuilder<bool>(
            valueListenable: BlurEffectService().enabledNotifier,
            builder: (context, isBlurEnabled, _) {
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
          ),
          elevation: 0,
          scrolledUnderElevation: 0,
          automaticallyImplyLeading: false,
          leading: widget.previewPost == null
              ? IconButton(
                  icon: Icon(Icons.arrow_back, color: context.textPrimaryColor),
                  onPressed: _onBack,
                )
              : null,
          centerTitle: false,
          titleSpacing: widget.previewPost == null ? 0 : 16,
          title: widget.previewPost != null
              ? Text(
                  '预览',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: context.textPrimaryColor,
                  ),
                )
              : GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onDoubleTap: () {
                    _scrollController.animateTo(
                      0,
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.ease,
                    );
                  },
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      AnimatedOpacity(
                        opacity: _showPostTitle ? 0.0 : 1.0,
                        duration: const Duration(milliseconds: 200),
                        child: Text(
                          '详情',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: context.textPrimaryColor,
                          ),
                        ),
                      ),
                      AnimatedOpacity(
                        opacity: _showPostTitle ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: Text(
                          _post.title,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: context.textPrimaryColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
          actions: widget.previewPost == null
              ? [
                  if (_isOwnPost)
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_horiz,
                          color: context.textPrimaryColor),
                      tooltip: '更多操作',
                      color: context.surfaceColor,
                      onSelected: _onOwnerAction,
                      itemBuilder: (context) => <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'privacy',
                          child: Row(
                            children: [
                              Icon(
                                _post.isPrivate
                                    ? Icons.public
                                    : Icons.lock_outline,
                                size: 18,
                                color: context.textSecondaryColor,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _post.isPrivate ? '设为公开' : '设为仅自己可见',
                                style: TextStyle(
                                    fontSize: 14,
                                    color: context.textPrimaryColor),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'pin',
                          child: Row(
                            children: [
                              Icon(
                                _post.isPinned
                                    ? Icons.push_pin
                                    : Icons.push_pin_outlined,
                                size: 18,
                                color: context.textSecondaryColor,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _post.isPinned ? '取消置顶' : '置顶 1 小时',
                                style: TextStyle(
                                    fontSize: 14,
                                    color: context.textPrimaryColor),
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuItem<String>(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline,
                                  size: 18, color: AppColors.error),
                              SizedBox(width: 8),
                              Text(
                                '删除帖子',
                                style: TextStyle(
                                    fontSize: 14, color: AppColors.error),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  // 分享按钮
                  IconButton(
                    icon: Icon(
                      Icons.share_outlined,
                      color: context.textPrimaryColor,
                    ),
                    onPressed: _onSharePost,
                    tooltip: '分享',
                  ),
                  // 打分帖子不显示稍后再看按钮
                  if (widget.postType != 'rating' && _isWatchLaterEnabled)
                    IconButton(
                      icon: Icon(
                        _isInWatchLater
                            ? Icons.watch_later
                            : Icons.watch_later_outlined,
                        color: _isInWatchLater
                            ? context.accentColor
                            : context.textPrimaryColor,
                      ),
                      onPressed: _onAddToWatchLater,
                      tooltip: '稍后再看',
                    ),
                  const SizedBox(width: 8), // Add right padding
                ]
              : null,
        ),
        body: _isLoading
            ? _buildDetailSkeleton(topPadding)
            : _hasError
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.error_outline,
                            size: 64, color: context.textSecondaryColor),
                        const SizedBox(height: 16),
                        Text(
                          '加载失败，帖子可能已被删除',
                          style: TextStyle(
                              fontSize: 16, color: context.textSecondaryColor),
                        ),
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('返回'),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadPostDetail,
                    edgeOffset: topPadding,
                    color: context.accentColor,
                    backgroundColor: context.surfaceColor,
                    child: SingleChildScrollView(
                      controller: _scrollController,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.only(
                        top: topPadding,
                        bottom: widget.previewPost == null ? 120 : 32,
                      ),
                      child: Column(
                        children: [
                          // 帖子内容区
                          Container(
                            color: context.surfaceColor,
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildUserInfo(),
                                const SizedBox(height: 16),
                                _buildTitle(),
                                const SizedBox(height: 8),
                                PresenceBadge(
                                  scene: 'post',
                                  targetID: widget.postId,
                                  label: widget.postType == 'rating'
                                      ? '正在评分'
                                      : '正在看',
                                  compact: true,
                                ),
                                if (widget.topContent != null) ...[
                                  const SizedBox(height: 16),
                                  widget.topContent!,
                                ],
                                const SizedBox(height: 12),
                                _buildContent(),
                                if (widget.previewPost == null && _lottery != null) ...[
                                  const SizedBox(height: 16),
                                  _buildLotteryBox(),
                                ],
                                if (widget.extraContent != null) ...[
                                  const SizedBox(height: 16),
                                  widget.extraContent!,
                                ],
                                if (widget.previewPost == null) ...[
                                  const SizedBox(height: 16),
                                  _buildActionBar(),
                                ],
                              ],
                            ),
                          ),
                          // 评论区 (不在预览模式下显示)
                          if (widget.previewPost == null)
                            _buildCommentSection(),
                        ],
                      ),
                    ),
                  ),
        bottomNavigationBar:
            widget.previewPost == null ? _buildBottomBar() : null,
      ),
    );
  }

  Widget _buildUserInfo() {
    return Row(
      children: [
        // 头像
        GestureDetector(
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => UserProfilePage(
                  apiService: widget.apiService,
                  userId: 0,
                  userPhone: _post.authorPhone,
                  isEmbedded: false,
                ),
              ),
            );
          },
          child: SizedBox(
            width: 40,
            height: 40,
            child: Stack(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.backgroundColor,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _post.authorAvatar.isNotEmpty
                      ? CachedImage(
                          imageUrl: _post.authorAvatar,
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                          category: CacheCategory.avatar,
                          errorWidget: DefaultAvatar(
                            userId: _post.authorId,
                            seed: _post.authorPhone.isNotEmpty
                                ? _post.authorPhone
                                : _post.authorName,
                            width: 40,
                            height: 40,
                          ),
                        )
                      : DefaultAvatar(
                          userId: _post.authorId,
                          seed: _post.authorPhone.isNotEmpty
                              ? _post.authorPhone
                              : _post.authorName,
                          width: 40,
                          height: 40,
                        ),
                ),
                // 身份标识
                if (_post.userIdentity == 'teacher' ||
                    _post.userIdentity == 'organization')
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: LevelUtils.getIdentityBackgroundColor(
                            _post.userIdentity),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => UserProfilePage(
                            apiService: widget.apiService,
                            userId: 0,
                            userPhone: _post.authorPhone,
                            isEmbedded: false,
                          ),
                        ),
                      );
                    },
                    child: Text(
                      _post.authorName.isNotEmpty ? _post.authorName : '匿名用户',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: context.textPrimaryColor,
                      ),
                    ),
                  ),
                  if (_post.userScore > 0 || _post.userScore == 0) ...[
                    const SizedBox(width: 6),
                    Text(
                      LevelUtils.getLevelName(_post.userScore),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: LevelUtils.getLevelColor(_post.userScore),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                TimeUtils.formatRelativeTime(_post.createdAt),
                style: TextStyle(
                  fontSize: 12,
                  color: context.textSecondaryColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ===== 抽奖 =====

  Future<void> _loadLottery() async {
    if (widget.previewPost != null || !_post.isLottery) {
      if (_lottery != null && mounted) {
        setState(() => _lottery = null);
      }
      return;
    }
    final detail =
        await widget.apiService.getLotteryDetail(_post.id, _user.phone);
    if (!mounted) return;
    setState(() {
      _lottery = detail;
      _lotteryNow = DateTime.now();
    });
    _ensureLotteryTicker();
  }

  void _ensureLotteryTicker() {
    final active = _lottery?.isActive == true;
    if (active) {
      _lotteryTicker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        final detail = _lottery;
        if (detail == null || !detail.isActive) return;
        final now = DateTime.now();
        setState(() => _lotteryNow = now);
        final end = detail.drawAtDate;
        if (end != null && now.isAfter(end)) {
          final last = _lastLotteryRefresh;
          if (last == null || now.difference(last) >= const Duration(seconds: 15)) {
            _lastLotteryRefresh = now;
            _loadLottery();
          }
        }
      });
    } else {
      _lotteryTicker?.cancel();
      _lotteryTicker = null;
    }
  }

  String? _lotteryCountdownText(LotteryDetail detail) {
    if (!detail.isActive) return null;
    final end = detail.drawAtDate;
    if (end == null) return null;
    final diff = end.difference(_lotteryNow);
    if (diff.isNegative) return '已到开奖时间，等待开奖…';
    String pad(int n) => n.toString().padLeft(2, '0');
    return '距离开奖 ${pad(diff.inHours)}:${pad(diff.inMinutes % 60)}:${pad(diff.inSeconds % 60)}';
  }

  Future<void> _participateLottery() async {
    if (_lotterySubmitting) return;
    setState(() => _lotterySubmitting = true);
    final res =
        await widget.apiService.participateLottery(_post.id, _user.phone);
    if (!mounted) return;
    setState(() => _lotterySubmitting = false);
    SnackBarHelper.show(context, res.msg);
    if (res.ok) {
      await _loadLottery();
    }
  }

  Widget _buildLotteryBox() {
    final detail = _lottery!;
    final countdown = _lotteryCountdownText(detail);
    final canParticipate = detail.isActive && !detail.isWish;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.backgroundColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.dividerColor.withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.card_giftcard,
                  size: 16, color: AppColors.primary),
              const SizedBox(width: 6),
              Text(
                '抽奖',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: context.textPrimaryColor,
                ),
              ),
              const Spacer(),
              Text(
                '${detail.isWish ? '许愿抽奖' : '随机抽奖'} · ${detail.isDrawn ? '已开奖' : '进行中'}',
                style: TextStyle(
                    fontSize: 12, color: context.textSecondaryColor),
              ),
            ],
          ),
          if (countdown != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (countdown.startsWith('已到'))
                  const Padding(
                    padding: EdgeInsets.only(right: 6),
                    child: SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(strokeWidth: 1.8),
                    ),
                  ),
                Text(
                  countdown,
                  style: TextStyle(
                      fontSize: 13, color: context.textSecondaryColor),
                ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Text(
            '${detail.totalParticipants} 人次参与${detail.isWish && detail.participated ? ' · 你已参与' : ''}',
            style: TextStyle(fontSize: 12, color: context.textSecondaryColor),
          ),
          if (detail.isWish && detail.isActive) ...[
            const SizedBox(height: 4),
            Text(
              '在评论区发送含对应关键词的评论即可参与该奖品奖池；同一奖池每人仅计一次；开奖时间到达后自动开奖。',
              style: TextStyle(
                fontSize: 11,
                color: context.textTertiaryColor,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 8),
          for (final p in detail.prizes)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
              decoration: BoxDecoration(
                color: p.participated
                    ? context.accentColor.withOpacity(0.06)
                    : null,
                border: Border(
                  top: BorderSide(color: context.dividerColor.withOpacity(0.3)),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      p.name,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: context.textPrimaryColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '× ${p.quantity}',
                    style: TextStyle(
                        fontSize: 12, color: context.textSecondaryColor),
                  ),
                  if (p.wishKeyword.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: context.surfaceColor,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                            color: context.dividerColor.withOpacity(0.4)),
                      ),
                      child: Text(
                        p.wishKeyword,
                        style: TextStyle(
                            fontSize: 11, color: context.textSecondaryColor),
                      ),
                    ),
                  ],
                  if (detail.isWish) ...[
                    const SizedBox(width: 6),
                    Text(
                      '${p.participantCount} 人',
                      style: TextStyle(
                          fontSize: 11, color: context.textTertiaryColor),
                    ),
                  ],
                  if (p.participated) ...[
                    const SizedBox(width: 6),
                    const Text(
                      '已参与',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (canParticipate) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 38,
              child: ElevatedButton(
                onPressed: (_lotterySubmitting || detail.participated)
                    ? null
                    : _participateLottery,
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.accentColor,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: Text(
                  _lotterySubmitting
                      ? '提交中…'
                      : (detail.participated ? '已参与' : '参与抽奖'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
          if (detail.isDrawn) ...[
            const SizedBox(height: 10),
            Text(
              '中奖名单',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.textPrimaryColor,
              ),
            ),
            const SizedBox(height: 6),
            if (detail.winners.isEmpty)
              Text(
                '暂无中奖者',
                style:
                    TextStyle(fontSize: 12, color: context.textTertiaryColor),
              )
            else
              for (final w in detail.winners)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          w.userName,
                          style: TextStyle(
                              fontSize: 13, color: context.textPrimaryColor),
                        ),
                      ),
                      Text(
                        w.prizeName,
                        style: TextStyle(
                            fontSize: 12, color: context.textSecondaryColor),
                      ),
                    ],
                  ),
                ),
          ],
        ],
      ),
    );
  }

  Widget _buildTitle() {
    if (_post.title.isEmpty) return const SizedBox.shrink();

    final badges = <Widget>[
      if (_post.isPinned) _buildStatePill(Icons.push_pin, '已置顶', context.accentColor),
      if (_post.isPrivate) _buildStatePill(Icons.lock_outline, '仅自己可见', context.accentColor),
    ];
    final title = Text(
      _post.title,
      style: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.bold,
        color: context.textPrimaryColor,
        height: 1.3,
      ),
    );
    if (badges.isEmpty) return title;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 6, runSpacing: 4, children: badges),
        const SizedBox(height: 6),
        title,
      ],
    );
  }

  Widget _buildStatePill(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_post.content.isEmpty) return const SizedBox.shrink();

    return LatexMarkdownWithPostPreview(
      data: _post.content,
      apiService: widget.apiService,
      selectable: true, // 支持长按选择文字
    );
  }

  Widget _buildActionBar() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: context.backgroundColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildMetaItem('assets/icons/ic_view.svg', _post.viewCount),
          _buildMetaItem('assets/icons/ic_comment.svg', _post.commentCount),
          GestureDetector(
            onTap: _showCoinDialog,
            child: _buildMetaIcon(
              Icons.monetization_on_rounded,
              _coinCount,
              color: _myCoins > 0
                  ? const Color(0xFFFFB020)
                  : context.textSecondaryColor,
            ),
          ),
          GestureDetector(
            onTap: _onLikeTap,
            child: _buildMetaItem(
              _isLiked
                  ? 'assets/icons/ic_like_filled.svg'
                  : 'assets/icons/ic_like.svg',
              _likeCount,
              color: _isLiked ? Colors.red : context.textSecondaryColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetaItem(String iconAsset, int count, {Color? color}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset(
          iconAsset,
          width: 20,
          height: 20,
          colorFilter: ColorFilter.mode(
            color ?? context.textSecondaryColor,
            BlendMode.srcIn,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '$count',
          style: TextStyle(
            fontSize: 14,
            color: color ?? context.textSecondaryColor,
          ),
        ),
      ],
    );
  }

  Widget _buildMetaIcon(IconData icon, int count, {Color? color}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 20,
          color: color ?? context.textSecondaryColor,
        ),
        const SizedBox(width: 6),
        Text(
          '$count',
          style: TextStyle(
            fontSize: 14,
            color: color ?? context.textSecondaryColor,
          ),
        ),
      ],
    );
  }

  Future<void> _showCoinDialog() async {
    if (widget.postType == 'rating') {
      // 打分帖暂不支持投币（后端 targetType 仅 post / novel）。
      SnackBarHelper.show(context, '打分帖暂不支持投币');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => CoinThrowDialog(
        apiService: widget.apiService,
        targetType: 'post',
        targetID: widget.postId,
        myCoins: _myCoins,
        coinCount: _coinCount,
        onChanged: (CoinThrowResult result, {required bool cancelled}) {
          if (!mounted) return;
          setState(() {
            _myCoins = result.total;
            _coinCount =
                (_coinCount + (cancelled ? -result.coins : result.coins))
                    .clamp(0, 1 << 30)
                    .toInt();
          });
          _hasChanges = true;
        },
      ),
    );
  }

  Widget _buildCommentSection() {
    return Container(
      key: _commentSectionKey,
      color: context.backgroundColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 评论标题
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
            child: Row(
              children: [
                Text(
                  '回复',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    color: context.textPrimaryColor,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${_comments.length}',
                  style: TextStyle(
                    fontSize: 14,
                    color: context.textSecondaryColor,
                  ),
                ),
              ],
            ),
          ),
          // 评论输入框 (不在预览模式下显示)
          if (widget.previewPost == null) ...[
            Container(
              decoration: BoxDecoration(
                color: context.surfaceColor,
              ),
              child: CommentInput(
                postId: widget.postId,
                apiService: widget.apiService,
                onSend: (content) async {
                  bool success;
                  if (widget.onSendComment != null) {
                    success = await widget.onSendComment!(content);
                  } else {
                    success = await widget.apiService.sendComment(
                      content,
                      widget.postId,
                      _user.phone,
                    );
                  }

                  if (success) {
                    _loadComments();
                    _loadLottery();
                  }
                  return success;
                },
              ),
            ),
          ],
          // 评论列表 (不在预览模式下显示)
          if (widget.previewPost == null) ...[
            if (_comments.isNotEmpty) const SizedBox(height: 12),
            if (_isCommentsLoading)
              // 使用骨架屏代替 loading 指示器
              const CommentListSkeleton(itemCount: 3)
            else if (_comments.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Center(
                  child: Text(
                    '暂无评论',
                    style: TextStyle(
                      fontSize: 14,
                      color: context.textSecondaryColor,
                    ),
                  ),
                ),
              )
            else
              // 使用 ListView.builder 实现懒加载，优化性能
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                    horizontal: 0), // 移除左右内边距，使评论卡片占满
                itemCount: _comments.length,
                itemBuilder: (context, index) {
                  final comment = _comments[index];
                  return CommentCard(
                    comment: comment,
                    postId: widget.postId,
                    currentUserPhone: _user.phone,
                    onLikeTap: () async {
                      return widget.likeComment != null
                          ? await widget.likeComment!(comment.id, _user.phone)
                          : await widget.apiService
                              .likeComment(comment.id, _user.phone);
                    },
                    onReplyTap: () {
                      _showReplyModal(comment.authorName, comment.id);
                    },
                    onSubReplyTap: (authorName, commentId,
                        {targetCommentId, targetUserName}) {
                      _showReplyModal(authorName, commentId,
                          targetCommentId: targetCommentId,
                          targetUserName: targetUserName);
                    },
                    onSubLikeTap: (subCommentId) async {
                      return await widget.apiService
                          .likeSubComment(subCommentId, _user.phone);
                    },
                    onSubDeleteTap: (subCommentId) async {
                      final confirm = await showCustomDialog(
                        context: context,
                        title: '确认删除',
                        content: '确定要删除这条回复吗？',
                        cancelText: '取消',
                        confirmText: '删除',
                        confirmColor: AppColors.error,
                      );

                      if (confirm == true) {
                        final success = await widget.apiService
                            .deleteSubComment(subCommentId);
                        if (success) {
                          _loadComments();
                          if (mounted) {
                            SnackBarHelper.show(context, '已删除');
                          }
                        } else if (mounted) {
                          SnackBarHelper.show(context, '删除失败');
                        }
                      }
                    },
                    onDeleteTap: () async {
                      final confirm = await showCustomDialog(
                        context: context,
                        title: '确认删除',
                        content: '确定要删除这条评论吗？',
                        cancelText: '取消',
                        confirmText: '删除',
                        confirmColor: AppColors.error,
                      );

                      if (confirm == true) {
                        final success =
                            await widget.apiService.deleteComment(comment.id);
                        if (success) {
                          _loadComments();
                          if (mounted) {
                            SnackBarHelper.show(context, '已删除');
                          }
                        } else if (mounted) {
                          SnackBarHelper.show(context, '删除失败');
                        }
                      }
                    },
                    onUserTap: (userId, userName, userAvatar) {
                      _onUserTap(userId, userName, userAvatar);
                    },
                  );
                },
              ),
          ],
          const SizedBox(height: 48), // 底部安全区
        ],
      ),
    );
  }

  /// 显示回复弹窗
  void _showReplyModal(String replyToName, int? parentCommentId,
      {int? targetCommentId, String? targetUserName}) {
    final isDesktop = MediaQuery.of(context).size.width >= 600;

    if (isDesktop) {
      // 桌面端/平板：居中弹窗
      showDialog(
        context: context,
        builder: (context) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ReplyModal(
              postId: widget.postId,
              apiService: widget.apiService,
              replyToName: replyToName,
              parentCommentId: parentCommentId,
              targetCommentId: targetCommentId,
              targetUserName: targetUserName,
              isDialog: true, // 标记为弹窗模式
            ),
          ),
        ),
      ).then((result) {
        if (result == true) {
          _loadComments();
          _loadLottery();
        }
      });
    } else {
      // 移动端：底部弹窗
      showModalBottomSheet(
        context: context,
        isScrollControlled: true, // 允许全屏高度
        backgroundColor: Colors.transparent,
        builder: (context) => Padding(
          // 确保输入框被键盘顶起
          padding:
              EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: ReplyModal(
            postId: widget.postId,
            apiService: widget.apiService,
            replyToName: replyToName,
            parentCommentId: parentCommentId,
            targetCommentId: targetCommentId,
            targetUserName: targetUserName,
          ),
        ),
      ).then((result) {
        if (result == true) {
          // 回复成功，刷新评论列表
          _loadComments();
          _loadLottery();
        }
      });
    }
  }

  /// 详情页骨架屏
  Widget _buildDetailSkeleton(double topPadding) {
    return SingleChildScrollView(
      padding: EdgeInsets.only(top: topPadding, bottom: 120),
      child: Container(
        color: context.surfaceColor,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 用户信息骨架
            Row(
              children: [
                SkeletonLoader(
                  width: 40,
                  height: 40,
                  borderRadius: BorderRadius.circular(20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonLoader(
                        width: 120,
                        height: 16,
                        borderRadius: BorderRadius.circular(4),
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
            const SizedBox(height: 16),
            // 标题骨架 - 两行
            SkeletonLoader(
              width: double.infinity,
              height: 20,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 8),
            SkeletonLoader(
              width: MediaQuery.of(context).size.width * 0.7,
              height: 20,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 12),
            // 内容骨架 - 多行
            ...List.generate(4, (index) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: SkeletonLoader(
                  width: index == 3
                      ? MediaQuery.of(context).size.width * 0.5
                      : double.infinity,
                  height: 14,
                  borderRadius: BorderRadius.circular(4),
                ),
              );
            }),
            const SizedBox(height: 16),
            // 操作栏骨架
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                color: context.backgroundColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(3, (index) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SkeletonLoader(
                        width: 20,
                        height: 20,
                        borderRadius: BorderRadius.circular(2),
                      ),
                      const SizedBox(width: 6),
                      SkeletonLoader(
                        width: 30,
                        height: 14,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
