import 'package:http/http.dart' as http;

/// Daily Arabic and Islamic trends from Arab countries only.
class TrendTopic {
  const TrendTopic({required this.title, required this.region});
  final String title;
  final String region;
}

class TrendService {
  TrendService({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  /// Arab countries and territories. No non-Arab/global feeds are queried.
  static const Map<String, String> _regions = {
    'YE': 'اليمن',
    'SA': 'السعودية',
    'EG': 'مصر',
    'AE': 'الإمارات',
    'KW': 'الكويت',
    'QA': 'قطر',
    'BH': 'البحرين',
    'OM': 'عُمان',
    'JO': 'الأردن',
    'IQ': 'العراق',
    'LB': 'لبنان',
    'SY': 'سوريا',
    'PS': 'فلسطين',
    'MA': 'المغرب',
    'DZ': 'الجزائر',
    'TN': 'تونس',
    'LY': 'ليبيا',
    'SD': 'السودان',
    'MR': 'موريتانيا',
    'SO': 'الصومال',
    'DJ': 'جيبوتي',
    'KM': 'جزر القمر',
  };

  /// Islamic-only Arabic keywords. A trending headline must contain
  /// at least one of these terms and Arabic script to be displayed.
  static const List<String> _islamicTerms = [
    'القرآن', 'قران', 'سورة', 'سور', 'آية', 'ايات', 'تلاوة',
    'تفسير', 'تجويد', 'حديث', 'السنة النبوية', 'السيرة النبوية',
    'النبي', 'الرسول', 'محمد صلى الله عليه وسلم', 'الصحابة',
    'الصحابي', 'الصحابيات', 'الأنبياء', 'الانبياء', 'الإسلام',
    'الاسلام', 'مسلم', 'المسلمين', 'الدعاء', 'الأذكار', 'الاذكار',
    'الصلاة', 'صلاة', 'الفجر', 'الجمعة', 'الجمعة', 'قيام الليل',
    'رمضان', 'الصيام', 'صيام', 'الإفطار', 'الافطار', 'السحور',
    'العيد', 'عيد الفطر', 'عيد الأضحى', 'عيد الاضحى',
    'الحج', 'الحجاج', 'مكة', 'المدينة المنورة', 'الكعبة',
    'العمرة', 'المسجد الحرام', 'المسجد النبوي', 'الأقصى',
    'الاقصى', 'زكاة', 'الزكاة', 'الصدقة', 'الصدقات',
    'فقه', 'فتوى', 'فتاوى', 'عالم', 'علماء', 'شيخ',
    'حلال', 'حرام', 'التوبة', 'الاستغفار', 'الجنة',
    'النار', 'القيامة', 'الإسراء والمعراج', 'الاسراء والمعراج',
    'غزوة', 'بدر', 'أحد', 'احد', 'خالد بن الوليد',
    'أبو بكر', 'عمر بن الخطاب', 'عثمان بن عفان', 'علي بن أبي طالب',
    'خديجة', 'عائشة', 'فاطمة الزهراء',
  ];

  Future<List<TrendTopic>> fetchDailyTrends() async {
    final groups = await Future.wait(
      _regions.entries.map((entry) => _fetchRegion(entry.key, entry.value)),
    );
    final seen = <String>{};
    final topics = <TrendTopic>[];
    for (final group in groups) {
      for (final topic in group) {
        final key = topic.title.toLowerCase();
        if (_isArabicIslamicTrend(topic.title) && seen.add(key)) {
          topics.add(topic);
        }
      }
    }
    return List.unmodifiable(topics.take(40));
  }

  Future<List<TrendTopic>> _fetchRegion(String code, String region) async {
    try {
      final uri = Uri.https('trends.google.com', '/trending/rss', {'geo': code});
      final response = await _client.get(uri, headers: {
        'User-Agent': 'SMART-MIND Arabic Islamic trends',
        'Accept': 'application/rss+xml, application/xml, text/xml',
      }).timeout(const Duration(seconds: 9));
      if (response.statusCode != 200) return const [];
      final xml = response.body;
      final items = RegExp(r'<item(?:\s[^>]*)?>(.*?)</item>', dotAll: true)
          .allMatches(xml);
      final result = <TrendTopic>[];
      for (final item in items) {
        final block = item.group(1) ?? '';
        final match = RegExp(r'<title(?:\s[^>]*)?>(.*?)</title>', dotAll: true)
            .firstMatch(block);
        if (match == null) continue;
        var title = (match.group(1) ?? '').trim();
        title = title.replaceAll(RegExp(r'<!\[CDATA\[|\]\]>'), '');
        title = title
            .replaceAll('&amp;', '&')
            .replaceAll('&quot;', '"')
            .replaceAll('&#39;', "'")
            .replaceAll('&lt;', '<')
            .replaceAll('&gt;', '>')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        if (title.isNotEmpty) result.add(TrendTopic(title: title, region: region));
        if (result.length >= 12) break;
      }
      return result;
    } catch (_) {
      return const [];
    }
  }

  bool _isArabicIslamicTrend(String title) {
    final hasArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(title);
    if (!hasArabic) return false;
    final normalized = title.toLowerCase();
    return _islamicTerms.any((term) => normalized.contains(term.toLowerCase()));
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
