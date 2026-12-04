import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/backend.dart';

class PublishScreen extends StatefulWidget {
  const PublishScreen({super.key});
  @override
  State<PublishScreen> createState() => _PublishScreenState();
}

class _PublishScreenState extends State<PublishScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _picker = ImagePicker();
  XFile? _selectedVideo;
  bool _saving = false;
  String? _message;

  static const int _maxVideoBytes = 250 * 1024 * 1024;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickVideo() async {
    if (!SmartMindBackend.initialized) {
      setState(() => _message = 'خدمة النشر غير مربوطة. تحقق من إعداد Supabase.');
      return;
    }
    try {
      final file = await _picker.pickVideo(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      final size = await file.length();
      if (size > _maxVideoBytes) {
        setState(() => _message = 'حجم الفيديو أكبر من الحد المسموح (250 ميجابايت). اختر فيديو أصغر.');
        return;
      }
      final extension = file.name.split('.').last.toLowerCase();
      if (!{'mp4', 'mov', 'webm', '3gp', 'm4v'}.contains(extension)) {
        setState(() => _message = 'صيغة الفيديو غير مدعومة. اختر MP4 أو MOV أو WEBM.');
        return;
      }
      setState(() {
        _selectedVideo = file;
        _message = 'تم اختيار الفيديو. اكتب عنوانه ثم أرسله للمراجعة.';
      });
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر فتح معرض الفيديوهات. تحقق من أذونات الوصول للصور والفيديو.');
    }
  }

  String _contentType(String extension) {
    switch (extension) {
      case 'mov': return 'video/quicktime';
      case 'webm': return 'video/webm';
      case '3gp': return 'video/3gpp';
      case 'm4v': return 'video/x-m4v';
      default: return 'video/mp4';
    }
  }

  Future<void> _submit() async {
    if (!SmartMindBackend.initialized) {
      setState(() => _message = 'خدمة النشر غير مربوطة بعد. تحقق من إعداد Supabase.');
      return;
    }
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      setState(() => _message = 'اشترك أو سجّل الدخول من تبويب حسابي أولاً.');
      return;
    }
    final video = _selectedVideo;
    if (video == null) {
      setState(() => _message = 'اضغط اختيار فيديو وحدد مقطعاً من هاتفك أولاً.');
      return;
    }
    if (_title.text.trim().length < 3) {
      setState(() => _message = 'اكتب عنواناً لا يقل عن 3 أحرف.');
      return;
    }

    setState(() { _saving = true; _message = null; });
    String? uploadedPath;
    try {
      final extension = video.name.split('.').last.toLowerCase();
      uploadedPath = '${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';
      await client.storage.from('member-videos').upload(
        uploadedPath,
        File(video.path),
        fileOptions: FileOptions(contentType: _contentType(extension), upsert: false),
      );
      await client.from('video_submissions').insert({
        'user_id': user.id,
        'title': _title.text.trim(),
        'video_url': null,
        'storage_path': uploadedPath,
        'description': _description.text.trim(),
        'status': 'pending',
      });
      if (!mounted) return;
      _title.clear();
      _description.clear();
      setState(() {
        _selectedVideo = null;
        _message = 'تم رفع الفيديو وإرسال طلبك بنجاح. سيظهر للعامة بعد موافقة المدير.';
      });
    } on PostgrestException catch (e) {
      if (uploadedPath != null) {
        try { await client.storage.from('member-videos').remove([uploadedPath]); } catch (_) {}
      }
      if (mounted) setState(() => _message = 'تعذر حفظ طلب النشر: ${e.message}');
    } catch (_) {
      if (uploadedPath != null) {
        try { await client.storage.from('member-videos').remove([uploadedPath]); } catch (_) {}
      }
      if (mounted) setState(() => _message = 'تعذر رفع الفيديو. تحقق من اتصال الإنترنت وإعداد مساحة تخزين الفيديوهات.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!SmartMindBackend.initialized) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [Text('يلزم ربط Supabase وتطبيق تحديث قاعدة البيانات قبل استقبال الفيديوهات.')],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const Text('نشر فيديو', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF102A43))),
        const SizedBox(height: 8),
        const Text('اختر فيديو محفوظاً في هاتفك. سيراجعه المدير، ولن يظهر للعامة إلا بعد الموافقة.'),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: _saving ? null : _pickVideo,
          icon: const Icon(Icons.video_library_outlined),
          label: Text(_selectedVideo == null ? 'اختيار فيديو من الهاتف' : 'اختيار فيديو آخر'),
        ),
        if (_selectedVideo != null) ...[
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.video_file, color: Color(0xFF0F766E), size: 32),
              title: Text(_selectedVideo!.name, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: const Text('تم اختيار الفيديو'),
              trailing: IconButton(
                onPressed: _saving ? null : () => setState(() => _selectedVideo = null),
                icon: const Icon(Icons.close),
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _title,
          maxLength: 140,
          decoration: const InputDecoration(labelText: 'عنوان الفيديو', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _description,
          maxLines: 4,
          maxLength: 2000,
          decoration: const InputDecoration(labelText: 'وصف مختصر (اختياري)', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.cloud_upload_outlined),
          label: Text(_saving ? 'جارٍ رفع الفيديو...' : 'إرسال الفيديو للمراجعة'),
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