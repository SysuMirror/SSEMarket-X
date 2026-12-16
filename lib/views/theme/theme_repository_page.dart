import 'dart:async';

import 'package:flutter/material.dart';

import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/core/skins/skin_models.dart';
import 'package:sse_market_x/core/skins/skin_service.dart';
import 'package:sse_market_x/core/theme/theme_spec.dart';
import 'package:sse_market_x/shared/components/media/cached_image.dart';
import 'package:sse_market_x/shared/components/utils/snackbar_helper.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';
import 'package:sse_market_x/views/theme/theme_widgets.dart';

/// 主题仓库：浏览公开主题，支持搜索、排序、风格筛选、分页与添加并使用。
class ThemeRepositoryPage extends StatefulWidget {
  final ApiService apiService;

  const ThemeRepositoryPage({super.key, required this.apiService});

  @override
  State<ThemeRepositoryPage> createState() => _ThemeRepositoryPageState();
}

class _ThemeRepositoryPageState extends State<ThemeRepositoryPage> {
  static const int _pageSize = 20;

  final SkinService _skinService = SkinService();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final Set<int> _addedIds = <int>{};
  Timer? _debounce;

  List<UserSkin> _skins = <UserSkin>[];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _error = false;
  String _sort = 'latest';
  HomeStyle? _styleFilter;
  String _busyKey = '';
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _skinService.addListener(_onSkinChanged);
    _load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    _skinService.removeListener(_onSkinChanged);
    super.dispose();
  }

  void _onSkinChanged() {
    if (mounted) setState(() {});
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.maxScrollExtent > 0 && pos.pixels >= pos.maxScrollExtent - 240) {
      _loadMore();
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (mounted) _load(reset: true);
    });
    setState(() {});
  }

  Future<void> _load({required bool reset}) async {
    final seq = ++_requestSeq;
    if (reset) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = false;
        _hasMore = false;
        _skins = <UserSkin>[];
      });
    }
    try {
      final res = await widget.apiService.fetchThemeRepository(
        sort: _sort,
        style: _styleFilter,
        keyword: _searchController.text.trim(),
        limit: _pageSize,
        offset: reset ? 0 : _skins.length,
      );
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _skins = reset ? res.skins : <UserSkin>[..._skins, ...res.skins];
        _hasMore = res.hasMore;
        _loading = false;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = reset;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    final seq = _requestSeq;
    setState(() => _loadingMore = true);
    try {
      final res = await widget.apiService.fetchThemeRepository(
        sort: _sort,
        style: _styleFilter,
        keyword: _searchController.text.trim(),
        limit: _pageSize,
        offset: _skins.length,
      );
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _skins = <UserSkin>[..._skins, ...res.skins];
        _hasMore = res.hasMore;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      setState(() => _loadingMore = false);
    }
  }

  void _selectSort(String sort) {
    if (_sort == sort) return;
    setState(() => _sort = sort);
    _load(reset: true);
  }

  void _selectStyle(HomeStyle? style) {
    if (_styleFilter == style) return;
    setState(() => _styleFilter = style);
    _load(reset: true);
  }

  Future<void> _runItemAction(
    String key,
    Future<void> Function() action,
  ) async {
    if (_busyKey.isNotEmpty) return;
    setState(() => _busyKey = key);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busyKey = '');
    }
  }

  Future<void> _applySkin(UserSkin skin) {
    return _runItemAction('apply-${skin.skinID}', () async {
      final res = await _skinService.applyTheme(skin);
      if (!mounted) return;
      final name = skin.name.isNotEmpty ? skin.name : '#${skin.skinID}';
      SnackBarHelper.show(
        context,
        res.ok
            ? (res.msg.isNotEmpty ? res.msg : '已应用主题：$name')
            : (res.msg.isNotEmpty ? res.msg : '应用失败'),
      );
    });
  }

  Future<void> _addAndApply(UserSkin skin) {
    return _runItemAction('add-${skin.skinID}', () async {
      final added = await widget.apiService.addUserSkin(skin.skinID);
      if (!mounted) return;
      if (!added.ok) {
        SnackBarHelper.show(
          context,
          added.msg.isNotEmpty ? added.msg : '添加失败',
        );
        return;
      }
      final resultSkin = added.skin ?? skin;
      setState(() {
        _addedIds.add(skin.skinID);
        if (added.skin != null) {
          final replacement = added.skin!;
          _skins = _skins
              .map((s) => s.skinID == skin.skinID ? replacement : s)
              .toList();
        }
      });
      final applyRes = await _skinService.applyTheme(resultSkin);
      if (!mounted) return;
      final name = resultSkin.name.isNotEmpty
          ? resultSkin.name
          : '#${resultSkin.skinID}';
      SnackBarHelper.show(
        context,
        applyRes.ok
            ? (applyRes.msg.isNotEmpty ? applyRes.msg : '已添加并使用：$name')
            : (applyRes.msg.isNotEmpty ? applyRes.msg : '已添加，但应用失败'),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.backgroundColor,
      appBar: AppBar(
        backgroundColor: context.surfaceColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: context.textPrimaryColor),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          '主题仓库',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: context.textPrimaryColor,
          ),
        ),
        centerTitle: false,
        titleSpacing: 0,
      ),
      body: Column(
        children: [
          _buildFilters(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onChanged: _onSearchChanged,
            onSubmitted: (_) {
              _debounce?.cancel();
              _load(reset: true);
            },
            decoration: InputDecoration(
              hintText: '搜索主题名称或描述',
              isDense: true,
              prefixIcon: const Icon(Icons.search, size: 18),
              prefixIconConstraints:
                  const BoxConstraints(minWidth: 38, minHeight: 36),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () {
                        _searchController.clear();
                        _debounce?.cancel();
                        setState(() {});
                        _load(reset: true);
                      },
                    ),
              suffixIconConstraints:
                  const BoxConstraints(minWidth: 34, minHeight: 36),
              filled: true,
              fillColor: context.surfaceColor,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(
                  color: context.dividerColor.withValues(alpha: 0.5),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(
                  color: context.dividerColor.withValues(alpha: 0.5),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: context.accentColor, width: 1.3),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _filterChip(
                  '最新',
                  selected: _sort == 'latest',
                  onTap: () => _selectSort('latest'),
                ),
                const SizedBox(width: 6),
                _filterChip(
                  '热门',
                  selected: _sort == 'hot',
                  onTap: () => _selectSort('hot'),
                ),
                Container(
                  width: 1,
                  height: 16,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  color: context.dividerColor.withValues(alpha: 0.6),
                ),
                _filterChip(
                  '全部',
                  selected: _styleFilter == null,
                  onTap: () => _selectStyle(null),
                ),
                const SizedBox(width: 6),
                for (final style in HomeStyle.values) ...[
                  _filterChip(
                    style.label,
                    selected: _styleFilter == style,
                    onTap: () => _selectStyle(style),
                  ),
                  if (style != HomeStyle.values.last) const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(
    String label, {
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? context.accentColor : context.surfaceColor,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? context.accentColor
                : context.dividerColor.withValues(alpha: 0.5),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? Colors.white : context.textSecondaryColor,
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
        children: List<Widget>.generate(3, (_) => _buildSkeleton()),
      );
    }
    if (_error) {
      return ListView(
        padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
        children: [
          Icon(Icons.cloud_off_outlined,
              size: 40, color: context.textTertiaryColor),
          const SizedBox(height: 10),
          Center(
            child: Text(
              '加载失败，请稍后重试',
              style: TextStyle(fontSize: 13, color: context.textSecondaryColor),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: () => _load(reset: true),
              child: const Text('重新加载'),
            ),
          ),
        ],
      );
    }
    if (_skins.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
        children: [
          Icon(Icons.palette_outlined,
              size: 40, color: context.textTertiaryColor),
          const SizedBox(height: 10),
          Center(
            child: Text(
              '暂时没有找到匹配的主题',
              style: TextStyle(fontSize: 13, color: context.textSecondaryColor),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              '换个关键词或筛选条件试试',
              style: TextStyle(fontSize: 11, color: context.textTertiaryColor),
            ),
          ),
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView.builder(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
        itemCount: _skins.length + 1,
        itemBuilder: (context, index) {
          if (index >= _skins.length) return _buildFooter();
          return _buildSkinCard(_skins[index]);
        },
      ),
    );
  }

  Widget _buildFooter() {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_hasMore) {
      return Center(
        child: TextButton(
          onPressed: _loadMore,
          child: const Text('加载更多', style: TextStyle(fontSize: 12)),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Center(
        child: Text(
          '没有更多了',
          style: TextStyle(fontSize: 11, color: context.textTertiaryColor),
        ),
      ),
    );
  }

  Widget _buildSkeleton() {
    Widget bar(double width, double height) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: context.backgroundColor,
            borderRadius: BorderRadius.circular(4),
          ),
        );
    return ThemeCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              decoration: BoxDecoration(
                color: context.backgroundColor,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(12),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar(120, 14),
                const SizedBox(height: 8),
                bar(double.infinity, 10),
                const SizedBox(height: 6),
                bar(200, 10),
                const SizedBox(height: 12),
                bar(80, 28),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSkinCard(UserSkin skin) {
    final active = _skinService.activeCustomSkin?.skinID == skin.skinID;
    final inLibrary = skin.inLibrary || _addedIds.contains(skin.skinID);
    final busy = _busyKey.isNotEmpty;
    final name = skin.name.isNotEmpty ? skin.name : '#${skin.skinID}';
    return ThemeCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.zero,
      borderColor: active ? context.accentColor : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: CachedImage(
                imageUrl: skin.mobileUrl,
                fit: BoxFit.cover,
                category: CacheCategory.other,
                errorWidget: const ThemeImagePlaceholder(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: context.textPrimaryColor,
                        ),
                      ),
                    ),
                    if (active) ...[
                      const SizedBox(width: 6),
                      ThemePill(text: '使用中', color: context.accentColor),
                    ],
                  ],
                ),
                if (skin.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    skin.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.textSecondaryColor,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.person_outline,
                            size: 13, color: context.textTertiaryColor),
                        const SizedBox(width: 2),
                        Text(
                          skin.ownerName.isNotEmpty ? skin.ownerName : '匿名作者',
                          style: TextStyle(
                            fontSize: 11,
                            color: context.textTertiaryColor,
                          ),
                        ),
                      ],
                    ),
                    ThemePill(
                      text: skin.spec.style.label,
                      color: context.accentColor,
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.local_fire_department_outlined,
                            size: 13, color: context.textTertiaryColor),
                        const SizedBox(width: 2),
                        Text(
                          '${skin.addedCount}',
                          style: TextStyle(
                            fontSize: 11,
                            color: context.textTertiaryColor,
                          ),
                        ),
                      ],
                    ),
                    PaletteDots(
                      light: skin.spec.light,
                      dark: skin.spec.dark,
                      size: 10,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildPrimaryAction(skin, active: active, inLibrary: inLibrary, busy: busy),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrimaryAction(
    UserSkin skin, {
    required bool active,
    required bool inLibrary,
    required bool busy,
  }) {
    if (active) {
      return const ThemeActionButton(label: '使用中', onTap: null);
    }
    if (skin.isOwner) {
      return Row(
        children: [
          const ThemeActionButton(label: '我的', onTap: null),
          const SizedBox(width: 8),
          Text(
            '你创建的主题',
            style: TextStyle(fontSize: 11, color: context.textTertiaryColor),
          ),
        ],
      );
    }
    if (inLibrary) {
      return ThemeActionButton(
        label: '应用',
        primary: true,
        onTap: busy ? null : () => _applySkin(skin),
      );
    }
    return ThemeActionButton(
      label: '添加并使用',
      primary: true,
      onTap: busy ? null : () => _addAndApply(skin),
    );
  }
}
