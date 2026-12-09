import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/video_player_page.dart';
import 'services/video_service.dart';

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
  List<SmartVideo> _videos = [];
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  int _tab = 0;
  int _searchRequestId = 0;
  final _categories = const [('العلوم والفضاء', Icons.rocket_launch_rounded), ('التعليم والدروس', Icons.school_rounded), ('الرياضيات', Icons.calculate_rounded), ('الاختراعات', Icons.lightbulb_rounded), ('التحفيز والنجاح', Icons.emoji_events_rounded), ('تنظيم الوقت', Icons.schedule_rounded)];

  @override
  void initState() { super.initState(); _search('science education motivation'); }
  @override
  void dispose() { _searchController.dispose(); _videoService.dispose(); super.dispose(); }

  String _expandedSearchTerm(String query) {
    switch (query) {
      case 'التحفيز والنجاح':
        return 'student motivation study habits learning success inspiration';
      case 'تنظيم الوقت':
        return 'student time management study skills productivity';
      case 'التعليم والدروس':
        return 'school lessons educational tutorials students';
      case 'الرياضيات':
        return 'mathematics lessons tutorials for students';
      case 'الاختراعات':
        return 'science inventions engineering technology for students';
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
    body: IndexedStack(index: _tab, children: [_home(), _discover(), _simple(Icons.add_circle_outline, 'نشر فيديو', 'سيُضاف النشر بعد تجهيز المراجعة والإشراف.'), _simple(Icons.bookmark_border, 'المحفوظات', 'ميزة حفظ الفيديوهات ستضاف لاحقاً.'), _accountPage()]),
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
    hintText: 'ابحث عن موضوع أو فيديو علمي...', prefixIcon: const Icon(Icons.search),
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
      if (_videoService.hasMoreYouTube || _loadingMore)
        Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: Center(
          child: FilledButton.tonalIcon(
            onPressed: _loadingMore ? null : _loadMoreVideos,
            icon: _loadingMore ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.expand_more),
            label: Text(_loadingMore ? 'جارٍ تحميل المزيد...' : 'تحميل المزيد من الفيديوهات'),
          ),
        )),
    ]);
  }

  Widget _simple(IconData icon, String title, String subtitle) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
    Icon(icon, color: teal, size: 54), const SizedBox(height: 14),
    Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: navy)),
    const SizedBox(height: 8), Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
  ])));

  Widget _accountPage() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.workspace_premium_rounded, color: gold, size: 48),
              SizedBox(height: 14),
              Text(
                'مالك ومطوّر التطبيق',
                style: TextStyle(fontSize: 16, color: Colors.black54),
              ),
              SizedBox(height: 8),
              Text(
                'أبو الطيب معوضه',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  color: navy,
                ),
              ),
              SizedBox(height: 16),
              Text(
                'SMART MIND © جميع الحقوق محفوظة',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Colors.black45),
              ),
            ],
          ),
        ),
      ),
    ),
  );

}
