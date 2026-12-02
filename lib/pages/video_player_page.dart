import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../models/video_result.dart';

class VideoPlayerPage extends StatefulWidget {
  const VideoPlayerPage({super.key, required this.video});

  final VideoResult video;

  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  VideoPlayerController? _mediaController;
  YoutubePlayerController? _youtubeController;
  String? _error;

  bool get _isYoutube => widget.video.source.toLowerCase().contains('youtube');

  @override
  void initState() {
    super.initState();
    if (_isYoutube) {
      final uri = Uri.tryParse(widget.video.videoUrl);
      final id = uri?.queryParameters['v'] ??
          (uri?.host == 'youtu.be' && (uri?.pathSegments.isNotEmpty ?? false) ? uri!.pathSegments.first : null);
      if (id == null || id.isEmpty) {
        _error = 'تعذر تحديد معرّف فيديو YouTube.';
      } else {
        _youtubeController = YoutubePlayerController.fromVideoId(
          videoId: id,
          autoPlay: true,
          params: const YoutubePlayerParams(
            showFullscreenButton: true,
            showControls: true,
          ),
        );
      }
    } else {
      _initializeMedia();
    }
  }

  Future<void> _initializeMedia() async {
    final uri = Uri.tryParse(widget.video.videoUrl);
    if (uri == null || uri.scheme != 'https' && uri.scheme != 'http') {
      setState(() => _error = 'رابط الفيديو غير صالح.');
      return;
    }
    try {
      final controller = VideoPlayerController.networkUrl(uri);
      _mediaController = controller;
      await controller.initialize();
      if (!mounted) return;
      await controller.setLooping(false);
      await controller.play();
      setState(() {});
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تشغيل الفيديو. قد يكون الرابط غير متاح أو لا يدعم التشغيل المباشر.');
    }
  }

  @override
  void dispose() {
    _mediaController?.dispose();
    _youtubeController?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = _mediaController;
    return Scaffold(
      appBar: AppBar(title: Text(widget.video.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: DecoratedBox(
              decoration: const BoxDecoration(color: Colors.black),
              child: _error != null
                  ? Center(child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                    ))
                  : _isYoutube
                      ? (_youtubeController == null
                          ? const Center(child: CircularProgressIndicator())
                          : YoutubePlayer(controller: _youtubeController!))
                      : media == null || !media.value.isInitialized
                          ? const Center(child: CircularProgressIndicator())
                          : Stack(
                              alignment: Alignment.bottomCenter,
                              children: [
                                Center(child: AspectRatio(
                                  aspectRatio: media.value.aspectRatio,
                                  child: VideoPlayer(media),
                                )),
                                VideoProgressIndicator(media, allowScrubbing: true),
                                Positioned(
                                  bottom: 12,
                                  child: IconButton.filled(
                                    onPressed: () => setState(() {
                                      media.value.isPlaying ? media.pause() : media.play();
                                    }),
                                    icon: Icon(media.value.isPlaying ? Icons.pause : Icons.play_arrow),
                                  ),
                                ),
                              ],
                            ),
            ),
          ),
          const SizedBox(height: 16),
          Text(widget.video.title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text('المصدر: ${widget.video.source}'),
          if (widget.video.description.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(widget.video.description),
          ],
          if (widget.video.license?.isNotEmpty == true) ...[
            const SizedBox(height: 8),
            Text('الترخيص: ${widget.video.license}'),
          ],
          if (widget.video.sourcePageUrl?.isNotEmpty == true) ...[
            const SizedBox(height: 8),
            SelectableText('صفحة المصدر: ${widget.video.sourcePageUrl}'),
          ],
        ],
      ),
    );
  }
}
