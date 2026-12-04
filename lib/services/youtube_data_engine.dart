import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/video_result.dart';
import 'video_engine.dart';

class YouTubeDataEngine implements VideoEngine {
  YouTubeDataEngine({http.Client? client, String? apiKey})
      : _client = client ?? http.Client(),
        _apiKey = apiKey ?? const String.fromEnvironment('YOUTUBE_API_KEY');

  final http.Client _client;
  final String _apiKey;

  @override
  String get name => 'YouTube';

  @override
  Future<List<VideoResult>> search(String query, {int limit = 12}) async {
    if (_apiKey.isEmpty) throw StateError('YOUTUBE_API_KEY is not configured');
    final term = query.trim();
    if (term.isEmpty) return [];
    final uri = Uri.https('youtube.googleapis.com', '/youtube/v3/search', {
      'part': 'snippet', 'type': 'video', 'q': term,
      'maxResults': limit.clamp(1, 25).toString(),
      'safeSearch': 'strict', 'videoEmbeddable': 'true',
      'regionCode': 'YE', 'relevanceLanguage': 'ar', 'key': _apiKey,
    });
    final response = await _client.get(uri).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      var reason = '';
      try {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        final error = body['error'] as Map<String, dynamic>?;
        reason = (error?['message'] ?? '').toString();
        final errors = error?['errors'] as List?;
        if (errors != null && errors.isNotEmpty) {
          final first = errors.first as Map?;
          final apiReason = (first?['reason'] ?? '').toString();
          if (apiReason.isNotEmpty) reason = '$reason ($apiReason)';
        }
      } catch (_) {
        reason = response.body.length > 240 ? response.body.substring(0, 240) : response.body;
      }
      throw Exception('YouTube API HTTP ${response.statusCode}${reason.isEmpty ? '' : ': $reason'}');
    }
    final root = jsonDecode(response.body) as Map<String, dynamic>;
    final items = root['items'] as List? ?? [];
    return items.map((raw) {
      final item = raw as Map<String, dynamic>;
      final id = ((item['id'] as Map?)?['videoId'] ?? '').toString();
      final snippet = item['snippet'] as Map? ?? {};
      final title = (snippet['title'] ?? 'YouTube video').toString();
      final description = (snippet['description'] ?? '').toString();
      if (id.isEmpty) return null;
      final thumbs = snippet['thumbnails'] as Map? ?? {};
      final high = thumbs['high'] as Map? ?? thumbs['default'] as Map? ?? {};
      return VideoResult(
        id: id, title: title, source: name,
        videoUrl: 'https://www.youtube.com/watch?v=$id',
        sourcePageUrl: 'https://www.youtube.com/watch?v=$id',
        thumbnailUrl: high['url']?.toString(), description: description,
      );
    }).whereType<VideoResult>().toList(growable: false);
  }
}
