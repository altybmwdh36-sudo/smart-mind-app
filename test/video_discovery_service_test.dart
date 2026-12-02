import 'package:flutter_test/flutter_test.dart';
import 'package:smart_mind_app/models/video_result.dart';
import 'package:smart_mind_app/services/video_discovery_service.dart';
import 'package:smart_mind_app/services/video_engine.dart';

class _WorkingEngine implements VideoEngine {
  @override
  String get name => 'Working';

  @override
  Future<List<VideoResult>> search(String query, {int limit = 12}) async => [
        VideoResult(
          id: 'sample-1',
          title: 'Educational sample',
          source: name,
          videoUrl: 'https://example.org/sample.mp4',
        ),
      ];
}

class _FailingEngine implements VideoEngine {
  @override
  String get name => 'Unavailable';

  @override
  Future<List<VideoResult>> search(String query, {int limit = 12}) async {
    throw Exception('source unavailable');
  }
}

void main() {
  test('one failing provider does not discard successful provider results', () async {
    final service = VideoDiscoveryService(
      engines: [_WorkingEngine(), _FailingEngine()],
    );

    final report = await service.searchAll('science');

    expect(report.videos, hasLength(1));
    expect(report.videos.single.id, 'sample-1');
    expect(report.engineErrors.keys, contains('Unavailable'));
  });

  test('blank queries do not call provider APIs', () async {
    final service = VideoDiscoveryService(engines: [_WorkingEngine()]);
    final report = await service.searchAll('   ');

    expect(report.videos, isEmpty);
    expect(report.engineErrors, isEmpty);
  });
}
