import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'screens/video_player_page.dart';
import 'screens/account_screen.dart';
import 'screens/publish_screen.dart';
import 'services/backend.dart';
import 'services/video_service.dart';

Future<void> main() async { WidgetsFlutterBinding.ensureInitialized(); await SmartMindBackend.initialize(); runApp(const SmartMindApp()); }
const navy = Color(0xFF102A43), teal = Color(0xFF0F766E), gold = Color(0xFFD6A84F), page = Color(0xFFF4F7FA);

class SmartMindApp extends StatelessWidget {
  const SmartMindApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false, title: 'الذكاء العقلي', locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(useMaterial3: true, scaffoldBackgroundColor: page, colorScheme: ColorScheme.fromSeed(seedColor: teal), fontFamily: 'Arial', appBarTheme: const AppBarTheme(backgroundColor: navy, foregroundColor: Colors.white)),
    home: const EntryGate(),
  );
}

class EntryGate extends StatefulWidget {
  const EntryGate({super.key});
  @override
  State<EntryGate> createState() => _EntryGateState();
}

class _EntryGateState extends State<EntryGate> {
  bool _checking = true;
  bool _registered = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkAccount();
  }

  Future<void> _checkAccount() async {
    if (!SmartMindBackend.initialized) {
      setState(() {
        _checking = false;
        _error = 'تعذر الاتصال بخدمة الحسابات. يرجى المحاولة لاحقاً.';
      });
      return;
    }
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) {
        if (mounted) setState(() { _registered = false; _checking = false; });
        return;
      }
      final profile = await Supabase.instance.client
          .from('profiles')
          .select('username')
          .eq('id', user.id)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _registered = (profile?['username'] ?? '').toString().trim().length >= 2;
        _checking = false;
      });
    } catch (_) {
      if (mounted) setState(() {
        _checking = false;
        _error = 'تعذر التحقق من الحساب. تحقق من اتصال الإنترنت ثم أعد المحاولة.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_outlined, size: 48, color: teal),
                const SizedBox(height: 12),
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(onPressed: () {
                  setState(() { _checking = true; _error = null; });
                  _checkAccount();
                }, child: const Text('إعادة المحاولة')),
              ],
            ),
          ),
        ),
      );
    }
    if (_registered) return const HomePage();
    return FreeJoinScreen(onJoined: () {
      if (mounted) setState(() => _registered = true);
    });
  }
}

class FreeJoinScreen extends StatefulWidget {
  const FreeJoinScreen({super.key, required this.onJoined});
  final VoidCallback onJoined;
  @override
  State<FreeJoinScreen> createState() => _FreeJoinScreenState();
}

class _FreeJoinScreenState extends State<FreeJoinScreen> {
  final _username = TextEditingController();
  bool _saving = false;
  String? _message;

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final name = _username.text.trim();
    if (name.length < 2 || name.length > 40) {
      setState(() => _message = 'اكتب اسم مستخدم من حرفين إلى 40 حرفاً.');
      return;
    }
    if (!SmartMindBackend.initialized) {
      setState(() => _message = 'خدمة الاشتراك غير متاحة حالياً.');
      return;
    }
    setState(() { _saving = true; _message = null; });
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) {
        await client.auth.signInAnonymously();
      }
      final user = client.auth.currentUser;
      if (user == null) throw const AuthException('تعذر إنشاء الحساب الداخلي.');
      await client.from('profiles').update({'username': name}).eq('id', user.id);
      final profile = await client.from('profiles')
          .select('username').eq('id', user.id).maybeSingle();
      if ((profile?['username'] ?? '').toString().trim() != name) {
        throw const AuthException('لم يتم حفظ اسم المستخدم.');
      }
      if (mounted) widget.onJoined();
    } on AuthException catch (e) {
      if (mounted) setState(() => _message = 'تعذر إنشاء الاشتراك المجاني: ${e.message}');
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر إكمال الاشتراك. تحقق من اتصال الإنترنت ثم حاول مجدداً.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: page,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.psychology_alt_rounded, size: 76, color: teal),
                  const SizedBox(height: 18),
                  const Text('الذكاء العقلي', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: navy)),
                  const SizedBox(height: 8),
                  const Text('أهلاً بك! اكتب اسم المستخدم للانضمام والاستمتاع بالمحتوى الهادف.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.6)),
                  const SizedBox(height: 26),
                  TextField(
                    controller: _username,
                    enabled: !_saving,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _saving ? null : _join(),
                    maxLength: 40,
                    decoration: const InputDecoration(
                      labelText: 'اسم المستخدم',
                      hintText: 'اكتب اسمك هنا',
                      prefixIcon: Icon(Icons.person_outline),
                      border: OutlineInputBorder(),
                      filled: true,
                      fillColor: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 54,
                    child: FilledButton(
                      onPressed: _saving ? null : _join,
                      child: _saving
                        ? const SizedBox(width: 22, height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('الاشتراك المجاني', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 14),
                    Text(_message!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red)),
                  ],
                  const SizedBox(height: 16),
                  const Text('لا نطلب رقم هاتف أو بريد إلكتروني أو كلمة مرور.',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontSize: 13)),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}
class _HomePageState extends State<HomePage> {
  final _searchController = TextEditingController();
  final _videoService = VideoService();
  List<SmartVideo> _videos = [];
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  int _tab = 0;
  int _searchRequestId = 0;
  final _categories = const [
    ('التعليم والتحفيز الدراسي والنجاح', Icons.school_rounded),
    ('الدين الإسلامي والقيم والأخلاق', Icons.auto_stories_rounded),
    ('العفة والحشمة والحياء', Icons.favorite_border_rounded),
    ('التربية والتزكية وتهذيب النفس', Icons.spa_rounded),
    ('الوعي والهوية والقيم', Icons.psychology_alt_rounded),
    ('التربية والأسرة والتنشئة الإيجابية', Icons.family_restroom_rounded),
    ('الإرشاد الأسري والتربوي', Icons.support_agent_rounded),
    ('مهارات التواصل الفعّال', Icons.record_voice_over_rounded),
    ('تطوير الذات وبناء الشخصية', Icons.trending_up_rounded),
    ('مهارات الحياة والقيادة', Icons.groups_rounded),
    ('النجاح وصناعة المستقبل', Icons.emoji_events_rounded),
    ('العلوم والفضاء والاختراعات', Icons.rocket_launch_rounded),
    ('الرياضيات وشرح الدروس', Icons.calculate_rounded),
  ];

  @override
  void initState() { super.initState(); _search('التعليم والتحفيز الدراسي والنجاح'); }
  @override
  void dispose() { _searchController.dispose(); _videoService.dispose(); super.dispose(); }

  String _expandedSearchTerm(String query) {
    // Keep the search query Arabic; the discovery service adds English
    // fallback searches only when Arabic results are limited.
    return query;
  }

  Future<void> _search(String query) async {
    final requestId = ++_searchRequestId;
    final rawTerm = query.trim().isEmpty ? 'التعليم والتحفيز الدراسي والنجاح' : query.trim();
    final term = _expandedSearchTerm(rawTerm);
    setState(() { _loading = true; _error = null; });
    try {
      final results = await _videoService.search(term);
      if (!mounted || requestId != _searchRequestId) return;
      setState(() {
        _videos = results;
        _loading = false;
        if (results.isEmpty) {
          _error = 'لم تُرجع مصادر الفيديو نتائج. يشمل البحث YouTube وNASA وInternet Archive وWikimedia Commons. إذا تكرر ذلك، فقد تكون مشكلة مفتاح YouTube API أو صلاحياته أو حصة الاستخدام؛ جرّب إعادة المحاولة.';
        }
      });
    } catch (error) {
      if (!mounted || requestId != _searchRequestId) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _loadMoreVideos() async {
    if (_loadingMore || !_videoService.hasMoreYouTube) return;
    setState(() => _loadingMore = true);
    try {
      final next = await _videoService.loadMore();
      if (!mounted) return;
      final known = _videos.map((video) => video.id).toSet();
      setState(() {
        _videos = [..._videos, ...next.where((video) => known.add(video.id))];
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _error = 'تعذّر تحميل بقية الفيديوهات: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(
    appBar: AppBar(title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('الذكاء العقلي', style: TextStyle(fontWeight: FontWeight.w800)), Text('SMART MIND', style: TextStyle(fontSize: 10, letterSpacing: 2, color: gold))])),
    body: NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis == Axis.vertical &&
            notification.metrics.extentAfter < 600) {
          _loadMoreVideos();
        }
        return false;
      },
      child: IndexedStack(index: _tab, children: [_home(), _discover(), const PublishScreen(), _simple(Icons.bookmark_border, 'المحفوظات', 'ميزة حفظ الفيديوهات ستضاف لاحقاً.'), const AccountScreen()]),
    ),
    bottomNavigationBar: NavigationBar(selectedIndex: _tab, onDestinationSelected: (v) => setState(() => _tab = v), destinations: const [
      NavigationDestination(icon: Icon(Icons.home_rounded), label: 'الرئيسية'),
      NavigationDestination(icon: Icon(Icons.explore_outlined), label: 'اكتشف'),
      NavigationDestination(icon: Icon(Icons.add_circle_outline), label: 'نشر'),
      NavigationDestination(icon: Icon(Icons.bookmark_border), label: 'المحفوظات'),
      NavigationDestination(icon: Icon(Icons.person_outline), label: 'حسابي'),
    ]),
  ));

  Widget _home() => RefreshIndicator(onRefresh: () => _search(_searchController.text.isEmpty ? 'التعليم والتحفيز الدراسي والنجاح' : _searchController.text), child: ListView(padding: const EdgeInsets.all(16), children: [
    Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(gradient: const LinearGradient(colors: [navy, Color(0xFF164E63)]), borderRadius: BorderRadius.circular(22)), child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('شاهد، تعلّم، فكّر، وأبدع', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.bold)),
      SizedBox(height: 8), Text('نبني العقل.. ونرتقي بالإنسان', style: TextStyle(color: Color(0xFFE8D5A5))),
      SizedBox(height: 14), Text('محتوى علمي ومعرفي من مصادر عامة', style: TextStyle(color: Colors.white70)),
    ])),
    const SizedBox(height: 18), _searchBox(), const SizedBox(height: 20),
    const Text('استكشف المجالات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: navy)),
    const SizedBox(height: 10),
    Wrap(spacing: 8, runSpacing: 8, children: _categories.map((c) => ActionChip(avatar: Icon(c.$2, color: teal), label: Text(c.$1), onPressed: () => _search(c.$1))).toList()),
    const SizedBox(height: 20), _videoResults(),
  ]));

  Widget _discover() => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('اكتشف الفيديوهات', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: navy)),
    const SizedBox(height: 14), _searchBox(), const SizedBox(height: 16), _videoResults(),
  ]);

  Widget _searchBox() => TextField(controller: _searchController, textInputAction: TextInputAction.search, onSubmitted: _search, decoration: InputDecoration(
    hintText: 'ابحث عن موضوع أو فيديو باللغة العربية...', prefixIcon: const Icon(Icons.search),
    suffixIcon: IconButton(onPressed: () => _search(_searchController.text), icon: const Icon(Icons.arrow_forward)),
    filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
  ));

  Widget _videoResults() {
    if (_loading) return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()));
    if (_error != null) return Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(children: [
      const Icon(Icons.info_outline, color: teal, size: 32), const SizedBox(height: 8),
      Text(_error!, textAlign: TextAlign.center), const SizedBox(height: 10),
      OutlinedButton(onPressed: () => _search(_searchController.text), child: const Text('إعادة المحاولة')),
    ])));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('فيديوهات متاحة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: navy)),
      const SizedBox(height: 8),
      ..._videos.asMap().entries.map((entry) { final index = entry.key; final v = entry.value; return Card(margin: const EdgeInsets.only(bottom: 10), child: ListTile(
        leading: const CircleAvatar(backgroundColor: Color(0xFFE5F2F0), child: Icon(Icons.play_arrow, color: teal)),
        title: Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text('${v.sourceName} • فيديو من مصدر عام'), trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoPlayerPage(videos: _videos, initialIndex: index))),
      )); }),
      if (_loadingMore) const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator())),
    ]);
  }

  Widget _simple(IconData icon, String title, String subtitle) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
    Icon(icon, color: teal, size: 54), const SizedBox(height: 14),
    Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: navy)),
    const SizedBox(height: 8), Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
  ])));
}
