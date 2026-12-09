import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_video_panel.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final _client = Supabase.instance.client;
  final _search = TextEditingController();
  bool _loading = true;
  bool _authorized = false;
  bool _busy = false;
  String _role = 'member';
  String? _error;
  Map<String, dynamic> _overview = {};
  List<Map<String, dynamic>> _subscribers = [];
  List<Map<String, dynamic>> _admins = [];
  List<Map<String, dynamic>> _candidates = [];

  bool get _isOwner => _role == 'owner';

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadDashboard() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final user = _client.auth.currentUser;
      if (user == null) throw StateError('جلسة الدخول غير موجودة.');
      final profile = await _client.from('profiles')
          .select('role').eq('id', user.id).maybeSingle();
      final role = (profile?['role'] ?? 'member').toString();
      if (role != 'owner' && role != 'admin') {
        if (mounted) setState(() { _role = role; _authorized = false; });
        return;
      }

      final results = await Future.wait([
        _client.rpc('get_smart_mind_admin_overview'),
        _client.rpc('get_smart_mind_admin_subscribers'),
      ]);
      final overview = Map<String, dynamic>.from(results[0] as Map);
      final subscribers = List<Map<String, dynamic>>.from(
        (results[1] as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );

      List<Map<String, dynamic>> admins = [];
      List<Map<String, dynamic>> candidates = [];
      if (role == 'owner') {
        final ownerResults = await Future.wait([
          _client.rpc('get_smart_mind_admin_users'),
          _client.rpc('get_smart_mind_manager_candidates'),
        ]);
        admins = List<Map<String, dynamic>>.from(
          (ownerResults[0] as List).map((e) => Map<String, dynamic>.from(e as Map)),
        );
        candidates = List<Map<String, dynamic>>.from(
          (ownerResults[1] as List).map((e) => Map<String, dynamic>.from(e as Map)),
        );
      }
      if (!mounted) return;
      setState(() {
        _role = role;
        _authorized = true;
        _overview = overview;
        _subscribers = subscribers;
        _admins = admins;
        _candidates = candidates;
      });
    } catch (error) {
      if (mounted) setState(() {
        _authorized = false;
        _error = 'تعذر تحميل لوحة التحكم. تأكد من تطبيق تحديث قاعدة البيانات وصلاحيات Supabase.\n$error';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _number(String key) => (_overview[key] as num?)?.toInt() ?? 0;

  Future<void> _setSubscriptionStatus(String userId, String status) async {
    await _runAction(
      () => _client.rpc('set_smart_mind_subscription_status', params: {
        'p_user_id': userId, 'p_status': status,
      }),
      status == 'active' ? 'تم تفعيل الاشتراك.' : 'تم إيقاف الاشتراك.',
    );
  }

  Future<void> _setAdminRole(String userId, bool makeAdmin) async {
    await _runAction(
      () => _client.rpc('set_smart_mind_admin_role', params: {
        'p_user_id': userId, 'p_make_admin': makeAdmin,
      }),
      makeAdmin ? 'تم تعيين المدير المساعد.' : 'تم سحب صلاحية المدير.',
    );
  }

  Future<void> _runAction(Future<dynamic> Function() action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(success)));
      await _loadDashboard();
    } on PostgrestException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('رفضت قاعدة البيانات العملية: ${e.message}')),
      );
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر تنفيذ العملية. حاول مرة أخرى.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _sectionTitle(String title, String subtitle, IconData icon) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Row(children: [
      Container(
        width: 40, height: 40,
        decoration: BoxDecoration(
          color: const Color(0xFFE5F7F6),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: const Color(0xFF087E83)),
      ),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
        Text(subtitle, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
      ])),
    ]),
  );

  Widget _metric(String title, int value, IconData icon, Color tint) => Card(
    elevation: 0,
    color: tint.withValues(alpha: .10),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
      side: BorderSide(color: tint.withValues(alpha: .22)),
    ),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: tint, size: 23),
        const SizedBox(height: 11),
        Text(value.toString(), style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w900)),
        const SizedBox(height: 3),
        Text(title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
      ]),
    ),
  );

  Widget _overviewSection() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    _sectionTitle('نظرة عامة', 'مؤشرات التطبيق المحدثة من قاعدة البيانات', Icons.analytics_outlined),
    GridView.count(
      crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 9, crossAxisSpacing: 9, childAspectRatio: 1.42,
      children: [
        _metric('إجمالي المشتركين', _number('total_subscribers'), Icons.people_alt_outlined, const Color(0xFF087E83)),
        _metric('الاشتراكات النشطة', _number('active_subscribers'), Icons.verified_user_outlined, const Color(0xFF16834A)),
        _metric('نشطون خلال 24 ساعة', _number('active_24h'), Icons.today_outlined, const Color(0xFF356AC3)),
        _metric('نشطون خلال 7 أيام', _number('active_7d'), Icons.date_range_outlined, const Color(0xFF7650B5)),
        _metric('الفيديوهات المنشورة', _number('published_videos'), Icons.play_circle_outline, const Color(0xFF16834A)),
        _metric('إجمالي الفيديوهات', _number('total_videos'), Icons.video_library_outlined, const Color(0xFF087E83)),
      ],
    ),
    const SizedBox(height: 10),
    Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          const Icon(Icons.pending_actions_outlined, color: Color(0xFFB7791F)),
          const SizedBox(width: 9),
          const Expanded(child: Text('فيديوهات مرفوضة / معلّقة', style: TextStyle(fontWeight: FontWeight.w700))),
          Text('${_number('rejected_videos')} / ${_number('pending_videos')}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        ]),
      ),
    ),
  ]);

  Widget _subscriberSection() {
    final term = _search.text.trim().toLowerCase();
    final rows = _subscribers.where((r) =>
      (r['username'] ?? '').toString().toLowerCase().contains(term)
    ).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle('إدارة المشتركين', 'متابعة العضويات المجانية والتحكم بحالتها', Icons.manage_accounts_outlined),
      TextField(
        controller: _search,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'ابحث باسم المستخدم...',
          prefixIcon: const Icon(Icons.search),
          filled: true, fillColor: Theme.of(context).colorScheme.surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      const SizedBox(height: 8),
      if (rows.isEmpty)
        const Card(child: ListTile(title: Text('لا توجد نتائج مطابقة.')))
      else
        ...rows.map((row) {
          final active = row['status'] == 'active';
          final userId = row['user_id'].toString();
          return Card(
            elevation: 0,
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: active ? const Color(0xFFE5F7EC) : const Color(0xFFFFF0E5),
                child: Icon(active ? Icons.person : Icons.person_off,
                  color: active ? Colors.green.shade700 : Colors.deepOrange),
              ),
              title: Text((row['username'] ?? 'مشترك').toString(),
                style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(active ? 'اشتراك مجاني نشط' : 'اشتراك غير نشط'),
              trailing: TextButton(
                onPressed: _busy ? null : () => _setSubscriptionStatus(
                  userId, active ? 'cancelled' : 'active',
                ),
                child: Text(active ? 'إيقاف' : 'تفعيل'),
              ),
            ),
          );
        }),
    ]);
  }

  Widget _managerSection() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    _sectionTitle('إدارة المديرين', 'هذه الصلاحيات للمالك فقط', Icons.admin_panel_settings_outlined),
    if (_admins.isEmpty) const Card(child: ListTile(title: Text('لا يوجد مديرون مساعدين حالياً.'))),
    ..._admins.map((row) => Card(
      elevation: 0,
      child: ListTile(
        leading: const Icon(Icons.shield_outlined, color: Color(0xFF087E83)),
        title: Text((row['username'] ?? 'مدير مساعد').toString()),
        subtitle: const Text('مدير مساعد'),
        trailing: TextButton(
          onPressed: _busy ? null : () => _setAdminRole(row['user_id'].toString(), false),
          child: const Text('سحب الصلاحية'),
        ),
      ),
    )),
    const SizedBox(height: 8),
    const Text('تعيين مدير مساعد', style: TextStyle(fontWeight: FontWeight.w900)),
    if (_candidates.isEmpty) const Card(child: ListTile(title: Text('لا يوجد أعضاء متاحون للتعيين.'))),
    ..._candidates.map((row) => Card(
      elevation: 0,
      child: ListTile(
        leading: const Icon(Icons.person_add_alt_1_outlined),
        title: Text((row['username'] ?? 'مشترك').toString()),
        trailing: TextButton(
          onPressed: _busy ? null : () => _setAdminRole(row['user_id'].toString(), true),
          child: const Text('تعيين'),
        ),
      ),
    )),
  ]);

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(
        title: Text(_isOwner ? 'لوحة تحكم المالك' : 'لوحة تحكم المدير'),
        actions: [IconButton(
          tooltip: 'تحديث البيانات',
          onPressed: _loading ? null : _loadDashboard,
          icon: const Icon(Icons.refresh),
        )],
      ),
      body: _loading
        ? const Center(child: CircularProgressIndicator())
        : !_authorized
          ? Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.lock_outline, size: 52),
                const SizedBox(height: 12),
                Text(_error ?? 'هذه الصفحة مخصصة للمالك والمديرين المصرح لهم فقط.',
                  textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton.tonal(onPressed: _loadDashboard, child: const Text('إعادة المحاولة')),
              ]),
            ))
          : RefreshIndicator(
              onRefresh: _loadDashboard,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: const LinearGradient(
                        begin: Alignment.topRight, end: Alignment.bottomLeft,
                        colors: [Color(0xFF071525), Color(0xFF123B50), Color(0xFF087E83)],
                      ),
                      boxShadow: const [BoxShadow(color: Color(0x22087E83), blurRadius: 18, offset: Offset(0, 7))],
                    ),
                    child: Row(children: [
                      const Icon(Icons.psychology_alt_rounded, color: Color(0xFFFFD66B), size: 42),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_isOwner ? 'مركز قيادة SMART MIND' : 'مركز إدارة SMART MIND',
                          style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        Text(_isOwner ? 'تحكم كامل وآمن في المنصة' : 'إدارة المحتوى والعضويات المصرح بها',
                          style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      ])),
                      Icon(_isOwner ? Icons.workspace_premium : Icons.admin_panel_settings,
                        color: const Color(0xFFFFD66B), size: 28),
                    ]),
                  ),
                  _overviewSection(),
                  _subscriberSection(),
                  if (_isOwner) _managerSection(),
                  _sectionTitle('مراجعة المحتوى', 'متابعة الفيديوهات المنشورة وإخفاء المخالف منها', Icons.video_settings_outlined),
                  const AdminVideoPanel(),
                ],
              ),
            ),
    ),
  );
}
