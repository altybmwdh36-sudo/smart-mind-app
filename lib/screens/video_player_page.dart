import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../services/video_service.dart';

class VideoPlayerPage extends StatefulWidget {
  const VideoPlayerPage({
    super.key,
    required this.videos,
    required this.initialIndex,
  });

  final List<SmartVideo> videos;
  final int initialIndex;

  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  VideoPlayerController? _controller;
  YoutubePlayerController? _youtubeController;
  late int _index;
  String? _error;
  bool _loading = true;
  int _loadToken = 0;

  SmartVideo get _video => widget.videos[_index];

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.videos.length - 1).toInt();
    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    final token = ++_loadToken;
    if (_video.youtubeVideoId != null) {
      _controller = null;
      _error = null;
      _youtubeController?.close();
      _youtubeController = YoutubePlayerController.fromVideoId(
        videoId: _video.youtubeVideoId!,
        autoPlay: true,
      );
      if (mounted) setState(() => _loading = false);
      return;
    }

    _youtubeController?.close();
    _youtubeController = null;
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(_video.videoUrl),
    );
    _controller = controller;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      await controller.initialize();
      if (!mounted || token != _loadToken) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(false);
      await controller.play();
      setState(() => _loading = false);
    } catch (_) {
      if (mounted && token == _loadToken) {
        setState(() {
          _loading = false;
          _error = 'تعذّر تشغيل هذا الفيديو. يمكنك الانتقال إلى الفيديو التالي.';
        });
      }
    }
  }

  Future<void> _changeVideo(int nextIndex) async {
    if (nextIndex < 0 || nextIndex >= widget.videos.length) return;
    final oldController = _controller;
    final oldYoutubeController = _youtubeController;
    setState(() => _index = nextIndex);
    await oldController?.dispose();
    oldYoutubeController?.close();
    if (mounted) await _initializeVideo();
  }

  @override
  void dispose() {
    _loadToken++;
    _controller?.dispose();
    _youtubeController?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('اكتشف وشاهد')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AspectRatio(
          aspectRatio: _controller?.value.isInitialized == true
              ? _controller!.value.aspectRatio
              : 16 / 9,
          child: _youtubeController != null
              ? YoutubePlayer(
                  controller: _youtubeController!,
                  aspectRatio: 16 / 9,
                )
              : Container(
            color: Colors.black,
            alignment: Alignment.center,
            child: _error != null
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                  )
                : _loading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : VideoPlayer(_controller!),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          _video.title,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text('${_video.sourceName} • مصدر الفيديو'),
        const SizedBox(height: 10),
        Text(_video.description),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton.filledTonal(
              tooltip: 'الفيديو السابق',
              onPressed: _index > 0 ? () => _changeVideo(_index - 1) : null,
              icon: const Icon(Icons.arrow_forward_rounded),
            ),
            Text('${_index + 1} من ${widget.videos.length}'),
            IconButton.filledTonal(
              tooltip: 'الفيديو التالي',
              onPressed: _index < widget.videos.length - 1
                  ? () => _changeVideo(_index + 1)
                  : null,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
          ],
        ),
        if (_controller?.value.isInitialized == true && !_loading)
          FilledButton.icon(
            onPressed: () => setState(() {
              _controller!.value.isPlaying
                  ? _controller!.pause()
                  : _controller!.play();
            }),
            icon: Icon(
              _controller!.value.isPlaying ? Icons.pause : Icons.play_arrow,
            ),
            label: Text(
              _controller!.value.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
            ),
          ),
        const SizedBox(height: 12),
        const Text(
          'المحتوى من مصدر عام ويجب التحقق من ملاءمته قبل اعتماده للنشر.',
          style: TextStyle(fontSize: 12, color: Colors.black54),
        ),
      ],
    ),
  );
}
