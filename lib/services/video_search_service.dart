import 'dart:convert';
import 'package:http/http.dart' as http;

class VideoResult {
  const VideoResult({
    required this.title,
    required this.source,
    required this.url,
    this.thumbnail,
    this.description = '',
  });

  final String title;
  final String source;
  final String url;
  final String? thumbnail;
  final String description;
}

class VideoSearchService {
  static const _timeout = Duration(seconds: 18);
  final http.Client _client = http.Client();

  Future<List<VideoResult>> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    final groups = await Future.wait([
      _safe(() => _searchWikimedia(q)),
      _safe(() => _searchArchive(q)),
      _safe(() => _searchNasa(q)),
    ]);
    final all = groups.expand((items) => items).toList();
    final seen = <String>{};
    return all.where((v) => seen.add(v.url)).take(30).toList();
  }

  Future<List<VideoResult>> _safe(
      Future<List<VideoResult>> Function() task) async {
    try {
      return await task().timeout(_timeout);
    } catch (_) {
      return [];
    }
  }

  Future<List<VideoResult>> _searchWikimedia(String q) async {
    final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
      'action': 'query',
      'generator': 'search',
      'gsrsearch': 'filetype:video $q',
      'gsrnamespace': '6',
      'gsrlimit': '12',
      'prop': 'imageinfo',
      'iiprop': 'url|mime',
      'iiurlwidth': '480',
      'format': 'json',
      'origin': '*',
    });
    final data = await _getJson(uri);
    final pages = (data['query']?['pages'] as Map?)?.values ?? [];
    return pages.map((raw) {
      final page = Map<String, dynamic>.from(raw as Map);
      final infoList = page['imageinfo'] as List?;
      if (infoList == null || infoList.isEmpty) return null;
      final info = Map<String, dynamic>.from(infoList.first as Map);
      final mime = (info['mime'] ?? '').toString();
      final url = (info['url'] ?? '').toString();
      if (!mime.startsWith('video/') || url.isEmpty) return null;
      return VideoResult(
        title: (page['title'] ?? 'فيديو من ويكيميديا').toString(),
        source: 'Wikimedia Commons',
        url: url,
        thumbnail: info['thumburl']?.toString(),
        description: 'تحقق من ترخيص الملف وشروط إعادة استخدامه.',
      );
    }).whereType<VideoResult>().toList();
  }

  Future<List<VideoResult>> _searchArchive(String q) async {
    final uri = Uri.https('archive.org', '/advancedsearch.php', {
      'q': 'mediatype:movies AND ($q)',
      'fl[]': ['identifier', 'title', 'description'],
      'rows': '12',
      'page': '1',
      'output': 'json',
    });
    final data = await _getJson(uri);
    final docs = data['response']?['docs'] as List? ?? [];
    final results = <VideoResult>[];
    for (final raw in docs) {
      final doc = Map<String, dynamic>.from(raw as Map);
      final id = (doc['identifier'] ?? '').toString();
      if (id.isEmpty) continue;
      try {
        final meta = await _getJson(Uri.https('archive.org', '/metadata/$id'));
        final files = meta['files'] as List? ?? [];
        final video = files.cast<dynamic>().whereType<Map>().firstWhere(
          (f) {
            final name = (f['name'] ?? '').toString().toLowerCase();
            return name.endsWith('.mp4') &&
                (f['source'] == 'original' || f['format'] == 'MPEG4');
          },
          orElse: () => {},
        );
        final filename = (video['name'] ?? '').toString();
        if (filename.isEmpty) continue;
        results.add(VideoResult(
          title: (doc['title'] ?? id).toString(),
          source: 'Internet Archive',
          url: 'https://archive.org/download/$id/${Uri.encodeComponent(filename)}',
          description: (doc['description'] ?? '').toString(),
        ));
      } catch (_) {
        continue;
      }
    }
    return results;
  }

  Future<List<VideoResult>> _searchNasa(String q) async {
    final uri = Uri.https('images-api.nasa.gov', '/search', {
      'q': q,
      'media_type': 'video',
      'page_size': '12',
    });
    final data = await _getJson(uri);
    final items = data['collection']?['items'] as List? ?? [];
    final results = <VideoResult>[];
    for (final raw in items) {
      final item = Map<String, dynamic>.from(raw as Map);
      final dataList = item['data'] as List? ?? [];
      if (dataList.isEmpty) continue;
      final metadata = Map<String, dynamic>.from(dataList.first as Map);
      final nasaId = (metadata['nasa_id'] ?? '').toString();
      if (nasaId.isEmpty) continue;
      final links = item['links'] as List? ?? [];
      String? thumb;
      if (links.isNotEmpty) {
        thumb = (links.first as Map)['href']?.toString();
      }
      try {
        final assets = await _getJson(
          Uri.https('images-api.nasa.gov', '/asset/$nasaId'),
        );
        final assetItems = assets['collection']?['items'] as List? ?? [];
        final mp4 = assetItems
            .map((e) => (e as Map)['href']?.toString() ?? '')
            .firstWhere((url) => url.toLowerCase().endsWith('.mp4'),
                orElse: () => '');
        if (mp4.isEmpty) continue;
        results.add(VideoResult(
          title: (metadata['title'] ?? 'NASA video').toString(),
          source: 'NASA',
          url: mp4,
          thumbnail: thumb,
          description: (metadata['description'] ?? '').toString(),
        ));
      } catch (_) {
        continue;
      }
    }
    return results;
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final response = await _client.get(uri, headers: {
      'Accept': 'application/json',
      'User-Agent': 'SMART-MIND-App/1.0',
    }).timeout(_timeout);
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }
    return jsonDecode(utf8.decode(response.bodyBytes))
        as Map<String, dynamic>;
  }

  void dispose() => _client.close();
}
