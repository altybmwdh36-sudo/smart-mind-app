import 'package:flutter_test/flutter_test.dart';
import 'package:smart_mind_app/main.dart';

void main() {
  testWidgets('SMART MIND requires free registration before showing the home screen',
      (tester) async {
    await tester.pumpWidget(const SmartMindApp());
    await tester.pump();

    expect(find.text('الذكاء العقلي'), findsOneWidget);
    expect(find.text('اسم المستخدم'), findsOneWidget);
    expect(find.text('الاشتراك المجاني والدخول'), findsOneWidget);
    expect(find.text('شاهد، تعلّم، فكّر، وأبدع'), findsNothing);
  });
}
