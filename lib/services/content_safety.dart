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
    // Arabic: explicit sexual, pornographic, suggestive and solicitation terms.
    'جنس', 'جنسي', 'جنسية', 'اباح', 'سكس', 'سيكس', 'نيك', 'ناك', 'جماع',
    'مجامعة', 'زنا', 'زاني', 'دعارة', 'عهر', 'فجور', 'لواط', 'سحاق',
    'شذوذ جنسي', 'ممارسة جنسية', 'تعري', 'عري', 'عارية', 'عاري',
    'اباحي', 'اباحية', 'فاحش', 'خادش للحياء', 'مثير جنسيا',
    'اثارة جنسية', 'شهوة', 'شهواني', 'شهوانية', 'اغراء جنسي',
    'اغراء', 'مواعدة جنسية', 'علاقات جنسية', 'علاقة حميمية',
    'محتوى للكبار', 'للكبار فقط', 'مشاهد ساخنة', 'افلام ساخنة',
    'افلام للكبار', 'صور عارية', 'جسد عاري', 'جسد عاري',
    'تحرش جنسي', 'استغلال جنسي', 'استمناء', 'عادة سرية',
    'قذف جنسي', 'نشوة جنسية', 'مواد جنسية', 'محتوى جنسي',
    'مقاطع جنسية', 'فيديو جنسي', 'فيديوهات جنسية',
    // English stems and common euphemisms.
    'porn', 'porno', 'pornography', 'pornographic', 'sex', 'sexual',
    'sexuality', 'sexy', 'xxx', 'adult', 'erotic', 'erotica',
    'nude', 'nudity', 'naked', 'topless', 'hentai', 'ecchi',
    'onlyfans', 'fetish', 'kink', 'bdsm', 'masturbat', 'orgasm',
    'intercourse', 'prostitut', 'escort', 'strip', 'camgirl',
    'camboy', 'webcamsex', 'blowjob', 'handjob', 'anal', 'brothel',
    'seduction', 'sensual', 'lewd', 'nsfw', 'rule34', 'xxxvideos',
    'sexchat', 'sexvideo', 'sexvideos', 'adultvideo', 'adultvideos',
    'adultfilm', 'adultfilms', 'milf', 'pussy', 'dick', 'cock',
    'penis', 'vagina', 'boobs', 'tits', 'genital', 'genitals',
    'rape fantasy', 'incest', 'sugar daddy', 'sugar baby',
    // Common Arabizi spellings.
    'jns', 'jnsia', 'abahy', 'abahi', 'ksks', 'seks',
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
        .replaceAll('ۀ', 'ه')
        .replaceAll('ة', 'ه')
        .replaceAll('ؤ', 'و')
        .replaceAll('٠', '0')
        .replaceAll('١', '1')
        .replaceAll('٢', '2')
        .replaceAll('٣', '3')
        .replaceAll('٤', '4')
        .replaceAll('٥', '5')
        .replaceAll('٦', '6')
        .replaceAll('٧', '7')
        .replaceAll('٨', '8')
        .replaceAll('٩', '9')
        .replaceAll('0', 'o')
        .replaceAll('1', 'i')
        .replaceAll('3', 'e')
        .replaceAll('5', 's')
        .replaceAll('7', 't')
        .replaceAll('8', 'b')
        .replaceAll('9', 'g')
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
