import 'package:flutter_test/flutter_test.dart';
import 'package:smart_mind_app/models/video_result.dart';

void main() {
  test('video metadata survives cache JSON serialization', () {
    const original = VideoResult(
      id: 'sample-1',
      title: 'Science lesson',
      source: 'Wikimedia Commons',
      videoUrl: 'https://example.org/video.mp4',
      description: 'A description',
      thumbnailUrl: 'https://example.org/thumb.jpg',
      sourcePageUrl: 'https://example.org/page',
      license: 'CC BY 4.0',
    );
    final restored = VideoResult.fromJson(original.toJson());
    expect(restored.id, original.id);
    expect(restored.videoUrl, original.videoUrl);
    expect(restored.sourcePageUrl, original.sourcePageUrl);
    expect(restored.license, original.license);
  });
}
