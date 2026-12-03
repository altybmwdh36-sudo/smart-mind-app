import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class SmartVideo {
  const SmartVideo({
    required this.id,
    required this.title,
    required this.description,
    required this.videoUrl,
    required this.sourceUrl,
    required this.sourceName,
  });

  final String id;
  final String title;
  final String description;
  final String videoUrl;
  final String sourceUrl;
  final String sourceName;
}

class VideoService {
  VideoService({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  static const _nasaBase = 'https://images-api.nasa.gov';
  static const _archiveBase = 'https://archive.org';
  static const _commonsBase = 'https://commons.wikimedia.org/w/api.php';
  static const _searchTimeout = Duration(seconds: 15);
  static const _assetTimeout = Duration(seconds: 10);
  static const _perEngineLimit = 8;

  /// Searches three independent public catalogs in parallel.
  /// Each catalog can fail without preventing results from the others.
  Future<List<SmartVideo>> search(String query) async {
    final term = query.trim().isEmpty ? 'NASA science education' : query.trim();
    final results = await Future.wait<List<SmartVideo>>([
      _safeSearch(() => _searchNasa(term)),
      _safeSearch(() => _searchInternetArchive(term)),
      _safeSearch(() => _searchWikimedia(term)),
    ]);

    final merged = <SmartVideo>[];
    final seen = <String>{};
    for (final group in results) {
      for (final video in group) {
        final key = video.videoUrl.toLowerCase();
        if (seen.add(key)) merged.add(video);
      }
    }
    return List.unmodifiable(merged);
  }

  Future<List<SmartVideo>> _safeSearch(
    Future<List<SmartVideo>> Function() search,
  ) async {
    try {
      return await search();
    } catch (_) {
      return const [];
    }
  }

  Future<List<SmartVideo>> _searchNasa(String term) async {
    final uri = Uri.parse('$_nasaBase/search').replace(queryParameters: {
      'q': term,
      'media_type': 'video',
      'page': '1',
      'page_size': '30',
    });
    final response = await _client.get(uri).timeout(_searchTimeout);
    if (response.statusCode != 200) return const [];

    final decoded = _decodeObject(response.bodyBytes);
    final collection = decoded['collection'];
    final rawItems = collection is Map ? collection['items'] : null;
    if (rawItems is! List) return const [];

    final candidates = <Map<String, dynamic>>[];
    final ids = <String>{};
    for (final raw in rawItems) {
      if (raw is! Map) continue;
      final dataList = raw['data'];
      if (dataList is! List || dataList.isEmpty || dataList.first is! Map) {
        continue;
      }
      final data = Map<String, dynamic>.from(dataList.first as Map);
      final id = (data['nasa_id'] ?? '').toString().trim();
      if (id.isEmpty || !ids.add(id)) continue;
      candidates.add(data);
      if (candidates.length >= _perEngineLimit) break;
    }

    final videos = await Future.wait(candidates.map(_resolveNasaAsset));
    return videos.whereType<SmartVideo>().toList();
  }

  Future<SmartVideo?> _resolveNasaAsset(Map<String, dynamic> data) async {
    final id = (data['nasa_id'] ?? '').toString();
    try {
      final uri = Uri.parse('$_nasaBase/asset/${Uri.encodeComponent(id)}');
      final response = await _client.get(uri).timeout(_assetTimeout);
      if (response.statusCode != 200) return null;
      final decoded = _decodeObject(response.bodyBytes);
      final collection = decoded['collection'];
      final assets = collection is Map ? collection['items'] : null;
      if (assets is! List) return null;

      final urls = <Uri>[];
      for (final asset in assets) {
        if (asset is! Map) continue;
        final parsed = Uri.tryParse((asset['href'] ?? '').toString());
        if (parsed != null &&
            parsed.hasAuthority &&
            parsed.path.toLowerCase().endsWith('.mp4')) {
          urls.add(parsed);
        }
      }
      if (urls.isEmpty) return null;
      final selected = urls.firstWhere(
        (url) => !url.toString().toLowerCase().contains('~small'),
        orElse: () => urls.first,
      );
      final playable = selected.scheme == 'http' &&
              selected.host == 'images-assets.nasa.gov'
          ? selected.replace(scheme: 'https')
          : selected;
      return SmartVideo(
        id: 'nasa:$id',
        title: (data['title'] ?? 'NASA video').toString(),
        description: (data['description'] ?? 'NASA media').toString(),
        videoUrl: playable.toString(),
        sourceUrl: 'https://images.nasa.gov/details/${Uri.encodeComponent(id)}',
        sourceName: 'NASA',
      );
    } catch (_) {
      return null;
    }
  }

  Future<List<SmartVideo>> _searchInternetArchive(String term) async {
    final uri = Uri.parse('$_archiveBase/advancedsearch.php').replace(
      queryParameters: {
        'q': 'mediatype:movies AND (title:"$term" OR description:"$term")',
        'fl[]': 'identifier,title,description',
        'rows': '12',
        'page': '1',
        'output': 'json',
      },
    );
    final response = await _client.get(uri).timeout(_searchTimeout);
    if (response.statusCode != 200) return const [];
    final decoded = _decodeObject(response.bodyBytes);
    final responseData = decoded['response'];
    final docs = responseData is Map ? responseData['docs'] : null;
    if (docs is! List) return const [];

    final candidates = docs.whereType<Map>().take(_perEngineLimit).toList();
    final results = await Future.wait(candidates.map((doc) async {
      final id = (doc['identifier'] ?? '').toString().trim();
      if (id.isEmpty) return null;
      try {
        final metadataUri = Uri.parse('$_archiveBase/metadata/${Uri.encodeComponent(id)}');
        final metadataResponse =
            await _client.get(metadataUri).timeout(_assetTimeout);
        if (metadataResponse.statusCode != 200) return null;
        final metadata = _decodeObject(metadataResponse.bodyBytes);
        final files = metadata['files'];
        if (files is! List) return null;

        final mp4Files = files.whereType<Map>().where((file) {
          final name = (file['name'] ?? '').toString().toLowerCase();
          final format = (file['format'] ?? '').toString().toLowerCase();
          return name.endsWith('.mp4') || format == 'mpeg4';
        }).toList();
        if (mp4Files.isEmpty) return null;
        mp4Files.sort((a, b) {
          final aName = (a['name'] ?? '').toString();
          final bName = (b['name'] ?? '').toString();
          return aName.length.compareTo(bName.length);
        });
        final filename = (mp4Files.first['name'] ?? '').toString();
        if (filename.isEmpty) return null;

        return SmartVideo(
          id: 'archive:$id',
          title: (doc['title'] ?? id).toString(),
          description: (doc['description'] ?? '').toString(),
          videoUrl:
              '$_archiveBase/download/${Uri.encodeComponent(id)}/${Uri.encodeComponent(filename)}',
          sourceUrl: '$_archiveBase/details/${Uri.encodeComponent(id)}',
          sourceName: 'Internet Archive',
        );
      } catch (_) {
        return null;
      }
    }));
    return results.whereType<SmartVideo>().toList();
  }

  Future<List<SmartVideo>> _searchWikimedia(String term) async {
    final uri = Uri.parse(_commonsBase).replace(queryParameters: {
      'action': 'query',
      'generator': 'search',
      'gsrsearch': 'filetype:video $term',
      'gsrnamespace': '6',
      'gsrlimit': '20',
      'prop': 'imageinfo',
      'iiprop': 'url|extmetadata',
      'format': 'json',
      'origin': '*',
    });
    final response = await _client.get(uri).timeout(_searchTimeout);
    if (response.statusCode != 200) return const [];
    final decoded = _decodeObject(response.bodyBytes);
    final query = decoded['query'];
    final pages = query is Map ? query['pages'] : null;
    if (pages is! Map) return const [];

    final videos = <SmartVideo>[];
    for (final raw in pages.values) {
      if (raw is! Map) continue;
      final title = (raw['title'] ?? '').toString();
      final info = raw['imageinfo'];
      if (info is! List || info.isEmpty || info.first is! Map) continue;
      final url = (info.first['url'] ?? '').toString();
      final parsed = Uri.tryParse(url);
      // Restrict to MP4 because it is the broadly supported Android format here.
      if (parsed == null || !parsed.path.toLowerCase().endsWith('.mp4')) {
        continue;
      }
      videos.add(SmartVideo(
        id: 'commons:${raw['pageid'] ?? title}',
        title: title.replaceFirst('File:', ''),
        description: 'فيديو من ويكيميديا كومنز؛ راجع الترخيص ومعلومات الملف قبل النشر.',
        videoUrl: parsed.toString(),
        sourceUrl: 'https://commons.wikimedia.org/wiki/${Uri.encodeComponent(title.replaceAll(' ', '_'))}',
        sourceName: 'Wikimedia Commons',
      ));
      if (videos.length >= _perEngineLimit) break;
    }
    return videos;
  }

  Map<String, dynamic> _decodeObject(List<int> bytes) {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map) throw const FormatException('Invalid API response');
    return Map<String, dynamic>.from(decoded);
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
