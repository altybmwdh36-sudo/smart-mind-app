import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'backend.dart';
import 'content_safety.dart';

import '../models/video_result.dart';
import 'internet_archive_engine.dart';
import 'nasa_video_engine.dart';
import 'video_discovery_service.dart';
import 'wikimedia_engine.dart';
import 'youtube_data_engine.dart';

class SmartVideo {
  const SmartVideo({
    required this.id, required this.title, required this.description,
    required this.videoUrl, required this.sourceUrl, required this.sourceName,
    this.thumbnailUrl,
    this.submissionId,
    this.channelId,
    this.channelName,
    this.downloadable = false,
  });
  final String id, title, description, videoUrl, sourceUrl, sourceName;
  final String? thumbnailUrl, submissionId, channelId, channelName;
  final bool downloadable;
}

class VideoSearchException implements Exception {
  const VideoSearchException(this.message);
  final String message;
  @override
  String toString() => message;
}

class VideoService {
  VideoService({http.Client? client, String? youtubeApiKey}) : _client = client {
    final key = youtubeApiKey ?? const String.fromEnvironment('YOUTUBE_API_KEY');
    _youtubeEngine = key.isNotEmpty ? YouTubeDataEngine(client: client, apiKey: key) : null;
    _discovery = VideoDiscoveryService(engines: [
      if (_youtubeEngine != null) _youtubeEngine,
      WikimediaEngine(client: client),
      InternetArchiveEngine(client: client),
      NasaVideoEngine(client: client),
    ]);
  }

  final http.Client? _client;
  late final YouTubeDataEngine? _youtubeEngine;
  late final VideoDiscoveryService _discovery;
  String? _lastSearchTerm;
  int _continuationQueryIndex = 0;
  final Set<String> _seenVideoIds = <String>{};
  final Map<String, _VideoCacheEntry> _cache = <String, _VideoCacheEntry>{};
  Map<String, String> _lastSourceErrors = const {};
  bool _youtubeTemporarilyUnavailable = false;
  bool _channelSearchActive = false;
  Future<void>? _cacheLoadFuture;

  static const Duration _cacheFreshFor = Duration(minutes: 5);
  static const Duration _cacheRetention = Duration(days: 1);
  static const String _cachePrefix = 'smart_mind_video_cache_v1_';

  String _cacheKey(String query) => Uri.encodeComponent(query.trim().toLowerCase());

  Future<void> _ensureCacheLoaded() =>
      _cacheLoadFuture ??= _loadPersistentCache();

  Future<void> _loadPersistentCache() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final now = DateTime.now();
      for (final key in preferences.getKeys().where((key) => key.startsWith(_cachePrefix))) {
        final raw = preferences.getString(key);
        if (raw == null) continue;
        try {
          final decoded = jsonDecode(raw) as Map<String, dynamic>;
          final savedAt = DateTime.tryParse((decoded['savedAt'] ?? '').toString());
          if (savedAt == null || now.difference(savedAt) > _cacheRetention) {
            await preferences.remove(key);
            continue;
          }
          final rawVideos = decoded['videos'] as List? ?? const [];
          final videos = rawVideos
              .whereType<Map>()
              .map((row) => SmartVideo(
                    id: (row['id'] ?? '').toString(),
                    title: (row['title'] ?? '').toString(),
                    description: (row['description'] ?? '').toString(),
                    videoUrl: (row['videoUrl'] ?? '').toString(),
                    sourceUrl: (row['sourceUrl'] ?? '').toString(),
                    sourceName: (row['sourceName'] ?? '').toString(),
                    thumbnailUrl: row['thumbnailUrl']?.toString(),
                    submissionId: row['submissionId']?.toString(),
                    channelId: row['channelId']?.toString(),
                    channelName: row['channelName']?.toString(),
                    downloadable: row['downloadable'] == true,
                  ))
              .where((video) => video.id.isNotEmpty && video.videoUrl.isNotEmpty)
              .toList(growable: false);
          if (videos.isNotEmpty) {
            _cache[key.substring(_cachePrefix.length)] =
                _VideoCacheEntry(List.unmodifiable(videos), savedAt);
          }
        } catch (_) {
          await preferences.remove(key);
        }
      }
    } catch (_) {
      // A cache failure must never prevent live discovery from working.
    }
  }

  Future<void> _persistCache(String key, _VideoCacheEntry entry) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final videos = entry.videos.map((video) => <String, Object?>{
            'id': video.id,
            'title': video.title,
            'description': video.description,
            'videoUrl': video.videoUrl,
            'sourceUrl': video.sourceUrl,
            'sourceName': video.sourceName,
            'thumbnailUrl': video.thumbnailUrl,
            'submissionId': video.submissionId,
            'channelId': video.channelId,
            'channelName': video.channelName,
            'downloadable': video.downloadable,
          }).toList(growable: false);
      await preferences.setString('$_cachePrefix$key', jsonEncode({
        'savedAt': entry.savedAt.toIso8601String(),
        'videos': videos,
      }));
    } catch (_) {
      // Local caching is an optimization; provider results remain usable if it fails.
    }
  }

  Map<String, String> get lastSourceErrors => Map.unmodifiable(_lastSourceErrors);

  // YouTube Data API is Google's supported video-search API. When one
  // result page ends, continue with other Arabic knowledge topics instead
  // of making the Reels feed depend on a single search phrase.
  static const _continuationQueries = <String>[
    'التعليم والدروس المدرسية',
    'العلوم والفضاء والاختراعات',
    'الرياضيات وشرح الدروس',
    'الدين الإسلامي والقيم والأخلاق',
    'مهارات التواصل الفعّال',
    'تطوير الذات وبناء الشخصية',
    'مهارات الحياة والقيادة',
    'النجاح وصناعة المستقبل',
    'التربية والأسرة والتنشئة الإيجابية',
    'قصص تعليمية هادفة باللغة العربية',
  ];

  static final _arabicText = RegExp(r'[\u0600-\u06FF]');
  static const _priorityTerms = <String>[
    'تعليم', 'تعلم', 'دراسة', 'طلاب', 'مدرسة', 'نجاح', 'تفوق',
    'قرآن', 'إسلام', 'أخلاق', 'قيم', 'عفة', 'حشمة', 'حياء',
    'تربية', 'تزكية', 'أسرة', 'أبناء', 'طفل', 'تواصل',
    'شخصية', 'تطوير الذات', 'قيادة', 'مهارات الحياة', 'أهداف',
    'مستقبل', 'علوم', 'فضاء', 'اختراعات',
  ];

  bool _isClearlyUnsuitable(SmartVideo video) {
    final text = '${video.title} ${video.description}'.toLowerCase();
    const blockedTerms = <String>[
      'pornography', 'pornographic', 'xxx video', 'erotic video',
      'explicit nudity', 'graphic gore', 'beheading video',
      'إباحية صريحة', 'مواد إباحية', 'تعري فاضح', 'مشاهد جنسية صريحة',
      'مشاهد دموية صادمة', 'قطع الرؤوس',
    ];
    return blockedTerms.any(text.contains);
  }

  int _recommendationScore(SmartVideo video) {
    final titleHasArabic = _arabicText.hasMatch(video.title);
    final descriptionHasArabic = _arabicText.hasMatch(video.description);
    final text = '${video.title} ${video.description}'.toLowerCase();
    var score = titleHasArabic ? 100 : 0;
    if (descriptionHasArabic) score += 25;
    for (final term in _priorityTerms) {
      if (text.contains(term)) score += 3;
    }
    return score;
  }

  Future<List<SmartVideo>> searchFromChannel(
    String query, {
    required String channelId,
  }) async {
    final term = query.trim();
    if (SmartMindContentSafety.isBlockedSearch(term)) {
      throw const VideoSearchException(SmartMindContentSafety.warning);
    }
    _lastSearchTerm = term;
    _continuationQueryIndex = 0;
    _youtubeTemporarilyUnavailable = false;
    _channelSearchActive = true;
    _lastSourceErrors = const {};
    _seenVideoIds.clear();
    final youtubeEngine = _youtubeEngine;
    if (youtubeEngine == null) {
      throw const VideoSearchException('مصدر دروس الأستاذ محمد الدوكري غير متاح حالياً.');
    }
    final results = await youtubeEngine.searchFromChannel(
      channelId,
      term,
      limit: 15,
    );
    final videos = results.map(_toSmartVideo)
        .where((video) => !_isClearlyUnsuitable(video) &&
            !SmartMindContentSafety.containsBlockedText('${video.title} ${video.description}'))
        .toList(growable: false);
    for (final video in videos) {
      _seenVideoIds.add(video.id);
    }
    return List.unmodifiable(videos);
  }

  Future<List<SmartVideo>> search(String query) async {
    final term = query.trim().isEmpty
        ? 'التعليم والتحفيز الدراسي والنجاح'
        : query.trim();
    // Reject before cache lookup or any request to Google/YouTube/other providers.
    if (SmartMindContentSafety.isBlockedSearch(term)) {
      throw const VideoSearchException(SmartMindContentSafety.warning);
    }
    _lastSearchTerm = term;
    _continuationQueryIndex = 0;
    _youtubeTemporarilyUnavailable = false;
    _channelSearchActive = false;
    _lastSourceErrors = const {};
    _seenVideoIds.clear();
    await _ensureCacheLoaded();

    final cacheKey = _cacheKey(term);
    var cached = _cache[cacheKey];
    if (cached != null && DateTime.now().difference(cached.savedAt) > _cacheRetention) {
      _cache.remove(cacheKey);
      try {
        final preferences = await SharedPreferences.getInstance();
        await preferences.remove('$_cachePrefix$cacheKey');
      } catch (_) {}
      cached = null;
    }
    if (cached != null && DateTime.now().difference(cached.savedAt) < _cacheFreshFor) {
      _youtubeTemporarilyUnavailable = true;
      for (final video in cached.videos) {
        _seenVideoIds.add(video.id);
      }
      return List.unmodifiable(cached.videos.where((video) =>
          !SmartMindContentSafety.containsBlockedText('${video.title} ${video.description}')));
    }

    final report = await _discovery.searchAll(term, limitPerEngine: 15);
    _lastSourceErrors = report.engineErrors;
    if (report.engineErrors.containsKey('YouTube')) {
      _youtubeTemporarilyUnavailable = true;
    }
    if (report.videos.isEmpty && cached != null) {
      // If every provider is temporarily unavailable, keep the last known
      // results visible instead of replacing a working feed with an error.
      final safeCached = cached.videos.where((video) =>
          !SmartMindContentSafety.containsBlockedText('${video.title} ${video.description}')).toList(growable: false);
      for (final video in safeCached) {
        _seenVideoIds.add(video.id);
      }
      return List.unmodifiable(safeCached);
    }
    if (report.videos.isEmpty && report.engineErrors.isNotEmpty) {
      final details = report.engineErrors.entries
          .map((entry) => '${entry.key}: ${entry.value}')
          .join(' | ');
      throw VideoSearchException('تعذّر الوصول إلى مصادر الفيديو حاليًا: $details');
    }
    final discovered = report.videos.map(_toSmartVideo).toList();
    for (final video in discovered) {
      _seenVideoIds.add(video.id);
    }
    if (SmartMindBackend.initialized) {
      try {
        final rows = await Supabase.instance.client
            .from('video_submissions')
            .select('id,title,video_url,thumbnail_url,description,channel_id,channels(id,name)')
            .eq('status', 'approved')
            .order('created_at', ascending: false)
            .limit(50);
        final known = discovered.map((video) => video.id).toSet();
        for (final row in rows) {
          final rowTitle = (row['title'] ?? '').toString();
          final rowDescription = (row['description'] ?? '').toString();
          if (SmartMindContentSafety.containsBlockedText('$rowTitle $rowDescription')) continue;
          final url = (row['video_url'] ?? '').toString();
          final uri = Uri.tryParse(url);
          if (uri == null || !{'http', 'https'}.contains(uri.scheme) || uri.host.isEmpty) continue;
          final host = uri.host.toLowerCase();
          String? youtubeId;
          if (host == 'youtu.be' && uri.pathSegments.isNotEmpty) {
            youtubeId = uri.pathSegments.first;
          } else if (host.contains('youtube.com') || host.contains('youtube-nocookie.com')) {
            youtubeId = uri.queryParameters['v'];
            if ((youtubeId == null || youtubeId.isEmpty) && uri.pathSegments.length >= 2 &&
                {'shorts', 'embed', 'live'}.contains(uri.pathSegments.first)) {
              youtubeId = uri.pathSegments[1];
            }
          }
          final id = youtubeId != null && youtubeId.isNotEmpty
              ? 'YouTube:' + youtubeId
              : 'submitted:' + (row['id'] ?? '').toString();
          if (!known.add(id)) continue;
          final channelData = row['channels'];
          final channel = channelData is Map ? channelData : null;
          discovered.add(SmartVideo(
            id: id,
            title: rowTitle.isEmpty ? 'فيديو منشور' : rowTitle,
            description: rowDescription,
            videoUrl: url,
            sourceUrl: url,
            sourceName: youtubeId != null && youtubeId.isNotEmpty
                ? 'YouTube'
                : (_isSmartMindHostedVideoUrl(url) ? 'SMART MIND' : 'مصدر خارجي'),
            thumbnailUrl: (row['thumbnail_url'] ?? '').toString().trim().isEmpty
                ? null
                : row['thumbnail_url'].toString().trim(),
            downloadable: _isSmartMindHostedVideoUrl(url),
            submissionId: (row['id'] ?? '').toString(),
            channelId: row['channel_id']?.toString(),
            channelName: channel?['name']?.toString(),
          ));
        }
      } catch (_) {
        // Public discovery remains available if the approved-submissions query is unavailable.
      }
    }

    final suitable = discovered.where((video) =>
        !_isClearlyUnsuitable(video) &&
        !SmartMindContentSafety.containsBlockedText('${video.title} ${video.description}')).toList();
    suitable.sort((a, b) => _recommendationScore(b).compareTo(_recommendationScore(a)));
    final result = List<SmartVideo>.unmodifiable(suitable);
    if (result.isNotEmpty) {
      final entry = _VideoCacheEntry(result, DateTime.now());
      _cache[cacheKey] = entry;
      await _persistCache(cacheKey, entry);
    }
    return result;
  }

  /// True while any provider continuation topic remains. Kept under the
  /// legacy getter name because the UI already uses it to request more.
  bool get hasMore => _channelSearchActive
      ? ((_youtubeEngine?.hasMore ?? false) && !_youtubeTemporarilyUnavailable)
      : (((_youtubeEngine?.hasMore ?? false) && !_youtubeTemporarilyUnavailable) ||
          _continuationQueryIndex < _continuationQueries.length);

  bool get hasMoreYouTube => hasMore;

  Future<List<SmartVideo>> loadMore() async {
    if (_lastSearchTerm == null || !hasMore) return const [];

    if (_channelSearchActive) {
      final engine = _youtubeEngine;
      if (engine == null || !engine.hasMore) return const [];
      final page = await engine.loadMore(limit: 15);
      final videos = <SmartVideo>[];
      for (final result in page) {
        final video = _toSmartVideo(result);
        if (_seenVideoIds.add(video.id) && !_isClearlyUnsuitable(video) &&
            !SmartMindContentSafety.containsBlockedText('${video.title} ${video.description}')) {
          videos.add(video);
        }
      }
      return List.unmodifiable(videos);
    }

    // A failed YouTube request (including quota exhaustion) must not block
    // other independent providers. Mark it unavailable for this feed session
    // and rotate through the remaining Arabic topics and providers.
    for (var attempt = 0; attempt < 4 && hasMore; attempt++) {
      List<VideoResult> page = const [];
      final engine = _youtubeEngine;
      if (engine != null && engine.hasMore && !_youtubeTemporarilyUnavailable) {
        try {
          page = await engine.loadMore(limit: 15);
        } catch (error) {
          _youtubeTemporarilyUnavailable = true;
          _lastSourceErrors = {
            ..._lastSourceErrors,
            'YouTube': error.toString(),
          };
        }
      } else if (_continuationQueryIndex < _continuationQueries.length) {
        final query = _continuationQueries[_continuationQueryIndex++];
        final report = await _discovery.searchAll(
          query,
          limitPerEngine: 15,
          excludedEngineNames: _youtubeTemporarilyUnavailable
              ? const <String>{'YouTube'}
              : const <String>{},
        );
        _lastSourceErrors = {
          ..._lastSourceErrors,
          ...report.engineErrors,
        };
        page = report.videos;
      }

      final videos = <SmartVideo>[];
      for (final result in page) {
        final video = _toSmartVideo(result);
        if (!_seenVideoIds.add(video.id) || _isClearlyUnsuitable(video) ||
            SmartMindContentSafety.containsBlockedText('${video.title} ${video.description}')) {
          continue;
        }
        videos.add(video);
      }
      if (videos.isNotEmpty) {
        videos.sort((a, b) =>
            _recommendationScore(b).compareTo(_recommendationScore(a)));
        final cacheKey = _cacheKey(_lastSearchTerm!);
        final existing = _cache[cacheKey];
        final updated = _VideoCacheEntry(
          List<SmartVideo>.unmodifiable([
            ...?existing?.videos,
            ...videos,
          ]),
          DateTime.now(),
        );
        _cache[cacheKey] = updated;
        await _persistCache(cacheKey, updated);
        return List.unmodifiable(videos);
      }

      // An empty YouTube page can still have a continuation token. If it
      // does not, the next iteration rotates to the independent providers.
      if (engine != null && engine.hasMore && !_youtubeTemporarilyUnavailable) {
        continue;
      }
    }
    return const [];
  }

  bool _isSmartMindHostedVideoUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    const configuredBackend = String.fromEnvironment('SUPABASE_URL');
    final backend = Uri.tryParse(configuredBackend);
    if (uri == null || backend == null || backend.host.isEmpty ||
        uri.scheme != 'https' || uri.host.toLowerCase() != backend.host.toLowerCase()) {
      return false;
    }
    final parts = uri.pathSegments;
    return parts.length >= 6 && parts[0] == 'storage' && parts[1] == 'v1' &&
        parts[2] == 'object' && parts[3] == 'public' &&
        parts[4] == 'smart-mind-videos';
  }

  bool _hasReusableDownloadLicense(String? rawLicense) {
    final license = (rawLicense ?? '').toLowerCase().replaceAll('-', ' ').trim();
    return license.contains('cc0') || license.contains('public domain') ||
        license.contains('cc by') || license.contains('cc by sa');
  }

  SmartVideo _toSmartVideo(VideoResult video) => SmartVideo(
    id: video.source == 'YouTube'
        ? 'YouTube:${video.id}'
        : (video.source == 'NASA Image and Video Library'
            ? 'nasa:${video.id}'
            : '${video.source}:${video.id}'),
    title: video.title,
    description: video.description,
    videoUrl: video.videoUrl,
    sourceUrl: video.sourcePageUrl ?? video.videoUrl,
    sourceName: video.source,
    thumbnailUrl: video.thumbnailUrl,
    downloadable: _hasReusableDownloadLicense(video.license),
  );

  void dispose() { _client?.close(); }
}

class _VideoCacheEntry {
  const _VideoCacheEntry(this.videos, this.savedAt);
  final List<SmartVideo> videos;
  final DateTime savedAt;
}
