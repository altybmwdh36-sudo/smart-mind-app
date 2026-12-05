import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin-only moderation controls. Database RLS is the authority; hiding this
/// widget in the client is not a security boundary.
class AdminVideoPanel extends StatefulWidget {
  const AdminVideoPanel({super.key});

  @override
  State<AdminVideoPanel> createState() => _AdminVideoPanelState();
}

class _AdminVideoPanelState extends State<AdminVideoPanel> {
  late Future<List<Map<String, dynamic>>> _videos;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _videos = _client
        .from('video_submissions')
        .select('id,title,video_url,description,status,created_at')
        .order('created_at', ascending: false)
        .limit(100);
  }

  Future<void> _setStatus(int id, String status) async {
    try {
      await _client.from('video_submissions').update({
        'status': status,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id);
      if (!mounted) return;
      setState(_reload);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(status == 'approved'
            ? 'تم اعتماد الفيديو وإظهاره للعامة.'
            : 'تم رفض الفيديو وإخفاؤه عن العامة.'),
      ));
    } on PostgrestException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تحديث الفيديو: ${error.message}')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر الاتصال بقاعدة البيانات.')),
        );
      }
    }
  }

  Future<void> _deleteVideo(int id) async {
    try {
      await _client.from('video_submissions').delete().eq('id', id);
      if (mounted) setState(_reload);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر حذف الفيديو. تحقق من صلاحيات المدير.')),
        );
      }
    }
  }

  String _statusLabel(String status) => switch (status) {
    'approved' => 'منشور',
    'pending' => 'بانتظار المراجعة',
    'rejected' => 'مرفوض',
    _ => status,
  };

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Expanded(
            child: Text('إدارة الفيديوهات',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ),
          IconButton(
            tooltip: 'تحديث القائمة',
            onPressed: () => setState(_reload),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      const Text(
        'الفيديوهات المنشورة تبقى ظاهرة مباشرة. استخدم المراجعة للحالات المعلّقة فقط.',
        style: TextStyle(fontSize: 12, color: Colors.black54),
      ),
      const SizedBox(height: 8),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _videos,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Text('تعذر تحميل الفيديوهات. تحقق من صلاحيات قاعدة البيانات.');
          }
          final rows = snapshot.data ?? [];
          if (rows.isEmpty) return const Text('لا توجد فيديوهات منشورة أو معلّقة.');
          return Column(
            children: rows.map((row) {
              final id = (row['id'] as num).toInt();
              final status = (row['status'] ?? '').toString();
              return Card(
                margin: const EdgeInsets.only(bottom: 9),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text((row['title'] ?? '').toString(),
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(_statusLabel(status),
                          style: TextStyle(
                            color: status == 'approved'
                                ? Colors.green.shade700
                                : status == 'pending'
                                    ? Colors.orange.shade800
                                    : Colors.red.shade700,
                          )),
                      if ((row['description'] ?? '').toString().isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text((row['description'] ?? '').toString(),
                            maxLines: 3, overflow: TextOverflow.ellipsis),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          if (status != 'approved')
                            TextButton.icon(
                              onPressed: () => _setStatus(id, 'approved'),
                              icon: const Icon(Icons.check_circle_outline),
                              label: const Text('نشر'),
                            ),
                          if (status != 'rejected')
                            TextButton.icon(
                              onPressed: () => _setStatus(id, 'rejected'),
                              icon: const Icon(Icons.block),
                              label: const Text('رفض وإخفاء'),
                            ),
                          TextButton.icon(
                            onPressed: () => _deleteVideo(id),
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('حذف'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          );
        },
      ),
    ],
  );
}
