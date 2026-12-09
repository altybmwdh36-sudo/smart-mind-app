import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'backend.dart';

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
  });
  final String id, title, description, videoUrl, sourceUrl, sourceName;
  final String? thumbnailUrl, submissionId, channelId, channelName;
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

  Future<List<SmartVideo>> search(String query) async {
    final term = query.trim().isEmpty
        ? 'التعليم والتحفيز الدراسي والنجاح'
        : query.trim();
    _lastSearchTerm = term;
    _continuationQueryIndex = 0;
    _seenVideoIds.clear();
    final report = await _discovery.searchAll(term, limitPerEngine: 15);
    if (report.videos.isEmpty && report.engineErrors.isNotEmpty) {
      final details = report.engineErrors.entries
          .map((entry) => '${entry.key}: ${entry.value}')
          .join(' | ');
      throw VideoSearchException('فشل البحث في مصادر الفيديو: $details');
    }
    final discovered = report.videos.map(_toSmartVideo).toList();
    for (final video in discovered) {
      _seenVideoIds.add(video.id);
    }
    if (SmartMindBackend.initialized) {
      try {
        final rows = await Supabase.instance.client
            .from('video_submissions')
            .select('id,title,video_url,description,channel_id,channels(id,name)')
            .eq('status', 'approved')
            .order('created_at', ascending: false)
            .limit(50);
        final known = discovered.map((video) => video.id).toSet();
        for (final row in rows) {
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
            title: (row['title'] ?? 'فيديو منشور').toString(),
            description: (row['description'] ?? '').toString(),
            videoUrl: url,
            sourceUrl: url,
            sourceName: youtubeId != null && youtubeId.isNotEmpty ? 'YouTube' : 'SMART MIND',
            submissionId: (row['id'] ?? '').toString(),
            channelId: row['channel_id']?.toString(),
            channelName: channel?['name']?.toString(),
          ));
        }
      } catch (_) {
        // Public discovery remains available if the approved-submissions query is unavailable.
      }
    }

    final suitable = discovered.where((video) => !_isClearlyUnsuitable(video)).toList();
    suitable.sort((a, b) => _recommendationScore(b).compareTo(_recommendationScore(a)));
    return List.unmodifiable(suitable);
  }

  bool get hasMoreYouTube =>
      (_youtubeEngine?.hasMore ?? false) ||
      _continuationQueryIndex < _continuationQueries.length;

  Future<List<SmartVideo>> loadMore() async {
    if (_lastSearchTerm == null) return const [];

    // Continue the active YouTube page when possible. Once its page token
    // ends, rotate Arabic topics across every connected source, not YouTube
    // alone, so other providers can still contribute when Google's quota
    // or a particular query has no more results.
    for (var attempt = 0; attempt < 4 && hasMoreYouTube; attempt++) {
      final List<VideoResult> page;
      final engine = _youtubeEngine;
      if (engine != null && engine.hasMore) {
        page = await engine.loadMore(limit: 15);
      } else {
        final query = _continuationQueries[_continuationQueryIndex++];
        final report = await _discovery.searchAll(query, limitPerEngine: 15);
        page = report.videos;
      }

      final videos = <SmartVideo>[];
      for (final result in page) {
        final video = _toSmartVideo(result);
        if (!_seenVideoIds.add(video.id) || _isClearlyUnsuitable(video)) {
          continue;
        }
        videos.add(video);
      }
      if (videos.isNotEmpty) {
        videos.sort((a, b) =>
            _recommendationScore(b).compareTo(_recommendationScore(a)));
        return List.unmodifiable(videos);
      }
    }
    return const [];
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
  );

  void dispose() { _client?.close(); }
}
