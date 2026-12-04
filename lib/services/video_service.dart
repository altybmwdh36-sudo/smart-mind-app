import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'backend.dart';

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
  });
  final String id, title, description, videoUrl, sourceUrl, sourceName;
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
    final term = query.trim().isEmpty ? 'science education' : query.trim();
    _lastSearchTerm = term;
    final report = await _discovery.searchAll(term, limitPerEngine: 50);
    if (report.videos.isEmpty && report.engineErrors.isNotEmpty) {
      final details = report.engineErrors.entries
          .map((entry) => '${entry.key}: ${entry.value}')
          .join(' | ');
      throw VideoSearchException('فشل البحث في مصادر الفيديو: $details');
    }
    final discovered = report.videos.map(_toSmartVideo).toList();
    if (SmartMindBackend.initialized) {
      try {
        final rows = await Supabase.instance.client
            .from('video_submissions')
            .select('id,title,video_url,description')
            .eq('status', 'approved')
            .order('created_at', ascending: false)
            .limit(50);
        final known = discovered.map((video) => video.id).toSet();
        for (final row in rows) {
          final url = (row['video_url'] ?? '').toString();
          final uri = Uri.tryParse(url);
          if (uri == null || !{'http', 'https'}.contains(uri.scheme) || uri.host.isEmpty) continue;
          final host = uri.host.toLowerCase();
          String? youtubeId;
          if (host == 'youtu.be' && uri.pathSegments.isNotEmpty) {
            youtubeId = uri.pathSegments.first;
          } else if (host.contains('youtube.com') || host.contains('youtube-nocookie.com')) {
            youtubeId = uri.queryParameters['v'];
            if ((youtubeId == null || youtubeId.isEmpty) && uri.pathSegments.length >= 2 &&
                {'shorts', 'embed', 'live'}.contains(uri.pathSegments.first)) {
              youtubeId = uri.pathSegments[1];
            }
          }
          final id = youtubeId != null && youtubeId.isNotEmpty
              ? 'YouTube:' + youtubeId
              : 'submitted:' + (row['id'] ?? '').toString();
          if (!known.add(id)) continue;
          discovered.add(SmartVideo(
            id: id,
            title: (row['title'] ?? 'فيديو منشور').toString(),
            description: (row['description'] ?? '').toString(),
            videoUrl: url,
            sourceUrl: url,
            sourceName: youtubeId != null && youtubeId.isNotEmpty ? 'YouTube' : 'SMART MIND',
          ));
        }
      } catch (_) {
        // Public discovery remains available if the approved-submissions query is unavailable.
      }
    }
    return List.unmodifiable(discovered);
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
  );

  void dispose() { _client?.close(); }
}
