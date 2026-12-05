import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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
    home: const HomePage(),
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
  final GlobalKey<PublishScreenState> _publishKey = GlobalKey<PublishScreenState>();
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
      child: IndexedStack(index: _tab, children: [_home(), _discover(), PublishScreen(key: _publishKey), _simple(Icons.bookmark_border, 'المحفوظات', 'ميزة حفظ الفيديوهات ستضاف لاحقاً.'), const AccountScreen()]),
    ),
    bottomNavigationBar: NavigationBar(selectedIndex: _tab, onDestinationSelected: (v) { setState(() => _tab = v); if (v == 2) _publishKey.currentState?.openGallery(); }, destinations: const [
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
