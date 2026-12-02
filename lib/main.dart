import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:video_player/video_player.dart';
import 'services/video_search_service.dart';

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
  Widget build(BuildContext context) => MaterialApp(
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
        backgroundColor: navy, foregroundColor: Colors.white,
      ),
    ),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int selectedTab = 0;
  final searchController = TextEditingController();
  final searchService = VideoSearchService();
  List<VideoResult> results = [];
  bool searching = false;
  String? searchMessage;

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
    searchService.dispose();
    super.dispose();
  }

  Future<void> runSearch([String? term]) async {
    final query = (term ?? searchController.text).trim();
    if (query.isEmpty) {
      setState(() => searchMessage = 'اكتب موضوعًا للبحث أولاً.');
      return;
    }
    searchController.text = query;
    FocusScope.of(context).unfocus();
    setState(() {
      searching = true;
      searchMessage = null;
      results = [];
    });
    final found = await searchService.search(query);
    if (!mounted) return;
    setState(() {
      searching = false;
      results = found;
      searchMessage = found.isEmpty
          ? 'لم نعثر على فيديوهات قابلة للتشغيل لهذا البحث. جرّب عبارة أخرى.'
          : null;
    });
  }

  void showNotice(String title) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(title)),
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('الذكاء العقلي', style: TextStyle(fontWeight: FontWeight.w800)),
            Text('SMART MIND', style: TextStyle(fontSize: 10, letterSpacing: 2, color: gold)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'الإشعارات',
            onPressed: () => showNotice('الإشعارات ستُفعّل لاحقًا'),
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: IndexedStack(
        index: selectedTab,
        children: [
          _homeContent(),
          _simplePage(Icons.explore_rounded, 'اكتشف', 'ابحث عن فيديوهات في المصادر المجانية'),
          _simplePage(Icons.add_circle_outline_rounded, 'نشر فيديو', 'ميزة نشر الفيديوهات ستُفعّل في مرحلة لاحقة'),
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

  Widget _homeContent() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
    children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [navy, Color(0xFF164E63)],
            begin: Alignment.topRight, end: Alignment.bottomLeft,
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
        onSubmitted: (_) => runSearch(),
        decoration: InputDecoration(
          hintText: 'ابحث عن موضوع أو فيديو...',
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: IconButton(
            tooltip: 'بحث',
            onPressed: () => runSearch(),
            icon: const Icon(Icons.arrow_forward_rounded),
          ),
          filled: true, fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        ),
      ),
      const SizedBox(height: 10),
      const Text('مصادر البحث: Wikimedia Commons • Internet Archive • NASA', style: TextStyle(fontSize: 10, color: Colors.black54)),
      if (searching) ...[
        const SizedBox(height: 16),
        const Center(child: CircularProgressIndicator()),
        const Center(child: Padding(
          padding: EdgeInsets.all(8),
          child: Text('يجري البحث في المصادر المجانية...', style: TextStyle(color: Colors.black54)),
        )),
      ],
      if (searchMessage != null) ...[
        const SizedBox(height: 12),
        _emptyCard(Icons.info_outline, 'نتيجة البحث', searchMessage!),
      ],
      if (results.isNotEmpty) ...[
        const SizedBox(height: 20),
        _sectionTitle('نتائج البحث', '${results.length} فيديو من المصادر المتاحة'),
        const SizedBox(height: 10),
        ...results.map(_videoTile),
      ],
      const SizedBox(height: 24),
      _sectionTitle('استكشف المجالات', 'كل ما ينمّي المعرفة والمهارة'),
      const SizedBox(height: 12),
      GridView.builder(
        shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
        itemCount: categories.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 2.65,
        ),
        itemBuilder: (context, index) {
          final item = categories[index];
          return InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => runSearch(item.$1),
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
      _emptyCard(Icons.trending_up_rounded, 'سيظهر هنا المحتوى الرائج والمفيد', 'سيُفعّل ترتيب الترندات بعد توفر بيانات المشاهدة والتفاعل.'),
      const SizedBox(height: 22),
      _sectionTitle('أحدث الفيديوهات', 'تعرّف على أحدث ما نُشر'),
      const SizedBox(height: 10),
      _emptyCard(Icons.play_circle_outline_rounded, 'ابحث لتشاهد الفيديوهات', 'يمكنك الآن البحث في المصادر المجانية الثلاثة أعلاه.'),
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

  Widget _videoTile(VideoResult video) => Card(
    color: Colors.white,
    margin: const EdgeInsets.only(bottom: 9),
    child: ListTile(
      leading: Container(
        width: 52, height: 52,
        decoration: BoxDecoration(color: const Color(0xFFE5F2F0), borderRadius: BorderRadius.circular(10)),
        child: const Icon(Icons.play_circle_fill_rounded, color: teal, size: 34),
      ),
      title: Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
      subtitle: Text(video.source, style: const TextStyle(color: teal, fontSize: 11)),
      trailing: const Icon(Icons.play_arrow_rounded, color: navy),
      onTap: () => Navigator.push(context, MaterialPageRoute(
        builder: (_) => VideoPlayerPage(video: video),
      )),
    ),
  );

  Widget _sectionTitle(String title, String subtitle) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: navy)),
      const SizedBox(height: 3),
      Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.black54)),
    ],
  );

  Widget _emptyCard(IconData icon, String title, String subtitle) => Container(
    padding: const EdgeInsets.all(17),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
    child: Row(children: [
      Container(
        width: 46, height: 46,
        decoration: BoxDecoration(color: const Color(0xFFE5F2F0), borderRadius: BorderRadius.circular(13)),
        child: Icon(icon, color: teal, size: 25),
      ),
      const SizedBox(width: 12),
      Expanded(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(color: Colors.black54, fontSize: 11, height: 1.4)),
        ],
      )),
    ]),
  );

  Widget _simplePage(IconData icon, String title, String subtitle) => Center(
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

class VideoPlayerPage extends StatefulWidget {
  const VideoPlayerPage({super.key, required this.video});
  final VideoResult video;
  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  late final VideoPlayerController controller;
  String? error;

  @override
  void initState() {
    super.initState();
    controller = VideoPlayerController.networkUrl(Uri.parse(widget.video.url))
      ..initialize().then((_) {
        if (mounted) setState(() {});
        controller.play();
      }).catchError((_) {
        if (mounted) setState(() => error = 'تعذّر تشغيل هذا الملف داخل التطبيق.');
      });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: Text(widget.video.source)),
      body: Center(
        child: error != null
          ? Padding(padding: const EdgeInsets.all(24), child: Text(error!, textAlign: TextAlign.center))
          : controller.value.isInitialized
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                AspectRatio(
                  aspectRatio: controller.value.aspectRatio,
                  child: VideoPlayer(controller),
                ),
                VideoProgressIndicator(controller, allowScrubbing: true),
                IconButton(
                  iconSize: 42,
                  onPressed: () => setState(() {
                    controller.value.isPlaying ? controller.pause() : controller.play();
                  }),
                  icon: Icon(controller.value.isPlaying ? Icons.pause_circle : Icons.play_circle),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(widget.video.title, textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ])
            : const CircularProgressIndicator(),
      ),
    ),
  );
}
