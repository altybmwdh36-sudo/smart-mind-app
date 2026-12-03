import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/video_result.dart';
import 'video_engine.dart';

class NasaVideoEngine implements VideoEngine {
  NasaVideoEngine({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  @override String get name => 'NASA Image and Video Library';

  @override
  Future<List<VideoResult>> search(String query, {int limit = 12}) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    final uri = Uri.https('images-api.nasa.gov','/search',{
      'q':q,'media_type':'video','page_size':limit.clamp(1,20).toString(),
    });
    final response = await _client.get(uri).timeout(const Duration(seconds:20));
    if (response.statusCode != 200) throw Exception('NASA HTTP ${response.statusCode}');
    final root = jsonDecode(response.body) as Map<String,dynamic>;
    final items = ((root['collection'] as Map?)?['items'] as List?) ?? [];
    final resolved = await Future.wait(items.map(_resolve));
    return resolved.whereType<VideoResult>().toList(growable:false);
  }

  Future<VideoResult?> _resolve(Object? raw) async {
    try {
      final item = raw as Map<String,dynamic>;
      final dataList = item['data'] as List? ?? [];
      if (dataList.isEmpty) return null;
      final data = dataList.first as Map<String,dynamic>;
      final id = cleanText(data['nasa_id']);
      if (id.isEmpty) return null;
      final response = await _client.get(Uri.https('images-api.nasa.gov','/asset/$id'))
          .timeout(const Duration(seconds:20));
      if (response.statusCode != 200) return null;
      final assetRoot = jsonDecode(response.body) as Map<String,dynamic>;
      final assets = ((assetRoot['collection'] as Map?)?['items'] as List?) ?? [];
      final url = assets.map((a)=>cleanText((a as Map?)?['href'])).firstWhere(
        (u)=>RegExp(r'\.(mp4|m4v)(\?|$)',caseSensitive:false).hasMatch(u),orElse:()=> '',
      );
      if (url.isEmpty) return null;
      String? thumb;
      for (final rawLink in (item['links'] as List? ?? [])) {
        final link = rawLink as Map;
        if (cleanText(link['rel']) == 'preview') { thumb=cleanText(link['href']); break; }
      }
      return VideoResult(
        id:id,title:cleanText(data['title']).isEmpty?id:cleanText(data['title']),
        source:name,videoUrl:url,sourcePageUrl:'https://images.nasa.gov/details/$id',
        thumbnailUrl:thumb,description:cleanText(data['description']),
      );
    } catch (_) { return null; }
  }
}
