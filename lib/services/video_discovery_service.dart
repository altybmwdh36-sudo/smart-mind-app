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

  /// Curated English equivalents help international public-media catalogs
  /// discover material when Arabic metadata is sparse.
  static const _fallbacks = <String, String>{
    'التحفيز الدراسي': 'student motivation learning study success',
    'التحفيز والنجاح': 'student motivation learning study success',
    'التفوق والنجاح': 'academic achievement student success',
    'تنظيم الوقت': 'student time management study skills',
    'العلوم والفضاء': 'space astronomy science education',
    'الفضاء': 'space exploration astronomy',
    'الرياضيات': 'mathematics lessons education',
    'التعليم والدروس': 'school lessons educational tutorials',
    'الاختراعات': 'inventions science engineering',
    'الاختراعات والتقنية': 'inventions science technology engineering',
    'الدين والأخلاق': 'Islamic education ethics values',
    'القرآن والسيرة': 'Quran prophets stories seerah',
    'الرياضة والصحة': 'educational sports health teamwork',
    'الثقافة والمجتمع': 'culture society social education',
  };

  /// Try the full phrase first, then broader terms, then a curated equivalent.
  /// Public media APIs often treat words as AND, so shorter fallbacks can help.
  List<String> queryCandidates(String query) {
    final term = query.trim();
    if (term.isEmpty) return const [];

    final words = term.split(RegExp(r'\\s+')).where((word) => word.isNotEmpty).toList();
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
