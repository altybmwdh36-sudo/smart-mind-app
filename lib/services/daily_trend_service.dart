import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/daily_trend_item.dart';

class DailyTrendConfig {
  const DailyTrendConfig({
    this.region = 'YE',
    this.youtubeApiKey = const String.fromEnvironment('YOUTUBE_API_KEY'),
    this.extraFeeds = const [],
  });

  final String region;
  final String youtubeApiKey;
  final List<Map<String, String>> extraFeeds;
}

class DailyTrendService {
  const DailyTrendService(this.config);

  final DailyTrendConfig config;

  Future<List<DailyTrendItem>> loadDailyTrends() async {
    final results = <DailyTrendItem>[];
    final knownUrls = <String>{};

    final key = config.youtubeApiKey.trim();
    if (key.isNotEmpty && key != 'YOUR_YOUTUBE_API_KEY') {
      final uri = Uri.https(
        'www.googleapis.com',
        '/youtube/v3/videos',
        {
          'part': 'snippet',
          'chart': 'mostPopular',
          'regionCode': config.region,
          'maxResults': '12',
          'key': key,
        },
      );

      try {
        final response = await http.get(uri).timeout(
          const Duration(seconds: 15),
        );
        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic> && decoded['items'] is List) {
            for (final raw in decoded['items'] as List) {
              if (raw is! Map) continue;
              final item = DailyTrendItem.fromYouTubeJson(
                Map<String, dynamic>.from(raw),
                config.region,
              );
              if (item.url.isNotEmpty && knownUrls.add(item.url)) {
                results.add(item);
              }
            }
          }
        }
      } catch (_) {
        // A failed source must not prevent other configured feeds from loading.
      }
    }

    for (final feed in config.extraFeeds) {
      final rawUrl = feed['url']?.trim();
      final platform = feed['platform']?.trim();
      if (rawUrl == null || rawUrl.isEmpty) continue;

      final uri = Uri.tryParse(rawUrl);
      if (uri == null || !uri.hasScheme || uri.host.isEmpty) continue;

      try {
        final response = await http.get(uri).timeout(
          const Duration(seconds: 15),
        );
        if (response.statusCode != 200) continue;

        final decoded = jsonDecode(response.body);
        final List<dynamic> items;
        if (decoded is Map<String, dynamic> && decoded['items'] is List) {
          items = decoded['items'] as List<dynamic>;
        } else if (decoded is List<dynamic>) {
          items = decoded;
        } else {
          continue;
        }

        for (final raw in items) {
          if (raw is! Map) continue;
          final item = DailyTrendItem.fromFeedJson(
            Map<String, dynamic>.from(raw),
            (platform == null || platform.isEmpty) ? 'social' : platform,
            config.region,
          );
          if (item.url.isNotEmpty && knownUrls.add(item.url)) {
            results.add(item);
          }
        }
      } catch (_) {
        // Ignore this feed and continue with the remaining configured feeds.
      }
    }

    return List<DailyTrendItem>.unmodifiable(results);
  }
}
