/// Central content gate for SMART MIND search and member submissions.
/// This is a text-only first layer; it does not claim to classify video frames/audio.
class SmartMindContentSafety {
  SmartMindContentSafety._();

  static const warning =
      'عذراً، البحث عن هذا النوع من المحتوى غير مسموح به في الذكاء العقلي. '
      'يرجى اختيار موضوع تعليمي أو معرفي هادف.';

  static const reviewNotice =
      'تم استلام الفيديو ووضعه في قائمة المراجعة. لن يظهر للمستخدمين قبل اعتماده بعد الفحص.';

  static const _blockedTerms = <String>[
    'جنس', 'جنسي', 'جنسية', 'اباح', 'سكس', 'نيك', 'جماع', 'زنا',
    'دعارة', 'عهر', 'لواط', 'سحاق', 'شذوذ جنسي', 'ممارسة جنسية',
    'تعري', 'عري', 'عارية', 'عاري', 'اباحي', 'فاحش', 'خادش للحياء',
    'مثير جنسيا', 'اثارة جنسية', 'شهوة', 'اغراء جنسي',
    'porn', 'pornography', 'pornographic', 'sex', 'sexual', 'sexy',
    'xxx', 'adult', 'erotic', 'nude', 'nudity', 'hentai',
    'onlyfans', 'fetish', 'masturbat', 'orgasm', 'intercourse',
    'prostitut', 'escort', 'strip', 'camgirl', 'webcam sex',
    'blowjob', 'handjob', 'anal sex',
  ];

  static String _normalize(String value) {
    var text = value.toLowerCase()
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي')
        .replaceAll('پ', 'ب')
        .replaceAll('ک', 'ك')
        .replaceAll('ی', 'ي')
        .replaceAll('0', 'o')
        .replaceAll('1', 'i')
        .replaceAll('3', 'e')
        .replaceAll('4', 'a')
        .replaceAll('@', 'a')
        .replaceAll(r'$', 's');
    // Removing separators catches words split by spaces, punctuation or symbols.
    return text.replaceAll(RegExp(r'[^a-z\u0621-\u064A]+'), '');
  }

  static bool containsBlockedText(String value) {
    if (value.trim().isEmpty) return false;
    final normalized = _normalize(value);
    return _blockedTerms.any((term) => normalized.contains(_normalize(term)));
  }

  static bool isBlockedSearch(String query) => containsBlockedText(query);

  static bool isBlockedSubmission({
    required String title,
    required String description,
    required String fileName,
  }) =>
      containsBlockedText('$title $description $fileName');
}
