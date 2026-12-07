import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:file_saver/file_saver.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../services/video_service.dart';

const _screenNavy = Color(0xFF0B1426);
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
  bool _downloading = false;
  int _loadToken = 0;

  SmartVideo get _video => widget.videos[_index];
  bool get _isYoutube => _video.sourceName == 'YouTube';

  String? get _downloadExtension {
    if (_isYoutube) return null;
    final uri = Uri.tryParse(_video.videoUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    final extension = uri.pathSegments.isEmpty
        ? ''
        : uri.pathSegments.last.split('.').last.toLowerCase();
    const allowed = {'mp4', 'm4v', 'mov', 'webm', 'mpeg', 'mpg', '3gp'};
    return allowed.contains(extension) ? extension : null;
  }

  Future<void> _downloadCurrentVideo() async {
    final extension = _downloadExtension;
    if (extension == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هذا المصدر لا يوفّر رابط ملف فيديو مباشر قابلًا للتنزيل.')),
      );
      return;
    }
    if (_downloading) return;
    setState(() => _downloading = true);
    final client = http.Client();
    try {
      final uri = Uri.parse(_video.videoUrl);
      final request = http.Request('GET', uri);
      final streamed = await client.send(request).timeout(const Duration(seconds: 120));
      if (streamed.statusCode != 200) {
        throw Exception('تعذّر جلب ملف الفيديو (HTTP ${streamed.statusCode}).');
      }
      final contentType = (streamed.headers['content-type'] ?? '').toLowerCase();
      if (!(contentType.startsWith('video/') ||
          contentType.startsWith('application/octet-stream') ||
          contentType.startsWith('application/mp4'))) {
        throw Exception('الرابط لا يعيد ملف فيديو مباشرًا.');
      }
      const maxBytes = 250 * 1024 * 1024;
      final declaredLength = streamed.contentLength;
      if (declaredLength != null && declaredLength > maxBytes) {
        throw Exception('حجم الفيديو أكبر من الحد المدعوم حاليًا (250 ميجابايت).');
      }
      final builder = BytesBuilder(copy: false);
      var received = 0;
      await for (final chunk in streamed.stream) {
        received += chunk.length;
        if (received > maxBytes) {
          throw Exception('حجم الفيديو أكبر من الحد المدعوم حاليًا (250 ميجابايت).');
        }
        builder.add(chunk);
      }
      final safeName = _video.title
          .replaceAll(RegExp(r'[^\w\u0600-\u06FF -]'), '')
          .trim()
          .replaceAll(RegExp(r'\s+'), '_');
      final name = safeName.isEmpty ? 'smart_mind_video' : safeName;
      final saved = await FileSaver.instance.saveAs(
        name: name,
        bytes: builder.takeBytes(),
        ext: extension,
        mimeType: extension == 'mp4' || extension == 'm4v'
            ? MimeType.mp4Video
            : MimeType.other,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(saved == null
            ? 'تم إلغاء حفظ الفيديو.'
            : 'تم حفظ الفيديو في الموقع الذي اخترته على الهاتف.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذّر تنزيل الفيديو: $error')),
      );
    } finally {
      client.close();
      if (mounted) setState(() => _downloading = false);
    }
  }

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
                    const SizedBox(width: 4),
                    IconButton.filledTonal(
                      tooltip: 'تنزيل الفيديو',
                      onPressed: _downloading ? null : _downloadCurrentVideo,
                      style: IconButton.styleFrom(backgroundColor: Colors.black45),
                      icon: _downloading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.download_rounded, color: Colors.white),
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
