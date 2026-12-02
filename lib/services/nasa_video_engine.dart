import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/video_result.dart';
import 'video_engine.dart';

class NasaVideoEngine implements VideoEngine {
  NasaVideoEngine({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  @override
  String get name => 'NASA Image and Video Library';

  @override
  Future<List<VideoResult>> search(String query, {int limit = 12}) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    final uri = Uri.https('images-api.nasa.gov', '/search', {
      'q': q,
      'media_type': 'video',
      'page_size': limit.clamp(1, 30).toString(),
    });
    final response = await _client.get(uri).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) throw Exception('NASA HTTP ${response.statusCode}');
    final root = jsonDecode(response.body) as Map<String, dynamic>;
    final collection = root['collection'] as Map<String, dynamic>? ?? {};
    final items = (collection['items'] as List?) ?? [];
    final results = <VideoResult>[];
    for (final raw in items) {
      final item = raw as Map<String, dynamic>;
      final dataItems = item['data'] as List? ?? [];
      final data = dataItems.isEmpty ? null : dataItems.first as Map<String, dynamic>;
      final links = (item['links'] as List?) ?? [];
      final id = cleanText(data?['nasa_id']);
      if (id.isEmpty) continue;
      final assetUri = Uri.https('images-api.nasa.gov', '/asset/$id');
      final assetResponse = await _client.get(assetUri).timeout(const Duration(seconds: 20));
      if (assetResponse.statusCode != 200) continue;
      final assetRoot = jsonDecode(assetResponse.body) as Map<String, dynamic>;
      final assetCollection = assetRoot['collection'] as Map<String, dynamic>? ?? {};
      final assetItems = assetCollection['items'] as List? ?? [];
      final video = assetItems
          .map((asset) => cleanText((asset as Map?)?['href']))
          .firstWhere(
            (url) => RegExp(r'\.(mp4|m4v)(\?|$)', caseSensitive: false).hasMatch(url),
            orElse: () => '',
          );
      if (video.isEmpty) continue;
      String? thumbnail;
      for (final link in links) {
        final href = cleanText((link as Map?)?['href']);
        if (href.isNotEmpty) { thumbnail = href; break; }
      }
      results.add(VideoResult(
        id: id,
        title: cleanText(data?['title']).isEmpty ? id : cleanText(data?['title']),
        source: name,
        videoUrl: video,
        thumbnailUrl: thumbnail,
        description: cleanText(data?['description']),
      ));
    }
    return results;
  }
}
