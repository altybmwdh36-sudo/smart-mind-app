import 'package:flutter_test/flutter_test.dart';
import 'package:smart_mind_app/main.dart';

void main() {
  testWidgets('SMART MIND opens the home screen without a registration gate',
      (tester) async {
    await tester.pumpWidget(const SmartMindApp());
    await tester.pump();

    expect(find.text('الذكاء العقلي'), findsOneWidget);
    expect(find.text('شاهد، تعلّم، فكّر، وأبدع'), findsOneWidget);
    expect(find.text('اسم المستخدم'), findsNothing);
    expect(find.text('الاشتراك المجاني والدخول'), findsNothing);
  });
}
