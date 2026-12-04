import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/backend.dart';

class PublishScreen extends StatefulWidget {
  const PublishScreen({super.key});
  @override
  State<PublishScreen> createState() => _PublishScreenState();
}
class _PublishScreenState extends State<PublishScreen> {
  final _title = TextEditingController(), _url = TextEditingController(), _description = TextEditingController();
  bool _saving = false;
  String? _message;
  @override
  void dispose() { _title.dispose(); _url.dispose(); _description.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (!SmartMindBackend.initialized) { setState(() => _message = 'خدمة النشر غير مربوطة بعد. أضف إعدادات Supabase إلى GitHub وطبّق ملف SQL أولاً.'); return; }
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) { setState(() => _message = 'سجّل الدخول من تبويب حسابي أولاً.'); return; }
    final uri = Uri.tryParse(_url.text.trim());
    if (_title.text.trim().length < 3 || uri == null || !{'http','https'}.contains(uri.scheme) || uri.host.isEmpty) {
      setState(() => _message = 'أدخل عنواناً صحيحاً ورابط فيديو يبدأ بـ https:// أو http://');
      return;
    }
    setState(() { _saving = true; _message = null; });
    try {
      await client.from('video_submissions').insert({
        'user_id': user.id, 'title': _title.text.trim(),
        'video_url': _url.text.trim(), 'description': _description.text.trim(),
        'status': 'pending',
      });
      if (!mounted) return;
      _title.clear(); _url.clear(); _description.clear();
      setState(() => _message = 'وصل طلبك بنجاح، وهو الآن قيد مراجعة المدير قبل النشر.');
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _message = 'تعذر إرسال الطلب: ${e.message}');
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر الاتصال بالخادم. تحقق من إعداد قاعدة البيانات.');
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) {
    if (!SmartMindBackend.initialized) return const ListView(padding: EdgeInsets.all(20), children: [Text('زر النشر جاهز للربط، لكن يلزم إعداد Supabase وتطبيق ملف SQL قبل استقبال الفيديوهات.')]);
    return ListView(padding: const EdgeInsets.all(18), children: [
    const Text('نشر فيديو', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF102A43))),
    const SizedBox(height: 8),
    const Text('أرسل رابط الفيديو للمراجعة. لن يظهر للمشتركين إلا بعد موافقة المدير.'),
    const SizedBox(height: 14),
    TextField(controller: _title, maxLength: 140, decoration: const InputDecoration(labelText: 'عنوان الفيديو', border: OutlineInputBorder())),
    const SizedBox(height: 10),
    TextField(controller: _url, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'رابط الفيديو', hintText: 'https://...', border: OutlineInputBorder())),
    const SizedBox(height: 10),
    TextField(controller: _description, maxLines: 4, maxLength: 2000, decoration: const InputDecoration(labelText: 'وصف مختصر (اختياري)', border: OutlineInputBorder())),
    const SizedBox(height: 12),
    FilledButton.icon(onPressed: _saving ? null : _submit, icon: const Icon(Icons.send), label: Text(_saving ? 'جارٍ الإرسال...' : 'إرسال للمراجعة')),
    if (_message != null) Padding(padding: const EdgeInsets.only(top: 14), child: Text(_message!, textAlign: TextAlign.center)),
  ]);
  }
}