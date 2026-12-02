class VideoResult {
  const VideoResult({
    required this.id,
    required this.title,
    required this.source,
    required this.videoUrl,
    this.description = '',
    this.thumbnailUrl,
    this.sourcePageUrl,
    this.license,
  });

  final String id;
  final String title;
  final String source;
  final String videoUrl;
  final String description;
  final String? thumbnailUrl;
  final String? sourcePageUrl;
  final String? license;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'source': source,
        'videoUrl': videoUrl,
        'description': description,
        'thumbnailUrl': thumbnailUrl,
        'sourcePageUrl': sourcePageUrl,
        'license': license,
      };

  factory VideoResult.fromJson(Map<String, dynamic> json) => VideoResult(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        source: json['source'] as String? ?? '',
        videoUrl: json['videoUrl'] as String? ?? '',
        description: json['description'] as String? ?? '',
        thumbnailUrl: json['thumbnailUrl'] as String?,
        sourcePageUrl: json['sourcePageUrl'] as String?,
        license: json['license'] as String?,
      );
}
