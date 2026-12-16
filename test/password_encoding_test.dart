import 'package:flutter_test/flutter_test.dart';
import 'package:sse_market_x/core/api/password_encoding.dart';

void main() {
  test('密码传输编码使用 v2 明文前缀', () {
    expect(passwordEncodingPrefix, 'v2:');
    expect(encodePassword('secret123'), 'v2:secret123');
  });

  test('保留冒号、空格与 Unicode 密码原文', () {
    for (final password in ['p@ss:wörd', 'v2:nested', '  spaced  ', '中文密码']) {
      expect(encodePassword(password), 'v2:$password');
    }
  });
}
