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

  Future<void> _seekBy(Duration offset) async {
    if (_isYoutube) {
      final controller = _youtubeController;
      if (controller == null) return;
      try {
        final current = await controller.currentTime;
        final duration = await controller.duration;
        final target = (current + offset.inSeconds)
            .clamp(0.0, duration > 0 ? duration : double.infinity)
            .toDouble();
        await controller.seekTo(seconds: target, allowSeekAhead: true);
      } catch (_) {
        // Ignore seek requests while the YouTube player is initializing/closing.
      }
      return;
    }

    final controller = _fileController;
    if (controller == null || !controller.value.isInitialized) return;
    final target = controller.value.position + offset;
    final clamped = target < Duration.zero
        ? Duration.zero
        : target > controller.value.duration
            ? controller.value.duration
            : target;
    await controller.seekTo(clamped);
  }

  Widget _seekControl({required bool forward}) {
    return Positioned(
      left: forward ? null : 8,
      right: forward ? 8 : null,
      top: 0,
      bottom: 0,
      child: Center(
        child: IconButton.filled(
          tooltip: forward ? 'تقديم 10 ثوانٍ' : 'رجوع 10 ثوانٍ',
          style: IconButton.styleFrom(
            backgroundColor: Colors.black.withValues(alpha: .48),
            foregroundColor: Colors.white,
            iconSize: 30,
            padding: const EdgeInsets.all(10),
          ),
          onPressed: () => _seekBy(Duration(seconds: forward ? 10 : -10)),
          icon: Icon(
            forward ? Icons.forward_10_rounded : Icons.replay_10_rounded,
          ),
        ),
      ),
    );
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
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    YoutubePlayer(
                      controller: _youtubeController!,
                      aspectRatio: videoRatio,
                    ),
                    _seekControl(forward: false),
                    _seekControl(forward: true),
                  ],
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
          _seekControl(forward: false),
          _seekControl(forward: true),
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
    return Container(
      color: _screenNavy,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'رجوع',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                  ),
                  const Expanded(
                    child: Text(
                      'SMART MIND',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 1.1),
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    child: Center(
                      child: Text(
                        '${pageIndex + 1}/${widget.videos.length}',
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                child: isCurrent
                    ? _framedPlayer()
                    : const Center(child: CircularProgressIndicator(color: _turquoise)),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x000B1426), Color(0xFF101D32)],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    video.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold, height: 1.35),
                    textDirection: TextDirection.rtl,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'اسحب للتنقل بين الفيديوهات',
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                    textDirection: TextDirection.rtl,
                  ),
                  if (video.description.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      video.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: Color(0xFFD5DCE8), fontSize: 12, height: 1.35),
                      textDirection: TextDirection.rtl,
                    ),
                  ],
                  const SizedBox(height: 8),
                  VideoSocialActions(
                    videoKey: video.id,
                    videoTitle: video.title,
                    videoUrl: video.videoUrl,
                    downloadable: video.sourceName == 'SMART MIND',
                    channelId: video.channelId,
                    channelName: video.channelName,
                  ),
                ],
              ),
            ),
          ],
        ),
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
