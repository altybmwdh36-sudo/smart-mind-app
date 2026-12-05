import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/backend.dart';

class ChannelsScreen extends StatefulWidget {
  const ChannelsScreen({super.key});
  @override
  State<ChannelsScreen> createState() => _ChannelsScreenState();
}

class _ChannelsScreenState extends State<ChannelsScreen> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _imageUrl = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  Map<String, dynamic>? _channel;
  String? _message;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _loadChannel();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _imageUrl.dispose();
    super.dispose();
  }

  Future<void> _loadChannel() async {
    if (!SmartMindBackend.initialized || _client.auth.currentUser == null) {
      if (mounted) setState(() {
        _loading = false;
        _message = 'يلزم تسجيل الاشتراك المجاني أولاً.';
      });
      return;
    }
    try {
      final row = await _client.from('channels')
          .select('id,name,description,image_url,created_at')
          .eq('owner_id', _client.auth.currentUser!.id)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _channel = row;
        _loading = false;
        if (row != null) {
          _name.text = (row['name'] ?? '').toString();
          _description.text = (row['description'] ?? '').toString();
          _imageUrl.text = (row['image_url'] ?? '').toString();
        }
      });
    } catch (_) {
      if (mounted) setState(() {
        _loading = false;
        _message = 'تعذر تحميل القناة. تأكد من تطبيق تحديث قاعدة البيانات.';
      });
    }
  }

  Future<void> _saveChannel() async {
    final name = _name.text.trim();
    final description = _description.text.trim();
    final imageUrl = _imageUrl.text.trim();
    final imageUri = imageUrl.isEmpty ? null : Uri.tryParse(imageUrl);
    if (name.length < 3 || name.length > 50) {
      setState(() => _message = 'اسم القناة يجب أن يكون من 3 إلى 50 حرفاً.');
      return;
    }
    if (description.length > 500) {
      setState(() => _message = 'الوصف يجب ألا يتجاوز 500 حرف.');
      return;
    }
    if (imageUrl.isNotEmpty &&
        (imageUri == null || !{'http', 'https'}.contains(imageUri.scheme) || imageUri.host.isEmpty)) {
      setState(() => _message = 'رابط صورة القناة غير صحيح.');
      return;
    }
    final user = _client.auth.currentUser;
    if (user == null) {
      setState(() => _message = 'سجّل الاشتراك المجاني أولاً.');
      return;
    }

    final creating = _channel == null;
    setState(() { _saving = true; _message = null; });
    try {
      final subscription = await _client.from('subscriptions')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();
      if (subscription?['status'] != 'active') {
        setState(() => _message = 'إنشاء القناة متاح للمشتركين النشطين فقط.');
        return;
      }
      final values = {
        'name': name,
        'description': description,
        'image_url': imageUrl.isEmpty ? null : imageUrl,
      };
      final row = _channel == null
          ? await _client.from('channels')
              .insert({...values, 'owner_id': user.id})
              .select('id,name,description,image_url,created_at')
              .single()
          : await _client.from('channels')
              .update(values)
              .eq('id', _channel!['id'])
              .select('id,name,description,image_url,created_at')
              .single();
      if (!mounted) return;
      setState(() {
        _channel = row;
        _message = creating ? 'تم إنشاء القناة.' : 'تم حفظ بيانات القناة.';
      });
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _message = 'تعذر حفظ القناة: ${error.message}');
    } catch (_) {
      if (mounted) setState(() => _message = 'حدث خطأ أثناء حفظ القناة. تحقق من اتصال الإنترنت.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<List<Map<String, dynamic>>> _loadChannelVideos() async {
    if (_channel == null) return [];
    final rows = await _client.from('video_submissions')
        .select('id,title,description,created_at')
        .eq('channel_id', _channel!['id'])
        .eq('status', 'approved')
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('قناتي')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('أنشئ قناتك الخاصة', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text('إنشاء القناة متاح لكل مشترك نشط مجاناً. يمكنك تعديل بيانات قناتك لاحقاً.'),
            const SizedBox(height: 16),
            if (_channel?['image_url'] != null && (_channel!['image_url'] as String).isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.network(_channel!['image_url'], height: 150, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox(height: 80, child: Icon(Icons.broken_image_outlined))),
              ),
            TextField(
              controller: _name,
              maxLength: 50,
              decoration: const InputDecoration(labelText: 'اسم القناة', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _description,
              maxLength: 500,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'وصف القناة', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _imageUrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'رابط صورة القناة (اختياري)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _saving ? null : _saveChannel,
              icon: const Icon(Icons.add_to_photos_outlined),
              label: Text(_saving ? 'جارٍ الحفظ...' : (_channel == null ? 'إنشاء القناة' : 'حفظ التعديلات')),
            ),
            if (_message != null) Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_message!, textAlign: TextAlign.center),
            ),
            if (_channel != null) ...[
              const Divider(height: 30),
              Text('فيديوهات قناة ${_channel!['name']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _loadChannelVideos(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator()));
                  }
                  final videos = snapshot.data ?? [];
                  if (videos.isEmpty) return const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('لا توجد فيديوهات منشورة في قناتك بعد. الفيديوهات الجديدة التي تنشرها ستظهر هنا.'),
                  );
                  return Column(children: videos.map((video) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.play_circle_outline),
                      title: Text((video['title'] ?? '').toString()),
                      subtitle: Text((video['description'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                  )).toList());
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
