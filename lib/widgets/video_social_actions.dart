import 'dart:typed_data';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _socialTeal = Color(0xFF35C9C5);

class VideoSocialActions extends StatefulWidget {
  const VideoSocialActions({
    super.key,
    required this.videoKey,
    required this.videoTitle,
    required this.videoUrl,
    required this.downloadable,
    this.channelId,
    this.channelName,
    this.vertical = false,
  });

  final String videoKey;
  final String videoTitle;
  final String videoUrl;
  final bool downloadable;
  final String? channelId;
  final String? channelName;
  final bool vertical;

  @override
  State<VideoSocialActions> createState() => _VideoSocialActionsState();
}

class _VideoSocialActionsState extends State<VideoSocialActions> {
  bool _busy = false;
  bool _liked = false;
  bool _likeBusy = false;
  bool _subscribed = false;
  bool _alertsEnabled = true;
  bool _commentsEnabled = true;
  int _subscriberCount = 0;

  SupabaseClient get _db => Supabase.instance.client;
  bool get _hasChannel => widget.channelId != null && widget.channelId!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadChannelState();
    _loadLikeState();
  }

  @override
  void didUpdateWidget(covariant VideoSocialActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.channelId != widget.channelId) _loadChannelState();
    if (oldWidget.videoKey != widget.videoKey) _loadLikeState();
  }

  Future<void> _loadLikeState() async {
    final user = _db.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _liked = false);
      return;
    }
    try {
      final row = await _db.from('video_likes')
          .select('video_key')
          .eq('video_key', widget.videoKey)
          .eq('user_id', user.id)
          .maybeSingle();
      if (mounted) setState(() => _liked = row != null);
    } catch (_) {
      // Keep the action usable; the migration may still be propagating.
    }
  }

  Future<void> _toggleLike() async {
    final user = _db.auth.currentUser;
    if (user == null) {
      _message('سجّل الاشتراك المجاني أولاً للإعجاب بالفيديو.');
      return;
    }
    if (_likeBusy) return;
    setState(() => _likeBusy = true);
    try {
      if (_liked) {
        await _db.from('video_likes').delete()
            .eq('video_key', widget.videoKey)
            .eq('user_id', user.id);
        if (mounted) setState(() => _liked = false);
      } else {
        await _db.from('video_likes').insert({
          'video_key': widget.videoKey,
          'user_id': user.id,
        });
        if (mounted) setState(() => _liked = true);
      }
    } on PostgrestException catch (e) {
      _message(e.message);
    } catch (_) {
      _message('تعذر تسجيل الإعجاب. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _likeBusy = false);
    }
  }

  Future<void> _loadChannelState() async {
    if (!_hasChannel) {
      if (mounted) setState(() => _commentsEnabled = true);
      return;
    }
    try {
      final channelId = widget.channelId!;
      final channel = await _db.from('channels')
          .select('comments_enabled')
          .eq('id', channelId)
          .maybeSingle();
      if (mounted) {
        setState(() => _commentsEnabled = channel == null || channel['comments_enabled'] != false);
      }
      final currentUser = _db.auth.currentUser;
      if (currentUser == null) return;
      final userId = currentUser.id;
      final count = await _db.rpc(
        'get_smart_mind_channel_subscriber_count',
        params: {'p_channel_id': channelId},
      );
      final mine = await _db.from('channel_subscriptions')
          .select('subscriber_id')
          .eq('channel_id', channelId)
          .eq('subscriber_id', userId)
          .maybeSingle();
      final preference = await _db.from('channel_notification_preferences')
          .select('enabled').eq('channel_id', channelId)
          .eq('user_id', userId).maybeSingle();
      if (!mounted) return;
      setState(() {
        _subscriberCount = (count as num).toInt();
        _subscribed = mine != null;
        _alertsEnabled = preference == null ? true : preference['enabled'] == true;
        _commentsEnabled = channel == null || channel['comments_enabled'] != false;
      });
    } catch (_) {
      // Keep the video actions available if channel metadata is unavailable.
    }
  }

  Future<void> _toggleSubscription() async {
    final user = _db.auth.currentUser;
    if (user == null) {
      _message('سجّل الاشتراك المجاني أولاً.');
      return;
    }
    if (!_hasChannel) return;
    setState(() => _busy = true);
    try {
      if (_subscribed) {
        await _db.from('channel_subscriptions').delete()
            .eq('channel_id', widget.channelId!)
            .eq('subscriber_id', user.id);
        if (mounted) setState(() {
          _subscribed = false;
          _subscriberCount = (_subscriberCount - 1).clamp(0, 1 << 30);
        });
      } else {
        await _db.from('channel_subscriptions').insert({
          'channel_id': widget.channelId,
          'subscriber_id': user.id,
        });
        if (mounted) setState(() {
          _subscribed = true;
          _subscriberCount++;
        });
      }
    } on PostgrestException catch (e) {
      _message(e.message);
    } catch (_) {
      _message('تعذر تحديث الاشتراك. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleAlerts() async {
    final user = _db.auth.currentUser;
    if (user == null) {
      _message('سجّل الدخول لتفعيل تنبيهات القناة.');
      return;
    }
    if (!_hasChannel) return;
    final next = !_alertsEnabled;
    try {
      await _db.from('channel_notification_preferences').upsert({
        'channel_id': widget.channelId,
        'user_id': user.id,
        'enabled': next,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      if (mounted) setState(() => _alertsEnabled = next);
      _message(next ? 'تم تفعيل تنبيهات القناة داخل التطبيق.' : 'تم إيقاف تنبيهات القناة.');
    } catch (_) {
      _message('تعذر حفظ إعداد التنبيهات. تحقق من تحديث قاعدة البيانات.');
    }
  }

  Future<void> _shareVideo() async {
    try {
      await Share.share('${widget.videoTitle}\n${widget.videoUrl}', subject: widget.videoTitle);
    } catch (_) {
      _message('تعذرت مشاركة الفيديو.');
    }
  }

  Future<void> _downloadVideo() async {
    if (!widget.downloadable) {
      _message('هذا المصدر لا يوفّر تصريحًا أو رابطًا مباشرًا موثوقًا للتنزيل.');
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final uri = Uri.tryParse(widget.videoUrl);
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
        throw StateError('A secure direct video URL is required.');
      }
      final response = await http.get(uri).timeout(const Duration(seconds: 60));
      if (response.statusCode < 200 || response.statusCode >= 300 ||
          response.bodyBytes.isEmpty) {
        throw StateError('Video source rejected the download.');
      }

      final contentType = (response.headers['content-type'] ?? '')
          .split(';').first.trim().toLowerCase();
      if (contentType == 'text/html' || contentType == 'application/json' ||
          contentType == 'text/plain') {
        throw StateError('The URL returned a webpage, not a video file.');
      }
      final pathExtension = uri.pathSegments.isEmpty
          ? ''
          : uri.pathSegments.last.split('.').last.toLowerCase();
      const allowedExtensions = {'mp4', 'm4v', 'webm', 'ogv', 'mov'};
      final mimeExtension = contentType == 'video/mp4' ? 'mp4'
          : contentType == 'video/webm' ? 'webm'
          : contentType == 'video/ogg' ? 'ogv'
          : contentType == 'video/quicktime' ? 'mov'
          : '';
      final extension = mimeExtension.isNotEmpty
          ? mimeExtension
          : (allowedExtensions.contains(pathExtension) ? pathExtension : '');
      if (extension.isEmpty ||
          (contentType.isNotEmpty && !contentType.startsWith('video/') &&
              contentType != 'application/octet-stream')) {
        throw StateError('The source did not return a supported video file.');
      }

      final safeName = widget.videoTitle
          .replaceAll(RegExp(r'[^\u0600-\u06FFa-zA-Z0-9 _-]'), '')
          .trim()
          .replaceAll(RegExp(r'\s+'), '_');
      await FileSaver.instance.saveFile(
        name: safeName.isEmpty ? 'smart_mind_video' : safeName,
        bytes: Uint8List.fromList(response.bodyBytes),
        ext: extension,
      );
      _message('تم تنزيل الفيديو وحفظه على الهاتف.');
    } catch (_) {
      _message('تعذر تنزيل الملف. قد يكون المصدر رفض التنزيل أو أن الرابط ليس ملف فيديو مباشرًا.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _openComments() async {
    if (_hasChannel) {
      try {
        final channel = await _db.from('channels')
            .select('comments_enabled')
            .eq('id', widget.channelId!)
            .maybeSingle();
        if (channel?['comments_enabled'] == false) {
          if (mounted) setState(() => _commentsEnabled = false);
          _message('أوقف صاحب القناة التعليقات على هذا الفيديو.');
          return;
        }
      } catch (_) {
        _message('تعذر التحقق من إعدادات التعليقات. حاول مرة أخرى.');
        return;
      }
    }
    final controller = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF142238),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, refresh) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 18, 16, MediaQuery.of(context).viewInsets.bottom + 16),
            child: SizedBox(
              height: MediaQuery.of(context).size.height * .68,
              child: Column(
                children: [
                  const Text('التعليقات', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  Expanded(
                    child: FutureBuilder<List<Map<String, dynamic>>>(
                      future: _db.from('video_comments').select('id,username,body,created_at')
                          .eq('video_key', widget.videoKey).order('created_at', ascending: false),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator(color: _socialTeal));
                        }
                        if (snapshot.hasError) {
                          return const Center(child: Text('تعذر تحميل التعليقات. طبّق تحديث قاعدة البيانات.', style: TextStyle(color: Colors.white70), textAlign: TextAlign.center));
                        }
                        final comments = snapshot.data ?? [];
                        if (comments.isEmpty) return const Center(child: Text('كن أول من يعلّق على هذا الفيديو.', style: TextStyle(color: Colors.white70)));
                        return ListView.separated(
                          itemCount: comments.length,
                          separatorBuilder: (_, __) => const Divider(color: Colors.white12),
                          itemBuilder: (_, i) => ListTile(
                            dense: true,
                            leading: const CircleAvatar(backgroundColor: _socialTeal, child: Icon(Icons.person, color: Color(0xFF0B1426))),
                            title: Text((comments[i]['username'] ?? 'عضو').toString(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                            subtitle: Text((comments[i]['body'] ?? '').toString(), style: const TextStyle(color: Colors.white70)),
                          ),
                        );
                      },
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(child: TextField(
                        controller: controller,
                        maxLength: 1000,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(hintText: 'اكتب تعليقك...', hintStyle: TextStyle(color: Colors.white54), counterStyle: TextStyle(color: Colors.white38)),
                      )),
                      IconButton(
                        tooltip: 'إرسال التعليق',
                        onPressed: () async {
                          final user = _db.auth.currentUser;
                          final body = controller.text.trim();
                          if (user == null) {
                            _message('سجّل الاشتراك المجاني لإضافة تعليق.');
                            return;
                          }
                          if (body.isEmpty) return;
                          try {
                            final profile = await _db.from('profiles').select('username').eq('id', user.id).maybeSingle();
                            await _db.from('video_comments').insert({
                              'video_key': widget.videoKey,
                              'video_title': widget.videoTitle,
                              'user_id': user.id,
                              'username': (profile?['username'] ?? 'عضو').toString(),
                              'body': body,
                            });
                            controller.clear();
                            refresh(() {});
                            if (mounted) _message('تم نشر تعليقك.');
                          } catch (_) {
                            _message('تعذر نشر التعليق. تأكد من تطبيق تحديث قاعدة البيانات.');
                          }
                        },
                        icon: const Icon(Icons.send_rounded, color: _socialTeal),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    controller.dispose();
  }

  Future<void> _openNotifications() async {
    final user = _db.auth.currentUser;
    if (user == null) {
      _message('سجّل الدخول لعرض التنبيهات.');
      return;
    }
    try {
      final rows = await _db.from('user_notifications')
          .select('id,title,created_at,read_at')
          .eq('user_id', user.id).order('created_at', ascending: false).limit(50);
      if (!mounted) return;
      showModalBottomSheet<void>(
        context: context,
        backgroundColor: const Color(0xFF142238),
        builder: (context) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * .55,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text('التنبيهات', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                if ((rows as List).isEmpty)
                  const Padding(padding: EdgeInsets.all(24), child: Text('لا توجد تنبيهات جديدة.', style: TextStyle(color: Colors.white70), textAlign: TextAlign.center)),
                ...rows.map((row) => ListTile(
                  leading: Icon(row['read_at'] == null ? Icons.notifications_active : Icons.notifications_none, color: _socialTeal),
                  title: Text((row['title'] ?? '').toString(), style: const TextStyle(color: Colors.white)),
                  subtitle: Text((row['created_at'] ?? '').toString(), style: const TextStyle(color: Colors.white54, fontSize: 10)),
                  onTap: () async {
                    await _db.from('user_notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('id', row['id']);
                  },
                )),
              ],
            ),
          ),
        ),
      );
    } catch (_) {
      _message('تعذر تحميل التنبيهات. تحقق من تحديث قاعدة البيانات.');
    }
  }

  Widget _action(IconData icon, String label, VoidCallback onTap, {bool active = false}) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: active ? _socialTeal : Colors.white, size: 23),
            const SizedBox(height: 3),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final actions = <Widget>[
      _action(_likeBusy ? Icons.hourglass_top : (_liked ? Icons.thumb_up : Icons.thumb_up_alt_outlined),
          _liked ? 'أعجبني' : 'إعجاب', _toggleLike, active: _liked),
      _action(Icons.share_outlined, 'مشاركة', _shareVideo),
      if (!_hasChannel || _commentsEnabled)
        _action(Icons.mode_comment_outlined, 'تعليق', _openComments),
      if (widget.downloadable)
        _action(_busy ? Icons.hourglass_top : Icons.download_outlined, 'تنزيل', _downloadVideo),
      if (_hasChannel) ...[
        _action(_subscribed ? Icons.notifications_active : Icons.notifications_none,
            'التنبيهات', _toggleAlerts, active: _alertsEnabled),
        _action(_subscribed ? Icons.check_circle : Icons.add_circle_outline,
            _subscribed ? 'مشترك' : 'اشتراك', _toggleSubscription, active: _subscribed),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
          child: Text('$_subscriberCount مشترك',
            style: const TextStyle(color: Colors.white70, fontSize: 10)),
        ),
      ],
      _action(Icons.notifications, 'صندوق الوارد', _openNotifications),
    ];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: widget.vertical
          ? Column(mainAxisSize: MainAxisSize.min, children: actions)
          : Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 2,
              runSpacing: 4,
              children: actions,
            ),
    );
  }
}
