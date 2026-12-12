import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_mind_app/services/video_service.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('search resolves playable MP4 assets and ignores failed assets', () async {
    final client = MockClient((request) async {
      if (request.url.path == '/search') {
        expect(request.url.queryParameters['media_type'], 'video');
        expect(request.url.queryParameters['q'], 'space');
        return http.Response(
          jsonEncode({
            'collection': {
              'items': [
                {'data': [{'nasa_id': 'GOOD-1', 'title': 'Space video', 'description': 'A space film'}]},
                {'data': [{'nasa_id': 'BAD-2', 'title': 'Unavailable'}]},
                {'data': [{'nasa_id': 'GOOD-1', 'title': 'Duplicate'}]},
              ],
            },
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/GOOD-1')) {
        return http.Response(
          jsonEncode({
            'collection': {
              'items': [
                {'href': 'https://images-assets.nasa.gov/video/good/preview.jpg'},
                {'href': 'https://images-assets.nasa.gov/video/good/movie.mp4'},
              ],
            },
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/BAD-2')) {
        return http.Response('unavailable', 503);
      }
      return http.Response('not found', 404);
    });

    final service = VideoService(client: client);
    final videos = await service.search('space');

    expect(videos, hasLength(1));
    expect(videos.single.id, 'nasa:GOOD-1');
    expect(videos.single.title, 'Space video');
    expect(videos.single.videoUrl, 'https://images-assets.nasa.gov/video/good/movie.mp4');
    expect(videos.single.downloadable, isFalse,
        reason: 'A playable NASA URL alone is not proof of a download license.');
    service.dispose();
  });

  test('empty search tries Arabic first and uses English only as fallback', () async {
    final nasaQueries = <String>[];
    final client = MockClient((request) async {
      if (request.url.host == 'images-api.nasa.gov' && request.url.path == '/search') {
        nasaQueries.add(request.url.queryParameters['q'] ?? '');
      }
      return http.Response(jsonEncode({'collection': {'items': []}}), 200);
    });
    final service = VideoService(client: client);
    expect(await service.search('  '), isEmpty);
    expect(nasaQueries.first, 'التعليم والتحفيز الدراسي والنجاح');
    expect(nasaQueries, contains('student learning study motivation success'));
    service.dispose();
  });
  test('Google YouTube feed continues with new Arabic topics after a page ends', () async {
    final youtubeQueries = <String>[];
    final client = MockClient((request) async {
      if (request.url.host == 'youtube.googleapis.com') {
        final query = request.url.queryParameters['q'] ?? '';
        youtubeQueries.add(query);
        if (youtubeQueries.length == 1) {
          return http.Response('{"items":[]}', 200,
              headers: {'content-type': 'application/json; charset=utf-8'});
        }
        return http.Response(
          '{"items":[{"id":{"videoId":"NEXT-VIDEO"},"snippet":{"title":"مقطع تعليمي باللغة العربية","description":"شرح معرفي مفيد للطلاب","thumbnails":{"high":{"url":"https://img.example/NEXT-VIDEO.jpg"}}}}]}',
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response(
        '{"response":{"docs":[]},"collection":{"items":[]},"query":{"pages":{}}}',
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final service = VideoService(client: client, youtubeApiKey: 'test-key');
    expect(await service.search('اختراعات'), isEmpty);
    expect(service.hasMoreYouTube, isTrue);

    final next = await service.loadMore();
    expect(next.map((video) => video.id), contains('YouTube:NEXT-VIDEO'));
    expect(youtubeQueries, ['اختراعات', 'التعليم والدروس المدرسية']);

    service.dispose();
  });


  test('YouTube quota failure does not stop independent provider continuation', () async {
    var youtubeRequests = 0;
    var nasaSearches = 0;
    final client = MockClient((request) async {
      if (request.url.host == 'youtube.googleapis.com') {
        youtubeRequests++;
        if (youtubeRequests == 1) {
          return http.Response(
            '{"nextPageToken":"next","items":[]}',
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          '{"error":{"message":"quota exceeded","errors":[{"reason":"quotaExceeded"}]}}',
          403,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.url.host == 'images-api.nasa.gov' && request.url.path == '/search') {
        nasaSearches++;
        final items = nasaSearches == 1
            ? <Object?>[]
            : <Object?>[{'data': [{'nasa_id': 'BACKUP-1', 'title': 'درس علمي عربي', 'description': 'محتوى تعليمي'}]}];
        return http.Response(
          jsonEncode({'collection': {'items': items}}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.url.host == 'images-api.nasa.gov' && request.url.path == '/asset/BACKUP-1') {
        return http.Response(
          '{"collection":{"items":[{"href":"https://assets.example/backup.mp4"}]}}',
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response(
        '{"response":{"docs":[]},"query":{"pages":{}}}',
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final service = VideoService(client: client, youtubeApiKey: 'test-key');
    expect(await service.search('علوم'), isEmpty);
    expect(service.hasMore, isTrue);

    final next = await service.loadMore();
    expect(next.map((video) => video.id), contains('nasa:BACKUP-1'));
    expect(service.lastSourceErrors['YouTube'], contains('quota exceeded'));
    expect(youtubeRequests, 2,
        reason: 'Do not spend more YouTube quota after the provider is marked unavailable.');
    expect(service.hasMore, isTrue);

    service.dispose();
  });


  test('search results persist locally across VideoService instances', () async {
    var firstClientRequests = 0;
    final firstClient = MockClient((request) async {
      firstClientRequests++;
      if (request.url.host == 'images-api.nasa.gov' && request.url.path == '/search') {
        return http.Response(
          jsonEncode({
            'collection': {
              'items': [
                {
                  'data': [
                    {
                      'nasa_id': 'PERSIST-1',
                      'title': 'درس علمي عربي محفوظ',
                      'description': 'محتوى تعليمي موثوق',
                    }
                  ]
                }
              ]
            }
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.url.host == 'images-api.nasa.gov' &&
          request.url.path == '/asset/PERSIST-1') {
        return http.Response(
          jsonEncode({
            'collection': {
              'items': [
                {'href': 'https://assets.example/persist.mp4'}
              ]
            }
          }),
          200,
        );
      }
      if (request.url.host == 'archive.org') {
        return http.Response(
          jsonEncode({'response': {'docs': []}}),
          200,
        );
      }
      if (request.url.host == 'commons.wikimedia.org') {
        return http.Response(
          jsonEncode({'query': {'pages': {}}}),
          200,
        );
      }
      return http.Response('not found', 404);
    });

    final firstService = VideoService(client: firstClient);
    final firstResults = await firstService.search('persistent educational cache');
    expect(firstResults, hasLength(1));
    expect(firstResults.single.id, 'nasa:PERSIST-1');
    expect(firstClientRequests, greaterThan(0));
    firstService.dispose();

    var secondClientRequests = 0;
    final secondClient = MockClient((request) async {
      secondClientRequests++;
      return http.Response('network should not be used for a fresh cache', 503);
    });
    final secondService = VideoService(client: secondClient);
    final cachedResults = await secondService.search('persistent educational cache');

    expect(cachedResults, hasLength(1));
    expect(cachedResults.single.id, 'nasa:PERSIST-1');
    expect(secondClientRequests, 0);
    secondService.dispose();
  });


  test('Wikimedia results expose download only when a reusable license is present', () async {
    final client = MockClient((request) async {
      if (request.url.host == 'commons.wikimedia.org') {
        return http.Response(
          jsonEncode({
            'query': {
              'pages': {
                '10': {
                  'pageid': 10,
                  'title': 'File:lesson.mp4',
                  'imageinfo': [{
                    'url': 'https://upload.wikimedia.org/example/lesson.mp4',
                    'thumburl': 'https://upload.wikimedia.org/example/thumb.jpg',
                    'extmetadata': {
                      'LicenseShortName': {'value': 'CC BY-SA 4.0'},
                      'ImageDescription': {'value': 'Educational video'}
                    }
                  }]
                }
              }
            }
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.url.host == 'archive.org') {
        return http.Response('{"response":{"docs":[]}}', 200);
      }
      if (request.url.host == 'images-api.nasa.gov') {
        return http.Response('{"collection":{"items":[]}}', 200);
      }
      return http.Response('not found', 404);
    });

    final service = VideoService(client: client);
    final videos = await service.search('lesson');
    expect(videos, hasLength(1));
    expect(videos.single.sourceName, 'Wikimedia Commons');
    expect(videos.single.downloadable, isTrue);
    service.dispose();
  });

  test('blocked search is rejected before any external provider request', () async {
    var requests = 0;
    final client = MockClient((request) async {
      requests++;
      return http.Response('should not be requested', 500);
    });
    final service = VideoService(client: client, youtubeApiKey: 'test-key');
    await expectLater(
      service.search('ج ن س'),
      throwsA(isA<VideoSearchException>()),
    );
    expect(requests, 0);
    service.dispose();
  });
}
