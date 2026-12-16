import 'package:flutter/material.dart';
import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/core/utils/level_utils.dart';
import 'package:sse_market_x/shared/components/media/cached_image.dart';
import 'package:sse_market_x/shared/components/media/default_avatar.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';
import 'package:sse_market_x/views/home/redbook/redbook_utils.dart';

/// 小红书瀑布流帖子卡片：封面（图片或主题色渐变文字封面）+ 标题 + 作者 + 互动数据。
class RedbookPostCard extends StatelessWidget {
  final PostModel post;

  /// 宽屏布局（>=600px）下展示浏览量。
  final bool showViews;

  final VoidCallback? onTap;
  final VoidCallback? onAvatarTap;

  const RedbookPostCard({
    super.key,
    required this.post,
    this.showViews = false,
    this.onTap,
    this.onAvatarTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius;
    final meta = redbookCoverMeta(post);
    final rawName = post.authorName.trim();
    final isAnonymous = rawName.isEmpty || rawName == '匿名' || rawName == '匿名用户';
    final authorName = rawName.isEmpty ? '匿名用户' : rawName;

    return Material(
      color: context.surfaceColor,
      borderRadius: BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildCover(context, meta),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (meta.title.trim().isNotEmpty) ...[
                    Text(
                      meta.title.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                        color: context.textPrimaryColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  _buildAuthorRow(context, authorName, isAnonymous),
                  const SizedBox(height: 8),
                  _buildStatsRow(context),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCover(BuildContext context, RedbookCoverMeta meta) {
    return AspectRatio(
      aspectRatio: meta.coverAspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (meta.hasImages)
            CachedImage(
              imageUrl: meta.images.first,
              fit: BoxFit.cover,
              category: CacheCategory.post,
              errorWidget: _buildTextCover(context, meta),
            )
          else
            _buildTextCover(context, meta),
          if (post.isPinned)
            Positioned(
              left: 8,
              top: 8,
              child: _buildBadge('置顶', icon: Icons.push_pin),
            ),
          if (meta.images.length > 1)
            Positioned(
              right: 8,
              top: 8,
              child: _buildBadge('1/${meta.images.length}'),
            ),
        ],
      ),
    );
  }

  Widget _buildTextCover(BuildContext context, RedbookCoverMeta meta) {
    final colors = redbookCoverGradient(
      accent: context.accentColor,
      isDark: context.isDark,
      seed: redbookGradientSeed(post),
    );
    final text = meta.coverText;
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Text(
        text,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white,
          fontSize: text.length <= 12 ? 19 : 16,
          fontWeight: FontWeight.w700,
          height: 1.35,
          shadows: [
            Shadow(
              color: Colors.black.withOpacity(0.18),
              blurRadius: 6,
              offset: const Offset(0, 1),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(String label, {IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.55),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: Colors.white),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatarFallback() {
    return DefaultAvatar(
      userId: post.authorId,
      seed: post.authorPhone.isNotEmpty ? post.authorPhone : post.authorName,
      width: 20,
      height: 20,
    );
  }

  Widget _buildAuthorRow(
    BuildContext context,
    String authorName,
    bool isAnonymous,
  ) {
    final levelColor = LevelUtils.getLevelColor(post.userScore);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onAvatarTap,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.backgroundColor,
            ),
            clipBehavior: Clip.antiAlias,
            child: post.authorAvatar.isNotEmpty
                ? CachedImage(
                    imageUrl: post.authorAvatar,
                    width: 20,
                    height: 20,
                    fit: BoxFit.cover,
                    category: CacheCategory.avatar,
                    errorWidget: _buildAvatarFallback(),
                  )
                : _buildAvatarFallback(),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            authorName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: context.textSecondaryColor,
            ),
          ),
        ),
        if (!isAnonymous) ...[
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: levelColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              LevelUtils.getDisplayTitle(post.userScore),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: levelColor,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStat(BuildContext context, IconData icon, int count) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: context.textTertiaryColor),
        const SizedBox(width: 3),
        Text(
          formatRedbookCount(count),
          style: TextStyle(
            fontSize: 11,
            color: context.textSecondaryColor,
          ),
        ),
      ],
    );
  }

  Widget _buildStatsRow(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 4,
      children: [
        _buildStat(context, Icons.favorite_border, post.likeCount),
        _buildStat(context, Icons.chat_bubble_outline, post.commentCount),
        _buildStat(context, Icons.bookmark_border, post.saveCount),
        if (showViews)
          _buildStat(context, Icons.visibility_outlined, post.viewCount),
      ],
    );
  }
}
