import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/core/utils/level_utils.dart';
import 'package:sse_market_x/core/utils/time_utils.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/core/skins/skin_service.dart';
import 'package:sse_market_x/shared/components/badges/worn_badge_image.dart';
import 'package:sse_market_x/shared/components/media/cached_image.dart';
import 'package:sse_market_x/shared/components/media/default_avatar.dart';
import 'package:sse_market_x/shared/components/music/post_music_card.dart';
import 'package:sse_market_x/shared/components/media/image_viewer.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';

class PostCard extends StatefulWidget {
  final PostModel post;
  final bool isDense;
  final bool showRating;
  final bool showContentInDense;
  final bool hidePartition;
  final Widget? topWidget;
  final VoidCallback? onTap;
  final VoidCallback? onAvatarTap;
  final Future<bool> Function()? onLikeTap;

  const PostCard({
    super.key,
    required this.post,
    this.isDense = false,
    this.showRating = false,
    this.showContentInDense = false,
    this.hidePartition = false,
    this.topWidget,
    this.onTap,
    this.onAvatarTap,
    this.onLikeTap,
  });

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  late bool _isLiked;
  late int _likeCount;
  String _excerpt = '';
  List<String> _previewImages = const <String>[];
  String _hotExcerpt = '';
  List<String> _hotImages = const <String>[];
  List<int> _previewMusicIds = const <int>[];

  @override
  void initState() {
    super.initState();
    _isLiked = widget.post.isLiked;
    _likeCount = widget.post.likeCount;
    _computeDerived();
  }

  @override
  void didUpdateWidget(covariant PostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id != widget.post.id) {
      _isLiked = widget.post.isLiked;
      _likeCount = widget.post.likeCount;
    }
    if (oldWidget.post.content != widget.post.content ||
        oldWidget.post.photos != widget.post.photos ||
        oldWidget.post.hotComment?.content != widget.post.hotComment?.content) {
      _computeDerived();
    }
  }

  /// 摘要/预览图/热评解析只在帖子内容变化时计算一次，避免每次 build 重复跑正则。
  void _computeDerived() {
    final content = widget.post.content;
    _excerpt = content
        .replaceAll(_mdImageRe, '')
        .replaceAll(_musicMarkerRe, '')
        .trim();
    _previewImages = _extractPreviewImages(content);
    final ids = <int>[];
    for (final m in _musicMarkerRe.allMatches(content)) {
      final id = int.tryParse(m.group(1) ?? '');
      if (id != null && id > 0 && !ids.contains(id)) ids.add(id);
      if (ids.length >= 3) break;
    }
    _previewMusicIds = ids;
    final hc = widget.post.hotComment;
    if (hc != null) {
      _hotExcerpt = _hotCommentExcerpt(hc.content);
      _hotImages = _hotCommentImages(hc.content);
    } else {
      _hotExcerpt = '';
      _hotImages = const <String>[];
    }
  }

  Future<void> _handleLikeTap() async {
    if (widget.onLikeTap == null) return;

    // 乐观更新
    final wasLiked = _isLiked;
    final oldCount = _likeCount;

    setState(() {
      _isLiked = !_isLiked;
      _likeCount =
          _isLiked ? _likeCount + 1 : (_likeCount - 1).clamp(0, 999999);
    });

    try {
      final success = await widget.onLikeTap!();
      if (!success && mounted) {
        // API 失败，回滚
        setState(() {
          _isLiked = wasLiked;
          _likeCount = oldCount;
        });
      }
    } catch (e) {
      // 异常回滚
      if (mounted) {
        setState(() {
          _isLiked = wasLiked;
          _likeCount = oldCount;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final skin = SkinService();
    final cardColor = skin.hasBackgroundEnabled
        ? context.surfaceColor.withOpacity(skin.postCardOpacity)
        : context.surfaceColor;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(context.cardRadius),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(context.cardRadius),
        onTap: widget.onTap,
        child: Padding(
          padding: widget.isDense
              ? const EdgeInsets.all(12)
              : const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.topWidget != null) ...[
                widget.topWidget!,
                const SizedBox(height: 8),
              ],
              if (!widget.isDense) ...[
                _buildHeader(),
                const SizedBox(height: 12),
              ],
              _buildContent(),
              if (!widget.isDense) _buildHotComment(),
              const SizedBox(height: 12),
              _buildActionBar(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final authorName =
        widget.post.authorName.isNotEmpty ? widget.post.authorName : '匿名用户';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center, // 垂直居中
      children: [
        _buildAvatarWithIdentity(),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center, // 垂直居中
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    authorName,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: context.textPrimaryColor,
                    ),
                  ),
                  // 等级显示
                  if (widget.post.userScore > 0 ||
                      widget.post.userScore == 0) ...[
                    const SizedBox(width: 6),
                    Text(
                      LevelUtils.getLevelName(widget.post.userScore),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: LevelUtils.getLevelColor(widget.post.userScore),
                      ),
                    ),
                  ],
                  if (widget.post.authorId > 0) ...[
                    const SizedBox(width: 4),
                    WornBadgeImage(userId: widget.post.authorId),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                TimeUtils.formatRelativeTime(widget.post.createdAt),
                style: TextStyle(
                  fontSize: 12,
                  color: context.textSecondaryColor,
                ),
              ),
            ],
          ),
        ),
        // 移除右上角 More Icon，与鸿蒙版保持一致
        if (widget.showRating) _buildRatingBadge(),
      ],
    );
  }

  Widget _buildRatingBadge() {
    final isDark = context.isDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  context.surfaceColor.withOpacity(0.95),
                  context.surfaceColor.withOpacity(0.9)
                ]
              : [
                  Colors.white.withOpacity(0.95),
                  const Color(0xFFF8FAFC).withOpacity(0.9)
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.dividerColor.withOpacity(0.8)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.2 : 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ShaderMask(
            shaderCallback: (bounds) => const LinearGradient(
              colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ).createShader(bounds),
            child: Text(
              widget.post.rating.toStringAsFixed(1),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 2),
          const Text(
            '★',
            style: TextStyle(
              fontSize: 14,
              color: Color(0xFF4A90E2),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatarWithIdentity() {
    return GestureDetector(
      onTap: widget.onAvatarTap,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Stack(
          children: [
            _buildAvatar(),
            // 身份标识
            if (widget.post.userIdentity == 'teacher' ||
                widget.post.userIdentity == 'organization')
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 14,
                  height: 14,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: LevelUtils.getIdentityBackgroundColor(
                        widget.post.userIdentity),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatar() {
    final fallback = DefaultAvatar(
      userId: widget.post.authorId,
      seed: widget.post.authorPhone.isNotEmpty
          ? widget.post.authorPhone
          : widget.post.authorName,
      width: 40,
      height: 40,
    );
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: context.backgroundColor,
      ),
      clipBehavior: Clip.antiAlias,
      child: widget.post.authorAvatar.isNotEmpty
          ? CachedImage(
              imageUrl: widget.post.authorAvatar,
              width: 40,
              height: 40,
              fit: BoxFit.cover,
              category: CacheCategory.avatar,
              errorWidget: fallback,
            )
          : fallback,
    );
  }

  Widget _buildContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.post.isPinned || widget.post.isPrivate) ...[
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (widget.post.isPinned)
                _buildStateBadge(Icons.push_pin, '置顶'),
              if (widget.post.isPrivate)
                _buildStateBadge(Icons.lock_outline, '仅自己可见'),
            ],
          ),
          const SizedBox(height: 6),
        ],
        if (widget.post.title.isNotEmpty) ...[
          Text(
            widget.post.title,
            style: TextStyle(
              fontSize: widget.isDense ? 16 : 18,
              fontWeight: FontWeight.bold,
              color: context.textPrimaryColor,
              height: 1.3,
            ),
            maxLines: widget.isDense ? 1 : 2,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: widget.isDense ? 4 : 8),
        ],
        // 内容预览：非紧凑模式显示，或者紧凑模式下显式开启显示
        if (_excerpt.isNotEmpty &&
            (!widget.isDense || widget.showContentInDense)) ...[
          Text(
            _excerpt,
            maxLines: widget.isDense ? 2 : 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              color: context.textSecondaryColor,
              height: 1.5,
            ),
          ),
        ],
        // 音乐占位卡片预览（帖子正文里的 ::music <id>::）
        if (_previewMusicIds.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final id in _previewMusicIds) PostMusicCard(musicID: id),
            ],
          ),
        // 图片九宫格预览（不配图时无内容；点击打开全屏图片查看器）
        _buildImageGrid(_previewImages),
        // 如果有 topWidget（通常包含了分区信息），则不在这里重复显示分区
        if (widget.post.partition.isNotEmpty &&
            widget.topWidget == null &&
            !widget.hidePartition) ...[
          SizedBox(height: widget.isDense ? 4 : 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: context.backgroundColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '#${widget.post.partition}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ],
    );
  }

  static final RegExp _mdImageRe =
      RegExp(r'!\[[^\]]*?\]\(\s*([^\s)]+)\s*\)?', dotAll: true);
  static final RegExp _musicMarkerRe =
      RegExp(r'^::music\s+(\d+)::\s*$', multiLine: true);
  static final RegExp _whitespaceRe = RegExp(r'\s+');

  /// 热门评论纯文本摘要：去掉 markdown 图片语法，最多 50 字。
  String _hotCommentExcerpt(String content) {
    final cleaned = content.replaceAll(_mdImageRe, '').trim();
    if (cleaned.length <= 50) return cleaned;
    return '${cleaned.substring(0, 50)}…';
  }

  /// 热门评论内嵌图片（最多 3 张，避免卡片过高）。
  List<String> _hotCommentImages(String content) {
    final imgs = <String>[];
    for (final m in _mdImageRe.allMatches(content)) {
      final url = (m.group(1) ?? '').replaceAll(_whitespaceRe, '');
      if (url.isNotEmpty) imgs.add(url);
      if (imgs.length >= 3) break;
    }
    return imgs;
  }

  /// 热门评论预览块（对齐 web PostCard `post-card__hot-comment`）。
  Widget _buildHotComment() {
    final hc = widget.post.hotComment;
    if (hc == null) return const SizedBox.shrink();
    final excerpt = _hotExcerpt;
    final images = _hotImages;
    if (excerpt.isEmpty && images.isEmpty) return const SizedBox.shrink();
    final name = hc.userName.isNotEmpty ? hc.userName : '匿名用户';
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: context.backgroundColor,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (images.isNotEmpty) ...[
              Row(
                children: [
                  for (final url in images) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: CachedImage(
                        imageUrl: url,
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        category: CacheCategory.post,
                        errorWidget: Container(
                          width: 56,
                          height: 56,
                          color: context.dividerColor.withOpacity(0.3),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
              const SizedBox(height: 6),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '$name：',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: context.textSecondaryColor,
                          ),
                        ),
                        TextSpan(
                          text: excerpt,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.textSecondaryColor,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (hc.likeNum > 0) ...[
                  const SizedBox(width: 8),
                  Icon(
                    Icons.favorite_border,
                    size: 11,
                    color: context.textTertiaryColor,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    '${hc.likeNum}',
                    style: TextStyle(
                      fontSize: 11,
                      color: context.textTertiaryColor,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 列表预览图：优先 Photos（`|` 分隔），不足 9 张时从正文 markdown 图片补齐。
  List<String> _extractPreviewImages(String content) {
    final imgs = <String>[];
    for (final part in widget.post.photos.split('|')) {
      final url = part.trim();
      if (url.isNotEmpty && !imgs.contains(url)) imgs.add(url);
      if (imgs.length >= 9) break;
    }
    if (imgs.length < 9 && content.isNotEmpty) {
      for (final m in _mdImageRe.allMatches(content)) {
        final url = (m.group(1) ?? '').trim().replaceAll(_whitespaceRe, '');
        if (url.isNotEmpty && !imgs.contains(url)) imgs.add(url);
        if (imgs.length >= 9) break;
      }
    }
    return imgs;
  }

  Widget _buildImageGrid(List<String> images) {
    if (widget.isDense || images.isEmpty) return const SizedBox.shrink();
    final n = images.length;
    final cols = n == 1
        ? 1
        : (n == 2 || n == 3)
            ? n
            : (n == 4 ? 2 : 3);
    final maxWidthFactor = n == 1 ? 0.78 : (n == 4 ? 0.82 : 1.0);
    const gap = 4.0;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final gridWidth = constraints.maxWidth * maxWidthFactor;
          final itemSize = (gridWidth - gap * (cols - 1)) / cols;
          final itemHeight = n == 1 ? itemSize * 3 / 4 : itemSize;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (var i = 0; i < n; i++)
                GestureDetector(
                  onTap: () => ImageViewer.showMultiple(
                    context,
                    images,
                    initialIndex: i,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: CachedImage(
                      imageUrl: images[i],
                      width: itemSize,
                      height: itemHeight,
                      fit: BoxFit.cover,
                      category: CacheCategory.post,
                      errorWidget: Container(
                        width: itemSize,
                        height: itemHeight,
                        color: context.backgroundColor,
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.broken_image_outlined,
                          color: context.textTertiaryColor,
                          size: 24,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStateBadge(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: context.accentColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: context.accentColor),
          const SizedBox(width: 3),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionBar() {
    // 使用 GestureDetector 包裹整个工具栏，阻止点击事件冒泡到卡片
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {}, // 空回调，阻止事件冒泡
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly, // 均匀分布
        children: [
          // 浏览量
          _buildMetaItem(
            'assets/icons/ic_view.svg',
            widget.post.viewCount,
          ),

          // 评论量
          _buildMetaItem(
            'assets/icons/ic_comment.svg',
            widget.post.commentCount,
          ),

          // 币数（投币入口在详情页）
          _buildMetaIcon(
            Icons.monetization_on_rounded,
            widget.post.coinCount,
            color: widget.post.myCoins > 0
                ? const Color(0xFFFFB020)
                : context.textSecondaryColor,
          ),

          // 点赞量 - 使用本地状态实现乐观更新
          GestureDetector(
            onTap: _handleLikeTap,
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

  Widget _buildMetaIcon(IconData icon, int count, {Color? color}) {
    final defaultColor = context.textSecondaryColor;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color ?? defaultColor),
        const SizedBox(width: 4),
        Text(
          '$count',
          style: TextStyle(
            fontSize: 13,
            color: color ?? defaultColor,
          ),
        ),
      ],
    );
  }

  Widget _buildMetaItem(String iconAsset, int count, {Color? color}) {
    final defaultColor = context.textSecondaryColor;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset(
          iconAsset,
          width: 18,
          height: 18,
          colorFilter: ColorFilter.mode(
            color ?? defaultColor,
            BlendMode.srcIn,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          '$count',
          style: TextStyle(
            fontSize: 13,
            color: color ?? defaultColor,
          ),
        ),
      ],
    );
  }
}
