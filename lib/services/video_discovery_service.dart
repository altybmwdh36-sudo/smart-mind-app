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

  static const _fallbacks = <String, String>{
    'العلوم والفضاء': 'space astronomy',
    'الفضاء': 'space exploration',
    'الرياضيات': 'mathematics',
    'التعليم والدروس': 'education lessons',
    'الاختراعات': 'inventions science',
    'حلقات الأطفال التعليمية': 'برامج تعليمية للأطفال',
    'تعليم الأطفال': 'برامج تعليمية للأطفال',
    'قصص الأطفال التعليمية': 'قصص تعليمية للأطفال',
  };

  Future<VideoDiscoveryReport> searchAll(String query, {int limitPerEngine = 50}) async {
    final term = query.trim();
    if (term.isEmpty) {
      return const VideoDiscoveryReport(videos: [], engineErrors: {});
    }
    final fallback = _fallbacks[term];
    final queries = fallback == null ? [term] : [term, fallback];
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
