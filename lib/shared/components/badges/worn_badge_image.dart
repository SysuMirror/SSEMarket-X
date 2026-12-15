import 'package:flutter/material.dart';

import 'package:sse_market_x/core/services/worn_badge_service.dart';

/// 昵称旁的小勋章图标（18px，对齐 web `UserAvatar.vue .user-worn-badge`）。
class WornBadgeImage extends StatelessWidget {
  final int userId;
  final double size;

  const WornBadgeImage({
    super.key,
    required this.userId,
    this.size = 16,
  });

  @override
  Widget build(BuildContext context) {
    if (userId <= 0) return const SizedBox.shrink();
    final service = WornBadgeService();
    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        final badge = service.badgeFor(userId);
        if (badge == null) return const SizedBox.shrink();
        return Tooltip(
          message: badge.name,
          child: Image.network(
            badge.imageURL,
            width: size,
            height: size,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
        );
      },
    );
  }
}
