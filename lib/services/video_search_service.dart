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
  static const _requestTimeout = Duration(seconds: 12);
  static const _searchTimeout = Duration(seconds: 28);
  final http.Client _client = http.Client();

  // These translations help the English-indexed science/media sources when
  // users select one of the app's Arabic category labels.
  static const Map<String, String> _categoryQueries = {
    'التعليم والدروس': 'education learning lessons',
    'القرآن والسيرة': 'Quran Islamic history',
    'العلوم والفضاء': 'science space astronomy',
    'الرياضيات': 'mathematics math',
    'الأسرة والتربية': 'family parenting child education',
    'الإبداع والاختراعات': 'inventions innovation engineering',
    'اللغات والثقافة': 'languages culture',
    'الفكاهة الهادفة': 'clean educational comedy',
  };

  String _sourceQuery(String query) {
    final normalized = query.trim();
    return _categoryQueries[normalized] ?? normalized;
  }

  Future<List<VideoResult>> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return [];

    final sourceQuery = _sourceQuery(q);
    final groups = await Future.wait([
      _safe(() => _searchWikimedia(sourceQuery)),
      _safe(() => _searchArchive(sourceQuery)),
      _safe(() => _searchNasa(sourceQuery)),
    ]);

    final seen = <String>{};
    return groups.expand((items) => items)
        .where((video) => seen.add(video.url))
        .take(30)
        .toList();
  }

  Future<List<VideoResult>> _safe(
    Future<List<VideoResult>> Function() task,
  ) async {
    try {
      return await task().timeout(_searchTimeout);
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
      'gsrlimit': '15',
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
      final mime = (info['mime'] ?? '').toString().toLowerCase();
      final url = (info['url'] ?? '').toString();
      final playable = mime == 'video/mp4' || mime == 'video/webm';
      if (!playable || url.isEmpty) return null;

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
    final escaped = q.replaceAll(r'\\', r'\\\\').replaceAll('"', r'\"');
    final phrase = '"$escaped"';
    final uri = Uri.https('archive.org', '/advancedsearch.php', {
      'q': 'mediatype:movies AND (title:$phrase OR description:$phrase)',
      'fl[]': ['identifier', 'title', 'description'],
      'rows': '8',
      'page': '1',
      'output': 'json',
    });

    final data = await _getJson(uri);
    final docs = data['response']?['docs'] as List? ?? [];
    final lookups = docs.take(8).map((raw) async {
      final doc = Map<String, dynamic>.from(raw as Map);
      final id = (doc['identifier'] ?? '').toString();
      if (id.isEmpty) return null;

      try {
        final meta = await _getJson(
          Uri.https('archive.org', '/metadata/$id'),
        );
        final files = meta['files'] as List? ?? [];
        final video = files.whereType<Map>().firstWhere(
          (file) {
            final name = (file['name'] ?? '').toString().toLowerCase();
            final format = (file['format'] ?? '').toString().toLowerCase();
            return name.endsWith('.mp4') &&
                (file['source'] == 'original' ||
                    format.contains('mpeg4') ||
                    format.contains('h.264'));
          },
          orElse: () => {},
        );
        final filename = (video['name'] ?? '').toString();
        if (filename.isEmpty) return null;

        return VideoResult(
          title: (doc['title'] ?? id).toString(),
          source: 'Internet Archive',
          url: 'https://archive.org/download/$id/${Uri.encodeComponent(filename)}',
          description: (doc['description'] ?? '').toString(),
        );
      } catch (_) {
        return null;
      }
    });

    return (await Future.wait(lookups)).whereType<VideoResult>().toList();
  }

  Future<List<VideoResult>> _searchNasa(String q) async {
    final uri = Uri.https('images-api.nasa.gov', '/search', {
      'q': q,
      'media_type': 'video',
      'page_size': '8',
    });

    final data = await _getJson(uri);
    final items = data['collection']?['items'] as List? ?? [];
    final lookups = items.take(8).map((raw) async {
      final item = Map<String, dynamic>.from(raw as Map);
      final dataList = item['data'] as List? ?? [];
      if (dataList.isEmpty) return null;

      final metadata = Map<String, dynamic>.from(dataList.first as Map);
      final nasaId = (metadata['nasa_id'] ?? '').toString();
      if (nasaId.isEmpty) return null;

      final links = item['links'] as List? ?? [];
      final thumb = links.isNotEmpty
          ? (links.first as Map)['href']?.toString()
          : null;

      try {
        final assets = await _getJson(
          Uri.https('images-api.nasa.gov', '/asset/$nasaId'),
        );
        final assetItems = assets['collection']?['items'] as List? ?? [];
        final mp4 = assetItems
            .map((entry) => (entry as Map)['href']?.toString() ?? '')
            .firstWhere(
              (url) => url.toLowerCase().split('?').first.endsWith('.mp4'),
              orElse: () => '',
            );
        if (mp4.isEmpty) return null;

        return VideoResult(
          title: (metadata['title'] ?? 'NASA video').toString(),
          source: 'NASA',
          url: mp4,
          thumbnail: thumb,
          description: (metadata['description'] ?? '').toString(),
        );
      } catch (_) {
        return null;
      }
    });

    return (await Future.wait(lookups)).whereType<VideoResult>().toList();
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final response = await _client.get(uri, headers: {
      'Accept': 'application/json',
      'User-Agent': 'SMART-MIND-App/1.0',
    }).timeout(_requestTimeout);

    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode} from ${uri.host}');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Unexpected API response');
    }
    return decoded;
  }

  void dispose() => _client.close();
}
