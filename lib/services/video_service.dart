import 'package:http/http.dart' as http;

import '../models/video_result.dart';
import 'internet_archive_engine.dart';
import 'nasa_video_engine.dart';
import 'video_discovery_service.dart';
import 'wikimedia_engine.dart';
import 'youtube_data_engine.dart';

class SmartVideo {
  const SmartVideo({
    required this.id, required this.title, required this.description,
    required this.videoUrl, required this.sourceUrl, required this.sourceName,
    this.thumbnailUrl,
  });
  final String id, title, description, videoUrl, sourceUrl, sourceName;
  final String? thumbnailUrl;
}

class VideoSearchException implements Exception {
  const VideoSearchException(this.message);
  final String message;
  @override
  String toString() => message;
}

class VideoService {
  VideoService({http.Client? client, String? youtubeApiKey}) : _client = client {
    final key = youtubeApiKey ?? const String.fromEnvironment('YOUTUBE_API_KEY');
    _youtubeEngine = key.isNotEmpty ? YouTubeDataEngine(client: client, apiKey: key) : null;
    _discovery = VideoDiscoveryService(engines: [
      if (_youtubeEngine != null) _youtubeEngine,
      WikimediaEngine(client: client),
      InternetArchiveEngine(client: client),
      NasaVideoEngine(client: client),
    ]);
  }

  final http.Client? _client;
  late final YouTubeDataEngine? _youtubeEngine;
  late final VideoDiscoveryService _discovery;
  String? _lastSearchTerm;

  Future<List<SmartVideo>> search(String query) async {
    final term = query.trim().isEmpty ? 'علوم تعليم' : query.trim();
    _lastSearchTerm = term;
    final report = await _discovery.searchAll(term, limitPerEngine: 50);
    if (report.videos.isEmpty && report.engineErrors.isNotEmpty) {
      final details = report.engineErrors.entries
          .map((entry) => '${entry.key}: ${entry.value}')
          .join(' | ');
      throw VideoSearchException('فشل البحث في مصادر الفيديو: $details');
    }
    return List.unmodifiable(report.videos.map(_toSmartVideo));
  }

  bool get hasMoreYouTube => _youtubeEngine?.hasMore ?? false;

  Future<List<SmartVideo>> loadMore() async {
    final engine = _youtubeEngine;
    if (engine == null || !engine.hasMore || _lastSearchTerm == null) return const [];
    final page = await engine.loadMore(limit: 50);
    return List.unmodifiable(page.map(_toSmartVideo));
  }

  SmartVideo _toSmartVideo(VideoResult video) => SmartVideo(
    id: video.source == 'YouTube'
        ? 'YouTube:${video.id}'
        : (video.source == 'NASA Image and Video Library'
            ? 'nasa:${video.id}'
            : '${video.source}:${video.id}'),
    title: video.title,
    description: video.description,
    videoUrl: video.videoUrl,
    sourceUrl: video.sourcePageUrl ?? video.videoUrl,
    sourceName: video.source,
    thumbnailUrl: video.thumbnailUrl,
  );

  void dispose() { _client?.close(); }
}
