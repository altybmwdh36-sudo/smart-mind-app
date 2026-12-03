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
  });

  final String id;
  final String title;
  final String description;
  final String videoUrl;
  final String sourceUrl;
}

class VideoService {
  VideoService({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  static const _base = 'https://images-api.nasa.gov';
  static const _searchTimeout = Duration(seconds: 15);
  static const _assetTimeout = Duration(seconds: 10);
  static const _maxResults = 20;
  static const _parallelAssetRequests = 4;

  Future<List<SmartVideo>> search(String query) async {
    final term = query.trim().isEmpty ? 'NASA science education' : query.trim();
    final uri = Uri.parse('$_base/search').replace(queryParameters: {
      'q': term,
      'media_type': 'video',
      'page': '1',
      'page_size': '40',
    });

    final response = await _client.get(uri).timeout(_searchTimeout);
    if (response.statusCode != 200) {
      throw Exception('NASA search failed (${response.statusCode})');
    }

    final decoded = _decodeObject(response.bodyBytes);
    final collection = decoded['collection'];
    final rawItems = collection is Map ? collection['items'] : null;
    if (rawItems is! List || rawItems.isEmpty) return const [];

    final candidates = <Map<String, dynamic>>[];
    final seenIds = <String>{};
    for (final raw in rawItems) {
      if (raw is! Map) continue;
      final dataList = raw['data'];
      if (dataList is! List || dataList.isEmpty || dataList.first is! Map) {
        continue;
      }
      final data = Map<String, dynamic>.from(dataList.first as Map);
      final id = (data['nasa_id'] ?? '').toString().trim();
      if (id.isEmpty || !seenIds.add(id)) continue;
      candidates.add(data);
      if (candidates.length >= _maxResults) break;
    }

    if (candidates.isEmpty) return const [];

    final resolved = <SmartVideo>[];
    var nextIndex = 0;

    Future<void> worker() async {
      while (true) {
        final index = nextIndex++;
        if (index >= candidates.length) return;
        final video = await _resolveVideo(candidates[index]);
        if (video != null) resolved.add(video);
      }
    }

    final workerCount = candidates.length < _parallelAssetRequests
        ? candidates.length
        : _parallelAssetRequests;
    await Future.wait(List.generate(workerCount, (_) => worker()));
    return List.unmodifiable(resolved);
  }

  Future<SmartVideo?> _resolveVideo(Map<String, dynamic> data) async {
    final id = (data['nasa_id'] ?? '').toString().trim();
    if (id.isEmpty) return null;

    try {
      final assetUri = Uri.parse('$_base/asset/${Uri.encodeComponent(id)}');
      final response = await _client.get(assetUri).timeout(_assetTimeout);
      if (response.statusCode != 200) return null;

      final decoded = _decodeObject(response.bodyBytes);
      final collection = decoded['collection'];
      final rawAssets = collection is Map ? collection['items'] : null;
      if (rawAssets is! List || rawAssets.isEmpty) return null;

      final urls = <Uri>[];
      for (final asset in rawAssets) {
        if (asset is! Map) continue;
        final href = (asset['href'] ?? '').toString().trim();
        if (href.isEmpty) continue;
        final parsed = Uri.tryParse(href);
        if (parsed == null || !parsed.hasAuthority) continue;
        if (parsed.path.toLowerCase().endsWith('.mp4')) urls.add(parsed);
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
      if (playable.scheme != 'https' && playable.scheme != 'http') return null;

      return SmartVideo(
        id: id,
        title: (data['title'] ?? 'فيديو علمي').toString(),
        description:
            (data['description'] ?? 'مادة مرئية من أرشيف NASA').toString(),
        videoUrl: playable.toString(),
        sourceUrl: 'https://images.nasa.gov/details/${Uri.encodeComponent(id)}',
      );
    } on TimeoutException {
      return null;
    } on FormatException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _decodeObject(List<int> bytes) {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map) throw const FormatException('Invalid NASA response');
    return Map<String, dynamic>.from(decoded);
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
