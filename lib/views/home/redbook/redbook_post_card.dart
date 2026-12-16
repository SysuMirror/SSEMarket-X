import 'package:flutter/material.dart';
import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/models/coin_model.dart';
import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/core/services/storage_service.dart';
import 'package:sse_market_x/shared/components/coin/coin_throw_dialog.dart';
import 'package:sse_market_x/shared/components/media/cached_image.dart';
import 'package:sse_market_x/shared/components/media/default_avatar.dart';
import 'package:sse_market_x/shared/components/media/image_viewer.dart';
import 'package:sse_market_x/shared/components/overlays/custom_dialog.dart';
import 'package:sse_market_x/shared/components/utils/snackbar_helper.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';
import 'package:sse_market_x/views/home/redbook/redbook_utils.dart';

/// 小红书瀑布流帖子卡片，逐项对齐 Web `RedbookHomeView.vue` 的卡片样式与交互：
/// 封面（图片/渐变文字封面 + 多图计数 + 置顶标 + 自己帖子的管理菜单）、
/// 标题、摘要、作者与等级徽章、底部浏览/点赞/投币/收藏。
class RedbookPostCard extends StatefulWidget {
  final PostModel post;
  final ApiService apiService;

  /// 宽屏（>520px）展示浏览量。
  final bool showViews;

  /// 封面短句：优先 AI 概括，否则使用本地短句。
  final String coverPhrase;

  final VoidCallback? onTap;
  final VoidCallback? onAvatarTap;

  /// 置顶/取消置顶成功后由列表重新加载。
  final VoidCallback? onPinChange;

  /// 删除成功后从列表移除。
  final ValueChanged<PostModel>? onDeleted;

  const RedbookPostCard({
    super.key,
    required this.post,
    required this.apiService,
    required this.coverPhrase,
    this.showViews = true,
    this.onTap,
    this.onAvatarTap,
    this.onPinChange,
    this.onDeleted,
  });

  @override
  State<RedbookPostCard> createState() => _RedbookPostCardState();
}

class _RedbookPostCardState extends State<RedbookPostCard> {
  static const Color _danger = Color(0xFFDC2846);
  static const Color _ink = kRedbookCoverInk;

  late bool _liked;
  late int _likeCount;
  late bool _saved;
  late int _myCoins;
  late int _coinCount;
  late bool _private;
  late bool _pinned;

  @override
  void initState() {
    super.initState();
    _syncFromPost();
  }

  void _syncFromPost() {
    final p = widget.post;
    _liked = p.isLiked;
    _likeCount = p.likeCount;
    _saved = p.isSaved;
    _myCoins = p.myCoins;
    _coinCount = p.coinCount;
    _private = p.isPrivate;
    _pinned = p.isPinned;
  }

  @override
  void didUpdateWidget(covariant RedbookPostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id != widget.post.id) {
      _syncFromPost();
    }
  }

  String get _phone => StorageService().user?.phone ?? '';

  bool get _isSelf {
    final p = widget.post;
    final uid = StorageService().user?.userId ?? 0;
    return p.isOwner || (uid > 0 && p.authorId == uid);
  }

  Future<void> _toggleLike() async {
    if (!StorageService().isLoggedIn) {
      SnackBarHelper.show(context, '登录后才能点赞');
      return;
    }
    final wasLiked = _liked;
    final oldCount = _likeCount;
    setState(() {
      _liked = !_liked;
      _likeCount = (_likeCount + (_liked ? 1 : -1)).clamp(0, 1 << 30);
    });
    try {
      final ok = await widget.apiService.likePost(widget.post.id, _phone);
      if (!ok && mounted) {
        setState(() {
          _liked = wasLiked;
          _likeCount = oldCount;
        });
        SnackBarHelper.show(context, '操作失败');
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _liked = wasLiked;
          _likeCount = oldCount;
        });
        SnackBarHelper.show(context, '操作失败');
      }
    }
  }

  Future<void> _toggleSave() async {
    if (!StorageService().isLoggedIn) {
      SnackBarHelper.show(context, '登录后才能收藏');
      return;
    }
    final wasSaved = _saved;
    setState(() => _saved = !_saved);
    try {
      final ok = await widget.apiService.savePost(widget.post.id, _phone);
      if (!ok && mounted) {
        setState(() => _saved = wasSaved);
        SnackBarHelper.show(context, '操作失败');
        return;
      }
      if (ok && mounted) {
        SnackBarHelper.show(context, _saved ? '已收藏' : '已取消收藏');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saved = wasSaved);
        SnackBarHelper.show(context, '操作失败');
      }
    }
  }

  Future<void> _openCoinDialog() async {
    if (_isSelf) return;
    if (!StorageService().isLoggedIn) {
      SnackBarHelper.show(context, '登录后才能投币');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => CoinThrowDialog(
        apiService: widget.apiService,
        targetType: 'post',
        targetID: widget.post.id,
        myCoins: _myCoins,
        coinCount: _coinCount,
        onChanged: (CoinThrowResult result, {required bool cancelled}) {
          if (!mounted) return;
          setState(() {
            _myCoins = result.total;
            _coinCount = (_coinCount + (cancelled ? -result.coins : result.coins))
                .clamp(0, 1 << 30)
                .toInt();
          });
        },
      ),
    );
  }

  Future<void> _openManageMenu() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.surfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) {
        Widget item(IconData icon, String label, String value,
            {bool danger = false}) {
          final color = danger ? const Color(0xFFEF4444) : context.textPrimaryColor;
          return ListTile(
            dense: true,
            leading: Icon(icon, size: 20, color: color),
            title: Text(label, style: TextStyle(fontSize: 14, color: color)),
            onTap: () => Navigator.of(sheetContext).pop(value),
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                item(
                  _private ? Icons.lock_open_outlined : Icons.lock_outline,
                  _private ? '设为公开' : '设为仅自己可见',
                  'privacy',
                ),
                item(
                  _pinned ? Icons.push_pin_outlined : Icons.push_pin,
                  _pinned ? '取消置顶' : '置顶 1 小时',
                  'pin',
                ),
                item(Icons.delete_outline, '删除', 'delete', danger: true),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'privacy':
        await _togglePrivacy();
        break;
      case 'pin':
        await _togglePin();
        break;
      case 'delete':
        await _deletePost();
        break;
    }
  }

  Future<void> _togglePrivacy() async {
    final next = !_private;
    final ok = await widget.apiService
        .updatePostPrivacy(widget.post.id, _phone, next);
    if (!mounted) return;
    if (ok) {
      setState(() => _private = next);
      SnackBarHelper.show(context, next ? '已设为仅自己可见' : '已公开');
    } else {
      SnackBarHelper.show(context, '操作失败，请稍后重试');
    }
  }

  Future<void> _togglePin() async {
    final wasPinned = _pinned;
    final res = wasPinned
        ? await widget.apiService.unpinPost(widget.post.id)
        : await widget.apiService.pinPost(widget.post.id);
    if (!mounted) return;
    if (res.ok) {
      setState(() => _pinned = !wasPinned);
      SnackBarHelper.show(context, wasPinned ? '已取消置顶' : '已置顶 1 小时');
      widget.onPinChange?.call();
    } else {
      SnackBarHelper.show(
        context,
        res.msg.isNotEmpty ? res.msg : (wasPinned ? '取消置顶失败' : '置顶失败'),
      );
    }
  }

  Future<void> _deletePost() async {
    final confirm = await showCustomDialog(
      context: context,
      title: '确认删除',
      content: '确定要删除这个帖子吗？此操作不可撤销。',
      cancelText: '取消',
      confirmText: '删除',
      confirmColor: AppColors.error,
    );
    if (confirm != true || !mounted) return;
    try {
      final ok = await widget.apiService.deletePost(widget.post.id);
      if (!mounted) return;
      if (ok) {
        SnackBarHelper.show(context, '已删除');
        widget.onDeleted?.call(widget.post);
      } else {
        SnackBarHelper.show(context, '删除失败');
      }
    } catch (_) {
      if (mounted) SnackBarHelper.show(context, '删除失败');
    }
  }

  void _openCover(List<String> images) {
    if (images.isNotEmpty) {
      ImageViewer.showMultiple(context, images, initialIndex: 0);
    } else {
      widget.onTap?.call();
    }
  }

  Color _strongBorder(BuildContext context) => context.isDark
      ? Colors.white.withOpacity(0.16)
      : const Color(0x240F172A);

  Color _avatarBg(BuildContext context) =>
      context.isDark ? const Color(0xFF232833) : const Color(0xFFEEF0F4);

  Color _toneBg(BuildContext context, RedbookLevelTone tone) {
    final dark = context.isDark;
    switch (tone) {
      case RedbookLevelTone.low:
        return dark ? const Color(0xFF232833) : const Color(0xFFEEF0F4);
      case RedbookLevelTone.mid:
        return dark ? const Color(0x296EA0FF) : const Color(0xFFE8EFFD);
      case RedbookLevelTone.high:
        return dark ? const Color(0x24FBBF24) : const Color(0xFFFDF1D8);
      case RedbookLevelTone.top:
        return dark ? const Color(0x29FF6B86) : const Color(0x1AE11D48);
    }
  }

  Color _toneFg(BuildContext context, RedbookLevelTone tone) {
    final dark = context.isDark;
    switch (tone) {
      case RedbookLevelTone.low:
        return dark ? const Color(0xFF949DB0) : const Color(0xFF5B6374);
      case RedbookLevelTone.mid:
        return dark ? const Color(0xFF8FB6FF) : const Color(0xFF1D4ED8);
      case RedbookLevelTone.high:
        return dark ? const Color(0xFFFBBF24) : const Color(0xFF925400);
      case RedbookLevelTone.top:
        return dark ? const Color(0xFFFF7A93) : const Color(0xFFD01A43);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final compact = screenWidth <= 680;
    final hideExcerpt = screenWidth <= 380;
    final radius = compact ? 12.0 : 14.0;
    final meta = redbookCoverMeta(widget.post);
    final muted = context.textSecondaryColor;

    return Container(
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: _strongBorder(context), width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildCover(context, meta, compact: compact),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 9 : 12,
                  10,
                  compact ? 9 : 12,
                  8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (meta.title.isNotEmpty) ...[
                      Text(
                        meta.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compact ? 13 : 14,
                          fontWeight: FontWeight.w600,
                          height: 1.5,
                          color: context.textPrimaryColor,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    if (!hideExcerpt) ...[
                      Text(
                        meta.excerpt.isNotEmpty ? meta.excerpt : '点击查看这条讨论。',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.5,
                          color: muted,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    _buildAuthorRow(context, meta),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.only(top: 6),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: context.dividerColor.withOpacity(0.8),
                            width: 1,
                          ),
                        ),
                      ),
                      constraints: const BoxConstraints(minHeight: 24),
                      child: _buildMetaRow(context, compact: compact),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCover(
    BuildContext context,
    RedbookCoverMeta meta, {
    required bool compact,
  }) {
    final images = meta.images;
    final showImage = images.isNotEmpty;
    final tone = redbookCoverGradient(redbookCoverSeed(widget.post));
    final screenWidth = MediaQuery.sizeOf(context).width;
    final coverFontSize = (screenWidth * 0.02).clamp(18.0, 23.0);

    final coverContent = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (images.isNotEmpty) {
          _openCover(images);
        } else {
          widget.onTap?.call();
        }
      },
      child: showImage
          ? CachedImage(
              imageUrl: images.first,
              fit: BoxFit.cover,
              category: CacheCategory.post,
              errorWidget: SizedBox.expand(
                child: _TextCover(
                  phrase: widget.coverPhrase,
                  gradient: tone,
                  fontSize: coverFontSize,
                ),
              ),
            )
          : _TextCover(
              phrase: widget.coverPhrase,
              gradient: tone,
              fontSize: coverFontSize,
            ),
    );

    return AspectRatio(
      aspectRatio: meta.coverAspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          coverContent,
          if (context.isDark)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(color: Colors.black.withOpacity(0.22)),
              ),
            ),
          if (_pinned)
            Positioned(
              left: 9,
              top: 9,
              child: _buildPinBadge(),
            ),
          if (images.length > 1)
            Positioned(
              right: 9,
              bottom: 9,
              child: _buildCountBadge(images.length),
            ),
          if (_isSelf)
            Positioned(
              right: 8,
              top: 8,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _openManageMenu,
                child: Container(
                  width: compact ? 36 : 32,
                  height: compact ? 36 : 32,
                  decoration: const BoxDecoration(
                    color: Color(0x8C0F172A),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.more_horiz,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPinBadge({String label = '置顶'}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.92),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.push_pin, size: 11, color: _ink),
          const SizedBox(width: 3),
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: _ink,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCountBadge(int count) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xB80F172A),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.filter_none, size: 11, color: Colors.white),
          const SizedBox(width: 3),
          Text(
            '$count',
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAuthorRow(BuildContext context, RedbookCoverMeta meta) {
    final p = widget.post;
    final rawName = p.authorName.trim();
    final isAnon = p.isAnonymous;
    final authorName = isAnon
        ? '匿名同学'
        : (rawName.isEmpty ? '匿名用户' : rawName);
    final level = redbookAuthorLevel(p);
    final tone = redbookLevelTone(p.userScore);
    final muted = context.textSecondaryColor;

    final avatar = Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _avatarBg(context),
      ),
      clipBehavior: Clip.antiAlias,
      child: isAnon || p.authorAvatar.isEmpty
          ? DefaultAvatar(
              userId: isAnon ? 0 : p.authorId,
              seed: p.authorPhone.isNotEmpty ? p.authorPhone : p.authorName,
              width: 22,
              height: 22,
            )
          : CachedImage(
              imageUrl: p.authorAvatar,
              width: 22,
              height: 22,
              fit: BoxFit.cover,
              category: CacheCategory.avatar,
              errorWidget: DefaultAvatar(
                userId: p.authorId,
                seed: p.authorPhone.isNotEmpty ? p.authorPhone : p.authorName,
                width: 22,
                height: 22,
              ),
            ),
    );

    return Row(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onAvatarTap,
          child: avatar,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            authorName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: muted),
          ),
        ),
        if (level.isNotEmpty) ...[
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 84),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
              decoration: BoxDecoration(
                color: _toneBg(context, tone),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                level,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                  color: _toneFg(context, tone),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMetaRow(BuildContext context, {required bool compact}) {
    final muted = context.textSecondaryColor;
    final stats = <Widget>[
      if (widget.showViews)
        _statItem(
          context,
          icon: Icons.visibility_outlined,
          label: formatRedbookCount(widget.post.viewCount),
          color: muted,
        ),
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleLike,
        child: _statItem(
          context,
          icon: _liked ? Icons.favorite : Icons.favorite_border,
          label: formatRedbookCount(_likeCount),
          color: _liked ? _danger : muted,
          minHeight: compact ? 40 : 20,
        ),
      ),
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _openCoinDialog,
        child: _statItem(
          context,
          icon: Icons.monetization_on_outlined,
          label: formatRedbookCount(_coinCount),
          color: _myCoins > 0 ? context.accentColor : muted,
          minHeight: compact ? 40 : 20,
        ),
      ),
    ];

    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              for (var i = 0; i < stats.length; i++) ...[
                if (i > 0) SizedBox(width: compact ? 8 : 10),
                stats[i],
              ],
            ],
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleSave,
          child: SizedBox(
            width: compact ? 40 : 32,
            height: compact ? 40 : 32,
            child: Icon(
              _saved ? Icons.bookmark : Icons.bookmark_border,
              size: 18,
              color: _saved ? context.accentColor : muted,
            ),
          ),
        ),
      ],
    );
  }

  Widget _statItem(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
    double minHeight = 20,
  }) {
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              height: 1.0,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _TextCover extends StatelessWidget {
  final String phrase;
  final ({Color from, Color to}) gradient;
  final double fontSize;

  const _TextCover({
    required this.phrase,
    required this.gradient,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[gradient.from, gradient.to],
        ),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: FractionallySizedBox(
        widthFactor: 0.86,
        child: Text(
          phrase,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: kRedbookCoverInk,
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
            height: 1.4,
            letterSpacing: -fontSize * 0.025,
          ),
        ),
      ),
    );
  }
}
