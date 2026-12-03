import 'dart:convert';
import 'package:http/http.dart' as http;

class SmartVideo {
  const SmartVideo({required this.id, required this.title, required this.description, required this.videoUrl, required this.sourceUrl});
  final String id, title, description, videoUrl, sourceUrl;
}

class VideoService {
  VideoService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  static const _base = 'https://images-api.nasa.gov';

  Future<List<SmartVideo>> search(String query) async {
    final term = query.trim().isEmpty ? 'NASA science education' : query.trim();
    final uri = Uri.parse('$_base/search').replace(queryParameters: {'q': term, 'media_type': 'video', 'page_size': '20'});
    final response = await _client.get(uri).timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) throw Exception('NASA request failed: ${response.statusCode}');
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final items = (decoded['collection']?['items'] as List?) ?? const [];
    final videos = <SmartVideo>[];

    for (final raw in items) {
      if (raw is! Map) continue;
      final dataList = raw['data'];
      if (dataList is! List || dataList.isEmpty || dataList.first is! Map) continue;
      final data = Map<String, dynamic>.from(dataList.first as Map);
      final id = (data['nasa_id'] ?? '').toString();
      if (id.isEmpty) continue;
      final assetUri = Uri.parse('$_base/asset/${Uri.encodeComponent(id)}');
      final assetResponse = await _client.get(assetUri).timeout(const Duration(seconds: 25));
      if (assetResponse.statusCode != 200) continue;
      final assetJson = jsonDecode(utf8.decode(assetResponse.bodyBytes));
      final assetItems = (assetJson['collection']?['items'] as List?) ?? const [];
      String? playable;
      for (final asset in assetItems) {
        if (asset is! Map) continue;
        final href = asset['href']?.toString() ?? '';
        if (href.toLowerCase().endsWith('.mp4') && !href.toLowerCase().contains('~small')) {
          playable = href;
          break;
        }
      }
      if (playable == null) {
        for (final asset in assetItems) {
          if (asset is! Map) continue;
          final href = asset['href']?.toString() ?? '';
          if (href.toLowerCase().endsWith('.mp4')) { playable = href; break; }
        }
      }
      if (playable == null) continue;
      videos.add(SmartVideo(
        id: id,
        title: (data['title'] ?? 'فيديو علمي').toString(),
        description: (data['description'] ?? 'مادة مرئية من أرشيف NASA').toString(),
        videoUrl: playable,
        sourceUrl: 'https://images.nasa.gov/details/$id',
      ));
    }
    return videos;
  }
  void dispose() => _client.close();
}
