import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/video_result.dart';
import 'video_engine.dart';

class YoutubeVideoEngine implements VideoEngine {
  YoutubeVideoEngine({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  static const _supabaseUrl = 'https://qvubvzkhwvfmjsyqbqjw.supabase.co';
  static const _anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static bool get isConfigured => _anonKey.isNotEmpty;

  final http.Client _client;
  final bool _ownsClient;

  @override
  String get name => 'YouTube';

  @override
  Future<List<VideoResult>> search(String query, {int limit = 12}) async {
    if (_anonKey.isEmpty) {
      throw StateError(
        'مفتاح الاتصال العام بـ Supabase غير مضاف إلى إعدادات بناء التطبيق.',
      );
    }

    final uri = Uri.parse('$_supabaseUrl/functions/v1/youtube-search')
        .replace(queryParameters: {
      'q': query,
      'limit': limit.clamp(1, 25).toString(),
    });

    final response = await _client.get(
      uri,
      headers: {
        'apikey': _anonKey,
        'Authorization': 'Bearer $_anonKey',
        'Accept': 'application/json',
      },
    );

    if (response.statusCode != 200) {
      String message = 'HTTP ${response.statusCode}';
      try {
        final body = jsonDecode(response.body);
        if (body is Map && body['error'] != null) {
          message = body['error'].toString();
        }
      } catch (_) {
        // Keep the HTTP status when the response is not JSON.
      }
      throw Exception('فشل بحث YouTube: $message');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['items'] is! List) {
      throw const FormatException('استجابة YouTube غير صالحة.');
    }

    return (decoded['items'] as List)
        .whereType<Map<String, dynamic>>()
        .map((item) {
      final id = cleanText(item['id']);
      if (id.isEmpty) return null;
      final watchUrl = 'https://www.youtube.com/watch?v=$id';
      return VideoResult(
        id: id,
        title: cleanText(item['title']).isEmpty
            ? 'فيديو من YouTube'
            : cleanText(item['title']),
        description: cleanText(item['description']),
        source: name,
        videoUrl: watchUrl,
        sourcePageUrl: watchUrl,
        thumbnailUrl: cleanText(item['thumbnailUrl']).isEmpty
            ? null
            : cleanText(item['thumbnailUrl']),
      );
    })
        .whereType<VideoResult>()
        .toList(growable: false);
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
