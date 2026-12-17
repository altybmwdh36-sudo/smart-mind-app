import 'package:flutter/material.dart';

/// Displays a video thumbnail using the thumbnail's own dimensions.
/// The 16:9 fallback is used only when no usable thumbnail is available.
class SmartVideoThumbnail extends StatefulWidget {
  const SmartVideoThumbnail({
    super.key,
    required this.fallback,
    this.url,
    this.aspectRatio,
    this.overlay,
    this.borderColor = const Color(0xFF16A68A),
    this.borderWidth = 1.4,
    this.radius = 16,
  });

  final String? url;
  final double? aspectRatio;
  final Widget fallback;
  final Widget? overlay;
  final Color borderColor;
  final double borderWidth;
  final double radius;

  @override
  State<SmartVideoThumbnail> createState() => _SmartVideoThumbnailState();
}

class _SmartVideoThumbnailState extends State<SmartVideoThumbnail> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  double _aspectRatio = 16 / 9;

  @override
  void initState() {
    super.initState();
    _aspectRatio = _validRatio(widget.aspectRatio) ?? 16 / 9;
    _resolveThumbnail();
  }

  @override
  void didUpdateWidget(covariant SmartVideoThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.aspectRatio != widget.aspectRatio) {
      _aspectRatio = _validRatio(widget.aspectRatio) ?? 16 / 9;
    }
    if (oldWidget.url != widget.url) _resolveThumbnail();
  }

  void _resolveThumbnail() {
    _stream?.removeListener(_listener!);
    _stream = null;
    _listener = null;
    final url = widget.url?.trim() ?? '';
    if (url.isEmpty) {
      if (mounted && widget.aspectRatio == null) setState(() => _aspectRatio = 16 / 9);
      return;
    }
    final stream = NetworkImage(url).resolve(const ImageConfiguration());
    final listener = ImageStreamListener((image, _) {
      final width = image.image.width.toDouble();
      final height = image.image.height.toDouble();
      if (width <= 0 || height <= 0) return;
      if (widget.aspectRatio != null) return;
      final ratio = width / height;
      if (!ratio.isFinite || ratio < 0.35 || ratio > 3.2) return;
      if (mounted && (_aspectRatio - ratio).abs() > 0.01) {
        setState(() => _aspectRatio = ratio);
      }
    }, onError: (_, __) {});
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  @override
  void dispose() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    super.dispose();
  }

  double? _validRatio(double? ratio) =>
      ratio != null && ratio.isFinite && ratio >= 0.35 && ratio <= 3.2
          ? ratio : null;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: _aspectRatio,
    child: Container(
      decoration: BoxDecoration(
        color: const Color(0xFFE8F0EC),
        border: Border.all(color: widget.borderColor, width: widget.borderWidth),
        borderRadius: BorderRadius.circular(widget.radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (widget.url?.trim().isNotEmpty == true)
            Image.network(
              widget.url!,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => widget.fallback,
            )
          else
            widget.fallback,
          if (widget.overlay != null) widget.overlay!,
        ],
      ),
    ),
  );
}
