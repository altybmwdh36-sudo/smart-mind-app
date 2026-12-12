import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

import '../services/backend.dart';
import '../services/video_service.dart';
import '../widgets/video_social_actions.dart';
import '../screens/video_player_page.dart';

const _publishedTeal = Color(0xFF8BCFC2);
const _publishedNavy = Color(0xFF082F2A);

class PublishedVideoFeed extends StatefulWidget {
  const PublishedVideoFeed({super.key});
  @override
  State<PublishedVideoFeed> createState() => _PublishedVideoFeedState();
}

class _PublishedVideoFeedState extends State<PublishedVideoFeed> {
  late Future<List<SmartVideo>> _videosFuture;
  static const int _pageSize = 6;
  int _visibleVideoCount = _pageSize;
  final Map<String, Future<Uint8List?>> _generatedThumbnails = {};

  @override
  void initState() {
    super.initState();
    _videosFuture = _loadVideos();
  }

  Future<List<dynamic>> _fetchSubmissionRows() async {
    final client = Supabase.instance.client;
    try {
      return await client.from('video_submissions')
          .select('id,title,description,video_url,thumbnail_url,created_at,channel_id,channels(id,name)')
          .eq('status', 'approved').order('created_at', ascending: false).limit(50);
    } catch (_) {
      // Older database deployments may not have the optional thumbnail column.
      return await client.from('video_submissions')
          .select('id,title,description,video_url,created_at,channel_id,channels(id,name)')
          .eq('status', 'approved').order('created_at', ascending: false).limit(50);
    }
  }

  String? _thumbnailFor(String videoUrl, dynamic suppliedThumbnail) {
    final supplied = (suppliedThumbnail ?? '').toString().trim();
    final suppliedUri = Uri.tryParse(supplied);
    if (suppliedUri != null && {'http', 'https'}.contains(suppliedUri.scheme) &&
        suppliedUri.host.isNotEmpty) return supplied;

    final uri = Uri.tryParse(videoUrl);
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    String? youtubeId;
    if (host == 'youtu.be' && uri.pathSegments.isNotEmpty) {
      youtubeId = uri.pathSegments.first;
    } else if (host == 'youtube.com' || host.endsWith('.youtube.com') ||
        host == 'youtube-nocookie.com' || host.endsWith('.youtube-nocookie.com')) {
      youtubeId = uri.queryParameters['v'];
      if ((youtubeId == null || youtubeId.isEmpty) && uri.pathSegments.length >= 2 &&
          {'shorts', 'embed', 'live'}.contains(uri.pathSegments.first)) {
        youtubeId = uri.pathSegments[1];
      }
    }
    return youtubeId == null || youtubeId.isEmpty
        ? null : 'https://img.youtube.com/vi/$youtubeId/hqdefault.jpg';
  }

  Future<List<SmartVideo>> _loadVideos() async {
    if (!SmartMindBackend.initialized) return const [];
    final rows = await _fetchSubmissionRows();
    final videos = <SmartVideo>[];
    for (final raw in rows) {
      final row = Map<String, dynamic>.from(raw as Map);
      final url = (row['video_url'] ?? '').toString().trim();
      final uri = Uri.tryParse(url);
      if (uri == null || !{'http', 'https'}.contains(uri.scheme) || uri.host.isEmpty) continue;
      final host = uri.host.toLowerCase();
      final youtube = host == 'youtu.be' || host == 'youtube.com' ||
          host.endsWith('.youtube.com') || host == 'youtube-nocookie.com' ||
          host.endsWith('.youtube-nocookie.com');
      final channelRaw = row['channels'];
      final channel = channelRaw is Map ? Map<String, dynamic>.from(channelRaw) : <String, dynamic>{};
      final id = (row['id'] ?? '').toString();
      if (id.isEmpty) continue;
      final smartMindHosted = host.endsWith('supabase.co') &&
          uri.path.contains('/storage/v1/object/public/smart-mind-videos/');
      final storedTitle = (row['title'] ?? '').toString().trim();
      final description = (row['description'] ?? '').toString().trim();
      final titleIsInternalId = RegExp(r'^[0-9]+_[0-9]+').hasMatch(storedTitle);
      final displayTitle = storedTitle.isEmpty || titleIsInternalId
          ? (description.isNotEmpty ? description : 'فيديو منشور') : storedTitle;
      videos.add(SmartVideo(
        id: 'submitted:$id', title: displayTitle, description: description,
        videoUrl: url, sourceUrl: url,
        sourceName: youtube ? 'YouTube' : (smartMindHosted ? 'فيديو مرفوع' : 'رابط فيديو'),
        thumbnailUrl: _thumbnailFor(url, row['thumbnail_url']),
        submissionId: id, channelId: row['channel_id']?.toString(),
        channelName: channel['name']?.toString(), downloadable: smartMindHosted,
      ));
    }
    return List.unmodifiable(videos);
  }

  void _refresh() => setState(() {
    _visibleVideoCount = _pageSize;
    _videosFuture = _loadVideos();
  });

  void _openVideo(List<SmartVideo> videos, int index) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => VideoPlayerPage(videos: videos, initialIndex: index),
    ));
  }

  Future<void> _handleMenu(String value, SmartVideo video, List<SmartVideo> videos, int index) async {
    if (value == 'open') {
      _openVideo(videos, index);
    } else if (value == 'copy') {
      await Clipboard.setData(ClipboardData(text: video.videoUrl));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم نسخ رابط الفيديو.')),
      );
    }
  }

  Widget _thumbnailFallback() => Container(
    decoration: const BoxDecoration(gradient: LinearGradient(
      begin: Alignment.topRight, end: Alignment.bottomLeft,
      colors: [Color(0xFF087C68), Color(0xFF062E29)],
    )),
    child: const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(Icons.psychology_alt_rounded, color: Color(0xFF8BE4D2), size: 43),
      SizedBox(height: 5),
      Text('الذكاء العقلي', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
      Text('شاهد • تعلّم • ابتكر', style: TextStyle(color: Color(0xFFD4F5E9), fontSize: 10)),
    ])),
  );

  Future<Uint8List?> _generateThumbnailFromVideo(SmartVideo video) async {
    // Older member posts do not have thumbnail_url. Extract a real frame
    // directly from the public video URL so old posts are repaired on-view.
    final encodedUrl = Uri.encodeFull(video.videoUrl);
    try {
      var bytes = await VideoThumbnail.thumbnailData(
        video: encodedUrl,
        imageFormat: ImageFormat.JPEG,
        maxWidth: 640,
        timeMs: 1000,
        quality: 82,
      ).timeout(const Duration(seconds: 20));
      if (bytes == null || bytes.isEmpty) {
        bytes = await VideoThumbnail.thumbnailData(
          video: encodedUrl,
          imageFormat: ImageFormat.JPEG,
          maxWidth: 640,
          timeMs: 0,
          quality: 82,
        ).timeout(const Duration(seconds: 20));
      }
      return (bytes == null || bytes.isEmpty) ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  Widget _generatedThumbnail(SmartVideo video) {
    final future = _generatedThumbnails.putIfAbsent(
      video.id,
      () => _generateThumbnailFromVideo(video),
    );
    return FutureBuilder<Uint8List?>(
      future: future,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes != null && bytes.isNotEmpty) {
          return Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            color: const Color(0xFF102B38),
            child: const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70),
              ),
            ),
          );
        }
        return _thumbnailFallback();
      },
    );
  }

  Widget _videoThumbnail(SmartVideo video) {
    final thumbnail = video.thumbnailUrl;
    final supplied = thumbnail != null && thumbnail.isNotEmpty;
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: _publishedTeal, width: 1.4),
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(fit: StackFit.expand, children: [
          if (supplied)
            Image.network(
              thumbnail,
              fit: BoxFit.cover,
              cacheWidth: 480,
              filterQuality: FilterQuality.low,
              errorBuilder: (_, __, ___) => _generatedThumbnail(video),
            )
          else
            _generatedThumbnail(video),
          Center(child: Container(
            width: 58, height: 58,
            decoration: BoxDecoration(
              color: _publishedNavy.withValues(alpha: .78),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: .9), width: 1.3),
            ),
            child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 40),
          )),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<SmartVideo>>(
    future: _videosFuture,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Padding(padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) return Card(child: Padding(
        padding: const EdgeInsets.all(14), child: Column(children: [
          const Text('تعذر تحميل فيديوهات الأعضاء المنشورة حالياً.'),
          TextButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh),
            label: const Text('إعادة المحاولة')),
        ]),
      ));

      final videos = snapshot.data ?? const <SmartVideo>[];
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Expanded(child: Text('فيديوهات الأعضاء المنشورة',
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900))),
            IconButton(tooltip: 'تحديث الفيديوهات المنشورة', onPressed: _refresh,
              icon: const Icon(Icons.refresh_rounded)),
          ]),
          if (videos.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(16), child: Text(
              'لا توجد فيديوهات منشورة بعد. ستظهر هنا تلقائياً الفيديوهات التي ينشرها أعضاء التطبيق.',
              textAlign: TextAlign.center)))
          else ...[
            ...videos.take(_visibleVideoCount).toList().asMap().entries.map((entry) {
              final index = entry.key;
              final video = entry.value;
              return Card(
                color: Colors.white, elevation: 1.5, clipBehavior: Clip.antiAlias,
                margin: const EdgeInsets.only(bottom: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  InkWell(
                    onTap: () => _openVideo(videos, index),
                    child: Padding(padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                      child: _videoThumbnail(video)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 5, 4),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: InkWell(
                        onTap: () => _openVideo(videos, index),
                        child: Padding(padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: const TextStyle(color: _publishedNavy, fontSize: 15, fontWeight: FontWeight.w900)),
                            const SizedBox(height: 5),
                            Text(video.channelName?.trim().isNotEmpty == true
                                ? video.channelName! : 'عضو في الذكاء العقلي',
                              textAlign: TextAlign.right,
                              style: const TextStyle(color: Colors.black87, fontSize: 12)),
                            if (video.description.trim().isNotEmpty &&
                                video.description.trim() != video.title.trim()) ...[
                              const SizedBox(height: 4),
                              Text(video.description, maxLines: 2, overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.right,
                                style: const TextStyle(color: Colors.black54, fontSize: 12)),
                            ],
                            const SizedBox(height: 5),
                            Text(video.sourceName, textAlign: TextAlign.right,
                              style: const TextStyle(color: Color(0xFF438F82),
                                fontSize: 11, fontWeight: FontWeight.w700)),
                          ]),
                        ),
                      )),
                      PopupMenuButton<String>(
                        tooltip: 'خيارات الفيديو',
                        icon: const Icon(Icons.more_vert_rounded, color: Colors.black54),
                        onSelected: (value) => _handleMenu(value, video, videos, index),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'open', child: Text('فتح الفيديو')),
                          PopupMenuItem(value: 'copy', child: Text('نسخ رابط الفيديو')),
                        ],
                      ),
                    ]),
                  ),
                  Padding(padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                    child: VideoSocialActions(
                      videoKey: video.id, videoTitle: video.title, videoUrl: video.videoUrl,
                      downloadable: video.downloadable, channelId: video.channelId,
                      channelName: video.channelName,
                    )),
                ]),
              );
            }),
            if (_visibleVideoCount < videos.length)
              Align(
                alignment: Alignment.center,
                child: TextButton.icon(
                  onPressed: () => setState(() {
                    _visibleVideoCount = (_visibleVideoCount + _pageSize)
                        .clamp(0, videos.length);
                  }),
                  icon: const Icon(Icons.expand_more_rounded),
                  label: Text('عرض ${videos.length - _visibleVideoCount > _pageSize ? _pageSize : videos.length - _visibleVideoCount} فيديوهات إضافية'),
                ),
              ),
          ],
        ]),
      );
    },
  );
}
