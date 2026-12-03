import '../models/video_result.dart';
import 'internet_archive_engine.dart';
import 'nasa_video_engine.dart';
import 'video_discovery_service.dart';
import 'wikimedia_engine.dart';

class SmartVideo {
  const SmartVideo({
    required this.id,
    required this.title,
    required this.description,
    required this.videoUrl,
    required this.sourceUrl,
    required this.sourceName,
  });
  final String id, title, description, videoUrl, sourceUrl, sourceName;
}

class VideoService {
  late final VideoDiscoveryService _discovery = VideoDiscoveryService(
    engines: [WikimediaEngine(), InternetArchiveEngine(), NasaVideoEngine()],
  );

  Future<List<SmartVideo>> search(String query) async {
    final term = query.trim().isEmpty ? 'NASA science education' : query.trim();
    final report = await _discovery.searchAll(term, limitPerEngine: 8);
    return List.unmodifiable(report.videos.map(_toSmartVideo));
  }

  SmartVideo _toSmartVideo(VideoResult video) => SmartVideo(
    id: '${video.source}:${video.id}',
    title: video.title,
    description: video.description,
    videoUrl: video.videoUrl,
    sourceUrl: video.sourcePageUrl ?? video.videoUrl,
    sourceName: video.source,
  );

  void dispose() {}
}
