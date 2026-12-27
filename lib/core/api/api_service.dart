import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'package:sse_market_x/core/models/user_model.dart';
import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/core/services/storage_service.dart';
import 'package:sse_market_x/core/models/comment_model.dart';
import 'package:sse_market_x/core/models/notice_model.dart';
import 'package:sse_market_x/core/models/product_model.dart';
import 'package:sse_market_x/core/models/chat_message_model.dart';
import 'package:sse_market_x/core/models/mini_program_app_model.dart';
import 'package:sse_market_x/core/models/presence_model.dart';
import 'package:sse_market_x/core/models/coin_model.dart';
import 'package:sse_market_x/core/models/music_model.dart';
import 'package:sse_market_x/core/models/staff_alias_model.dart';
import 'package:sse_market_x/core/models/recommendation_model.dart';
import 'package:sse_market_x/core/models/user_search_model.dart';
import 'package:sse_market_x/core/models/app_release_model.dart';
import 'package:sse_market_x/core/models/badge_model.dart';
import 'package:sse_market_x/core/models/lottery_model.dart';
import 'package:sse_market_x/core/skins/skin_models.dart';
import 'package:sse_market_x/core/theme/theme_spec.dart';

import 'password_encoding.dart';
import 'auth_http_client.dart';

/// 帖子列表请求参数
class GetPostsParams {
  final int limit;
  final int offset;
  final String partition;
  final String searchsort;
  final String searchinfo;
  final String userTelephone;
  final String tag;

  /// 主页排序：time|like|comment|browse 搭配 _desc / _asc；空串走后端默认。
  final String orderBy;
  final String timeFrom;
  final String timeTo;

  const GetPostsParams({
    required this.limit,
    required this.offset,
    required this.partition,
    required this.searchsort,
    required this.searchinfo,
    required this.userTelephone,
    required this.tag,
    this.orderBy = '',
    this.timeFrom = '',
    this.timeTo = '',
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'limit': limit,
        'offset': offset,
        'partition': partition,
        'searchsort': searchsort,
        'searchinfo': searchinfo,
        'userTelephone': userTelephone,
        'tag': tag,
        'orderBy': orderBy,
        'timeFrom': timeFrom,
        'timeTo': timeTo,
      };
}

class LoginResult {
  final String token;
  final String refreshToken;

  LoginResult({required this.token, this.refreshToken = ''});
}

/// API 服务
class ApiService {
  static const String _baseUrl = 'https://ssemarket.cn/api';

  /// 复用同一个 HTTP Client，保留连接池（keep-alive），避免每次请求重新握手；
  /// AuthHttpClient 负责 401 时自动 refresh token 并重放请求。
  static final http.Client _client = AuthHttpClient();

  /// web 站点根地址（工作台小程序容器使用）。
  static const String webBaseUrl = 'https://ssemarket.cn';

  String get token => StorageService().token;

  void setToken(String token) {
    StorageService().setToken(token);
  }

  Future<LoginResult?> login(String email, String password) async {
    final encodedPassword = encodePassword(password);

    final uri = Uri.parse('$_baseUrl/auth/login');
    final body = jsonEncode(<String, dynamic>{
      'email': email,
      'password': encodedPassword,
    });

    final response = await _client.post(
      uri,
      headers: <String, String>{
        'Content-Type': 'application/json',
      },
      body: body,
    );

    if (response.statusCode != 200) {
      return null;
    }

    final Map<String, dynamic> json =
        jsonDecode(response.body) as Map<String, dynamic>;
    final data = json['data'];
    if (data is Map<String, dynamic> && data['token'] is String) {
      final token = data['token'] as String;
      final refreshToken = data['refresh_token'] is String
          ? data['refresh_token'] as String
          : '';
      return LoginResult(token: token, refreshToken: refreshToken);
    }

    return null;
  }

  static int _coinInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  Future<UserModel> getUserInfo() async {
    if (token.isEmpty) return UserModel.empty();

    final uri = Uri.parse('$_baseUrl/auth/info');
    final response = await _client.get(
      uri,
      headers: <String, String>{
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode != 200) {
      return UserModel.empty();
    }

    final dynamic json = jsonDecode(response.body);

    dynamic userRaw;
    if (json is Map<String, dynamic>) {
      final data = json['data'];
      if (data is Map<String, dynamic>) {
        if (data['user'] != null) {
          userRaw = data['user'];
        } else {
          userRaw = data;
        }
      } else {
        userRaw = json;
      }
    } else {
      userRaw = json;
    }

    return UserModel.fromDynamic(userRaw);
  }

  Future<UserModel> getDetailedUserInfo(String phone) async {
    if (token.isEmpty || phone.isEmpty) return UserModel.empty();

    final uri = Uri.parse('$_baseUrl/auth/getInfo');
    final body = jsonEncode(<String, dynamic>{
      'phone': phone,
    });

    final response = await _client.post(
      uri,
      headers: <String, String>{
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: body,
    );

    if (response.statusCode != 200) {
      return UserModel.empty();
    }

    final dynamic json = jsonDecode(response.body);
    return UserModel.fromDynamic(json);
  }

  Future<UserModel> getInfoById(int userId) async {
    if (token.isEmpty || userId == 0) return UserModel.empty();

    final uri = Uri.parse('$_baseUrl/auth/getInfo');
    final body = jsonEncode(<String, dynamic>{
      'userID': userId,
    });

    final response = await _client.post(
      uri,
      headers: <String, String>{
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: body,
    );

    if (response.statusCode != 200) {
      return UserModel.empty();
    }

    final dynamic json = jsonDecode(response.body);
    return UserModel.fromDynamic(json);
  }

  /// 获取帖子列表（对应 /auth/browse）
  Future<List<PostModel>> getPosts(GetPostsParams params) async {
    final feed = await getPostsFeed(params);
    return feed.posts;
  }

  /// 获取帖子列表完整返回（含 pinned / total / feedMode）。
  /// 主页默认流在推荐生效时 feedMode 为 `recommend`。
  Future<PostsFeedResult> getPostsFeed(GetPostsParams params) async {
    if (token.isEmpty) {
      return const PostsFeedResult(posts: <PostModel>[]);
    }

    final uri = Uri.parse('$_baseUrl/auth/browse');
    final body = jsonEncode(params.toJson());

    final response = await _client.post(
      uri,
      headers: <String, String>{
        'Content-Type': 'application/json',
        if (token.isNotEmpty) 'Authorization': 'Bearer $token',
      },
      body: body,
    );

    if (response.statusCode != 200) {
      return const PostsFeedResult(posts: <PostModel>[]);
    }

    final dynamic json = jsonDecode(response.body);
    List<PostModel> parsePosts(dynamic raw) {
      if (raw is! List) return <PostModel>[];
      return raw
          .whereType<Map>()
          .map((e) => PostModel.fromDynamic(e))
          .toList();
    }

    if (json is List) {
      final posts = parsePosts(json);
      return PostsFeedResult(posts: posts, total: posts.length);
    }
    if (json is Map<String, dynamic>) {
      // 新版后端：{pinned: [...], posts: [...], total: N, feedMode: 'time'|'recommend'}
      final dynamic rawPosts =
          json['posts'] ?? (json['data'] is List ? json['data'] : null);
      if (rawPosts is List) {
        // posts 只包含正常分页帖；pinned 单独处理，避免混入后 offset 跳页。
        return PostsFeedResult(
          posts: parsePosts(rawPosts),
          pinned: parsePosts(json['pinned']),
          total: json['total'] is int ? json['total'] as int : 0,
          feedMode: json['feedMode'] == 'recommend' ? 'recommend' : 'time',
        );
      }
    }
    return const PostsFeedResult(posts: <PostModel>[]);
  }

  /// 个人主页动态列表（POST /auth/userProfilePosts，直接返回帖子数组）。
  Future<List<PostModel>> fetchUserProfilePosts({
    required int targetUserID,
    int limit = 15,
    int offset = 0,
  }) async {
    if (token.isEmpty || targetUserID <= 0) return <PostModel>[];
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/userProfilePosts'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{
          'targetUserID': targetUserID,
          'limit': limit,
          'offset': offset,
        }),
      );
      if (response.statusCode != 200) return <PostModel>[];
      final dynamic json = jsonDecode(response.body);
      if (json is List) {
        return json
            .whereType<Map>()
            .map((e) => PostModel.fromDynamic(Map<String, dynamic>.from(e)))
            .toList();
      }
      if (json is Map && json['data'] is List) {
        return (json['data'] as List)
            .whereType<Map>()
            .map((e) => PostModel.fromDynamic(Map<String, dynamic>.from(e)))
            .toList();
      }
      return <PostModel>[];
    } catch (e) {
      print('获取用户主页帖子失败: $e');
      return <PostModel>[];
    }
  }

  /// 个人主页可展示的发帖总数（POST /auth/userProfilePostNum）。
  Future<int> fetchUserProfilePostNum(int targetUserID) async {
    if (token.isEmpty || targetUserID <= 0) return 0;
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/userProfilePostNum'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{'targetUserID': targetUserID}),
      );
      if (response.statusCode != 200) return 0;
      final dynamic json = jsonDecode(response.body);
      if (json is Map) {
        final raw = json['Postcount'] ?? json['postcount'] ?? json['data'];
        if (raw is int) return raw;
        if (raw is num) return raw.toInt();
        if (raw is Map) {
          final inner = raw['Postcount'] ?? raw['postcount'];
          if (inner is num) return inner.toInt();
        }
      }
      return 0;
    } catch (e) {
      print('获取用户主页帖子数失败: $e');
      return 0;
    }
  }

  /// 读取推荐流设置（GET /auth/recommendation/settings）。
  Future<RecommendationSettings?> getRecommendationSettings() async {
    if (token.isEmpty) return null;
    try {
      final response = await _client.get(
        Uri.parse('$_baseUrl/auth/recommendation/settings'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      if (response.statusCode != 200) return null;
      final dynamic json = jsonDecode(response.body);
      if (json is Map && json['code'] == 200) {
        final dynamic data = json['data'];
        final dynamic settings = data is Map ? data['settings'] : null;
        if (settings is Map) {
          return RecommendationSettings.fromDynamic(
            Map<String, dynamic>.from(settings),
          );
        }
      }
      return null;
    } catch (e) {
      print('读取推荐设置失败: $e');
      return null;
    }
  }

  /// 保存推荐模式：auto=跟随默认/灰度，on=开启，off=关闭。
  Future<RecommendationSettings?> setRecommendationMode(String mode) async {
    if (token.isEmpty) return null;
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/recommendation/settings'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{'mode': mode}),
      );
      if (response.statusCode != 200) return null;
      final dynamic json = jsonDecode(response.body);
      if (json is Map && json['code'] == 200) {
        final dynamic data = json['data'];
        final dynamic settings = data is Map ? data['settings'] : null;
        if (settings is Map) {
          return RecommendationSettings.fromDynamic(
            Map<String, dynamic>.from(settings),
          );
        }
      }
      return null;
    } catch (e) {
      print('保存推荐设置失败: $e');
      return null;
    }
  }

  /// 搜索页「相关用户」卡片（POST /auth/search/users），失败时静默返回空列表。
  Future<List<UserSearchUser>> searchUsers(String keyword,
      {int limit = 3}) async {
    final q = keyword.trim();
    if (q.isEmpty || token.isEmpty) return <UserSearchUser>[];
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/search/users'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{'keyword': q, 'limit': limit}),
      );
      if (response.statusCode != 200) return <UserSearchUser>[];
      final dynamic json = jsonDecode(response.body);
      if (json is Map && json['code'] == 200) {
        final dynamic data = json['data'];
        final dynamic users = data is Map ? data['users'] : null;
        if (users is List) {
          return users
              .map((e) => UserSearchUser.fromDynamic(e))
              .where((u) => u.userID > 0)
              .toList();
        }
      }
      return <UserSearchUser>[];
    } catch (e) {
      print('搜索用户失败: $e');
      return <UserSearchUser>[];
    }
  }

  /// 最新 App 安装包信息（GET /app/releases/latest，公开接口，读服务器 manifest）。
  /// platform 传 android / windows 等时只返回该平台；未发布返回 null。
  Future<AppRelease?> fetchLatestAppRelease({String? platform}) async {
    try {
      final uri = Uri.parse('$_baseUrl/app/releases/latest').replace(
        queryParameters: platform == null ? null : <String, String>{'platform': platform},
      );
      final response = await _client.get(uri);
      if (response.statusCode != 200) return null;
      final dynamic json = jsonDecode(response.body);
      if (json is Map && json['code'] == 200) {
        return AppRelease.fromJson(json['data']);
      }
      return null;
    } catch (e) {
      print('检查 App 更新失败: $e');
      return null;
    }
  }

  /// 我的全部勋章与展示偏好（GET /auth/badges）；失败返回 null，不阻塞页面。
  Future<MyBadges?> fetchMyBadges() async {
    if (token.isEmpty) return null;
    try {
      final response = await _client.get(
        Uri.parse('$_baseUrl/auth/badges'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      if (response.statusCode != 200) return null;
      final dynamic json = jsonDecode(response.body);
      if (json is Map && json['code'] == 200) {
        return MyBadges.tryParse(json['data']);
      }
      return null;
    } catch (e) {
      print('读取我的勋章失败: $e');
      return null;
    }
  }

  /// 他人主页勋章墙（GET /badges/user/:userID，公开）。
  Future<MyBadges?> fetchUserBadges(int userId) async {
    if (userId <= 0) return null;
    try {
      final response = await _client.get(
        Uri.parse('$_baseUrl/badges/user/$userId'),
        headers: <String, String>{
          'Accept': 'application/json',
        },
      );
      if (response.statusCode != 200) return null;
      final dynamic json = jsonDecode(response.body);
      if (json is Map && json['code'] == 200) {
        return MyBadges.tryParse(json['data']);
      }
      return null;
    } catch (e) {
      print('读取用户勋章失败: $e');
      return null;
    }
  }

  /// 批量取一批用户对外挂载的勋章（GET /badges/worn?ids=...，一次最多 100 个）。
  Future<Map<int, WornBadge>> fetchWornBadges(List<int> userIds) async {
    final result = <int, WornBadge>{};
    final ids = <int>[];
    for (final id in userIds) {
      if (id > 0 && !ids.contains(id)) ids.add(id);
      if (ids.length >= 100) break;
    }
    if (ids.isEmpty) return result;
    try {
      final response = await _client.get(
        Uri.parse('$_baseUrl/badges/worn?ids=${ids.join(',')}'),
        headers: <String, String>{
          'Accept': 'application/json',
        },
      );
      if (response.statusCode != 200) return result;
      final dynamic json = jsonDecode(response.body);
      if (json is Map && json['code'] == 200) {
        final dynamic data = json['data'];
        final dynamic badges = data is Map ? data['badges'] : null;
        if (badges is List) {
          for (final item in badges) {
            final badge = WornBadge.tryParse(item);
            if (badge != null) result[badge.userID] = badge;
          }
        }
      }
    } catch (e) {
      print('读取挂载勋章失败: $e');
    }
    return result;
  }

  /// 保存勋章展示偏好：wornBadgeId=0 不挂；profileBadgeIds=null 恢复默认全部。
  Future<({bool ok, String msg, MyBadges? data})> saveBadgePreferences({
    required int wornBadgeId,
    required List<int>? profileBadgeIds,
  }) async {
    if (token.isEmpty) {
      return (ok: false, msg: '请先登录', data: null);
    }
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/badges/prefs'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{
          'wornBadgeId': wornBadgeId,
          'profileBadgeIds': profileBadgeIds,
        }),
      );
      final dynamic json = jsonDecode(response.body);
      if (json is Map && json['code'] == 200) {
        return (
          ok: true,
          msg: json['msg'] is String && (json['msg'] as String).isNotEmpty
              ? json['msg'] as String
              : '已保存',
          data: MyBadges.tryParse(json['data']),
        );
      }
      return (
        ok: false,
        msg: json is Map && json['msg'] is String
            ? json['msg'] as String
            : '保存失败',
        data: null,
      );
    } catch (e) {
      print('保存勋章设置失败: $e');
      return (ok: false, msg: '网络异常，请稍后重试', data: null);
    }
  }

  /// 点进详情时标记已读，供推荐流降权轮换（POST /auth/recommendation/read）。
  Future<void> reportRecommendationRead(int postId, {int dwellMs = 0}) async {
    if (token.isEmpty || postId <= 0) return;
    try {
      await _client.post(
        Uri.parse('$_baseUrl/auth/recommendation/read'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{
          'postID': postId,
          'dwellMS': dwellMs < 0 ? 0 : dwellMs,
        }),
      );
    } catch (e) {
      print('上报推荐已读失败: $e');
    }
  }

  /// 点赞帖子
  Future<bool> likePost(int postId, String userPhone) async {
    if (token.isEmpty || userPhone.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/updateLike');
    final body = jsonEncode(<String, dynamic>{
      'postID': postId,
      'userTelephone': userPhone,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      return response.statusCode == 200;
    } catch (e) {
      // ignore: avoid_print
      print('点赞失败: $e');
      return false;
    }
  }

  /// 获取帖子详情
  Future<PostModel> getPostDetail(int postId, String userPhone) async {
    if (token.isEmpty) return PostModel.empty();

    final uri = Uri.parse('$_baseUrl/auth/showDetails');
    final body = jsonEncode(<String, dynamic>{
      'postID': postId,
      'userTelephone': userPhone,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      if (response.statusCode != 200) {
        return PostModel.empty();
      }

      final dynamic json = jsonDecode(response.body);
      if (json is Map<String, dynamic> && json['data'] != null) {
        return PostModel.fromDynamic(json['data']);
      }
      return PostModel.fromDynamic(json);
    } catch (e) {
      // ignore: avoid_print
      print('获取帖子详情失败: $e');
      return PostModel.empty();
    }
  }

  /// 获取帖子评论列表
  Future<List<CommentModel>> getComments(int postId, String userPhone,
      {String postType = 'post'}) async {
    if (token.isEmpty) return [];

    final uri = Uri.parse('$_baseUrl/auth/showPcomments');
    final body = jsonEncode(<String, dynamic>{
      'postID': postId,
      'userTelephone': userPhone,
      'postType': postType,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      if (response.statusCode != 200) {
        return [];
      }

      final dynamic json = jsonDecode(response.body);
      if (json is List) {
        return json
            .map<CommentModel>((e) => CommentModel.fromDynamic(e))
            .toList();
      }
      if (json is Map<String, dynamic> && json['data'] is List) {
        final list = json['data'] as List<dynamic>;
        return list
            .map<CommentModel>((e) => CommentModel.fromDynamic(e))
            .toList();
      }
      return [];
    } catch (e) {
      // ignore: avoid_print
      print('获取评论列表失败: $e');
      return [];
    }
  }

  /// 发送评论
  Future<bool> sendComment(String content, int postId, String userPhone) async {
    if (token.isEmpty || userPhone.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/postPcomment');
    final body = jsonEncode(<String, dynamic>{
      'content': content,
      'postID': postId,
      'userTelephone': userPhone,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      return response.statusCode == 200;
    } catch (e) {
      // ignore: avoid_print
      print('发送评论失败: $e');
      return false;
    }
  }

  /// 发送评论（带评分）
  Future<bool> sendRatingComment(
      String content, int postId, String userPhone, int rating) async {
    if (token.isEmpty || userPhone.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/postRcomment');
    final body = jsonEncode(<String, dynamic>{
      'content': content,
      'postID': postId,
      'userTelephone': userPhone,
      'rating': rating,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      return response.statusCode == 200;
    } catch (e) {
      // ignore: avoid_print
      print('发送带评分评论失败: $e');
      return false;
    }
  }

  /// 发送子评论（回复评论）
  Future<bool> sendSubComment({
    required String content,
    required int postId,
    required int parentCommentId,
    int? targetCommentId,
    String? targetUserName,
  }) async {
    if (token.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/postCcomment');
    final body = <String, dynamic>{
      'content': content,
      'postID': postId,
      'pcommentID': parentCommentId,
      'userTelephone': await _getUserPhone(),
    };

    // 如果是回复子评论，添加额外参数
    if (targetCommentId != null) {
      body['ccommentID'] = targetCommentId;
    }
    if (targetUserName != null && targetUserName.isNotEmpty) {
      body['userTargetName'] = targetUserName;
    }

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      );

      return response.statusCode == 200;
    } catch (e) {
      // ignore: avoid_print
      print('发送子评论失败: $e');
      return false;
    }
  }

  /// 获取当前用户手机号（从存储服务）
  Future<String> _getUserPhone() async {
    final storage = StorageService();
    final user = storage.user;
    return user?.phone ?? '';
  }

  /// 点赞评论
  Future<bool> likeComment(int commentId, String userPhone) async {
    if (token.isEmpty || userPhone.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/updatePcommentLike');
    final body = jsonEncode(<String, dynamic>{
      'pcommentID': commentId,
      'userTelephone': userPhone,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      return response.statusCode == 200;
    } catch (e) {
      // ignore: avoid_print
      print('点赞评论失败: $e');
      return false;
    }
  }

  /// 点赞子评论
  Future<bool> likeSubComment(int subCommentId, String userPhone) async {
    if (token.isEmpty || userPhone.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/updateCcommentLike');
    final body = jsonEncode(<String, dynamic>{
      'ccommentID': subCommentId,
      'userTelephone': userPhone,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      return response.statusCode == 200;
    } catch (e) {
      // ignore: avoid_print
      print('点赞子评论失败: $e');
      return false;
    }
  }

  /// 删除评论
  Future<bool> deleteComment(int commentId) async {
    if (token.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/deletePcomment');
    final body = jsonEncode(<String, dynamic>{
      'pcommentID': commentId,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      return response.statusCode == 200;
    } catch (e) {
      // ignore: avoid_print
      print('删除评论失败: $e');
      return false;
    }
  }

  /// 删除子评论
  Future<bool> deleteSubComment(int subCommentId) async {
    if (token.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/deleteCcomment');
    final body = jsonEncode(<String, dynamic>{
      'ccommentID': subCommentId,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      return response.statusCode == 200;
    } catch (e) {
      // ignore: avoid_print
      print('删除子评论失败: $e');
      return false;
    }
  }

  /// 上传图片
  /// 返回图片 URL，失败返回 null
  Future<String?> uploadPhoto(Uint8List imageBytes, String fileName) async {
    if (token.isEmpty) return null;

    // Use new API URL from newSSE
    final uri = Uri.parse('https://ssemarket.cn/api/auth/uploadPhotos');

    try {
      final request = http.MultipartRequest('POST', uri);
      request.headers['Authorization'] = 'Bearer $token';

      MediaType? mediaType;
      final lowerName = fileName.toLowerCase();
      if (lowerName.endsWith('.jpg') || lowerName.endsWith('.jpeg')) {
        mediaType = MediaType('image', 'jpeg');
      } else if (lowerName.endsWith('.png')) {
        mediaType = MediaType('image', 'png');
      } else if (lowerName.endsWith('.gif')) {
        mediaType = MediaType('image', 'gif');
      } else if (lowerName.endsWith('.webp')) {
        mediaType = MediaType('image', 'webp');
      }

      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          imageBytes,
          filename: fileName,
          contentType: mediaType,
        ),
      );

      final streamedResponse = await _client.send(request);
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['fileURL'] as String?;
      } else {
        print('上传图片失败: ${response.statusCode} ${response.body}');
      }
      return null;
    } catch (e) {
      // ignore: avoid_print
      print('上传图片失败: $e');
      return null;
    }
  }

  /// 更新用户信息（头像、简介、昵称）
  Future<bool> updateUserInfo({
    required String avatarUrl,
    required String intro,
    required String name,
    required int userId,
  }) async {
    if (token.isEmpty || userId == 0) return false;

    final uri = Uri.parse('$_baseUrl/auth/updateUserInfo');
    final body = jsonEncode(<String, dynamic>{
      'avatarURL': avatarUrl,
      'intro': intro,
      'name': name,
      'userID': userId,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['code'] == 200;
      }
      return false;
    } catch (e) {
      // ignore: avoid_print
      print('更新用户信息失败: $e');
      return false;
    }
  }

  /// 更新邮箱推送设置（切换开关）
  /// 注意：此 API 返回空响应体，状态码 200 表示成功
  Future<bool> updateEmailPush(int userId) async {
    if (token.isEmpty || userId == 0) return false;

    final uri = Uri.parse('$_baseUrl/auth/changeEmailPush');
    final body = jsonEncode(<String, dynamic>{
      'user_id': userId,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      // 此 API 返回空响应体，状态码 200 即表示成功
      return response.statusCode == 200;
    } catch (e) {
      // ignore: avoid_print
      print('更新邮箱推送设置失败: $e');
      return false;
    }
  }

  /// 发布帖子
  Future<bool> createPost(
    String title,
    String content,
    String partition,
    String userTelephone, {
    String photos = '',
    String tagList = '',
    bool isPrivate = false,
    bool isAnonymous = false,
    bool pinned = false,
  }) async {
    if (token.isEmpty || userTelephone.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/post');
    final body = jsonEncode(<String, dynamic>{
      'title': title,
      'content': content,
      'partition': partition,
      'photos': photos,
      'tagList': tagList,
      'userTelephone': userTelephone,
      'isPrivate': isPrivate,
      'isAnonymous': isAnonymous,
      'pinned': pinned,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      return response.statusCode == 200;
    } catch (e) {
      // ignore: avoid_print
      print('发布帖子失败: $e');
      return false;
    }
  }

  /// 设置/取消帖子“仅自己可见”（POST /auth/updatePostPrivacy）。
  Future<bool> updatePostPrivacy(
      int postId, String userTelephone, bool isPrivate) async {
    if (token.isEmpty || userTelephone.isEmpty) return false;
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/updatePostPrivacy'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{
          'postID': postId,
          'userTelephone': userTelephone,
          'isPrivate': isPrivate,
        }),
      );
      if (response.statusCode != 200) return false;
      final dynamic json = jsonDecode(response.body);
      return json is Map && json['code'] == 200;
    } catch (e) {
      print('更新帖子可见性失败: $e');
      return false;
    }
  }

  /// 置顶当前用户自己的帖子 1 小时（POST /auth/pinPost）。
  Future<({bool ok, String msg})> pinPost(int postId) async {
    return _pinAction('/auth/pinPost', postId, '置顶失败');
  }

  /// 取消置顶（POST /auth/unpinPost）。
  Future<({bool ok, String msg})> unpinPost(int postId) async {
    return _pinAction('/auth/unpinPost', postId, '取消置顶失败');
  }

  Future<({bool ok, String msg})> _pinAction(
      String path, int postId, String fallback) async {
    if (token.isEmpty || postId <= 0) return (ok: false, msg: '请先登录');
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl$path'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{'postID': postId}),
      );
      final dynamic json = response.body.isNotEmpty
          ? (() {
              try {
                return jsonDecode(response.body);
              } catch (_) {
                return null;
              }
            })()
          : null;
      final ok = response.statusCode == 200 &&
          (json is! Map ||
              json['code'] == null ||
              json['code'] == 200);
      final msg = json is Map && json['msg'] is String &&
              (json['msg'] as String).isNotEmpty
          ? json['msg'] as String
          : (ok ? '' : fallback);
      return (ok: ok, msg: msg);
    } catch (e) {
      print('$fallback: $e');
      return (ok: false, msg: fallback);
    }
  }

  /// @提及解析：把候选昵称解析为 userID（POST /auth/resolveMentions）。
  Future<Map<String, int>> resolveMentions(List<String> names) async {
    final result = <String, int>{};
    final cleaned = names.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet().toList();
    if (token.isEmpty || cleaned.isEmpty) return result;
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/resolveMentions'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{'names': cleaned}),
      );
      if (response.statusCode != 200) return result;
      final dynamic json = jsonDecode(response.body);
      if (json is Map && json['code'] == 200) {
        final dynamic data = json['data'];
        final dynamic users = data is Map ? data['users'] : null;
        if (users is List) {
          for (final u in users) {
            if (u is! Map) continue;
            final name = u['name'] is String ? u['name'] as String : '';
            final dynamic rawId = u['userID'];
            final id = rawId is int
                ? rawId
                : (rawId is num
                    ? rawId.toInt()
                    : int.tryParse(rawId.toString()) ?? 0);
            if (name.isNotEmpty && id > 0) result[name] = id;
          }
        }
      }
    } catch (e) {
      print('解析 @提及失败: $e');
    }
    return result;
  }

  /// 创建抽奖帖（POST /auth/lottery/create）。
  Future<({bool ok, String msg, int postID})> createLotteryPost({
    required String title,
    required String content,
    required String partition,
    required String userTelephone,
    required String mode,
    required String drawAt,
    required List<LotteryPrizeInput> prizes,
    bool isPrivate = false,
    String photos = '',
    String tagList = '',
  }) async {
    if (token.isEmpty || userTelephone.isEmpty) {
      return (ok: false, msg: '请先登录', postID: 0);
    }
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/lottery/create'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{
          'title': title,
          'content': content,
          'partition': partition,
          'photos': photos,
          'tagList': tagList,
          'userTelephone': userTelephone,
          'isPrivate': isPrivate,
          'mode': mode,
          'drawAt': drawAt,
          'prizes': prizes.map((p) => p.toJson()).toList(),
        }),
      );
      final dynamic json = response.body.isNotEmpty
          ? (() {
              try {
                return jsonDecode(response.body);
              } catch (_) {
                return null;
              }
            })()
          : null;
      final ok = response.statusCode == 200 && json is Map && json['code'] == 200;
      final msg = json is Map && json['msg'] is String
          ? json['msg'] as String
          : (ok ? '抽奖帖创建成功' : '创建失败');
      final data = json is Map ? json['data'] : null;
      final rawId = data is Map ? data['postID'] : null;
      final postID = rawId is int
          ? rawId
          : (rawId is num ? rawId.toInt() : int.tryParse('$rawId') ?? 0);
      return (ok: ok, msg: msg, postID: postID);
    } catch (e) {
      print('创建抽奖帖失败: $e');
      return (ok: false, msg: '网络异常，请稍后重试', postID: 0);
    }
  }

  /// 获取抽奖详情（POST /auth/lottery/detail）；非抽奖帖返回 null。
  Future<LotteryDetail?> getLotteryDetail(
      int postId, String userTelephone) async {
    if (postId <= 0) return null;
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/lottery/detail'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{
          'postID': postId,
          'userTelephone': userTelephone,
        }),
      );
      if (response.statusCode != 200) return null;
      final dynamic json = jsonDecode(response.body);
      if (json is Map && json['code'] == 200) {
        return LotteryDetail.tryParse(json['data']);
      }
      return null;
    } catch (e) {
      print('获取抽奖详情失败: $e');
      return null;
    }
  }

  /// 参与抽奖（POST /auth/lottery/participate）。
  Future<({bool ok, String msg})> participateLottery(
      int postId, String userTelephone) async {
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/lottery/participate'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{
          'postID': postId,
          'userTelephone': userTelephone,
        }),
      );
      final dynamic json = response.body.isNotEmpty
          ? (() {
              try {
                return jsonDecode(response.body);
              } catch (_) {
                return null;
              }
            })()
          : null;
      final ok = response.statusCode == 200 && json is Map && json['code'] == 200;
      final msg = json is Map && json['msg'] is String
          ? json['msg'] as String
          : (ok ? '参与成功' : '参与失败');
      return (ok: ok, msg: msg);
    } catch (e) {
      print('参与抽奖失败: $e');
      return (ok: false, msg: '参与失败');
    }
  }

  /// 查询是否已参与（POST /auth/lottery/checkParticipated）。
  Future<bool> checkLotteryParticipated(
      int postId, String userTelephone) async {
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/lottery/checkParticipated'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{
          'postID': postId,
          'userTelephone': userTelephone,
        }),
      );
      if (response.statusCode != 200) return false;
      final dynamic json = jsonDecode(response.body);
      final data = json is Map ? json['data'] : null;
      return json is Map &&
          json['code'] == 200 &&
          data is Map &&
          data['participated'] == true;
    } catch (e) {
      print('查询抽奖参与状态失败: $e');
      return false;
    }
  }

  /// 保存个人主页栏板背景（POST /auth/profile/banner）。
  Future<({bool ok, String msg, String url, int opacity})> saveProfileBanner(
      String bannerUrl, int bannerOpacity) async {
    if (token.isEmpty) {
      return (ok: false, msg: '请先登录', url: '', opacity: 100);
    }
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/profile/banner'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{
          'bannerUrl': bannerUrl,
          'bannerOpacity': bannerOpacity,
        }),
      );
      final dynamic json = response.body.isNotEmpty
          ? (() {
              try {
                return jsonDecode(response.body);
              } catch (_) {
                return null;
              }
            })()
          : null;
      if (response.statusCode != 200 || json is! Map || json['code'] != 200) {
        return (
          ok: false,
          msg: json is Map && json['msg'] is String
              ? json['msg'] as String
              : '保存失败',
          url: '',
          opacity: 100,
        );
      }
      final data = json['data'];
      final url = data is Map && data['profileBannerUrl'] is String
          ? data['profileBannerUrl'] as String
          : bannerUrl;
      final rawOpacity = data is Map ? data['profileBannerOpacity'] : null;
      final opacity = rawOpacity is num
          ? rawOpacity.toInt().clamp(0, 100)
          : (rawOpacity is String
                  ? (int.tryParse(rawOpacity) ?? bannerOpacity).clamp(0, 100)
                  : bannerOpacity)
              .clamp(0, 100);
      return (
        ok: true,
        msg: json['msg'] is String && (json['msg'] as String).isNotEmpty
            ? json['msg'] as String
            : '已保存',
        url: url,
        opacity: opacity,
      );
    } catch (e) {
      print('保存主页背景失败: $e');
      return (ok: false, msg: '网络异常，请稍后重试', url: '', opacity: 100);
    }
  }

  // ===== 用户自定义皮肤库 =====

  List<UserSkin> _parseSkinList(dynamic json) {
    final out = <UserSkin>[];
    if (json is Map && json['code'] == 200) {
      final data = json['data'];
      final skins = data is Map ? data['skins'] : null;
      if (skins is List) {
        for (final item in skins) {
          final skin = UserSkin.tryParse(item);
          if (skin != null) out.add(skin);
        }
      }
    }
    return out;
  }

  /// 我的皮肤库（GET /auth/skins/mine）。
  Future<List<UserSkin>> fetchMySkins() async {
    if (token.isEmpty) return <UserSkin>[];
    try {
      final response = await _client.get(
        Uri.parse('$_baseUrl/auth/skins/mine'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      if (response.statusCode != 200) return <UserSkin>[];
      return _parseSkinList(jsonDecode(response.body));
    } catch (e) {
      print('读取我的皮肤失败: $e');
      return <UserSkin>[];
    }
  }

  /// 搜索公开皮肤（GET /auth/skins/search）。
  Future<List<UserSkin>> searchUserSkins(String keyword,
      {int limit = 20}) async {
    if (token.isEmpty) return <UserSkin>[];
    try {
      final uri = Uri.parse('$_baseUrl/auth/skins/search')
          .replace(queryParameters: <String, String>{
        'q': keyword.trim(),
        'limit': '$limit',
      });
      final response = await _client.get(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      if (response.statusCode != 200) return <UserSkin>[];
      return _parseSkinList(jsonDecode(response.body));
    } catch (e) {
      print('搜索公开皮肤失败: $e');
      return <UserSkin>[];
    }
  }

  Future<({bool ok, String msg, UserSkin? skin})> _skinAction(
      String path, Map<String, dynamic> body, String fallback) async {
    if (token.isEmpty) return (ok: false, msg: '请先登录', skin: null);
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl$path'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      );
      final dynamic json = response.body.isNotEmpty
          ? (() {
              try {
                return jsonDecode(response.body);
              } catch (_) {
                return null;
              }
            })()
          : null;
      if (response.statusCode != 200 || json is! Map || json['code'] != 200) {
        return (
          ok: false,
          msg: json is Map && json['msg'] is String
              ? json['msg'] as String
              : fallback,
          skin: null,
        );
      }
      final data = json['data'];
      final skin = data is Map ? UserSkin.tryParse(data['skin']) : null;
      return (
        ok: true,
        msg: json['msg'] is String && (json['msg'] as String).isNotEmpty
            ? json['msg'] as String
            : '',
        skin: skin,
      );
    } catch (e) {
      print('$fallback: $e');
      return (ok: false, msg: '网络异常，请稍后重试', skin: null);
    }
  }

  /// 新建自定义皮肤/主题（POST /auth/skins/create，默认私密）。
  Future<({bool ok, String msg, UserSkin? skin})> createUserSkin({
    required String name,
    required String description,
    required String desktopUrl,
    required String mobileUrl,
    ThemeSpec spec = ThemeSpec.defaults,
  }) {
    return _skinAction(
      '/auth/skins/create',
      <String, dynamic>{
        'name': name,
        'description': description,
        'desktopUrl': desktopUrl,
        'mobileUrl': mobileUrl,
        'spec': spec.toJson(),
      },
      '创建主题失败',
    );
  }

  /// 作者更新自己的主题（POST /auth/skins/update）：名称、描述、背景双图与样式配置。
  Future<({bool ok, String msg, UserSkin? skin})> updateUserSkin({
    required int skinID,
    required String name,
    required String description,
    required String desktopUrl,
    required String mobileUrl,
    ThemeSpec spec = ThemeSpec.defaults,
  }) {
    return _skinAction(
      '/auth/skins/update',
      <String, dynamic>{
        'skinID': skinID,
        'name': name,
        'description': description,
        'desktopUrl': desktopUrl,
        'mobileUrl': mobileUrl,
        'spec': spec.toJson(),
      },
      '更新主题失败',
    );
  }

  /// 主题仓库（GET /auth/skins/repository）：公开主题列表，支持排序/风格筛选/搜索/分页。
  Future<({List<UserSkin> skins, bool hasMore})> fetchThemeRepository({
    String sort = 'latest',
    HomeStyle? style,
    String keyword = '',
    int limit = 20,
    int offset = 0,
  }) async {
    const empty = (skins: <UserSkin>[], hasMore: false);
    if (token.isEmpty) return empty;
    try {
      final query = <String, String>{
        'sort': sort,
        'limit': '$limit',
        'offset': '$offset',
        if (style != null) 'style': style.wire,
        if (keyword.trim().isNotEmpty) 'q': keyword.trim(),
      };
      final uri =
          Uri.parse('$_baseUrl/auth/skins/repository').replace(queryParameters: query);
      final response = await _client.get(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      if (response.statusCode != 200) return empty;
      final dynamic json = jsonDecode(response.body);
      if (json is! Map || json['code'] != 200) return empty;
      final data = json['data'];
      final skins = <UserSkin>[];
      if (data is Map && data['skins'] is List) {
        for (final item in data['skins'] as List) {
          final skin = UserSkin.tryParse(item);
          if (skin != null) skins.add(skin);
        }
      }
      return (skins: skins, hasMore: data is Map && data['hasMore'] == true);
    } catch (e) {
      print('读取主题仓库失败: $e');
      return empty;
    }
  }

  /// 作者切换公开/私密（POST /auth/skins/visibility）。
  Future<({bool ok, String msg, UserSkin? skin})> setUserSkinVisibility(
          int skinID, bool isPublic) =>
      _skinAction('/auth/skins/visibility',
          <String, dynamic>{'skinID': skinID, 'isPublic': isPublic}, '更新公开状态失败');

  /// 添加公开皮肤到皮肤库（POST /auth/skins/add）。
  Future<({bool ok, String msg, UserSkin? skin})> addUserSkin(int skinID) =>
      _skinAction('/auth/skins/add', <String, dynamic>{'skinID': skinID},
          '添加皮肤失败');

  /// 通过分享链接 token 添加皮肤（POST /auth/skins/addByToken）。
  Future<({bool ok, String msg, UserSkin? skin})> addUserSkinByToken(
          String shareToken) =>
      _skinAction('/auth/skins/addByToken',
          <String, dynamic>{'token': shareToken.trim()}, '添加皮肤失败');

  /// 作者删除皮肤（POST /auth/skins/delete）。
  Future<({bool ok, String msg})> deleteUserSkin(int skinID) async {
    final res = await _skinAction(
        '/auth/skins/delete', <String, dynamic>{'skinID': skinID}, '删除皮肤失败');
    return (ok: res.ok, msg: res.msg);
  }

  /// 从皮肤库移除（POST /auth/skins/remove）。
  Future<({bool ok, String msg})> removeUserSkin(int skinID) async {
    final res = await _skinAction(
        '/auth/skins/remove', <String, dynamic>{'skinID': skinID}, '移除皮肤失败');
    return (ok: res.ok, msg: res.msg);
  }

  /// 分享链接预览（GET /skins/share/:token，公开）。
  Future<UserSkin?> fetchSharedSkin(String shareToken) async {
    final token0 = shareToken.trim();
    if (token0.isEmpty) return null;
    try {
      final response = await _client.get(
        Uri.parse('$_baseUrl/skins/share/${Uri.encodeComponent(token0)}'),
        headers: <String, String>{
          if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      );
      if (response.statusCode != 200) return null;
      final dynamic json = jsonDecode(response.body);
      if (json is Map && json['code'] == 200) {
        final data = json['data'];
        return data is Map ? UserSkin.tryParse(data['skin']) : null;
      }
      return null;
    } catch (e) {
      print('读取分享皮肤失败: $e');
      return null;
    }
  }

  /// 当前登录模式（GET /sso/mode）：sso / fallback / disabled。
  Future<({String mode, bool passwordLogin, bool healthy})?> getSsoMode() async {
    try {
      final response = await _client.get(
        Uri.parse('$_baseUrl/sso/mode'),
        headers: <String, String>{'Content-Type': 'application/json'},
      );
      if (response.statusCode != 200) return null;
      final dynamic json = jsonDecode(response.body);
      final data = json is Map ? json['data'] : null;
      if (data is! Map) return null;
      final mode = data['mode']?.toString() ?? 'disabled';
      return (
        mode: mode,
        passwordLogin: data['password_login'] == true,
        healthy: data['unisso_healthy'] != false,
      );
    } catch (e) {
      print('读取登录模式失败: $e');
      return null;
    }
  }

  /// 收藏/取消收藏帖子
  Future<bool> savePost(int postId, String userTelephone) async {
    if (token.isEmpty || userTelephone.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/updateSave');
    final body = jsonEncode(<String, dynamic>{
      'postID': postId,
      'userTelephone': userTelephone,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      return response.statusCode == 200;
    } catch (e) {
      // ignore: avoid_print
      print('收藏帖子失败: $e');
      return false;
    }
  }

  /// 删除帖子
  Future<bool> deletePost(int postId) async {
    if (token.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/deletePost');
    final body = jsonEncode(<String, dynamic>{
      'postID': postId,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      return response.statusCode == 200;
    } catch (e) {
      // ignore: avoid_print
      print('删除帖子失败: $e');
      return false;
    }
  }

  /// 提交评分
  Future<bool> submitRating(
    String userTelephone,
    int postId,
    int rating,
  ) async {
    if (token.isEmpty || userTelephone.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/submitRating');
    final body = jsonEncode(<String, dynamic>{
      'UserTelephone': userTelephone,
      'PostID': postId,
      'Rating': rating,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      return response.statusCode == 200;
    } catch (e) {
      // ignore: avoid_print
      print('提交评分失败: $e');
      return false;
    }
  }

  /// 获取用户对帖子的评分
  Future<int> getUserPostRating(int postId) async {
    if (token.isEmpty) return 0;

    final uri = Uri.parse('$_baseUrl/auth/userPostRating');
    final body = jsonEncode(<String, dynamic>{
      'PostID': postId,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        // API might return data directly or wrapped in data field
        dynamic data = json;
        if (json is Map && json['data'] != null) {
          data = json['data'];
        }

        if (data is Map) {
          final rating = data['rating'] ?? data['Rating'];
          if (rating != null) {
            if (rating is int) return rating;
            if (rating is num) return rating.toInt();
          }
        }
      }
      return 0;
    } catch (e) {
      // ignore: avoid_print
      print('获取用户评分失败: $e');
      return 0;
    }
  }

  /// 获取评分分布（1-5星的数量）
  Future<List<int>> getStarsDistribution(int postId) async {
    if (token.isEmpty) return [0, 0, 0, 0, 0];

    final uri = Uri.parse('$_baseUrl/auth/getStars');
    final body = jsonEncode(<String, dynamic>{
      'PostID': postId,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        dynamic data = json;
        if (json is Map && json['data'] != null) {
          data = json['data'];
        }

        if (data is Map) {
          // newSSE parses fields star1, star2, star3, star4, star5
          // Assuming fields are camelCase or PascalCase? newSSE uses star1 (lowercase)
          int getCount(String key) {
            final val = data[key];
            if (val is int) return val;
            if (val is num) return val.toInt();
            // Try parsing string if needed
            if (val is String) return int.tryParse(val) ?? 0;
            return 0;
          }

          final s1 = getCount('star1');
          final s2 = getCount('star2');
          final s3 = getCount('star3');
          final s4 = getCount('star4');
          final s5 = getCount('star5');

          // Also try capitalized just in case
          if (s1 == 0 && s2 == 0 && s3 == 0 && s4 == 0 && s5 == 0) {
            final S1 = getCount('Star1');
            final S2 = getCount('Star2');
            final S3 = getCount('Star3');
            final S4 = getCount('Star4');
            final S5 = getCount('Star5');
            if (S1 != 0 || S2 != 0 || S3 != 0 || S4 != 0 || S5 != 0) {
              return [S1, S2, S3, S4, S5];
            }
          }

          return [s1, s2, s3, s4, s5];
        }
      }
      return [0, 0, 0, 0, 0];
    } catch (e) {
      // ignore: avoid_print
      print('获取评分分布失败: $e');
      return [0, 0, 0, 0, 0];
    }
  }

  /// 获取平均评分
  Future<double> getAverageRating(int postId) async {
    if (token.isEmpty) return 0.0;

    final uri = Uri.parse('$_baseUrl/auth/getAverageRating');
    final body = jsonEncode(<String, dynamic>{
      'PostID': postId,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        dynamic data = json;
        if (json is Map && json['data'] != null) {
          data = json['data'];
        }

        if (data is Map) {
          final avg = data['averageRating'] ??
              data['AverageRating'] ??
              data['rating'] ??
              data['Rating'];
          if (avg != null) {
            if (avg is double) return avg;
            if (avg is num) return avg.toDouble();
          }
        }
      }
      return 0.0;
    } catch (e) {
      // ignore: avoid_print
      print('获取平均评分失败: $e');
      return 0.0;
    }
  }

  // ==================== 打分（新版 /auth/rating/*） ====================

  /// 打分帖子列表。
  Future<List<PostModel>> getRatingPosts({
    int categoryID = 0,
    String searchinfo = '',
    int limit = 20,
    int offset = 0,
  }) async {
    if (token.isEmpty) return [];

    final uri = Uri.parse('$_baseUrl/auth/rating/post/list');
    final body = jsonEncode(<String, dynamic>{
      'categoryID': categoryID,
      'searchinfo': searchinfo,
      'limit': limit,
      'offset': offset,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );
      if (response.statusCode != 200) return [];
      final dynamic data = jsonDecode(response.body);
      if (data is List) {
        return data
            .whereType<Map>()
            .map((e) => PostModel.fromDynamic(Map<String, dynamic>.from(e)))
            .toList();
      }
      return [];
    } catch (e) {
      print('获取打分帖子失败: $e');
      return [];
    }
  }

  /// 打分分类列表。
  Future<List<Map<String, dynamic>>> getRatingCategories() async {
    if (token.isEmpty) return [];

    final uri = Uri.parse('$_baseUrl/auth/rating/category/list');
    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{}),
      );
      if (response.statusCode != 200) return [];
      final dynamic data = jsonDecode(response.body);
      if (data is List) {
        return data
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      return [];
    } catch (e) {
      print('获取打分类别失败: $e');
      return [];
    }
  }

  /// 打分帖子详情（含 userStar）。
  Future<PostModel> getRatingPostDetail(int ratingPostID) async {
    if (token.isEmpty) return PostModel.empty();

    final uri = Uri.parse('$_baseUrl/auth/rating/post/detail');
    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{'ratingPostID': ratingPostID}),
      );
      if (response.statusCode != 200) return PostModel.empty();
      final dynamic data = jsonDecode(response.body);
      if (data is Map) {
        return PostModel.fromDynamic(Map<String, dynamic>.from(data));
      }
      return PostModel.empty();
    } catch (e) {
      print('获取打分帖子详情失败: $e');
      return PostModel.empty();
    }
  }

  /// 打分帖子评论列表。
  Future<List<CommentModel>> getRatingComments(int ratingPostID) async {
    if (token.isEmpty) return [];

    final uri = Uri.parse('$_baseUrl/auth/rating/comment/list');
    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{'ratingPostID': ratingPostID}),
      );
      if (response.statusCode != 200) return [];
      final dynamic data = jsonDecode(response.body);
      if (data is List) {
        return data
            .whereType<Map>()
            .map((e) => CommentModel.fromDynamic(Map<String, dynamic>.from(e)))
            .toList();
      }
      return [];
    } catch (e) {
      print('获取打分评论失败: $e');
      return [];
    }
  }

  /// 提交星级评分（1-5）。
  Future<bool> submitRatingStar(int ratingPostID, int starNum) async {
    if (token.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/rating/star/submit');
    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{
          'ratingPostID': ratingPostID,
          'starNum': starNum,
        }),
      );
      return response.statusCode == 200;
    } catch (e) {
      print('提交评分失败: $e');
      return false;
    }
  }

  /// 发表打分评论（带星级）。
  Future<bool> createRatingComment(
    int ratingPostID,
    String content,
    int starNum,
  ) async {
    if (token.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/rating/comment/create');
    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{
          'ratingPostID': ratingPostID,
          'content': content,
          'starNum': starNum,
        }),
      );
      return response.statusCode == 200;
    } catch (e) {
      print('发表打分评论失败: $e');
      return false;
    }
  }

  /// 点赞打分帖子。
  Future<bool> likeRatingPost(int ratingPostID) async {
    if (token.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/rating/post/like');
    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{'ratingPostID': ratingPostID}),
      );
      return response.statusCode == 200;
    } catch (e) {
      print('点赞打分帖子失败: $e');
      return false;
    }
  }

  /// 点赞打分评论。
  Future<bool> likeRatingComment(int commentID) async {
    if (token.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/rating/comment/like');
    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{'commentID': commentID}),
      );
      return response.statusCode == 200;
    } catch (e) {
      print('点赞打分评论失败: $e');
      return false;
    }
  }

  /// 创建打分帖子。
  Future<int?> createRatingPost({
    required int categoryID,
    required String title,
    required String content,
    String photos = '',
  }) async {
    if (token.isEmpty) return null;

    final uri = Uri.parse('$_baseUrl/auth/rating/post/create');
    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{
          'categoryID': categoryID,
          'title': title,
          'content': content,
          'photos': photos,
        }),
      );
      if (response.statusCode != 200) return null;
      final dynamic data = jsonDecode(response.body);
      if (data is Map && data['ratingPostID'] != null) {
        return int.tryParse(data['ratingPostID'].toString());
      }
      return null;
    } catch (e) {
      print('创建打分帖子失败: $e');
      return null;
    }
  }

  /// 获取热榜帖子
  Future<List<PostModel>> getHeatPosts() async {
    if (token.isEmpty) return [];

    final uri = Uri.parse('$_baseUrl/auth/calculateHeat');

    try {
      final response = await _client.get(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is List) {
          return data.map((e) => PostModel.fromDynamic(e)).toList();
        }
        if (data is Map && data['data'] is List) {
          return (data['data'] as List)
              .map((e) => PostModel.fromDynamic(e))
              .toList();
        }
      }
      return [];
    } catch (e) {
      // ignore: avoid_print
      print('获取热榜帖子失败: $e');
      return [];
    }
  }

  /// 获取商品列表
  /// [type] - 'home' 热门商品, 'history' 我的商品
  Future<List<ProductModel>> getProducts(String searchSort) async {
    if (token.isEmpty) return [];

    final uri = Uri.parse('$_baseUrl/auth/getProducts');
    final body = jsonEncode(<String, dynamic>{
      'searchinfo': '',
      'searchsort': searchSort,
      'limit': 1000,
      'offset': 0,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is List) {
          return data.map((e) => ProductModel.fromDynamic(e)).toList();
        }
        if (data is Map && data['data'] is List) {
          return (data['data'] as List)
              .map((e) => ProductModel.fromDynamic(e))
              .toList();
        }
        // 某些接口可能直接返回 Map，如果不是 List 也不是带 data 的 Map，可能就是空列表或者错误格式
        // 这里可以加一个 fallback，比如看看是否有 code 字段等
        if (data is Map) {
          // 尝试解析为单条数据（虽然不太可能）或者如果确实是空数据
          return [];
        }
      }
      return [];
    } catch (e) {
      // ignore: avoid_print
      print('获取商品列表失败: $e');
      return [];
    }
  }

  /// 提交反馈
  Future<bool> submitFeedback(String content) async {
    if (token.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/submitFeedback');
    final body = jsonEncode(<String, dynamic>{
      'ftext': content,
      'attachment': '',
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['msg'] == 'success' || data['code'] == 200;
      }
      return false;
    } catch (e) {
      print('提交反馈失败: $e');
      return false;
    }
  }

  /// 获取商品详情
  Future<ProductModel> getProductDetail(int productId) async {
    if (token.isEmpty) return ProductModel.empty();

    final uri = Uri.parse('$_baseUrl/auth/getProductDetail');
    final body = jsonEncode(<String, dynamic>{
      'productID': productId,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      if (response.statusCode == 200) {
        return ProductModel.fromDynamic(jsonDecode(response.body));
      }
      return ProductModel.empty();
    } catch (e) {
      // ignore: avoid_print
      print('获取商品详情失败: $e');
      return ProductModel.empty();
    }
  }

  /// 发送验证码
  /// [mode] 0: 注册, 1: 重置密码
  Future<String> sendCode(String email, int mode) async {
    final uri = Uri.parse('$_baseUrl/auth/validateEmail');
    final body = jsonEncode(<String, dynamic>{
      'email': email,
      'mode': mode,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
        },
        body: body,
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        if (json['code'] == 200) {
          return ''; // 成功
        }
        return json['msg'] ?? '发送验证码失败';
      }
      return '发送验证码失败: ${response.statusCode}';
    } catch (e) {
      return '发送验证码失败: $e';
    }
  }

  /// 注册
  Future<String> register(Map<String, dynamic> data) async {
    final uri = Uri.parse('$_baseUrl/auth/register');

    if (data['password'] != null) {
      data['password'] = encodePassword(data['password'] as String);
    }
    if (data['password2'] != null) {
      data['password2'] = encodePassword(data['password2'] as String);
    }

    final body = jsonEncode(data);

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
        },
        body: body,
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        if (json['code'] == 200) {
          return ''; // 成功
        }
        return json['msg'] ?? '注册失败';
      }
      return '注册失败: ${response.statusCode}';
    } catch (e) {
      return '注册失败: $e';
    }
  }

  /// 重置密码
  Future<String> resetPassword(
      String email, String password, String password2, String valiCode) async {
    final uri = Uri.parse('$_baseUrl/auth/modifyPassword');

    final encodedPassword = encodePassword(password);
    final encodedPassword2 = encodePassword(password2);

    final body = jsonEncode(<String, dynamic>{
      'email': email,
      'password': encodedPassword,
      'password2': encodedPassword2,
      'valiCode': valiCode,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
        },
        body: body,
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        if (json['code'] == 200) {
          return ''; // 成功
        }
        return json['msg'] ?? '重置密码失败';
      }
      return '重置密码失败: ${response.statusCode}';
    } catch (e) {
      return '重置密码失败: $e';
    }
  }

  /// 获取通知数量
  Future<NoticeNum> getNoticeNum() async {
    if (token.isEmpty) {
      return NoticeNum(totalNum: 0, unreadTotalNum: 0, readTotalNum: 0);
    }

    try {
      final response = await _client.get(
        Uri.parse('$_baseUrl/auth/getNoticeNum'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        return NoticeNum.fromJson(json);
      }
    } catch (e) {
      print('获取通知数量失败: $e');
    }
    return NoticeNum(totalNum: 0, unreadTotalNum: 0, readTotalNum: 0);
  }

  /// 获取通知列表
  Future<List<Notice>> getNotices({
    int requireId = 0,
    int pageSize = 20,
    required int read, // 0:未读, 1:已读
  }) async {
    if (token.isEmpty) return [];

    try {
      final uri =
          Uri.parse('$_baseUrl/auth/getNotice').replace(queryParameters: {
        'requireID': requireId.toString(),
        'pageSize': pageSize.toString(),
        'read': read.toString(),
      });

      final response = await _client.get(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        if (json['noticeList'] is List) {
          return (json['noticeList'] as List)
              .map((e) => Notice.fromJson(e))
              .toList();
        }
      }
    } catch (e) {
      print('获取通知列表失败: $e');
    }
    return [];
  }

  /// 标记通知已读
  Future<bool> readNotice(int noticeId) async {
    if (token.isEmpty) return false;

    try {
      final response = await _client.patch(
        Uri.parse('$_baseUrl/auth/readNotice/$noticeId'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        return json['status'] == 'success';
      }
    } catch (e) {
      print('标记通知已读失败: $e');
    }
    return false;
  }

  /// 获取聊天记录
  Future<List<ChatMessageModel>> getChatHistory(
      int senderUserId, int targetUserId) async {
    if (token.isEmpty) return [];

    final uri = Uri.parse('$_baseUrl/auth/getChatHistory');
    final uriWithQuery = uri.replace(queryParameters: {
      'senderUserID': senderUserId.toString(),
      'targetUserID': targetUserId.toString(),
    });

    try {
      final response = await _client.get(
        uriWithQuery,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        if (json['code'] == 200 && json['data'] != null) {
          final data = json['data'];
          if (data['chatHistoryList'] is List) {
            return (data['chatHistoryList'] as List)
                .map((e) => ChatMessageModel.fromJson(e))
                .toList();
          }
        }
      }
      return [];
    } catch (e) {
      print('获取聊天记录失败: $e');
      return [];
    }
  }

  /// 发布闲置商品
  Future<bool> postProduct({
    required int userId,
    required int price,
    required String title,
    required String content,
    required List<String> photos,
  }) async {
    if (token.isEmpty || userId == 0) return false;

    final uri = Uri.parse('$_baseUrl/auth/postProduct');
    final body = jsonEncode(<String, dynamic>{
      'UserID': userId,
      'Price': price,
      'Title': title,
      'Content': content,
      'Photos': photos,
      'ISAnonymous': false,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      return response.statusCode == 200;
    } catch (e) {
      print('发布商品失败: $e');
      return false;
    }
  }

  /// 标记商品为已售出
  Future<bool> markProductSold(int productId) async {
    if (token.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/saleProduct');
    final body = jsonEncode(<String, dynamic>{
      'productID': productId,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      return response.statusCode == 200;
    } catch (e) {
      print('标记商品售出失败: $e');
      return false;
    }
  }

  /// 删除商品
  Future<bool> deleteProduct(int productId) async {
    if (token.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/auth/deleteProduct');
    final body = jsonEncode(<String, dynamic>{
      'productID': productId,
    });

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      return response.statusCode == 200;
    } catch (e) {
      print('删除商品失败: $e');
      return false;
    }
  }

  /// 获取教师标签列表（课程专区）
  Future<List<Map<String, dynamic>>> getTeachers() async {
    if (token.isEmpty) return [];

    final uri = Uri.parse('$_baseUrl/auth/getTags?type=course');

    try {
      final response = await _client.get(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        if (json['data'] != null && json['data']['tags'] is List) {
          return (json['data']['tags'] as List)
              .map((e) => e as Map<String, dynamic>)
              .toList();
        }
      }
      return [];
    } catch (e) {
      print('获取教师列表失败: $e');
      return [];
    }
  }

  // ==================== 音乐 ====================

  Future<List<MusicModel>> getMusicList({
    List<int> ids = const <int>[],
    String search = '',
    int limit = 20,
    int offset = 0,
    bool mine = false,
  }) async {
    if (token.isEmpty) return const <MusicModel>[];
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/getMusicList'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{
          'ids': ids,
          'search': search,
          'limit': limit,
          'offset': offset,
          'mine': mine,
        }),
      );
      if (response.statusCode != 200) return const <MusicModel>[];
      final dynamic json = jsonDecode(response.body);
      final data = json is Map ? json['data'] : null;
      final list = data is Map ? data['list'] : null;
      if (list is! List) return const <MusicModel>[];
      return list.map(MusicModel.fromDynamic).toList(growable: false);
    } catch (e) {
      print('获取音乐列表失败: $e');
      return const <MusicModel>[];
    }
  }

  /// 职位账号列表（web 编辑器 @ 开发人员用；后端未配置时返回空列表）。
  Future<List<StaffAliasModel>> getStaffAliases() async {
    if (token.isEmpty) return const <StaffAliasModel>[];
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/staff/alias/list'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: '{}',
      );
      if (response.statusCode != 200) return const <StaffAliasModel>[];
      final dynamic json = jsonDecode(response.body);
      final data = json is Map ? json['data'] : null;
      final list = data is Map ? data['aliases'] : null;
      if (list is! List) return const <StaffAliasModel>[];
      return list
          .map(StaffAliasModel.fromDynamic)
          .where((a) => a.alias.isNotEmpty)
          .toList(growable: false);
    } catch (e) {
      print('获取职位账号失败: $e');
      return const <StaffAliasModel>[];
    }
  }

  Future<void> reportMusicPlayed(int musicID) async {
    if (token.isEmpty) return;
    try {
      await _client.post(
        Uri.parse('$_baseUrl/auth/musicPlayed'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{'musicID': musicID}),
      );
    } catch (_) {}
  }

// ==================== 站内币 ====================

  Future<CoinSummary?> getCoinSummary() async {
    if (token.isEmpty) return null;
    try {
      final response = await _client.get(
        Uri.parse('$_baseUrl/auth/coin/summary'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      if (response.statusCode != 200) return null;
      final dynamic json = jsonDecode(response.body);
      if (json is Map && json['code'] == 200 && json['data'] != null) {
        return CoinSummary.fromDynamic(json['data']);
      }
      return null;
    } catch (e) {
      print('获取币总览失败: $e');
      return null;
    }
  }

  Future<({List<CoinLedgerItem> items, int total})> getCoinLedger({
    int limit = 20,
    int offset = 0,
  }) async {
    if (token.isEmpty) return (items: <CoinLedgerItem>[], total: 0);
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/coin/ledger'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{'limit': limit, 'offset': offset}),
      );
      if (response.statusCode != 200) {
        return (items: <CoinLedgerItem>[], total: 0);
      }
      final dynamic json = jsonDecode(response.body);
      final data = json is Map ? json['data'] : null;
      final list = data is Map ? data['items'] : null;
      return (
        items: list is List
            ? list.map(CoinLedgerItem.fromDynamic).toList(growable: false)
            : <CoinLedgerItem>[],
        total: data is Map ? _coinInt(data['total']) : 0,
      );
    } catch (e) {
      print('获取币流水失败: $e');
      return (items: <CoinLedgerItem>[], total: 0);
    }
  }

  /// 投币（targetType: post / novel）。
  Future<CoinActionOutcome> throwCoin({
    required String targetType,
    required int targetID,
    required int coins,
  }) async {
    return _coinAction('/auth/coin/throw', <String, dynamic>{
      'targetType': targetType,
      'targetID': targetID,
      'coins': coins,
    });
  }

  /// 取消我在该内容上的全部投币。
  Future<CoinActionOutcome> cancelCoin({
    required String targetType,
    required int targetID,
  }) async {
    return _coinAction('/auth/coin/cancel', <String, dynamic>{
      'targetType': targetType,
      'targetID': targetID,
    });
  }

  Future<CoinActionOutcome> _coinAction(
    String path,
    Map<String, dynamic> body,
  ) async {
    if (token.isEmpty) {
      return const CoinActionOutcome(ok: false, msg: '请先登录');
    }
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl$path'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      );
      final dynamic json = jsonDecode(response.body);
      if (response.statusCode == 200 && json is Map && json['code'] == 200) {
        return CoinActionOutcome(
          ok: true,
          msg: json['msg']?.toString() ?? '操作成功',
          result: json['data'] != null
              ? CoinThrowResult.fromDynamic(json['data'])
              : null,
        );
      }
      return CoinActionOutcome(
        ok: false,
        msg: json is Map ? (json['msg']?.toString() ?? '操作失败') : '操作失败',
      );
    } catch (e) {
      print('币操作失败: $e');
      return const CoinActionOutcome(ok: false, msg: '网络异常，请稍后重试');
    }
  }

  /// 每日进入 +1 币；后端按天幂等。
  Future<int> reportDailyVisit() async {
    if (token.isEmpty) return 0;
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/auth/coin/visit'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, dynamic>{}),
      );
      if (response.statusCode != 200) return 0;
      final dynamic json = jsonDecode(response.body);
      if (json is Map && json['code'] == 200 && json['data'] is Map) {
        return _coinInt(json['data']['granted']);
      }
      return 0;
    } catch (e) {
      print('每日访问币上报失败: $e');
      return 0;
    }
  }

  /// 上报在线心跳（scene: home/post/novel/music/resume）。
  Future<PresenceSnapshot?> sendPresenceHeartbeat({
    required String scene,
    int targetID = 0,
  }) async {
    if (token.isEmpty) return null;

    final uri = Uri.parse('$_baseUrl/auth/presence/heartbeat');
    final body = <String, dynamic>{'scene': scene};
    if (scene != 'home' && targetID > 0) body['targetID'] = targetID;

    try {
      final response = await _client.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      );
      if (response.statusCode != 200) return null;
      final dynamic json = jsonDecode(response.body);
      if (json is Map && json['code'] == 200 && json['data'] != null) {
        return PresenceSnapshot.fromDynamic(json['data']);
      }
      return null;
    } catch (e) {
      print('在线心跳失败: $e');
      return null;
    }
  }

  /// 只读在线人数（不写入活跃记录）。
  Future<PresenceSnapshot?> fetchPresenceStats({
    required String scene,
    int targetID = 0,
  }) async {
    if (token.isEmpty) return null;

    final uri = Uri.parse('$_baseUrl/auth/presence/stats').replace(
      queryParameters: <String, String>{
        'scene': scene,
        if (scene != 'home' && targetID > 0) 'targetID': targetID.toString(),
      },
    );

    try {
      final response = await _client.get(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      if (response.statusCode != 200) return null;
      final dynamic json = jsonDecode(response.body);
      if (json is Map && json['code'] == 200 && json['data'] != null) {
        return PresenceSnapshot.fromDynamic(json['data']);
      }
      return null;
    } catch (e) {
      print('获取在线人数失败: $e');
      return null;
    }
  }

  /// 获取动态小程序列表（后端沿用 `/auth/workbench/apps` 数据集）。
  /// 接口本身不要求登录，带上 token 也无妨。
  Future<List<MiniProgramAppItem>> getMiniProgramApps() async {
    final uri = Uri.parse('$_baseUrl/auth/workbench/apps');

    try {
      final response = await _client.get(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode != 200) return [];

      final dynamic decoded = jsonDecode(response.body);
      // 后端直接返回数组；兼容 response.Response 包装成 {data: [...]} 的情况。
      final List<dynamic> list;
      if (decoded is List) {
        list = decoded;
      } else if (decoded is Map && decoded['data'] is List) {
        list = decoded['data'] as List;
      } else {
        return [];
      }

      return list
          .whereType<Map>()
          .map((e) => MiniProgramAppItem.fromJson(Map<String, dynamic>.from(e)))
          .where((app) => app.name.isNotEmpty && app.target.isNotEmpty)
          .toList();
    } catch (e) {
      print('获取工作台应用失败: $e');
      return [];
    }
  }
}
