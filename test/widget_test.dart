import 'package:flutter_test/flutter_test.dart';
import 'package:smart_mind_app/main.dart';

void main() {
  testWidgets('SMART MIND shows free no-OTP registration before home',
      (tester) async {
    await tester.pumpWidget(const SmartMindApp());
    await tester.pump();

    expect(find.text('الذكاء العقلي'), findsOneWidget);
    expect(find.text('اسم المشترك'), findsOneWidget);
    expect(find.text('رقم الهاتف'), findsOneWidget);
    expect(find.text('اشتراك مجاني'), findsOneWidget);
    expect(find.text('لا يوجد رمز تحقق أو بريد إلكتروني أو كلمة مرور.'),
        findsOneWidget);
    expect(find.text('المتابعة باستخدام حساب Google'), findsNothing);
    expect(find.text('الدخول ببريد إلكتروني آخر'), findsNothing);
  });
}
