import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/backend.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _name = TextEditingController();
  bool _saving = false;
  bool _loading = false;
  String? _message;
  int? _subscriberCount;
  String _role = 'member';
  String _subscriptionStatus = 'cancelled';
  String? _savedName;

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
    super.dispose();
  }

  Future<void> _loadAccount() async {
    if (!SmartMindBackend.initialized) return;
    if (mounted) setState(() => _loading = true);
    try {
      final count = await _client.rpc('get_smart_mind_subscriber_count');
      Map<String, dynamic>? profile;
      Map<String, dynamic>? subscription;
      if (_user != null) {
        profile = await _client.from('profiles')
            .select('username,role')
            .eq('id', _user!.id)
            .maybeSingle();
        subscription = await _client.from('subscriptions')
            .select('status')
            .eq('user_id', _user!.id)
            .maybeSingle();
      }
      if (!mounted) return;
      setState(() {
        _savedName = profile?['username']?.toString();
        _role = (profile?['role'] ?? 'member').toString();
        _subscriptionStatus =
            (subscription?['status'] ?? 'cancelled').toString();
        _subscriberCount = (count as num).toInt();
        if ((_savedName ?? '').isNotEmpty) _name.text = _savedName!;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _message =
            'تعذر تحميل بيانات الحساب والعداد. تحقق من تطبيق ملف إعداد قاعدة البيانات.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _joinFree() async {
    final username = _name.text.trim();
    if (username.length < 2 || username.length > 40) {
      setState(() => _message = 'اكتب اسم مستخدم من حرفين إلى 40 حرفاً.');
      return;
    }
    if (!SmartMindBackend.initialized) {
      setState(() => _message = 'خدمة الحسابات غير مربوطة. يلزم إعداد Supabase أولاً.');
      return;
    }
    setState(() { _saving = true; _message = null; });
    try {
      if (_user == null) await _client.auth.signInAnonymously();
      final user = _client.auth.currentUser;
      if (user == null) throw const AuthException('تعذر إنشاء جلسة المستخدم.');
      await _client.from('profiles')
          .update({'username': username}).eq('id', user.id);
      if (!mounted) return;
      setState(() {
        _savedName = username;
        _subscriptionStatus = 'active';
        _message = 'تم الاشتراك والدخول المجاني بنجاح.';
      });
      await _loadAccount();
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _message = 'تعذر حفظ الحساب: ${e.message}');
    } on AuthException catch (e) {
      if (mounted) setState(() =>
          _message = 'تعذر إنشاء الحساب. تأكد من تفعيل Anonymous Sign-ins في Supabase: ${e.message}');
    } catch (_) {
      if (mounted) setState(() =>
          _message = 'تعذر إكمال الاشتراك. تحقق من اتصال الإنترنت وإعداد قاعدة البيانات.');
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
      if (!mounted) return;
      setState(() => _message = status == 'approved'
          ? 'تمت الموافقة على طلب النشر.'
          : 'تم رفض طلب النشر.');
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذرت مراجعة الطلب. تحقق من صلاحيات المدير.');
      }
    }
  }

  Future<void> _setSubscriptionStatus(String userId, String status) async {
    try {
      await _client.rpc('set_smart_mind_subscription_status', params: {
        'p_user_id': userId,
        'p_status': status,
      });
      if (!mounted) return;
      setState(() => _message = status == 'active'
          ? 'تم تفعيل الاشتراك.'
          : 'تم إيقاف الاشتراك.');
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذر تعديل الاشتراك. تحقق من صلاحيات المدير.');
      }
    }
  }

  Widget _adminSubscribers() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _client.rpc('get_smart_mind_admin_subscribers').then(
      (rows) => List<Map<String, dynamic>>.from(rows as List),
    ),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) return const Text('تعذر تحميل قائمة المشتركين.');
      final rows = snapshot.data ?? [];
      if (rows.isEmpty) return const Text('لا يوجد مشتركون مسجلون بعد.');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('إدارة الاشتراكات',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ),
          ...rows.map((row) {
            final active = row['status'] == 'active';
            return Card(
              child: ListTile(
                title: Text((row['username'] ?? 'مشترك جديد').toString()),
                subtitle: Text(active ? 'اشتراك مجاني نشط' : 'الاشتراك موقوف'),
                trailing: TextButton(
                  onPressed: () => _setSubscriptionStatus(
                    row['user_id'].toString(), active ? 'cancelled' : 'active'),
                  child: Text(active ? 'إيقاف' : 'تفعيل'),
                ),
              ),
            );
          }),
        ],
      );
    },
  );

  Widget _adminQueue() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _client.from('video_submissions')
        .select('id,title,video_url,description,created_at')
        .eq('status', 'pending')
        .order('created_at', ascending: false),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) return const Text('تعذر تحميل طلبات النشر.');
      final rows = snapshot.data ?? [];
      if (rows.isEmpty) {
        return const Card(child: ListTile(title: Text('لا توجد طلبات نشر معلّقة.')));
      }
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
                  SelectableText((row['video_url'] ?? '').toString()),
                  if ((row['description'] ?? '').toString().isNotEmpty)
                    Text((row['description'] ?? '').toString()),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton(
                        onPressed: () => _review((row['id'] as num).toInt(), 'approved'),
                        child: const Text('موافقة ونشر')),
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
        padding: const EdgeInsets.all(20),
        children: const [Text('الحسابات والنشر يحتاجان إلى ربط Supabase وتطبيق ملف SQL.')],
      );
    }
    final registered = _user != null && (_savedName ?? '').isNotEmpty;
    if (_loading) return const Center(child: CircularProgressIndicator());

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const Text('حسابي',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.people_alt_outlined),
            title: const Text('عدد المشتركين النشطين'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(_subscriberCount?.toString() ?? '—',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              IconButton(
                tooltip: 'تحديث العدد',
                onPressed: _loadAccount,
                icon: const Icon(Icons.refresh),
              ),
            ]),
          ),
        ),
        if (!registered) ...[
          const Text('اكتب اسم المستخدم واضغط اشتراك ودخول مجاني. لا نطلب رقم هاتف أو بريدًا إلكترونيًا أو كلمة مرور، ولا نرسل رمز تحقق.'),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            maxLength: 40,
            decoration: const InputDecoration(
              labelText: 'اسم المستخدم',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          const Card(
            child: ListTile(
              title: Text('الاشتراك مجاني'),
              subtitle: Text('لا توجد رسوم اشتراك'),
              trailing: Text('مجاناً', style: TextStyle(fontWeight: FontWeight.bold)),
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
              subtitle: Text(_subscriptionStatus == 'active'
                  ? 'العضوية المجانية نشطة'
                  : 'الاشتراك موقوف حالياً'),
            ),
          ),
          if (_role == 'admin') ...[
            const Card(
              child: ListTile(
                leading: Icon(Icons.admin_panel_settings),
                title: Text('لوحة تحكم المدير'),
                subtitle: Text('إدارة المشتركين ومراجعة طلبات النشر.'),
              ),
            ),
            _adminSubscribers(),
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
