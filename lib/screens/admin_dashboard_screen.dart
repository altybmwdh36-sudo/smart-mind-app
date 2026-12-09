import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  SupabaseClient get db => Supabase.instance.client;

  late Future<dynamic> summary;
  late Future<dynamic> members;
  late Future<dynamic> reports;
  late Future<List<Map<String, dynamic>>> videos;
  bool _isOwner = false;

  @override
  void initState() {
    super.initState();
    reload();
    _loadOwnerPermission();
  }

  Future<void> _loadOwnerPermission() async {
    try {
      final value = await db.rpc('is_smart_mind_owner');
      if (mounted) setState(() => _isOwner = value == true);
    } catch (_) {
      if (mounted) setState(() => _isOwner = false);
    }
  }

  void reload() {
    summary = db.rpc('get_smart_mind_dashboard_summary');
    members = db.rpc('get_smart_mind_dashboard_subscribers');
    reports = db.rpc('get_smart_mind_dashboard_reports');
    videos = db
        .from('video_submissions')
        .select('id,title,status,created_at,video_url')
        .order('created_at', ascending: false)
        .limit(100);
  }

  List<Map<String, dynamic>> rows(AsyncSnapshot<dynamic> snapshot) {
    if (!snapshot.hasData) return <Map<String, dynamic>>[];
    return List<Map<String, dynamic>>.from(snapshot.data as List);
  }

  void notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  String date(dynamic value) {
    final parsed = DateTime.tryParse((value ?? '').toString())?.toLocal();
    return parsed == null
        ? 'لم يسجل نشاط'
        : parsed.toString().substring(0, 16);
  }

  Future<void> subscription(String id, String status) async {
    try {
      await db.rpc('set_smart_mind_subscription_status', params: {
        'p_user_id': id,
        'p_status': status,
      });
      if (mounted) {
        setState(reload);
        notice('تم تحديث الاشتراك.');
      }
    } catch (error) {
      notice('تعذر تعديل الاشتراك: $error');
    }
  }

  Future<void> setTestAccount(String id, bool isTestAccount) async {
    if (!_isOwner) {
      notice('تصنيف حسابات الاختبار متاح للمالك فقط.');
      return;
    }
    try {
      await db.rpc('set_smart_mind_test_account', params: {
        'p_user_id': id,
        'p_is_test_account': isTestAccount,
      });
      if (mounted) {
        setState(reload);
        notice(isTestAccount
            ? 'تم استبعاد الحساب من إحصائيات المشتركين.'
            : 'تمت إعادة احتساب الحساب ضمن المشتركين.');
      }
    } catch (error) {
      notice('تعذر تحديث تصنيف الحساب: $error');
    }
  }

  Future<void> report(int id, String status) async {
    try {
      await db.rpc('set_smart_mind_report_status', params: {
        'p_report_id': id,
        'p_status': status,
      });
      if (mounted) {
        setState(reload);
        notice('تم تحديث البلاغ.');
      }
    } catch (error) {
      notice('تعذر تحديث البلاغ: $error');
    }
  }

  Future<void> removeVideo(int id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: const Text(
            'سيحذف سجل الفيديو من التطبيق ويختفي من المنشورات.'),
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
      final row = await db
          .from('video_submissions')
          .select('video_url')
          .eq('id', id)
          .maybeSingle();
      final url = (row?['video_url'] ?? '').toString();
      const marker = '/storage/v1/object/public/smart-mind-videos/';
      final index = url.indexOf(marker);
      if (index >= 0) {
        final objectPath =
            Uri.decodeComponent(url.substring(index + marker.length));
        await db.storage.from('smart-mind-videos').remove([objectPath]);
      }
      await db.rpc('delete_smart_mind_video', params: {'p_video_id': id});
      if (mounted) {
        setState(reload);
        notice('تم حذف الفيديو وملفه من التخزين.');
      }
    } catch (error) {
      notice('تعذر الحذف: $error');
    }
  }

  Widget section(String title, Widget child) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              child,
            ],
          ),
        ),
      );

  Widget metric(String title, dynamic value) => Container(
        width: 145,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text((value ?? 0).toString(),
                style:
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            Text(title, style: const TextStyle(fontSize: 12)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('لوحة تحكم المالك والمدير'),
            actions: [
              IconButton(
                onPressed: () => setState(reload),
                icon: const Icon(Icons.refresh),
                tooltip: 'تحديث اللوحة',
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () async {
              setState(reload);
              await Future.wait([summary, members, reports, videos]);
            },
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                section(
                  'ملخص التطبيق',
                  FutureBuilder<dynamic>(
                    future: summary,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const LinearProgressIndicator();
                      }
                      if (snapshot.hasError || !snapshot.hasData) {
                        return Text(
                            'تعذر تحميل الإحصاءات: ${snapshot.error ?? 'لا توجد بيانات'}');
                      }
                      final list = snapshot.data as List;
                      final values = list.isEmpty
                          ? <String, dynamic>{}
                          : Map<String, dynamic>.from(list.first);
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          metric('المشتركون النشطون',
                              values['active_subscribers']),
                          metric('إجمالي المشتركين',
                              values['total_subscribers']),
                          metric('البلاغات المفتوحة', values['open_reports']),
                          metric('الفيديوهات المنشورة',
                              values['published_videos']),
                        ],
                      );
                    },
                  ),
                ),
                section(
                  'نشاط المشتركين وإدارة العضويات',
                  FutureBuilder<dynamic>(
                    future: members,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const LinearProgressIndicator();
                      }
                      if (snapshot.hasError) {
                        return Text('تعذر تحميل المشتركين: ${snapshot.error}');
                      }
                      final items = rows(snapshot);
                      if (items.isEmpty) {
                        return const Text('لا يوجد مشتركون مسجلون.');
                      }
                      return Column(
                        children: items.map((item) {
                          final active =
                              item['subscription_status'] == 'active';
                          final isTest = item['is_test_account'] == true;
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              isTest
                                  ? Icons.science_outlined
                                  : Icons.account_circle,
                              color: isTest
                                  ? Colors.orange
                                  : (active ? Colors.teal : Colors.grey),
                              size: 30,
                            ),
                            title: Text(
                                (item['username'] ?? 'مشترك').toString()),
                            subtitle: Text(
                              'آخر نشاط: ${date(item['last_seen_at'])}' +
                              '\nمرات فتح التطبيق: ${item['app_open_count'] ?? 0}' +
                              (isTest ? '\nحساب اختبار — مستبعد من الإحصائيات' : ''),
                            ),
                            isThreeLine: true,
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton(
                                  onPressed: () => subscription(
                                    item['user_id'].toString(),
                                    active ? 'cancelled' : 'active',
                                  ),
                                  child: Text(active ? 'إيقاف' : 'تفعيل'),
                                ),
                                if (_isOwner)
                                  IconButton(
                                    tooltip: isTest
                                        ? 'إعادة احتساب كمشترك'
                                        : 'استبعاد كحساب اختبار',
                                    onPressed: () => setTestAccount(
                                      item['user_id'].toString(),
                                      !isTest,
                                    ),
                                    icon: Icon(
                                      isTest
                                          ? Icons.person_add_alt_1
                                          : Icons.science_outlined,
                                    ),
                                  ),
                              ],
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ),
                section(
                  'البلاغات الواردة',
                  FutureBuilder<dynamic>(
                    future: reports,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const LinearProgressIndicator();
                      }
                      if (snapshot.hasError) {
                        return Text('تعذر تحميل البلاغات: ${snapshot.error}');
                      }
                      final items = rows(snapshot);
                      if (items.isEmpty) {
                        return const Text('لا توجد بلاغات حالياً.');
                      }
                      return Column(
                        children: items.map((item) {
                          final isOpen = item['report_status'] == 'open';
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                                (item['video_title'] ?? 'فيديو غير متاح')
                                    .toString()),
                            subtitle: Text(
                              'المبلّغ: ${item['reporter_username'] ?? 'عضو'}' +
                              '\nالسبب: ${item['reason']}' +
                              '\nالحالة: ${item['report_status']}',
                            ),
                            isThreeLine: true,
                            trailing: isOpen
                                ? PopupMenuButton<String>(
                                    onSelected: (value) => report(
                                      (item['report_id'] as num).toInt(),
                                      value,
                                    ),
                                    itemBuilder: (context) => const [
                                      PopupMenuItem(
                                        value: 'reviewed',
                                        child: Text('تمت المراجعة'),
                                      ),
                                      PopupMenuItem(
                                        value: 'dismissed',
                                        child: Text('إغلاق البلاغ'),
                                      ),
                                    ],
                                  )
                                : const Icon(Icons.check_circle_outline),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ),
                section(
                  'إدارة الفيديوهات وحذف غير المناسب',
                  FutureBuilder<List<Map<String, dynamic>>>(
                    future: videos,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const LinearProgressIndicator();
                      }
                      if (snapshot.hasError) {
                        return Text('تعذر تحميل الفيديوهات: ${snapshot.error}');
                      }
                      final items = snapshot.data ?? [];
                      if (items.isEmpty) {
                        return const Text('لا توجد فيديوهات.');
                      }
                      return Column(
                        children: items.map((item) {
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text((item['title'] ?? 'فيديو').toString()),
                            subtitle:
                                Text('الحالة: ${item['status'] ?? 'غير محددة'}'),
                            trailing: IconButton(
                              onPressed: () =>
                                  removeVideo((item['id'] as num).toInt()),
                              icon: const Icon(Icons.delete_outline,
                                  color: Colors.red),
                              tooltip: 'حذف الفيديو',
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ),
                const Text(
                  'النشاط المعروض هو مرات فتح التطبيق وآخر اتصال مسجل، وليس مدة المشاهدة.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      );
}
