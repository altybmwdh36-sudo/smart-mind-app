import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/backend.dart';
import '../services/video_service.dart';
import 'video_player_page.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _saving = false;
  bool _loading = false;
  String? _message;
  int? _subscriberCount;
  String _role = 'member';
  String? _savedName;
  String? _savedPhone;

  SupabaseClient get _client => Supabase.instance.client;
  User? get _user => _client.auth.currentUser;

  @override
  void initState() {
    super.initState();
    _loadAccount();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _loadAccount() async {
    if (!SmartMindBackend.initialized) return;
    setState(() => _loading = true);
    try {
      final count = await _client.rpc('get_smart_mind_subscriber_count');
      Map<String, dynamic>? profile;
      if (_user != null) {
        profile = await _client.from('profiles')
            .select('username,phone,role')
            .eq('id', _user!.id)
            .maybeSingle();
      }
      if (!mounted) return;
      setState(() {
        _savedName = profile?['username']?.toString();
        _savedPhone = profile?['phone']?.toString();
        _role = (profile?['role'] ?? 'member').toString();
        _subscriberCount = (count as num).toInt();
        if ((_savedName ?? '').isNotEmpty) _name.text = _savedName!;
        if ((_savedPhone ?? '').isNotEmpty) _phone.text = _savedPhone!;
      });
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر تحميل بيانات الحساب والعداد. تحقق من تطبيق ملف قاعدة البيانات.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _joinFree() async {
    final username = _name.text.trim();
    final phone = _phone.text.trim().replaceAll(' ', '');
    if (username.length < 2) {
      setState(() => _message = 'اكتب اسم مستخدم مكوّناً من حرفين على الأقل.');
      return;
    }
    if (!RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(phone)) {
      setState(() => _message = 'اكتب رقم الهاتف بالصيغة الدولية، مثال: +967xxxxxxxxx');
      return;
    }
    if (!SmartMindBackend.initialized) {
      setState(() => _message = 'خدمة الحسابات غير مربوطة بعد. يلزم إعداد Supabase أولاً.');
      return;
    }
    setState(() { _saving = true; _message = null; });
    try {
      if (_user == null) {
        await _client.auth.signInAnonymously();
      }
      final user = _client.auth.currentUser;
      if (user == null) throw const AuthException('تعذر إنشاء جلسة المستخدم.');
      await _client.from('profiles').update({
        'username': username,
        'phone': phone,
      }).eq('id', user.id);
      if (!mounted) return;
      setState(() {
        _savedName = username;
        _savedPhone = phone;
        _message = 'تم الاشتراك والدخول المجاني بنجاح.';
      });
      await _loadAccount();
    } on PostgrestException catch (e) {
      if (mounted) {
        final duplicate = e.code == '23505' || e.message.toLowerCase().contains('duplicate');
        setState(() => _message = duplicate
            ? 'رقم الهاتف مسجل مسبقاً. استخدم الرقم الذي سجلت به سابقاً.'
            : 'تعذر حفظ الحساب: ${e.message}');
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _message = 'تعذر إنشاء الحساب. تأكد من تفعيل Anonymous Sign-ins في Supabase: ${e.message}');
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر إكمال الاشتراك. تحقق من اتصال الإنترنت وإعداد قاعدة البيانات.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _review(int id, String status) async {
    try {
      await _client.from('video_submissions').update({
        'status': status,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id);
      if (mounted) {
        setState(() => _message = status == 'approved'
            ? 'تمت الموافقة على طلب النشر.'
            : 'تم رفض طلب النشر.');
      }
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذرت مراجعة الطلب. تحقق من صلاحيات المدير.');
    }
  }

  Widget _adminQueue() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _client.from('video_submissions')
        .select('id,title,video_url,storage_path,description')
        .eq('status', 'pending')
        .order('created_at', ascending: false),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) return const Text('تعذر تحميل طلبات النشر.');
      final rows = snapshot.data ?? [];
      if (rows.isEmpty) return Card(child: ListTile(title: Text('لا توجد طلبات نشر معلّقة.')));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('طلبات النشر قيد المراجعة',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ),
          ...rows.map((row) => Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text((row['title'] ?? '').toString(),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  if ((row['storage_path'] ?? '').toString().isNotEmpty)
                    FutureBuilder<String>(
                      future: _client.storage.from('member-videos').createSignedUrl(
                        (row['storage_path'] ?? '').toString(), 3600,
                      ),
                      builder: (context, urlSnapshot) {
                        if (urlSnapshot.connectionState == ConnectionState.waiting) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: LinearProgressIndicator(),
                          );
                        }
                        if (!urlSnapshot.hasData) return const Text('تعذر تجهيز معاينة الفيديو.');
                        final previewUrl = urlSnapshot.data!;
                        return FilledButton.tonalIcon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => VideoPlayerPage(
                                videos: [SmartVideo(
                                  id: 'submission:${row['id']}',
                                  title: (row['title'] ?? '').toString(),
                                  description: (row['description'] ?? '').toString(),
                                  videoUrl: previewUrl,
                                  sourceUrl: previewUrl,
                                  sourceName: 'SMART MIND',
                                )],
                                initialIndex: 0,
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('معاينة الفيديو'),
                        );
                      },
                    )
                  else
                    SelectableText((row['video_url'] ?? '').toString()),
                  if ((row['description'] ?? '').toString().isNotEmpty)
                    Text((row['description'] ?? '').toString()),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton(
                        onPressed: () => _review((row['id'] as num).toInt(), 'approved'),
                        child: const Text('موافقة')),
                      OutlinedButton(
                        onPressed: () => _review((row['id'] as num).toInt(), 'rejected'),
                        child: const Text('رفض')),
                    ],
                  ),
                ],
              ),
            ),
          )),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    if (!SmartMindBackend.initialized) {
      return ListView(
        padding: EdgeInsets.all(20),
        children: [Text('الحسابات تحتاج ربط إعدادات Supabase أولاً.')],
      );
    }
    final user = _user;
    if (_loading) return const Center(child: CircularProgressIndicator());
    final registered = user != null && (_savedName ?? '').isNotEmpty && (_savedPhone ?? '').isNotEmpty;

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const Text('حسابي', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.people_alt_outlined),
            title: const Text('عدد المشتركين'),
            trailing: Text(_subscriberCount?.toString() ?? '—',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          ),
        ),
        if (!registered) ...[
          const Text('أدخل اسم المستخدم ورقم الهاتف، ثم اضغط اشتراك ودخول مجاني. لا نرسل رسائل تحقق.'),
          const SizedBox(height: 6),
          const Text('مهم: لا نتحقق من ملكية رقم الهاتف. تبقى الجلسة محفوظة على هذا الجهاز؛ حذف بيانات التطبيق قد يؤدي إلى فقدان الحساب ولا تتوفر استعادة آمنة دون وسيلة تحقق.'),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'اسم المستخدم', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'رقم الهاتف', hintText: '+967xxxxxxxxx', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              title: const Text('الاشتراك مجاني'),
              subtitle: const Text('لا توجد رسوم اشتراك'),
              trailing: const Text('0 ريال', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _saving ? null : _joinFree,
            child: Text(_saving ? 'جارٍ إنشاء الحساب...' : 'اشتراك ودخول مجاني'),
          ),
        ] else ...[
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: Text(_savedName!),
              subtitle: Text(_savedPhone!),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.card_membership, color: Colors.teal),
              title: const Text('العضوية المجانية نشطة'),
              subtitle: const Text('اشتراك مجاني'),
            ),
          ),
          if (_role == 'admin') ...[
            Card(
              child: ListTile(
                leading: Icon(Icons.admin_panel_settings),
                title: Text('لوحة المدير'),
                subtitle: Text('مراجعة طلبات النشر والموافقة عليها أو رفضها.'),
              ),
            ),
            _adminQueue(),
          ],
        ],
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_message!, textAlign: TextAlign.center),
          ),
      ],
    );
  }
}
