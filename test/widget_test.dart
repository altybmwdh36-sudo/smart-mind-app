import 'package:flutter_test/flutter_test.dart';
import 'package:smart_mind_app/main.dart';

void main() {
  testWidgets('SMART MIND home screen renders its Arabic identity',
      (tester) async {
    await tester.pumpWidget(const SmartMindApp());
    expect(find.text('الذكاء العقلي'), findsOneWidget);
    expect(find.text('شاهد، تعلّم، فكّر، وأبدع'), findsOneWidget);
  });
}
