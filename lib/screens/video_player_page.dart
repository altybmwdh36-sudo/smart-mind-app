import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../services/video_service.dart';
import '../widgets/video_social_actions.dart';

const _screenNavy = Color(0xFF0B1426);
const _pink = Color(0xFFE96AA8);
const _turquoise = Color(0xFF35C9C5);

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
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _turquoise));
    }
    if (_isYoutube && _youtubeController != null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          // Fill the available portrait/landscape viewport without letterboxing.
          // Keep the YouTube frame at 16:9 and crop only the overflow, like BoxFit.cover.
          const videoRatio = 16 / 9;
          final viewportWidth = constraints.maxWidth;
          final viewportHeight = constraints.maxHeight;
          final playerWidth = viewportWidth > viewportHeight * videoRatio
              ? viewportWidth
              : viewportHeight * videoRatio;
          final playerHeight = playerWidth / videoRatio;
          return ClipRect(
            child: Center(
              child: SizedBox(
                width: playerWidth,
                height: playerHeight,
                child: YoutubePlayer(
                  controller: _youtubeController!,
                  aspectRatio: videoRatio,
                ),
              ),
            ),
          );
        },
      );
    }
    final controller = _fileController;
    if (controller == null || !controller.value.isInitialized) {
      return const Center(child: CircularProgressIndicator(color: _turquoise));
    }
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          // Cover the full frame while preserving the source aspect ratio.
          // Only excess edges are cropped, removing letterbox bars.
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: controller.value.size.width,
              height: controller.value.size.height,
              child: VideoPlayer(controller),
            ),
          ),
          ValueListenableBuilder<VideoPlayerValue>(
            valueListenable: controller,
            builder: (context, value, child) => AnimatedOpacity(
              opacity: value.isPlaying ? 0 : 1,
              duration: const Duration(milliseconds: 180),
              child: IgnorePointer(
                ignoring: value.isPlaying,
                child: IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: .58),
                    foregroundColor: Colors.white,
                    iconSize: 42,
                  ),
                  onPressed: controller.play,
                  icon: const Icon(Icons.play_arrow_rounded),
                ),
              ),
            ),
          ),
          Positioned(
            left: 10,
            right: 10,
            bottom: 8,
            child: VideoProgressIndicator(
              controller,
              allowScrubbing: true,
              colors: const VideoProgressColors(
                playedColor: _turquoise,
                bufferedColor: Colors.white38,
                backgroundColor: Colors.white24,
              ),
            ),
          ),
          Positioned(
            right: 8,
            bottom: 18,
            child: ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: controller,
              builder: (context, value, child) => IconButton(
                tooltip: value.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
                onPressed: () => value.isPlaying ? controller.pause() : controller.play(),
                color: Colors.white,
                icon: Icon(value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _framedPlayer() {
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        width: constraints.maxWidth,
        height: constraints.maxHeight,
        child: Container(
          padding: const EdgeInsets.all(1.4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_pink, _turquoise],
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: ColoredBox(
              color: Colors.black,
              child: _player(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _feedPage(int pageIndex) {
    final video = widget.videos[pageIndex];
    final isCurrent = pageIndex == _index;
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Immersive video surface: no card, border, SafeArea, or side padding.
          if (isCurrent) _player()
          else const Center(child: CircularProgressIndicator(color: _turquoise)),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  children: [
                    IconButton.filledTonal(
                      tooltip: 'رجوع',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                      style: IconButton.styleFrom(backgroundColor: Colors.black45),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .58),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: _turquoise.withValues(alpha: .8)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.play_circle_fill_rounded, color: _turquoise, size: 18),
                          const SizedBox(width: 6),
                          Text(
                            video.sourceName,
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${pageIndex + 1}/${widget.videos.length}',
                      style: const TextStyle(color: Colors.white, fontSize: 11, shadows: [Shadow(color: Colors.black, blurRadius: 5)]),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 34, 18, 12),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xD9000000)],
                  ),
                ),
                child: Text(
                  video.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  textDirection: TextDirection.rtl,
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold, shadows: [Shadow(color: Colors.black87, blurRadius: 6)]),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _screenNavy,
    body: PageView.builder(
      controller: _pageController,
      scrollDirection: Axis.vertical,
      itemCount: widget.videos.length,
      onPageChanged: _changeVideo,
      itemBuilder: (context, pageIndex) => _feedPage(pageIndex),
    ),
  );
}
