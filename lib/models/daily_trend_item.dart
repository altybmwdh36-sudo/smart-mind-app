class DailyTrendItem {
  const DailyTrendItem({
    required this.id,
    required this.platform,
    required this.title,
    required this.thumbnail,
    required this.url,
    required this.region,
    this.isLive = false,
  });

  final String id;
  final String platform;
  final String title;
  final String thumbnail;
  final String url;
  final String region;
  final bool isLive;

  factory DailyTrendItem.fromYouTubeJson(
    Map<String, dynamic> json,
    String region,
  ) {
    final rawId = json['id'];
    final id = rawId is String
        ? rawId
        : (rawId is Map ? (rawId['videoId'] ?? '').toString() : '');
    final snippet = json['snippet'] is Map
        ? Map<String, dynamic>.from(json['snippet'] as Map)
        : <String, dynamic>{};
    final thumbnails = snippet['thumbnails'] is Map
        ? Map<String, dynamic>.from(snippet['thumbnails'] as Map)
        : <String, dynamic>{};

    String thumbnail = '';
    for (final size in ['maxres', 'standard', 'high', 'medium', 'default']) {
      final image = thumbnails[size];
      if (image is Map && image['url'] != null) {
        thumbnail = image['url'].toString();
        break;
      }
    }

    return DailyTrendItem(
      id: id,
      platform: 'YouTube',
      title: (snippet['title'] ?? 'فيديو رائج').toString(),
      thumbnail: thumbnail,
      url: id.isEmpty ? '' : 'https://www.youtube.com/watch?v=$id',
      region: region,
      isLive: (snippet['liveBroadcastContent'] ?? 'none') == 'live',
    );
  }

  factory DailyTrendItem.fromFeedJson(
    Map<String, dynamic> json,
    String platform,
    String region,
  ) {
    final url = (json['url'] ??
            json['videoUrl'] ??
            json['video_url'] ??
            json['link'] ??
            '')
        .toString();
    final id = (json['id'] ?? json['videoId'] ?? url).toString();
    final thumbnail = (json['thumbnail'] ??
            json['thumbnailUrl'] ??
            json['thumbnail_url'] ??
            json['image'] ??
            '')
        .toString();

    return DailyTrendItem(
      id: id,
      platform: platform,
      title: (json['title'] ?? json['name'] ?? 'فيديو رائج').toString(),
      thumbnail: thumbnail,
      url: url,
      region: region,
      isLive: json['isLive'] == true || json['is_live'] == true,
    );
  }
}
