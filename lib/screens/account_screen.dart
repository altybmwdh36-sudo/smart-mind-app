import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/backend.dart';
import 'admin_video_panel.dart';
import 'admin_dashboard_screen.dart';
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
  bool _freeSubscriptionActive = false;
  bool get _hasAdminAccess => _role == 'admin' || _role == 'owner' || _role == 'super_admin';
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
      String username = '';
      bool subscriptionActive = false;
      String? permissionWarning;
      final user = _user;
      if (user != null) {
        final profile = await _client.from('profiles')
            .select('role, username')
            .eq('id', user.id)
            .maybeSingle();
        role = (profile?['role'] ?? 'member').toString();
        username = (profile?['username'] ?? '').toString().trim();

        // Ask the protected database helpers as well as reading the profile.
        // Do not silently hide authorization failures: that made an owner look
        // like an ordinary member with no explanation.
        try {
          final ownerAccess = await _client.rpc('is_smart_mind_owner');
          final staffAccess = await _client.rpc('is_smart_mind_admin_or_owner');
          if (ownerAccess == true) {
            role = 'owner';
          } else if (staffAccess == true && role == 'member') {
            role = 'admin';
          }
        } catch (error) {
          permissionWarning = 'تعذر التحقق من صلاحيات لوحة التحكم: $error';
        }

        final subscription = await _client.from('subscriptions')
            .select('status, plan')
            .eq('user_id', user.id)
            .maybeSingle();
        subscriptionActive = subscription != null &&
            subscription['plan'] == 'free' &&
            subscription['status'] == 'active';
      }
      if (!mounted) return;
      setState(() {
        _subscriberCount = (count as num).toInt();
        _role = role;
        _username = username;
        _freeSubscriptionActive = subscriptionActive;
        _message = permissionWarning;
      });
    } catch (error) {
      if (mounted) setState(() =>
          _message = 'تعذر تحميل بيانات الحساب أو عدد المشتركين: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editFreeSubscription() async {
    if (_user == null) {
      setState(() => _message = 'تعذر العثور على جلسة العضوية. أعد فتح التطبيق.');
      return;
    }
    final controller = TextEditingController(text: _username);
    final username = await showDialog<String>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('الاشتراك المجاني'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('اكتب اسم المشترك فقط. لا نطلب رقم هاتف أو كلمة مرور أو رمز تحقق.'),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                maxLength: 30,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'اسم المشترك',
                  hintText: 'اسم المستخدم',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
              child: const Text('اشتراك مجاني'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (username == null || !mounted) return;
    if (username.length < 2 || username.length > 30) {
      setState(() => _message = 'اسم المشترك يجب أن يكون من حرفين إلى 30 حرفاً.');
      return;
    }

    try {
      await _client.from('profiles')
          .update({'username': username})
          .eq('id', _user!.id);
      final subscription = await _client.from('subscriptions')
          .select('status, plan')
          .eq('user_id', _user!.id)
          .maybeSingle();
      final active = subscription != null &&
          subscription['plan'] == 'free' &&
          subscription['status'] == 'active';
      if (!mounted) return;
      setState(() {
        _username = username;
        _freeSubscriptionActive = active;
        _message = active
            ? 'تم حفظ اسم المشترك والاشتراك المجاني نشط. يمكنك الدخول والخروج من التطبيق والعودة متى شئت.'
            : 'تم حفظ اسم المشترك، لكن الاشتراك المجاني غير نشط. يرجى مراجعة إدارة التطبيق.';
      });
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _message = 'تعذر حفظ الاشتراك: ${error.message}');
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر إكمال الاشتراك المجاني. تحقق من الاتصال ثم أعد المحاولة.');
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
      if (mounted) setState(() =>
          _message = 'تعذر تعديل الاشتراك. تحقق من صلاحيات المدير.');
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
                title: Text((row['username'] ?? 'مشترك').toString()),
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
            leading: const Icon(Icons.person_pin_circle_outlined),
            title: const Text('اسم المشترك'),
            subtitle: Text(_username.isEmpty ? 'لم يُسجل اسم مشترك بعد' : _username),
            trailing: TextButton(
              onPressed: _editFreeSubscription,
              child: Text(_freeSubscriptionActive ? 'تحديث الاسم' : 'اشتراك مجاني'),
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: Icon(
              _freeSubscriptionActive ? Icons.verified_rounded : Icons.workspace_premium_outlined,
              color: _freeSubscriptionActive ? Colors.green : null,
            ),
            title: const Text('حالة الاشتراك'),
            subtitle: Text(_freeSubscriptionActive ? 'اشتراك مجاني نشط' : 'لا يوجد اشتراك مجاني نشط'),
            trailing: _freeSubscriptionActive
                ? const Icon(Icons.check_circle_rounded, color: Colors.green)
                : TextButton(
                    onPressed: _editFreeSubscription,
                    child: const Text('اشتراك مجاني'),
                  ),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.verified_user_outlined),
            title: Text('مالك التطبيق'),
            subtitle: Text('أبو الطيب معوضه'),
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
              title: Text((_role == 'owner' || _role == 'super_admin') ? 'لوحة تحكم المالك الرئيسي' : 'لوحة تحكم المدير'),
              subtitle: Text((_role == 'owner' || _role == 'super_admin') ? 'التحكم الرئيسي وإدارة المشتركين والفيديوهات والبلاغات.' : 'إدارة المشتركين والفيديوهات والبلاغات وفق الصلاحيات الممنوحة.'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminDashboardScreen())),
            ),
          ),
          _adminSubscribers(),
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
