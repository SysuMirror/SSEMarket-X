// 帖子音乐占位渲染测试。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sse_market_x/shared/components/markdown/latex_markdown.dart';

void main() {
  testWidgets('帖子里的 ::music 占位渲染为音乐卡片', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LatexMarkdown(data: '::music 47::'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('音频已失效'), findsOneWidget);
  });
}
