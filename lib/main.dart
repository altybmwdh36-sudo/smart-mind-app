import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/video_player_page.dart';
import 'services/video_service.dart';
import 'services/trend_service.dart';

void main() { WidgetsFlutterBinding.ensureInitialized(); runApp(const SmartMindApp()); }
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
  final _trendService = TrendService();
  List<TrendTopic> _trends = [];
  bool _trendsLoading = false;
  String? _trendsError;
  List<SmartVideo> _videos = [];
  bool _loading = false;
  String? _error;
  int _tab = 0;
  int _searchRequestId = 0;
  final _categories = const [
    ('التحفيز الدراسي', Icons.emoji_events_rounded),
    ('التعليم والدروس', Icons.school_rounded),
    ('التفوق والنجاح', Icons.workspace_premium_rounded),
    ('تنظيم الوقت', Icons.schedule_rounded),
    ('العلوم والفضاء', Icons.rocket_launch_rounded),
    ('الرياضيات', Icons.calculate_rounded),
    ('الاختراعات والتقنية', Icons.lightbulb_rounded),
    ('الدين والأخلاق', Icons.mosque_rounded),
    ('القرآن والسيرة', Icons.menu_book_rounded),
    ('الرياضة والصحة', Icons.sports_soccer_rounded),
    ('الثقافة والمجتمع', Icons.diversity_3_rounded),
  ];

  @override
  void initState() { super.initState(); _search('student motivation learning study success'); _loadTrends(); }
  @override
  void dispose() { _searchController.dispose(); _videoService.dispose(); _trendService.dispose(); super.dispose(); }

  Future<void> _loadTrends() async {
    setState(() { _trendsLoading = true; _trendsError = null; });
    final results = await _trendService.fetchDailyTrends();
    if (!mounted) return;
    setState(() {
      _trends = results;
      _trendsLoading = false;
      if (results.isEmpty) _trendsError = 'لا تتوفر حالياً ترندات إسلامية عربية مطابقة. حاول التحديث لاحقاً.';
    });
  }

  void _openTrend(TrendTopic trend) {
    _searchController.text = trend.title;
    _search(trend.title);
  }

  String _expandedSearchTerm(String query) {
    switch (query) {
      case 'التحفيز الدراسي':
      case 'التحفيز والنجاح':
        return 'student motivation inspiring education love of learning study goals academic achievement';
      case 'التفوق والنجاح':
        return 'student academic excellence learning success achievement inspiring stories';
      case 'تنظيم الوقت':
        return 'student time management study skills productivity';
      case 'التعليم والدروس':
        return 'school lessons educational tutorials students';
      case 'الرياضيات':
        return 'mathematics lessons tutorials for students';
      case 'الاختراعات':
      case 'الاختراعات والتقنية':
        return 'science inventions engineering technology for students';
      case 'الدين والأخلاق':
        return 'Islamic education values ethics kindness character lessons';
      case 'القرآن والسيرة':
        return 'Quran stories prophets seerah Islamic history educational';
      case 'الرياضة والصحة':
        return 'educational sports science healthy habits teamwork';
      case 'الثقافة والمجتمع':
        return 'social education culture community cooperation life skills';
      case 'العلوم والفضاء':
        return 'science space astronomy educational videos';
      default:
        return query;
    }
  }

  Future<void> _search(String query) async {
    final requestId = ++_searchRequestId;
    final rawTerm = query.trim().isEmpty ? 'science education motivation' : query.trim();
    final term = _expandedSearchTerm(rawTerm);
    setState(() { _loading = true; _error = null; });
    try {
      final results = await _videoService.search(term);
      if (!mounted || requestId != _searchRequestId) return;
      setState(() {
        _videos = results;
        _loading = false;
        if (results.isEmpty) {
          _error = 'لم تعثر محركات الفيديو المتاحة (NASA وInternet Archive وWikimedia Commons) على فيديو قابل للتشغيل لهذا البحث. جرّب صياغة أخرى أو كلمات إنجليزية.';
        }
      });
    } catch (error) {
      if (!mounted || requestId != _searchRequestId) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(
    appBar: AppBar(title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('الذكاء العقلي', style: TextStyle(fontWeight: FontWeight.w800)), Text('SMART MIND', style: TextStyle(fontSize: 10, letterSpacing: 2, color: gold))])),
    body: IndexedStack(index: _tab, children: [_home(), _discover(), _simple(Icons.add_circle_outline, 'نشر فيديو', 'سيُضاف النشر بعد تجهيز المراجعة والإشراف.'), _simple(Icons.bookmark_border, 'المحفوظات', 'ميزة حفظ الفيديوهات ستضاف لاحقاً.'), _simple(Icons.person_outline, 'حسابي', 'إعدادات الحساب ستضاف لاحقاً.')]),
    bottomNavigationBar: NavigationBar(selectedIndex: _tab, onDestinationSelected: (v) => setState(() => _tab = v), destinations: const [
      NavigationDestination(icon: Icon(Icons.home_rounded), label: 'الرئيسية'),
      NavigationDestination(icon: Icon(Icons.explore_outlined), label: 'اكتشف'),
      NavigationDestination(icon: Icon(Icons.add_circle_outline), label: 'نشر'),
      NavigationDestination(icon: Icon(Icons.bookmark_border), label: 'المحفوظات'),
      NavigationDestination(icon: Icon(Icons.person_outline), label: 'حسابي'),
    ]),
  ));

  Widget _home() => RefreshIndicator(onRefresh: () => _search(_searchController.text.isEmpty ? 'NASA science education' : _searchController.text), child: ListView(padding: const EdgeInsets.all(16), children: [
    Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(gradient: const LinearGradient(colors: [navy, Color(0xFF164E63)]), borderRadius: BorderRadius.circular(22)), child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('شاهد، تعلّم، فكّر، وأبدع', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.bold)),
      SizedBox(height: 8), Text('نبني العقل.. ونرتقي بالإنسان', style: TextStyle(color: Color(0xFFE8D5A5))),
      SizedBox(height: 14), Text('محتوى تعليمي وديني وعلمي ورياضي واجتماعي متنوع، مع أولوية خاصة لفيديوهات تحفيز الطلاب على العلم والتعلّم والتفوّق والنجاح.', style: TextStyle(color: Colors.white70)),
    ])),
    const SizedBox(height: 18), _searchBox(), const SizedBox(height: 20),
    const Text('استكشف المجالات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: navy)),
    const SizedBox(height: 10),
    Wrap(spacing: 8, runSpacing: 8, children: _categories.map((c) => ActionChip(avatar: Icon(c.$2, color: teal), label: Text(c.$1), onPressed: () => _search(c.$1))).toList()),
    const SizedBox(height: 20), _videoResults(),
  ]));

  Widget _discover() => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('اكتشف الفيديوهات', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: navy)),
    const SizedBox(height: 14), _dailyTrends(),
    const SizedBox(height: 16), _searchBox(), const SizedBox(height: 16), _videoResults(),
  ]);

  Widget _dailyTrends() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Icon(Icons.trending_up, color: teal),
        const SizedBox(width: 8),
        const Expanded(child: Text('الترندات الإسلامية والعربية اليومية', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: navy))),
        IconButton(onPressed: _loadTrends, tooltip: 'تحديث الترندات', icon: const Icon(Icons.refresh)),
      ]),
      const Text('موضوعات رائجة من الدول العربية، تقتصر على القرآن والسنة والسيرة والعبادات والمناسبات الإسلامية.', style: TextStyle(fontSize: 12, color: Colors.black54)),
      const SizedBox(height: 10),
      if (_trendsLoading) const LinearProgressIndicator(),
      if (_trendsError != null && !_trendsLoading)
        Card(child: Padding(padding: const EdgeInsets.all(12), child: Text(_trendsError!, textAlign: TextAlign.center))),
      if (_trends.isNotEmpty)
        Wrap(spacing: 8, runSpacing: 8, children: _trends.map((trend) => ActionChip(
          avatar: const Icon(Icons.local_fire_department, color: gold, size: 18),
          label: Text('${trend.title} · ${trend.region}', maxLines: 1, overflow: TextOverflow.ellipsis),
          onPressed: () => _openTrend(trend),
        )).toList()),
    ]);
  }

  Widget _searchBox() => TextField(controller: _searchController, textInputAction: TextInputAction.search, onSubmitted: _search, decoration: InputDecoration(
    hintText: 'ابحث عن فيديو تعليمي أو تحفيزي أو ديني أو علمي...', prefixIcon: const Icon(Icons.search),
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
    ]);
  }

  Widget _simple(IconData icon, String title, String subtitle) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
    Icon(icon, color: teal, size: 54), const SizedBox(height: 14),
    Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: navy)),
    const SizedBox(height: 8), Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
  ])));
}
