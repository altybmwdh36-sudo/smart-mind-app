import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../services/video_service.dart';

class VideoPlayerPage extends StatefulWidget {
  const VideoPlayerPage({super.key, required this.videos, required this.initialIndex});
  final List<SmartVideo> videos;
  final int initialIndex;
  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  VideoPlayerController? _fileController;
  YoutubePlayerController? _youtubeController;
  late int _index;
  late final PageController _pageController;
  String? _error;
  bool _loading = true;
  int _loadToken = 0;

  SmartVideo get _video => widget.videos[_index];
  bool get _isYoutube => _video.sourceName == 'YouTube';

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.videos.length - 1).toInt();
    _pageController = PageController(initialPage: _index);
    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    final token = ++_loadToken;
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      if (_isYoutube) {
        final id = _video.id.replaceFirst('YouTube:', '');
        final controller = YoutubePlayerController.fromVideoId(
          videoId: id,
          autoPlay: true,
          params: const YoutubePlayerParams(
            showControls: true,
            showFullscreenButton: true,
            interfaceLanguage: 'ar',
            strictRelatedVideos: true,
            origin: 'https://www.youtube-nocookie.com',
          ),
        );
        if (!mounted || token != _loadToken) { controller.close(); return; }
        _youtubeController = controller;
        setState(() => _loading = false);
      } else {
        final controller = VideoPlayerController.networkUrl(Uri.parse(_video.videoUrl));
        _fileController = controller;
        await controller.initialize();
        if (!mounted || token != _loadToken) { await controller.dispose(); return; }
        await controller.setLooping(false);
        await controller.play();
        if (mounted && token == _loadToken) setState(() => _loading = false);
      }
    } catch (_) {
      if (mounted && token == _loadToken) setState(() {
        _loading = false;
        _error = 'تعذّر تشغيل هذا الفيديو. اسحب للأعلى أو للأسفل للانتقال إلى فيديو آخر.';
      });
    }
  }

  Future<void> _changeVideo(int nextIndex) async {
    if (nextIndex < 0 || nextIndex >= widget.videos.length || nextIndex == _index) return;
    _loadToken++;
    final oldFile = _fileController;
    final oldYoutube = _youtubeController;
    _fileController = null;
    _youtubeController = null;
    setState(() { _index = nextIndex; _loading = true; _error = null; });
    await oldFile?.dispose();
    oldYoutube?.close();
    if (mounted) await _initializeVideo();
  }

  @override
  void dispose() {
    _loadToken++;
    _pageController.dispose();
    _fileController?.dispose();
    _youtubeController?.close();
    super.dispose();
  }

  Widget _player() {
    if (_error != null) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(_error!, style: const TextStyle(color: Colors.white), textAlign: TextAlign.center),
      ));
    }
    if (_loading) return const Center(child: CircularProgressIndicator(color: Colors.white));
    if (_isYoutube && _youtubeController != null) {
      return YoutubePlayer(controller: _youtubeController!, aspectRatio: 16 / 9);
    }
    final controller = _fileController;
    if (controller == null || !controller.value.isInitialized) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }
    return AspectRatio(
      aspectRatio: controller.value.aspectRatio,
      child: VideoPlayer(controller),
    );
  }

  Widget _feedPage(int pageIndex) {
    final video = widget.videos[pageIndex];
    final isCurrent = pageIndex == _index;
    return Container(
      color: Colors.black,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: isCurrent
                      ? _player()
                      : const CircularProgressIndicator(color: Colors.white),
                ),
              ),
              const SizedBox(height: 18),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  video.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold),
                  textDirection: TextDirection.rtl,
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  '${video.sourceName} • ${pageIndex + 1} من ${widget.videos.length}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                  textDirection: TextDirection.rtl,
                ),
              ),
              if (video.description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    video.description,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                    textDirection: TextDirection.rtl,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.keyboard_arrow_up, color: Colors.white70),
                  SizedBox(width: 4),
                  Text('اسحب للأعلى أو للأسفل لتبديل الفيديو', style: TextStyle(color: Colors.white70, fontSize: 12)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: const Text('شاهد الفيديوهات'),
    ),
    body: PageView.builder(
      controller: _pageController,
      scrollDirection: Axis.vertical,
      itemCount: widget.videos.length,
      onPageChanged: _changeVideo,
      itemBuilder: (context, pageIndex) => _feedPage(pageIndex),
    ),
  );
}
