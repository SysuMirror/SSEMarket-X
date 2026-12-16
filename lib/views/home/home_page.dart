import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/core/models/user_model.dart';
import 'package:sse_market_x/core/services/storage_service.dart';
import 'package:sse_market_x/core/services/browse_history_service.dart';
import 'package:sse_market_x/core/skins/skin_service.dart';
import 'package:sse_market_x/core/theme/theme_spec.dart';
import 'package:sse_market_x/views/post/create_post_page.dart';
import 'package:sse_market_x/views/post/post_detail_page.dart';
import 'package:sse_market_x/views/home/redbook/redbook_home_view.dart';
import 'package:sse_market_x/views/home/search_page.dart';
import 'package:sse_market_x/views/home/teacher_page.dart';
import 'package:sse_market_x/shared/components/layout/home_header.dart';
import 'package:sse_market_x/shared/components/layout/layout_config.dart';
import 'package:sse_market_x/shared/components/loading/loading_indicator.dart';
import 'package:sse_market_x/shared/components/loading/skeleton_loader.dart';
import 'package:sse_market_x/shared/components/cards/post_card.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';
import 'package:sse_market_x/views/profile/user_profile_page.dart';
import 'package:sse_market_x/views/todo/score_page.dart';
import 'package:sse_market_x/views/miniprogram/mini_program_pull_down.dart';
import 'package:sse_market_x/views/miniprogram/mini_program_drawer.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.apiService,
    this.showHeaderAvatar = true,
    this.showHeaderAddButton = true,
    this.onPostTap,
    this.onAvatarTap,
    this.onMiniProgramsPullDown,
    this.onXiaoQiuTap,
    this.onMessagesTap,
    this.onPanelOpenChanged,
  });

  final ApiService apiService;
  final bool showHeaderAvatar;
  final bool showHeaderAddButton;
  final Function(int postId)? onPostTap;
  final VoidCallback? onAvatarTap;

  /// 首页下拉手势触发：打开微信式小程序面板。
  final VoidCallback? onMiniProgramsPullDown;

  /// 主站功能「小秋」入口。
  final VoidCallback? onXiaoQiuTap;

  /// 顶部通讯录（消息列表）入口。
  final VoidCallback? onMessagesTap;

  /// 小程序下拉面板展开/收起（用于移动端隐藏底部导航，让面板占满整屏）。
  final ValueChanged<bool>? onPanelOpenChanged;

  @override
  State<HomePage> createState() => HomePageState();
}

class _PartitionState {
  List<PostModel> posts;
  int offset;
  bool hasMore;
  bool isLoading;
  bool isRefreshing;
  bool hasLoadedOnce; // 标记是否至少加载过一次
  int newPostsCount; // 后台刷新发现的新帖子数量
  String feedMode; // 后端返回的推流模式：time / recommend

  _PartitionState({
    List<PostModel>? posts,
    this.offset = 0,
    this.hasMore = true,
    this.isLoading = false,
    this.isRefreshing = false,
    this.hasLoadedOnce = false,
    this.newPostsCount = 0,
    this.feedMode = 'time',
  }) : posts = posts ?? <PostModel>[];
}

class HomePageState extends State<HomePage> with WidgetsBindingObserver {
  static const int _pageSize = 10;

  /// 显示名称分区列表（对齐 web `CONTENT_PARTITIONS`）
  /// 旧版「院务 / 课程交流 / 打听求助 / 日常吐槽 / 求职招募」已经不再有数据，
  /// 继续保留只会让用户看到空列表，因此切到当前内容分区。
  /// 「教师」保留为 app 特有入口，复用课程专区数据。
  final List<String> _displayPartitions = <String>[
    '主页',
    '打分',
    '教师',
    '学习交流',
    '生活日常',
    '社团活动',
    '实习就业',
    '期末资料',
    '宿舍生活',
    '技术分享',
    '课程专区',
    '组团捞人',
    '其他',
  ];

  /// 显示名称 -> API 名称
  final Map<String, String> _displayToApiPartition = <String, String>{
    '主页': '主页',
    '打分': '打分',
    '教师': '课程专区',
    '学习交流': '学习交流',
    '生活日常': '生活日常',
    '社团活动': '社团活动',
    '实习就业': '实习就业',
    '期末资料': '期末资料',
    '宿舍生活': '宿舍生活',
    '技术分享': '技术分享',
    '课程专区': '课程专区',
    '组团捞人': '组团捞人',
    '其他': '其他',
  };

  /// API 名称 -> 分区状态
  final Map<String, _PartitionState> _partitionStates =
      <String, _PartitionState>{};

  /// 当前选中的显示名称分区
  int _currentPartitionIndex = 0;
  String _searchText = '';

  // 主页排序与只看精华（对齐 web HomeView）
  String _homeOrderBy = 'time_desc';
  bool _featuredOnly = false;

  UserModel _user = UserModel.empty();
  bool _loadingUser = false;

  final PageController _pageController = PageController();
  final ScrollController _tabScrollController = ScrollController();
  final Map<String, GlobalKey> _tabKeys = {};
  final Map<String, ScrollController> _scrollControllers = {};
  Timer? _autoRefreshTimer;
  bool _autoRefreshing = false;

  String get _currentDisplayPartition =>
      _displayPartitions[_currentPartitionIndex];

  /// 当前是否为小红书风格首页。
  bool get _isRedbookMode => SkinService().homeStyle == HomeStyle.redbook;

  /// 递增后以新 key 重建 RedbookHomeView，触发重新加载。
  int _redbookRefreshTick = 0;

  @override
  void initState() {
    super.initState();
    for (final entry in _displayToApiPartition.entries) {
      _partitionStates[entry.value] = _PartitionState();
      _scrollControllers[entry.value] = ScrollController();
    }
    // 初始化每个 tab 的 GlobalKey
    for (final p in _displayPartitions) {
      _tabKeys[p] = GlobalKey();
    }
    _loadUserAndInitialPosts();
    // 首页自动更新：不再等用户手动刷新，每分钟静默拉一次最新列表。
    WidgetsBinding.instance.addObserver(this);
    _startAutoRefreshTimer();
  }

  void _startAutoRefreshTimer() {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer =
        Timer.periodic(const Duration(seconds: 60), (_) => _autoRefresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startAutoRefreshTimer();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      // 退后台/不可见时暂停首页静默轮询，避免无意义的后台请求。
      _autoRefreshTimer?.cancel();
      _autoRefreshTimer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoRefreshTimer?.cancel();
    _pageController.dispose();
    _tabScrollController.dispose();
    for (final controller in _scrollControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> refresh() async {
    if (_isRedbookMode) {
      _reloadRedbook();
      return;
    }
    await _fetchPosts(refresh: true);
  }

  void _reloadRedbook() {
    if (!mounted) return;
    setState(() => _redbookRefreshTick++);
  }

  /// 静默后台刷新（不清空列表，检测新内容）
  Future<void> silentRefresh() async {
    await _fetchPosts(refresh: true, silent: true);
  }

  /// 自动刷新当前分区：
  /// - 用户在列表顶部时直接换上最新一页（真正的自动更新）；
  /// - 用户正在往下看时不打断位置，只显示「N 条新内容」提示条。
  Future<void> _autoRefresh() async {
    if (!mounted || _autoRefreshing) return;
    // 小红书风格下拉刷新即可，不参与极简列表的新帖轮询。
    if (_isRedbookMode) return;
    final displayPartition = _currentDisplayPartition;
    // 打分/教师为独立嵌入页，各自有加载逻辑。
    if (displayPartition == '打分' || displayPartition == '教师') return;
    final apiPartition =
        _displayToApiPartition[displayPartition] ?? displayPartition;
    final state = _partitionStates[apiPartition];
    if (state == null || !state.hasLoadedOnce || state.isLoading) return;
    // 推荐流每次请求都会轮换内容，不再做新帖轮询/提示。
    if (state.feedMode == 'recommend') return;
    // 非默认排序 / 只看精华不走新帖轮询，避免打乱当前排序视图。
    if (displayPartition == '主页' &&
        (_featuredOnly || _homeOrderBy != 'time_desc')) {
      return;
    }

    _autoRefreshing = true;
    try {
      final params = GetPostsParams(
        limit: _pageSize,
        offset: 0,
        partition: apiPartition,
        searchsort: 'home',
        searchinfo: _searchText,
        userTelephone: _user.phone,
        tag: '',
        orderBy: displayPartition == '主页' ? _homeOrderBy : '',
      );
      final feed = await widget.apiService.getPostsFeed(params);
      final list = feed.posts;
      if (!mounted) return;
      if (feed.isRecommend) {
        // 设置刚切到推荐流：直接换上推荐结果，不再比对新帖。
        setState(() {
          state.posts = list;
          state.offset = list.length;
          state.hasMore = list.length == _pageSize;
          state.hasLoadedOnce = true;
          state.newPostsCount = 0;
          state.feedMode = 'recommend';
        });
        if (apiPartition == _currentApiPartition) {
          _saveCachedPosts(list, apiPartition);
        }
        return;
      }
      final existingIds = state.posts.map((p) => p.id).toSet();
      final newCount = list.where((p) => !existingIds.contains(p.id)).length;
      final feedModeChanged = state.feedMode != feed.feedMode;
      state.feedMode = feed.feedMode;
      if (newCount == 0) {
        if (feedModeChanged) setState(() {});
        return;
      }

      final scroll = _scrollControllers[apiPartition];
      final atTop =
          scroll == null || !scroll.hasClients || scroll.offset <= 24;
      if (atTop) {
        setState(() {
          state.posts = list;
          state.offset = list.length;
          state.hasMore = list.length == _pageSize;
          state.hasLoadedOnce = true;
          state.newPostsCount = 0;
        });
        if (apiPartition == _currentApiPartition) {
          _saveCachedPosts(list, apiPartition);
        }
      } else {
        setState(() => state.newPostsCount = newCount);
      }
    } catch (e) {
      debugPrint('自动刷新失败: $e');
    } finally {
      _autoRefreshing = false;
    }
  }

  /// 从本地缓存加载帖子列表
  Future<void> _loadCachedPosts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey = 'posts_cache_${_currentApiPartition}';
      final cachedJson = prefs.getString(cacheKey);

      if (cachedJson != null && cachedJson.isNotEmpty) {
        final List<dynamic> jsonList = jsonDecode(cachedJson);
        final cachedPosts =
            jsonList.map((json) => PostModel.fromDynamic(json)).toList();

        if (cachedPosts.isNotEmpty && mounted) {
          setState(() {
            _partitionStates[_currentApiPartition] = _PartitionState(
              posts: cachedPosts,
              offset: cachedPosts.length,
              hasMore: true,
              isLoading: false,
              isRefreshing: false,
              hasLoadedOnce: true,
              newPostsCount: 0,
            );
          });
          return; // 成功加载缓存，直接返回
        }
      }

      // 没有缓存或加载失败，标记需要显示骨架屏
      if (mounted) {
        setState(() {
          _loadingUser = true;
        });
      }
    } catch (e) {
      debugPrint('加载缓存帖子失败: $e');
      // 加载失败，标记需要显示骨架屏
      if (mounted) {
        setState(() {
          _loadingUser = true;
        });
      }
    }
  }

  /// 保存帖子列表到本地缓存
  Future<void> _saveCachedPosts(List<PostModel> posts,
      [String? apiPartition]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey = 'posts_cache_${apiPartition ?? _currentApiPartition}';
      final jsonList = posts.map((post) => post.toJson()).toList();
      await prefs.setString(cacheKey, jsonEncode(jsonList));
    } catch (e) {
      debugPrint('保存缓存帖子失败: $e');
    }
  }

  Future<void> _loadUserAndInitialPosts() async {
    // 1. 先从 StorageService 获取缓存的用户数据（即时显示）
    final storageService = StorageService();
    if (storageService.isLoggedIn && storageService.user != null) {
      if (!mounted) return;
      setState(() {
        _user = storageService.user!;
        _loadingUser = false; // 有用户缓存，先不显示加载状态
      });

      // 2. 尝试从本地缓存加载帖子列表（同步判断，异步加载）
      await _loadCachedPosts();

      // 3. 后台静默刷新最新帖子（如果有缓存数据）
      if (_currentState.hasLoadedOnce) {
        _fetchPosts(refresh: true, silent: true);
      } else {
        // 没有缓存，正常加载
        _fetchPosts(refresh: true);
      }
    } else {
      // 没有用户缓存，显示加载状态
      setState(() {
        _loadingUser = true;
      });
      _fetchPosts(refresh: true);
    }
  }

  String get _currentApiPartition =>
      _displayToApiPartition[_currentDisplayPartition] ??
      _currentDisplayPartition;

  _PartitionState get _currentState =>
      _partitionStates[_currentApiPartition] ?? _PartitionState();

  Future<void> _fetchPosts({required bool refresh, bool silent = false}) async {
    // 请求发出后用户可能已切走分区，结果需写回发起请求的分区。
    final apiPartition = _currentApiPartition;
    final state = _partitionStates[apiPartition] ?? _PartitionState();
    if (state.isLoading) return;

    // 静默刷新：不清空列表，不显示加载状态
    final newState = _PartitionState(
      posts: (refresh && !silent) ? <PostModel>[] : state.posts,
      offset: refresh ? 0 : state.offset,
      hasMore: state.hasMore,
      isLoading: !silent, // 静默刷新时不显示加载状态
      isRefreshing: refresh && !silent,
      hasLoadedOnce: state.hasLoadedOnce,
      newPostsCount: state.newPostsCount,
      feedMode: state.feedMode,
    );

    if (!silent) {
      setState(() {
        _partitionStates[apiPartition] = newState;
      });
    }

    try {
      final isHomePartition = apiPartition == '主页';
      final params = GetPostsParams(
        limit: _pageSize,
        offset: newState.offset,
        partition: isHomePartition && _featuredOnly
            ? '精华帖'
            : apiPartition,
        searchsort: 'home',
        searchinfo: _searchText,
        userTelephone: _user.phone,
        tag: '',
        orderBy: isHomePartition ? _homeOrderBy : '',
      );

      final feed = await widget.apiService.getPostsFeed(params);
      final list = feed.posts;
      final isRecommend = feed.isRecommend;

      // 静默刷新：比较新旧数据，计算新帖子数量
      int newCount = 0;
      List<PostModel> finalPosts;

      if (silent && refresh && state.posts.isNotEmpty && !isRecommend) {
        // 静默刷新模式：不立即更新列表，只记录新帖子数量
        final existingIds = state.posts.map((p) => p.id).toSet();
        newCount = list.where((p) => !existingIds.contains(p.id)).length;
        if (newCount == 0 &&
            feed.feedMode == state.feedMode &&
            state.hasLoadedOnce) {
          // 内容与流模式均未变化：跳过 setState，避免重建整个首页。
          return;
        }
        finalPosts = state.posts; // 保持原列表
      } else {
        // 正常刷新或加载更多；推荐流下内容会轮换，直接替换。
        finalPosts = refresh ? list : <PostModel>[...newState.posts, ...list];
        newCount = 0;
      }

      final updated = _PartitionState(
        posts: finalPosts,
        offset: refresh ? list.length : newState.offset + list.length,
        hasMore: list.length == _pageSize,
        isLoading: false,
        isRefreshing: false,
        hasLoadedOnce: true,
        newPostsCount: newCount,
        feedMode: feed.feedMode,
      );

      if (!mounted) return;
      setState(() {
        _partitionStates[apiPartition] = updated;
      });

      // 保存到缓存（仅在默认主页时间流时，避免把排序/精华结果当作默认缓存）
      if (!silent &&
          refresh &&
          apiPartition == '主页' &&
          !_featuredOnly &&
          _homeOrderBy == 'time_desc') {
        _saveCachedPosts(finalPosts, apiPartition);
      }
    } finally {
      if (mounted && !silent) {
        final st = _partitionStates[apiPartition] ?? _PartitionState();
        _partitionStates[apiPartition] = _PartitionState(
          posts: st.posts,
          offset: st.offset,
          hasMore: st.hasMore,
          isLoading: false,
          isRefreshing: false,
          hasLoadedOnce: st.hasLoadedOnce,
          newPostsCount: st.newPostsCount,
          feedMode: st.feedMode,
        );
      }
    }
  }

  void _onPartitionTap(String partition) {
    final index = _displayPartitions.indexOf(partition);
    if (index == -1 || index == _currentPartitionIndex) return;
    if (_isRedbookMode) {
      setState(() => _currentPartitionIndex = index);
      _scrollToTab(partition);
      return;
    }
    // 点击分区标签时直接切换到目标页，避免动画滚动经过中间页造成不必要的渲染
    _pageController.jumpToPage(index);
  }

  void _onPageChanged(int index) {
    setState(() {
      _currentPartitionIndex = index;
    });
    _scrollToTab(_displayPartitions[index]);

    // 加载当前分区数据
    if (_currentState.posts.isEmpty && !_currentState.isLoading) {
      _fetchPosts(refresh: true);
    }
  }

  /// 滚动 Tab 栏到指定分区
  void _scrollToTab(String partition) {
    final key = _tabKeys[partition];
    if (key?.currentContext != null) {
      Scrollable.ensureVisible(
        key!.currentContext!,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
        alignment: 0.3, // 让选中的 tab 靠左一点显示
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // 依赖 SkinScope 继承通知器：在设置页切换首页风格/主题后自动重建。
    final skin = context.dependOnInheritedWidgetOfExactType<SkinScope>()?.notifier ??
        SkinService();
    final isRedbook = skin.homeStyle == HomeStyle.redbook;
    return MiniProgramPullDownHost(
      topOffset: 0,
      onOpenChanged: widget.onPanelOpenChanged,
      panelBuilder: (context, close) => MiniProgramPanel(onClose: close),
      // 头部 + 标签栏 + 列表作为一个整体：下拉时一起下移，
      // 小程序面板在下面像抽屉一样被拉开，展开后占满整屏。
      // 两种首页风格共用同一套头部（头像/在线人数/通讯录/日夜间切换/搜索/发帖/分区标签），
      // 仅下方内容区不同：极简为 PageView 分区列表，小红书为瀑布流卡片。
      child: Column(
        children: [
          _buildHeader(context),
          Expanded(
            child: isRedbook
                ? _buildRedbookBody(context)
                : PageView.builder(
                    controller: _pageController,
                    onPageChanged: _onPageChanged,
                    itemCount: _displayPartitions.length,
                    itemBuilder: (context, index) {
                      final partition = _displayPartitions[index];

                      // 打分分区：嵌入打分列表（新版 /auth/rating/*）
                      if (partition == '打分') {
                        final layoutConfig = LayoutConfig.of(context);
                        return ScorePage(
                          apiService: widget.apiService,
                          embedded: true,
                          embeddedTopPadding: 0,
                          onPostTap: layoutConfig?.onPostTap,
                        );
                      }

                      // 教师分区使用独立页面
                      if (partition == '教师') {
                        final layoutConfig = LayoutConfig.of(context);
                        final onPostTap =
                            layoutConfig?.onPostTap ?? widget.onPostTap;
                        return TeacherPage(
                          apiService: widget.apiService,
                          onPostTap: onPostTap,
                          contentPadding: EdgeInsets.zero,
                        );
                      }

                      final apiPartition =
                          _displayToApiPartition[partition] ?? partition;
                      final state =
                          _partitionStates[apiPartition] ?? _PartitionState();
                      return _buildPostList(state, partition, 0);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRedbookBody(BuildContext context) {
    final layoutConfig = LayoutConfig.of(context);
    final onPostTap = layoutConfig?.onPostTap ?? widget.onPostTap;
    final partition = _currentDisplayPartition;
    if (partition == '打分') {
      return ScorePage(
        apiService: widget.apiService,
        embedded: true,
        embeddedTopPadding: 0,
        onPostTap: onPostTap,
      );
    }
    if (partition == '教师') {
      return TeacherPage(
        apiService: widget.apiService,
        onPostTap: onPostTap,
        contentPadding: EdgeInsets.zero,
      );
    }
    return RedbookHomeView(
      key: ValueKey<String>('redbook-$partition-$_redbookRefreshTick'),
      apiService: widget.apiService,
      partition: _displayToApiPartition[partition] ?? partition,
      onPostTap: onPostTap,
    );
  }

  Widget _buildPostList(
      _PartitionState state, String partition, double topPadding) {
    final isDense = partition == '课程';
    final apiPartition =
        _displayToApiPartition[partition] ?? partition; // 获取 API 分区名
    final layoutConfig = LayoutConfig.of(context);
    final onPostTap = layoutConfig?.onPostTap ?? widget.onPostTap;

    // Bottom padding for mobile bottom nav
    // Top padding includes header height
    final bottomPadding =
        kBottomNavigationBarHeight + MediaQuery.of(context).padding.bottom;

    // 只在首次加载且列表为空时显示骨架屏
    // 如果已经加载过（hasLoadedOnce），即使列表为空也不显示骨架屏（可能是真的没有数据）
    if (!state.hasLoadedOnce &&
        (_loadingUser || state.isLoading) &&
        state.posts.isEmpty) {
      return Padding(
        padding: EdgeInsets.only(top: topPadding + 8, bottom: bottomPadding),
        child: _buildSkeletonLoader(isDense),
      );
    }

    // 「为你推荐」徽标：仅主页默认流在推荐生效时显示。
    final showRecommendBadge =
        partition == '主页' && state.feedMode == 'recommend' && !_featuredOnly;
    // 主页排序 / 只看精华工具条（推荐流生效时隐藏，对齐 web HomeView）。
    final showHomeToolbar = partition == '主页' &&
        (state.feedMode != 'recommend' || _featuredOnly);
    final leadingCount =
        (showRecommendBadge ? 1 : 0) + (showHomeToolbar ? 1 : 0);

    return Container(
      color: context.backgroundColor, // Use consistent background color
      child: Stack(
        children: [
          ListView.builder(
            controller: _scrollControllers[apiPartition],
            padding: EdgeInsets.only(
                top: topPadding + 8, bottom: bottomPadding + 16),
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: state.posts.length + 1 + leadingCount,
            itemBuilder: (context, index) {
              var headerIndex = 0;
              if (showHomeToolbar && index == headerIndex++) {
                return _buildHomeToolbar();
              }
              if (showRecommendBadge && index == headerIndex++) {
                return _buildRecommendBadge();
              }
              final postIndex = index - leadingCount;
              // 检查是否需要加载更多
              if (postIndex == state.posts.length) {
                if (state.hasMore && !state.isLoading) {
                  Future.microtask(() => _fetchPosts(refresh: false));
                }

                // 底部提示
                if (state.isLoading && !state.isRefreshing) {
                  return _buildLoadMoreIndicator();
                }
                if (!state.hasMore && state.posts.isNotEmpty) {
                  return _buildNoMoreData();
                }
                return const SizedBox.shrink();
              }

              final post = state.posts[postIndex];
              return PostCard(
                post: post,
                isDense: isDense,
                onAvatarTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => UserProfilePage(
                        apiService: widget.apiService,
                        userId: 0,
                        userPhone: post.authorPhone,
                      ),
                    ),
                  );
                },
                onTap: () async {
                  // 添加到浏览历史（在点击时记录）
                  final postWithPartition = PostModel(
                    id: post.id,
                    title: post.title,
                    content: post.content,
                    partition: apiPartition, // 使用 API 分区名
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

                  if (onPostTap != null) {
                    onPostTap(post.id);
                    return;
                  }
                  final result =
                      await Navigator.of(context).push<Map<String, dynamic>?>(
                    MaterialPageRoute(
                      builder: (_) => PostDetailPage(
                        postId: post.id,
                        apiService: widget.apiService,
                        initialPost: post, // 传递初始数据，优化加载体验
                      ),
                    ),
                  );
                  // 处理返回的数据
                  if (result != null) {
                    if (result['deleted'] == true) {
                      // 删除帖子：从列表中移除
                      setState(() {
                        state.posts.removeWhere((p) => p.id == post.id);
                      });
                    } else {
                      // 更新点赞状态
                      final newIsLiked = result['isLiked'] as bool?;
                      final newLikeCount = result['likeCount'] as int?;
                      if (newIsLiked != null && newLikeCount != null) {
                        final idx =
                            state.posts.indexWhere((p) => p.id == post.id);
                        if (idx != -1) {
                          setState(() {
                            state.posts[idx] = state.posts[idx].copyWithLike(
                              isLiked: newIsLiked,
                              likeCount: newLikeCount,
                            );
                          });
                        }
                      }
                    }
                  }
                },
                onLikeTap: () async {
                  return await widget.apiService.likePost(post.id, _user.phone);
                },
              );
            },
          ),
          // 下拉刷新时顶部显示 Loading
          if (state.isRefreshing && state.posts.isNotEmpty)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _buildRefreshingIndicator(),
            ),
          // 新帖子提示条
          if (state.newPostsCount > 0)
            Positioned(
              top: 8,
              left: 0,
              right: 0,
              child: _buildNewPostsIndicator(state.newPostsCount),
            ),
        ],
      ),
    );
  }

  String _sortFieldOf(String orderBy) {
    final parts = orderBy.split('_');
    return parts.isNotEmpty && parts.first.isNotEmpty ? parts.first : 'time';
  }

  bool _sortDescOf(String orderBy) => !orderBy.endsWith('_asc');

  String _orderByFor(String field, bool desc) =>
      '${field}_${desc ? 'desc' : 'asc'}';

  void _onSortTap(String field) {
    if (_currentDisplayPartition != '主页') return;
    final sameField = _sortFieldOf(_homeOrderBy) == field;
    final desc = sameField ? !_sortDescOf(_homeOrderBy) : true;
    setState(() {
      _homeOrderBy = _orderByFor(field, desc);
    });
    _reloadHomeList();
  }

  void _onToggleFeatured() {
    if (_currentDisplayPartition != '主页') return;
    setState(() {
      _featuredOnly = !_featuredOnly;
      _homeOrderBy = 'time_desc';
    });
    _reloadHomeList();
  }

  Future<void> _reloadHomeList() async {
    final state = _currentState;
    setState(() {
      _partitionStates[_currentApiPartition] =
          _PartitionState(feedMode: state.feedMode);
    });
    await _fetchPosts(refresh: true);
  }

  /// 主页排序工具条 + 「只看精华」（对齐 web HomeView）。
  Widget _buildHomeToolbar() {
    final activeField = _sortFieldOf(_homeOrderBy);
    final desc = _sortDescOf(_homeOrderBy);
    final sorts = <({String field, String label, IconData icon})>[
      (field: 'time', label: '时间', icon: Icons.schedule),
      (field: 'like', label: '点赞', icon: Icons.favorite_border),
      (field: 'comment', label: '回复', icon: Icons.mode_comment_outlined),
      (field: 'browse', label: '浏览', icon: Icons.visibility_outlined),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final s in sorts) ...[
              _buildSortChip(
                label: s.label,
                icon: s.icon,
                active: activeField == s.field,
                desc: desc,
                onTap: () => _onSortTap(s.field),
              ),
              const SizedBox(width: 6),
            ],
            _buildFeaturedChip(),
          ],
        ),
      ),
    );
  }

  Widget _buildSortChip({
    required String label,
    required IconData icon,
    required bool active,
    required bool desc,
    required VoidCallback onTap,
  }) {
    final color = active ? context.accentColor : context.textSecondaryColor;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? context.accentColor.withOpacity(0.1)
              : context.surfaceColor,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                color: color,
              ),
            ),
            if (active) ...[
              const SizedBox(width: 2),
              Icon(desc ? Icons.arrow_downward : Icons.arrow_upward,
                  size: 12, color: color),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFeaturedChip() {
    final active = _featuredOnly;
    final color = active ? context.accentColor : context.textSecondaryColor;
    return GestureDetector(
      onTap: _onToggleFeatured,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? context.accentColor.withOpacity(0.1)
              : context.surfaceColor,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(active ? Icons.star : Icons.star_border,
                size: 14, color: color),
            const SizedBox(width: 4),
            Text(
              '只看精华',
              style: TextStyle(
                fontSize: 12,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 「为你推荐」徽标（对齐 web HomeView `home-page__rec-badge`）。
  Widget _buildRecommendBadge() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Tooltip(
          message: '按你的浏览、点赞、评论等兴趣信号排序，可在设置中关闭',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: context.accentColor.withOpacity(0.08),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.auto_awesome,
                  size: 13,
                  color: context.accentColor,
                ),
                const SizedBox(width: 4),
                Text(
                  '为你推荐',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.accentColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 骨架屏加载器（初始加载/切换分区）
  Widget _buildSkeletonLoader(bool isDense) {
    return PostListSkeleton(itemCount: 5, isDense: isDense);
  }

  /// 下拉刷新时顶部指示器（移除，使用系统自带的刷新指示器）
  Widget _buildRefreshingIndicator() {
    // 不再显示额外的刷新指示器，RefreshIndicator 已经提供了视觉反馈
    return const SizedBox.shrink();
  }

  /// 加载更多指示器
  Widget _buildLoadMoreIndicator() {
    return const Center(
      child: LoadingRow(message: '加载更多...', size: 16),
    );
  }

  /// 没有更多数据提示
  Widget _buildNoMoreData() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Text(
          '已经到底啦',
          style: TextStyle(fontSize: 12, color: context.textSecondaryColor),
        ),
      ),
    );
  }

  /// 新帖子提示条
  Widget _buildNewPostsIndicator(int count) {
    return Center(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            // 点击后刷新列表
            _fetchPosts(refresh: true);
          },
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  context.accentColor,
                  context.accentColor.withOpacity(0.9),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: context.accentColor.withOpacity(0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.fiber_new_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 6),
                Text(
                  '$count 条新内容',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.touch_app_rounded,
                  color: Colors.white,
                  size: 14,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final layoutConfig = LayoutConfig.of(context);
    final onPostTap = layoutConfig?.onPostTap ?? widget.onPostTap;
    final showAvatar = layoutConfig != null
        ? !layoutConfig.isDesktop
        : widget.showHeaderAvatar;
    final showAddButton = layoutConfig != null
        ? !layoutConfig.isDesktop
        : widget.showHeaderAddButton;

    return HomeHeader(
        user: _user,
        showAvatar: showAvatar,
        showAddButton: showAddButton,
        currentPartition: _currentDisplayPartition,
        displayPartitions: _displayPartitions,
        tabScrollController: _tabScrollController,
        tabKeys: _tabKeys,
        onPartitionTap: _onPartitionTap,
        onAvatarTap: widget.onAvatarTap,
        onSearchTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => SearchPage(
                apiService: widget.apiService,
                partition:
                    _displayToApiPartition[_currentDisplayPartition] ?? '主页',
                onPostTap: onPostTap, // 传递三栏布局的回调
              ),
            ),
          );
        },
        // 移动端靠自动刷新/下拉手势，不再占用头部空间放刷新按钮。
        onRefreshTap:
            showAvatar ? null : _refreshCurrentView,
        // 桌面端（Windows / Linux / 平板多栏）没有触摸下拉，补一个显式入口。
        onMiniProgramsTap: !showAvatar ? widget.onMiniProgramsPullDown : null,
        onXiaoQiuTap: widget.onXiaoQiuTap,
        onMessagesTap: widget.onMessagesTap,
        onAddPostTap: () async {
          final result = await Navigator.of(context).push<bool>(
            MaterialPageRoute(
              builder: (_) => CreatePostPage(
                apiService: widget.apiService,
                fromRatingPage: _currentDisplayPartition == '打分',
              ),
            ),
          );
          // 如果发布成功，刷新当前分区
          if (result == true) {
            _refreshCurrentView();
          }
        },
    );
  }

  void _refreshCurrentView() {
    if (_isRedbookMode) {
      _reloadRedbook();
    } else {
      _fetchPosts(refresh: true);
    }
  }
}
