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
  String? _nextPageToken;
  String? _lastQuery;
  String? _lastChannelId;

  bool get hasMore => _nextPageToken != null && _nextPageToken!.isNotEmpty;

  @override
  String get name => 'YouTube';

  @override
  Future<List<VideoResult>> search(String query, {int limit = 15}) async {
    _lastQuery = query.trim();
    _lastChannelId = null;
    _nextPageToken = null;
    return _fetchPage(_lastQuery!, limit: limit, pageToken: null);
  }

  /// Fetches the current YouTube most-popular chart for Yemen.
  /// Uses videos.list (low quota cost) rather than repeated search.list calls.
  Future<List<VideoResult>> fetchMostPopular({int limit = 15}) async {
    if (_apiKey.isEmpty) throw StateError('YOUTUBE_API_KEY is not configured');
    final params = <String, String>{
      'part': 'snippet',
      'chart': 'mostPopular',
      'regionCode': 'YE',
      'maxResults': limit.clamp(1, 50).toString(),
      'hl': 'ar',
      'key': _apiKey,
    };
    final uri = Uri.https('youtube.googleapis.com', '/youtube/v3/videos', params);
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
      throw Exception('YouTube trending HTTP ${response.statusCode}${reason.isEmpty ? '' : ': $reason'}');
    }
    final root = jsonDecode(response.body) as Map<String, dynamic>;
    final items = root['items'] as List? ?? [];
    return items.map((raw) {
      final item = raw as Map<String, dynamic>;
      final id = (item['id'] ?? '').toString();
      final snippet = item['snippet'] as Map? ?? {};
      if (id.isEmpty) return null;
      final thumbs = snippet['thumbnails'] as Map? ?? {};
      final high = thumbs['high'] as Map? ?? thumbs['medium'] as Map? ?? thumbs['default'] as Map? ?? {};
      return VideoResult(
        id: id,
        title: (snippet['title'] ?? 'YouTube video').toString(),
        source: name,
        videoUrl: 'https://www.youtube.com/watch?v=$id',
        sourcePageUrl: 'https://www.youtube.com/watch?v=$id',
        thumbnailUrl: high['url']?.toString(),
        description: (snippet['description'] ?? '').toString(),
      );
    }).whereType<VideoResult>().toList(growable: false);
  }

  Future<List<VideoResult>> searchFromChannel(
    String channelId,
    String query, {
    int limit = 15,
  }) async {
    _lastQuery = query.trim();
    _lastChannelId = channelId.trim();
    _nextPageToken = null;
    if (_lastChannelId!.isEmpty) return const [];
    return _fetchPage(
      _lastQuery!,
      limit: limit,
      pageToken: null,
      channelId: _lastChannelId,
    );
  }

  Future<List<VideoResult>> loadMore({int limit = 15}) async {
    final term = _lastQuery;
    final token = _nextPageToken;
    if (term == null || term.isEmpty || token == null || token.isEmpty) return [];
    return _fetchPage(term, limit: limit, pageToken: token, channelId: _lastChannelId);
  }

  Future<List<VideoResult>> _fetchPage(String term, {required int limit, required String? pageToken, String? channelId}) async {
    if (_apiKey.isEmpty) throw StateError('YOUTUBE_API_KEY is not configured');
    if (term.isEmpty) return [];
    final params = <String, String>{
      'part': 'snippet', 'type': 'video', 'q': term,
      'maxResults': limit.clamp(1, 15).toString(),
      'safeSearch': 'strict', 'videoEmbeddable': 'true',
      'regionCode': 'YE', 'relevanceLanguage': 'ar', 'key': _apiKey,
      if (channelId != null && channelId.isNotEmpty) 'channelId': channelId,
    };
    if (pageToken != null && pageToken.isNotEmpty) params['pageToken'] = pageToken;
    final uri = Uri.https('youtube.googleapis.com', '/youtube/v3/search', params);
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
    _nextPageToken = (root['nextPageToken'] ?? '').toString();
    if (_nextPageToken!.isEmpty) _nextPageToken = null;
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
