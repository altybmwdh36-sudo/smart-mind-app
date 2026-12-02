import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/video_result.dart';

class VideoSearchCache {
  static const _prefix = 'smart_mind_search_cache_v1_';

  Future<void> save(String query, List<VideoResult> videos) async {
    final key = _key(query);
    final payload = {
      'savedAt': DateTime.now().toUtc().toIso8601String(),
      'videos': videos.map((video) => video.toJson()).toList(),
    };
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(payload));
  }

  Future<List<VideoResult>> read(String query) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(query));
    if (raw == null) return const [];
    try {
      final payload = jsonDecode(raw) as Map<String, dynamic>;
      final savedAt = DateTime.tryParse(payload['savedAt'] as String? ?? '');
      if (savedAt == null || DateTime.now().toUtc().difference(savedAt).inDays >= 7) {
        await prefs.remove(_key(query));
        return const [];
      }
      final items = payload['videos'] as List? ?? const [];
      return items
          .whereType<Map>()
          .map((item) => VideoResult.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false);
    } catch (_) {
      await prefs.remove(_key(query));
      return const [];
    }
  }

  String _key(String query) => '$_prefix${query.trim().toLowerCase()}';
}
