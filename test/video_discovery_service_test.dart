import 'package:flutter_test/flutter_test.dart';
import 'package:smart_mind_app/models/video_result.dart';
import 'package:smart_mind_app/services/video_discovery_service.dart';
import 'package:smart_mind_app/services/video_engine.dart';

class _FakeEngine implements VideoEngine {
  _FakeEngine(this.returnOn);
  final String returnOn;
  final calls = <String>[];

  @override
  String get name => 'fake';

  @override
  Future<List<VideoResult>> search(String query, {int limit = 12}) async {
    calls.add(query);
    if (query != returnOn) return [];
    return const [
      VideoResult(
        id: 'sample-1',
        title: 'Sample science video',
        source: 'fake',
        videoUrl: 'https://example.com/sample.mp4',
      ),
    ];
  }
}

class _FakeYoutubeEngine extends _FakeEngine {
  _FakeYoutubeEngine() : super('science');

  @override
  String get name => 'YouTube';
}

void main() {
  test('builds broader search candidates after the full phrase', () {
    final service = VideoDiscoveryService(engines: []);
    expect(
      service.queryCandidates('science education motivation'),
      ['science education motivation', 'science education', 'science'],
    );
  });

  test('uses a broader query when the exact phrase returns no videos', () async {
    final engine = _FakeEngine('science');
    final service = VideoDiscoveryService(engines: [engine]);

    final report = await service.searchAll('science education motivation');

    expect(report.videos, hasLength(1));
    expect(engine.calls, ['science education motivation', 'science education', 'science']);
    expect(report.engineErrors, isEmpty);
  });

  test('uses only the exact phrase for YouTube to conserve API quota', () async {
    final engine = _FakeYoutubeEngine();
    final service = VideoDiscoveryService(engines: [engine]);

    await service.searchAll('science education motivation');

    expect(engine.calls, ['science education motivation']);
  });

  test('uses a general topic mix when the search is empty', () {
    final service = VideoDiscoveryService(engines: []);
    expect(
      service.queryCandidates(''),
      ['video', 'documentary', 'education', 'science', 'culture', 'sports'],
    );
  });
}
