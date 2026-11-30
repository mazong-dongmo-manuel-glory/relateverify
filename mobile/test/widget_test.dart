import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/main.dart';

void main() {
  testWidgets('Smoke test RelateVerifyApp initialization', (WidgetTester tester) async {
    await tester.pumpWidget(const RelateVerifyApp());
    expect(find.text('Base SlaveVoyages'), findsOneWidget);
  });
}
