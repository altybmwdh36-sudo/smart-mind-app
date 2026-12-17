class VideoResult {
  const VideoResult({
    required this.id, required this.title, required this.source, required this.videoUrl,
    this.description = '', this.thumbnailUrl, this.sourcePageUrl, this.license, this.aspectRatio,
  });
  final String id, title, source, videoUrl, description;
  final String? thumbnailUrl, sourcePageUrl, license;
  final double? aspectRatio;
}
