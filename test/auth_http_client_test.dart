import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sse_market_x/core/api/auth_http_client.dart';
import 'package:sse_market_x/core/models/user_model.dart';
import 'package:sse_market_x/core/services/storage_service.dart';

const UserModel _testUser = UserModel(
  userId: 278,
  name: 'tester',
  email: 'tester@example.com',
  phone: '',
  avatar: '',
  score: 0,
  identity: '',
  intro: '',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await StorageService().init();
    await StorageService().setUser(
      _testUser,
      'expired-token',
      rememberMe: true,
      refreshToken: 'refresh-1',
    );
  });

  test('401 时刷新 token 并用新 token 重放原请求', () async {
    var refreshCalls = 0;
    final apiCalls = <String>[];
    final client = AuthHttpClient(
      inner: MockClient((request) async {
        if (request.url.path == '/api/auth/refresh') {
          refreshCalls++;
          expect(request.method, 'POST');
          expect(
            jsonDecode(request.body)['refresh_token'],
            'refresh-1',
          );
          return http.Response(
            jsonEncode(<String, dynamic>{
              'code': 200,
              'data': <String, String>{
                'token': 'fresh-token',
                'refresh_token': 'refresh-2',
              },
              'msg': '刷新token成功',
            }),
            200,
          );
        }
        final auth = request.headers['Authorization'] ?? '';
        apiCalls.add(auth);
        if (auth == 'Bearer fresh-token') {
          return http.Response(
            jsonEncode(<String, dynamic>{'code': 200, 'data': 'ok'}),
            200,
          );
        }
        return http.Response(
          jsonEncode(<String, dynamic>{'code': 401, 'msg': '权限不足'}),
          401,
        );
      }),
    );

    final resp = await client.post(
      Uri.parse('https://ssemarket.cn/api/auth/browse'),
      headers: <String, String>{
        'Authorization': 'Bearer expired-token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(<String, dynamic>{'limit': 20}),
    );

    expect(resp.statusCode, 200);
    expect(refreshCalls, 1);
    expect(apiCalls, <String>['Bearer expired-token', 'Bearer fresh-token']);
    expect(StorageService().token, 'fresh-token');
    expect(StorageService().refreshToken, 'refresh-2');
  });

  test('并发 401 只触发一次刷新', () async {
    await StorageService().setUser(
      _testUser,
      'expired-token',
      rememberMe: true,
      refreshToken: 'refresh-1',
    );
    var refreshCalls = 0;
    final client = AuthHttpClient(
      inner: MockClient((request) async {
        if (request.url.path == '/api/auth/refresh') {
          refreshCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return http.Response(
            jsonEncode(<String, dynamic>{
              'code': 200,
              'data': <String, String>{
                'token': 'fresh-token',
                'refresh_token': 'refresh-2',
              },
            }),
            200,
          );
        }
        final auth = request.headers['Authorization'] ?? '';
        if (auth == 'Bearer fresh-token') {
          return http.Response('{"code":200}', 200);
        }
        return http.Response('{"code":401,"msg":"权限不足"}', 401);
      }),
    );

    final responses = await Future.wait(<Future<http.Response>>[
      for (var i = 0; i < 3; i++)
        client.get(
          Uri.parse('https://ssemarket.cn/api/auth/info'),
          headers: <String, String>{'Authorization': 'Bearer expired-token'},
        ),
    ]);

    expect(responses.every((r) => r.statusCode == 200), isTrue);
    expect(refreshCalls, 1);
    expect(StorageService().token, 'fresh-token');
  });

  test('refresh 被拒绝时清空登录态并返回原 401', () async {
    await StorageService().setUser(
      _testUser,
      'expired-token',
      rememberMe: true,
      refreshToken: 'refresh-dead',
    );
    final client = AuthHttpClient(
      inner: MockClient((request) async {
        if (request.url.path == '/api/auth/refresh') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'code': 401,
              'msg': 'refresh token 无效或已使用',
            }),
            401,
          );
        }
        return http.Response('{"code":401,"msg":"权限不足"}', 401);
      }),
    );

    final resp = await client.get(
      Uri.parse('https://ssemarket.cn/api/auth/info'),
      headers: <String, String>{'Authorization': 'Bearer expired-token'},
    );

    expect(resp.statusCode, 401);
    expect(StorageService().isLoggedIn, isFalse);
    expect(StorageService().token, isEmpty);
  });

  test('未带 Bearer 的 401 不触发刷新', () async {
    await StorageService().setUser(
      _testUser,
      'expired-token',
      rememberMe: true,
      refreshToken: 'refresh-1',
    );
    var refreshCalls = 0;
    final client = AuthHttpClient(
      inner: MockClient((request) async {
        if (request.url.path == '/api/auth/refresh') {
          refreshCalls++;
        }
        return http.Response(
          jsonEncode(<String, dynamic>{'code': 401, 'msg': '邮箱或密码错误'}),
          401,
        );
      }),
    );

    final resp = await client.post(
      Uri.parse('https://ssemarket.cn/api/auth/login'),
      headers: <String, String>{'Content-Type': 'application/json'},
      body: '{}',
    );

    expect(resp.statusCode, 401);
    expect(refreshCalls, 0);
    expect(StorageService().isLoggedIn, isTrue);
  });
}
