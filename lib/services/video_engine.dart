import '../models/video_result.dart';

abstract interface class VideoEngine {
  String get name;
  Future<List<VideoResult>> search(String query, {int limit = 12});
}

String cleanText(Object? value) => (value ?? '').toString().trim();
