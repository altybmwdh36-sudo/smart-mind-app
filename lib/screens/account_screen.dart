import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/backend.dart';
import 'admin_video_panel.dart';
import 'channels_screen.dart';
import 'settings_screen.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  int? _subscriberCount;
  String _role = 'member';
  String _username = '';
  bool get _hasAdminAccess => _role == 'admin' || _role == 'owner';
  bool _loading = true;
  String? _message;

  SupabaseClient get _client => Supabase.instance.client;
  User? get _user => _client.auth.currentUser;

  @override
  void initState() {
    super.initState();
    _loadAccount();
  }

  Future<void> _loadAccount() async {
    if (!SmartMindBackend.initialized) {
      if (mounted) setState(() {
        _loading = false;
        _message = 'خدمة الحسابات غير مهيأة حالياً.';
      });
      return;
    }
    if (mounted) setState(() => _loading = true);
    try {
      final count = await _client.rpc('get_smart_mind_subscriber_count');
      String role = 'member';
      if (_user != null) {
        final profile = await _client.from('profiles')
            .select('role,username')
            .eq('id', _user!.id)
            .maybeSingle();
        role = (profile?['role'] ?? 'member').toString();
        _username = (profile?['username'] ?? '').toString();
      }
      if (!mounted) return;
      setState(() {
        _subscriberCount = (count as num).toInt();
        _role = role;
        _message = null;
      });
    } catch (_) {
      if (mounted) setState(() =>
          _message = 'تعذر تحميل عدد المشتركين. تحقق من اتصال قاعدة البيانات.');
    } finally {
      if (mounted) setState(() => _loading = false);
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
      await _loadAccount();
    } catch (_) {
      if (mounted) setState(() =>
          _message = 'تعذر تعديل الاشتراك. هذه الصلاحية متاحة للمالك فقط.');
    }
  }


  Widget _adminManagers() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _client.rpc('get_smart_mind_admin_users').then(
      (rows) => List<Map<String, dynamic>>.from(rows as List),
    ),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return const Text('تعذر تحميل قائمة المديرين المساعدين.');
      }
      final rows = snapshot.data ?? [];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('إدارة المديرين المساعدين',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ),
          if (rows.isEmpty)
            const Text('لا يوجد مديرون مساعدون حالياً.'),
          ...rows.map((row) => Card(
            child: ListTile(
              title: Text((row['username'] ?? 'مدير مساعد').toString()),
              subtitle: const Text('صلاحيات إدارة محدودة'),
              trailing: TextButton(
                onPressed: () => _setAdminRole(row['user_id'].toString(), false),
                child: const Text('سحب الصلاحية'),
              ),
            ),
          )),
        ],
      );
    },
  );

  Future<void> _setAdminRole(String userId, bool makeAdmin) async {
    try {
      await _client.rpc('set_smart_mind_admin_role', params: {
        'p_user_id': userId,
        'p_make_admin': makeAdmin,
      });
      if (!mounted) return;
      setState(() => _message = makeAdmin
          ? 'تم منح صلاحية المدير المساعد.'
          : 'تم سحب صلاحية المدير المساعد.');
      await _loadAccount();
    } catch (_) {
      if (mounted) setState(() =>
          _message = 'تعذر تعديل الصلاحية. هذه العملية متاحة للمالك فقط.');
    }
  }


  Widget _adminManagerCandidates() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _client.rpc('get_smart_mind_manager_candidates').then(
      (rows) => List<Map<String, dynamic>>.from(rows as List),
    ),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return const Text('تعذر تحميل قائمة المرشحين للإدارة.');
      }
      final rows = snapshot.data ?? [];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('تعيين مدير مساعد',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ),
          if (rows.isEmpty)
            const Text('لا يوجد أعضاء مؤهلون لتعيينهم حالياً.'),
          ...rows.map((row) => Card(
            child: ListTile(
              title: Text((row['username'] ?? 'مشترك').toString()),
              trailing: TextButton(
                onPressed: () => _setAdminRole(row['user_id'].toString(), true),
                child: const Text('تعيين مدير'),
              ),
            ),
          )),
        ],
      );
    },
  );

  String _dateLabel(dynamic value) {
    if (value == null) return 'غير متوفر';
    final date = DateTime.tryParse(value.toString())?.toLocal();
    if (date == null) return 'غير متوفر';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Widget _adminSubscribers() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _client.rpc('get_smart_mind_admin_subscribers').then(
      (rows) => List<Map<String, dynamic>>.from(rows as List),
    ),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) return const Text('تعذر تحميل بيانات المشتركين. تأكد من تطبيق تحديث قاعدة البيانات.');
      final rows = snapshot.data ?? [];
      if (rows.isEmpty) return const Text('لا يوجد مشتركون مسجلون بعد.');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('سجل المشتركين ونشاطهم',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ),
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('المعروض هو اسم الحساب الذي سجله العضو، وليس إثباتاً لهويته القانونية.',
                style: TextStyle(fontSize: 11, color: Colors.black54)),
          ),
          ...rows.map((row) {
            final active = row['status'] == 'active';
            final videos = (row['published_video_count'] as num?)?.toInt() ?? 0;
            return Card(
              child: ListTile(
                isThreeLine: true,
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text((row['username'] ?? 'مشترك').toString()),
                subtitle: Text(
                  '${active ? 'اشتراك مجاني نشط' : 'الاشتراك موقوف'}'
                  '\nتاريخ التسجيل: ${_dateLabel(row['created_at'])}'
                  '\nآخر نشاط: ${_dateLabel(row['last_seen_at'])} • الفيديوهات المنشورة: $videos',
                ),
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

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const Text('حسابي',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: Icon(_role == 'owner'
                ? Icons.verified_user_outlined
                : _role == 'admin'
                    ? Icons.admin_panel_settings_outlined
                    : Icons.person_outline),
            title: Text(_role == 'owner'
                ? 'مالك التطبيق'
                : _role == 'admin'
                    ? 'مدير مساعد'
                    : 'حساب المشترك'),
            subtitle: Text(_username.isEmpty
                ? 'لم يتم العثور على اسم الحساب'
                : _username),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.video_library_outlined),
            title: const Text('إنشاء قناتي'),
            subtitle: const Text('أنشئ قناة خاصة وانشر فيديوهاتك فيها. متاحة لكل مشترك نشط.'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ChannelsScreen()),
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('الإعدادات'),
            subtitle: const Text('المظهر ومعلومات التطبيق'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ),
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
        if (_role == 'owner') ...[_adminManagers(), _adminManagerCandidates()],
        if (_hasAdminAccess) ...[
          Card(
            child: ListTile(
              leading: const Icon(Icons.admin_panel_settings),
              title: Text(_role == 'owner' ? 'لوحة تحكم المالك الرئيسي' : 'لوحة تحكم المدير'),
              subtitle: Text(_role == 'owner' ? 'إدارة المالك والمشتركين والمديرين والفيديوهات.' : 'إدارة الفيديوهات فقط. لا يمكن للمدير الاطلاع على بيانات المشتركين أو تعيين مديرين.'),
            ),
          ),
          if (_role == 'owner') _adminSubscribers(),
          const SizedBox(height: 18),
          const AdminVideoPanel(),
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
