import '../models/video_result.dart';
import 'video_engine.dart';

class VideoDiscoveryReport {
  const VideoDiscoveryReport({required this.videos, required this.engineErrors});
  final List<VideoResult> videos;
  final Map<String, String> engineErrors;
}

class VideoDiscoveryService {
  VideoDiscoveryService({required List<VideoEngine> engines}) : _engines = List.unmodifiable(engines);
  final List<VideoEngine> _engines;

  Future<VideoDiscoveryReport> searchAll(String query, {int limitPerEngine = 8}) async {
    if (query.trim().isEmpty) {
      return const VideoDiscoveryReport(videos: [], engineErrors: {});
    }
    final videos = <VideoResult>[];
    final errors = <String, String>{};
    await Future.wait(_engines.map((engine) async {
      try {
        videos.addAll(await engine.search(query, limit: limitPerEngine));
      } catch (error) {
        errors[engine.name] = error.toString().replaceFirst('Exception: ', '');
      }
    }));
    return VideoDiscoveryReport(videos: List.unmodifiable(videos), engineErrors: Map.unmodifiable(errors));
  }
}
