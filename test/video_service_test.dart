import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_mind_app/services/video_service.dart';

void main() {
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
        final id = youtubeQueries.length == 1 ? 'FIRST-VIDEO' : 'NEXT-VIDEO';
        return http.Response(jsonEncode({
          'items': [
            {
              'id': {'videoId': id},
              'snippet': {
                'title': 'مقطع تعليمي باللغة العربية',
                'description': 'شرح معرفي مفيد للطلاب',
                'thumbnails': {
                  'high': {'url': 'https://img.example/$id.jpg'}
                }
              }
            }
          ]
        }), 200);
      }
      return http.Response(jsonEncode({
        'response': {'docs': []},
        'collection': {'items': []},
        'query': {'pages': {}}
      }), 200);
    });

    final service = VideoService(client: client, youtubeApiKey: 'test-key');
    final first = await service.search('اختراعات');
    expect(first.map((video) => video.id), contains('YouTube:FIRST-VIDEO'));
    expect(service.hasMoreYouTube, isTrue);

    final next = await service.loadMore();
    expect(next.map((video) => video.id), contains('YouTube:NEXT-VIDEO'));
    expect(youtubeQueries, ['اختراعات', 'التعليم والدروس المدرسية']);

    service.dispose();
  });

}
