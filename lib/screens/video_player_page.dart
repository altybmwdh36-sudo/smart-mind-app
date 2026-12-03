import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../services/video_service.dart';

class VideoPlayerPage extends StatefulWidget {
  const VideoPlayerPage({super.key, required this.video});
  final SmartVideo video;
  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  late final VideoPlayerController _controller;
  String? _error;
  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.video.videoUrl))
      ..initialize().then((_) { if (mounted) setState(() {}); }).catchError((Object error) {
        if (mounted) setState(() => _error = 'تعذّر تشغيل هذا الفيديو. تحقق من الاتصال أو جرّب فيديو آخر.');
      });
  }
  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('مشاهدة الفيديو')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      AspectRatio(
        aspectRatio: _controller.value.isInitialized ? _controller.value.aspectRatio : 16 / 9,
        child: Container(color: Colors.black, alignment: Alignment.center,
          child: _error != null
            ? Padding(padding: const EdgeInsets.all(20), child: Text(_error!, style: const TextStyle(color: Colors.white), textAlign: TextAlign.center))
            : _controller.value.isInitialized
              ? VideoPlayer(_controller)
              : const CircularProgressIndicator(color: Colors.white),
        ),
      ),
      const SizedBox(height: 16),
      Text(widget.video.title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      Text(widget.video.description),
      const SizedBox(height: 12),
      if (_controller.value.isInitialized)
        FilledButton.icon(
          onPressed: () => setState(() { _controller.value.isPlaying ? _controller.pause() : _controller.play(); }),
          icon: Icon(_controller.value.isPlaying ? Icons.pause : Icons.play_arrow),
          label: Text(_controller.value.isPlaying ? 'إيقاف مؤقت' : 'تشغيل'),
        ),
      const SizedBox(height: 12),
      const Text('المصدر: NASA Image and Video Library. يجب مراجعة المحتوى قبل اعتماده للأطفال.', style: TextStyle(fontSize: 12, color: Colors.black54)),
    ]),
  );
}
