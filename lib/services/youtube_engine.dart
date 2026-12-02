import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/video_result.dart';
import 'video_engine.dart';

/// YouTube Data API must be called through a private server proxy.
/// Never embed a Google API key in the mobile application.
class YouTubeEngine implements VideoEngine {
  YouTubeEngine({
    required String proxyUrl,
    http.Client? client,
  })  : _proxyUrl = proxyUrl.trim(),
        _client = client ?? http.Client();

  final String _proxyUrl;
  final http.Client _client;

  @override
  String get name => 'YouTube';

  @override
  Future<List<VideoResult>> search(String query, {int limit = 12}) async {
    if (_proxyUrl.isEmpty) {
      throw StateError('YouTube يحتاج عنوان خادم وسيط آمن قبل تفعيل البحث.');
    }
    final q = query.trim();
    if (q.isEmpty) return [];
    final base = Uri.tryParse(_proxyUrl);
    if (base == null || !base.hasScheme || !base.hasAuthority) {
      throw StateError('عنوان خادم YouTube الوسيط غير صالح.');
    }
    final uri = base.replace(queryParameters: {
      ...base.queryParameters,
      'q': q,
      'limit': limit.clamp(1, 25).toString(),
    });
    final response = await _client.get(uri, headers: {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 20));
    final root = jsonDecode(response.body);
    if (response.statusCode != 200) {
      final message = root is Map ? cleanText(root['error']) : '';
      throw Exception(message.isEmpty ? 'YouTube proxy HTTP ${response.statusCode}' : message);
    }
    final items = root is List ? root : (root as Map<String, dynamic>)['items'];
    if (items is! List) throw const FormatException('صيغة استجابة خادم YouTube غير صحيحة.');
    return items.map((raw) {
      final item = raw as Map<String, dynamic>;
      return VideoResult(
        id: cleanText(item['id']),
        title: cleanText(item['title']),
        source: name,
        videoUrl: 'https://www.youtube.com/watch?v=${Uri.encodeComponent(cleanText(item['id']))}',
        sourcePageUrl: 'https://www.youtube.com/watch?v=${Uri.encodeComponent(cleanText(item['id']))}',
        thumbnailUrl: cleanText(item['thumbnailUrl']).isEmpty ? null : cleanText(item['thumbnailUrl']),
        description: cleanText(item['description']),
      );
    }).where((item) => item.id.isNotEmpty && item.title.isNotEmpty && item.videoUrl.isNotEmpty).toList();
  }
}
