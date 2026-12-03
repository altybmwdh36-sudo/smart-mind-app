import '../models/video_result.dart';
import 'video_engine.dart';

class VideoDiscoveryReport {
  const VideoDiscoveryReport({
    required this.videos,
    required this.engineErrors,
  });

  final List<VideoResult> videos;
  final Map<String, String> engineErrors;
}

class VideoDiscoveryService {
  VideoDiscoveryService({required List<VideoEngine> engines})
      : _engines = List.unmodifiable(engines);

  final List<VideoEngine> _engines;

  static const _fallbacks = <String, String>{
    'العلوم والفضاء': 'space astronomy',
    'الفضاء': 'space exploration',
    'الرياضيات': 'mathematics',
    'التعليم والدروس': 'education lessons',
    'الاختراعات': 'inventions science',
  };

  /// Try the complete phrase first, then progressively broader terms.
  /// Many public media APIs treat spaces as AND, which makes long searches
  /// unnecessarily restrictive and often returns no playable assets.
  List<String> queryCandidates(String query) {
    final term = query.trim();
    if (term.isEmpty) return const [];

    final words = term.split(RegExp(r'\s+')).where((word) => word.isNotEmpty).toList();
    final candidates = <String>[
      term,
      if (words.length > 2) words.take(2).join(' '),
      if (words.length > 1) words.first,
      if (_fallbacks[term] != null) _fallbacks[term]!,
    ];

    final seen = <String>{};
    return List.unmodifiable(candidates.where((candidate) {
      final key = candidate.toLowerCase().trim();
      return key.isNotEmpty && seen.add(key);
    }));
  }

  Future<VideoDiscoveryReport> searchAll(
    String query, {
    int limitPerEngine = 8,
  }) async {
    final queries = queryCandidates(query);
    if (queries.isEmpty) {
      return const VideoDiscoveryReport(videos: [], engineErrors: {});
    }

    final videos = <VideoResult>[];
    final errors = <String, String>{};

    await Future.wait(_engines.map((engine) async {
      Object? lastError;
      for (final candidate in queries) {
        try {
          final found = await engine.search(candidate, limit: limitPerEngine);
          if (found.isNotEmpty) {
            videos.addAll(found);
            return;
          }
        } catch (error) {
          lastError = error;
        }
      }
      if (lastError != null) {
        errors[engine.name] = lastError.toString();
      }
    }));

    final unique = <String, VideoResult>{};
    for (final video in videos) {
      unique.putIfAbsent('${video.source}:${video.id}', () => video);
    }

    return VideoDiscoveryReport(
      videos: List.unmodifiable(unique.values),
      engineErrors: Map.unmodifiable(errors),
    );
  }
}
