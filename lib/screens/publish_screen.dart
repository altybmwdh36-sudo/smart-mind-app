import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/backend.dart';

class PublishScreen extends StatefulWidget {
  const PublishScreen({super.key});

  @override
  PublishScreenState createState() => PublishScreenState();
}

class PublishScreenState extends State<PublishScreen> {
  final ImagePicker _picker = ImagePicker();
  XFile? _selectedVideo;
  bool _saving = false;
  bool _openingGallery = false;
  String? _message;

  static const int _maxVideoBytes = 250 * 1024 * 1024;
  static const Set<String> _extensions = {'mp4', 'mov', 'webm', '3gp', 'm4v'};

  Future<void> openGallery() async {
    if (_openingGallery || _saving) return;
    setState(() {
      _openingGallery = true;
      _message = null;
    });
    try {
      final file = await _picker.pickVideo(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      final extension = file.name.contains('.')
          ? file.name.split('.').last.toLowerCase()
          : '';
      if (!_extensions.contains(extension)) {
        setState(() => _message = 'صيغة الفيديو غير مدعومة. اختر MP4 أو MOV أو WEBM.');
        return;
      }
      final size = await file.length();
      if (size <= 0 || size > _maxVideoBytes) {
        setState(() => _message = 'حجم الفيديو غير مناسب. الحد الأقصى 250 ميجابايت.');
        return;
      }
      setState(() {
        _selectedVideo = file;
        _message = 'تم اختيار الفيديو. اضغط «نشر» لرفعه مباشرةً.';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذر فتح معرض الفيديوهات. تحقق من أذونات الصور والفيديو.');
      }
    } finally {
      if (mounted) setState(() => _openingGallery = false);
    }
  }

  String _contentType(String extension) {
    switch (extension) {
      case 'mov':
        return 'video/quicktime';
      case 'webm':
        return 'video/webm';
      case '3gp':
        return 'video/3gpp';
      case 'm4v':
        return 'video/x-m4v';
      default:
        return 'video/mp4';
    }
  }

  Future<void> _publish() async {
    final video = _selectedVideo;
    if (video == null) {
      await openGallery();
      return;
    }
    if (!SmartMindBackend.initialized) {
      setState(() => _message = 'خدمة النشر غير متصلة حالياً. تحقق من إعداد Supabase.');
      return;
    }
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      setState(() => _message = 'اشترك مجاناً أولاً من شاشة الاشتراك ثم أعد المحاولة.');
      return;
    }

    setState(() {
      _saving = true;
      _message = 'جارٍ رفع الفيديو ونشره...';
    });

    String? uploadedPath;
    try {
      final extension = video.name.split('.').last.toLowerCase();
      final timestamp = DateTime.now().microsecondsSinceEpoch;
      uploadedPath = '${user.id}/$timestamp.$extension';
      await client.storage.from('member-videos').upload(
        uploadedPath,
        File(video.path),
        fileOptions: FileOptions(
          contentType: _contentType(extension),
          upsert: false,
        ),
      );

      // The title is generated from the local filename; the member does not
      // have to enter a title, URL, or description.
      final filename = video.name.contains('.')
          ? video.name.substring(0, video.name.lastIndexOf('.'))
          : video.name;
      await client.from('video_submissions').insert({
        'user_id': user.id,
        'title': filename.trim().isEmpty ? 'فيديو منشور' : filename.trim(),
        'video_url': null,
        'storage_path': uploadedPath,
        'description': '',
        'status': 'approved',
      });

      if (!mounted) return;
      setState(() {
        _selectedVideo = null;
        _message = 'تم نشر الفيديو بنجاح وأصبح متاحاً للمشتركين.';
      });
    } on PostgrestException catch (error) {
      if (uploadedPath != null) {
        try {
          await client.storage.from('member-videos').remove([uploadedPath]);
        } catch (_) {}
      }
      if (mounted) setState(() => _message = 'تعذر حفظ الفيديو: ${error.message}');
    } catch (_) {
      if (uploadedPath != null) {
        try {
          await client.storage.from('member-videos').remove([uploadedPath]);
        } catch (_) {}
      }
      if (mounted) {
        setState(() => _message = 'تعذر رفع الفيديو. تحقق من اتصال الإنترنت ومساحة تخزين member-videos.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const Text(
          'نشر فيديو',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: Color(0xFF102A43),
          ),
        ),
        const SizedBox(height: 8),
        const Text('اختر فيديو من معرض هاتفك، ثم اضغط نشر ليظهر مباشرةً للمشتركين.'),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: (_saving || _openingGallery) ? null : openGallery,
          icon: const Icon(Icons.video_library_outlined),
          label: Text(_openingGallery
              ? 'جارٍ فتح المعرض...'
              : (_selectedVideo == null ? 'اختيار فيديو من المعرض' : 'اختيار فيديو آخر')),
        ),
        if (_selectedVideo != null) ...[
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.video_file, color: Color(0xFF0F766E), size: 34),
              title: Text(
                _selectedVideo!.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: const Text('الفيديو جاهز للنشر'),
              trailing: IconButton(
                onPressed: _saving ? null : () => setState(() => _selectedVideo = null),
                icon: const Icon(Icons.close),
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        SizedBox(
          height: 54,
          child: FilledButton.icon(
            onPressed: (_saving || _openingGallery) ? null : _publish,
            icon: _saving
                ? const SizedBox(
                    width: 19,
                    height: 19,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.send_rounded),
            label: Text(_saving ? 'جارٍ النشر...' : 'نشر الفيديو مباشرةً'),
          ),
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(_message!, textAlign: TextAlign.center),
          ),
      ],
    );
  }
}
