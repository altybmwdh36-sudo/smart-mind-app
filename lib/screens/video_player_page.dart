// Main-player playback settings; embedded Reels retain their existing controls and behavior.
import 'dart:async';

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
  bool _lastFileWasPlaying = false;
  bool _userPausedFile = false;
  Duration _lastFilePosition = Duration.zero;
  Timer? _sleepTimer;
  bool _repeatVideo = false;
  bool _cinemaMode = false;
  bool _screenLocked = false;
  bool _stableVolume = false;
  double _playbackSpeed = 1.0;
  bool _youtubeRepeatRestarting = false;
  StreamSubscription<YoutubePlayerValue>? _youtubeValueSubscription;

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
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_restorePlaybackAfterInterruption());
      });
    }
  }

  @override
  void didChangeMetrics() {
    if (widget.embedded) return;
    final generation = ++_rotationGeneration;
    _rotationRestoreTimer?.cancel();

    // Save the last confirmed playing state as well as the current position.
    // Android can pause the native surface before Flutter reports new metrics.
    final file = _fileController;
    if (file != null && file.value.isInitialized &&
        (file.value.isPlaying || (_lastFileWasPlaying && !_userPausedFile))) {
      _filePositionBeforeLifecycle =
          file.value.isPlaying ? file.value.position : _lastFilePosition;
      _resumeFileAfterLifecycle = true;
    }

    unawaited(_captureAndRestoreAfterRotation(generation));
  }

  Future<void> _captureAndRestoreAfterRotation(int generation) async {
    final youtube = _youtubeController;
    if (youtube != null) await _captureYoutubePlayback(youtube);
    if (!mounted || widget.embedded || generation != _rotationGeneration) return;

    // Wait for Android's final surface/layout size, not its intermediate resize.
    _rotationRestoreTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted && generation == _rotationGeneration) {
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

  Future<void> _captureYoutubePlayback(YoutubePlayerController controller) async {
    try {
      final state = await controller.playerState;
      if (state == PlayerState.playing && identical(controller, _youtubeController)) {
        _youtubePositionBeforeLifecycle = await controller.currentTime;
        _resumeYoutubeAfterLifecycle = true;
      }
    } catch (_) {
      // The embedded web player may be transitioning between native surfaces.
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
            _resumeYoutubeAfterLifecycle = false;
          } catch (_) {
            // Keep the resume request for the next settled layout/lifecycle event.
          }
        }
      } while (_playbackRestorePending && mounted);
    } finally {
      _playbackRestoreInProgress = false;
    }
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
        if (!widget.embedded) {
          _youtubeValueSubscription = controller.stream.listen((value) {
            if (_repeatVideo &&
                value.playerState == PlayerState.ended &&
                !_youtubeRepeatRestarting &&
                identical(controller, _youtubeController)) {
              _youtubeRepeatRestarting = true;
              unawaited(controller.seekTo(
                seconds: 0, allowSeekAhead: true).then((_) {
                  return controller.playVideo();
                }).whenComplete(() {
                  _youtubeRepeatRestarting = false;
                }));
            }
          });
        }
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
    await _youtubeValueSubscription?.cancel();
    _youtubeValueSubscription = null;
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
    await _youtubeValueSubscription?.cancel();
    _youtubeValueSubscription = null;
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
    _sleepTimer?.cancel();
    unawaited(_youtubeValueSubscription?.cancel() ?? Future<void>.value());
    _youtubeValueSubscription = null;
    _loadToken++;
    _rotationRestoreTimer?.cancel();
    _pageController.dispose();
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
          final playerWidth = containVideo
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
                            _settingsControl(),
                            _screenLockOverlay(),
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
          // Fill the available stage; portrait playback may crop the outer edges of landscape videos.
          FittedBox(
            fit: containVideo ? BoxFit.contain : BoxFit.cover,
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
            _settingsControl(),
            _screenLockOverlay(),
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


  Future<void> _setPlaybackSpeed(double speed) async {
    try {
      if (_isYoutube) {
        final controller = _youtubeController;
        if (controller != null) controller.setPlaybackRate(speed);
      } else {
        final controller = _fileController;
        if (controller != null && controller.value.isInitialized) {
          await controller.setPlaybackSpeed(speed);
        }
      }
      if (mounted) setState(() => _playbackSpeed = speed);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تغيير سرعة هذا الفيديو.')));
      }
    }
  }

  Future<void> _toggleRepeat(bool enabled) async {
    _repeatVideo = enabled;
    final file = _fileController;
    if (file != null && file.value.isInitialized) {
      await file.setLooping(enabled);
    }
    if (mounted) setState(() {});
  }

  Future<void> _toggleStableVolume(bool enabled) async {
    _stableVolume = enabled;
    try {
      if (_isYoutube) {
        _youtubeController?.setVolume(enabled ? 80 : 100);
      } else {
        final file = _fileController;
        if (file != null && file.value.isInitialized) {
          await file.setVolume(enabled ? 0.8 : 1.0);
        }
      }
    } catch (_) {}
    if (mounted) setState(() {});
  }

  void _startSleepTimer(Duration? duration) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    if (duration == null) {
      if (mounted) setState(() {});
      return;
    }
    _sleepTimer = Timer(duration, () async {
      _sleepTimer = null;
      if (!mounted) return;
      if (_isYoutube) {
        await _youtubeController?.pauseVideo();
      } else {
        final file = _fileController;
        if (file != null && file.value.isInitialized) await _pauseFile(file);
      }
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('انتهى مؤقت المشاهدة وتم إيقاف الفيديو.')));
      }
    });
    if (mounted) setState(() {});
  }

  Widget _settingsControl() => Positioned(
    top: 8,
    right: 8,
    child: IconButton.filled(
      tooltip: 'إعدادات الفيديو',
      style: IconButton.styleFrom(
        backgroundColor: const Color(0xCC071D1B),
        foregroundColor: Colors.white,
        side: const BorderSide(color: Color(0x8865F5E8)),
      ),
      onPressed: _showPlaybackSettings,
      icon: const Icon(Icons.settings_rounded),
    ),
  );

  Widget _screenLockOverlay() {
    if (!_screenLocked) return const SizedBox.shrink();
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.12),
        child: Center(
          child: IconButton.filled(
            tooltip: 'إلغاء قفل الشاشة',
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xE6071D1B),
              foregroundColor: Colors.white,
              iconSize: 30,
              padding: const EdgeInsets.all(18),
              side: const BorderSide(color: _turquoiseGlow, width: 1.5),
            ),
            onPressed: () => setState(() => _screenLocked = false),
            icon: const Icon(Icons.lock_open_rounded),
          ),
        ),
      ),
    );
  }

  Future<void> _showSleepTimerOptions() async {
    final selected = await showModalBottomSheet<Duration?>(
      context: context,
      backgroundColor: const Color(0xFF0D302A),
      builder: (sheetContext) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('مؤقّت إيقاف التشغيل',
              style: TextStyle(color: Colors.white, fontSize: 17,
                fontWeight: FontWeight.w900))),
          ListTile(
            textColor: Colors.white,
            title: const Text('إيقاف المؤقّت'),
            onTap: () => Navigator.pop(sheetContext, null)),
          for (final minutes in [15, 30, 45, 60])
            ListTile(
              textColor: Colors.white,
              title: Text('إيقاف الفيديو بعد $minutes دقيقة'),
              onTap: () => Navigator.pop(
                sheetContext, Duration(minutes: minutes))),
        ]),
      ),
    );
    if (selected != null) _startSleepTimer(selected);
    else if (mounted && _sleepTimer != null) _startSleepTimer(null);
  }

  Future<void> _showPlaybackSettings() async {
    if (widget.embedded) return;
    final rates = _isYoutube
        ? await (_youtubeController?.availablePlaybackRates ??
            Future.value(<double>[1.0]))
        : <double>[0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0B2421),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, refreshSheet) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(child: Container(width: 42, height: 4,
                  decoration: BoxDecoration(color: Colors.white30,
                    borderRadius: BorderRadius.circular(8)))),
                const SizedBox(height: 16),
                const Align(alignment: Alignment.centerRight,
                  child: Text('إعدادات الفيديو',
                    style: TextStyle(color: Colors.white, fontSize: 19,
                      fontWeight: FontWeight.w900))),
                const SizedBox(height: 10),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.high_quality_rounded, color: _turquoiseGlow),
                  title: const Text('الجودة', textAlign: TextAlign.right,
                    style: TextStyle(color: Colors.white)),
                  subtitle: Text(
                    _isYoutube
                      ? 'تلقائية – يختار المصدر الجودة المناسبة للاتصال'
                      : 'تعتمد على جودة ملف الفيديو الأصلي',
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: Colors.white60)),
                  trailing: const Icon(Icons.auto_awesome, color: _turquoiseGlow)),
                const Divider(color: Colors.white12),
                Align(alignment: Alignment.centerRight,
                  child: Text('سرعة التشغيل  •  ${_playbackSpeed}x',
                    style: const TextStyle(color: Colors.white,
                      fontWeight: FontWeight.w800))),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: (rates.toSet().toList()..sort())
                    .map((rate) => ChoiceChip(
                      label: Text('${rate}x'),
                      selected: (_playbackSpeed - rate).abs() < 0.001,
                      onSelected: (_) async {
                        await _setPlaybackSpeed(rate);
                        refreshSheet(() {});
                      },
                      selectedColor: _turquoise,
                      backgroundColor: const Color(0xFF173B35),
                      labelStyle: const TextStyle(color: Colors.white),
                    )).toList(),
                ),
                const Divider(color: Colors.white12, height: 24),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.subtitles_rounded, color: _turquoiseGlow),
                  title: const Text('الترجمة', textAlign: TextAlign.right,
                    style: TextStyle(color: Colors.white)),
                  subtitle: const Text(
                    'تتوفر فقط إذا أتاحها مصدر الفيديو؛ لا توجد ترجمة مضمونة لكل المقاطع.',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Colors.white60)),
                  trailing: const Text('حسب المصدر',
                    style: TextStyle(color: Colors.white60, fontSize: 11))),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _repeatVideo,
                  activeColor: _turquoiseGlow,
                  onChanged: (value) async {
                    await _toggleRepeat(value);
                    refreshSheet(() {});
                  },
                  title: const Text('تكرار الفيديو',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Colors.white))),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _cinemaMode,
                  activeColor: _turquoiseGlow,
                  onChanged: (value) {
                    setState(() => _cinemaMode = value);
                    refreshSheet(() {});
                  },
                  title: const Text('وضع الإضاءة السينمائية',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Colors.white))),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _stableVolume,
                  activeColor: _turquoiseGlow,
                  onChanged: (value) async {
                    await _toggleStableVolume(value);
                    refreshSheet(() {});
                  },
                  title: const Text('مستوى الصوت الثابت',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Colors.white)),
                  subtitle: const Text('يثبّت مستوى صوت المشغّل عند 80%؛ ولا يعادل اختلاف مستوى الصوت بين التسجيلات.',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Colors.white54, fontSize: 11))),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _screenLocked,
                  activeColor: _turquoiseGlow,
                  onChanged: (value) {
                    setState(() => _screenLocked = value);
                    refreshSheet(() {});
                    if (value) Navigator.pop(sheetContext);
                  },
                  title: const Text('قفل الشاشة أثناء المشاهدة',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Colors.white))),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.timer_outlined, color: _turquoiseGlow),
                  title: const Text('مؤقّت إيقاف التشغيل',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Colors.white)),
                  subtitle: Text(
                    _sleepTimer == null ? 'إيقاف' : 'مفعّل',
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: Colors.white60)),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _showSleepTimerOptions();
                  }),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.help_outline_rounded, color: _turquoiseGlow),
                  title: const Text('المساعدة والملاحظات',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Colors.white)),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    showDialog<void>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        backgroundColor: const Color(0xFF0D302A),
                        title: const Text('مساعدة إعدادات الفيديو',
                          style: TextStyle(color: Colors.white)),
                        content: const Text(
                          'تختلف الخيارات المتاحة بحسب مصدر الفيديو. الجودة والترجمة قد يتحكم بهما المصدر نفسه.',
                          textAlign: TextAlign.right,
                          style: TextStyle(color: Colors.white70)),
                        actions: [TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: const Text('حسنًا'))],
                      ));
                  }),
              ],
            ),
          ),
        ),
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
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: _cinemaMode
              ? [Colors.transparent, Colors.black, Colors.black]
              : [const Color(0x0010283A), const Color(0xFF0D302A), const Color(0xFF071D1B)],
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
              Expanded(flex: 9, child: Container(
                color: Colors.black, alignment: Alignment.center,
                child: isCurrent ? ClipRect(child: _player(containVideo: true))
                  : const Center(child: CircularProgressIndicator(color: _turquoise)))),
              Expanded(flex: 1, child: Container(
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
    backgroundColor: _cinemaMode ? Colors.black : _screenNavy,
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
