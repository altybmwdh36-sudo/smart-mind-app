import 'package:flutter/material.dart';
import '../services/video_service.dart';
import '../widgets/video_publish_time.dart';
import 'video_player_page.dart';

class TrendingDailyScreen extends StatefulWidget {
  const TrendingDailyScreen({super.key});

  @override
  State<TrendingDailyScreen> createState() => _TrendingDailyScreenState();
}

class _TrendingDailyScreenState extends State<TrendingDailyScreen> {
  final VideoService _service = VideoService();
  List<SmartVideo> _videos = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final videos = await _service.searchTrending();
      if (!mounted) return;
      setState(() { _videos = videos; _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }

  Future<List<SmartVideo>> _loadMore() async {
    // Continue the same YouTube search session. VideoService filters IDs
    // already returned by the initial page from subsequent result pages.
    try {
      final next = await _service.loadMore();
      if (!mounted) return const [];
      final known = _videos.map((video) => video.id).toSet();
      final unique = next.where((video) => known.add(video.id)).toList();
      if (unique.isNotEmpty) {
        setState(() => _videos = [..._videos, ...unique]);
      }
      return unique;
    } catch (_) {
      return const [];
    }
  }

  void _openVideo(int index) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => VideoPlayerPage(
        videos: _videos,
        initialIndex: index,
        onLoadMore: _loadMore,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(13, 16, 13, 24),
        children: [
          const Row(children: [
            Icon(Icons.local_fire_department_rounded, color: Color(0xFF16A68A), size: 27),
            SizedBox(width: 8),
            Expanded(child: Text('الترند اليومي', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
          ]),
          const SizedBox(height: 6),
          const Text('فيديوهات YouTube الرائجة في الفترة الأخيرة، مع تحديث القائمة بالسحب للأسفل.',
            style: TextStyle(fontSize: 12, color: Colors.black54)),
          const SizedBox(height: 14),
          if (_loading)
            const Padding(padding: EdgeInsets.all(35), child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              FilledButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة')),
            ])))
          else if (_videos.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(18), child: Text(
              'لا توجد نتائج رائجة متاحة حالياً. اسحب للأسفل لتحديث القائمة.',
              textAlign: TextAlign.center)))
          else
            ..._videos.asMap().entries.map((entry) {
              final index = entry.key;
              final video = entry.value;
              return Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _openVideo(index),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: video.thumbnailUrl == null
                        ? const ColoredBox(color: Color(0xFFE4EEE8), child: Center(child: Icon(Icons.play_circle_outline, size: 48)))
                        : Image.network(video.thumbnailUrl!, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFFE4EEE8), child: Center(child: Icon(Icons.play_circle_outline, size: 48)))),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 5),
                        Text(video.sourceName, style: const TextStyle(fontSize: 11, color: Colors.black54)),
                        const SizedBox(height: 4),
                        VideoPublishTime(publishedAt: video.publishedAt),
                      ]),
                    ),
                  ]),
                ),
              );
            }),
        ],
      ),
    ),
  );
}
