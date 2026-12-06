import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/backend.dart';

class PublishScreen extends StatefulWidget {
  const PublishScreen({super.key});
  @override
  State<PublishScreen> createState() => _PublishScreenState();
}

class _PublishScreenState extends State<PublishScreen> {
  final _title = TextEditingController();
  final _url = TextEditingController();
  final _description = TextEditingController();
  PlatformFile? _selectedVideo;
  bool _saving = false;
  String? _message;

  @override
  void dispose() {
    _title.dispose();
    _url.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickVideo() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.video,
        allowMultiple: false,
      );
      if (!mounted || result == null || result.files.isEmpty) return;
      setState(() {
        _selectedVideo = result.files.single;
        _url.clear();
        _message = 'تم اختيار الفيديو. سيُرفع إلى التخزين السحابي عند النشر.';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذر اختيار الفيديو. تحقق من صلاحيات الوصول للملفات.');
      }
    }
  }

  String _contentType(String extension) {
    switch (extension) {
      case 'mov':
        return 'video/quicktime';
      case 'webm':
        return 'video/webm';
      case 'm4v':
        return 'video/x-m4v';
      case 'mkv':
        return 'video/x-matroska';
      default:
        return 'video/mp4';
    }
  }

  Future<void> _submit() async {
    if (!SmartMindBackend.initialized) {
      setState(() => _message =
          'خدمة النشر غير مربوطة بعد. أضف إعدادات Supabase وطبّق ملفات SQL أولاً.');
      return;
    }
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      setState(() => _message = 'اشترك مجاناً من تبويب حسابي أولاً.');
      return;
    }
    final title = _title.text.trim();
    final externalUrl = _url.text.trim();
    final uri = Uri.tryParse(externalUrl);
    final hasFile = _selectedVideo != null;
    final hasUrl = externalUrl.isNotEmpty &&
        uri != null &&
        {'http', 'https'}.contains(uri.scheme) &&
        uri.host.isNotEmpty;
    if (title.length < 3 || title.length > 140 ||
        (hasFile == hasUrl) ||
        (externalUrl.isNotEmpty && !hasUrl)) {
      setState(() => _message =
          'أدخل عنواناً صحيحاً، ثم اختر فيديو من الجوال أو أدخل رابط فيديو صحيحاً.');
      return;
    }
    if (hasFile && (_selectedVideo!.path == null || _selectedVideo!.path!.isEmpty)) {
      setState(() => _message = 'تعذر الوصول إلى ملف الفيديو المختار. اختره مرة أخرى.');
      return;
    }

    setState(() { _saving = true; _message = 'جارٍ تجهيز النشر...'; });
    try {
      final profile = await client.from('profiles')
          .select('username')
          .eq('id', user.id)
          .maybeSingle();
      final subscription = await client.from('subscriptions')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();
      if (profile == null ||
          (profile['username'] ?? '').toString().trim().length < 2) {
        setState(() => _message = 'أكمل الاشتراك المجاني باسم المستخدم أولاً.');
        return;
      }
      if (subscription == null || subscription['status'] != 'active') {
        setState(() => _message = 'اشتراكك غير نشط حالياً. راجع إدارة التطبيق.');
        return;
      }

      var videoUrl = externalUrl;
      if (hasFile) {
        final selected = _selectedVideo!;
        final extension = (selected.extension ?? 'mp4').toLowerCase();
        const allowed = {'mp4', 'mov', 'm4v', 'webm', 'mkv'};
        if (!allowed.contains(extension)) {
          setState(() => _message = 'صيغة الفيديو غير مدعومة. استخدم MP4 أو MOV أو WEBM.');
          return;
        }
        final file = File(selected.path!);
        if (!await file.exists()) {
          setState(() => _message = 'ملف الفيديو لم يعد متاحاً على الجهاز. اختره مجدداً.');
          return;
        }
        setState(() => _message = 'جارٍ رفع الفيديو إلى التخزين السحابي...');
        final objectPath =
            '${user.id}/${DateTime.now().toUtc().microsecondsSinceEpoch}.$extension';
        await client.storage.from('smart-mind-videos').upload(
          objectPath,
          file,
          fileOptions: FileOptions(
            contentType: _contentType(extension),
            upsert: false,
          ),
        );
        videoUrl = client.storage.from('smart-mind-videos').getPublicUrl(objectPath);
      }

      setState(() => _message = 'اكتمل الرفع، جارٍ نشر الفيديو...');
      String? channelId;
      // Associate the upload with the member's channel when one exists.
      // If the channels table is unavailable, publishing still proceeds.
      try {
        final channel = await client.from('channels')
            .select('id')
            .eq('owner_id', user.id)
            .maybeSingle();
        channelId = channel?['id']?.toString();
      } catch (_) {
        channelId = null;
      }
      final submission = <String, dynamic>{
        'user_id': user.id,
        'title': title,
        'video_url': videoUrl,
        'description': _description.text.trim(),
        'status': 'approved',
        if (channelId != null) 'channel_id': channelId,
      };
      await client.from('video_submissions').insert(submission);
      if (!mounted) return;
      _title.clear();
      _url.clear();
      _description.clear();
      setState(() {
        _selectedVideo = null;
        _message = 'تم نشر الفيديو بنجاح وأصبح متاحاً للمشتركين.';
      });
    } on StorageException catch (e) {
      if (mounted) setState(() => _message =
          'تعذر رفع الفيديو إلى التخزين السحابي: ${e.message}');
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _message = 'تعذر تسجيل النشر: ${e.message}');
    } catch (_) {
      if (mounted) {
        setState(() => _message =
            'تعذر إكمال النشر. تحقق من الإنترنت وإعدادات التخزين السحابي ثم حاول مجدداً.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!SmartMindBackend.initialized) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: const [Text('يلزم ربط Supabase وتطبيق ملفات SQL قبل استقبال الفيديوهات.')],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const Text('نشر فيديو',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('اختر فيديو من الجوال لرفعه إلى التخزين السحابي ونشره للمشتركين.'),
        const SizedBox(height: 14),
        TextField(
          controller: _title,
          maxLength: 140,
          decoration: const InputDecoration(
              labelText: 'عنوان الفيديو', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _saving ? null : _pickVideo,
          icon: const Icon(Icons.video_library_outlined),
          label: Text(_selectedVideo == null
              ? 'اختيار فيديو من الجوال'
              : 'الفيديو المختار: ${_selectedVideo!.name}'),
        ),
        const SizedBox(height: 8),
        const Center(child: Text('أو')),
        const SizedBox(height: 8),
        TextField(
          controller: _url,
          enabled: !_saving && _selectedVideo == null,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
              labelText: 'رابط فيديو خارجي (اختياري)',
              hintText: 'https://...',
              border: OutlineInputBorder()),
          onChanged: (value) {
            if (value.isNotEmpty && _selectedVideo != null) {
              setState(() => _selectedVideo = null);
            }
          },
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _description,
          maxLines: 4,
          maxLength: 2000,
          decoration: const InputDecoration(
              labelText: 'وصف مختصر (اختياري)', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: const Icon(Icons.cloud_upload_outlined),
          label: Text(_saving ? 'جارٍ النشر...' : 'رفع ونشر الفيديو'),
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(_message!, textAlign: TextAlign.center),
          ),
      ],
    );
  }
}
