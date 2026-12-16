import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/core/models/user_model.dart';
import 'package:sse_market_x/core/models/user_search_model.dart';
import 'package:sse_market_x/core/utils/level_utils.dart';
import 'package:sse_market_x/core/utils/time_utils.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/views/post/post_detail_page.dart';
import 'package:sse_market_x/shared/components/loading/skeleton_loader.dart';
import 'package:sse_market_x/shared/components/loading/loading_indicator.dart';
import 'package:sse_market_x/shared/components/cards/post_card.dart';
import 'package:sse_market_x/shared/components/media/cached_image.dart';
import 'package:sse_market_x/shared/components/media/default_avatar.dart';
import 'package:sse_market_x/shared/components/overlays/custom_dialog.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';
import 'package:sse_market_x/views/profile/user_profile_page.dart';

/// 搜索页面
class SearchPage extends StatefulWidget {
  final ApiService apiService;
  final String partition;
  final Function(int postId)? onPostTap;

  const SearchPage({
    super.key,
    required this.apiService,
    required this.partition,
    this.onPostTap,
  });

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();

  List<PostModel> _posts = [];
  List<PostModel> _hotPosts = [];
  List<UserSearchUser> _userResults = [];
  bool _userLoading = false;
  int _userSearchSeq = 0;
  List<String> _searchHistory = [];
  UserModel _user = UserModel.empty();
  bool _isLoading = false;
  bool _isLoadingHotPosts = false;
  bool _hasSearched = false; // 是否已执行过搜索
  bool _hasMore = true;
  int _offset = 0;
  static const int _pageSize = 20;
  static const int _maxHotPosts = 6; // 热榜最多显示6条
  static const int _maxHistoryCount = 10; // 最多保存10条历史记录
  static const String _historyKey = 'search_history';

  final Map<String, String> _apiToDisplayPartition = {
    '主页': '主页',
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
    // 旧分区名兜底
    '课程交流': '课程专区',
  };

  String get _displayPartition =>
      _apiToDisplayPartition[widget.partition] ?? widget.partition;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadUser();
    _loadHotPosts();
    _loadSearchHistory();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 添加小延迟避免键盘事件冲突
      Future.delayed(const Duration(milliseconds: 100), () {
        if (mounted) {
          _focusNode.requestFocus();
        }
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadUser() async {
    try {
      final user = await widget.apiService.getUserInfo();
      if (mounted) {
        setState(() => _user = user);
      }
    } catch (e) {
      debugPrint('获取用户信息失败: $e');
    }
  }

  Future<void> _loadHotPosts() async {
    setState(() => _isLoadingHotPosts = true);

    try {
      final hotPosts = await widget.apiService.getHeatPosts();
      if (mounted) {
        setState(() {
          _hotPosts = hotPosts.take(_maxHotPosts).toList();
          _isLoadingHotPosts = false;
        });
      }
    } catch (e) {
      debugPrint('加载热榜帖子失败: $e');
      if (mounted) {
        setState(() => _isLoadingHotPosts = false);
      }
    }
  }

  // ===== 搜索历史相关 =====

  Future<void> _loadSearchHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final history = prefs.getStringList(_historyKey) ?? [];
    if (mounted) {
      setState(() => _searchHistory = history);
    }
  }

  Future<void> _saveSearchHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_historyKey, _searchHistory);
  }

  void _addToHistory(String keyword) {
    if (keyword.isEmpty) return;
    setState(() {
      _searchHistory.remove(keyword); // 移除重复项
      _searchHistory.insert(0, keyword); // 添加到开头
      if (_searchHistory.length > _maxHistoryCount) {
        _searchHistory = _searchHistory.take(_maxHistoryCount).toList();
      }
    });
    _saveSearchHistory();
  }

  Future<void> _deleteHistoryItem(String keyword) async {
    final confirm = await showCustomDialog(
      context: context,
      title: '删除记录',
      content: '确定要删除"$keyword"吗？',
      cancelText: '取消',
      confirmText: '删除',
      confirmColor: AppColors.error,
    );

    if (confirm == true && mounted) {
      setState(() => _searchHistory.remove(keyword));
      _saveSearchHistory();
    }
  }

  Future<void> _clearAllHistory() async {
    final confirm = await showCustomDialog(
      context: context,
      title: '清空历史',
      content: '确定要清空所有搜索历史吗？',
      cancelText: '取消',
      confirmText: '清空',
      confirmColor: AppColors.error,
    );

    if (confirm == true && mounted) {
      setState(() => _searchHistory.clear());
      _saveSearchHistory();
    }
  }

  // ===== 搜索相关 =====

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      if (!_isLoading && _hasMore) {
        _loadPosts(refresh: false);
      }
    }
  }

  /// 顶部「相关用户」卡片：与帖子搜索并行，失败不影响帖子结果。
  Future<void> _loadUserCards() async {
    final query = _searchController.text.trim();
    final seq = ++_userSearchSeq;
    if (query.isEmpty) {
      if (mounted) {
        setState(() {
          _userResults = [];
          _userLoading = false;
        });
      }
      return;
    }
    setState(() => _userLoading = true);
    final users = await widget.apiService.searchUsers(query, limit: 3);
    if (!mounted || seq != _userSearchSeq) return;
    setState(() {
      _userResults = users;
      _userLoading = false;
    });
  }

  Future<void> _loadPosts({required bool refresh}) async {
    if (_isLoading) return;
    if (_searchController.text.trim().isEmpty) return;

    setState(() {
      _isLoading = true;
      if (refresh) {
        _offset = 0;
        _posts = [];
      }
    });

    try {
      final posts = await widget.apiService.getPosts(
        GetPostsParams(
          limit: _pageSize,
          offset: _offset,
          partition: widget.partition,
          searchsort: 'home',
          searchinfo: _searchController.text.trim(),
          userTelephone: _user.phone,
          tag: '',
        ),
      );

      if (!mounted) return;

      setState(() {
        if (refresh) {
          _posts = posts;
        } else {
          _posts.addAll(posts);
        }
        _offset += posts.length;
        _hasMore = posts.length == _pageSize;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('搜索失败: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _onSearch() {
    final keyword = _searchController.text.trim();
    if (keyword.isEmpty) return;
    _focusNode.unfocus();

    _addToHistory(keyword);
    setState(() => _hasSearched = true);
    _loadUserCards();
    _loadPosts(refresh: true);
  }

  void _onHistoryTap(String keyword) {
    _searchController.text = keyword;
    _onSearch();
  }

  void _onHotPostTap(int postId) {
    if (widget.onPostTap != null) {
      widget.onPostTap!(postId);
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PostDetailPage(
          postId: postId,
          apiService: widget.apiService,
        ),
      ),
    );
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
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: context.textPrimaryColor),
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: Container(
          height: 36,
          margin: const EdgeInsets.only(right: 8),
          decoration: BoxDecoration(
            color: context.backgroundColor,
            borderRadius: BorderRadius.circular(18),
          ),
          child: TextField(
            controller: _searchController,
            focusNode: _focusNode,
            textAlignVertical: TextAlignVertical.center, // 确保文字垂直居中
            decoration: InputDecoration(
              hintText: '在$_displayPartition分区内搜索',
              hintStyle: TextStyle(
                color: context.textSecondaryColor,
                fontSize: 14,
              ),
              border: InputBorder.none,
              isDense: true,
              contentPadding:
                  const EdgeInsets.only(left: 12), // 稍微增加左边距，替代原来的图标位置
              suffixIcon: ValueListenableBuilder<TextEditingValue>(
                valueListenable: _searchController,
                builder: (context, value, child) {
                  if (value.text.isEmpty) return const SizedBox.shrink();
                  return IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: Icon(Icons.clear,
                        size: 18, color: context.textSecondaryColor),
                    onPressed: () {
                      _searchController.clear();
                      _userSearchSeq++;
                      setState(() {
                        _posts.clear();
                        _userResults = [];
                        _userLoading = false;
                        _hasSearched = false;
                      });
                    },
                  );
                },
              ),
            ),
            style: TextStyle(fontSize: 14, color: context.textPrimaryColor),
            textInputAction: TextInputAction.search,
            cursorColor: context.accentColor,
            onSubmitted: (_) => _onSearch(),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: _onSearch,
              child: const Text(
                '搜索',
                style: TextStyle(fontSize: 14, color: AppColors.primary),
              ),
            ),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    // 未执行过搜索时显示历史和热榜
    if (!_hasSearched) {
      return _buildDiscoveryContent();
    }

    // 检查是否为纯数字
    final keyword = _searchController.text.trim();
    final isNumeric = RegExp(r'^\d+$').hasMatch(keyword);
    final postId = isNumeric ? int.parse(keyword) : null;
    final hasUsers = _userLoading || _userResults.isNotEmpty;

    if (_isLoading && _posts.isEmpty) {
      return SingleChildScrollView(
        child: Column(
          children: [
            if (postId != null) _buildIdJumpCard(postId),
            if (hasUsers) _buildUserSection(),
            const PostListSkeleton(itemCount: 5, isDense: false),
          ],
        ),
      );
    }

    if (_posts.isEmpty && !_isLoading) {
      return SingleChildScrollView(
        child: Column(
          children: [
            if (postId != null) _buildIdJumpCard(postId),
            if (hasUsers) _buildUserSection(),
            const SizedBox(height: 60),
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.search_off,
                      size: 64, color: context.textSecondaryColor),
                  const SizedBox(height: 16),
                  Text(
                    '未找到相关内容',
                    style: TextStyle(
                        fontSize: 14, color: context.textSecondaryColor),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final headCount = (postId != null ? 1 : 0) + (hasUsers ? 1 : 0);
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      itemCount: headCount + _posts.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        var i = index;
        if (postId != null) {
          if (i == 0) return _buildIdJumpCard(postId);
          i--;
        }
        if (hasUsers) {
          if (i == 0) return _buildUserSection();
          i--;
        }
        if (i >= _posts.length) {
          return const LoadingRow();
        }
        final post = _posts[i];
        return PostCard(
          post: post,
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
            final result =
                await Navigator.of(context).push<Map<String, dynamic>?>(
              MaterialPageRoute(
                builder: (_) => PostDetailPage(
                  postId: post.id,
                  apiService: widget.apiService,
                  initialPost: post, // 传递初始数据
                ),
              ),
            );
            if (result != null) {
              if (result['deleted'] == true) {
                setState(() => _posts.removeWhere((p) => p.id == post.id));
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
          },
          onLikeTap: () async {
            return widget.apiService.likePost(post.id, _user.phone);
          },
        );
      },
    );
  }

  // ===== 相关用户卡片（对齐 web `UserSearchCard.vue`） =====

  static const List<List<Color>> _coverPalettes = <List<Color>>[
    <Color>[Color(0xFFFFE4EC), Color(0xFFFFC2D4)],
    <Color>[Color(0xFFFFF3D6), Color(0xFFFFD9A0)],
    <Color>[Color(0xFFE0F2FF), Color(0xFFB8DCFF)],
    <Color>[Color(0xFFE8FFEA), Color(0xFFC2F0CD)],
    <Color>[Color(0xFFF3E8FF), Color(0xFFDDC4FF)],
    <Color>[Color(0xFFFFE9D6), Color(0xFFFFC9A3)],
    <Color>[Color(0xFFE6FBF8), Color(0xFFB8EEE5)],
    <Color>[Color(0xFFFDF0F7), Color(0xFFF6D0E4)],
  ];

  /// 稳定哈希：同一帖子每次渲染都得到同一张生成封面。
  int _seedOf(UserSearchPostCard post) {
    final text = '${post.postID}|${post.title}';
    var hash = 0x811C9DC5;
    for (final code in text.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }

  Widget _buildDefaultUserAvatar(UserSearchUser user) {
    return DefaultAvatar(
      userId: user.userID,
      seed: user.name,
      width: 42,
      height: 42,
    );
  }

  void _openUserProfile(int userId) {
    if (userId <= 0) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UserProfilePage(
          apiService: widget.apiService,
          userId: userId,
        ),
      ),
    );
  }

  void _openPostFromUser(UserSearchPostCard card) {
    if (card.postID <= 0) return;
    if (widget.onPostTap != null) {
      widget.onPostTap!(card.postID);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PostDetailPage(
          postId: card.postID,
          apiService: widget.apiService,
        ),
      ),
    );
  }

  Widget _buildUserSection() {
    if (_userLoading && _userResults.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        child: Row(
          children: [
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            ),
            const SizedBox(width: 8),
            Text(
              '正在搜索相关用户…',
              style: TextStyle(
                  fontSize: 12, color: context.textSecondaryColor),
            ),
          ],
        ),
      );
    }
    if (_userResults.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            '相关用户',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.textPrimaryColor,
            ),
          ),
        ),
        for (final user in _userResults) _buildUserCard(user),
      ],
    );
  }

  Widget _generatedCover(UserSearchPostCard post, List<Color> palette) {
    return Container(
      width: 104,
      height: 92,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: palette,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              post.title.isNotEmpty
                  ? post.title
                  : (post.partition.isNotEmpty ? post.partition : '帖子'),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF3B3B3B),
                height: 1.25,
              ),
            ),
          ),
          Text(
            post.partition.isNotEmpty ? post.partition : '帖子',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: Color(0x993B3B3B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUserPostThumb(UserSearchPostCard post) {
    final palette = _coverPalettes[_seedOf(post) % _coverPalettes.length];
    final cover = post.coverUrl;
    final timeText = TimeUtils.formatRelativeTime(post.postTime);
    final meta = timeText.isNotEmpty
        ? '${post.browseNum} 浏览 · $timeText'
        : '${post.browseNum} 浏览';
    return GestureDetector(
      onTap: () => _openPostFromUser(post),
      child: SizedBox(
        width: 104,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: cover.isNotEmpty
                  ? CachedImage(
                      imageUrl: cover,
                      width: 104,
                      height: 92,
                      fit: BoxFit.cover,
                      category: CacheCategory.post,
                      errorWidget: _generatedCover(post, palette),
                    )
                  : _generatedCover(post, palette),
            ),
            const SizedBox(height: 4),
            Text(
              post.title.isNotEmpty ? post.title : '无标题',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: context.textPrimaryColor,
              ),
            ),
            Text(
              meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                color: context.textTertiaryColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserCard(UserSearchUser user) {
    final levelText = LevelUtils.getLevelName(user.score).split(' ').first;
    final levelColor = LevelUtils.getLevelColor(user.score);
    final meta = '${user.postCount} 个帖子 · ${user.receivedLikeNum} 获赞';
    final hasPosts = !user.hidden && user.posts.isNotEmpty;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.dividerColor.withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: () => _openUserProfile(user.userID),
                child: ClipOval(
                  child: user.avatarURL.trim().isNotEmpty
                      ? CachedImage(
                          imageUrl: user.avatarURL.trim(),
                          width: 42,
                          height: 42,
                          fit: BoxFit.cover,
                          category: CacheCategory.avatar,
                          errorWidget: _buildDefaultUserAvatar(user),
                        )
                      : _buildDefaultUserAvatar(user),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: () => _openUserProfile(user.userID),
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              user.name.isNotEmpty ? user.name : '匿名用户',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: context.textPrimaryColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            levelText,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: levelColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      user.intro.isNotEmpty ? '$meta · ${user.intro}' : meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.textSecondaryColor,
                      ),
                    ),
                    if (user.reasonText.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          const Icon(Icons.auto_awesome,
                              size: 12, color: AppColors.primary),
                          const SizedBox(width: 4),
                          Text(
                            user.reasonText,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => _openUserProfile(user.userID),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 28),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: context.accentColor.withOpacity(0.08),
                  foregroundColor: context.accentColor,
                  shape: const StadiumBorder(),
                ),
                child: const Text(
                  '查看主页',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (user.hidden)
            Row(
              children: [
                Icon(Icons.visibility_off_outlined,
                    size: 16, color: context.textSecondaryColor),
                const SizedBox(width: 6),
                Text(
                  '用户隐藏了历史发帖',
                  style: TextStyle(
                      fontSize: 12, color: context.textSecondaryColor),
                ),
              ],
            )
          else if (hasPosts) ...[
            SizedBox(
              height: 142,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: user.posts.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) =>
                    _buildUserPostThumb(user.posts[index]),
              ),
            ),
            const SizedBox(height: 4),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openUserProfile(user.userID),
              child: Row(
                children: [
                  Text(
                    '查看全部 ${user.postCount} 个帖子',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.primary),
                  ),
                  const Icon(Icons.chevron_right,
                      size: 14, color: AppColors.primary),
                ],
              ),
            ),
          ] else
            Text(
              '暂无公开帖子',
              style: TextStyle(fontSize: 12, color: context.textSecondaryColor),
            ),
        ],
      ),
    );
  }

  Widget _buildIdJumpCard(int postId) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PostDetailPage(
                postId: postId,
                apiService: widget.apiService,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '访问帖子 #$postId',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: context.textPrimaryColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right,
                color: context.textSecondaryColor,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 发现内容：搜索历史 + 热榜
  Widget _buildDiscoveryContent() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 搜索历史（始终显示）
          _buildSearchHistory(),
          const SizedBox(height: 24),
          // 热榜
          _buildHotPosts(),
        ],
      ),
    );
  }

  /// 搜索历史区域
  Widget _buildSearchHistory() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.history, size: 18, color: context.textSecondaryColor),
            const SizedBox(width: 6),
            Text(
              '搜索历史',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.textPrimaryColor,
              ),
            ),
            const Spacer(),
            if (_searchHistory.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextButton(
                  onPressed: _clearAllHistory,
                  child: const Text(
                    '清空',
                    style: TextStyle(fontSize: 14, color: AppColors.primary),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_searchHistory.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                '暂无搜索历史',
                style:
                    TextStyle(fontSize: 13, color: context.textTertiaryColor),
              ),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _searchHistory.map((keyword) {
              return GestureDetector(
                onTap: () => _onHistoryTap(keyword),
                onLongPress: () => _deleteHistoryItem(keyword),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: context.surfaceColor,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        keyword,
                        style: TextStyle(
                          fontSize: 13,
                          color: context.textSecondaryColor,
                        ),
                      ),
                      const SizedBox(width: 4),
                      GestureDetector(
                        onTap: () => _deleteHistoryItem(keyword),
                        child: Icon(
                          Icons.close,
                          size: 14,
                          color: context.textTertiaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  /// 热榜区域
  Widget _buildHotPosts() {
    if (_isLoadingHotPosts) {
      return const PostListSkeleton(itemCount: 3, isDense: false);
    }

    if (_hotPosts.isEmpty) {
      return const SizedBox.shrink();
    }

    // 分成两列显示
    final leftColumn = <PostModel>[];
    final rightColumn = <PostModel>[];
    for (int i = 0; i < _hotPosts.length; i++) {
      if (i % 2 == 0) {
        leftColumn.add(_hotPosts[i]);
      } else {
        rightColumn.add(_hotPosts[i]);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.local_fire_department, size: 18, color: AppColors.error),
            const SizedBox(width: 6),
            Text(
              '热榜',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.textPrimaryColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // 两列布局
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                children: leftColumn.asMap().entries.map((entry) {
                  final index = entry.key * 2; // 实际排名
                  final post = entry.value;
                  return _buildHotPostItem(post, index);
                }).toList(),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                children: rightColumn.asMap().entries.map((entry) {
                  final index = entry.key * 2 + 1; // 实际排名
                  final post = entry.value;
                  return _buildHotPostItem(post, index);
                }).toList(),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildHotPostItem(PostModel post, int index) {
    const textStyle = TextStyle(fontSize: 13, height: 1.4);
    return GestureDetector(
      onTap: () => _onHotPostTap(post.id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: context.surfaceColor,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 排名数字
            Text(
              '${index + 1}',
              style: textStyle.copyWith(
                fontWeight: FontWeight.bold,
                color: index < 3 ? AppColors.error : context.textSecondaryColor,
              ),
            ),
            const SizedBox(width: 6),
            // 标题
            Expanded(
              child: Text(
                post.title,
                style: textStyle.copyWith(
                  color: context.textPrimaryColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
