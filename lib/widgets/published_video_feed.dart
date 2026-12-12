import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/backend.dart';
import '../services/video_service.dart';
import '../widgets/video_social_actions.dart';
import '../screens/video_player_page.dart';

class PublishedVideoFeed extends StatefulWidget {
  const PublishedVideoFeed({super.key});

  @override
  State<PublishedVideoFeed> createState() => _PublishedVideoFeedState();
}

class _PublishedVideoFeedState extends State<PublishedVideoFeed> {
  late Future<List<SmartVideo>> _videosFuture;

  @override
  void initState() {
    super.initState();
    _videosFuture = _loadVideos();
  }

  Future<List<SmartVideo>> _loadVideos() async {
    if (!SmartMindBackend.initialized) return const [];
    final rows = await Supabase.instance.client
        .from('video_submissions')
        .select('id,title,description,video_url,created_at,channel_id,channels(id,name)')
        .eq('status', 'approved')
        .order('created_at', ascending: false)
        .limit(50);

    final videos = <SmartVideo>[];
    for (final raw in rows) {
      final row = Map<String, dynamic>.from(raw);
      final url = (row['video_url'] ?? '').toString().trim();
      final uri = Uri.tryParse(url);
      if (uri == null || !{'http', 'https'}.contains(uri.scheme) || uri.host.isEmpty) {
        continue;
      }
      final host = uri.host.toLowerCase();
      final youtube = host == 'youtu.be' ||
          host.contains('youtube.com') ||
          host.contains('youtube-nocookie.com');
      final channelRaw = row['channels'];
      final channel = channelRaw is Map
          ? Map<String, dynamic>.from(channelRaw)
          : <String, dynamic>{};
      final id = (row['id'] ?? '').toString();
      if (id.isEmpty) continue;
      final smartMindHosted = host.endsWith('supabase.co') &&
          uri.path.contains('/storage/v1/object/public/smart-mind-videos/');
      final storedTitle = (row['title'] ?? '').toString().trim();
      final description = (row['description'] ?? '').toString().trim();
      // Older uploads stored the media filename/ID in the title column.
      // Never expose that internal identifier as the public-facing title.
      final titleIsInternalId = RegExp(r'^[0-9]+_[0-9]+').hasMatch(storedTitle);
      final displayTitle = storedTitle.isEmpty || titleIsInternalId
          ? 'فيديو منشور'
          : storedTitle;
      videos.add(SmartVideo(
        id: 'submitted:$id',
        title: displayTitle,
        description: description,
        videoUrl: url,
        sourceUrl: url,
        sourceName: youtube ? 'YouTube' : 'SMART MIND',
        submissionId: id,
        channelId: row['channel_id']?.toString(),
        channelName: channel['name']?.toString(),
        downloadable: smartMindHosted,
      ));
    }
    return List.unmodifiable(videos);
  }

  void _refresh() {
    setState(() => _videosFuture = _loadVideos());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<SmartVideo>>(
      future: _videosFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  const Text('تعذر تحميل فيديوهات الأعضاء المنشورة حالياً.'),
                  TextButton.icon(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          );
        }

        final videos = snapshot.data ?? const <SmartVideo>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'فيديوهات الأعضاء المنشورة',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                ),
                IconButton(
                  tooltip: 'تحديث الفيديوهات المنشورة',
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            if (videos.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'لا توجد فيديوهات منشورة بعد. ستظهر هنا تلقائياً الفيديوهات التي ينشرها أعضاء التطبيق.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ...videos.asMap().entries.map((entry) {
                final index = entry.key;
                final video = entry.value;
                return Card(
                  clipBehavior: Clip.antiAlias,
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => VideoPlayerPage(
                              videos: videos,
                              initialIndex: index,
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Container(
                                width: 62,
                                height: 62,
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.play_circle_fill_rounded, size: 38),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      video.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.w800),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      video.channelName?.trim().isNotEmpty == true
                                          ? video.channelName!
                                          : 'عضو في الذكاء العقلي',
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      video.description,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_left_rounded),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                        child: VideoSocialActions(
                          videoKey: video.id,
                          videoTitle: video.title,
                          videoUrl: video.videoUrl,
                          downloadable: video.downloadable,
                          channelId: video.channelId,
                          channelName: video.channelName,
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        );
      },
    );
  }
}
).hasMatch(storedTitle);
      final displayTitle = storedTitle.isEmpty || titleIsInternalId
          ? 'فيديو منشور'
          : storedTitle;
      videos.add(SmartVideo(
        id: 'submitted:$id',
        title: displayTitle,
        description: description,
        videoUrl: url,
        sourceUrl: url,
        sourceName: youtube ? 'YouTube' : 'SMART MIND',
        submissionId: id,
        channelId: row['channel_id']?.toString(),
        channelName: channel['name']?.toString(),
        downloadable: smartMindHosted,
      ));
    }
    return List.unmodifiable(videos);
  }

  void _refresh() {
    setState(() => _videosFuture = _loadVideos());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<SmartVideo>>(
      future: _videosFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  const Text('تعذر تحميل فيديوهات الأعضاء المنشورة حالياً.'),
                  TextButton.icon(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          );
        }

        final videos = snapshot.data ?? const <SmartVideo>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'فيديوهات الأعضاء المنشورة',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                ),
                IconButton(
                  tooltip: 'تحديث الفيديوهات المنشورة',
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            if (videos.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'لا توجد فيديوهات منشورة بعد. ستظهر هنا تلقائياً الفيديوهات التي ينشرها أعضاء التطبيق.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ...videos.asMap().entries.map((entry) {
                final index = entry.key;
                final video = entry.value;
                return Card(
                  clipBehavior: Clip.antiAlias,
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => VideoPlayerPage(
                              videos: videos,
                              initialIndex: index,
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Container(
                                width: 62,
                                height: 62,
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.play_circle_fill_rounded, size: 38),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      video.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.w800),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      video.channelName?.trim().isNotEmpty == true
                                          ? video.channelName!
                                          : 'عضو في الذكاء العقلي',
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      video.description,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_left_rounded),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                        child: VideoSocialActions(
                          videoKey: video.id,
                          videoTitle: video.title,
                          videoUrl: video.videoUrl,
                          downloadable: video.downloadable,
                          channelId: video.channelId,
                          channelName: video.channelName,
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        );
      },
    );
  }
}
