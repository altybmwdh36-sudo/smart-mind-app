import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminVideoPanel extends StatefulWidget {
  const AdminVideoPanel({super.key});

  @override
  State<AdminVideoPanel> createState() => _AdminVideoPanelState();
}

class _AdminVideoPanelState extends State<AdminVideoPanel> {
  final _search = TextEditingController();
  late Future<List<Map<String, dynamic>>> _videos;
  String _filter = 'all';
  bool _actionRunning = false;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() {
    _videos = _client
        .from('video_submissions')
        .select('id,title,video_url,description,status,created_at')
        .order('created_at', ascending: false)
        .limit(100);
  }

  Future<void> _setStatus(int id, String status) async {
    if (_actionRunning) return;
    setState(() => _actionRunning = true);
    try {
      await _client.from('video_submissions').update({
        'status': status,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id);
      if (!mounted) return;
      setState(_reload);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(status == 'approved'
            ? 'تم اعتماد الفيديو وإظهاره للمشتركين.'
            : 'تم رفض الفيديو وإخفاؤه عن الخلاصة العامة.'),
      ));
    } on PostgrestException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تحديث الفيديو: ${error.message}')),
      );
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر الاتصال بقاعدة البيانات.')),
      );
    } finally {
      if (mounted) setState(() => _actionRunning = false);
    }
  }

  Future<void> _deleteVideo(int id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأكيد حذف الفيديو'),
        content: const Text('سيُحذف سجل الفيديو نهائياً. هل تريد المتابعة؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف نهائياً'),
          ),
        ],
      ),
    );
    if (confirmed != true || _actionRunning) return;
    setState(() => _actionRunning = true);
    try {
      await _client.from('video_submissions').delete().eq('id', id);
      if (!mounted) return;
      setState(_reload);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف سجل الفيديو.')),
      );
    } on PostgrestException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر حذف الفيديو: ${error.message}')),
      );
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر حذف الفيديو. تحقق من صلاحيات المدير.')),
      );
    } finally {
      if (mounted) setState(() => _actionRunning = false);
    }
  }

  String _statusLabel(String status) => switch (status) {
    'approved' => 'منشور',
    'pending' => 'بانتظار المراجعة',
    'rejected' => 'مرفوض ومخفي',
    _ => status,
  };

  Color _statusColor(String status) => switch (status) {
    'approved' => const Color(0xFF16834A),
    'pending' => const Color(0xFFB7791F),
    'rejected' => const Color(0xFFB42318),
    _ => Colors.blueGrey,
  };

  String _dateLabel(dynamic value) {
    final date = DateTime.tryParse((value ?? '').toString())?.toLocal();
    if (date == null) return 'التاريخ غير متاح';
    return '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextField(
        controller: _search,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'ابحث بعنوان الفيديو...',
          prefixIcon: const Icon(Icons.search),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 7, children: [
        _filterChip('all', 'الكل'),
        _filterChip('approved', 'منشور'),
        _filterChip('pending', 'معلّق'),
        _filterChip('rejected', 'مرفوض'),
      ]),
      const SizedBox(height: 8),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _videos,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.hasError) {
            return const Card(child: ListTile(
              leading: Icon(Icons.lock_outline),
              title: Text('تعذر تحميل الفيديوهات'),
              subtitle: Text('تأكد من صلاحيات المالك أو المدير في قاعدة البيانات.'),
            ));
          }
          final allRows = snapshot.data ?? [];
          final term = _search.text.trim().toLowerCase();
          final rows = allRows.where((row) {
            final statusMatches = _filter == 'all' || row['status'] == _filter;
            final titleMatches = (row['title'] ?? '').toString().toLowerCase().contains(term);
            return statusMatches && titleMatches;
          }).toList();
          if (rows.isEmpty) return const Card(
            child: ListTile(title: Text('لا توجد فيديوهات تطابق عوامل التصفية.')),
          );
          return Column(children: [
            Align(
              alignment: Alignment.centerRight,
              child: Text('يعرض آخر ${allRows.length} فيديو كحد أقصى',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
            ),
            const SizedBox(height: 6),
            ...rows.map((row) {
              final id = (row['id'] as num).toInt();
              final status = (row['status'] ?? '').toString();
              final url = (row['video_url'] ?? '').toString();
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Icon(Icons.video_file_outlined, color: Color(0xFF087E83)),
                        const SizedBox(width: 9),
                        Expanded(child: Text((row['title'] ?? 'فيديو بلا عنوان').toString(),
                          style: const TextStyle(fontWeight: FontWeight.w900))),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                          decoration: BoxDecoration(
                            color: _statusColor(status).withValues(alpha: .10),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(_statusLabel(status), style: TextStyle(
                            color: _statusColor(status), fontSize: 11, fontWeight: FontWeight.w800)),
                        ),
                      ]),
                      const SizedBox(height: 6),
                      Text(_dateLabel(row['created_at']),
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
                      if ((row['description'] ?? '').toString().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text((row['description'] ?? '').toString(),
                          maxLines: 3, overflow: TextOverflow.ellipsis),
                      ],
                      if (url.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        SelectableText(url, maxLines: 1,
                          style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 10)),
                      ],
                      const Divider(height: 20),
                      Wrap(spacing: 6, runSpacing: 4, children: [
                        if (status != 'approved')
                          TextButton.icon(
                            onPressed: _actionRunning ? null : () => _setStatus(id, 'approved'),
                            icon: const Icon(Icons.check_circle_outline),
                            label: const Text('اعتماد ونشر'),
                          ),
                        if (status != 'rejected')
                          TextButton.icon(
                            onPressed: _actionRunning ? null : () => _setStatus(id, 'rejected'),
                            icon: const Icon(Icons.visibility_off_outlined),
                            label: const Text('رفض وإخفاء'),
                          ),
                        TextButton.icon(
                          onPressed: _actionRunning ? null : () => _deleteVideo(id),
                          style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('حذف'),
                        ),
                      ]),
                    ],
                  ),
                ),
              );
            }),
          ]);
        },
      ),
    ],
  );

  Widget _filterChip(String value, String label) => ChoiceChip(
    label: Text(label),
    selected: _filter == value,
    onSelected: (_) => setState(() => _filter = value),
  );
}
