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
  String? _error;
  bool _loading = true;
  int _loadToken = 0;
  SmartVideo get _video => widget.videos[_index];
  bool get _isYoutube => _video.sourceName == 'YouTube';

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.videos.length - 1).toInt();
    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    final token = ++_loadToken;
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      if (_isYoutube) {
        final id = _video.id.replaceFirst('YouTube:', '');
        final controller = YoutubePlayerController.fromVideoId(
          videoId: id, autoPlay: true,
          params: const YoutubePlayerParams(
            showControls: true, showFullscreenButton: true,
            interfaceLanguage: 'ar', strictRelatedVideos: true,
            // Match the privacy-enhanced iframe host to avoid Android WebView origin errors.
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
        setState(() => _loading = false);
      }
    } catch (_) {
      if (mounted && token == _loadToken) setState(() {
        _loading = false;
        _error = 'تعذّر تشغيل هذا الفيديو. تحقق من الاتصال أو جرّب فيديو آخر.';
      });
    }
  }

  Future<void> _changeVideo(int nextIndex) async {
    if (nextIndex < 0 || nextIndex >= widget.videos.length) return;
    _loadToken++;
    final oldFile = _fileController;
    final oldYoutube = _youtubeController;
    _fileController = null;
    _youtubeController = null;
    setState(() => _index = nextIndex);
    await oldFile?.dispose();
    oldYoutube?.close();
    if (mounted) await _initializeVideo();
  }

  @override
  void dispose() {
    _loadToken++;
    _fileController?.dispose();
    _youtubeController?.close();
    super.dispose();
  }

  Widget _player() {
    if (_error != null) return Center(child: Padding(
      padding: const EdgeInsets.all(20),
      child: Text(_error!, style: const TextStyle(color: Colors.white), textAlign: TextAlign.center),
    ));
    if (_loading) return const Center(child: CircularProgressIndicator(color: Colors.white));
    if (_isYoutube && _youtubeController != null) {
      return YoutubePlayer(controller: _youtubeController!, aspectRatio: 16 / 9);
    }
    final controller = _fileController;
    if (controller == null || !controller.value.isInitialized) return const Center(child: CircularProgressIndicator());
    return VideoPlayer(controller);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('اكتشف وشاهد')),
    body: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity < -250 && _index < widget.videos.length - 1) {
          _changeVideo(_index + 1);
        } else if (velocity > 250 && _index > 0) {
          _changeVideo(_index - 1);
        }
      },
      child: ListView(padding: const EdgeInsets.all(16), children: [
      AspectRatio(aspectRatio: 16 / 9, child: Container(color: Colors.black, alignment: Alignment.center, child: _player())),
      const SizedBox(height: 14),
      Text(_video.title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      const SizedBox(height: 6),
      Text('${_video.sourceName} • مصدر الفيديو'),
      const SizedBox(height: 10), Text(_video.description),
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        IconButton.filledTonal(tooltip: 'الفيديو السابق', onPressed: _index > 0 ? () => _changeVideo(_index - 1) : null, icon: const Icon(Icons.arrow_forward_rounded)),
        Text('${_index + 1} من ${widget.videos.length}'),
        IconButton.filledTonal(tooltip: 'الفيديو التالي', onPressed: _index < widget.videos.length - 1 ? () => _changeVideo(_index + 1) : null, icon: const Icon(Icons.arrow_back_rounded)),
      ]),
      if (!_isYoutube && _fileController?.value.isInitialized == true && !_loading)
        FilledButton.icon(
          onPressed: () { final c = _fileController!; setState(() { c.value.isPlaying ? c.pause() : c.play(); }); },
          icon: Icon(_fileController!.value.isPlaying ? Icons.pause : Icons.play_arrow),
          label: Text(_fileController!.value.isPlaying ? 'إيقاف مؤقت' : 'تشغيل'),
        ),
      const SizedBox(height: 12),
      const Text('يُعرض محتوى YouTube عبر مشغّل YouTube الرسمي المضمّن، وتظل ملاءمة المحتوى بحاجة إلى مراجعة.', style: TextStyle(fontSize: 12, color: Colors.black54)),
      ]),
    ),
  );
}
