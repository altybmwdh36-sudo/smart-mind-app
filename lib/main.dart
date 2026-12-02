import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'models/video_result.dart';
import 'pages/video_player_page.dart';
import 'services/video_search_cache.dart';
import 'services/internet_archive_engine.dart';
import 'services/nasa_video_engine.dart';
import 'services/video_discovery_service.dart';
import 'services/wikimedia_engine.dart';
import 'services/youtube_engine.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SmartMindApp());
}

const navy = Color(0xFF102A43);
const teal = Color(0xFF0F766E);
const gold = Color(0xFFD6A84F);
const page = Color(0xFFF4F7FA);

class SmartMindApp extends StatelessWidget {
  const SmartMindApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'الذكاء العقلي',
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: page,
        colorScheme: ColorScheme.fromSeed(seedColor: teal),
        fontFamily: 'Arial',
        appBarTheme: const AppBarTheme(
          backgroundColor: navy,
          foregroundColor: Colors.white,
          centerTitle: false,
        ),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int selectedTab = 0;
  final searchController = TextEditingController();
  bool isSearching = false;
  List<VideoResult> searchResults = [];
  Map<String, String> engineErrors = {};
  final VideoSearchCache searchCache = VideoSearchCache();

  final String youtubeProxyUrl =
      const String.fromEnvironment('SMART_MIND_YOUTUBE_PROXY_URL').trim();

  late final VideoDiscoveryService discovery = VideoDiscoveryService(engines: [
    WikimediaEngine(),
    InternetArchiveEngine(),
    NasaVideoEngine(),
    if (youtubeProxyUrl.isNotEmpty) YouTubeEngine(proxyUrl: youtubeProxyUrl),
  ]);

  Future<void> runSearch(String query) async {
    final term = query.trim();
    if (term.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      isSearching = true;
      engineErrors = {};
    });
    final cached = await searchCache.read(term);
    if (mounted && cached.isNotEmpty) setState(() => searchResults = cached);
    try {
      final report = await discovery.searchAll(term);
      await searchCache.save(term, report.videos);
      if (!mounted) return;
      setState(() {
        searchResults = report.videos;
        engineErrors = report.engineErrors;
        isSearching = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        engineErrors = {'الاتصال': 'تعذر إكمال البحث'};
        isSearching = false;
      });
    }
  }

  Future<void> openVideo(VideoResult video) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => VideoPlayerPage(video: video),
    ));
  }

  final categories = const [
    ('التعليم والدروس', Icons.school_rounded),
    ('القرآن والسيرة', Icons.menu_book_rounded),
    ('العلوم والفضاء', Icons.rocket_launch_rounded),
    ('الرياضيات', Icons.calculate_rounded),
    ('الأسرة والتربية', Icons.family_restroom_rounded),
    ('الإبداع والاختراعات', Icons.lightbulb_rounded),
    ('اللغات والثقافة', Icons.language_rounded),
    ('الفكاهة الهادفة', Icons.emoji_emotions_rounded),
  ];

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  void showNotice(String title) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$title — ستتوفر هذه الميزة في مرحلة الربط التالية')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('الذكاء العقلي', style: TextStyle(fontWeight: FontWeight.w800)),
              Text('SMART MIND', style: TextStyle(fontSize: 10, letterSpacing: 2, color: Color(0xFFD6A84F))),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'الإشعارات',
              onPressed: () => showNotice('الإشعارات'),
              icon: const Icon(Icons.notifications_none_rounded),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: IndexedStack(
          index: selectedTab,
          children: [
            _homeContent(),
            _simplePage(Icons.explore_rounded, 'اكتشف', 'اكتشف مجالات ومحتوى جديدًا'),
            _simplePage(Icons.add_circle_outline_rounded, 'نشر فيديو', 'مساحة نشر الفيديوهات ستُفعّل في مرحلة لاحقة'),
            _simplePage(Icons.bookmark_border_rounded, 'المحفوظات', 'ستظهر هنا الفيديوهات التي تحفظها'),
            _simplePage(Icons.person_outline_rounded, 'حسابي', 'ملفك الشخصي وإعدادات الحساب'),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: selectedTab,
          onDestinationSelected: (index) => setState(() => selectedTab = index),
          backgroundColor: Colors.white,
          indicatorColor: const Color(0xFFD9F0EC),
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
  }


  Widget _searchResultsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('نتائج البحث', '${searchResults.length} فيديو من المصادر المتاحة'),
        const SizedBox(height: 10),
        ...searchResults.map((video) => Card(
          color: Colors.white,
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 9),
          child: ListTile(
            leading: video.thumbnailUrl == null
                ? const CircleAvatar(child: Icon(Icons.play_arrow_rounded))
                : ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      video.thumbnailUrl!,
                      width: 64,
                      height: 52,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox(
                        width: 64, child: Icon(Icons.play_circle_outline),
                      ),
                    ),
                  ),
            title: Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(video.source, maxLines: 1),
            trailing: const Icon(Icons.open_in_new_rounded, color: teal),
            onTap: () => openVideo(video),
          ),
        )),
        if (youtubeProxyUrl.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'YouTube: لم يُفعّل بعد؛ يحتاج إعداد الخادم الآمن.',
              style: TextStyle(color: Colors.black54, fontSize: 12),
            ),
          ),
        if (engineErrors.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'تعذّر الوصول إلى بعض المصادر:\n${engineErrors.entries.map((entry) => '${entry.key}: ${entry.value}').join('\n')}',
              style: const TextStyle(color: Colors.deepOrange, fontSize: 12),
            ),
          ),
        if (searchResults.isEmpty && !isSearching && engineErrors.isEmpty)
          const Text('لم يُعثر على فيديوهات مطابقة لهذا البحث. جرّب كلمات أخرى.'),
      ],
    );
  }

  Widget _homeContent() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [navy, Color(0xFF164E63)],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('شاهد، تعلّم، فكّر، وأبدع', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.bold)),
              SizedBox(height: 9),
              Text('نبني العقل.. ونرتقي بالإنسان', style: TextStyle(color: Color(0xFFE8D5A5), fontSize: 14)),
              SizedBox(height: 16),
              Row(children: [
                Icon(Icons.auto_awesome, color: gold, size: 20),
                SizedBox(width: 8),
                Text('معرفة نافعة وإلهام متجدد', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ],
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: searchController,
          textInputAction: TextInputAction.search,
          onSubmitted: runSearch,
          decoration: InputDecoration(
            hintText: 'ابحث عن موضوع أو فيديو...',
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          ),
        ),
        if (isSearching) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
          const SizedBox(height: 8),
          const Text('يجري البحث في مصادر الفيديو المستقلة...'),
        ],
        if (searchResults.isNotEmpty || engineErrors.isNotEmpty) ...[
          const SizedBox(height: 20),
          _searchResultsSection(),
        ],
        const SizedBox(height: 24),
        _sectionTitle('استكشف المجالات', 'كل ما ينمّي المعرفة والمهارة'),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: categories.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 2.65,
          ),
          itemBuilder: (context, index) {
            final item = categories[index];
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () { searchController.text = item.$1; runSearch(item.$1); },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  Icon(item.$2, color: teal, size: 21),
                  const SizedBox(width: 8),
                  Expanded(child: Text(item.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                ]),
              ),
            );
          },
        ),
        const SizedBox(height: 24),
        _sectionTitle('الترندات المفيدة', 'محتوى رائج بقيمة ومعرفة'),
        const SizedBox(height: 10),
        _emptyCard(Icons.trending_up_rounded, 'سيظهر هنا المحتوى الرائج والمفيد', 'سيُرتّب لاحقًا وفق التفاعل والحداثة والقيمة التعليمية'),
        const SizedBox(height: 22),
        _sectionTitle('أحدث الفيديوهات', 'تعرّف على أحدث ما نُشر'),
        const SizedBox(height: 10),
        _emptyCard(Icons.play_circle_outline_rounded, 'الفيديوهات ستظهر هنا', 'واجهة العرض جاهزة، وسيتم ربط مصادر الفيديو وتشغيلها في المرحلة التالية'),
        const SizedBox(height: 22),
        _sectionTitle('مساحة الإلهام والنجاح', 'أفكار تشجّع على التعلّم والإنجاز'),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: const Color(0xFFFFF8E8), borderRadius: BorderRadius.circular(16)),
          child: const Row(children: [
            Icon(Icons.lightbulb_outline_rounded, color: Color(0xFFB78120), size: 30),
            SizedBox(width: 12),
            Expanded(child: Text('كل فكرة عظيمة تبدأ بسؤال، وكل إنجاز يبدأ بخطوة.', style: TextStyle(height: 1.5, fontWeight: FontWeight.w600))),
          ]),
        ),
      ],
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: navy)),
      const SizedBox(height: 3),
      Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.black54)),
    ]);
  }

  Widget _emptyCard(IconData icon, String title, String subtitle) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Container(
          width: 46, height: 46,
          decoration: BoxDecoration(color: const Color(0xFFE5F2F0), borderRadius: BorderRadius.circular(13)),
          child: Icon(icon, color: teal, size: 25),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(color: Colors.black54, fontSize: 11, height: 1.4)),
        ])),
      ]),
    );
  }

  Widget _simplePage(IconData icon, String title, String subtitle) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: teal, size: 54),
          const SizedBox(height: 14),
          Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: navy)),
          const SizedBox(height: 8),
          Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
        ]),
      ),
    );
  }
}
