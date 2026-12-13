import 'package:flutter_test/flutter_test.dart';
import 'package:smart_mind_app/services/content_safety.dart';

void main() {
  group('SMART MIND content safety', () {
    test('blocks prohibited Arabic and English search topics', () {
      expect(SmartMindContentSafety.isBlockedSearch('بحث عن محتوى جنسي'), isTrue);
      expect(SmartMindContentSafety.isBlockedSearch('اباحية'), isTrue);
      expect(SmartMindContentSafety.isBlockedSearch('porn videos'), isTrue);
      expect(SmartMindContentSafety.isBlockedSearch('adult content'), isTrue);
      expect(SmartMindContentSafety.isBlockedSearch('محتوى شهواني'), isTrue);
      expect(SmartMindContentSafety.isBlockedSearch('صور عارية'), isTrue);
      expect(SmartMindContentSafety.isBlockedSearch('erotica'), isTrue);
      expect(SmartMindContentSafety.isBlockedSearch('naked videos'), isTrue);
      expect(SmartMindContentSafety.isBlockedSearch('م ق ا ط ع ج ن س ي ه'), isTrue);
    });

    test('detects separators and common character substitutions', () {
      expect(SmartMindContentSafety.isBlockedSearch('ج ن س'), isTrue);
      expect(SmartMindContentSafety.isBlockedSearch('p.o.r.n'), isTrue);
      expect(SmartMindContentSafety.isBlockedSearch('p0rn'), isTrue);
      expect(SmartMindContentSafety.isBlockedSearch('s3x'), isTrue);
      expect(SmartMindContentSafety.isBlockedSearch('j.n.s'), isTrue);
    });

    test('blocks requested sensitive spellings, sites, and story topics', () {
      for (final query in [
        'six', 'sx', 'xnxx', 'x n x x', 'xvideos', 'pornhub',
        'قصص جنسية', 'روايات اباحية', 'مواضيع جنسية',
        'الكس', 'كس', 's e x', 's*x',
      ]) {
        expect(SmartMindContentSafety.isBlockedSearch(query), isTrue,
            reason: 'Expected blocked search: $query');
      }
    });

    test('does not block ordinary educational queries', () {
      expect(SmartMindContentSafety.isBlockedSearch('تعليم العلوم والرياضيات'), isFalse);
      expect(SmartMindContentSafety.isBlockedSearch('شرح درس الفيزياء'), isFalse);
      expect(SmartMindContentSafety.isBlockedSearch('space science'), isFalse);
    });

    test('does not block harmless words containing short blocked fragments', () {
      expect(SmartMindContentSafety.isBlockedSearch('analysis of scientific data'), isFalse);
      expect(SmartMindContentSafety.isBlockedSearch('analytical geometry'), isFalse);
      expect(SmartMindContentSafety.isBlockedSearch('cockpit design'), isFalse);
    });

    test('blocks submission metadata and filenames', () {
      expect(SmartMindContentSafety.isBlockedSubmission(
        title: 'فيديو تعليمي',
        description: 'وصف عادي',
        fileName: 'adult_clip.mp4',
      ), isTrue);
      expect(SmartMindContentSafety.isBlockedSubmission(
        title: 'شرح الرياضيات',
        description: 'درس للطلاب',
        fileName: 'lesson.mp4',
      ), isFalse);
    });
  });
}
