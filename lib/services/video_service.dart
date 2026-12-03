import 'package:http/http.dart' as http;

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
  VideoService({http.Client? client})
      : _client = client,
        _discovery = VideoDiscoveryService(
          engines: [
            WikimediaEngine(client: client),
            InternetArchiveEngine(client: client),
            NasaVideoEngine(client: client),
          ],
        );

  final http.Client? _client;
  final VideoDiscoveryService _discovery;

  Future<List<SmartVideo>> search(String query) async {
    final term = query.trim().isEmpty ? 'NASA science education' : query.trim();
    final report = await _discovery.searchAll(term, limitPerEngine: 8);
    if (report.videos.isEmpty && report.engineErrors.isNotEmpty) {
      final failedSources = report.engineErrors.entries
          .map((entry) => '${entry.key}: ${entry.value}')
          .join(' | ');
      throw Exception('تعذّر الاتصال بمصادر الفيديو. تفاصيل الفشل: $failedSources');
    }
    return List.unmodifiable(report.videos.map(_toSmartVideo));
  }

  SmartVideo _toSmartVideo(VideoResult video) => SmartVideo(
        id: video.source == 'NASA Image and Video Library'
            ? 'nasa:${video.id}'
            : '${video.source}:${video.id}',
        title: video.title,
        description: video.description,
        videoUrl: video.videoUrl,
        sourceUrl: video.sourcePageUrl ?? video.videoUrl,
        sourceName: video.source,
      );

  void dispose() {
    _client?.close();
  }
}
