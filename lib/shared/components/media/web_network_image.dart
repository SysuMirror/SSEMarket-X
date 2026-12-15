import 'package:flutter/material.dart';

import 'web_network_image_impl_stub.dart'
    if (dart.library.html) 'web_network_image_impl_html.dart' as impl;

/// 只在 Web 构建里用到的网络图片。
///
/// `Image.network` 的 `webHtmlElementStrategy` 是 Flutter 3.24 才有的参数，
/// 而鸿蒙还在 3.22，所以带不带该参数的写法按构建目标分开。
class WebNetworkImage extends StatelessWidget {
  const WebNetworkImage(
    this.url, {
    super.key,
    this.width,
    this.height,
    this.fit,
    this.errorBuilder,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context) {
    return impl.buildWebNetworkImage(
      url: url,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: errorBuilder,
    );
  }
}
