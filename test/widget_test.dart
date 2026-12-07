import 'package:flutter_test/flutter_test.dart';
import 'package:smart_mind_app/main.dart';

void main() {
  testWidgets('SMART MIND offers permanent account sign-in before home',
      (tester) async {
    await tester.pumpWidget(const SmartMindApp());
    await tester.pump();

    expect(find.text('الذكاء العقلي'), findsOneWidget);
    expect(find.text('الاسم الثلاثي الحقيقي'), findsOneWidget);
    expect(find.text('المتابعة باستخدام حساب Google'), findsOneWidget);
    expect(find.text('المتابعة باستخدام Facebook'), findsOneWidget);
    expect(find.text('الدخول ببريد إلكتروني آخر'), findsOneWidget);
    expect(find.text('شاهد، تعلّم، فكّر، وأبدع'), findsNothing);
  });
}
