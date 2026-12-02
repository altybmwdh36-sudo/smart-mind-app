import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/video_result.dart';
import 'video_engine.dart';

class InternetArchiveEngine implements VideoEngine {
  InternetArchiveEngine({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  static const _headers = {
    'Accept': 'application/json',
    'User-Agent': 'SmartMindApp/1.0 (Android; video discovery)',
  };

  @override
  String get name => 'Internet Archive';

  @override
  Future<List<VideoResult>> search(String query, {int limit = 12}) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    final uri = Uri.https('archive.org', '/advancedsearch.php', {
      'q': '(${q.replaceAll('"', '')}) AND mediatype:movies',
      'fl[]': 'identifier,title,description',
      'rows': limit.clamp(1, 30).toString(),
      'page': '1',
      'output': 'json',
    });
    final response = await _client.get(uri, headers: _headers)
        .timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw Exception('Internet Archive search HTTP ${response.statusCode}');
    }
    final root = jsonDecode(response.body) as Map<String, dynamic>;
    final docs = ((root['response'] as Map?)?['docs'] as List?) ?? [];
    final itemErrors = <String>[];
    final resolved = await Future.wait(docs.map((doc) => _resolveDocument(doc, itemErrors)));
    final results = resolved.whereType<VideoResult>().toList(growable: false);
    if (results.isEmpty && itemErrors.isNotEmpty) {
      throw Exception('Internet Archive metadata errors: ${itemErrors.take(3).join('; ')}');
    }
    return results;
  }

  Future<VideoResult?> _resolveDocument(Object? raw, List<String> errors) async {
    try {
      final doc = raw as Map<String, dynamic>;
      final id = cleanText(doc['identifier']);
      if (id.isEmpty) return null;
      final metadataUri = Uri.https('archive.org', '/metadata/$id');
      final response = await _client.get(metadataUri, headers: _headers)
          .timeout(const Duration(seconds: 25));
      if (response.statusCode != 200) {
        errors.add('$id metadata HTTP ${response.statusCode}');
        return null;
      }
      final metadata = jsonDecode(response.body) as Map<String, dynamic>;
      final files = metadata['files'] as List? ?? [];
      Map<String, dynamic>? chosen;
      for (final item in files) {
        final file = item as Map<String, dynamic>;
        final filename = cleanText(file['name']);
        final format = cleanText(file['format']).toLowerCase();
        if (filename.toLowerCase().endsWith('.mp4') &&
            (format.contains('mpeg4') || format.contains('mp4') || format.isEmpty)) {
          chosen = file;
          break;
        }
      }
      if (chosen == null) return null;
      final filename = cleanText(chosen['name']);
      final videoUri = Uri.https('archive.org', '/download/$id/$filename');
      return VideoResult(
        id: id,
        title: cleanText(doc['title']).isEmpty ? id : cleanText(doc['title']),
        source: name,
        videoUrl: videoUri.toString(),
        sourcePageUrl: 'https://archive.org/details/$id',
        thumbnailUrl: 'https://archive.org/services/img/$id',
        description: cleanText(doc['description']),
      );
    } on Exception catch (error) {
      errors.add(error.toString());
      return null;
    } catch (error) {
      errors.add('Invalid metadata response: $error');
      return null;
    }
  }
}
