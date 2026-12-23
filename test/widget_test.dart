import 'package:flutter_test/flutter_test.dart';
import 'package:salman/main.dart';

void main() {
  testWidgets('Salman app renders initial letter screen', (WidgetTester tester) async {
    await tester.pumpWidget(const SalmanApp());
    expect(find.text('Salman'), findsOneWidget);
    expect(find.textContaining('Alef'), findsOneWidget);
  });
}
