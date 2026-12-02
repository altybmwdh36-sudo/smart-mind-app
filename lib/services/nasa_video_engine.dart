import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/video_result.dart';
import 'video_engine.dart';

class NasaVideoEngine implements VideoEngine {
  NasaVideoEngine({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  static const _headers = {
    'Accept': 'application/json',
    'User-Agent': 'SmartMindApp/1.0 (Android; video discovery)',
  };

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
    final response = await _client.get(uri, headers: _headers)
        .timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) throw Exception('NASA search HTTP ${response.statusCode}');
    final root = jsonDecode(response.body) as Map<String, dynamic>;
    final collection = root['collection'] as Map<String, dynamic>? ?? {};
    final items = collection['items'] as List? ?? [];
    final itemErrors = <String>[];
    final resolved = await Future.wait(items.map((item) => _resolveItem(item, itemErrors)));
    final results = resolved.whereType<VideoResult>().toList(growable: false);
    if (results.isEmpty && itemErrors.isNotEmpty) {
      throw Exception('NASA manifest errors: ${itemErrors.take(3).join('; ')}');
    }
    return results;
  }

  Future<VideoResult?> _resolveItem(Object? raw, List<String> errors) async {
    try {
      final item = raw as Map<String, dynamic>;
      final dataItems = item['data'] as List? ?? [];
      if (dataItems.isEmpty) return null;
      final data = dataItems.first as Map<String, dynamic>;
      final id = cleanText(data['nasa_id']);
      if (id.isEmpty) return null;
      final assetUri = Uri.https('images-api.nasa.gov', '/asset/$id');
      final response = await _client.get(assetUri, headers: _headers)
          .timeout(const Duration(seconds: 25));
      if (response.statusCode != 200) {
        errors.add('$id manifest HTTP ${response.statusCode}');
        return null;
      }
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
    } on Exception catch (error) {
      errors.add(error.toString());
      return null;
    } catch (error) {
      errors.add('Invalid NASA manifest: $error');
      return null;
    }
  }
}
