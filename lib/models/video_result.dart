class VideoResult {
  const VideoResult({
    required this.id,
    required this.title,
    required this.source,
    required this.videoUrl,
    this.description = '',
    this.thumbnailUrl,
  });

  final String id;
  final String title;
  final String source;
  final String videoUrl;
  final String description;
  final String? thumbnailUrl;
}
