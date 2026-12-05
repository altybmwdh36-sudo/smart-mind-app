import 'dart:math';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/video_player_page.dart';
import 'screens/account_screen.dart';
import 'screens/publish_screen.dart';
import 'screens/registration_gate.dart';
import 'services/backend.dart';
import 'services/app_settings.dart';
import 'services/video_service.dart';

Future<void> main() async { WidgetsFlutterBinding.ensureInitialized(); await SmartMindBackend.initialize(); runApp(const SmartMindApp()); }
const navy = Color(0xFF0B1426), teal = Color(0xFF25BFC0), gold = Color(0xFF35C9C5), page = Color(0xFFF5F7FB), violet = Color(0xFFE96AA8);

class SmartMindApp extends StatelessWidget {
  const SmartMindApp({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: smartMindThemeMode,
    builder: (context, mode, _) => MaterialApp(
    debugShowCheckedModeBanner: false, title: 'الذكاء العقلي', locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(useMaterial3: true, scaffoldBackgroundColor: page, colorScheme: ColorScheme.fromSeed(seedColor: teal), fontFamily: 'Arial', appBarTheme: const AppBarTheme(backgroundColor: navy, foregroundColor: Colors.white, elevation: 0)),
    darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark, colorScheme: ColorScheme.fromSeed(seedColor: teal, brightness: Brightness.dark), fontFamily: 'Arial'),
    themeMode: mode,
    home: const RegistrationGate(child: HomePage()),
  ));
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}
class _HomePageState extends State<HomePage> {
  final _searchController = TextEditingController();
  final _videoService = VideoService();
  final SpeechToText _speech = SpeechToText();
  bool _voiceListening = false;
  List<SmartVideo> _videos = [];
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  int _tab = 0;
  int _searchRequestId = 0;
  final Random _recommendationRandom = Random();
  String? _lastRecommendationTopic;
  final _categories = const [
    ('التعليم والتحفيز الدراسي والنجاح', Icons.school_rounded),
    ('حلقات الأطفال التعليمية', Icons.child_care_rounded),
    ('برامج الأطفال الدينية والأخلاقية', Icons.auto_stories_rounded),
    ('قصص الأنبياء للأطفال', Icons.menu_book_rounded),
    ('برامج الأطفال المفيدة والهادفة', Icons.video_library_rounded),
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
  void initState() { super.initState(); _refreshRecommendations(); }

  Future<void> _refreshRecommendations() async {
    final topics = _categories.map((category) => category.$1).toList()
      ..remove(_lastRecommendationTopic)
      ..shuffle(_recommendationRandom);
    final topic = topics.isEmpty ? 'التعليم والتحفيز الدراسي والنجاح' : topics.first;
    _lastRecommendationTopic = topic;
    await _search(topic, updateSearchField: false);
  }
  @override
  void dispose() { _speech.stop(); _searchController.dispose(); _videoService.dispose(); super.dispose(); }

  Future<void> _voiceSearch() async {
    try {
      final available = await _speech.initialize(
        onStatus: (status) {
          if (mounted) setState(() => _voiceListening = status == 'listening');
        },
        onError: (_) {
          if (mounted) setState(() => _voiceListening = false);
        },
      );
      if (!available) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('البحث الصوتي غير متاح. تحقق من إذن الميكروفون وخدمة التعرف على الكلام.')),
        );
        return;
      }
      if (!mounted) return;
      setState(() => _voiceListening = true);
      await _speech.listen(
        localeId: 'ar',
        onResult: (result) {
          final words = result.recognizedWords.trim();
          if (words.isNotEmpty) {
            _searchController.value = TextEditingValue(
              text: words,
              selection: TextSelection.collapsed(offset: words.length),
            );
          }
          if (result.finalResult) {
            _speech.stop();
            if (words.isNotEmpty) _search(words);
          }
        },
      );
    } catch (_) {
      if (mounted) {
        setState(() => _voiceListening = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تشغيل البحث الصوتي. تحقق من إعدادات الميكروفون.')),
        );
      }
    }
  }

  String _expandedSearchTerm(String query) {
    // Keep the search query Arabic; the discovery service adds English
    // fallback searches only when Arabic results are limited.
    return query;
  }

  Future<void> _search(String query, {bool updateSearchField = true}) async {
    final requestId = ++_searchRequestId;
    final rawTerm = query.trim().isEmpty ? 'التعليم والتحفيز الدراسي والنجاح' : query.trim();
    final term = _expandedSearchTerm(rawTerm);
    if (updateSearchField) _searchController.text = rawTerm;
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
    appBar: AppBar(toolbarHeight: 58, title: const Row(children: [Icon(Icons.psychology_alt_rounded, color: gold, size: 26), SizedBox(width: 8), Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text('الذكاء العقلي', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: gold)), Text('اكتشف • تعلّم • ابتكر', style: TextStyle(fontSize: 10, color: Colors.white70))])])),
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
      NavigationDestination(icon: Icon(Icons.grid_view_rounded), label: 'اكتشف'),
      NavigationDestination(icon: Icon(Icons.add_circle_outline), label: 'نشر'),
      NavigationDestination(icon: Icon(Icons.bookmark_border), label: 'المحفوظات'),
      NavigationDestination(icon: Icon(Icons.person_outline), label: 'حسابي'),
    ]),
  ));

  Widget _home() => RefreshIndicator(
    onRefresh: () => _searchController.text.trim().isEmpty ? _refreshRecommendations() : _search(_searchController.text),
    child: ListView(padding: const EdgeInsets.fromLTRB(12, 9, 12, 12), children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [navy, teal, violet], begin: Alignment.topRight, end: Alignment.bottomLeft),
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('شاهد، تعلّم، فكّر، وأبدع', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
          SizedBox(height: 3),
          Text('محتوى علمي ومعرفي من مصادر عامة', style: TextStyle(color: Colors.white70, fontSize: 11)),
        ]),
      ),
      const SizedBox(height: 10),
      _searchBox(),
      const SizedBox(height: 11),
      _videoResults(),
      const SizedBox(height: 13),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        const Text('استكشف المجالات', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: navy)),
        TextButton(
          onPressed: () => setState(() => _tab = 1),
          style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 8)),
          child: const Text('عرض الكل >', style: TextStyle(fontSize: 12)),
        ),
      ]),
      GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 6,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 7,
          crossAxisSpacing: 7,
          childAspectRatio: 1.38,
        ),
        itemBuilder: (context, index) => _categoryCard(index),
      ),
    ]),
  );

  Widget _categoryCard(int index) {
    final category = _categories[index];
    const backgrounds = <Color>[
      Color(0xFFFFE7C2), Color(0xFFE7DDFB), Color(0xFFFFE0E8),
      Color(0xFFDDF3F4), Color(0xFFE3EAFD), Color(0xFFE4F2D7),
      Color(0xFFFFE8D8), Color(0xFFE8E0F8), Color(0xFFDCEFF8),
    ];
    final background = backgrounds[index % backgrounds.length];
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () { if (index >= 6) setState(() => _tab = 0); _search(category.$1); },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .82),
                  shape: BoxShape.circle,
                ),
                child: Icon(category.$2, color: teal, size: 25),
              ),
              const SizedBox(height: 7),
              Text(
                category.$1,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: navy,
                  fontSize: 11,
                  height: 1.2,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _discover() => ListView(padding: const EdgeInsets.all(13), children: [
    const Text('المزيد من المجالات', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: navy)),
    const SizedBox(height: 5),
    const Text('تصفّح بقية المجالات واختر ما تريد مشاهدته.', style: TextStyle(fontSize: 12, color: Colors.black54)),
    const SizedBox(height: 13),
    GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _categories.length > 6 ? _categories.length - 6 : 0,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.12,
      ),
      itemBuilder: (context, index) => _categoryCard(index + 6),
    ),
  ]);

  Widget _searchBox() => TextField(controller: _searchController, textInputAction: TextInputAction.search, onSubmitted: _search, decoration: InputDecoration(
    hintText: 'ابحث عن موضوع أو فيديو باللغة العربية...', prefixIcon: const Icon(Icons.search),
    suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(
        tooltip: _voiceListening ? 'إيقاف الاستماع' : 'البحث الصوتي',
        onPressed: () {
          if (_voiceListening) {
            _speech.stop();
            setState(() => _voiceListening = false);
          } else {
            _voiceSearch();
          }
        },
        icon: Icon(_voiceListening ? Icons.mic : Icons.mic_none_rounded, color: _voiceListening ? Colors.red : teal),
      ),
      IconButton(onPressed: () => _search(_searchController.text), icon: const Icon(Icons.arrow_forward)),
    ]),
    filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
  ));

  Widget _videoResults() {
    if (_loading) return const Padding(padding: EdgeInsets.all(35), child: Center(child: CircularProgressIndicator(color: teal)));
    if (_error != null) return Card(color: Colors.white, child: Padding(padding: const EdgeInsets.all(18), child: Column(children: [
      const Icon(Icons.video_library_outlined, color: teal, size: 34), const SizedBox(height: 9),
      Text(_error!, textAlign: TextAlign.center), const SizedBox(height: 10),
      OutlinedButton(onPressed: () => _search(_searchController.text), child: const Text('إعادة المحاولة')),
    ])));
    if (_videos.isEmpty) return const Center(child: Text('لا توجد فيديوهات لعرضها حالياً.'));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('فيديوهات مقترحة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: navy)),
      const SizedBox(height: 11),
      ..._videos.asMap().entries.map((entry) {
        final index = entry.key;
        final video = entry.value;
        return Card(
          color: Colors.white, elevation: 1, margin: const EdgeInsets.only(bottom: 13),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
          child: InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoPlayerPage(videos: _videos, initialIndex: index))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AspectRatio(aspectRatio: 16 / 9, child: Stack(fit: StackFit.expand, children: [
                if (video.thumbnailUrl != null && video.thumbnailUrl!.isNotEmpty)
                  Image.network(video.thumbnailUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _thumbnailFallback())
                else
                  _thumbnailFallback(),
                Center(child: Container(width: 50, height: 50, decoration: BoxDecoration(color: teal.withValues(alpha: .92), shape: BoxShape.circle), child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 34))),
              ])),
              Padding(padding: const EdgeInsets.fromLTRB(13, 11, 13, 13), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CircleAvatar(radius: 17, backgroundColor: Color(0xFFEDE5F7), child: Icon(Icons.play_lesson_rounded, color: teal, size: 19)),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: navy)),
                  const SizedBox(height: 5),
                  Text(video.sourceName, style: const TextStyle(fontSize: 11, color: Colors.black54)),
                ])),
                const Icon(Icons.more_vert, color: Colors.black45, size: 20),
              ])),
            ]),
          ),
        );
      }),
      if (_loadingMore) const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator(color: teal))),
    ]);
  }

  Widget _thumbnailFallback() => Container(
    color: const Color(0xFFE9E0F2),
    child: const Center(child: Icon(Icons.ondemand_video_rounded, color: teal, size: 48)),
  );

  Widget _simple(IconData icon, String title, String subtitle) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
    Icon(icon, color: teal, size: 54), const SizedBox(height: 14),
    Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: navy)),
    const SizedBox(height: 8), Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
  ])));
}
