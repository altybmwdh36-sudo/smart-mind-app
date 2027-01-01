import 'package:flutter/material.dart';
import '../services/video_service.dart';
import 'smart_mind_features_screen.dart';
import 'video_player_page.dart';

class SavedVideosScreen extends StatefulWidget {
  const SavedVideosScreen({super.key});

  @override
  State<SavedVideosScreen> createState() => _SavedVideosScreenState();
}

class _SavedVideosScreenState extends State<SavedVideosScreen> {
  List<Map<String, dynamic>> _saved = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await SmartMindFeatures.loadLibrary();
    if (mounted) setState(() { _saved = items; _loading = false; });
  }

  Future<void> _remove(String id) async {
    await SmartMindFeatures.removeVideo(id);
    await _load();
  }

  void _openVideo(int index) {
    final videos = _saved.map((item) => SmartVideo(
      id: (item['id'] ?? '').toString(),
      title: (item['title'] ?? 'فيديو محفوظ').toString(),
      description: (item['description'] ?? '').toString(),
      videoUrl: (item['url'] ?? '').toString(),
      sourceUrl: (item['url'] ?? '').toString(),
      sourceName: 'المحفوظات',
      thumbnailUrl: (item['thumbnail'] ?? '').toString(),
    )).where((video) => video.videoUrl.isNotEmpty).toList(growable: false);
    if (videos.isEmpty) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => VideoPlayerPage(videos: videos, initialIndex: index.clamp(0, videos.length - 1).toInt()),
    ));
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('المحفوظات')),
      body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _saved.isEmpty
          ? const Center(child: Text('لا توجد فيديوهات محفوظة حالياً.'))
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _saved.length,
              itemBuilder: (context, index) {
                final item = _saved[index];
                return Card(child: ListTile(
                  leading: const Icon(Icons.bookmark, color: Color(0xFF16A68A)),
                  title: Text((item['title'] ?? 'فيديو محفوظ').toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text((item['category'] ?? 'أتعلمها').toString()),
                  onTap: () => _openVideo(index),
                  trailing: IconButton(
                    tooltip: 'إزالة من المحفوظات',
                    icon: const Icon(Icons.bookmark_remove_outlined),
                    onPressed: () => _remove((item['id'] ?? '').toString()),
                  ),
                ));
              },
            ),
    ),
  );
}
