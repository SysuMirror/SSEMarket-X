import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/core/services/storage_service.dart';
import 'package:sse_market_x/shared/components/media/cached_image.dart';
import 'package:sse_market_x/shared/components/media/default_avatar.dart';
import 'package:sse_market_x/shared/components/media/image_viewer.dart';
import 'package:sse_market_x/shared/components/overlays/custom_dialog.dart';
import 'package:sse_market_x/shared/components/utils/snackbar_helper.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';
import 'package:sse_market_x/views/home/redbook/redbook_utils.dart';

/// 小红书瀑布流帖子卡片，布局对标小红书发现页：
/// 封面（图片/渐变文字封面 + 多图计数 + 置顶标 + 自己帖子的管理菜单）、
/// 标题、底部作者信息行（头像 + 昵称 + 右侧点赞）。
class RedbookPostCard extends StatefulWidget {
  final PostModel post;
  final ApiService apiService;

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

  Color _avatarBg(BuildContext context) =>
      context.isDark ? const Color(0xFF232833) : const Color(0xFFEEF0F4);

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final compact = screenWidth <= 680;
    final radius = compact ? 10.0 : 12.0;
    final meta = redbookCoverMeta(widget.post);

    return Container(
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(radius),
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
                  9,
                  compact ? 9 : 12,
                  compact ? 10 : 12,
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
                          fontFamily: kRedbookFontFamily,
                          fontSize: compact ? 15 : 15.5,
                          fontWeight: FontWeight.w500,
                          height: 1.35,
                          letterSpacing: 0,
                          color: context.textPrimaryColor,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    _buildFooter(context),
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
              fontFamily: kRedbookFontFamily,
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
              fontFamily: kRedbookFontFamily,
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

  Widget _buildFooter(BuildContext context) {
    final p = widget.post;
    final rawName = p.authorName.trim();
    final isAnon = p.isAnonymous;
    final authorName = isAnon
        ? '匿名同学'
        : (rawName.isEmpty ? '匿名用户' : rawName);
    final muted = context.textSecondaryColor;
    final likeColor = _liked ? _danger : muted;

    final avatar = Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _avatarBg(context),
      ),
      clipBehavior: Clip.antiAlias,
      child: isAnon || p.authorAvatar.isEmpty
          ? DefaultAvatar(
              userId: isAnon ? 0 : p.authorId,
              seed: p.authorPhone.isNotEmpty ? p.authorPhone : p.authorName,
              width: 18,
              height: 18,
            )
          : CachedImage(
              imageUrl: p.authorAvatar,
              width: 18,
              height: 18,
              fit: BoxFit.cover,
              category: CacheCategory.avatar,
              errorWidget: DefaultAvatar(
                userId: p.authorId,
                seed: p.authorPhone.isNotEmpty ? p.authorPhone : p.authorName,
                width: 18,
                height: 18,
              ),
            ),
    );

    return SizedBox(
      height: 24,
      child: Row(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onAvatarTap,
            child: avatar,
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              authorName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: kRedbookFontFamily,
                fontSize: 11.5,
                fontWeight: FontWeight.w400,
                height: 1.2,
                letterSpacing: 0,
                color: muted,
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleLike,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _liked ? Icons.favorite : Icons.favorite_border,
                    size: 16,
                    color: likeColor,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    formatRedbookCount(_likeCount),
                    style: TextStyle(
                      fontFamily: kRedbookFontFamily,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w400,
                      height: 1.0,
                      letterSpacing: 0,
                      color: likeColor,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures()
                      ],
                    ),
                  ),
                ],
              ),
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
            fontFamily: kRedbookFontFamily,
            color: kRedbookCoverInk,
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            height: 1.35,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }
}
