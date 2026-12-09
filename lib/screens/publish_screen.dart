import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../services/backend.dart';

class PublishScreen extends StatefulWidget {
  const PublishScreen({super.key, this.isActive = false});

  final bool isActive;

  @override
  State<PublishScreen> createState() => _PublishScreenState();
}

class _PublishScreenState extends State<PublishScreen> {
  PlatformFile? _selectedVideo;
  VideoPlayerController? _previewController;
  bool _saving = false;
  bool _choosing = false;
  String? _message;
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  @override
  void didUpdateWidget(covariant PublishScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pickVideo();
      });
    }
  }

  @override
  void dispose() {
    _previewController?.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickVideo() async {
    if (_choosing || _saving) return;
    _choosing = true;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.video,
        allowMultiple: false,
        withData: false,
      );
      if (!mounted) return;
      if (result == null || result.files.isEmpty) {
        setState(() => _message = 'لم يتم اختيار فيديو. اضغط لاختيار فيديو من الهاتف.');
        return;
      }

      final selected = result.files.single;
      final path = selected.path;
      if (path == null || path.isEmpty || !await File(path).exists()) {
        setState(() => _message = 'تعذر الوصول إلى الفيديو المختار. اختره مرة أخرى.');
        return;
      }

      final oldController = _previewController;
      _previewController = null;
      await oldController?.dispose();
      final controller = VideoPlayerController.file(File(path));
      try {
        await controller.initialize();
      } catch (_) {
        await controller.dispose();
        if (!mounted) return;
        setState(() {
          _selectedVideo = selected;
          _titleController.text = selected.name.replaceFirst(RegExp(r'\\.[^.]+
        });
        return;
      }
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _selectedVideo = selected;
        _titleController.text = selected.name.replaceFirst(RegExp(r'\\.[^.]+
        _message = 'تم اختيار الفيديو. راجع المعاينة ثم اضغط نشر الفيديو.';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذر فتح معرض الفيديوهات. حاول مرة أخرى.');
      }
    } finally {
      _choosing = false;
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
    final selected = _selectedVideo;
    if (selected == null || selected.path == null || selected.path!.isEmpty) {
      setState(() => _message = 'اختر فيديو من الهاتف أولاً.');
      return;
    }
    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    if (title.length < 3 || title.length > 140) {
      setState(() => _message = 'اكتب عنواناً لا يقل عن 3 أحرف ولا يزيد عن 140 حرفاً.');
      return;
    }
    if (description.length > 2000) {
      setState(() => _message = 'الوصف طويل جداً. الحد الأقصى 2000 حرف.');
      return;
    }
    if (!SmartMindBackend.initialized) {
      setState(() => _message = 'خدمة النشر غير مربوطة. تحقق من إعدادات Supabase.');
      return;
    }

    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      setState(() => _message = 'اشترك مجاناً من تبويب حسابي أولاً.');
      return;
    }

    final extension = (selected.extension ?? 'mp4').toLowerCase();
    const allowed = {'mp4', 'mov', 'm4v', 'webm', 'mkv'};
    if (!allowed.contains(extension)) {
      setState(() => _message = 'صيغة الفيديو غير مدعومة. استخدم MP4 أو MOV أو WEBM.');
      return;
    }

    final file = File(selected.path!);
    if (!await file.exists()) {
      setState(() => _message = 'ملف الفيديو لم يعد متاحاً. اختره مرة أخرى.');
      return;
    }
    final fileSize = await file.length();
    if (fileSize > 524288000) {
      setState(() => _message = 'حجم الفيديو يتجاوز الحد المسموح (500 ميغابايت).');
      return;
    }

    setState(() {
      _saving = true;
      _message = 'جارٍ التحقق من الاشتراك...';
    });
    try {
      final profile = await client
          .from('profiles')
          .select('username, role')
          .eq('id', user.id)
          .maybeSingle();
      if (profile == null ||
          (profile['username'] ?? '').toString().trim().length < 2) {
        setState(() => _message = 'أكمل الاشتراك المجاني باسم المستخدم أولاً.');
        return;
      }
      final role = (profile['role'] ?? 'member').toString();
      final isPrivilegedPublisher = role == 'owner' || role == 'admin';
      if (!isPrivilegedPublisher) {
        final subscription = await client
            .from('subscriptions')
            .select('status, plan')
            .eq('user_id', user.id)
            .maybeSingle();
        if (subscription == null ||
            subscription['status'] != 'active' ||
            subscription['plan'] != 'free' ||
            role != 'member') {
          setState(() => _message = 'اشتراكك المجاني غير نشط حالياً. راجع حسابك.');
          return;
        }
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
      final videoUrl =
          client.storage.from('smart-mind-videos').getPublicUrl(objectPath);

      String? channelId;
      try {
        final channel = await client
            .from('channels')
            .select('id')
            .eq('owner_id', user.id)
            .maybeSingle();
        channelId = channel?['id']?.toString();
      } catch (_) {
        channelId = null;
      }

      final title = selected.name.replaceFirst(RegExp(r'\.[^.]+$'), '').trim();
      setState(() => _message = 'اكتمل الرفع، جارٍ نشر الفيديو...');
      await client.from('video_submissions').insert({
        'user_id': user.id,
        'title': title,

        'video_url': videoUrl,
        'description': description,
        'status': 'approved',
        if (channelId != null) 'channel_id': channelId,
      });

      if (!mounted) return;
      await _previewController?.dispose();
      setState(() {
        _previewController = null;
        _selectedVideo = null;
        _titleController.clear();
        _descriptionController.clear();
        _message = 'تم نشر الفيديو بنجاح وأصبح متاحاً للمشتركين.';
      });
    } on StorageException catch (e) {
      if (mounted) setState(() => _message = 'تعذر رفع الفيديو: ${e.message}');
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _message = 'تعذر تسجيل النشر: ${e.message}');
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذر إكمال النشر. تحقق من الإنترنت والتخزين السحابي.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _previewController;
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const Text(
          'نشر فيديو',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 18),
        if (controller != null && controller.value.isInitialized)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  VideoPlayer(controller),
                  IconButton.filled(
                    onPressed: () {
                      setState(() {
                        controller.value.isPlaying
                            ? controller.pause()
                            : controller.play();
                      });
                    },
                    iconSize: 36,
                    icon: Icon(
                      controller.value.isPlaying
                          ? Icons.pause
                          : Icons.play_arrow,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Container(
            height: 190,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.video_library_outlined, size: 54),
                SizedBox(height: 10),
                Text('اختر فيديو من معرض الهاتف'),
              ],
            ),
          ),
        if (_selectedVideo != null) ...[
          const SizedBox(height: 12),
          Text(
            _selectedVideo!.name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        const SizedBox(height: 18),
        TextField(
          controller: _titleController,
          enabled: !_saving,
          maxLength: 140,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(
            labelText: 'عنوان الفيديو',
            hintText: 'اكتب عنواناً واضحاً للفيديو',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.title),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _descriptionController,
          enabled: !_saving,
          maxLength: 2000,
          minLines: 2,
          maxLines: 4,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(
            labelText: 'وصف الفيديو (اختياري)',
            hintText: 'أضف نبذة مختصرة عن محتوى الفيديو',
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
            prefixIcon: Icon(Icons.description_outlined),
          ),
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: _saving || _choosing ? null : _pickVideo,
          icon: const Icon(Icons.video_library_outlined),
          label: Text(_choosing ? 'جارٍ فتح المعرض...' : 'اختيار فيديو آخر'),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _saving || _selectedVideo == null ? null : _submit,
          icon: const Icon(Icons.cloud_upload_outlined),
          label: Text(_saving ? 'جارٍ النشر...' : 'نشر الفيديو'),
        ),
        if (_message != null) ...[
          const SizedBox(height: 14),
          Text(_message!, textAlign: TextAlign.center),
        ],
      ],
    );
  }
}
), '').trim();
          _message = 'تم اختيار الفيديو، لكن تعذرت معاينته. يمكنك متابعة النشر.';
        });
        return;
      }
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _selectedVideo = selected;
        _previewController = controller;
        _message = 'تم اختيار الفيديو. راجع المعاينة ثم اضغط نشر الفيديو.';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذر فتح معرض الفيديوهات. حاول مرة أخرى.');
      }
    } finally {
      _choosing = false;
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
    final selected = _selectedVideo;
    if (selected == null || selected.path == null || selected.path!.isEmpty) {
      setState(() => _message = 'اختر فيديو من الهاتف أولاً.');
      return;
    }
    if (!SmartMindBackend.initialized) {
      setState(() => _message = 'خدمة النشر غير مربوطة. تحقق من إعدادات Supabase.');
      return;
    }

    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      setState(() => _message = 'اشترك مجاناً من تبويب حسابي أولاً.');
      return;
    }

    final extension = (selected.extension ?? 'mp4').toLowerCase();
    const allowed = {'mp4', 'mov', 'm4v', 'webm', 'mkv'};
    if (!allowed.contains(extension)) {
      setState(() => _message = 'صيغة الفيديو غير مدعومة. استخدم MP4 أو MOV أو WEBM.');
      return;
    }

    final file = File(selected.path!);
    if (!await file.exists()) {
      setState(() => _message = 'ملف الفيديو لم يعد متاحاً. اختره مرة أخرى.');
      return;
    }
    final fileSize = await file.length();
    if (fileSize > 524288000) {
      setState(() => _message = 'حجم الفيديو يتجاوز الحد المسموح (500 ميغابايت).');
      return;
    }

    setState(() {
      _saving = true;
      _message = 'جارٍ التحقق من الاشتراك...';
    });
    try {
      final profile = await client
          .from('profiles')
          .select('username, role')
          .eq('id', user.id)
          .maybeSingle();
      final subscription = await client
          .from('subscriptions')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();

      if (profile == null ||
          (profile['username'] ?? '').toString().trim().length < 2) {
        setState(() => _message = 'أكمل الاشتراك المجاني باسم المستخدم أولاً.');
        return;
      }
      final role = (profile['role'] ?? 'member').toString();
      final isPrivilegedPublisher = role == 'owner' || role == 'admin';
      if (!isPrivilegedPublisher &&
          (subscription == null || subscription['status'] != 'active')) {
        setState(() => _message = 'اشتراكك غير نشط حالياً. راجع إدارة التطبيق.');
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
      final videoUrl =
          client.storage.from('smart-mind-videos').getPublicUrl(objectPath);

      String? channelId;
      try {
        final channel = await client
            .from('channels')
            .select('id')
            .eq('owner_id', user.id)
            .maybeSingle();
        channelId = channel?['id']?.toString();
      } catch (_) {
        channelId = null;
      }

      final title = selected.name.replaceFirst(RegExp(r'\.[^.]+$'), '').trim();
      setState(() => _message = 'اكتمل الرفع، جارٍ نشر الفيديو...');
      await client.from('video_submissions').insert({
        'user_id': user.id,
        'title': title.isEmpty ? 'فيديو جديد' : title,
        'video_url': videoUrl,
        'description': '',
        'status': 'approved',
        if (channelId != null) 'channel_id': channelId,
      });

      if (!mounted) return;
      await _previewController?.dispose();
      setState(() {
        _previewController = null;
        _selectedVideo = null;
        _message = 'تم نشر الفيديو بنجاح وأصبح متاحاً للمشتركين.';
      });
    } on StorageException catch (e) {
      if (mounted) setState(() => _message = 'تعذر رفع الفيديو: ${e.message}');
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _message = 'تعذر تسجيل النشر: ${e.message}');
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذر إكمال النشر. تحقق من الإنترنت والتخزين السحابي.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _previewController;
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const Text(
          'نشر فيديو',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 18),
        if (controller != null && controller.value.isInitialized)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  VideoPlayer(controller),
                  IconButton.filled(
                    onPressed: () {
                      setState(() {
                        controller.value.isPlaying
                            ? controller.pause()
                            : controller.play();
                      });
                    },
                    iconSize: 36,
                    icon: Icon(
                      controller.value.isPlaying
                          ? Icons.pause
                          : Icons.play_arrow,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Container(
            height: 190,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.video_library_outlined, size: 54),
                SizedBox(height: 10),
                Text('اختر فيديو من معرض الهاتف'),
              ],
            ),
          ),
        if (_selectedVideo != null) ...[
          const SizedBox(height: 12),
          Text(
            _selectedVideo!.name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: _saving || _choosing ? null : _pickVideo,
          icon: const Icon(Icons.video_library_outlined),
          label: Text(_choosing ? 'جارٍ فتح المعرض...' : 'اختيار فيديو آخر'),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _saving || _selectedVideo == null ? null : _submit,
          icon: const Icon(Icons.cloud_upload_outlined),
          label: Text(_saving ? 'جارٍ النشر...' : 'نشر الفيديو'),
        ),
        if (_message != null) ...[
          const SizedBox(height: 14),
          Text(_message!, textAlign: TextAlign.center),
        ],
      ],
    );
  }
}
), '').trim();
        _descriptionController.clear();
        _previewController = controller;
        _message = 'تم اختيار الفيديو. راجع المعاينة ثم اضغط نشر الفيديو.';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذر فتح معرض الفيديوهات. حاول مرة أخرى.');
      }
    } finally {
      _choosing = false;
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
    final selected = _selectedVideo;
    if (selected == null || selected.path == null || selected.path!.isEmpty) {
      setState(() => _message = 'اختر فيديو من الهاتف أولاً.');
      return;
    }
    if (!SmartMindBackend.initialized) {
      setState(() => _message = 'خدمة النشر غير مربوطة. تحقق من إعدادات Supabase.');
      return;
    }

    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      setState(() => _message = 'اشترك مجاناً من تبويب حسابي أولاً.');
      return;
    }

    final extension = (selected.extension ?? 'mp4').toLowerCase();
    const allowed = {'mp4', 'mov', 'm4v', 'webm', 'mkv'};
    if (!allowed.contains(extension)) {
      setState(() => _message = 'صيغة الفيديو غير مدعومة. استخدم MP4 أو MOV أو WEBM.');
      return;
    }

    final file = File(selected.path!);
    if (!await file.exists()) {
      setState(() => _message = 'ملف الفيديو لم يعد متاحاً. اختره مرة أخرى.');
      return;
    }
    final fileSize = await file.length();
    if (fileSize > 524288000) {
      setState(() => _message = 'حجم الفيديو يتجاوز الحد المسموح (500 ميغابايت).');
      return;
    }

    setState(() {
      _saving = true;
      _message = 'جارٍ التحقق من الاشتراك...';
    });
    try {
      final profile = await client
          .from('profiles')
          .select('username, role')
          .eq('id', user.id)
          .maybeSingle();
      final subscription = await client
          .from('subscriptions')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();

      if (profile == null ||
          (profile['username'] ?? '').toString().trim().length < 2) {
        setState(() => _message = 'أكمل الاشتراك المجاني باسم المستخدم أولاً.');
        return;
      }
      final role = (profile['role'] ?? 'member').toString();
      final isPrivilegedPublisher = role == 'owner' || role == 'admin';
      if (!isPrivilegedPublisher &&
          (subscription == null || subscription['status'] != 'active')) {
        setState(() => _message = 'اشتراكك غير نشط حالياً. راجع إدارة التطبيق.');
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
      final videoUrl =
          client.storage.from('smart-mind-videos').getPublicUrl(objectPath);

      String? channelId;
      try {
        final channel = await client
            .from('channels')
            .select('id')
            .eq('owner_id', user.id)
            .maybeSingle();
        channelId = channel?['id']?.toString();
      } catch (_) {
        channelId = null;
      }

      final title = selected.name.replaceFirst(RegExp(r'\.[^.]+$'), '').trim();
      setState(() => _message = 'اكتمل الرفع، جارٍ نشر الفيديو...');
      await client.from('video_submissions').insert({
        'user_id': user.id,
        'title': title.isEmpty ? 'فيديو جديد' : title,
        'video_url': videoUrl,
        'description': '',
        'status': 'approved',
        if (channelId != null) 'channel_id': channelId,
      });

      if (!mounted) return;
      await _previewController?.dispose();
      setState(() {
        _previewController = null;
        _selectedVideo = null;
        _message = 'تم نشر الفيديو بنجاح وأصبح متاحاً للمشتركين.';
      });
    } on StorageException catch (e) {
      if (mounted) setState(() => _message = 'تعذر رفع الفيديو: ${e.message}');
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _message = 'تعذر تسجيل النشر: ${e.message}');
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذر إكمال النشر. تحقق من الإنترنت والتخزين السحابي.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _previewController;
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const Text(
          'نشر فيديو',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 18),
        if (controller != null && controller.value.isInitialized)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  VideoPlayer(controller),
                  IconButton.filled(
                    onPressed: () {
                      setState(() {
                        controller.value.isPlaying
                            ? controller.pause()
                            : controller.play();
                      });
                    },
                    iconSize: 36,
                    icon: Icon(
                      controller.value.isPlaying
                          ? Icons.pause
                          : Icons.play_arrow,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Container(
            height: 190,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.video_library_outlined, size: 54),
                SizedBox(height: 10),
                Text('اختر فيديو من معرض الهاتف'),
              ],
            ),
          ),
        if (_selectedVideo != null) ...[
          const SizedBox(height: 12),
          Text(
            _selectedVideo!.name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: _saving || _choosing ? null : _pickVideo,
          icon: const Icon(Icons.video_library_outlined),
          label: Text(_choosing ? 'جارٍ فتح المعرض...' : 'اختيار فيديو آخر'),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _saving || _selectedVideo == null ? null : _submit,
          icon: const Icon(Icons.cloud_upload_outlined),
          label: Text(_saving ? 'جارٍ النشر...' : 'نشر الفيديو'),
        ),
        if (_message != null) ...[
          const SizedBox(height: 14),
          Text(_message!, textAlign: TextAlign.center),
        ],
      ],
    );
  }
}
), '').trim();
          _message = 'تم اختيار الفيديو، لكن تعذرت معاينته. يمكنك متابعة النشر.';
        });
        return;
      }
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _selectedVideo = selected;
        _previewController = controller;
        _message = 'تم اختيار الفيديو. راجع المعاينة ثم اضغط نشر الفيديو.';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذر فتح معرض الفيديوهات. حاول مرة أخرى.');
      }
    } finally {
      _choosing = false;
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
    final selected = _selectedVideo;
    if (selected == null || selected.path == null || selected.path!.isEmpty) {
      setState(() => _message = 'اختر فيديو من الهاتف أولاً.');
      return;
    }
    if (!SmartMindBackend.initialized) {
      setState(() => _message = 'خدمة النشر غير مربوطة. تحقق من إعدادات Supabase.');
      return;
    }

    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      setState(() => _message = 'اشترك مجاناً من تبويب حسابي أولاً.');
      return;
    }

    final extension = (selected.extension ?? 'mp4').toLowerCase();
    const allowed = {'mp4', 'mov', 'm4v', 'webm', 'mkv'};
    if (!allowed.contains(extension)) {
      setState(() => _message = 'صيغة الفيديو غير مدعومة. استخدم MP4 أو MOV أو WEBM.');
      return;
    }

    final file = File(selected.path!);
    if (!await file.exists()) {
      setState(() => _message = 'ملف الفيديو لم يعد متاحاً. اختره مرة أخرى.');
      return;
    }
    final fileSize = await file.length();
    if (fileSize > 524288000) {
      setState(() => _message = 'حجم الفيديو يتجاوز الحد المسموح (500 ميغابايت).');
      return;
    }

    setState(() {
      _saving = true;
      _message = 'جارٍ التحقق من الاشتراك...';
    });
    try {
      final profile = await client
          .from('profiles')
          .select('username, role')
          .eq('id', user.id)
          .maybeSingle();
      final subscription = await client
          .from('subscriptions')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();

      if (profile == null ||
          (profile['username'] ?? '').toString().trim().length < 2) {
        setState(() => _message = 'أكمل الاشتراك المجاني باسم المستخدم أولاً.');
        return;
      }
      final role = (profile['role'] ?? 'member').toString();
      final isPrivilegedPublisher = role == 'owner' || role == 'admin';
      if (!isPrivilegedPublisher &&
          (subscription == null || subscription['status'] != 'active')) {
        setState(() => _message = 'اشتراكك غير نشط حالياً. راجع إدارة التطبيق.');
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
      final videoUrl =
          client.storage.from('smart-mind-videos').getPublicUrl(objectPath);

      String? channelId;
      try {
        final channel = await client
            .from('channels')
            .select('id')
            .eq('owner_id', user.id)
            .maybeSingle();
        channelId = channel?['id']?.toString();
      } catch (_) {
        channelId = null;
      }

      final title = selected.name.replaceFirst(RegExp(r'\.[^.]+$'), '').trim();
      setState(() => _message = 'اكتمل الرفع، جارٍ نشر الفيديو...');
      await client.from('video_submissions').insert({
        'user_id': user.id,
        'title': title.isEmpty ? 'فيديو جديد' : title,
        'video_url': videoUrl,
        'description': '',
        'status': 'approved',
        if (channelId != null) 'channel_id': channelId,
      });

      if (!mounted) return;
      await _previewController?.dispose();
      setState(() {
        _previewController = null;
        _selectedVideo = null;
        _message = 'تم نشر الفيديو بنجاح وأصبح متاحاً للمشتركين.';
      });
    } on StorageException catch (e) {
      if (mounted) setState(() => _message = 'تعذر رفع الفيديو: ${e.message}');
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _message = 'تعذر تسجيل النشر: ${e.message}');
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذر إكمال النشر. تحقق من الإنترنت والتخزين السحابي.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _previewController;
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const Text(
          'نشر فيديو',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 18),
        if (controller != null && controller.value.isInitialized)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  VideoPlayer(controller),
                  IconButton.filled(
                    onPressed: () {
                      setState(() {
                        controller.value.isPlaying
                            ? controller.pause()
                            : controller.play();
                      });
                    },
                    iconSize: 36,
                    icon: Icon(
                      controller.value.isPlaying
                          ? Icons.pause
                          : Icons.play_arrow,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Container(
            height: 190,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.video_library_outlined, size: 54),
                SizedBox(height: 10),
                Text('اختر فيديو من معرض الهاتف'),
              ],
            ),
          ),
        if (_selectedVideo != null) ...[
          const SizedBox(height: 12),
          Text(
            _selectedVideo!.name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: _saving || _choosing ? null : _pickVideo,
          icon: const Icon(Icons.video_library_outlined),
          label: Text(_choosing ? 'جارٍ فتح المعرض...' : 'اختيار فيديو آخر'),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _saving || _selectedVideo == null ? null : _submit,
          icon: const Icon(Icons.cloud_upload_outlined),
          label: Text(_saving ? 'جارٍ النشر...' : 'نشر الفيديو'),
        ),
        if (_message != null) ...[
          const SizedBox(height: 14),
          Text(_message!, textAlign: TextAlign.center),
        ],
      ],
    );
  }
}
