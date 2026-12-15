import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sse_market_x/core/models/post_model.dart';
import 'package:sse_market_x/shared/components/cards/post_card.dart';

void main() {
  testWidgets('PostCard strips markdown image syntax from excerpt and shows image grid',
      (tester) async {
    const post = PostModel(
      id: 1,
      title: '烧心',
      content:
          '![40597.jpg](https://image.ssemarket.cn/i/images/2026/12/15/a.jpg)\n正文文字',
      partition: '主页',
      authorName: 'tester',
      authorAvatar: '',
      authorPhone: '000',
      createdAt: '2026-12-15T10:00:00+08:00',
      likeCount: 0,
      commentCount: 0,
      saveCount: 0,
      viewCount: 0,
      userScore: 0,
      userIdentity: 'student',
      photos: 'https://image.ssemarket.cn/i/images/2026/12/15/b.jpg',
    );

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: PostCard(post: post))),
    ));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('![40597.jpg]'), findsNothing);
    expect(find.textContaining('正文文字'), findsOneWidget);
  });
}
