import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/models/badge_model.dart';

/// 帖子/评论作者昵称旁的「对外挂载勋章」（对齐 web `useWornBadge`）。
///
/// 一页里作者很多，逐个请求会 N+1；这里把同一轮渲染里出现的 userID 合并成
/// 一次 `/badges/worn?ids=...` 请求，并做进程内缓存。
/// 缓存里的 null 代表「该用户没有挂勋章」，避免重复请求。
class WornBadgeService extends ChangeNotifier {
  static final WornBadgeService _instance = WornBadgeService._internal();
  factory WornBadgeService() => _instance;
  WornBadgeService._internal();

  final Map<int, WornBadge?> _cache = <int, WornBadge?>{};
  final Set<int> _pending = <int>{};
  Timer? _timer;
  bool _flushing = false;

  /// 读取某用户的挂载勋章；未缓存时会排队批量拉取，本次返回 null。
  WornBadge? badgeFor(int userId) {
    if (userId <= 0) return null;
    if (_cache.containsKey(userId)) return _cache[userId];
    _queue(userId);
    return null;
  }

  void _queue(int userId) {
    _pending.add(userId);
    _timer ??= Timer(const Duration(milliseconds: 24), () {
      _timer = null;
      _flush();
    });
  }

  Future<void> _flush() async {
    if (_flushing) return;
    _flushing = true;
    try {
      while (_pending.isNotEmpty) {
        final ids = _pending
            .where((id) => !_cache.containsKey(id))
            .take(100)
            .toList();
        _pending.removeAll(ids);
        if (ids.isEmpty) break;
        final badges = await ApiService().fetchWornBadges(ids);
        for (final id in ids) {
          _cache[id] = badges[id];
        }
        notifyListeners();
      }
    } finally {
      _flushing = false;
    }
    if (_pending.isNotEmpty) {
      _timer ??= Timer(const Duration(milliseconds: 24), () {
        _timer = null;
        _flush();
      });
    }
  }

  /// 保存展示设置/个人主页加载后直接写入缓存（badge=null 表示不挂），全站立即同步。
  void prime(int userId, WornBadge? badge) {
    if (userId <= 0) return;
    _cache[userId] = badge;
    _pending.remove(userId);
    notifyListeners();
  }

  /// 退出登录时清空缓存。
  void clear() {
    _timer?.cancel();
    _timer = null;
    _cache.clear();
    _pending.clear();
    notifyListeners();
  }
}
