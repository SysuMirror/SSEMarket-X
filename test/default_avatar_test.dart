import 'package:flutter_test/flutter_test.dart';
import 'package:sse_market_x/shared/components/media/default_avatar.dart';

void main() {
  test('DefaultAvatars 按 userId 哈希稳定路由到 1..10', () {
    for (var id = 1; id <= 500; id++) {
      final idx = DefaultAvatars.indexFor(userId: id);
      expect(idx, inInclusiveRange(0, DefaultAvatars.count - 1));
      expect(DefaultAvatars.indexFor(userId: id), idx);
    }
    final unique = <int>{
      for (var id = 1; id <= 50; id++) DefaultAvatars.indexFor(userId: id),
    };
    expect(unique.length, greaterThan(1));
  });

  test('无 userId 时使用 seed 哈希，空 seed 回退默认', () {
    expect(
      DefaultAvatars.indexFor(seed: '13800000000'),
      DefaultAvatars.indexFor(seed: '13800000000'),
    );
    expect(DefaultAvatars.indexFor(), DefaultAvatars.indexFor());
  });
}
