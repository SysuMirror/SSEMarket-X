import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:sse_market_x/core/services/storage_service.dart';

/// App 内统一的 HTTP 客户端：带 access token 自动续期。
///
/// 请求带着过期的 Bearer token 被后端 401 拒绝时：
/// 1. 用本地 refresh_token 调 `POST /api/auth/refresh` 换一对新 token；
/// 2. 用新 access token 重放原请求一次；
/// 3. refresh 被服务端明确拒绝（400/401）时清空本地登录态，
///    路由守卫（userNotifier）会自动把界面带回登录页。
///
/// 并发请求：同一时刻多个请求一起 401，只会触发一次刷新
/// （refresh token 单次轮换）。刷新请求走内部原始 client，不会再递归。
class AuthHttpClient extends http.BaseClient {
  AuthHttpClient({http.Client? inner}) : _inner = inner ?? http.Client();

  static const String refreshUrl = 'https://ssemarket.cn/api/auth/refresh';
  static const Duration _refreshTimeout = Duration(seconds: 15);

  final http.Client _inner;
  Future<_RefreshResult>? _refreshing;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final preview = await _BufferedRequest.capture(request);
    var response = await _sendCopy(preview, null);
    if (response.statusCode != 401) return response;

    final bearer = _bearerToken(preview.headers);
    // 没有带 Bearer 的请求（登录、注册等）401 是业务结果，不参与续期。
    if (bearer == null || bearer.isEmpty) return response;

    // 其他请求可能已经完成了刷新：先用最新 token 重试一次，避免重复轮换。
    final latest = StorageService().token;
    if (latest.isNotEmpty && latest != bearer) {
      await _drain(response);
      response = await _sendCopy(preview, latest);
      if (response.statusCode != 401) return response;
    }

    final result = await _refreshOnce();
    if (result != _RefreshResult.success) return response;

    await _drain(response);
    return _sendCopy(preview, StorageService().token);
  }

  Future<_RefreshResult> _refreshOnce() {
    final pending = _refreshing;
    if (pending != null) return pending;
    final future = _doRefresh().whenComplete(() {
      _refreshing = null;
    });
    _refreshing = future;
    return future;
  }

  Future<_RefreshResult> _doRefresh() async {
    final refreshToken = StorageService().refreshToken;
    if (refreshToken.isEmpty) {
      await StorageService().logout();
      return _RefreshResult.authFailed;
    }

    http.Response resp;
    try {
      resp = await _inner
          .post(
            Uri.parse(refreshUrl),
            headers: const <String, String>{
              'Content-Type': 'application/json',
            },
            body: jsonEncode(<String, String>{'refresh_token': refreshToken}),
          )
          .timeout(_refreshTimeout);
    } catch (_) {
      // 网络异常不登出，保留现场，调用方拿到原 401 自行降级。
      return _RefreshResult.transient;
    }

    if (resp.statusCode == 200) {
      dynamic json;
      try {
        json = jsonDecode(resp.body);
      } catch (_) {
        return _RefreshResult.transient;
      }
      final data = json is Map ? json['data'] : null;
      final token = data is Map ? data['token'] : null;
      final newRefresh = data is Map ? data['refresh_token'] : null;
      if (token is String && token.isNotEmpty) {
        await StorageService().updateTokens(
          token,
          refreshToken: newRefresh is String ? newRefresh : null,
        );
        return _RefreshResult.success;
      }
      return _RefreshResult.transient;
    }

    if (resp.statusCode == 400 || resp.statusCode == 401) {
      await StorageService().logout();
      return _RefreshResult.authFailed;
    }
    return _RefreshResult.transient;
  }

  Future<http.StreamedResponse> _sendCopy(
    _BufferedRequest preview,
    String? bearer,
  ) {
    final copy = http.Request(preview.method, preview.url)
      ..headers.addAll(preview.headers)
      ..followRedirects = preview.followRedirects
      ..maxRedirects = preview.maxRedirects
      ..persistentConnection = preview.persistentConnection
      ..bodyBytes = preview.bodyBytes;
    if (bearer != null && bearer.isNotEmpty) {
      copy.headers.removeWhere(
        (key, _) => key.toLowerCase() == 'authorization',
      );
      copy.headers['Authorization'] = 'Bearer $bearer';
    }
    return _inner.send(copy);
  }

  static String? _bearerToken(Map<String, String> headers) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() != 'authorization') continue;
      final value = entry.value.trim();
      if (value.length > 7 && value.toLowerCase().startsWith('bearer ')) {
        return value.substring(7).trim();
      }
    }
    return null;
  }

  static Future<void> _drain(http.StreamedResponse response) async {
    try {
      await response.stream.drain<void>();
    } catch (_) {
      // 忽略：丢弃旧响应只为释放连接。
    }
  }

  @override
  void close() {
    _inner.close();
    super.close();
  }
}

enum _RefreshResult { success, authFailed, transient }

/// 先把请求体读成字节，401 需要重放时才能重新构造请求。
class _BufferedRequest {
  const _BufferedRequest({
    required this.method,
    required this.url,
    required this.headers,
    required this.bodyBytes,
    required this.followRedirects,
    required this.maxRedirects,
    required this.persistentConnection,
  });

  final String method;
  final Uri url;
  final Map<String, String> headers;
  final Uint8List bodyBytes;
  final bool followRedirects;
  final int maxRedirects;
  final bool persistentConnection;

  static Future<_BufferedRequest> capture(http.BaseRequest request) async {
    // MultipartRequest 在 finalize 时才写入 content-type（boundary），
    // 所以先 finalize 读字节，再复制 headers。
    final bodyBytes = await request.finalize().toBytes();
    return _BufferedRequest(
      method: request.method,
      url: request.url,
      headers: Map<String, String>.from(request.headers),
      bodyBytes: bodyBytes,
      followRedirects: request.followRedirects,
      maxRedirects: request.maxRedirects,
      persistentConnection: request.persistentConnection,
    );
  }
}

/// 全局共享实例：保留连接池（keep-alive），所有主站 API 请求共用。
final AuthHttpClient sharedAuthClient = AuthHttpClient();
