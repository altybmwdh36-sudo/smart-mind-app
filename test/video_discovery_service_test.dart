import 'package:flutter_test/flutter_test.dart';
import 'package:smart_mind_app/models/video_result.dart';
import 'package:smart_mind_app/services/video_discovery_service.dart';
import 'package:smart_mind_app/services/video_engine.dart';

class _FakeEngine implements VideoEngine {
  _FakeEngine(this.name, this.handler);
  @override
  final String name;
  final Future<List<VideoResult>> Function(String query, int call) handler;
  int calls = 0;

  @override
  Future<List<VideoResult>> search(String query, {int limit = 12}) {
    calls++;
    return handler(query, calls);
  }
}

void main() {
  test('retries a temporary provider failure once', () async {
    final engine = _FakeEngine('NASA', (query, call) async {
      if (call == 1) throw Exception('temporary network failure');
      return const [
        VideoResult(
          id: 'nasa-1',
          title: 'Science lesson',
          source: 'NASA',
          videoUrl: 'https://example.test/video.mp4',
        ),
      ];
    });

    final report = await VideoDiscoveryService(engines: [engine])
        .searchAll('science');

    expect(engine.calls, 2);
    expect(report.videos, hasLength(1));
    expect(report.engineErrors, isEmpty);
  });

  test('does not retry exhausted YouTube quota and keeps other sources', () async {
    final youtube = _FakeEngine('YouTube', (query, call) async {
      throw Exception('YouTube API HTTP 403 quotaExceeded');
    });
    final nasa = _FakeEngine('NASA', (query, call) async => const [
          VideoResult(
            id: 'nasa-2',
            title: 'Arabic science lesson',
            source: 'NASA',
            videoUrl: 'https://example.test/lesson.mp4',
          ),
        ]);

    final report = await VideoDiscoveryService(engines: [youtube, nasa])
        .searchAll('science');

    expect(youtube.calls, 1);
    expect(nasa.calls, 1);
    expect(report.videos, hasLength(1));
    expect(report.engineErrors['YouTube'], contains('quotaExceeded'));
  });
}
