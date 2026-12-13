import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../services/video_service.dart';
import '../widgets/video_social_actions.dart';
import 'smart_mind_features_screen.dart';

const _screenNavy = Color(0xFF071D1B);
const _turquoise = Color(0xFF16A68A);
const _turquoiseGlow = Color(0xFF16A68A);
const _gold = Color(0xFFD6B66C);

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

class _VideoPlayerPageState extends State<VideoPlayerPage> with WidgetsBindingObserver {
  VideoPlayerController? _fileController;
  YoutubePlayerController? _youtubeController;
  StreamSubscription<YoutubePlayerValue>? _youtubeStateSubscription;
  StreamSubscription<Duration>? _youtubePositionSubscription;
  bool _lastYoutubeWasPlaying = false;
  bool _rotationRestorePending = false;
  late int _index;
  late final PageController _pageController;
  late List<SmartVideo> _videos;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  bool _loading = true;
  int _loadToken = 0;
  bool _resumeFileAfterLifecycle = false;
  Duration _filePositionBeforeLifecycle = Duration.zero;
  bool _resumeYoutubeAfterLifecycle = false;
  double _youtubePositionBeforeLifecycle = 0;
  Timer? _rotationRestoreTimer;
  bool _playbackRestoreInProgress = false;
  bool _playbackRestorePending = false;
  int _rotationGeneration = 0;
  bool _rotationWasPlaying = false;
  bool _lastFileWasPlaying = false;
  bool _userPausedFile = false;
  Duration _lastFilePosition = Duration.zero;
  double _playbackSpeed = 1.0;
  bool _muted = false;

  SmartVideo get _video => _videos[_index];
  bool get _isYoutube => _video.sourceName == 'YouTube';

  @override
  void initState() {
    super.initState();
    if (!widget.embedded) WidgetsBinding.instance.addObserver(this);
    _videos = List<SmartVideo>.of(widget.videos);
    _hasMore = widget.onLoadMore != null;
    _index = widget.initialIndex.clamp(0, _videos.length - 1).toInt();
    _pageController = PageController(initialPage: _index);
    _initializeVideo();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.embedded) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      unawaited(_capturePlaybackBeforeInterruption());
    } else if (state == AppLifecycleState.resumed) {
      // Rotation has its own settled-layout restore; avoid racing it with
      // the generic app-resume restore.
      if (_rotationRestorePending) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_restorePlaybackAfterInterruption());
      });
    }
  }

  @override
  void didChangeMetrics() {
    if (widget.embedded) return;
    final generation = ++_rotationGeneration;
    _rotationRestorePending = true;
    _rotationRestoreTimer?.cancel();

    // Save the last confirmed playing state as well as the current position.
    // Android can pause the native surface before Flutter reports new metrics.
    final file = _fileController;
    if (file != null && file.value.isInitialized) {
      _rotationWasPlaying =
          file.value.isPlaying || (_lastFileWasPlaying && !_userPausedFile);
      _filePositionBeforeLifecycle =
          file.value.isPlaying ? file.value.position : _lastFilePosition;
      _resumeFileAfterLifecycle = _rotationWasPlaying;
    }
    if (_lastYoutubeWasPlaying) {
      _resumeYoutubeAfterLifecycle = true;
    }

    // Start the settled-layout timer immediately. Reading the YouTube iframe's
    // currentTime can stall while Android is resizing its WebView; waiting for
    // that platform call here previously prevented the resume timer from being
    // scheduled at all. The position stream already keeps a recent checkpoint.
    final youtube = _youtubeController;
    if (youtube != null) unawaited(_captureYoutubePlayback(youtube));

    _rotationRestoreTimer = Timer(const Duration(milliseconds: 700), () {
      if (!mounted || generation != _rotationGeneration) return;
      if (_fileController != null && !_isYoutube) {
        unawaited(_rebuildFileControllerAfterRotation(generation));
      } else {
        unawaited(_restorePlaybackAfterInterruption());
      }
    });
  }

  void _trackFilePlayback(VideoPlayerController controller) {
    if (widget.embedded) return;
    controller.addListener(() {
      if (!mounted || !identical(controller, _fileController)) return;
      final value = controller.value;
      if (!value.isInitialized) return;
      _lastFilePosition = value.position;
      if (value.isPlaying) {
        _lastFileWasPlaying = true;
        _userPausedFile = false;
      }
    });
  }

  Future<void> _playFile(VideoPlayerController controller) async {
    _userPausedFile = false;
    _lastFileWasPlaying = true;
    await controller.play();
  }

  Future<void> _pauseFile(VideoPlayerController controller) async {
    _userPausedFile = true;
    _lastFileWasPlaying = false;
    if (controller.value.isInitialized) {
      _lastFilePosition = controller.value.position;
    }
    await controller.pause();
  }

  Future<void> _capturePlaybackBeforeInterruption() async {
    final file = _fileController;
    if (file != null && file.value.isInitialized &&
        (file.value.isPlaying || (_lastFileWasPlaying && !_userPausedFile))) {
      _filePositionBeforeLifecycle =
          file.value.isPlaying ? file.value.position : _lastFilePosition;
      _resumeFileAfterLifecycle = true;
    }
    final youtube = _youtubeController;
    if (youtube != null) await _captureYoutubePlayback(youtube);
  }

  void _watchYoutubePlayback(YoutubePlayerController controller) {
    if (widget.embedded) return;
    _youtubeStateSubscription?.cancel();
    _youtubePositionSubscription?.cancel();
    _lastYoutubeWasPlaying = false;
    _resumeYoutubeAfterLifecycle = false;
    _youtubeStateSubscription = controller.listen((value) {
      if (!mounted || !identical(controller, _youtubeController)) return;
      if (value.playerState == PlayerState.playing) {
        _lastYoutubeWasPlaying = true;
      } else if (value.playerState == PlayerState.paused ||
          value.playerState == PlayerState.ended) {
        _lastYoutubeWasPlaying = false;
        // A pause caused by the orientation transition must not erase the
        // play intent captured immediately before the layout changes.
        if (!_rotationRestorePending) {
          _resumeYoutubeAfterLifecycle = false;
        }
      }
    });
    _youtubePositionSubscription = controller.getCurrentPositionStream(
      period: const Duration(milliseconds: 400),
    ).listen((position) {
      if (!mounted || !identical(controller, _youtubeController)) return;
      _youtubePositionBeforeLifecycle = position.inMilliseconds / 1000.0;
    });
  }

  Future<void> _captureYoutubePlayback(YoutubePlayerController controller) async {
    try {
      final state = await controller.playerState;
      if (state == PlayerState.playing) _lastYoutubeWasPlaying = true;
      if (identical(controller, _youtubeController) &&
          (state == PlayerState.playing ||
              (_rotationRestorePending && _lastYoutubeWasPlaying))) {
        _youtubePositionBeforeLifecycle = await controller.currentTime;
        _resumeYoutubeAfterLifecycle = true;
      }
    } catch (_) {
      // Keep the last position and play intent recorded by the state streams.
    }
  }

  // Recreate the native video surface after Android changes orientation.
  // Keeping the same controller can leave the texture detached on some devices.
  // The video URL and playback intent are retained; Reels are excluded.
  Future<void> _rebuildFileControllerAfterRotation(int generation) async {
    if (!mounted || widget.embedded || _isYoutube ||
        generation != _rotationGeneration) return;

    final oldController = _fileController;
    if (oldController == null) return;
    final savedPosition = _filePositionBeforeLifecycle;
    final shouldResume = _rotationWasPlaying && !_userPausedFile;
    final replacement = VideoPlayerController.networkUrl(
      Uri.parse(_video.videoUrl),
    );

    try {
      await replacement.initialize();
      if (!mounted || generation != _rotationGeneration ||
          !identical(oldController, _fileController)) {
        await replacement.dispose();
        return;
      }

      await replacement.setLooping(false);
      final duration = replacement.value.duration;
      final safePosition = duration > Duration.zero && savedPosition > duration
          ? duration
          : savedPosition;
      await replacement.seekTo(safePosition);

      if (shouldResume) {
        await replacement.play();
      } else {
        await replacement.pause();
      }

      if (!mounted || generation != _rotationGeneration ||
          !identical(oldController, _fileController)) {
        await replacement.dispose();
        return;
      }

      _fileController = replacement;
      _lastFilePosition = safePosition;
      _lastFileWasPlaying = shouldResume;
      _resumeFileAfterLifecycle = false;
      _rotationRestorePending = false;
      _trackFilePlayback(replacement);
      setState(() => _loading = false);
      await oldController.dispose();
    } catch (_) {
      await replacement.dispose();
      // Fall back to the existing controller's resume path if native
      // reinitialization is not supported for this stream/device.
      if (mounted && generation == _rotationGeneration) {
        unawaited(_restorePlaybackAfterInterruption());
      }
    }
  }

  Future<void> _restorePlaybackAfterInterruption() async {
    if (!mounted || widget.embedded) return;
    if (_playbackRestoreInProgress) {
      _playbackRestorePending = true;
      return;
    }

    _playbackRestoreInProgress = true;
    try {
      do {
        _playbackRestorePending = false;
        if (!mounted || widget.embedded) break;

        final file = _fileController;
        if (_resumeFileAfterLifecycle &&
            file != null && file.value.isInitialized) {
          final position = _filePositionBeforeLifecycle;
          try {
            await file.seekTo(position);
            await file.play();
            _lastFileWasPlaying = true;
            _userPausedFile = false;
            _lastFilePosition = position;
            _resumeFileAfterLifecycle = false;
          } catch (_) {
            // Keep the resume request: the native surface may not be ready yet.
          }
        }

        final youtube = _youtubeController;
        if (_resumeYoutubeAfterLifecycle && youtube != null) {
          final position = _youtubePositionBeforeLifecycle;
          try {
            await youtube.seekTo(seconds: position, allowSeekAhead: true);
            await youtube.playVideo();
            _lastYoutubeWasPlaying = true;
            _resumeYoutubeAfterLifecycle = false;
          } catch (_) {
            // Keep the resume request for the next settled layout/lifecycle event.
          }
        }
      } while (_playbackRestorePending && mounted);
    } finally {
      _rotationRestorePending = false;
      _playbackRestoreInProgress = false;
    }
  }

  Future<void> _initializeVideo() async {
    _playbackSpeed = 1.0;
    _muted = false;
    final token = ++_loadToken;
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      if (_isYoutube) {
        final id = _video.id.replaceFirst('YouTube:', '');
        final controller = YoutubePlayerController.fromVideoId(
          videoId: id,
          autoPlay: true,
          params: YoutubePlayerParams(
            showControls: !widget.embedded,
            showFullscreenButton: !widget.embedded,
            interfaceLanguage: 'ar',
            strictRelatedVideos: true,
            origin: 'https://www.youtube-nocookie.com',
          ),
        );
        if (!mounted || token != _loadToken) { controller.close(); return; }
        _youtubeController = controller;
        _watchYoutubePlayback(controller);
        setState(() => _loading = false);
      } else {
        final controller = VideoPlayerController.networkUrl(Uri.parse(_video.videoUrl));
        _fileController = controller;
        _lastFileWasPlaying = false;
        _userPausedFile = false;
        _lastFilePosition = Duration.zero;
        _trackFilePlayback(controller);
        await controller.initialize();
        if (!mounted || token != _loadToken) { await controller.dispose(); return; }
        await controller.setLooping(false);
        await _playFile(controller);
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
    _youtubeStateSubscription?.cancel();
    _youtubePositionSubscription?.cancel();
    _youtubeStateSubscription = null;
    _youtubePositionSubscription = null;
    _lastYoutubeWasPlaying = false;
    _resumeYoutubeAfterLifecycle = false;
    _rotationRestorePending = false;
    _fileController = null;
    _youtubeController = null;
    setState(() { _index = nextIndex; _loading = true; _error = null; });
    if (oldFile != null) unawaited(oldFile.dispose());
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
      bottom: 86,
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
    );
  }
  Future<void> _stopAndDisposeControllers() async {
    final file = _fileController;
    final youtube = _youtubeController;
    _fileController = null;
    _youtubeController = null;

    if (file != null) {
      try {
        await file.pause();
      } catch (_) {
        // The controller may already be detached.
      }
      await file.dispose();
    }
    if (youtube != null) {
      try {
        await youtube.pauseVideo();
      } catch (_) {
        // The iframe may already be closing.
      }
      youtube.close();
    }
  }

  @override
  void dispose() {
    if (!widget.embedded) {
      WidgetsBinding.instance.removeObserver(this);
      _rotationRestoreTimer?.cancel();
    }
    _loadToken++;
    _rotationRestoreTimer?.cancel();
    _pageController.dispose();
    _youtubeStateSubscription?.cancel();
    _youtubePositionSubscription?.cancel();
    if (widget.embedded) {
      // Keep the Reels player lifecycle exactly as it is.
      _fileController?.dispose();
      _youtubeController?.close();
    } else {
      // Stop the foreground video before returning to the home screen.
      unawaited(_stopAndDisposeControllers());
    }
    super.dispose();
  }

  Widget _loadingPoster() {
    final thumbnail = _video.thumbnailUrl;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (thumbnail != null && thumbnail.trim().isNotEmpty)
          Image.network(
            thumbnail,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => _loadingPosterFallback(),
          )
        else
          _loadingPosterFallback(),
        Container(color: Colors.black.withValues(alpha: .24)),
        const Center(
          child: CircularProgressIndicator(color: _turquoise, strokeWidth: 3),
        ),
      ],
    );
  }

  Widget _loadingPosterFallback() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF087C68), Color(0xFF062E29)],
        ),
      ),
      child: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.psychology_alt_rounded, color: Color(0xFF8BE4D2), size: 54),
            SizedBox(height: 8),
            Text('الذكاء العقلي',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
            Text('شاهد • تعلّم • ابتكر',
              style: TextStyle(color: Color(0xFFD4F5E9), fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _playerBackdrop() {
    final thumbnail = _video.thumbnailUrl?.trim() ?? '';
    if (thumbnail.isEmpty) {
      return const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF102C2A), Color(0xFF030B12)],
          ),
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Image.network(
            thumbnail,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF071D1B)),
          ),
        ),
        ColoredBox(color: Colors.black.withValues(alpha: .48)),
      ],
    );
  }

  Widget _player({bool containVideo = false}) {
    if (_error != null) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(_error!, style: const TextStyle(color: Colors.white), textAlign: TextAlign.center),
      ));
    }
    if (_loading) {
      return widget.embedded
          ? const Center(child: CircularProgressIndicator(color: _turquoise))
          : _loadingPoster();
    }
    if (_isYoutube && _youtubeController != null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          // Fill the portrait viewport with a 16:9 YouTube player and clip its sides.
          final videoRatio = 16 / 9;
          final viewportWidth = constraints.maxWidth;
          final viewportHeight = constraints.maxHeight;
          // Scale the 16:9 player to cover the available portrait stage.
          // The stage clips the sides instead of leaving dark bands above/below.
          // Regular video pages show the complete 16:9 source without cropping.
          // Reels keeps its existing edge-to-edge cover behavior.
          final shouldContain = containVideo || !widget.embedded;
          final playerWidth = shouldContain
              ? (viewportWidth < viewportHeight * videoRatio
                  ? viewportWidth
                  : viewportHeight * videoRatio)
              : (viewportWidth / viewportHeight > videoRatio
                  ? viewportWidth
                  : viewportHeight * videoRatio);
          final playerHeight = playerWidth / videoRatio;
          return ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (!widget.embedded) _playerBackdrop(),
                Center(
                  child: OverflowBox(
                    maxWidth: double.infinity,
                    maxHeight: double.infinity,
                    alignment: Alignment.center,
                    child: SizedBox(
                      width: playerWidth,
                      height: playerHeight,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          // In Reels, let vertical swipes reach the parent PageView.
                          // The embedded YouTube surface otherwise captures touch input.
                          IgnorePointer(
                            ignoring: widget.embedded,
                            child: YoutubePlayer(
                              controller: _youtubeController!,
                              aspectRatio: videoRatio,
                            ),
                          ),
                          if (!widget.embedded) ...[
                            _seekControl(forward: false),
                            _seekControl(forward: true),
                          ],
                        ],
                      ),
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
          // Keep the complete source frame visible on regular video pages.
          // A blurred thumbnail fills the unused space without stretching or cropping.
          if (!widget.embedded) _playerBackdrop(),
          FittedBox(
            fit: (containVideo || !widget.embedded) ? BoxFit.contain : BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: controller.value.size.width,
              height: controller.value.size.height,
              child: VideoPlayer(controller),
            ),
          ),
          if (!widget.embedded) ...[
            _seekControl(forward: false),
            _seekControl(forward: true),
          ],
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
                  onPressed: () => _playFile(controller),
                  icon: const Icon(Icons.play_arrow_rounded),
                ),
              ),
            ),
          ),
          if (!widget.embedded)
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
          if (!widget.embedded)
          Positioned(
            left: 4,
            bottom: 18,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: _muted ? 'تشغيل الصوت' : 'كتم الصوت',
                  onPressed: () async {
                    final nextMuted = !_muted;
                    await controller.setVolume(nextMuted ? 0 : 1);
                    if (mounted) setState(() => _muted = nextMuted);
                  },
                  color: Colors.white,
                  icon: Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
                ),
                PopupMenuButton<double>(
                  tooltip: 'سرعة التشغيل',
                  initialValue: _playbackSpeed,
                  color: const Color(0xFF102D3D),
                  onSelected: (speed) async {
                    await controller.setPlaybackSpeed(speed);
                    if (mounted) setState(() => _playbackSpeed = speed);
                  },
                  itemBuilder: (_) => [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
                      .map((speed) => PopupMenuItem<double>(
                        value: speed,
                        child: Text(
                          speed == 1.0 ? 'عادي 1×' : '${speed}×',
                          style: const TextStyle(color: Colors.white),
                        ),
                      )).toList(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    child: Text(
                      '${_playbackSpeed}×',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!widget.embedded)
          Positioned(
            right: 8,
            bottom: 18,
            child: ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: controller,
              builder: (context, value, child) => IconButton(
                tooltip: value.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
                onPressed: () => value.isPlaying
                    ? _pauseFile(controller)
                    : _playFile(controller),
                color: Colors.white,
                icon: Icon(value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showReelsDetails(SmartVideo video) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0D302A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(child: Container(width: 38, height: 4,
                  decoration: BoxDecoration(color: Colors.white30,
                    borderRadius: BorderRadius.circular(8)))),
                const SizedBox(height: 18),
                Text(video.title, textAlign: TextAlign.right,
                  style: const TextStyle(color: Colors.white,
                    fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 12),
                Text(video.description.isEmpty ? 'لا يوجد وصف إضافي.' : video.description,
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: Colors.white70, height: 1.6)),
                const SizedBox(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  textColor: Colors.white,
                  iconColor: _turquoiseGlow,
                  leading: const Icon(Icons.auto_awesome),
                  title: const Text('ما وراء الفيديو'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    SmartMindFeatures.showBeyondVideo(context,
                      title: video.title, description: video.description);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  textColor: Colors.white,
                  iconColor: _gold,
                  leading: const Icon(Icons.bookmark_add_outlined),
                  title: const Text('إلى مكتبتي'),
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    final added = await SmartMindFeatures.saveVideo(
                      id: video.id, title: video.title, url: video.videoUrl,
                      description: video.description,
                      thumbnail: video.thumbnailUrl ?? '');
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(added
                        ? 'أُضيف الفيديو إلى مكتبتك.'
                        : 'الفيديو محفوظ مسبقاً.')));
                  },
                ),
                if (video.downloadable)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    textColor: Colors.white,
                    iconColor: _turquoiseGlow,
                    leading: const Icon(Icons.download_outlined),
                    title: const Text('تنزيل'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('استخدم خيار التنزيل من أدوات الفيديو.')));
                    },
                  ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  textColor: Colors.white,
                  iconColor: Colors.white70,
                  leading: const Icon(Icons.flag_outlined),
                  title: const Text('إبلاغ'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('سيُتاح الإبلاغ عند تفعيل نظام البلاغات.')));
                  },
                ),
              ],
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
          if (isCurrent)
            // Use the entire Reels viewport. The player keeps its source aspect
            // ratio and BoxFit.cover applies only the minimum centered crop needed
            // to fill the screen; no inset frame or letterbox is introduced.
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () async {
                if (_isYoutube && _youtubeController != null) {
                  final state = await _youtubeController!.playerState;
                  if (state == PlayerState.playing) {
                    await _youtubeController!.pauseVideo();
                  } else {
                    await _youtubeController!.playVideo();
                  }
                } else {
                  final c = _fileController;
                  if (c != null && c.value.isInitialized) {
                    c.value.isPlaying ? await c.pause() : await c.play();
                  }
                }
                if (mounted) setState(() {});
              },
              child: _player(),
            )
          else
            const Center(child: CircularProgressIndicator(color: _turquoise)),
          Positioned.fill(
            child: IgnorePointer(
              child: Padding(
                padding: const EdgeInsets.all(7),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _turquoiseGlow, width: 4.5),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('ريلز', style: TextStyle(color: Colors.white,
                    fontSize: 19, fontWeight: FontWeight.w900)),
                  IconButton(
                    tooltip: 'إنشاء مقطع',
                    onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('لإنشاء مقطع، افتح تبويب نشر.'))),
                    icon: const Icon(Icons.camera_alt_outlined,
                      color: Colors.white, size: 25),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 5,
            bottom: 108,
            child: VideoSocialActions(
              videoKey: video.id,
              videoTitle: video.title,
              videoUrl: video.videoUrl,
              downloadable: video.downloadable,
              channelId: video.channelId,
              channelName: video.channelName,
              vertical: true,
            ),
          ),
          Positioned(
            right: 14,
            left: 82,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(children: [
                          CircleAvatar(
                            radius: 17,
                            backgroundColor: const Color(0xFF17483E),
                            child: const Icon(Icons.person_rounded,
                              color: Colors.white, size: 20),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(
                            (video.channelName?.trim().isNotEmpty ?? false)
                              ? video.channelName! : video.sourceName,
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white,
                              fontWeight: FontWeight.w900, fontSize: 13))),
                          const SizedBox(width: 8),
                          if (video.channelId != null && video.channelId!.isNotEmpty)
                            const Icon(Icons.verified_rounded,
                              color: _turquoiseGlow, size: 15),
                        ]),
                        const SizedBox(height: 8),
                        InkWell(
                          onTap: () => _showReelsDetails(video),
                          child: Text(
                            video.description.isEmpty ? video.title : video.description,
                            maxLines: 2, overflow: TextOverflow.ellipsis,
                            textDirection: TextDirection.rtl,
                            textAlign: TextAlign.right,
                            style: const TextStyle(color: Colors.white,
                              fontSize: 12, height: 1.35,
                              fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 42, height: 42,
                    decoration: BoxDecoration(
                      color: const Color(0xFF17483E),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: Colors.white24)),
                    child: const Icon(Icons.graphic_eq_rounded,
                      color: _turquoiseGlow, size: 22),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'المزيد من الخيارات',
                    onPressed: () => _showReelsDetails(video),
                    icon: const Icon(Icons.more_vert_rounded,
                      color: Colors.white, size: 25),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _videoDetails(SmartVideo video, {bool compact = false}) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB( compact ? 12 : 16, 12,
          compact ? 12 : 16, compact ? 10 : 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x0010283A), Color(0xFF0D302A), Color(0xFF071D1B)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(video.title, maxLines: compact ? 3 : 2,
            overflow: TextOverflow.ellipsis, textAlign: TextAlign.right,
            style: TextStyle(color: Colors.white, fontSize: compact ? 15 : 17,
              fontWeight: FontWeight.bold, height: 1.35),
            textDirection: TextDirection.rtl),
          const SizedBox(height: 5),
          const Text('اسحب للتنقل بين الفيديوهات',
            style: TextStyle(color: Colors.white70, fontSize: 11),
            textDirection: TextDirection.rtl),
          if (video.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(video.description, maxLines: compact ? 5 : 2,
              overflow: TextOverflow.ellipsis, textAlign: TextAlign.right,
              style: const TextStyle(color: Color(0xFFE4ECE7),
                fontSize: 12, height: 1.35),
              textDirection: TextDirection.rtl),
          ],
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _turquoiseGlow,
                side: const BorderSide(color: _turquoise),
                visualDensity: compact ? VisualDensity.compact : VisualDensity.standard),
              onPressed: () => SmartMindFeatures.showBeyondVideo(
                context, title: video.title, description: video.description),
              icon: const Icon(Icons.auto_awesome, size: 17),
              label: const Text('ما وراء الفيديو')),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _gold, side: const BorderSide(color: _gold),
                visualDensity: compact ? VisualDensity.compact : VisualDensity.standard),
              onPressed: () async {
                final added = await SmartMindFeatures.saveVideo(
                  id: video.id, title: video.title, url: video.videoUrl,
                  description: video.description, thumbnail: video.thumbnailUrl ?? '');
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(added
                    ? 'أُضيف الفيديو إلى مكتبة المعرفة.'
                    : 'الفيديو محفوظ مسبقاً في مكتبتك.')));
              },
              icon: const Icon(Icons.bookmark_add_outlined, size: 17),
              label: const Text('إلى مكتبتي')),
          ]),
          const SizedBox(height: 8),
          VideoSocialActions(
            videoKey: video.id, videoTitle: video.title, videoUrl: video.videoUrl,
            downloadable: video.sourceName == 'SMART MIND',
            channelId: video.channelId, channelName: video.channelName),
        ],
      ),
    );
  }

  Widget _feedPage(int pageIndex) {
    if (widget.embedded) return _reelsFeedPage(pageIndex);
    final video = _videos[pageIndex];
    final isCurrent = pageIndex == _index;
    return LayoutBuilder(builder: (context, constraints) {
      final landscape = constraints.maxWidth > constraints.maxHeight;
      final header = Padding(
        padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
        child: Row(children: [
          IconButton(tooltip: 'رجوع',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white)),
          const Expanded(child: Text('SMART MIND', textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white, fontSize: 14,
              fontWeight: FontWeight.w800, letterSpacing: 1.1))),
          SizedBox(width: 44, child: Center(child: Text(
            '${pageIndex + 1}/${_videos.length}',
            style: const TextStyle(color: Colors.white70, fontSize: 11)))),
        ]),
      );
      if (landscape) {
        return SafeArea(child: Column(children: [
          header,
          Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 8, child: Container(
                color: _screenNavy, alignment: Alignment.center,
                // Use cover in landscape too: the video fills its dedicated
                // stage instead of letterboxing inside a smaller centered box.
                // The source aspect ratio is preserved; only the outer edges
                // may be cropped when the stage ratio differs from the video.
                child: isCurrent ? ClipRect(child: _player())
                  : const Center(child: CircularProgressIndicator(color: _turquoise)))),
              Expanded(flex: 2, child: Container(
                color: _screenNavy,
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: _videoDetails(video, compact: true)))),
            ])),
        ]));
      }
      return SafeArea(child: Column(children: [
        header,
        Expanded(child: isCurrent ? ClipRect(child: _player())
          : const Center(child: CircularProgressIndicator(color: _turquoise))),
        _videoDetails(video),
      ]));
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _screenNavy,
    body: PageView.builder(
      controller: _pageController,
      scrollDirection: Axis.vertical,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      dragStartBehavior: DragStartBehavior.down,
      allowImplicitScrolling: true,
      pageSnapping: true,
      itemCount: _videos.length,
      onPageChanged: _changeVideo,
      itemBuilder: (context, pageIndex) => _feedPage(pageIndex),
    ),
  );
}
