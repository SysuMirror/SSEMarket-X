import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// 内置默认头像：按 userId 哈希稳定映射到 10 张不同头像（对齐 web `defaultAvatarFor`）。
class DefaultAvatars {
  static const int count = 10;

  static int fnv1a32(String text) {
    var hash = 0x811c9dc5;
    for (final unit in text.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }

  static int indexFor({int? userId, String? seed}) {
    final String key;
    if (userId != null && userId > 0) {
      key = '$userId';
    } else if (seed != null && seed.trim().isNotEmpty) {
      key = seed.trim();
    } else {
      key = '0';
    }
    return fnv1a32(key) % count;
  }

  static String assetPath({int? userId, String? seed}) =>
      'assets/images/default_avatars/${indexFor(userId: userId, seed: seed) + 1}.jpg';
}

/// 无头像用户的个性化默认头像（按 userId / 手机号 / 昵称哈希稳定路由）。
class DefaultAvatar extends StatelessWidget {
  final int? userId;
  final String? seed;
  final double? width;
  final double? height;
  final BoxFit fit;

  const DefaultAvatar({
    super.key,
    this.userId,
    this.seed,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      DefaultAvatars.assetPath(userId: userId, seed: seed),
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, __, ___) => SvgPicture.asset(
        'assets/icons/default_avatar.svg',
        width: width,
        height: height,
        fit: fit,
      ),
    );
  }
}
