import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salman/config/about_info.dart';
import 'package:salman/main.dart';

void main() {
  testWidgets('Salman app renders initial letter screen', (WidgetTester tester) async {
    await tester.pumpWidget(const SalmanApp());
    expect(find.text('Salman'), findsOneWidget);
    expect(find.textContaining('Alef'), findsOneWidget);
  });

  testWidgets('About screen opens from app bar and shows author info', (WidgetTester tester) async {
    await tester.pumpWidget(const SalmanApp());
    await tester.tap(find.byIcon(Icons.info_outline_rounded));
    await tester.pumpAndSettle();

    expect(find.text('About'), findsOneWidget);
    expect(find.text(AboutInfo.authorName), findsOneWidget);
    expect(find.text('Version ${AboutInfo.appVersion}'), findsOneWidget);
  });
}
