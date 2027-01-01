import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/video_player_page.dart';
import 'screens/account_screen.dart';
import 'screens/publish_screen.dart';
import 'screens/registration_gate.dart';
import 'screens/search_browser_page.dart';
import 'screens/smart_mind_features_screen.dart';
import 'services/backend.dart';
import 'services/app_settings.dart';
import 'services/video_service.dart';
import 'widgets/published_video_feed.dart';

Future<void> main() async { WidgetsFlutterBinding.ensureInitialized(); await SmartMindBackend.initialize(); runApp(const SmartMindApp()); }
const navy = Color(0xFF071D1B), teal = Color(0xFF075B50), gold = Color(0xFF16A68A), page = Color(0xFFF3F5F1), violet = Color(0xFFD6B66C);

class SmartMindApp extends StatelessWidget {
  const SmartMindApp({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: smartMindThemeMode,
    builder: (context, mode, _) => MaterialApp(
    debugShowCheckedModeBanner: false, title: 'الذكاء العقلي', locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(useMaterial3: true, scaffoldBackgroundColor: page, colorScheme: ColorScheme.fromSeed(seedColor: teal, surface: const Color(0xFFF3F5F1)), fontFamily: 'Arial', appBarTheme: const AppBarTheme(backgroundColor: navy, foregroundColor: Colors.white, elevation: 0), cardTheme: const CardThemeData(color: Color(0xFFFFFFFF), elevation: 1, margin: EdgeInsets.symmetric(vertical: 5)), navigationBarTheme: const NavigationBarThemeData(backgroundColor: Color(0xFFFFFFFF), indicatorColor: Color(0xFFDDEBE3)), floatingActionButtonTheme: const FloatingActionButtonThemeData(backgroundColor: Color(0xFF075B50), foregroundColor: Colors.white)),
    darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark, scaffoldBackgroundColor: const Color(0xFF071D1B), colorScheme: ColorScheme.fromSeed(seedColor: teal, brightness: Brightness.dark, surface: const Color(0xFF0D302A)), fontFamily: 'Arial', appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF071D1B), foregroundColor: Colors.white, elevation: 0), navigationBarTheme: const NavigationBarThemeData(backgroundColor: Color(0xFF0D302A), indicatorColor: Color(0xFF17483E))),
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
  List<SmartVideo> _trendingVideos = [];
  bool _trendingLoading = false;
  String? _trendingError;
  Timer? _trendingRefreshTimer;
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
    ('رياضيات الأستاذ محمد الدوكري', Icons.functions_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _refreshRecommendations();
    _loadTrendingVideos();
    _trendingRefreshTimer = Timer.periodic(
      const Duration(minutes: 30),
      (_) => _loadTrendingVideos(forceRefresh: true),
    );
  }

  Future<void> _refreshRecommendations() async {
    final topics = _categories.map((category) => category.$1).toList()
      ..remove(_lastRecommendationTopic)
      ..shuffle(_recommendationRandom);
    final topic = topics.isEmpty ? 'التعليم والتحفيز الدراسي والنجاح' : topics.first;
    _lastRecommendationTopic = topic;
    await _searchVideos(topic, updateSearchField: false);
  }
  @override
  void dispose() {
    _trendingRefreshTimer?.cancel();
    _speech.stop();
    _searchController.dispose();
    _videoService.dispose();
    super.dispose();
  }

  Future<void> _loadTrendingVideos({bool forceRefresh = false}) async {
    if (_trendingLoading) return;
    if (mounted) setState(() { _trendingLoading = true; _trendingError = null; });
    try {
      final results = await _videoService.fetchTrendingYouTube(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _trendingVideos = results;
        _trendingLoading = false;
        _trendingError = results.isEmpty ? 'لا توجد نتائج رائجة متاحة حالياً.' : null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _trendingLoading = false;
        _trendingError = _trendingVideos.isEmpty ? 'تعذر تحميل الرائج الآن: $error' : null;
      });
    }
  }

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
            if (words.isNotEmpty) _openGoogleSearch(words);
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

  void _openGoogleSearch(String query) {
    final term = query.trim();
    if (term.isEmpty) return;
    _searchController.text = term;
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SearchBrowserPage(initialQuery: term),
    ));
  }


  Future<void> _reportUploadedVideo(SmartVideo video) async {
    final id = int.tryParse(video.submissionId ?? '');
    if (id == null) return;
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('الإبلاغ عن فيديو'),
        content: TextField(
          controller: controller,
          maxLength: 500,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'اكتب سبب البلاغ باختصار',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('إرسال البلاغ'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason == null || reason.length < 3) return;
    try {
      await Supabase.instance.client.rpc('submit_smart_mind_video_report', params: {
        'p_video_id': id,
        'p_reason': reason,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إرسال البلاغ إلى الإدارة.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر إرسال البلاغ حالياً. حاول لاحقاً.')),
        );
      }
    }
  }

  String _expandedSearchTerm(String query) {
    // Keep the search query Arabic; the discovery service adds English
    // fallback searches only when Arabic results are limited.
    return query;
  }

  Future<void> _searchVideos(String query, {bool updateSearchField = true}) async {
    final requestId = ++_searchRequestId;
    final rawTerm = query.trim().isEmpty ? 'التعليم والتحفيز الدراسي والنجاح' : query.trim();
    final term = _expandedSearchTerm(rawTerm);
    if (updateSearchField) _searchController.text = rawTerm;
    setState(() { _loading = true; _error = null; });
    try {
      final results = rawTerm == 'رياضيات الأستاذ محمد الدوكري'
          ? await _videoService.searchFromChannel(
              'رياضيات',
              channelId: 'UCgQXF1GXFkjoB6f5Ms8BGgQ',
            )
          : await _videoService.search(term);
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

  Future<List<SmartVideo>> _loadMoreVideos() async {
    if (_loadingMore || !_videoService.hasMoreYouTube) return const [];
    setState(() => _loadingMore = true);
    try {
      final next = await _videoService.loadMore();
      if (!mounted) return const [];
      final known = _videos.map((video) => video.id).toSet();
      final added = next.where((video) => known.add(video.id)).toList();
      setState(() {
        _videos = [..._videos, ...added];
        _loadingMore = false;
      });
      return added;
    } catch (error) {
      if (!mounted) return const [];
      setState(() {
        _loadingMore = false;
        _error = 'تعذّر تحميل بقية الفيديوهات: $error';
      });
      return const [];
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(
    appBar: _tab == 2 ? null : AppBar(toolbarHeight: 58, title: const Row(children: [Icon(Icons.psychology_alt_rounded, color: gold, size: 26), SizedBox(width: 8), Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text('الذكاء العقلي', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: gold)), Text('اكتشف • تعلّم • ابتكر', style: TextStyle(fontSize: 10, color: Colors.white70))])]), actions: [IconButton(tooltip: 'حسابي', onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AccountScreen())), icon: const Icon(Icons.account_circle_rounded, color: gold, size: 28)), const SizedBox(width: 6)]),
    body: NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis == Axis.vertical &&
            notification.metrics.extentAfter < 600) {
          _loadMoreVideos();
        }
        return false;
      },
      child: IndexedStack(index: _tab, children: [_home(), _discover(), _tab == 2 ? _reels() : const SizedBox.shrink(), PublishScreen(isActive: _tab == 3), SmartMindFeaturesScreen()]),
    ),
    bottomNavigationBar: NavigationBar(selectedIndex: _tab, onDestinationSelected: (v) => setState(() => _tab = v), destinations: const [
      NavigationDestination(icon: Icon(Icons.home_rounded), label: 'الرئيسية'),
      NavigationDestination(icon: Icon(Icons.grid_view_rounded), label: 'اكتشف'),
      NavigationDestination(icon: Icon(Icons.video_library_rounded), label: 'ريلز'),
      NavigationDestination(icon: Icon(Icons.add_circle_outline), label: 'نشر'),
      NavigationDestination(icon: Icon(Icons.bookmark_border), label: 'المحفوظات'),
    ]),
  ));

  Widget _home() => RefreshIndicator(
    onRefresh: () async {
      await Future.wait([
        _refreshRecommendations(),
        _loadTrendingVideos(forceRefresh: true),
      ]);
    },
    child: ListView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 18), children: [
      // Keep the brand artwork and welcome panel at the top of Home,
      // directly below the app bar and above all video sections.
      AspectRatio(
        aspectRatio: 16 / 9,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Image.asset(
            'assets/smart_mind_banner.webp',
            width: double.infinity,
            fit: BoxFit.cover,
          ),
        ),
      ),
      const SizedBox(height: 12),
      _heroBanner(),
      const SizedBox(height: 16),
      _searchBox(),
      const SizedBox(height: 15),
      _trendingSection(),
      const SizedBox(height: 15),
      _videoResults(),
      const SizedBox(height: 15),
      const PublishedVideoFeed(),
      const SizedBox(height: 18),
      _featuresEntry(),
      const SizedBox(height: 16),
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

  Widget _trendingSection() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Expanded(
          child: Text('الرائج الآن', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: navy)),
        ),
        const Text('YouTube • اليمن', style: TextStyle(fontSize: 10, color: Colors.black54)),
        IconButton(
          tooltip: 'تحديث الرائج',
          onPressed: _trendingLoading ? null : () => _loadTrendingVideos(forceRefresh: true),
          icon: Icon(Icons.refresh_rounded, color: _trendingLoading ? Colors.black38 : teal, size: 21),
        ),
      ]),
      if (_trendingLoading && _trendingVideos.isEmpty)
        const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator(color: teal)))
      else if (_trendingVideos.isEmpty)
        Card(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Row(children: [
              const Icon(Icons.trending_up_rounded, color: teal),
              const SizedBox(width: 9),
              Expanded(child: Text(_trendingError ?? 'سيظهر المحتوى الرائج هنا عند توفره.', style: const TextStyle(fontSize: 12))),
            ]),
          ),
        )
      else
        SizedBox(
          height: 188,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _trendingVideos.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final video = _trendingVideos[index];
              return SizedBox(
                width: 218,
                child: Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  child: InkWell(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => VideoPlayerPage(videos: _trendingVideos, initialIndex: index),
                    )),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      AspectRatio(
                        aspectRatio: 16 / 9,
                        child: video.thumbnailUrl == null || video.thumbnailUrl!.isEmpty
                            ? _thumbnailFallback()
                            : Image.network(
                                video.thumbnailUrl!, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => _thumbnailFallback(),
                              ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(9, 7, 9, 5),
                        child: Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w800, color: navy)),
                      ),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
      const SizedBox(height: 7),
      const Row(children: [
        Icon(Icons.info_outline_rounded, size: 13, color: Colors.black45),
        SizedBox(width: 5),
        Expanded(child: Text('Instagram: الربط ينتظر صلاحيات Meta الرسمية.', style: TextStyle(fontSize: 10, color: Colors.black54))),
      ]),
    ]);
  }

  Widget _featuresEntry() => InkWell(
    borderRadius: BorderRadius.circular(18),
    onTap: () => Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const SmartMindFeaturesScreen(),
    )),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0xFF071D1B), Color(0xFF17483E)],
        ),
        border: Border.all(color: const Color(0xFF16A68A), width: 1.1),
        boxShadow: const [BoxShadow(color: Color(0x2235C9C5), blurRadius: 14)],
      ),
      child: const Row(children: [
        Icon(Icons.auto_awesome, color: Color(0xFFD6B66C), size: 27),
        SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('عالم المعرفة الذكي', style: TextStyle(
            color: Color(0xFF16A68A), fontWeight: FontWeight.w900, fontSize: 15)),
          SizedBox(height: 3),
          Text('خريطة العقل • تحدّي اليوم • ما وراء الفيديو • مكتبتي',
            style: TextStyle(color: Colors.white70, fontSize: 10)),
        ])),
        Icon(Icons.chevron_left_rounded, color: Color(0xFF16A68A)),
      ]),
    ),
  );

  Widget _heroBanner() => Container(
    padding: const EdgeInsets.fromLTRB(17, 17, 17, 16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(23),
      gradient: const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xFF071D1B), Color(0xFF075B50), Color(0xFF16A68A)],
      ),
      boxShadow: [
        BoxShadow(color: const Color(0xFF075B50).withValues(alpha: .22),
            blurRadius: 16, offset: const Offset(0, 7)),
      ],
      border: Border.all(color: const Color(0xFF16A68A).withValues(alpha: .65), width: 1.2),
    ),
    child: Stack(
      children: [
        const Positioned(
          left: 0, top: 2,
          child: Icon(Icons.auto_awesome, color: Color(0xFFD6B66C), size: 22),
        ),
        const Positioned(
          left: 8, bottom: 2,
          child: Icon(Icons.rocket_launch_rounded, color: Color(0xFF8BDCCB), size: 34),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('الذكاء العقلي', style: TextStyle(
                        color: Color(0xFFD6B66C), fontSize: 23,
                        fontWeight: FontWeight.w900,
                      )),
                      SizedBox(height: 3),
                      Text('SMART MIND', style: TextStyle(
                        color: Colors.white70, fontSize: 11,
                        fontWeight: FontWeight.w800, letterSpacing: 1.7,
                      )),
                    ],
                  ),
                ),
                Container(
                  width: 66, height: 66,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: .09),
                    border: Border.all(color: const Color(0xFF8BDCCB), width: 1.4),
                  ),
                  child: const Icon(Icons.psychology_alt_rounded,
                    color: Color(0xFFD6B66C), size: 43),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text('شاهد، تعلّم، فكّر، وأبدع',
              style: TextStyle(color: Colors.white, fontSize: 19,
                fontWeight: FontWeight.w900, height: 1.35)),
            const SizedBox(height: 5),
            const Text('نبني العقل.. ونرتقي بالإنسان',
              style: TextStyle(color: Color(0xFFE3EEE8), fontSize: 13,
                fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: () {
                  if (_videos.isNotEmpty) {
                    Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => VideoPlayerPage(videos: _videos, initialIndex: 0, onLoadMore: _loadMoreVideos),
                    ));
                  } else {
                    _refreshRecommendations();
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFD6B66C),
                  foregroundColor: const Color(0xFF071D1B),
                  padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 21),
                label: const Text('ابدأ الاستكشاف',
                  style: TextStyle(fontWeight: FontWeight.w900)),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _categoryCard(int index) {
    final category = _categories[index];
    const backgrounds = <Color>[
      Color(0xFFE6F0E9), Color(0xFFDDEBE3), Color(0xFFEAF2ED),
      Color(0xFFD5EAE2), Color(0xFFE4ECE7), Color(0xFFE1EEE4),
      Color(0xFFE7F0E9), Color(0xFFDDEBE3), Color(0xFFE4ECE7),
    ];
    final background = backgrounds[index % backgrounds.length];
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () { if (index >= 6) setState(() => _tab = 0); _searchVideos(category.$1); },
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

  List<SmartVideo> get _reelsVideos {
    final seen = <String>{};
    return <SmartVideo>[
      ..._trendingVideos,
      ..._videos,
    ].where((video) => seen.add(video.id)).toList(growable: false);
  }

  Widget _reels() {
    final reelsVideos = _reelsVideos;
    if (reelsVideos.isEmpty) {
      return Container(
        color: const Color(0xFF071D1B),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.video_library_rounded, color: Color(0xFF16A68A), size: 54),
            const SizedBox(height: 14),
            const Text('ريلز العقل', style: TextStyle(
              color: Color(0xFF16A68A), fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            const Text('مقاطع معرفية قصيرة في تجربة مشاهدة عمودية.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () async {
                await Future.wait([
                  _refreshRecommendations(),
                  _loadTrendingVideos(forceRefresh: true),
                ]);
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('تحميل المقاطع'),
            ),
          ],
        ),
      );
    }
    return VideoPlayerPage(
      key: ValueKey('reels-${reelsVideos.first.id}'),
      videos: reelsVideos,
      initialIndex: 0,
      onLoadMore: _loadMoreVideos,
      embedded: true,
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

  Widget _searchBox() => TextField(controller: _searchController, textInputAction: TextInputAction.search, onSubmitted: _openGoogleSearch, decoration: InputDecoration(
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
      IconButton(onPressed: () => _openGoogleSearch(_searchController.text), icon: const Icon(Icons.arrow_forward)), 
      IconButton(
        tooltip: 'بحث Google والمتصفح',
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => SearchBrowserPage(initialQuery: _searchController.text.trim()),
        )),
        icon: const Icon(Icons.travel_explore_rounded, color: teal),
      ),
    ]),
    filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
  ));

  Widget _videoResults() {
    if (_loading) return const Padding(padding: EdgeInsets.all(35), child: Center(child: CircularProgressIndicator(color: teal)));
    if (_error != null) return Card(color: Colors.white, child: Padding(padding: const EdgeInsets.all(18), child: Column(children: [
      const Icon(Icons.video_library_outlined, color: teal, size: 34), const SizedBox(height: 9),
      Text(_error!, textAlign: TextAlign.center), const SizedBox(height: 10),
      OutlinedButton(onPressed: () => _searchVideos(_searchController.text), child: const Text('إعادة المحاولة')),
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
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoPlayerPage(videos: _videos, initialIndex: index, onLoadMore: _loadMoreVideos))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  padding: const EdgeInsets.all(6.5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(17),
                    border: Border.all(color: const Color(0xFF16A68A), width: 6.5),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x3325C9C5),
                        blurRadius: 13,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (video.thumbnailUrl != null && video.thumbnailUrl!.isNotEmpty)
                          Image.network(
                            video.thumbnailUrl!,
                            fit: BoxFit.cover,
                            filterQuality: FilterQuality.high,
                            errorBuilder: (_, __, ___) => _thumbnailFallback(),
                          )
                        else
                          _thumbnailFallback(),
                        Center(
                          child: Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color: teal.withValues(alpha: .92),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 34,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(padding: const EdgeInsets.fromLTRB(13, 11, 13, 13), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CircleAvatar(radius: 17, backgroundColor: Color(0xFFE6F0E9), child: Icon(Icons.play_lesson_rounded, color: teal, size: 19)),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: navy)),
                  const SizedBox(height: 5),
                  Text(video.sourceName, style: const TextStyle(fontSize: 11, color: Colors.black54)),
                ])),
                if (video.submissionId != null)
                  IconButton(
                    tooltip: 'الإبلاغ عن الفيديو',
                    onPressed: () => _reportUploadedVideo(video),
                    icon: const Icon(Icons.flag_outlined, color: Colors.deepOrange),
                  )
                else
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
    color: const Color(0xFFDDEBE3),
    child: const Center(child: Icon(Icons.ondemand_video_rounded, color: teal, size: 48)),
  );

}
