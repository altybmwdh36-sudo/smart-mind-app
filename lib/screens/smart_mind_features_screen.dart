import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'search_browser_page.dart';

const _navy = Color(0xFF071525);
const _panel = Color(0xFF10283A);
const _teal = Color(0xFF00D9D0);
const _glow = Color(0xFF65F5E8);
const _gold = Color(0xFFD6B76C);

class SmartMindFeatures {
  static const _libraryKey = 'smart_mind_knowledge_library_v1';
  static const _challengeHistoryKey = 'smart_mind_daily_challenge_history_v1';

  static Future<List<Map<String, dynamic>>> loadLibrary() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_libraryKey);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<List<Map<String, dynamic>>> loadChallengeHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_challengeHistoryKey);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((entry) => Map<String, dynamic>.from(entry as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> recordChallenge({
    required String date,
    required String question,
    required bool correct,
  }) async {
    final history = await loadChallengeHistory();
    history.removeWhere((entry) => entry['date'] == date);
    history.insert(0, {
      'date': date,
      'question': question,
      'correct': correct,
      'answered_at': DateTime.now().toIso8601String(),
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_challengeHistoryKey, jsonEncode(history));
  }

  static Future<bool> saveVideo({
    required String id,
    required String title,
    required String url,
    String description = '',
    String thumbnail = '',
  }) async {
    final items = await loadLibrary();
    if (items.any((item) => item['id'] == id)) return false;
    items.insert(0, {
      'id': id, 'title': title, 'url': url,
      'description': description, 'thumbnail': thumbnail, 'category': 'أتعلمها',
      'saved_at': DateTime.now().toIso8601String(),
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_libraryKey, jsonEncode(items));
    return true;
  }

  static Future<void> updateVideoCategory(String id, String category) async {
    final items = await loadLibrary();
    for (final item in items) {
      if (item['id'] == id) item['category'] = category;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_libraryKey, jsonEncode(items));
  }

  static Future<void> removeVideo(String id) async {
    final items = await loadLibrary();
    items.removeWhere((item) => item['id'] == id);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_libraryKey, jsonEncode(items));
  }

  static Future<void> showBeyondVideo(BuildContext context, {
    required String title,
    required String description,
  }) async {
    final clean = description.trim();
    final summary = clean.isEmpty
        ? 'شاهد الفيديو بتركيز، ثم دوّن الفكرة الأساسية التي خرجت بها. أضف إلى معرفتك سؤالاً تريد البحث عن إجابته.'
        : clean;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(children: [
                  Icon(Icons.auto_awesome, color: _gold, size: 25),
                  SizedBox(width: 9),
                  Text('ما وراء الفيديو', style: TextStyle(
                    color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                ]),
                const SizedBox(height: 16),
                Text(title, style: const TextStyle(
                  color: _glow, fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                _infoBlock('الخلاصة', summary),
                const SizedBox(height: 10),
                _infoBlock('فكّر بعمق', 'ما الفكرة الأهم في هذا الفيديو؟ وكيف يمكنك تطبيقها أو التحقق منها؟'),
                const SizedBox(height: 10),
                _infoBlock('خطوة معرفية', 'اكتب مصطلحاً أو سؤالاً جديداً ظهر لك أثناء المشاهدة، وابحث عنه في مصدر موثوق.'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _infoBlock(String title, String body) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _navy, borderRadius: BorderRadius.circular(15),
      border: Border.all(color: _teal.withValues(alpha: .35)),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(color: _gold, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(body, style: const TextStyle(color: Colors.white, height: 1.5)),
    ]),
  );
}

class SmartMindFeaturesScreen extends StatefulWidget {
  const SmartMindFeaturesScreen({super.key});
  @override
  State<SmartMindFeaturesScreen> createState() => _SmartMindFeaturesScreenState();
}

class _SmartMindFeaturesScreenState extends State<SmartMindFeaturesScreen> {
  List<Map<String, dynamic>> _saved = [];
  List<Map<String, dynamic>> _challengeHistory = [];
  bool _loading = true;
  int? _selectedAnswer;
  bool _answered = false;

  static const _questions = [
    ('ما الغاز الذي تمتصه النباتات خلال عملية البناء الضوئي؟', ['الأكسجين', 'ثاني أكسيد الكربون', 'النيتروجين'], 1, 'تستخدم النباتات ثاني أكسيد الكربون والماء لصنع غذائها بوجود الضوء.'),
    ('كم عدد أضلاع الشكل السداسي؟', ['خمسة', 'ستة', 'ثمانية'], 1, 'الشكل السداسي له ستة أضلاع وست زوايا.'),
    ('ما أكبر كواكب المجموعة الشمسية؟', ['الأرض', 'المريخ', 'المشتري'], 2, 'المشتري هو أكبر كواكب المجموعة الشمسية.'),
    ('ما اسم العملية التي تصنع بها النباتات غذاءها؟', ['التبخر', 'البناء الضوئي', 'التكاثف'], 1, 'البناء الضوئي يحوّل الطاقة الضوئية إلى طاقة كيميائية مخزنة في الغذاء.'),
    ('ما وحدة قياس شدة التيار الكهربائي؟', ['الأمبير', 'الفولت', 'الواط'], 0, 'الأمبير هو وحدة قياس شدة التيار الكهربائي.'),
    ('ما المحيط الذي يفصل بين أفريقيا وأستراليا؟', ['الأطلسي', 'الهندي', 'المتجمد الشمالي'], 1, 'يقع المحيط الهندي بين أفريقيا وآسيا وأستراليا.'),
    ('ما ناتج 12 × 8؟', ['86', '94', '96'], 2, '12 × 8 = 96.'),
  ];

  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final results = await Future.wait([
      SmartMindFeatures.loadLibrary(),
      SmartMindFeatures.loadChallengeHistory(),
    ]);
    if (mounted) setState(() {
      _saved = results[0] as List<Map<String, dynamic>>;
      _challengeHistory = results[1] as List<Map<String, dynamic>>;
      _loading = false;
    });
  }

  int get _questionIndex => DateTime.now().difference(DateTime(2026, 1, 1)).inDays.abs() % _questions.length;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: _navy,
      appBar: AppBar(
        backgroundColor: _navy, foregroundColor: Colors.white,
        title: const Text('مركز الذكاء العقلي', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _featureCard(Icons.hub_rounded, 'خريطة العقل الحيّة',
            'استكشف الروابط بين العلوم والمعرفة والمهارات.', _gold, _mindMap),
          _featureCard(Icons.emoji_events_rounded, 'تحدّي العقل اليومي',
            'سؤال جديد كل يوم مع تفسير الإجابة وسجل إنجازاتك. رصيدك: ${_challengeHistory.where((entry) => entry['correct'] == true).length} نقطة.', _glow, _dailyChallenge),
          _featureCard(Icons.auto_awesome_rounded, 'نافذة ما وراء الفيديو',
            'افتحها من مشغل الفيديو لاكتشاف الخلاصة وأسئلة التفكير.', _teal, () {
              SmartMindFeatures.showBeyondVideo(context,
                title: 'رحلتك المعرفية تبدأ من هنا',
                description: 'حوّل المشاهدة إلى فهم، واربط الأفكار الجديدة بما تعرفه مسبقاً.');
            }),
          _featureCard(Icons.auto_stories_rounded, 'مكتبة المعرفة الذكية',
            'اجمع الفيديوهات التي تريد تعلمها أو مراجعتها أو العودة إليها.', _gold, _openLibrary),
          const SizedBox(height: 12),
          const Text('كل ميزة مساحة جديدة للتعلّم، دون إلغاء أي تبويب أساسي.', textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54, fontSize: 12)),
        ],
      ),
    ),
  );

  Widget _featureCard(IconData icon, String title, String subtitle, Color accent, VoidCallback onTap) =>
    Card(
      color: _panel, margin: const EdgeInsets.only(bottom: 13),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(19),
        side: BorderSide(color: accent.withValues(alpha: .5))),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 17, vertical: 12),
        leading: Container(width: 49, height: 49,
          decoration: BoxDecoration(color: accent.withValues(alpha: .13), shape: BoxShape.circle),
          child: Icon(icon, color: accent, size: 27)),
        title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
        subtitle: Padding(padding: const EdgeInsets.only(top: 5),
          child: Text(subtitle, style: const TextStyle(color: Colors.white70, height: 1.35))),
        trailing: const Icon(Icons.chevron_left, color: _glow),
        onTap: onTap,
      ),
    );

  void _mindMap() {
    const nodes = [
      ('العلوم', Icons.science_rounded, ['الفيزياء', 'الكيمياء', 'الأحياء', 'الفضاء']),
      ('المهارات', Icons.psychology_rounded, ['التفكير النقدي', 'التواصل', 'حل المشكلات']),
      ('القيم', Icons.favorite_rounded, ['الأخلاق', 'التربية', 'المسؤولية']),
      ('المعرفة', Icons.menu_book_rounded, ['التاريخ', 'اللغة', 'الثقافة']),
      ('الحياة', Icons.explore_rounded, ['القيادة', 'التخطيط', 'إدارة الوقت']),
    ];
    showModalBottomSheet<void>(
      context: context, isScrollControlled: true, backgroundColor: _panel,
      builder: (context) => Directionality(textDirection: TextDirection.rtl,
        child: SafeArea(child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('خريطة العقل الحيّة', style: TextStyle(color: _glow, fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            const Text('اختر مجالاً لتتفرع أمامك مسارات المعرفة المرتبطة به.',
              style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 14),
            ...nodes.map((node) => ExpansionTile(
              leading: Icon(node.$2, color: _gold),
              title: Text(node.$1, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              iconColor: _glow, collapsedIconColor: _glow,
              children: node.$3.map((item) => ListTile(
                dense: true, leading: const Icon(Icons.circle, size: 7, color: _teal),
                title: Text(item, style: const TextStyle(color: Colors.white70)),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => SearchBrowserPage(initialQuery: item),
                )),
              )).toList(),
            )),
          ]),
        )),
      ),
    );
  }

  void _dailyChallenge() {
    final q = _questions[_questionIndex];
    setState(() { _selectedAnswer = null; _answered = false; });
    showModalBottomSheet<void>(
      context: context, isScrollControlled: true, backgroundColor: _panel,
      builder: (sheetContext) => StatefulBuilder(builder: (context, refresh) =>
        Directionality(textDirection: TextDirection.rtl,
          child: SafeArea(child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('🏆 تحدّي العقل اليومي', style: TextStyle(color: _gold, fontSize: 20, fontWeight: FontWeight.w900)),
                const SizedBox(height: 16),
                Text(q.$1, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                ...List.generate(q.$2.length, (i) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _glow,
                      side: BorderSide(color: _answered && i == q.$3 ? Colors.greenAccent : _teal.withValues(alpha: .5)),
                    ),
                    onPressed: _answered ? null : () async {
                      final isCorrect = i == q.$3;
                      refresh(() { _selectedAnswer = i; _answered = true; });
                      await SmartMindFeatures.recordChallenge(
                        date: DateTime.now().toIso8601String().substring(0, 10),
                        question: q.$1,
                        correct: isCorrect,
                      );
                      await _load();
                    },
                    child: Text(q.$2[i]),
                  ),
                )),
                if (_answered) ...[
                  Text(_selectedAnswer == q.$3 ? 'إجابة صحيحة! أحسنت.' : 'ليست الإجابة الصحيحة، حاول الاستفادة من التفسير.',
                    style: TextStyle(color: _selectedAnswer == q.$3 ? Colors.greenAccent : _gold, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 7),
                  Text(q.$4, style: const TextStyle(color: Colors.white70, height: 1.5)),
                ],
              ],
            ),
          )),
        ),
      ),
    );
  }

  Future<void> _openLibrary() async {
    await _load();
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context, isScrollControlled: true, backgroundColor: _panel,
      builder: (context) => Directionality(textDirection: TextDirection.rtl,
        child: SafeArea(child: SizedBox(
          height: MediaQuery.of(context).size.height * .72,
          child: _loading ? const Center(child: CircularProgressIndicator(color: _teal))
            : _saved.isEmpty
              ? const Center(child: Text('مكتبتك فارغة حالياً. احفظ فيديو من المشغل ليظهر هنا.',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Text('مكتبة المعرفة الذكية', style: TextStyle(color: _glow, fontSize: 19, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 10),
                  ..._saved.map((item) => Card(
                    color: _navy,
                    child: ListTile(
                      title: Text((item['title'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      subtitle: Text((item['category'] ?? 'أتعلمها').toString(),
                        style: const TextStyle(color: _glow)),
                      trailing: PopupMenuButton<String>(
                        color: _navy,
                        icon: const Icon(Icons.more_vert, color: _gold),
                        onSelected: (category) async {
                          if (category == '__delete__') {
                            await SmartMindFeatures.removeVideo(item['id'].toString());
                          } else {
                            await SmartMindFeatures.updateVideoCategory(item['id'].toString(), category);
                          }
                          await _load();
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'أتعلمها', child: Text('أتعلمها', style: TextStyle(color: Colors.white))),
                          PopupMenuItem(value: 'أراجعها', child: Text('أراجعها', style: TextStyle(color: Colors.white))),
                          PopupMenuItem(value: 'أعود إليها لاحقًا', child: Text('أعود إليها لاحقًا', style: TextStyle(color: Colors.white))),
                          PopupMenuDivider(),
                          PopupMenuItem(value: '__delete__', child: Text('حذف من المكتبة', style: TextStyle(color: _gold))),
                        ],
                      ),
                    ),
                  )),
                ]),
        )),
      ),
    );
  }
}
