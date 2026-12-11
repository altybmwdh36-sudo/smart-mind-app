import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/backend.dart';

class ChannelsScreen extends StatefulWidget {
  const ChannelsScreen({super.key});
  @override
  State<ChannelsScreen> createState() => _ChannelsScreenState();
}

class _ChannelsScreenState extends State<ChannelsScreen> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscurePassword = true;
  final _countries = const [
    'اليمن', 'السعودية', 'الإمارات', 'عُمان', 'الكويت', 'قطر', 'البحرين',
    'مصر', 'الأردن', 'فلسطين', 'العراق', 'سوريا', 'لبنان', 'المغرب',
    'الجزائر', 'تونس', 'ليبيا', 'السودان', 'تركيا', 'الولايات المتحدة',
    'المملكة المتحدة', 'فرنسا', 'ألمانيا', 'أخرى',
  ];
  String? _country;
  bool _isPublic = true;
  bool _commentsEnabled = true;
  bool _notificationsEnabled = true;
  bool _loading = true;
  bool _saving = false;
  bool _uploadingImage = false;
  Map<String, dynamic>? _channel;
  String? _imageUrl;
  String? _message;

  SupabaseClient get _client => Supabase.instance.client;
  User? get _user => _client.auth.currentUser;

  @override
  void initState() {
    super.initState();
    _email.text = _user?.email ?? '';
    _loadChannel();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _loadChannel() async {
    if (!SmartMindBackend.initialized || _user == null) {
      if (mounted) setState(() {
        _loading = false;
        _message = 'يلزم تسجيل الاشتراك المجاني أولاً.';
      });
      return;
    }
    try {
      final row = await _client.from('channels')
          .select('id,name,description,image_url,country,is_public,comments_enabled,notifications_enabled,created_at')
          .eq('owner_id', _user!.id)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _channel = row;
        if (row != null) {
          _name.text = (row['name'] ?? '').toString();
          _description.text = (row['description'] ?? '').toString();
          _imageUrl = row['image_url']?.toString();
          _country = row['country']?.toString();
          _isPublic = row['is_public'] != false;
          _commentsEnabled = row['comments_enabled'] != false;
          _notificationsEnabled = row['notifications_enabled'] != false;
        }
        _loading = false;
      });
    } catch (error) {
      if (mounted) setState(() {
        _loading = false;
        _message = 'تعذر تحميل بيانات القناة. تأكد من تطبيق ترحيل قاعدة البيانات الجديد. ($error)';
      });
    }
  }

  Future<void> _chooseProfileImage() async {
    if (_user == null || _uploadingImage) return;
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        setState(() => _message = 'تعذر قراءة الصورة المختارة. اختر صورة أخرى.');
        return;
      }
      if (bytes.length > 8 * 1024 * 1024) {
        setState(() => _message = 'حجم الصورة كبير. اختر صورة لا تتجاوز 8 ميجابايت.');
        return;
      }
      final ext = (file.extension ?? 'jpg').toLowerCase();
      final safeExt = {'jpg', 'jpeg', 'png', 'webp'}.contains(ext) ? ext : 'jpg';
      final path = '${_user!.id}/profile-${DateTime.now().millisecondsSinceEpoch}.$safeExt';
      setState(() { _uploadingImage = true; _message = null; });
      await _client.storage.from('smart-mind-channel-images').uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(
          upsert: true,
          contentType: safeExt == 'png' ? 'image/png' : (safeExt == 'webp' ? 'image/webp' : 'image/jpeg'),
        ),
      );
      final url = _client.storage.from('smart-mind-channel-images').getPublicUrl(path);
      if (!mounted) return;
      setState(() {
        _imageUrl = url;
        _message = 'تم رفع صورة القناة. اضغط حفظ التغييرات لتثبيتها.';
      });
    } on StorageException catch (error) {
      if (mounted) setState(() => _message = 'تعذر رفع الصورة: ${error.message}');
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر اختيار الصورة أو رفعها. تحقق من الاتصال ثم حاول مجدداً.');
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  Future<void> _saveChannel() async {
    final name = _name.text.trim();
    final description = _description.text.trim();
    if (name.length < 3 || name.length > 50) {
      setState(() => _message = 'اسم القناة يجب أن يكون من 3 إلى 50 حرفاً.');
      return;
    }
    if (description.length > 500) {
      setState(() => _message = 'الوصف يجب ألا يتجاوز 500 حرف.');
      return;
    }
    if (_country == null || _country!.isEmpty) {
      setState(() => _message = 'اختر اسم البلد أولاً.');
      return;
    }
    var user = _user;
    if (user == null) {
      setState(() => _message = 'انتهت جلسة الحساب. سجّل الدخول ثم حاول مجدداً.');
      return;
    }

    // New channel owners currently start with an anonymous persistent session.
    // Attach email/password to that same Supabase user so its UUID and existing
    // channel/subscription ownership are preserved instead of creating a second account.
    final needsEmailCredentials = user.email == null || user.email!.isEmpty;
    final email = _email.text.trim();
    final password = _password.text;
    if (needsEmailCredentials) {
      final at = email.indexOf('@');
      final dot = email.lastIndexOf('.');
      if (at <= 0 || dot <= at + 1 || dot == email.length - 1 || email.contains(' ')) {
        setState(() => _message = 'أدخل بريداً إلكترونياً صحيحاً.');
        return;
      }
      if (password.length < 8) {
        setState(() => _message = 'كلمة المرور يجب ألا تقل عن 8 أحرف.');
        return;
      }
    }

    final creating = _channel == null;
    setState(() { _saving = true; _message = null; });
    try {
      if (needsEmailCredentials) {
        final authResponse = await _client.auth.updateUser(
          UserAttributes(email: email, password: password),
        );
        user = authResponse.user;
        if (user == null) {
          throw const AuthException('تعذر ربط البريد الإلكتروني بالحساب الحالي.');
        }
      }
      final subscription = await _client.from('subscriptions')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();
      if (subscription?['status'] != 'active') {
        setState(() => _message = 'إنشاء القناة وتعديلها متاحان للمشتركين النشطين فقط.');
        return;
      }
      final values = {
        'name': name,
        'description': description,
        'image_url': _imageUrl,
        'country': _country,
        'is_public': _isPublic,
        'comments_enabled': _commentsEnabled,
        'notifications_enabled': _notificationsEnabled,
      };
      final row = creating
          ? await _client.from('channels')
              .insert({...values, 'owner_id': user.id})
              .select('id,name,description,image_url,country,is_public,comments_enabled,notifications_enabled,created_at')
              .single()
          : await _client.from('channels')
              .update(values)
              .eq('id', _channel!['id'])
              .eq('owner_id', user.id)
              .select('id,name,description,image_url,country,is_public,comments_enabled,notifications_enabled,created_at')
              .single();
      if (!mounted) return;
      setState(() {
        _channel = row;
        _message = creating ? 'تم إنشاء قناتك وحفظ إعداداتها.' : 'تم حفظ بيانات القناة وإعداداتها بنجاح.';
      });
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = 'تعذر تفعيل البريد وكلمة المرور: ${error.message}');
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _message = 'تعذر حفظ القناة: ${error.message}');
    } catch (_) {
      if (mounted) setState(() => _message = 'حدث خطأ أثناء حفظ القناة. تحقق من الاتصال وترحيل قاعدة البيانات.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<List<Map<String, dynamic>>> _loadChannelVideos() async {
    if (_channel == null) return [];
    final rows = await _client.from('video_submissions')
        .select('id,title,description,created_at')
        .eq('channel_id', _channel!['id'])
        .eq('status', 'approved')
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _exitChannel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('الخروج من القناة'),
          content: const Text('هل تريد العودة إلى الصفحة الرئيسية؟ لن تُحذف القناة أو الفيديوهات أو بيانات حسابك.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('خروج من القناة'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && mounted) Navigator.of(context).pop();
  }

  Widget _sectionTitle(String title, IconData icon) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Row(children: [
      Icon(icon, color: const Color(0xFF16A68A)),
      const SizedBox(width: 8),
      Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final currentEmail = _user?.email;
    final needsEmailCredentials = currentEmail == null || currentEmail.isEmpty;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('قناتي'),
          actions: [
            TextButton.icon(
              onPressed: _exitChannel,
              icon: const Icon(Icons.exit_to_app_rounded, color: Colors.white),
              label: const Text('خروج', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: Column(children: [
                Stack(alignment: Alignment.bottomLeft, children: [
                  CircleAvatar(
                    radius: 54,
                    backgroundColor: const Color(0xFF0D302A),
                    backgroundImage: (_imageUrl != null && _imageUrl!.isNotEmpty) ? NetworkImage(_imageUrl!) : null,
                    child: (_imageUrl == null || _imageUrl!.isEmpty)
                        ? const Icon(Icons.person_rounded, color: Color(0xFFD6B66C), size: 58)
                        : null,
                  ),
                  Material(
                    color: const Color(0xFF16A68A),
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: 'اختيار صورة القناة',
                      onPressed: _uploadingImage ? null : _chooseProfileImage,
                      icon: _uploadingImage
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.camera_alt_outlined, color: Colors.white),
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                const Text('الصورة الشخصية للقناة', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(currentEmail?.isNotEmpty == true ? currentEmail! : 'أضف بريدك الإلكتروني لتأمين حساب القناة',
                  textDirection: TextDirection.ltr, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
              ]),
            ),
            _sectionTitle('بيانات القناة', Icons.account_circle_outlined),
            TextField(
              controller: _name,
              maxLength: 50,
              decoration: const InputDecoration(labelText: 'اسم القناة', prefixIcon: Icon(Icons.video_library_outlined), border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _description,
              maxLength: 500,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'وصف القناة', prefixIcon: Icon(Icons.description_outlined), border: OutlineInputBorder(), alignLabelWithHint: true),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _country,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'اسم البلد', prefixIcon: Icon(Icons.public), border: OutlineInputBorder()),
              items: _countries.map((country) => DropdownMenuItem(value: country, child: Text(country))).toList(),
              onChanged: (value) => setState(() => _country = value),
            ),
            _sectionTitle('إعدادات القناة', Icons.tune_rounded),
            Card(
              child: Column(children: [
                SwitchListTile(
                  secondary: const Icon(Icons.public_outlined),
                  title: const Text('قناة عامة'),
                  subtitle: const Text('السماح بظهور القناة للآخرين'),
                  value: _isPublic,
                  onChanged: (value) => setState(() => _isPublic = value),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.comment_outlined),
                  title: const Text('السماح بالتعليقات'),
                  subtitle: const Text('تفعيل أو إيقاف التعليقات على محتوى القناة'),
                  value: _commentsEnabled,
                  onChanged: (value) => setState(() => _commentsEnabled = value),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_active_outlined),
                  title: const Text('إشعارات القناة'),
                  subtitle: const Text('تفضيل استقبال إشعارات نشاط القناة'),
                  value: _notificationsEnabled,
                  onChanged: (value) => setState(() => _notificationsEnabled = value),
                ),
              ]),
            ),
            _sectionTitle('تأمين حساب القناة', Icons.verified_user_outlined),
            TextField(
              controller: _email,
              enabled: needsEmailCredentials,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(
                labelText: 'البريد الإلكتروني',
                hintText: 'name@example.com',
                prefixIcon: const Icon(Icons.email_outlined),
                suffixIcon: needsEmailCredentials ? null : const Icon(Icons.lock_outline),
                border: const OutlineInputBorder(),
              ),
            ),
            if (needsEmailCredentials) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _password,
                obscureText: _obscurePassword,
                autofillHints: const [AutofillHints.newPassword],
                decoration: InputDecoration(
                  labelText: 'كلمة المرور (8 أحرف على الأقل)',
                  prefixIcon: const Icon(Icons.lock_outline),
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _obscurePassword ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'سيتم ربطهما بحسابك الحالي للمحافظة على بياناتك. قد يطلب Supabase تأكيد البريد الإلكتروني.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ] else
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('تم ربط هذا الحساب ببريد إلكتروني. استخدم بيانات الحساب نفسها عند تسجيل الدخول لاحقاً.', style: TextStyle(fontSize: 12)),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: (_saving || _uploadingImage) ? null : _saveChannel,
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving ? 'جارٍ الحفظ...' : (_channel == null ? 'إنشاء القناة وحفظها' : 'حفظ التغييرات')),
            ),
            if (_message != null) Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_message!, textAlign: TextAlign.center),
            ),
            if (_channel != null) ...[
              _sectionTitle('فيديوهات قناتي', Icons.video_library_outlined),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _loadChannelVideos(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator()));
                  }
                  final videos = snapshot.data ?? [];
                  if (videos.isEmpty) return const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('لا توجد فيديوهات منشورة في قناتك بعد.'),
                  );
                  return Column(children: videos.map((video) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.play_circle_outline),
                      title: Text((video['title'] ?? '').toString()),
                      subtitle: Text((video['description'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                  )).toList());
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
).hasMatch(email)) {
        setState(() => _message = 'أدخل بريداً إلكترونياً صحيحاً.');
        return;
      }
      if (password.length < 8) {
        setState(() => _message = 'كلمة المرور يجب ألا تقل عن 8 أحرف.');
        return;
      }
    }

    final creating = _channel == null;
    setState(() { _saving = true; _message = null; });
    try {
      final subscription = await _client.from('subscriptions')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();
      if (subscription?['status'] != 'active') {
        setState(() => _message = 'إنشاء القناة وتعديلها متاحان للمشتركين النشطين فقط.');
        return;
      }
      final values = {
        'name': name,
        'description': description,
        'image_url': _imageUrl,
        'country': _country,
        'is_public': _isPublic,
        'comments_enabled': _commentsEnabled,
        'notifications_enabled': _notificationsEnabled,
      };
      final row = creating
          ? await _client.from('channels')
              .insert({...values, 'owner_id': user.id})
              .select('id,name,description,image_url,country,is_public,comments_enabled,notifications_enabled,created_at')
              .single()
          : await _client.from('channels')
              .update(values)
              .eq('id', _channel!['id'])
              .eq('owner_id', user.id)
              .select('id,name,description,image_url,country,is_public,comments_enabled,notifications_enabled,created_at')
              .single();
      if (!mounted) return;
      setState(() {
        _channel = row;
        _message = creating ? 'تم إنشاء قناتك وحفظ إعداداتها.' : 'تم حفظ بيانات القناة وإعداداتها بنجاح.';
      });
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _message = 'تعذر حفظ القناة: ${error.message}');
    } catch (_) {
      if (mounted) setState(() => _message = 'حدث خطأ أثناء حفظ القناة. تحقق من الاتصال وترحيل قاعدة البيانات.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<List<Map<String, dynamic>>> _loadChannelVideos() async {
    if (_channel == null) return [];
    final rows = await _client.from('video_submissions')
        .select('id,title,description,created_at')
        .eq('channel_id', _channel!['id'])
        .eq('status', 'approved')
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _exitChannel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('الخروج من القناة'),
          content: const Text('هل تريد العودة إلى الصفحة الرئيسية؟ لن تُحذف القناة أو الفيديوهات أو بيانات حسابك.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('خروج من القناة'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && mounted) Navigator.of(context).pop();
  }

  Widget _sectionTitle(String title, IconData icon) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Row(children: [
      Icon(icon, color: const Color(0xFF16A68A)),
      const SizedBox(width: 8),
      Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final email = _user?.email;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('قناتي'),
          actions: [
            TextButton.icon(
              onPressed: _exitChannel,
              icon: const Icon(Icons.exit_to_app_rounded, color: Colors.white),
              label: const Text('خروج', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: Column(children: [
                Stack(alignment: Alignment.bottomLeft, children: [
                  CircleAvatar(
                    radius: 54,
                    backgroundColor: const Color(0xFF0D302A),
                    backgroundImage: (_imageUrl != null && _imageUrl!.isNotEmpty) ? NetworkImage(_imageUrl!) : null,
                    child: (_imageUrl == null || _imageUrl!.isEmpty)
                        ? const Icon(Icons.person_rounded, color: Color(0xFFD6B66C), size: 58)
                        : null,
                  ),
                  Material(
                    color: const Color(0xFF16A68A),
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: 'اختيار صورة القناة',
                      onPressed: _uploadingImage ? null : _chooseProfileImage,
                      icon: _uploadingImage
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.camera_alt_outlined, color: Colors.white),
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                const Text('الصورة الشخصية للقناة', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(email?.isNotEmpty == true ? email! : 'لا يوجد بريد إلكتروني مرتبط بالحساب',
                  textDirection: TextDirection.ltr, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
              ]),
            ),
            _sectionTitle('بيانات القناة', Icons.account_circle_outlined),
            TextField(
              controller: _name,
              maxLength: 50,
              decoration: const InputDecoration(labelText: 'اسم القناة', prefixIcon: Icon(Icons.video_library_outlined), border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _description,
              maxLength: 500,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'وصف القناة', prefixIcon: Icon(Icons.description_outlined), border: OutlineInputBorder(), alignLabelWithHint: true),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _country,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'اسم البلد', prefixIcon: Icon(Icons.public), border: OutlineInputBorder()),
              items: _countries.map((country) => DropdownMenuItem(value: country, child: Text(country))).toList(),
              onChanged: (value) => setState(() => _country = value),
            ),
            _sectionTitle('إعدادات القناة', Icons.tune_rounded),
            Card(
              child: Column(children: [
                SwitchListTile(
                  secondary: const Icon(Icons.public_outlined),
                  title: const Text('قناة عامة'),
                  subtitle: const Text('السماح بظهور القناة للآخرين'),
                  value: _isPublic,
                  onChanged: (value) => setState(() => _isPublic = value),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.comment_outlined),
                  title: const Text('السماح بالتعليقات'),
                  subtitle: const Text('تفعيل أو إيقاف التعليقات على محتوى القناة'),
                  value: _commentsEnabled,
                  onChanged: (value) => setState(() => _commentsEnabled = value),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_active_outlined),
                  title: const Text('إشعارات القناة'),
                  subtitle: const Text('تفضيل استقبال إشعارات نشاط القناة'),
                  value: _notificationsEnabled,
                  onChanged: (value) => setState(() => _notificationsEnabled = value),
                ),
              ]),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.email_outlined),
                title: const Text('البريد الإلكتروني'),
                subtitle: Text(email?.isNotEmpty == true ? email! : 'غير متوفر'),
                trailing: const Icon(Icons.lock_outline, size: 18),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: (_saving || _uploadingImage) ? null : _saveChannel,
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving ? 'جارٍ الحفظ...' : (_channel == null ? 'إنشاء القناة وحفظها' : 'حفظ التغييرات')),
            ),
            if (_message != null) Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_message!, textAlign: TextAlign.center),
            ),
            if (_channel != null) ...[
              _sectionTitle('فيديوهات قناتي', Icons.video_library_outlined),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _loadChannelVideos(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator()));
                  }
                  final videos = snapshot.data ?? [];
                  if (videos.isEmpty) return const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('لا توجد فيديوهات منشورة في قناتك بعد.'),
                  );
                  return Column(children: videos.map((video) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.play_circle_outline),
                      title: Text((video['title'] ?? '').toString()),
                      subtitle: Text((video['description'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                  )).toList());
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
