import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/backend.dart';
import 'channels_screen.dart';
import 'admin_dashboard_screen.dart' show AdminDashboardScreen;
import 'settings_screen.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  int? _subscriberCount;
  String _username = '';
  bool _freeSubscriptionActive = false;
  bool _isOwner = false;
  bool _isAdmin = false;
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
      String username = '';
      bool subscriptionActive = false;
      bool isOwner = false;
      bool isAdmin = false;
      if (_user != null) {
        try {
          isOwner = await _client.rpc('is_smart_mind_owner') == true;
          isAdmin = await _client.rpc('is_smart_mind_admin_or_owner') == true;
        } catch (_) {
          // Dashboard stays hidden until the protected database migration is installed.
        }
        final profile = await _client.from('profiles')
            .select('username')
            .eq('id', _user!.id)
            .maybeSingle();
        username = (profile?['username'] ?? '').toString().trim();
        final subscription = await _client.from('subscriptions')
            .select('status, plan')
            .eq('user_id', _user!.id)
            .maybeSingle();
        subscriptionActive = subscription != null &&
            subscription['plan'] == 'free' &&
            subscription['status'] == 'active';
      }
      if (!mounted) return;
      setState(() {
        _subscriberCount = (count as num).toInt();
        _username = username;
        _freeSubscriptionActive = subscriptionActive;
        _isOwner = isOwner;
        _isAdmin = isAdmin;
        _message = null;
      });
    } catch (_) {
      if (mounted) setState(() =>
          _message = 'تعذر تحميل بيانات الحساب وعدد المشتركين. تحقق من الاتصال.');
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
            ? 'تم حفظ اسم المشترك والاشتراك المجاني نشط.'
            : 'تم حفظ اسم المشترك، لكن الاشتراك المجاني غير نشط.';
      });
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _message = 'تعذر حفظ الاشتراك: ${error.message}');
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر إكمال الاشتراك المجاني. تحقق من الاتصال ثم أعد المحاولة.');
    }
  }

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
        if (_isOwner)
          Card(
            child: ListTile(
              leading: const Icon(Icons.verified_user_outlined),
              title: const Text('مالك التطبيق'),
              subtitle: const Text('أبو الطيب معوضه • اضغط لفتح لوحة التحكم'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
              ),
            ),
          ),
        if (_isAdmin && !_isOwner)
          Card(
            child: ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: const Text('لوحة تحكم المدير'),
              subtitle: const Text('إدارة المشتركين والنشاط والبلاغات والفيديوهات.'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
              ),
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
        if (_user != null)
          Align(
            alignment: Alignment.center,
            child: TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: _user!.id));
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم نسخ معرّف جلسة الحساب.')),
                  );
                }
              },
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('نسخ معرّف الحساب'),
            ),
          ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_message!, textAlign: TextAlign.center),
          ),
      ],
    );
  }
}
