import 'package:flutter/foundation.dart';

import 'trend_service.dart';
import 'video_service.dart';

/// A non-invasive entry point for SMART MIND discovery sources.
///
/// This service is deliberately not wired into the UI yet. Existing home,
/// Reels, publishing, playback, and saved-library flows continue to use their
/// current services until this hub has passed isolated tests and is explicitly
/// enabled by the application.
class CentralContentEngine {
  CentralContentEngine({
    TrendService? trendService,
    VideoService? videoService,
  })  : _trends = trendService ?? TrendService(),
        _videos = videoService ?? VideoService(),
        _ownsTrends = trendService == null,
        _ownsVideos = videoService == null;

  final TrendService _trends;
  final VideoService _videos;
  final bool _ownsTrends;
  final bool _ownsVideos;

  /// Shared video discovery API used by the app's home, discover and Reels
  /// surfaces. It delegates to the existing multi-provider service so playback,
  /// pagination, caching, filtering and source fallback retain their behavior.
  Future<List<SmartVideo>> searchVideos(String query) => _videos.search(query);

  bool get hasMoreVideos => _videos.hasMoreYouTube;

  Future<List<SmartVideo>> loadMoreVideos() => _videos.loadMore();

  /// Collect independent content streams. Failure of Google Trends must not
  /// block video discovery, and failure of video providers must not block
  /// topic discovery.
  Future<CentralContentSnapshot> discover(String query) async {
    final normalized = query.trim();
    final results = await Future.wait<Object>([
      _safeTrends(),
      _safeVideos(normalized),
    ]);

    return CentralContentSnapshot(
      topics: results[0] as List<TrendTopic>,
      videos: results[1] as List<SmartVideo>,
    );
  }

  Future<List<TrendTopic>> _safeTrends() async {
    try {
      return await _trends.fetchDailyTrends();
    } catch (error, stackTrace) {
      debugPrint('CentralContentEngine trends unavailable: $error');
      debugPrintStack(stackTrace: stackTrace);
      return const [];
    }
  }

  Future<List<SmartVideo>> _safeVideos(String query) async {
    try {
      return await _videos.search(query);
    } catch (error, stackTrace) {
      debugPrint('CentralContentEngine videos unavailable: $error');
      debugPrintStack(stackTrace: stackTrace);
      return const [];
    }
  }

  void dispose() {
    if (_ownsTrends) _trends.dispose();
    if (_ownsVideos) _videos.dispose();
  }
}

@immutable
class CentralContentSnapshot {
  const CentralContentSnapshot({
    required this.topics,
    required this.videos,
  });

  final List<TrendTopic> topics;
  final List<SmartVideo> videos;
}
