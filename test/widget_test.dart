import 'package:flutter_test/flutter_test.dart';
import 'package:smart_mind_app/main.dart';

void main() {
  testWidgets('SMART MIND opens the public home without phone registration',
      (tester) async {
    await tester.pumpWidget(const SmartMindApp());
    await tester.pump();

    expect(find.text('الذكاء العقلي'), findsWidgets);
    expect(find.text('ابدأ الاستكشاف'), findsOneWidget);
    expect(find.text('الرئيسية'), findsOneWidget);
    expect(find.text('اكتشف'), findsOneWidget);
    expect(find.text('نشر'), findsOneWidget);
    expect(find.text('اسم المشترك'), findsNothing);
    expect(find.text('رقم الهاتف'), findsNothing);
    expect(find.text('اشتراك مجاني'), findsNothing);
  });
}
