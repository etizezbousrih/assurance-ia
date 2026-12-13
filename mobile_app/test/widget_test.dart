import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/main.dart';

void main() {
  testWidgets('AssuranceIaApp builds cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(const AssuranceIaApp());
    expect(find.byType(AssuranceIaApp), findsOneWidget);
  });
}