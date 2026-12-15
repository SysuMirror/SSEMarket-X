import 'package:flutter/material.dart';

Widget buildWebNetworkImage({
  required String url,
  double? width,
  double? height,
  BoxFit? fit,
  ImageErrorWidgetBuilder? errorBuilder,
}) {
  // 优先用 HTML <img> 渲染跨域图片，避免 CanvasKit fetch 被 CORS 拦截。
  return Image.network(
    url,
    width: width,
    height: height,
    fit: fit,
    webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
    errorBuilder: errorBuilder,
  );
}
