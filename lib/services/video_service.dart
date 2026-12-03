import 'package:http/http.dart' as http;

import '../models/video_result.dart';
import 'internet_archive_engine.dart';
import 'nasa_video_engine.dart';
import 'video_discovery_service.dart';
import 'wikimedia_engine.dart';
import 'youtube_video_engine.dart';

class SmartVideo {
  const SmartVideo({
    required this.id,
    required this.title,
    required this.description,
    required this.videoUrl,
    required this.sourceUrl,
    required this.sourceName,
    this.youtubeVideoId,
  });
  final String id, title, description, videoUrl, sourceUrl, sourceName;
  final String? youtubeVideoId;
}

class VideoService {
  VideoService({http.Client? client}) : _client = client ?? http.Client() {
    _discovery = VideoDiscoveryService(
      engines: [
        if (YoutubeVideoEngine.isConfigured) YoutubeVideoEngine(client: _client),
        WikimediaEngine(client: _client),
        InternetArchiveEngine(client: _client),
        NasaVideoEngine(client: _client),
      ],
    );
  }

  final http.Client _client;
  late final VideoDiscoveryService _discovery;

  Future<List<SmartVideo>> search(String query) async {
    final term = query.trim().isEmpty ? 'video' : query.trim();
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
        youtubeVideoId: video.source == 'YouTube' ? video.id : null,
        title: video.title,
        description: video.description,
        videoUrl: video.videoUrl,
        sourceUrl: video.sourcePageUrl ?? video.videoUrl,
        sourceName: video.source,
      );

  void dispose() {
    _client.close();
  }
}
