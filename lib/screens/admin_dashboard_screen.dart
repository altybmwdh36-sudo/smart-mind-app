import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_video_panel.dart';

/// Dashboard entry is shown only to trusted roles. Supabase RLS/RPC policies
/// remain the security boundary for every data operation.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final _client = Supabase.instance.client;
  bool _loading = true;
  bool _authorized = false;
  String _role = 'member';
  int? _subscriberCount;
  String? _error;

  bool get _isOwner => _role == 'owner' || _role == 'super_admin';

  @override
  void initState() {
    super.initState();
    _loadAccess();
  }

  Future<void> _loadAccess() async {
    setState(() {
      _loading = true;
      _error = null;
      _authorized = false;
    });
    try {
      final user = _client.auth.currentUser;
      if (user == null) throw StateError('لا توجد جلسة مستخدم موثوقة.');
      final profile = await _client.from('profiles')
          .select('role').eq('id', user.id).maybeSingle();
      final role = (profile?['role'] ?? 'member').toString();
      if (role != 'owner' && role != 'admin' && role != 'super_admin') {
        if (!mounted) return;
        setState(() {
          _role = role;
          _authorized = false;
        });
        return;
      }
      final count = await _client.rpc('get_smart_mind_subscriber_count');
      if (!mounted) return;
      setState(() {
        _role = role;
        _authorized = true;
        _subscriberCount = (count as num).toInt();
      });
    } catch (_) {
      if (mounted) setState(() {
        _authorized = false;
        _error = 'تعذر التحقق من صلاحية الدخول. تحقق من الاتصال وصلاحيات قاعدة البيانات.';
      });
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(status == 'active' ? 'تم تفعيل الاشتراك.' : 'تم إيقاف الاشتراك.'),
      ));
      setState(() {});
      _loadAccess();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر تعديل الاشتراك. تحقق من صلاحيات المدير.')),
      );
    }
  }

  Widget _ownerManagers() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _client.rpc('get_smart_mind_admin_users').then(
      (rows) => List<Map<String, dynamic>>.from(rows as List),
    ),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Padding(
          padding: EdgeInsets.all(12),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (snapshot.hasError) return const Text('تعذر تحميل قائمة المديرين.');
      final rows = snapshot.data ?? [];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 18),
          const Text('إدارة المديرين المساعدين', style: TextStyle(
            fontSize: 18, fontWeight: FontWeight.w900,
          )),
          if (rows.isEmpty) const Text('لا يوجد مديرون مساعدون حالياً.'),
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
          const SizedBox(height: 8),
          _ownerManagerCandidates(),
        ],
      );
    },
  );

  Widget _ownerManagerCandidates() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _client.rpc('get_smart_mind_manager_candidates').then(
      (rows) => List<Map<String, dynamic>>.from(rows as List),
    ),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) return const Text('تعذر تحميل المرشحين للإدارة.');
      final rows = snapshot.data ?? [];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('تعيين مدير مساعد', style: TextStyle(fontWeight: FontWeight.bold)),
          if (rows.isEmpty) const Text('لا يوجد أعضاء مؤهلون حالياً.'),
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

  Future<void> _setAdminRole(String userId, bool makeAdmin) async {
    try {
      await _client.rpc('set_smart_mind_admin_role', params: {
        'p_user_id': userId,
        'p_make_admin': makeAdmin,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(makeAdmin ? 'تم تعيين المدير.' : 'تم سحب صلاحية المدير.'),
      ));
      setState(() {});
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هذه العملية متاحة للمالك فقط.')),
      );
    }
  }

  Widget _subscriberManagement() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _client.rpc('get_smart_mind_admin_subscribers').then(
      (rows) => List<Map<String, dynamic>>.from(rows as List),
    ),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: Padding(
          padding: EdgeInsets.all(16),
          child: CircularProgressIndicator(),
        ));
      }
      if (snapshot.hasError) {
        return const Card(child: ListTile(
          leading: Icon(Icons.lock_outline),
          title: Text('قائمة المشتركين غير متاحة'),
          subtitle: Text('تحقق من صلاحيات المدير في قاعدة البيانات.'),
        ));
      }
      final rows = snapshot.data ?? [];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text('المشتركون', style: TextStyle(
              fontSize: 18, fontWeight: FontWeight.w900,
            )),
          ),
          if (rows.isEmpty) const Text('لا يوجد مشتركون لعرضهم حالياً.'),
          ...rows.map((row) {
            final active = row['status'] == 'active';
            return Card(
              child: ListTile(
                leading: Icon(active ? Icons.verified_user : Icons.pause_circle_outline),
                title: Text((row['username'] ?? 'مشترك').toString()),
                subtitle: Text(active ? 'اشتراك مجاني نشط' : 'الاشتراك غير نشط'),
                trailing: TextButton(
                  onPressed: () => _setSubscriptionStatus(
                    row['user_id'].toString(), active ? 'cancelled' : 'active',
                  ),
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
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isOwner ? 'لوحة تحكم المالك' : 'لوحة تحكم المدير'),
          actions: [
            IconButton(
              tooltip: 'تحديث',
              onPressed: _loadAccess,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : !_authorized
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.lock_outline, size: 48),
                          const SizedBox(height: 12),
                          Text(_error ?? 'هذه الصفحة مخصصة للمالك والمديرين المصرّح لهم فقط.',
                              textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          FilledButton.tonal(
                            onPressed: _loadAccess,
                            child: const Text('إعادة التحقق'),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: const LinearGradient(
                            colors: [Color(0xFF071525), Color(0xFF12364A)],
                          ),
                          border: Border.all(color: const Color(0xFF00D9D0)),
                        ),
                        child: Row(
                          children: [
                            Icon(_isOwner ? Icons.workspace_premium : Icons.admin_panel_settings,
                                color: const Color(0xFFD6B76C), size: 34),
                            const SizedBox(width: 12),
                            Expanded(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_isOwner ? 'مرحباً بمالك التطبيق' : 'مرحباً بك في الإدارة',
                                  style: const TextStyle(
                                    color: Color(0xFF65F5E8),
                                    fontWeight: FontWeight.w900, fontSize: 17,
                                  )),
                                const SizedBox(height: 4),
                                Text(_isOwner ? 'صلاحيات المالك الرئيسية' : 'صلاحيات المدير الممنوحة',
                                  style: const TextStyle(color: Colors.white70)),
                              ],
                            )),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.people_alt_outlined),
                          title: const Text('المشتركون النشطون'),
                          trailing: Text(_subscriberCount?.toString() ?? '—',
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                        ),
                      ),
                      const SizedBox(height: 14),
                      _subscriberManagement(),
                      if (_isOwner) _ownerManagers(),
                      const SizedBox(height: 18),
                      const AdminVideoPanel(),
                    ],
                  ),
      ),
    );
  }
}
