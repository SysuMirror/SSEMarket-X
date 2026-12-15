import 'package:flutter/material.dart';

Widget buildWebNetworkImage({
  required String url,
  double? width,
  double? height,
  BoxFit? fit,
  ImageErrorWidgetBuilder? errorBuilder,
}) {
  return Image.network(
    url,
    width: width,
    height: height,
    fit: fit,
    errorBuilder: errorBuilder,
  );
}
