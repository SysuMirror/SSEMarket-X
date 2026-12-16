import 'package:flutter/material.dart';
import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/core/services/browse_history_service.dart';
import 'package:sse_market_x/core/services/storage_service.dart';
import 'package:sse_market_x/shared/components/utils/snackbar_helper.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';
import 'package:sse_market_x/views/home/redbook/redbook_cover_summary.dart';
import 'package:sse_market_x/views/home/redbook/redbook_post_card.dart';
import 'package:sse_market_x/views/home/redbook/redbook_utils.dart';
import 'package:sse_market_x/views/post/post_detail_page.dart';
import 'package:sse_market_x/views/profile/user_profile_page.dart';

/// 小红书风格首页信息流的数据页签。
/// 主页可选：时间降序（默认）、热度（按点赞排序）、推荐、精华。
class _RedbookTab {
  const _RedbookTab(this.label, this.partition, this.orderBy,
      {this.mode = 'time'});

  final String label;
  final String partition;
  final String orderBy;

  /// time / hot / recommend
  final String mode;

  static const latest = _RedbookTab('时间降序', '主页', 'time_desc', mode: 'time');
  static const hot = _RedbookTab('热度', '主页', 'like_desc', mode: 'hot');
  static const recommend =
      _RedbookTab('推荐', '主页', 'time_desc', mode: 'recommend');
  static const featured = _RedbookTab('精华', '精华帖', 'time_desc');
}

/// 小红书风格首页：对齐 Web `RedbookHomeView.vue` 的头部（标题 + 页签）与瀑布流卡片。
/// 顶部工具栏与分区标签由 HomePage 的公共头部提供。
class RedbookHomeView extends StatefulWidget {
  final ApiService apiService;
  final Function(int postId)? onPostTap;

  /// API 分区名（如「主页」「学习交流」）。
  final String partition;

  const RedbookHomeView({
    super.key,
    required this.apiService,
    this.partition = '主页',
    this.onPostTap,
  });

  @override
  State<RedbookHomeView> createState() => _RedbookHomeViewState();
}

class _RedbookHomeViewState extends State<RedbookHomeView> {
  static const int _pageSize = 15;
  static const double _maxWidth = 1180;

  final ScrollController _scrollController = ScrollController();
  final RedbookCoverSummary _summary = RedbookCoverSummary.instance;
  late final List<_RedbookTab> _tabs;
  late _RedbookTab _tab;
  List<PostModel> _pinned = <PostModel>[];
  List<PostModel> _posts = <PostModel>[];
  int _offset = 0;
  bool _hasMore = false;
  bool _loading = false;
  bool _hasLoadedOnce = false;
  String? _error;
  String? _loadMoreError;
  int _requestId = 0;
  bool _switchingMode = false;

  @override
  void initState() {
    super.initState();
    _tabs = widget.partition == '主页'
        ? const [
            _RedbookTab.latest,
            _RedbookTab.hot,
            _RedbookTab.recommend,
            _RedbookTab.featured,
          ]
        : <_RedbookTab>[
            _RedbookTab('最新', widget.partition, 'time_desc'),
            _RedbookTab('热门', widget.partition, 'like_desc'),
          ];
    _tab = _tabs.first;
    _summary.addListener(_onSummaryChanged);
    _scrollController.addListener(_handleScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load(refresh: true);
    });
  }

  @override
  void dispose() {
    _summary.removeListener(_onSummaryChanged);
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onSummaryChanged() {
    if (mounted) setState(() {});
  }

  double _horizontalPadding(double width) => width <= 680 ? 8 : 20;

  double _bottomPadding(BuildContext context) =>
      kBottomNavigationBarHeight + MediaQuery.of(context).padding.bottom + 12;

  List<PostModel> get _allPosts => <PostModel>[..._pinned, ..._posts];

  void _handleScroll() {
    if (_loading || !_hasMore || _loadMoreError != null || _posts.isEmpty) {
      return;
    }
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.maxScrollExtent - position.pixels <= 700) {
      _load(refresh: false);
    }
  }

  _RedbookTab? get _recommendTab {
    for (final tab in _tabs) {
      if (tab.mode == 'recommend') return tab;
    }
    return null;
  }

  Future<void> _onTabTap(_RedbookTab tab) async {
    if (tab == _tab || _switchingMode) return;
    _switchingMode = true;
    try {
      if (tab.mode == 'recommend') {
        final next = await widget.apiService.setRecommendationMode('on');
        if (!mounted) return;
        if (next == null) {
          SnackBarHelper.show(context, '切换推荐流失败，请稍后重试');
          return;
        }
        if (!next.isRecommend) {
          SnackBarHelper.show(context, next.hint);
          return;
        }
      } else if (_tab.mode == 'recommend') {
        final next = await widget.apiService.setRecommendationMode('off');
        if (!mounted) return;
        if (next == null) {
          SnackBarHelper.show(context, '切换排序失败，请稍后重试');
          return;
        }
      }
      if (!mounted) return;
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
      setState(() {
        _tab = tab;
        _pinned = <PostModel>[];
        _posts = <PostModel>[];
        _offset = 0;
        _hasMore = false;
        _hasLoadedOnce = false;
        _error = null;
        _loadMoreError = null;
      });
      _load(refresh: true);
    } finally {
      _switchingMode = false;
    }
  }

  void _requestCoverSummaries() {
    for (final post in _allPosts) {
      final meta = redbookCoverMeta(post);
      if (meta.images.isEmpty && meta.plain.length >= 12) {
        _summary.request(post.id, meta.plain);
      }
    }
  }

  /// 拉取帖子：refresh 为 true 时重置为第一页（初始化/切换页签/下拉刷新），
  /// 否则按当前列表长度追加下一页。用请求序号丢弃过期响应，避免切页签竞争。
  Future<void> _load({required bool refresh}) async {
    if (!refresh && (_loading || !_hasMore)) return;
    final requestId = ++_requestId;
    final requestTab = _tab;
    final requestOffset = refresh ? 0 : _offset;

    setState(() {
      _loading = true;
      _error = null;
      _loadMoreError = null;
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
        if (refresh) {
          _summary.resetBudget();
          _pinned = requestTab.partition == '精华帖'
              ? <PostModel>[]
              : List<PostModel>.of(feed.pinned);
          _posts = List<PostModel>.of(feed.posts);
          _offset = 0;
          // 后端按用户全局推荐设置实际返回的流模式反推当前页签：
          // 初始默认在「时间降序」时若全局推荐开启，自动切到「推荐」；
          // 外部关闭推荐后刷新时回到「时间降序」。
          if (widget.partition == '主页') {
            if (requestTab.mode == 'time' && feed.isRecommend) {
              final rec = _recommendTab;
              if (rec != null) _tab = rec;
            } else if (requestTab.mode == 'recommend' && !feed.isRecommend) {
              _tab = _tabs.firstWhere(
                (t) => t.mode == 'time',
                orElse: () => _tabs.first,
              );
            }
          }
        } else {
          _posts = <PostModel>[..._posts, ...feed.posts];
        }
        _offset += feed.posts.length;
        _hasMore = feed.posts.length >= _pageSize;
        _hasLoadedOnce = true;
        _loading = false;
      });
      _requestCoverSummaries();
    } catch (e) {
      if (!mounted || requestId != _requestId || requestTab != _tab) return;
      setState(() {
        _loading = false;
        if (refresh) {
          _error = '内容加载失败，请稍后重试。';
        } else {
          _loadMoreError = '加载失败，点击重试';
        }
      });
    }
  }

  void _onDeleted(PostModel post) {
    setState(() {
      _posts.removeWhere((p) => p.id == post.id);
      _pinned.removeWhere((p) => p.id == post.id);
      _offset = _offset > 0 ? _offset - 1 : 0;
    });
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
      userTitle: post.userTitle,
      isAnonymous: post.isAnonymous,
      isLiked: post.isLiked,
      isSaved: post.isSaved,
      rating: post.rating,
      stars: post.stars,
      userRating: post.userRating,
      heat: post.heat,
      coinCount: post.coinCount,
      myCoins: post.myCoins,
      isPrivate: post.isPrivate,
      isPinned: post.isPinned,
      isOwner: post.isOwner,
      photos: post.photos,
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
      _onDeleted(post);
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
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxWidth),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return Column(
                children: [
                  _buildHeader(context, width),
                  Expanded(
                    child: RefreshIndicator(
                      color: context.accentColor,
                      onRefresh: () => _load(refresh: true),
                      child: _buildBody(context, width),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, double width) {
    final hPad = _horizontalPadding(width);
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 12),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < _tabs.length; i++) ...[
              if (i > 0) const SizedBox(width: 20),
              _buildTab(context, _tabs[i]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTab(BuildContext context, _RedbookTab tab) {
    final active = _tab == tab;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _onTabTap(tab),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Container(
          padding: const EdgeInsets.only(bottom: 5),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: active ? context.accentColor : Colors.transparent,
                width: 2.5,
              ),
            ),
          ),
          child: Text(
            tab.label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: kRedbookFontFamily,
              fontSize: 14,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              height: 1.2,
              letterSpacing: 0,
              color: active
                  ? context.textPrimaryColor
                  : context.textSecondaryColor,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, double width) {
    if (_error != null && _posts.isEmpty && _pinned.isEmpty) {
      return _buildStateScroll(context, _error!);
    }
    if (!_hasLoadedOnce && _posts.isEmpty && _pinned.isEmpty) {
      return _buildSkeleton(context, width);
    }
    if (_posts.isEmpty && _pinned.isEmpty) {
      return _buildStateScroll(context, '还没有内容，去发布第一条吧。');
    }
    return _buildFeed(context, width);
  }

  Widget _buildStateScroll(BuildContext context, String text) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: SizedBox(
            height: constraints.maxHeight,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: context.textSecondaryColor,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFeed(BuildContext context, double width) {
    final compact = width <= 680;
    final hPad = _horizontalPadding(width);
    final gap = compact ? 8.0 : 14.0;
    final columnCount = redbookColumnCount(width);
    final posts = _allPosts;
    final metas = <int, RedbookCoverMeta>{
      for (final post in posts) post.id: redbookCoverMeta(post),
    };
    final columns = distributeRedbookColumns<PostModel>(
      posts,
      columnCount,
      (post) => redbookCardWeight(metas[post.id]!),
    );

    return SingleChildScrollView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(hPad, 2, hPad, _bottomPadding(context)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < columns.length; c++) ...[
                if (c > 0) SizedBox(width: gap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final post in columns[c])
                        Padding(
                          padding: EdgeInsets.only(bottom: gap),
                          child: Builder(
                            builder: (context) {
                              final meta = metas[post.id]!;
                              final ai = _summary.summaryFor(post.id);
                              return RedbookPostCard(
                                key: ValueKey<int>(post.id),
                                post: post,
                                apiService: widget.apiService,
                                coverPhrase: ai.isNotEmpty ? ai : meta.coverText,
                                onTap: () => _openPost(post),
                                onAvatarTap: () => _openAuthor(post),
                                onPinChange: () => _load(refresh: true),
                                onDeleted: _onDeleted,
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          _buildLoadMore(context),
        ],
      ),
    );
  }

  Widget _buildLoadMore(BuildContext context) {
    final muted = context.textSecondaryColor;
    Widget button(String label, VoidCallback? onTap) {
      return OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: muted,
          side: BorderSide(color: context.dividerColor),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 9),
          minimumSize: const Size(0, 0),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: const TextStyle(
            fontFamily: kRedbookFontFamily,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        child: Text(label),
      );
    }

    Widget child;
    if (_loadMoreError != null) {
      child = button('加载失败，点击重试', () => _load(refresh: false));
    } else if (_hasMore) {
      child = button(
        _loading ? '加载中…' : '加载更多',
        _loading ? null : () => _load(refresh: false),
      );
    } else if (_hasLoadedOnce && _posts.isNotEmpty) {
      child = Text(
        '已经到底了',
        style: TextStyle(
          fontFamily: kRedbookFontFamily,
          fontSize: 12,
          color: muted,
        ),
      );
    } else {
      child = const SizedBox.shrink();
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 90),
      child: Center(child: child),
    );
  }

  Widget _buildSkeleton(BuildContext context, double width) {
    final compact = width <= 680;
    final hPad = _horizontalPadding(width);
    final gap = compact ? 8.0 : 14.0;
    final columnCount = redbookColumnCount(width);
    final radius = compact ? 10.0 : 12.0;
    final barColor = context.isDark
        ? const Color(0xFF232833)
        : const Color(0xFFEEF0F4);
    final borderColor =
        context.isDark ? Colors.white.withOpacity(0.16) : const Color(0x240F172A);

    Widget bar(double fraction) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: fraction,
            child: Container(
              height: 10,
              decoration: BoxDecoration(
                color: barColor,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        );

    Widget card() => Container(
          decoration: BoxDecoration(
            color: context.surfaceColor,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: borderColor, width: 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 4 / 3.8,
                child: ColoredBox(color: barColor),
              ),
              const SizedBox(height: 12),
              bar(0.75),
              const SizedBox(height: 10),
              bar(0.55),
              const SizedBox(height: 14),
            ],
          ),
        );

    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(hPad, 2, hPad, _bottomPadding(context)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var c = 0; c < columnCount; c++) ...[
            if (c > 0) SizedBox(width: gap),
            Expanded(
              child: Column(
                children: [
                  for (var i = 0; i < 2; i++)
                    Padding(
                      padding: EdgeInsets.only(bottom: gap),
                      child: card(),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
