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
  VideoService({http.Client? client, String? youtubeApiKey})
      : _client = client,
        _discovery = VideoDiscoveryService(engines: [
          if ((youtubeApiKey ?? const String.fromEnvironment('YOUTUBE_API_KEY')).isNotEmpty)
            YouTubeDataEngine(
              client: client,
              apiKey: youtubeApiKey ?? const String.fromEnvironment('YOUTUBE_API_KEY'),
            ),
          WikimediaEngine(client: client),
          InternetArchiveEngine(client: client),
          NasaVideoEngine(client: client),
        ]);

  final http.Client? _client;
  final VideoDiscoveryService _discovery;

  Future<List<SmartVideo>> search(String query) async {
    final term = query.trim().isEmpty ? 'science education' : query.trim();
    final report = await _discovery.searchAll(term, limitPerEngine: 8);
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
            .select('id,title,video_url,storage_path,description')
            .eq('status', 'approved')
            .order('created_at', ascending: false)
            .limit(50);
        final known = discovered.map((video) => video.id).toSet();
        for (final row in rows) {
          var url = (row['video_url'] ?? '').toString();
          final storagePath = (row['storage_path'] ?? '').toString();
          if (storagePath.isNotEmpty) {
            try {
              url = await Supabase.instance.client.storage
                  .from('member-videos')
                  .createSignedUrl(storagePath, 3600);
            } catch (_) {
              continue;
            }
          }
          final uri = Uri.tryParse(url);
          if (uri == null || !{'http', 'https'}.contains(uri.scheme) || uri.host.isEmpty) continue;
          final id = 'submitted:' + (row['id'] ?? '').toString();
          if (!known.add(id)) continue;
          discovered.add(SmartVideo(
            id: id,
            title: (row['title'] ?? 'فيديو منشور').toString(),
            description: (row['description'] ?? '').toString(),
            videoUrl: url,
            sourceUrl: url,
            sourceName: 'SMART MIND',
          ));
        }
      } catch (_) {
        // Keep public discovery available if member video listing is unavailable.
      }
    }
    return List.unmodifiable(discovered);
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
