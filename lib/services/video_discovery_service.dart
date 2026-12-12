import 'dart:async';

import '../models/video_result.dart';
import 'video_engine.dart';

class VideoDiscoveryReport {
  const VideoDiscoveryReport({required this.videos, required this.engineErrors});
  final List<VideoResult> videos;
  final Map<String, String> engineErrors;
}

class VideoDiscoveryService {
  VideoDiscoveryService({required List<VideoEngine> engines})
      : _engines = List.unmodifiable(engines);

  final List<VideoEngine> _engines;

  // Arabic is always searched first. English is a secondary fallback for
  // useful material that is not adequately indexed in Arabic.
  static const _fallbacks = <String, String>{
    'حلقات الأطفال التعليمية': 'educational cartoon episodes for children Arabic learning',
    'برامج الأطفال الدينية والأخلاقية': 'Islamic educational programs for kids stories morals Arabic',
    'قصص الأنبياء للأطفال': 'prophets stories for children Islamic educational Arabic',
    'برامج الأطفال المفيدة والهادفة': 'educational children television programs science values Arabic',
    'التعليم والتحفيز الدراسي والنجاح': 'student learning study motivation success',
    'التعليم والدروس المدرسية': 'school lessons educational tutorials students',
    'الرياضيات وشرح الدروس': 'mathematics lessons tutorials for students',
    'الدين الإسلامي والقيم والأخلاق': 'Islamic values morals good character educational',
    'العفة والحشمة والحياء': 'modesty dignity respect values educational',
    'التربية والتزكية وتهذيب النفس': 'positive character education self discipline',
    'الوعي والهوية والقيم': 'identity awareness values citizenship education',
    'التربية والأسرة والتنشئة الإيجابية': 'positive parenting family education child development',
    'الإرشاد الأسري والتربوي': 'family guidance parenting education',
    'مهارات التواصل الفعّال': 'effective communication listening speaking skills',
    'تطوير الذات وبناء الشخصية': 'personal development character building self improvement',
    'مهارات الحياة والقيادة': 'life skills leadership teamwork decision making',
    'النجاح وصناعة المستقبل': 'student success goal setting future career motivation',
    'العلوم والفضاء والاختراعات': 'science space astronomy inventions engineering',
  };

  bool _isQuotaFailure(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('quotaexceeded') ||
        message.contains('quota exceeded') ||
        message.contains('http 429') ||
        message.contains('rate limit');
  }

  Future<List<VideoResult>> _searchWithRetry(
    VideoEngine engine,
    String query,
    int limit,
  ) async {
    try {
      return await engine.search(query, limit: limit)
          .timeout(const Duration(seconds: 24));
    } catch (error) {
      // A quota response is a hard stop: retrying it only wastes requests.
      if (_isQuotaFailure(error)) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 650));
      return engine.search(query, limit: limit)
          .timeout(const Duration(seconds: 24));
    }
  }

  Future<VideoDiscoveryReport> searchAll(
    String query, {
    int limitPerEngine = 50,
    Set<String> excludedEngineNames = const <String>{},
  }) async {
    final term = query.trim();
    if (term.isEmpty) {
      return const VideoDiscoveryReport(videos: [], engineErrors: {});
    }

    final fallback = _fallbacks[term];
    final videos = <VideoResult>[];
    final errors = <String, String>{};

    await Future.wait(_engines
        .where((engine) => !excludedEngineNames.contains(engine.name))
        .map((engine) async {
      Object? lastError;
      try {
        final arabicResults =
            await _searchWithRetry(engine, term, limitPerEngine);
        videos.addAll(arabicResults);

        // Keep Arabic results first, but supplement a thin result set with
        // English educational material rather than replacing Arabic results.
        if (fallback != null && engine.name != 'YouTube' && arabicResults.length < 8) {
          try {
            videos.addAll(await _searchWithRetry(engine, fallback, limitPerEngine));
          } catch (fallbackError) {
            lastError = fallbackError;
          }
        }
      } catch (error) {
        lastError = error;
        if (fallback != null && engine.name != 'YouTube') {
          try {
            videos.addAll(await _searchWithRetry(engine, fallback, limitPerEngine));
            lastError = null;
          } catch (fallbackError) {
            lastError = fallbackError;
          }
        }
      }
      if (lastError != null) errors[engine.name] = lastError.toString();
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
