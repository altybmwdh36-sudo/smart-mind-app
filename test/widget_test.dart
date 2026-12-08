import 'package:flutter_test/flutter_test.dart';
import 'package:smart_mind_app/main.dart';

void main() {
  testWidgets('SMART MIND requires username-only free subscription before home',
      (tester) async {
    await tester.pumpWidget(const SmartMindApp());
    await tester.pump();

    expect(find.text('مرحباً بك في الذكاء العقلي'), findsOneWidget);
    expect(find.text('اسم المشترك'), findsOneWidget);
    expect(find.text('اشتراك مجاني'), findsOneWidget);
    expect(find.text('رقم الهاتف'), findsNothing);
    expect(find.text('كلمة المرور'), findsNothing);
    expect(find.text('رمز التحقق'), findsNothing);
    expect(find.text('الرئيسية'), findsNothing);
  });
}
