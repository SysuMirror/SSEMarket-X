import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';

/// 支持缓存的网络图片组件
/// 自动缓存网络图片到本地，下次加载时优先使用缓存
/// 加载完成后使用淡入效果显示
class CachedImage extends StatefulWidget {
  final String imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? placeholder;
  final Widget? errorWidget;
  final BorderRadius? borderRadius;
  final Duration fadeInDuration;
  final CacheCategory category;

  /// 显式指定解码尺寸（物理像素），不传时按 [width]/[height] * devicePixelRatio 自动缩小解码
  final int? cacheWidth;
  final int? cacheHeight;

  const CachedImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorWidget,
    this.borderRadius,
    this.fadeInDuration = const Duration(milliseconds: 300),
    this.category = CacheCategory.other,
    this.cacheWidth,
    this.cacheHeight,
  });

  @override
  State<CachedImage> createState() => _CachedImageState();
}

class _CachedImageState extends State<CachedImage>
    with SingleTickerProviderStateMixin {
  final MediaCacheService _cacheService = MediaCacheService();
  File? _cachedFile;
  bool _isLoading = true;
  bool _hasError = false;
  bool _hasRetriedCorruptFile = false;
  int _loadRequestId = 0;

  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: widget.fadeInDuration,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOutCubic,
    );
    _loadImage();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant CachedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _hasRetriedCorruptFile = false;
      _fadeController.reset();
      _loadImage();
    }
  }

  Future<void> _loadImage() async {
    final requestId = ++_loadRequestId;
    if (widget.imageUrl.trim().isEmpty) {
      setState(() {
        _hasError = true;
        _isLoading = false;
        _cachedFile = null;
      });
      return;
    }

    // Web 端直接使用网络图片，不缓存
    if (kIsWeb) {
      setState(() {
        _isLoading = false;
        _hasError = false;
        _cachedFile = null;
      });
      _fadeController.forward();
      return;
    }

    setState(() {
      _isLoading = true;
      _hasError = false;
      _cachedFile = null;
    });

    try {
      final file = await _cacheService.getOrDownload(
        widget.imageUrl,
        category: widget.category,
      );
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _cachedFile = file;
        _isLoading = false;
        _hasError = file == null;
      });
      if (file != null) {
        _fadeController.forward();
      }
    } catch (e) {
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _isLoading = false;
        _hasError = true;
      });
    }
  }

  void _handleDecodeError() {
    if (kIsWeb || _hasRetriedCorruptFile) return;
    _hasRetriedCorruptFile = true;
    final url = widget.imageUrl;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || widget.imageUrl != url) return;
      await _cacheService.deleteByUrl(url);
      if (!mounted || widget.imageUrl != url) return;
      _fadeController.reset();
      await _loadImage();
    });
  }

  static bool _isAnimatedUrl(String url) {
    try {
      final path = Uri.parse(url).path.toLowerCase();
      return path.endsWith('.gif') ||
          path.endsWith('.webp') ||
          path.endsWith('.apng');
    } catch (_) {
      final lower = url.toLowerCase();
      return lower.contains('.gif') ||
          lower.contains('.webp') ||
          lower.contains('.apng');
    }
  }

  static int? _clampDecode(int? value) {
    if (value == null) return null;
    if (value <= 0) return null;
    return value.clamp(1, 4096).toInt();
  }

  ({int? width, int? height}) _resolveDecodeSize(BuildContext context) {
    if (widget.cacheWidth != null || widget.cacheHeight != null) {
      return (
        width: _clampDecode(widget.cacheWidth),
        height: _clampDecode(widget.cacheHeight),
      );
    }
    if (_isAnimatedUrl(widget.imageUrl)) {
      return (width: null, height: null);
    }
    final dpr = MediaQuery.maybeOf(context)?.devicePixelRatio ?? 1.0;
    final logicalWidth = widget.width;
    final logicalHeight = widget.height;
    if (logicalWidth != null && logicalWidth.isFinite && logicalWidth > 0) {
      return (
        width: _clampDecode((logicalWidth * dpr).round()),
        height: null,
      );
    }
    if (logicalHeight != null && logicalHeight.isFinite && logicalHeight > 0) {
      return (
        width: null,
        height: _clampDecode((logicalHeight * dpr).round()),
      );
    }
    return (width: null, height: null);
  }

  @override
  Widget build(BuildContext context) {
    Widget child;

    if (_isLoading) {
      child = widget.placeholder ?? _buildPlaceholder(context);
    } else if (_hasError) {
      child = widget.errorWidget ?? _buildErrorWidget(context);
    } else if (kIsWeb) {
      // Web 端直接使用网络图片
      child = FadeTransition(
        opacity: _fadeAnimation,
        child: Image.network(
          widget.imageUrl,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          // Web：用 HTML <img> 渲染跨域图片，避免 CanvasKit fetch 被 CORS 拦截。
          webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
          errorBuilder: (context, error, stackTrace) {
            return widget.errorWidget ?? _buildErrorWidget(context);
          },
        ),
      );
    } else if (_cachedFile != null) {
      final decodeSize = _resolveDecodeSize(context);
      child = FadeTransition(
        opacity: _fadeAnimation,
        child: Image.file(
          _cachedFile!,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          cacheWidth: decodeSize.width,
          cacheHeight: decodeSize.height,
          errorBuilder: (context, error, stackTrace) {
            _handleDecodeError();
            return widget.errorWidget ?? _buildErrorWidget(context);
          },
        ),
      );
    } else {
      child = widget.errorWidget ?? _buildErrorWidget(context);
    }

    if (widget.borderRadius != null) {
      return ClipRRect(
        borderRadius: widget.borderRadius!,
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: child,
        ),
      );
    }

    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: child,
    );
  }

  Widget _buildPlaceholder(BuildContext context) {
    return Container(
      color: context.backgroundColor,
    );
  }

  Widget _buildErrorWidget(BuildContext context) {
    return Container(
      color: context.backgroundColor,
      child: Center(
        child: Icon(
          Icons.broken_image_outlined,
          color: context.textTertiaryColor,
          size: 24,
        ),
      ),
    );
  }
}

/// flutter_markdown 的 imageBuilder：让 Markdown 预览里的图片同样走本地磁盘缓存。
Widget cachedMarkdownImageBuilder(Uri uri, String? title, String? alt) {
  return CachedImage(
    imageUrl: uri.toString(),
    fit: BoxFit.contain,
    category: CacheCategory.post,
    errorWidget: const ColoredBox(
      color: Colors.transparent,
      child: Padding(
        padding: EdgeInsets.all(8),
        child: Icon(Icons.broken_image_outlined, size: 24),
      ),
    ),
  );
}
