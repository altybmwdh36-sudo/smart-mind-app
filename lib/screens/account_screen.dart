import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/backend.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _phone = TextEditingController();
  final _otp = TextEditingController();
  bool _sending = false, _verifying = false;
  bool _otpSent = false;
  String? _message;
  int? _subscriberCount;
  String _role = 'member';

  SupabaseClient get _client => Supabase.instance.client;
  User? get _user => _client.auth.currentUser;

  @override
  void initState() { super.initState(); _loadAccount(); }
  @override
  void dispose() { _phone.dispose(); _otp.dispose(); super.dispose(); }

  Future<void> _loadAccount() async {
    if (!SmartMindBackend.initialized || _user == null) return;
    try {
      final profile = await _client.from('profiles').select('role').eq('id', _user!.id).maybeSingle();
      final count = await _client.rpc('get_smart_mind_subscriber_count');
      if (!mounted) return;
      setState(() { _role = (profile?['role'] ?? 'member').toString(); _subscriberCount = (count as num).toInt(); });
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر تحميل بيانات الحساب. تأكد من تطبيق ترحيل قاعدة البيانات في Supabase.');
    }
  }

  Future<void> _sendCode() async {
    final phone = _phone.text.trim();
    if (!phone.startsWith('+') || phone.length < 9) {
      setState(() => _message = 'اكتب رقم الهاتف بالصيغة الدولية، مثال: +967xxxxxxxxx');
      return;
    }
    setState(() { _sending = true; _message = null; });
    try {
      await _client.auth.signInWithOtp(phone: phone);
      if (!mounted) return;
      setState(() { _otpSent = true; _message = 'تم طلب رمز التحقق برسالة SMS. أدخل الرمز الذي وصلك.'; });
    } on AuthException catch (e) {
      if (mounted) setState(() => _message = 'تعذر إرسال الرمز: ${e.message}');
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر الاتصال بخدمة التحقق. تحقق من إعداد مزود SMS في Supabase.');
    } finally { if (mounted) setState(() => _sending = false); }
  }

  Future<void> _verifyCode() async {
    setState(() { _verifying = true; _message = null; });
    try {
      await _client.auth.verifyOTP(phone: _phone.text.trim(), token: _otp.text.trim(), type: OtpType.sms);
      if (!mounted) return;
      setState(() { _otpSent = false; _otp.clear(); _message = 'تم تسجيل الدخول وتفعيل العضوية المجانية.'; });
      await _loadAccount();
    } on AuthException catch (e) {
      if (mounted) setState(() => _message = 'رمز التحقق غير صحيح أو انتهت صلاحيته: ${e.message}');
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر التحقق من الرمز. حاول مرة أخرى.');
    } finally { if (mounted) setState(() => _verifying = false); }
  }

  Future<void> _review(int id, String status) async {
    try {
      await _client.from('video_submissions').update({'status': status, 'reviewed_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);
      if (mounted) setState(() => _message = status == 'approved' ? 'تمت الموافقة على طلب النشر.' : 'تم رفض طلب النشر.');
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذرت مراجعة الطلب. تحقق من صلاحيات المدير.');
    }
  }

  Widget _adminQueue() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _client.from('video_submissions').select('id,title,video_url,description').eq('status', 'pending').order('created_at', ascending: false),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return const Text('تعذر تحميل طلبات النشر.');
      final rows = snapshot.data ?? [];
      if (rows.isEmpty) return const Card(child: ListTile(title: Text('لا توجد طلبات نشر معلّقة.')));
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('طلبات النشر قيد المراجعة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18))),
        ...rows.map((row) => Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text((row['title'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          SelectableText((row['video_url'] ?? '').toString()),
          if ((row['description'] ?? '').toString().isNotEmpty) Text((row['description'] ?? '').toString()),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            FilledButton(onPressed: () => _review((row['id'] as num).toInt(), 'approved'), child: const Text('موافقة')),
            OutlinedButton(onPressed: () => _review((row['id'] as num).toInt(), 'rejected'), child: const Text('رفض')),
          ]),
        ])))),
      ]);
    },
  );

  Future<void> _signOut() async {
    await _client.auth.signOut();
    if (mounted) setState(() { _otpSent = false; _subscriberCount = null; _role = 'member'; _message = 'تم تسجيل الخروج.'; });
  }

  @override
  Widget build(BuildContext context) {
    if (!SmartMindBackend.initialized) return const ListView(padding: EdgeInsets.all(20), children: [Text('الحسابات تحتاج ربط إعدادات Supabase أولاً. أضف SUPABASE_URL وSUPABASE_ANON_KEY إلى أسرار GitHub ثم طبّق ملف SQL الموجود في مجلد supabase/migrations.')]);
    final user = _user;
    return ListView(padding: const EdgeInsets.all(18), children: [
      const Text('حسابي', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF102A43))),
      const SizedBox(height: 12),
      if (user == null) ...[
        const Text('سجّل برقم هاتفك لتفعيل عضويتك المجانية وإرسال الفيديوهات للمراجعة.'),
        const SizedBox(height: 12),
        TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف بالصيغة الدولية', hintText: '+967xxxxxxxxx', border: OutlineInputBorder())),
        if (_otpSent) ...[
          const SizedBox(height: 10),
          TextField(controller: _otp, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رمز التحقق SMS', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          FilledButton(onPressed: _verifying ? null : _verifyCode, child: Text(_verifying ? 'جارٍ التحقق...' : 'تأكيد الرمز')),
        ] else ...[
          const SizedBox(height: 10),
          FilledButton(onPressed: _sending ? null : _sendCode, child: Text(_sending ? 'جارٍ الإرسال...' : 'إرسال رمز التحقق')),
        ],
      ] else ...[
        Card(child: ListTile(leading: const Icon(Icons.verified_user, color: Colors.teal), title: const Text('العضوية المجانية نشطة'), subtitle: Text(user.phone ?? 'حساب موثق'))),
        Card(child: ListTile(leading: const Icon(Icons.people_alt_outlined), title: const Text('عدد المشتركين'), trailing: Text(_subscriberCount?.toString() ?? '—', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)))),
        if (_role == 'admin') ...[const Card(child: ListTile(leading: Icon(Icons.admin_panel_settings), title: Text('لوحة المدير'), subtitle: Text('مراجعة طلبات النشر والموافقة عليها أو رفضها.'))), _adminQueue()],
        OutlinedButton.icon(onPressed: _signOut, icon: const Icon(Icons.logout), label: const Text('تسجيل الخروج')),
      ],
      if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_message!, style: const TextStyle(color: Colors.blueGrey))),
      const SizedBox(height: 12),
      const Text('ملاحظة: يلزم تفعيل Phone Provider ومزود رسائل SMS في Supabase حتى تصل رموز التحقق.', style: TextStyle(color: Colors.black54)),
    ]);
  }
}