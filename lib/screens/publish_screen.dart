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
  bool _saving = false;
  String? _message;

  @override
  void dispose() {
    _title.dispose();
    _url.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!SmartMindBackend.initialized) {
      setState(() => _message =
          'خدمة النشر غير مربوطة بعد. أضف إعدادات Supabase وطبّق ملف SQL أولاً.');
      return;
    }
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      setState(() => _message = 'اشترك مجاناً من تبويب حسابي أولاً.');
      return;
    }
    final title = _title.text.trim();
    final videoUrl = _url.text.trim();
    final uri = Uri.tryParse(videoUrl);
    if (title.length < 3 || title.length > 140 ||
        uri == null || !{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty) {
      setState(() => _message =
          'أدخل عنواناً من 3 إلى 140 حرفاً ورابط فيديو صحيحاً يبدأ بـ https:// أو http://');
      return;
    }

    setState(() { _saving = true; _message = null; });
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
      final channel = await client.from('channels')
          .select('id')
          .eq('owner_id', user.id)
          .maybeSingle();
      await client.from('video_submissions').insert({
        'user_id': user.id,
        'channel_id': channel?['id'],
        'title': title,
        'video_url': videoUrl,
        'description': _description.text.trim(),
        'status': 'approved',
      });
      if (!mounted) return;
      _title.clear();
      _url.clear();
      _description.clear();
      setState(() => _message =
          'تم نشر الفيديو مباشرةً وأصبح متاحاً للمشتركين.');
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _message = 'تعذر إرسال الطلب: ${e.message}');
    } catch (_) {
      if (mounted) {
        setState(() => _message =
            'تعذر الاتصال بالخادم. تحقق من إعداد قاعدة البيانات واتصال الإنترنت.');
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
        children: const [Text('يلزم ربط Supabase وتطبيق ملف SQL قبل استقبال الفيديوهات.')],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const Text('نشر فيديو',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('أضف الفيديو وسيُنشر مباشرةً للمشتركين دون انتظار موافقة المدير.'),
        const SizedBox(height: 14),
        TextField(
          controller: _title,
          maxLength: 140,
          decoration: const InputDecoration(
              labelText: 'عنوان الفيديو', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
              labelText: 'رابط الفيديو',
              hintText: 'https://...',
              border: OutlineInputBorder()),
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
          icon: const Icon(Icons.send),
          label: Text(_saving ? 'جارٍ الإرسال...' : 'نشر الفيديو مباشرةً'),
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
