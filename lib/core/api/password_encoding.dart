const String passwordEncodingPrefix = 'v2:';

/// 密码字段的传输编码：显式版本标记 + 明文，仅经 HTTPS 传输。
String encodePassword(String password) => '$passwordEncodingPrefix$password';
