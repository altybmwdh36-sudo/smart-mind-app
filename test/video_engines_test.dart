import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_mind_app/services/internet_archive_engine.dart';
import 'package:smart_mind_app/services/nasa_video_engine.dart';
import 'package:smart_mind_app/services/wikimedia_engine.dart';
import 'package:smart_mind_app/services/youtube_engine.dart';

void main() {
  test('Wikimedia maps a video file and its thumbnail', () async {
    final client = MockClient((request) async {
      expect(request.headers['User-Agent'], contains('SmartMindApp/1.0'));
      return http.Response(
          jsonEncode({
            'query': {
              'pages': {
                '42': {
                  'pageid': 42,
                  'title': 'File:Learning.mp4',
                  'imageinfo': [
                    {
                      'url': 'https://upload.wikimedia.org/learning.mp4',
                      'thumburl': 'https://upload.wikimedia.org/thumb.jpg',
                      'extmetadata': {
                        'ImageDescription': {'value': 'A learning video'}
                      }
                    }
                  ]
                }
              }
            }
          }),
          200,
        );
    });
    final results = await WikimediaEngine(client: client).search('learning');
    expect(results, hasLength(1));
    expect(results.single.videoUrl, contains('learning.mp4'));
    expect(results.single.thumbnailUrl, contains('thumb.jpg'));
  });

  test('Internet Archive resolves a playable MP4 file', () async {
    final client = MockClient((request) async {
      if (request.url.path == '/advancedsearch.php') {
        expect(request.headers['User-Agent'], contains('SmartMindApp/1.0'));
        return http.Response(jsonEncode({
          'response': {
            'docs': [
              {'identifier': 'demo-item', 'title': 'Demo film', 'description': 'Demo'}
            ]
          }
        }), 200);
      }
      if (request.url.path == '/metadata/demo-item') {
        return http.Response(jsonEncode({
          'files': [
            {'name': 'demo.mp4', 'format': 'MPEG4'}
          ]
        }), 200);
      }
      return http.Response('not found', 404);
    });
    final results = await InternetArchiveEngine(client: client).search('science');
    expect(results, hasLength(1));
    expect(results.single.videoUrl, contains('/download/demo-item/demo.mp4'));
  });

  test('NASA resolves the MP4 asset for a video result', () async {
    final client = MockClient((request) async {
      if (request.url.path == '/search') {
        return http.Response(jsonEncode({
          'collection': {
            'items': [
              {
                'data': [
                  {'nasa_id': 'NASA-123', 'title': 'Space film', 'description': 'NASA video'}
                ],
                'links': [
                  {'rel': 'preview', 'href': 'https://images.nasa.gov/preview.jpg'}
                ]
              }
            ]
          }
        }), 200);
      }
      if (request.url.path == '/asset/NASA-123') {
        return http.Response(jsonEncode({
          'collection': {
            'items': [
              {'href': 'https://images-assets.nasa.gov/video/NASA-123/NASA-123.mp4'},
              {'href': 'https://images-assets.nasa.gov/video/NASA-123/metadata.json'}
            ]
          }
        }), 200);
      }
      return http.Response('not found', 404);
    });
    final results = await NasaVideoEngine(client: client).search('space');
    expect(results, hasLength(1));
    expect(results.single.videoUrl, endsWith('.mp4'));
  });

  test('YouTube builds a watch link from the proxy video ID', () async {
    final client = MockClient((request) async => http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'abc123',
                'title': 'Science lesson',
                'description': 'Short description',
                'thumbnailUrl': 'https://img.youtube.com/abc123.jpg'
              }
            ]
          }),
          200,
        ));
    final results = await YouTubeEngine(
      proxyUrl: 'https://proxy.example/search',
      client: client,
    ).search('science');
    expect(results, hasLength(1));
    expect(results.single.videoUrl, 'https://www.youtube.com/watch?v=abc123');
  });
}
