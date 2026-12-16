import 'package:flutter/material.dart';
import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/core/services/browse_history_service.dart';
import 'package:sse_market_x/core/services/storage_service.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';
import 'package:sse_market_x/views/home/redbook/redbook_post_card.dart';
import 'package:sse_market_x/views/home/redbook/redbook_utils.dart';
import 'package:sse_market_x/views/post/post_detail_page.dart';
import 'package:sse_market_x/views/profile/user_profile_page.dart';

/// 小红书风格首页信息流的数据页签。
/// 与极简首页的请求参数保持一致：最新走主页时间流，热门按点赞排序，精华走「精华帖」分区。
enum _RedbookTab {
  latest('最新', '主页', 'time_desc'),
  hot('热门', '主页', 'like_desc'),
  featured('精华', '精华帖', 'time_desc');

  const _RedbookTab(this.label, this.partition, this.orderBy);

  final String label;
  final String partition;
  final String orderBy;
}

/// 小红书风格首页：头部标题 + 最新/热门/精华页签 + 瀑布流卡片列表。
class RedbookHomeView extends StatefulWidget {
  final ApiService apiService;
  final Function(int postId)? onPostTap;

  const RedbookHomeView({
    super.key,
    required this.apiService,
    this.onPostTap,
  });

  @override
  State<RedbookHomeView> createState() => _RedbookHomeViewState();
}

class _RedbookHomeViewState extends State<RedbookHomeView> {
  static const int _pageSize = 10;
  static const double _columnGap = 10;

  final ScrollController _scrollController = ScrollController();
  _RedbookTab _tab = _RedbookTab.latest;
  List<PostModel> _posts = <PostModel>[];
  String _feedMode = 'time';
  bool _hasMore = true;
  bool _loading = false;
  bool _isRefreshing = false;
  bool _hasLoadedOnce = false;
  String? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load(refresh: true);
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    super.dispose();
  }

  double _horizontalPadding(double width) => width >= 800 ? 24 : 12;

  double _bottomPadding(BuildContext context) =>
      kBottomNavigationBarHeight + MediaQuery.of(context).padding.bottom + 12;

  void _handleScroll() {
    if (_loading || !_hasMore || _posts.isEmpty) return;
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.maxScrollExtent - position.pixels <= 400) {
      _load(refresh: false);
    }
  }

  void _onTabTap(_RedbookTab tab) {
    if (tab == _tab) return;
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    setState(() {
      _tab = tab;
      _posts = <PostModel>[];
      _feedMode = 'time';
      _hasMore = true;
      _hasLoadedOnce = false;
      _error = null;
    });
    _load(refresh: true);
  }

  /// 拉取帖子：refresh 为 true 时重置为第一页（初始化/切换页签/下拉刷新），
  /// 否则按当前列表长度追加下一页。用请求序号丢弃过期响应，避免切页签竞争。
  Future<void> _load({required bool refresh}) async {
    if (!refresh && (_loading || !_hasMore)) return;
    final requestId = ++_requestId;
    final requestTab = _tab;
    final requestOffset = refresh ? 0 : _posts.length;

    setState(() {
      _loading = true;
      _isRefreshing = refresh;
      _error = null;
    });

    try {
      final params = GetPostsParams(
        limit: _pageSize,
        offset: requestOffset,
        partition: requestTab.partition,
        searchsort: 'home',
        searchinfo: '',
        userTelephone: StorageService().user?.phone ?? '',
        tag: '',
        orderBy: requestTab.orderBy,
      );
      final feed = await widget.apiService.getPostsFeed(params);
      if (!mounted || requestId != _requestId || requestTab != _tab) return;
      setState(() {
        _posts = refresh
            ? List<PostModel>.of(feed.posts)
            : <PostModel>[..._posts, ...feed.posts];
        _feedMode = feed.feedMode;
        _hasMore = feed.posts.length >= _pageSize;
        _hasLoadedOnce = true;
        _loading = false;
        _isRefreshing = false;
      });
    } catch (e) {
      if (!mounted || requestId != _requestId || requestTab != _tab) return;
      setState(() {
        _loading = false;
        _isRefreshing = false;
        if (_posts.isEmpty) {
          _error = '加载失败，请检查网络后重试';
        }
      });
    }
  }

  Future<void> _openPost(PostModel post) async {
    final partition =
        post.partition.isNotEmpty ? post.partition : _tab.partition;
    // 添加到浏览历史（在点击时记录）
    final postWithPartition = PostModel(
      id: post.id,
      title: post.title,
      content: post.content,
      partition: partition,
      authorName: post.authorName,
      authorAvatar: post.authorAvatar,
      authorPhone: post.authorPhone,
      createdAt: post.createdAt,
      likeCount: post.likeCount,
      commentCount: post.commentCount,
      saveCount: post.saveCount,
      viewCount: post.viewCount,
      userScore: post.userScore,
      userIdentity: post.userIdentity,
      isLiked: post.isLiked,
      isSaved: post.isSaved,
      rating: post.rating,
      stars: post.stars,
      userRating: post.userRating,
      heat: post.heat,
      coinCount: post.coinCount,
      myCoins: post.myCoins,
    );
    BrowseHistoryService().addPostHistory(postWithPartition);

    if (widget.onPostTap != null) {
      widget.onPostTap!(post.id);
      return;
    }
    final result = await Navigator.of(context).push<Map<String, dynamic>?>(
      MaterialPageRoute(
        builder: (_) => PostDetailPage(
          postId: post.id,
          apiService: widget.apiService,
          initialPost: post,
        ),
      ),
    );
    if (!mounted || result == null) return;
    if (result['deleted'] == true) {
      setState(() {
        _posts.removeWhere((p) => p.id == post.id);
      });
    } else {
      final newIsLiked = result['isLiked'] as bool?;
      final newLikeCount = result['likeCount'] as int?;
      if (newIsLiked != null && newLikeCount != null) {
        final idx = _posts.indexWhere((p) => p.id == post.id);
        if (idx != -1) {
          setState(() {
            _posts[idx] = _posts[idx].copyWithLike(
              isLiked: newIsLiked,
              likeCount: newLikeCount,
            );
          });
        }
      }
    }
  }

  void _openAuthor(PostModel post) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UserProfilePage(
          apiService: widget.apiService,
          userId: 0,
          userPhone: post.authorPhone,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.backgroundColor,
      child: Column(
        children: [
          _buildHeader(context),
          Expanded(
            child: RefreshIndicator(
              color: context.accentColor,
              onRefresh: () => _load(refresh: true),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  if (_error != null && _posts.isEmpty) {
                    return _buildErrorState(
                        context, width, constraints.maxHeight);
                  }
                  if (!_hasLoadedOnce && _posts.isEmpty) {
                    return _buildSkeleton(context, width);
                  }
                  if (_posts.isEmpty) {
                    return _buildEmptyState(
                        context, width, constraints.maxHeight);
                  }
                  return _buildFeed(context, width);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final hPad = _horizontalPadding(width);
    final topPad = MediaQuery.of(context).padding.top;
    final showRecommend =
        _tab == _RedbookTab.latest && _feedMode == 'recommend';

    return Container(
      decoration: BoxDecoration(
        color: context.surfaceColor,
        border: Border(
          bottom: BorderSide(
            color: context.dividerColor.withOpacity(0.3),
            width: 0.5,
          ),
        ),
      ),
      padding: EdgeInsets.fromLTRB(hPad, topPad + 12, hPad, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '发现集市',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.2,
              color: context.accentColor,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  '今天看点有意思的',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                    color: context.textPrimaryColor,
                  ),
                ),
              ),
              if (showRecommend) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.accentColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome,
                        size: 12,
                        color: context.accentColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '为你推荐',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: context.accentColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final tab in _RedbookTab.values) ...[
                _buildTabChip(context, tab),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTabChip(BuildContext context, _RedbookTab tab) {
    final active = _tab == tab;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _onTabTap(tab),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active ? context.accentColor : context.backgroundColor,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          tab.label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? Colors.white : context.textSecondaryColor,
          ),
        ),
      ),
    );
  }

  Widget _buildFeed(BuildContext context, double width) {
    final hPad = _horizontalPadding(width);
    final columnCount = redbookColumnCount(width);
    final columnWidth =
        (width - hPad * 2 - _columnGap * (columnCount - 1)) / columnCount;
    final metas = <RedbookCoverMeta>[
      for (final post in _posts) redbookCoverMeta(post),
    ];
    final columns = distributeRedbookColumns<int>(
      List<int>.generate(_posts.length, (i) => i),
      columnCount,
      (i) => estimateRedbookCardHeight(metas[i], columnWidth: columnWidth),
    );
    final showViews = width >= 600;

    return SingleChildScrollView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        hPad,
        12,
        hPad,
        _bottomPadding(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < columns.length; c++) ...[
                if (c > 0) const SizedBox(width: _columnGap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final index in columns[c])
                        Padding(
                          padding: const EdgeInsets.only(bottom: _columnGap),
                          child: RedbookPostCard(
                            key: ValueKey<int>(_posts[index].id),
                            post: _posts[index],
                            showViews: showViews,
                            onTap: () => _openPost(_posts[index]),
                            onAvatarTap: () => _openAuthor(_posts[index]),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (_loading && !_isRefreshing && _hasLoadedOnce)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: context.accentColor,
                  ),
                ),
              ),
            )
          else if (!_hasMore && _posts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  '没有更多了',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.textTertiaryColor,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSkeleton(BuildContext context, double width) {
    final hPad = _horizontalPadding(width);
    final columnCount = redbookColumnCount(width);
    final columnWidth =
        (width - hPad * 2 - _columnGap * (columnCount - 1)) / columnCount;
    final heights = <double>[
      columnWidth + 86,
      columnWidth / kRedbookTextCoverAspect + 86,
      columnWidth + 102,
      columnWidth / kRedbookTextCoverAspect + 96,
    ];
    final color = context.dividerColor.withOpacity(0.35);
    final radius = BorderRadius.circular(context.cardRadius);

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, _bottomPadding(context)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var c = 0; c < columnCount; c++) ...[
            if (c > 0) const SizedBox(width: _columnGap),
            Expanded(
              child: Column(
                children: [
                  for (var i = 0; i < 4; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: _columnGap),
                      child: Container(
                        height: heights[(i + c) % heights.length],
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: radius,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildErrorState(BuildContext context, double width, double height) {
    final hPad = _horizontalPadding(width);
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 12),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: height > 24 ? height - 24 : 0,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off_rounded,
                size: 36,
                color: context.textTertiaryColor,
              ),
              const SizedBox(height: 10),
              Text(
                _error ?? '加载失败',
                style: TextStyle(
                  fontSize: 13,
                  color: context.textSecondaryColor,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => _load(refresh: true),
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.accentColor,
                  side: BorderSide(
                    color: context.accentColor.withOpacity(0.5),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                ),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, double width, double height) {
    final hPad = _horizontalPadding(width);
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 12),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: height > 24 ? height - 24 : 0,
        ),
        child: Center(
          child: Text(
            '这里还没有内容，下拉刷新试试',
            style: TextStyle(
              fontSize: 13,
              color: context.textTertiaryColor,
            ),
          ),
        ),
      ),
    );
  }
}
