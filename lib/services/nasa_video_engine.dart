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
    final items = collection['items'] as List? ?? [];
    final resolved = await Future.wait(items.map(_resolveItem));
    return resolved.whereType<VideoResult>().toList(growable: false);
  }

  Future<VideoResult?> _resolveItem(Object? raw) async {
    try {
      final item = raw as Map<String, dynamic>;
      final dataItems = item['data'] as List? ?? [];
      if (dataItems.isEmpty) return null;
      final data = dataItems.first as Map<String, dynamic>;
      final id = cleanText(data['nasa_id']);
      if (id.isEmpty) return null;

      // NASA documents /asset/{nasa_id} as the media manifest endpoint.
      final assetUri = Uri.https('images-api.nasa.gov', '/asset/$id');
      final response = await _client.get(assetUri).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      final assetRoot = jsonDecode(response.body) as Map<String, dynamic>;
      final assetCollection = assetRoot['collection'] as Map<String, dynamic>? ?? {};
      final assetItems = assetCollection['items'] as List? ?? [];
      final video = assetItems
          .map((asset) => cleanText((asset as Map?)?['href']))
          .firstWhere(
            (url) => RegExp(r'\.(mp4|m4v)(\?|$)', caseSensitive: false).hasMatch(url),
            orElse: () => '',
          );
      if (video.isEmpty) return null;

      String? thumbnail;
      final links = item['links'] as List? ?? [];
      for (final link in links) {
        final map = link as Map;
        if (cleanText(map['rel']) == 'preview') {
          final href = cleanText(map['href']);
          if (href.isNotEmpty) thumbnail = href;
          break;
        }
      }
      return VideoResult(
        id: id,
        title: cleanText(data['title']).isEmpty ? id : cleanText(data['title']),
        source: name,
        videoUrl: video,
        sourcePageUrl: 'https://images.nasa.gov/details/$id',
        thumbnailUrl: thumbnail,
        description: cleanText(data['description']),
      );
    } catch (_) {
      return null;
    }
  }
}
