import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/video_player_page.dart';
import 'services/video_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SmartMindApp());
}

const purple = Color(0xFF51258A);
const deepPurple = Color(0xFF24113F);
const violet = Color(0xFF8152C7);
const gold = Color(0xFFFFD36A);
const page = Color(0xFFF8F5FC);

class SmartMindApp extends StatelessWidget {
  const SmartMindApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'الذكاء العقلي',
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: page,
      colorScheme: ColorScheme.fromSeed(seedColor: purple),
      fontFamily: 'Arial',
      appBarTheme: const AppBarTheme(
        backgroundColor: deepPurple, foregroundColor: Colors.white,
        centerTitle: false, elevation: 0,
      ),
    ),
    home: const HomePage(),
  );
}

class _Category {
  const _Category(this.title, this.icon, this.query);
  final String title, query;
  final IconData icon;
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
  bool _loading = false, _loadingMore = false;
  String? _error;
  int _tab = 0, _searchRequestId = 0;

  static const _categories = <_Category>[
    _Category('حلقات الأطفال', Icons.child_care_rounded, 'حلقات أطفال تعليمية دينية هادفة'),
    _Category('التعليم والدروس', Icons.school_rounded, 'دروس تعليمية باللغة العربية'),
    _Category('العلوم والفضاء', Icons.rocket_launch_rounded, 'علوم الفضاء والفلك بالعربية'),
    _Category('الرياضيات', Icons.calculate_rounded, 'شرح الرياضيات بالعربية'),
    _Category('الاختراعات', Icons.lightbulb_rounded, 'اختراعات وابتكارات علمية بالعربية'),
    _Category('التحفيز والنجاح', Icons.emoji_events_rounded, 'التحفيز على الدراسة والنجاح بالعربية'),
    _Category('الدين والأخلاق', Icons.auto_stories_rounded, 'قصص الأنبياء والأخلاق للأطفال بالعربية'),
    _Category('تنظيم الوقت', Icons.schedule_rounded, 'تنظيم الوقت ومهارات الدراسة بالعربية'),
  ];

  @override
  void initState() {
    super.initState();
    _search('تعليم وعلوم باللغة العربية');
  }

  @override
  void dispose() {
    _searchController.dispose();
    _videoService.dispose();
    super.dispose();
  }

  String _expandedSearchTerm(String query) {
    final category = _categories.where((item) => item.title == query);
    if (category.isNotEmpty) return category.first.query;
    return query;
  }

  Future<void> _search(String query) async {
    final requestId = ++_searchRequestId;
    final rawTerm = query.trim().isEmpty ? 'تعليم وعلوم باللغة العربية' : query.trim();
    final term = _expandedSearchTerm(rawTerm);
    setState(() { _loading = true; _error = null; });
    try {
      final results = await _videoService.search(term);
      if (!mounted || requestId != _searchRequestId) return;
      setState(() {
        _videos = results;
        _loading = false;
        if (results.isEmpty) {
          _error = 'لا توجد نتائج متاحة لهذا البحث حالياً. جرّب موضوعاً آخر أو أعد المحاولة.';
        }
      });
    } catch (error) {
      if (!mounted || requestId != _searchRequestId) return;
      setState(() { _loading = false; _error = error.toString(); });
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
      setState(() { _loadingMore = false; _error = 'تعذّر تحميل المزيد: $error'; });
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.psychology_alt_rounded, color: gold, size: 30),
          SizedBox(width: 9),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('الذكاء العقلي', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19)),
            Text('SMART MIND', style: TextStyle(fontSize: 9, letterSpacing: 2, color: gold)),
          ]),
        ]),
      ),
      body: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.axis == Axis.vertical && notification.metrics.extentAfter < 600) {
            _loadMoreVideos();
          }
          return false;
        },
        child: IndexedStack(index: _tab, children: [
          _home(),
          _discover(),
          _simple(Icons.add_circle_outline, 'نشر فيديو', 'سيُفعّل النشر بعد تجهيز المراجعة والإشراف.'),
          _simple(Icons.bookmark_border, 'المحفوظات', 'ستضاف ميزة حفظ الفيديوهات في مرحلة لاحقة.'),
          _simple(Icons.person_outline, 'حسابي', 'ستضاف إعدادات الحساب عند اكتمال نظام المشتركين.'),
        ]),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFEDE3FA),
        selectedIndex: _tab,
        onDestinationSelected: (value) => setState(() => _tab = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_rounded), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.explore_outlined), label: 'اكتشف'),
          NavigationDestination(icon: Icon(Icons.add_circle_outline), label: 'نشر'),
          NavigationDestination(icon: Icon(Icons.bookmark_border), label: 'المحفوظات'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'حسابي'),
        ],
      ),
    ),
  );

  Widget _home() => RefreshIndicator(
    onRefresh: () => _search(_searchController.text),
    child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
      Container(
        padding: const EdgeInsets.all(21),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [deepPurple, purple, violet],
            begin: Alignment.topRight, end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(25),
          boxShadow: [BoxShadow(color: purple.withValues(alpha: .18), blurRadius: 18, offset: const Offset(0, 8))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.auto_awesome_rounded, color: gold, size: 25),
            SizedBox(width: 7),
            Text('مرحباً بك في عالم المعرفة', style: TextStyle(color: Colors.white70, fontSize: 13)),
          ]),
          const SizedBox(height: 13),
          const Text('شاهد، تعلّم، فكّر، وأبدع', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          const Text('نبني العقل.. ونرتقي بالإنسان', style: TextStyle(color: Color(0xFFFFE6A6), fontSize: 14)),
          const SizedBox(height: 15),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .13), borderRadius: BorderRadius.circular(13)),
            child: const Row(children: [
              Icon(Icons.lightbulb_outline, color: gold, size: 19),
              SizedBox(width: 8),
              Expanded(child: Text('معرفة نافعة، إبداع، ومتعة هادفة', style: TextStyle(color: Colors.white, fontSize: 12))),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 18),
      _searchBox(),
      const SizedBox(height: 23),
      const Text('اكتشف عالمك', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: deepPurple)),
      const SizedBox(height: 12),
      GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: _categories.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 2.65,
        ),
        itemBuilder: (context, index) {
          final category = _categories[index];
          final featured = index == 0;
          return Material(
            color: featured ? const Color(0xFFECE1FA) : Colors.white,
            borderRadius: BorderRadius.circular(15),
            child: InkWell(
              borderRadius: BorderRadius.circular(15),
              onTap: () => _search(category.title),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: featured ? purple : const Color(0xFFF0EAF8),
                    child: Icon(category.icon, size: 18, color: featured ? Colors.white : purple),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(category.title, maxLines: 2, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: deepPurple))),
                ]),
              ),
            ),
          );
        },
      ),
      const SizedBox(height: 23),
      _videoResults(),
    ]),
  );

  Widget _discover() => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('اكتشف الفيديوهات', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: deepPurple)),
    const SizedBox(height: 14),
    _searchBox(),
    const SizedBox(height: 18),
    _videoResults(),
  ]);

  Widget _searchBox() => TextField(
    controller: _searchController,
    textInputAction: TextInputAction.search,
    onSubmitted: _search,
    decoration: InputDecoration(
      hintText: 'ابحث عن فيديو أو موضوع...',
      prefixIcon: const Icon(Icons.search, color: purple),
      suffixIcon: IconButton(onPressed: () => _search(_searchController.text), icon: const Icon(Icons.arrow_forward, color: purple)),
      filled: true, fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(vertical: 15),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFE9E0F2))),
    ),
  );

  Widget _videoResults() {
    if (_loading) return const Padding(padding: EdgeInsets.all(35), child: Center(child: CircularProgressIndicator(color: purple)));
    if (_error != null) return Card(
      color: Colors.white,
      child: Padding(padding: const EdgeInsets.all(18), child: Column(children: [
        const Icon(Icons.video_library_outlined, color: purple, size: 34),
        const SizedBox(height: 9),
        Text(_error!, textAlign: TextAlign.center),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: () => _search(_searchController.text), child: const Text('إعادة المحاولة')),
      ])),
    );
    if (_videos.isEmpty) return const Center(child: Text('لا توجد فيديوهات لعرضها حالياً.'));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('فيديوهات مقترحة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: deepPurple)),
      const SizedBox(height: 11),
      ..._videos.asMap().entries.map((entry) {
        final index = entry.key;
        final video = entry.value;
        return Card(
          color: Colors.white,
          elevation: 1,
          margin: const EdgeInsets.only(bottom: 13),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
          child: InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => VideoPlayerPage(videos: _videos, initialIndex: index),
            )),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(fit: StackFit.expand, children: [
                  if (video.thumbnailUrl != null && video.thumbnailUrl!.isNotEmpty)
                    Image.network(video.thumbnailUrl!, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _thumbnailFallback())
                  else
                    _thumbnailFallback(),
                  Align(
                    alignment: Alignment.center,
                    child: Container(
                      width: 48, height: 48,
                      decoration: BoxDecoration(color: purple.withValues(alpha: .92), shape: BoxShape.circle),
                      child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 32),
                    ),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 11, 13, 13),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const CircleAvatar(radius: 17, backgroundColor: Color(0xFFEDE5F7), child: Icon(Icons.play_lesson_rounded, color: purple, size: 19)),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: deepPurple)),
                    const SizedBox(height: 5),
                    Text(video.sourceName, style: const TextStyle(fontSize: 11, color: Colors.black54)),
                  ])),
                  const Icon(Icons.more_vert, color: Colors.black45, size: 20),
                ]),
              ),
            ]),
          ),
        );
      }),
      if (_loadingMore) const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator(color: purple))),
    ]);
  }

  Widget _thumbnailFallback() => Container(
    color: const Color(0xFFE9E0F2),
    child: const Center(child: Icon(Icons.ondemand_video_rounded, color: purple, size: 48)),
  );

  Widget _simple(IconData icon, String title, String subtitle) => Center(
    child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, color: purple, size: 54),
      const SizedBox(height: 14),
      Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: deepPurple)),
      const SizedBox(height: 8),
      Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
    ])),
  );
}
