import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  SupabaseClient get _db => Supabase.instance.client;

  bool _checking = true;
  bool _allowed = false;
  bool _owner = false;
  String? _error;
  Future<dynamic>? _summary;
  Future<dynamic>? _members;
  Future<dynamic>? _reports;
  Future<dynamic>? _videos;
  Future<dynamic>? _managers;
  final TextEditingController _managerIdController = TextEditingController();

  @override
  void dispose() {
    _managerIdController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final owner = await _db.rpc('is_smart_mind_owner') == true;
      final allowed = await _db.rpc('is_smart_mind_admin_or_owner') == true;
      if (!mounted) return;
      if (!allowed) {
        setState(() {
          _owner = owner;
          _allowed = false;
          _checking = false;
        });
        return;
      }
      setState(() {
        _owner = owner;
        _allowed = true;
        _summary = _db.rpc('get_smart_mind_dashboard_summary');
        _members = _db.rpc('get_smart_mind_dashboard_subscribers');
        _reports = _db.rpc('get_smart_mind_dashboard_reports');
        _videos = _db.rpc('get_smart_mind_dashboard_videos');
        _managers = owner ? _db.rpc('get_smart_mind_managers') : null;
        _checking = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _allowed = false;
        _checking = false;
        _error = 'تعذر التحقق من الصلاحيات أو تحميل اللوحة. تأكد من تطبيق ترحيل الحماية على قاعدة الاختبار.';
      });
    }
  }

  List<Map<String, dynamic>> _rows(AsyncSnapshot<dynamic> snapshot) {
    if (!snapshot.hasData || snapshot.data is! List) return [];
    return (snapshot.data as List)
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  String _date(dynamic value) {
    final parsed = DateTime.tryParse((value ?? '').toString())?.toLocal();
    if (parsed == null) return 'لا يوجد نشاط مسجل';
    return '${parsed.year}/${parsed.month.toString().padLeft(2, '0')}/${parsed.day.toString().padLeft(2, '0')}';
  }

  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  Future<void> _setSubscription(String userId, String status) async {
    try {
      await _db.rpc('set_smart_mind_subscription_status', params: {
        'p_user_id': userId,
        'p_status': status,
      });
      _notice(status == 'active' ? 'تم تفعيل الاشتراك.' : 'تم إيقاف الاشتراك.');
      await _load();
    } catch (_) {
      _notice('تعذر تعديل الاشتراك. لم يتم تغيير بيانات العضو.');
    }
  }

  Future<void> _setReportStatus(int reportId, String status) async {
    try {
      await _db.rpc('set_smart_mind_report_status', params: {
        'p_report_id': reportId,
        'p_status': status,
      });
      _notice('تم تحديث حالة البلاغ.');
      await _load();
    } catch (_) {
      _notice('تعذر تحديث البلاغ.');
    }
  }

  Future<void> _setManager(String userId, bool makeManager) async {
    try {
      await _db.rpc('set_smart_mind_manager', params: {
        'p_user_id': userId,
        'p_make_manager': makeManager,
      });
      _notice(makeManager ? 'تم تعيين المدير.' : 'تم سحب صلاحية المدير.');
      await _load();
    } catch (_) {
      _notice('هذه العملية متاحة للمالك فقط.');
    }
  }

  Future<void> _deleteVideo(Map<String, dynamic> video) async {
    final id = (video['id'] as num?)?.toInt();
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تأكيد حذف الفيديو'),
        content: const Text('سيُحذف الفيديو من منشورات التطبيق. لا يمكن التراجع عن هذه العملية.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final url = (video['video_url'] ?? '').toString();
      const marker = '/storage/v1/object/public/smart-mind-videos/';
      final position = url.indexOf(marker);
      if (position >= 0) {
        final objectPath = Uri.decodeComponent(url.substring(position + marker.length));
        if (objectPath.isNotEmpty) {
          await _db.storage.from('smart-mind-videos').remove([objectPath]);
        }
      }
      await _db.rpc('delete_smart_mind_video', params: {'p_video_id': id});
      _notice('تم حذف الفيديو.');
      await _load();
    } catch (_) {
      _notice('تعذر حذف الفيديو. لم نكمل حذف السجل إذا تعذر حذف الملف.');
    }
  }

  Widget _section(String title, Widget child, {IconData icon = Icons.dashboard_outlined}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }

  Widget _metric(String label, dynamic value, IconData icon) {
    return SizedBox(
      width: 145,
      child: Card(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 8),
            Text((value ?? 0).toString(), style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
            Text(label, style: const TextStyle(fontSize: 12)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('لوحة تحكم المالك والمدير'),
          actions: [IconButton(
            tooltip: 'تحديث',
            onPressed: _checking ? null : _load,
            icon: const Icon(Icons.refresh),
          )],
        ),
        body: _checking
            ? const Center(child: CircularProgressIndicator())
            : !_allowed
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.lock_outline, size: 48),
                        const SizedBox(height: 12),
                        const Text('هذه الصفحة مخصصة للمالك والمدير المصرّح لهما.'),
                        if (_error != null) ...[
                          const SizedBox(height: 8),
                          Text(_error!, textAlign: TextAlign.center),
                        ],
                        const SizedBox(height: 12),
                        OutlinedButton(onPressed: _load, child: const Text('إعادة التحقق')),
                      ]),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        _section('ملخص التطبيق', FutureBuilder<dynamic>(
                          future: _summary,
                          builder: (context, snapshot) {
                            if (snapshot.connectionState == ConnectionState.waiting) {
                              return const LinearProgressIndicator();
                            }
                            if (snapshot.hasError || !snapshot.hasData) {
                              return const Text('الإحصائيات غير متاحة حالياً.');
                            }
                            final list = snapshot.data as List;
                            final data = list.isEmpty ? <String, dynamic>{} : Map<String, dynamic>.from(list.first);
                            return Wrap(spacing: 6, runSpacing: 6, children: [
                              _metric('المشتركون النشطون', data['active_subscribers'], Icons.verified_user_outlined),
                              _metric('إجمالي الأعضاء', data['total_subscribers'], Icons.people_outline),
                              _metric('البلاغات المفتوحة', data['open_reports'], Icons.flag_outlined),
                              _metric('الفيديوهات المنشورة', data['published_videos'], Icons.video_library_outlined),
                            ]);
                          },
                        ), icon: Icons.analytics_outlined),
                        _section('إدارة المشتركين والنشاط', FutureBuilder<dynamic>(
                          future: _members,
                          builder: (context, snapshot) {
                            if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
                            if (snapshot.hasError) return const Text('تعذر تحميل قائمة الأعضاء.');
                            final members = _rows(snapshot);
                            if (members.isEmpty) return const Text('لا يوجد أعضاء لعرضهم.');
                            return Column(children: members.map((member) {
                              final active = member['subscription_status'] == 'active';
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(Icons.account_circle, color: active ? Colors.teal : Colors.grey, size: 30),
                                title: Text((member['username'] ?? 'عضو').toString()),
                                subtitle: Text('آخر نشاط: ${_date(member['last_seen_at'])}  •  مرات فتح التطبيق: ${member['app_open_count'] ?? 0}'),
                                trailing: TextButton(
                                  onPressed: () => _setSubscription(member['user_id'].toString(), active ? 'cancelled' : 'active'),
                                  child: Text(active ? 'إيقاف' : 'تفعيل'),
                                ),
                              );
                            }).toList());
                          },
                        ), icon: Icons.people_alt_outlined),
                        _section('البلاغات الواردة', FutureBuilder<dynamic>(
                          future: _reports,
                          builder: (context, snapshot) {
                            if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
                            if (snapshot.hasError) return const Text('تعذر تحميل البلاغات.');
                            final reports = _rows(snapshot);
                            if (reports.isEmpty) return const Text('لا توجد بلاغات حالياً.');
                            return Column(children: reports.map((report) {
                              final open = report['report_status'] == 'open';
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text((report['video_title'] ?? 'فيديو غير متاح').toString()),
                                subtitle: Text('المبلّغ: ${report['reporter_username'] ?? 'عضو'}\nالسبب: ${report['reason'] ?? ''}'),
                                isThreeLine: true,
                                trailing: open ? PopupMenuButton<String>(
                                  onSelected: (value) => _setReportStatus((report['report_id'] as num).toInt(), value),
                                  itemBuilder: (context) => const [
                                    PopupMenuItem(value: 'reviewed', child: Text('تمت المراجعة')),
                                    PopupMenuItem(value: 'dismissed', child: Text('إغلاق البلاغ')),
                                  ],
                                ) : const Icon(Icons.check_circle_outline),
                              );
                            }).toList());
                          },
                        ), icon: Icons.flag_outlined),
                        _section('مراجعة الفيديوهات', FutureBuilder<dynamic>(
                          future: _videos,
                          builder: (context, snapshot) {
                            if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
                            if (snapshot.hasError) return const Text('تعذر تحميل الفيديوهات.');
                            final videos = _rows(snapshot);
                            if (videos.isEmpty) return const Text('لا توجد فيديوهات منشورة.');
                            return Column(children: videos.map((video) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text((video['title'] ?? 'فيديو').toString()),
                              subtitle: Text('الحالة: ${video['status'] ?? 'غير محددة'}'),
                              trailing: IconButton(
                                tooltip: 'حذف الفيديو',
                                onPressed: () => _deleteVideo(video),
                                icon: const Icon(Icons.delete_outline, color: Colors.red),
                              ),
                            )).toList());
                          },
                        ), icon: Icons.video_library_outlined),
                        if (_owner) _section('إدارة المديرين', Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FutureBuilder<dynamic>(
                              future: _managers,
                              builder: (context, snapshot) {
                                if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
                                if (snapshot.hasError) return const Text('تعذر تحميل المديرين.');
                                final managers = _rows(snapshot);
                                if (managers.isEmpty) return const Text('لا يوجد مديرون حالياً.');
                                return Column(children: managers.map((manager) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text((manager['username'] ?? 'مدير').toString()),
                                  subtitle: Text('معرّف الحساب: ${manager['user_id'].toString().substring(0, 8)}…'),
                                  trailing: TextButton(
                                    onPressed: () => _setManager(manager['user_id'].toString(), false),
                                    child: const Text('سحب الصلاحية'),
                                  ),
                                )).toList());
                              },
                            ),
                            const Divider(),
                            const Text(
                              'تعيين مدير باستخدام معرّف حساب موثّق',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _managerIdController,
                              textDirection: TextDirection.ltr,
                              decoration: const InputDecoration(
                                hintText: 'xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx',
                                labelText: 'معرّف حساب العضو (UUID)',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: FilledButton.icon(
                                onPressed: () {
                                  final id = _managerIdController.text.trim();
                                  final valid = RegExp(
                                    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}
                          ],
                        ), icon: Icons.admin_panel_settings_outlined),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('يعرض النشاط عدد مرات فتح التطبيق وآخر اتصال مسجل، وليس مدة المشاهدة.', style: TextStyle(fontSize: 12, color: Colors.grey)),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }
}
,
                                  ).hasMatch(id);
                                  if (!valid) {
                                    _notice('أدخل معرّف حساب صحيحاً قبل التعيين.');
                                    return;
                                  }
                                  _setManager(id, true);
                                  _managerIdController.clear();
                                },
                                icon: const Icon(Icons.person_add_alt_1),
                                label: const Text('تعيين مدير'),
                              ),
                            ),
                          ],
                        ), icon: Icons.admin_panel_settings_outlined),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('يعرض النشاط عدد مرات فتح التطبيق وآخر اتصال مسجل، وليس مدة المشاهدة.', style: TextStyle(fontSize: 12, color: Colors.grey)),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }
}
