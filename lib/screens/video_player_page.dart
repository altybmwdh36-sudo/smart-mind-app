import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../services/video_service.dart';
import '../widgets/video_social_actions.dart';
import 'smart_mind_features_screen.dart';

const _screenNavy = Color(0xFF071525);
const _stageNavy = Color(0xFF10283A);
const _turquoise = Color(0xFF00D9D0);
const _turquoiseGlow = Color(0xFF65F5E8);
const _gold = Color(0xFFD6B76C);

class VideoPlayerPage extends StatefulWidget {
  const VideoPlayerPage({
    super.key,
    required this.videos,
    required this.initialIndex,
    this.onLoadMore,
    this.embedded = false,
  });
  final List<SmartVideo> videos;
  final int initialIndex;
  final Future<List<SmartVideo>> Function()? onLoadMore;
  final bool embedded;
  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  VideoPlayerController? _fileController;
  YoutubePlayerController? _youtubeController;
  late int _index;
  late final PageController _pageController;
  late List<SmartVideo> _videos;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  bool _loading = true;
  int _loadToken = 0;

  SmartVideo get _video => _videos[_index];
  bool get _isYoutube => _video.sourceName == 'YouTube';

  @override
  void initState() {
    super.initState();
    _videos = List<SmartVideo>.of(widget.videos);
    _hasMore = widget.onLoadMore != null;
    _index = widget.initialIndex.clamp(0, _videos.length - 1).toInt();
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

  Future<void> _loadMoreVideos() async {
    final loader = widget.onLoadMore;
    if (!_hasMore || _loadingMore || loader == null) return;
    setState(() => _loadingMore = true);
    try {
      final next = await loader();
      if (!mounted) return;
      final known = _videos.map((video) => video.id).toSet();
      final added = next.where((video) => known.add(video.id)).toList();
      setState(() {
        _videos.addAll(added);
        _hasMore = added.isNotEmpty;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _changeVideo(int nextIndex) async {
    if (nextIndex < 0 || nextIndex >= _videos.length || nextIndex == _index) return;
    _loadToken++;
    final oldFile = _fileController;
    final oldYoutube = _youtubeController;
    _fileController = null;
    _youtubeController = null;
    setState(() { _index = nextIndex; _loading = true; _error = null; });
    await oldFile?.dispose();
    oldYoutube?.close();
    if (mounted) {
      await _initializeVideo();
      if (nextIndex >= _videos.length - 3) _loadMoreVideos();
    }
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
            backgroundColor: const Color(0xCC102D3D),
            foregroundColor: _turquoiseGlow,
            iconSize: 31,
            padding: const EdgeInsets.all(11),
            side: const BorderSide(color: Color(0xAA65F5E8), width: 1),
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

  // A soft, blurred extension of the video's own thumbnail fills the unused
  // stage area while the original video remains fully visible and uncropped.
  Widget _cinematicBackdrop() {
    final thumbnail = _video.thumbnailUrl;
    if (thumbnail == null || thumbnail.isEmpty) {
      return const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF10283A), Color(0xFF071525), Color(0xFF18394A)],
          ),
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Image.network(
            thumbnail,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const ColoredBox(color: _stageNavy),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(color: Color(0x99071525)),
        ),
      ],
    );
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
          // Fit the complete 16:9 video inside the available viewport without cropping.
          const videoRatio = 16 / 9;
          final viewportWidth = constraints.maxWidth;
          final viewportHeight = constraints.maxHeight;
          final playerWidth = widget.embedded
              ? viewportHeight * videoRatio
              : (viewportWidth / viewportHeight > videoRatio
                  ? viewportHeight * videoRatio
                  : viewportWidth);
          final playerHeight = playerWidth / videoRatio;
          return ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                _cinematicBackdrop(),
                Center(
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
              ],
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
          _cinematicBackdrop(),
          // Preserve the complete source frame and its original aspect ratio.
          FittedBox(
            fit: widget.embedded ? BoxFit.cover : BoxFit.contain,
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
          padding: const EdgeInsets.all(2.2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(23),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_turquoiseGlow, _turquoise, _gold],
              stops: [0, .58, 1],
            ),
            boxShadow: const [
              BoxShadow(color: Color(0x5535E7DE), blurRadius: 24, spreadRadius: 1),
              BoxShadow(color: Color(0x334D9CB8), blurRadius: 42, offset: Offset(0, 12)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(21),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF071522), _stageNavy, Color(0xFF081522)],
                ),
              ),
              child: _player(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _reelsFeedPage(int pageIndex) {
    final video = _videos[pageIndex];
    final isCurrent = pageIndex == _index;
    return Container(
      color: _screenNavy,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (isCurrent) _player()
          else const Center(child: CircularProgressIndicator(color: _turquoise)),
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x99071525),
                      Colors.transparent,
                      Colors.transparent,
                      Color(0xEE071525),
                    ],
                    stops: [0, .22, .55, 1],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('لك', style: TextStyle(
                      color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
                    const SizedBox(width: 22),
                    Text('المتابَعون', style: TextStyle(
                      color: Colors.white.withValues(alpha: .68),
                      fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 14),
                    Container(width: 4, height: 4, decoration: const BoxDecoration(
                      color: _turquoiseGlow, shape: BoxShape.circle)),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: 7,
            bottom: 118,
            child: VideoSocialActions(
              videoKey: video.id,
              videoTitle: video.title,
              videoUrl: video.videoUrl,
              downloadable: video.sourceName == 'SMART MIND',
              channelId: video.channelId,
              channelName: video.channelName,
              vertical: true,
            ),
          ),
          Positioned(
            left: 14,
            right: 76,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if ((video.channelName ?? '').isNotEmpty)
                    Text('@${video.channelName}', maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white,
                        fontSize: 13, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  Text(video.title, maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: Colors.white,
                      fontSize: 15, fontWeight: FontWeight.w900, height: 1.3)),
                  if (video.description.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(video.description, maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: Colors.white70,
                        fontSize: 11, height: 1.3)),
                  ],
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _turquoiseGlow,
                          side: const BorderSide(color: _turquoise),
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        ),
                        onPressed: () => SmartMindFeatures.showBeyondVideo(
                          context, title: video.title, description: video.description),
                        icon: const Icon(Icons.auto_awesome, size: 15),
                        label: const Text('ما وراء الفيديو'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _gold,
                          side: const BorderSide(color: _gold),
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        ),
                        onPressed: () async {
                          final added = await SmartMindFeatures.saveVideo(
                            id: video.id, title: video.title, url: video.videoUrl,
                            description: video.description,
                            thumbnail: video.thumbnailUrl ?? '');
                          if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(added
                              ? 'أُضيف الفيديو إلى مكتبة المعرفة.'
                              : 'الفيديو محفوظ مسبقاً في مكتبتك.')));
                        },
                        icon: const Icon(Icons.bookmark_add_outlined, size: 15),
                        label: const Text('حفظ'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_error != null)
            Center(child: Padding(
              padding: const EdgeInsets.all(28),
              child: Text(_error!, textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white)),
            )),
        ],
      ),
    );
  }

  Widget _feedPage(int pageIndex) {
    if (widget.embedded) return _reelsFeedPage(pageIndex);
    final video = _videos[pageIndex];
    final isCurrent = pageIndex == _index;
    return Container(
      color: _screenNavy,
      child: SafeArea(
        child: Column(
          children: [
            if (!widget.embedded)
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
                        '${pageIndex + 1}/${_videos.length}',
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
                  colors: [Color(0x0010283A), Color(0xFF10283A), Color(0xFF091A2A)],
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
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _turquoiseGlow,
                          side: const BorderSide(color: _turquoise),
                        ),
                        onPressed: () => SmartMindFeatures.showBeyondVideo(
                          context, title: video.title, description: video.description,
                        ),
                        icon: const Icon(Icons.auto_awesome, size: 17),
                        label: const Text('ما وراء الفيديو'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _gold,
                          side: const BorderSide(color: _gold),
                        ),
                        onPressed: () async {
                          final added = await SmartMindFeatures.saveVideo(
                            id: video.id, title: video.title, url: video.videoUrl,
                            description: video.description,
                            thumbnail: video.thumbnailUrl ?? '',
                          );
                          if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(added
                              ? 'أُضيف الفيديو إلى مكتبة المعرفة.'
                              : 'الفيديو محفوظ مسبقاً في مكتبتك.')),
                          );
                        },
                        icon: const Icon(Icons.bookmark_add_outlined, size: 17),
                        label: const Text('إلى مكتبتي'),
                      ),
                    ],
                  ),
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
      itemCount: _videos.length,
      onPageChanged: _changeVideo,
      itemBuilder: (context, pageIndex) => _feedPage(pageIndex),
    ),
  );
}
