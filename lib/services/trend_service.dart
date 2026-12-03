import 'package:http/http.dart' as http;

/// Daily Google Trends RSS across a broad set of world and Arab regions.
/// Only topics matching student-friendly learning categories are surfaced.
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

  static const Map<String, String> _regions = {
    'US': 'العالم - أمريكا',
    'GB': 'العالم - بريطانيا',
    'IN': 'العالم - الهند',
    'CA': 'العالم - كندا',
    'AU': 'العالم - أستراليا',
    'FR': 'العالم - فرنسا',
    'DE': 'العالم - ألمانيا',
    'JP': 'العالم - اليابان',
    'BR': 'العالم - البرازيل',
    'MX': 'العالم - المكسيك',
    'ZA': 'العالم - جنوب أفريقيا',
    'NG': 'العالم - نيجيريا',
    'KR': 'العالم - كوريا الجنوبية',
    'PK': 'العالم - باكستان',
    'ID': 'العالم - إندونيسيا',
    'TR': 'العالم - تركيا',
    'ES': 'العالم - إسبانيا',
    'EG': 'مصر',
    'SA': 'السعودية',
    'YE': 'اليمن',
    'AE': 'الإمارات',
    'MA': 'المغرب',
    'IQ': 'العراق',
    'JO': 'الأردن',
    'DZ': 'الجزائر',
    'TN': 'تونس',
  };

  static const List<String> _learningTerms = [
    'education', 'school', 'study', 'student', 'learning', 'science',
    'math', 'physics', 'chemistry', 'biology', 'space', 'NASA',
    'technology', 'artificial intelligence', 'robot', 'invention',
    'engineering', 'medicine', 'health', 'environment', 'nature',
    'university', 'exam', 'teacher', 'book', 'reading', 'career',
    'رياض', 'علوم', 'تعليم', 'دراسة', 'طلاب', 'مدرسة', 'جامعة',
    'فضاء', 'ناسا', 'تقنية', 'ذكاء اصطناعي', 'اختراع', 'هندسة',
    'طب', 'صحة', 'بيئة', 'طبيعة', 'كتاب', 'قراءة', 'نجاح',
    'تعلم', 'معرفة', 'ابتكار',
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
        if (_isLearningRelated(topic.title) && seen.add(key)) {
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
        'User-Agent': 'SMART-MIND educational app',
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

  bool _isLearningRelated(String title) {
    final value = title.toLowerCase();
    return _learningTerms.any((term) => value.contains(term.toLowerCase()));
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
