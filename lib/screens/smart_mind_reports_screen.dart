import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SmartMindReportsScreen extends StatefulWidget {
  const SmartMindReportsScreen({super.key});

  @override
  State<SmartMindReportsScreen> createState() => _SmartMindReportsScreenState();
}

class _SmartMindReportsScreenState extends State<SmartMindReportsScreen> {
  final SupabaseClient _db = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final allowed = await _db.rpc('is_smart_mind_admin_or_owner') == true;
    if (!allowed) throw const _Unauthorized();
    final rows = await _db.rpc('get_smart_mind_dashboard_reports') as List;
    return rows.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList();
  }

  void _refresh() {
    if (mounted) setState(() => _future = _load());
  }

  void _notice(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _setStatus(int id, String status) async {
    try {
      await _db.rpc('set_smart_mind_report_status', params: {'p_report_id': id, 'p_status': status});
      _notice('تم تحديث حالة البلاغ.');
      _refresh();
    } catch (_) {
      _notice('تعذر تحديث البلاغ. تحقق من ترحيل قاعدة الاختبار.');
    }
  }

  Future<void> _changeBan(String userId, {required bool ban, String username = ''}) async {
    var reason = '';
    if (ban) {
      final controller = TextEditingController();
      final result = await showDialog<String>(
        context: context,
        builder: (dialogContext) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('تأكيد حظر صاحب الفيديو'),
            content: TextField(
              controller: controller,
              minLines: 2,
              maxLines: 4,
              maxLength: 500,
              decoration: const InputDecoration(labelText: 'سبب الحظر (إلزامي)', border: OutlineInputBorder()),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('تأكيد الحظر')),
            ],
          ),
        ),
      );
      reason = result ?? '';
      controller.dispose();
      if (result == null) return;
      if (reason.length < 3) {
        _notice('اكتب سبباً واضحاً لا يقل عن 3 أحرف.');
        return;
      }
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('فك الحظر'),
          content: Text('هل تريد فك الحظر عن ${username.isEmpty ? 'هذا العضو' : username}؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('فك الحظر')),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      await _db.rpc('set_smart_mind_user_ban', params: {
        'p_user_id': userId, 'p_reason': reason, 'p_banned': ban,
      });
      _notice(ban ? 'تم تسجيل الحظر.' : 'تم فك الحظر.');
      _refresh();
    } catch (_) {
      _notice('تعذر تنفيذ الإجراء. تحقق من صلاحياتك أو حالة الحساب.');
    }
  }

  String _statusLabel(String value) => switch (value) {
    'open' => 'بلاغ جديد',
    'in_review' => 'قيد المراجعة',
    'reviewed' => 'تمت المعالجة',
    'dismissed' => 'مغلق',
    _ => value,
  };

  Color _statusColor(String value) => switch (value) {
    'open' => const Color(0xFFD6B66C),
    'in_review' => const Color(0xFF4DB6AC),
    'reviewed' => const Color(0xFF75C69B),
    _ => Colors.grey,
  };

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F5F1),
        appBar: AppBar(
          backgroundColor: const Color(0xFF071D1B),
          foregroundColor: Colors.white,
          title: const Text('مركز البلاغات'),
          actions: [IconButton(tooltip: 'تحديث البلاغات', onPressed: _refresh, icon: const Icon(Icons.refresh_rounded))],
        ),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError) {
              final denied = snapshot.error is _Unauthorized;
              return Center(child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  denied ? 'هذه الصفحة مخصصة للمالك والمدير المصرّح لهما.' :
                    'تعذر تحميل البلاغات. تأكد من تطبيق ترحيل مركز البلاغات على قاعدة الاختبار.',
                  textAlign: TextAlign.center,
                ),
              ));
            }
            final reports = snapshot.data ?? const [];
            if (reports.isEmpty) return const Center(child: Text('لا توجد بلاغات مسجلة حالياً.'));
            return RefreshIndicator(
              onRefresh: () async => _refresh(),
              child: ListView.separated(
                padding: const EdgeInsets.all(14),
                itemCount: reports.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final report = reports[index];
                  final id = (report['report_id'] as num).toInt();
                  final status = (report['report_status'] ?? 'open').toString();
                  final targetId = report['reported_user_id']?.toString();
                  final targetName = (report['reported_username'] ?? 'عضو غير معروف').toString();
                  final isBanned = report['target_is_banned'] == true;
                  return Card(
                    elevation: 2,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Icon(Icons.flag_circle_rounded, color: Color(0xFF0B806D), size: 28),
                          const SizedBox(width: 8),
                          Expanded(child: Text(
                            (report['video_title'] ?? 'فيديو غير متاح').toString(),
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                          )),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: _statusColor(status).withValues(alpha: .15), borderRadius: BorderRadius.circular(30)),
                            child: Text(_statusLabel(status), style: TextStyle(color: _statusColor(status), fontWeight: FontWeight.w800, fontSize: 11)),
                          ),
                        ]),
                        const Divider(height: 22),
                        Text('صاحب الفيديو: $targetName', style: const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text('المبلّغ: ${report['reporter_username'] ?? 'عضو'}'),
                        const SizedBox(height: 4),
                        Text('سبب البلاغ: ${report['reason'] ?? ''}'),
                        if ((report['video_url'] ?? '').toString().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          SelectableText(report['video_url'].toString(), maxLines: 2, style: const TextStyle(color: Color(0xFF0B806D), fontSize: 11)),
                        ],
                        const SizedBox(height: 12),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          if (status == 'open')
                            OutlinedButton(onPressed: () => _setStatus(id, 'in_review'), child: const Text('بدء المراجعة')),
                          if (status == 'open' || status == 'in_review') ...[
                            FilledButton.tonal(onPressed: () => _setStatus(id, 'reviewed'), child: const Text('تمت المعالجة')),
                            OutlinedButton(onPressed: () => _setStatus(id, 'dismissed'), child: const Text('إغلاق البلاغ')),
                          ],
                          if (targetId != null && targetId.isNotEmpty)
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: isBanned ? const Color(0xFF0B806D) : const Color(0xFF9B3434),
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => _changeBan(targetId, ban: !isBanned, username: targetName),
                              icon: Icon(isBanned ? Icons.lock_open_rounded : Icons.block_rounded),
                              label: Text(isBanned ? 'فك الحظر' : 'حظر صاحب الفيديو'),
                            ),
                        ]),
                      ]),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Unauthorized implements Exception {
  const _Unauthorized();
}
