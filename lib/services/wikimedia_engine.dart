import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/video_result.dart';
import 'video_engine.dart';

class WikimediaEngine implements VideoEngine {
  WikimediaEngine({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  @override
  String get name => 'Wikimedia Commons';

  @override
  Future<List<VideoResult>> search(String query, {int limit = 12}) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
      'action': 'query',
      'generator': 'search',
      'gsrsearch': 'filetype:video $q',
      'gsrnamespace': '6',
      'gsrlimit': limit.clamp(1, 50).toString(),
      'prop': 'imageinfo',
      'iiprop': 'url|extmetadata',
      'iiurlwidth': '480',
      'format': 'json',
    });
    final response = await _client.get(uri, headers: {
      'Accept': 'application/json',
      'User-Agent': 'SmartMindApp/1.0 (Android; video discovery)',
    }).timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw Exception('Wikimedia HTTP ${response.statusCode}');
    }
    final root = jsonDecode(response.body) as Map<String, dynamic>;
    if (root['error'] is Map) {
      final error = root['error'] as Map;
      throw Exception('Wikimedia API ${cleanText(error['code'])}: ${cleanText(error['info'])}');
    }
    final pages = ((root['query']?['pages'] as Map<String, dynamic>?)?.values.toList()) ?? <dynamic>[];
    final results = <VideoResult>[];
    for (final raw in pages) {
      final page = raw as Map<String, dynamic>;
      final imageInfo = page['imageinfo'] as List? ?? [];
      final info = imageInfo.isEmpty ? null : imageInfo.first as Map<String, dynamic>;
      final original = cleanText(info?['url']);
      if (original.isEmpty || !RegExp(r'\.(mp4|webm|ogv)(\?|$)', caseSensitive: false).hasMatch(original)) continue;
      final meta = info?['extmetadata'] as Map<String, dynamic>? ?? {};
      final title = cleanText(page['title']).replaceFirst('File:', '');
      results.add(VideoResult(
        id: cleanText(page['pageid']),
        title: title,
        source: name,
        videoUrl: original,
        sourcePageUrl: 'https://commons.wikimedia.org/wiki/${Uri.encodeComponent(cleanText(page['title']))}',
        license: cleanText(meta['LicenseShortName']?['value']).isEmpty ? null : cleanText(meta['LicenseShortName']?['value']),
        thumbnailUrl: cleanText(info?['thumburl']).isEmpty ? null : cleanText(info?['thumburl']),
        description: cleanText(meta['ImageDescription']?['value']),
      ));
    }
    return results;
  }
}
