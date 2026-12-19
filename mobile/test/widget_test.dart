import 'package:flutter_test/flutter_test.dart';
import 'package:gamehub/main.dart';

void main() {
  testWidgets('GameHubApp renders navigation bar with 5 tabs and stats', (WidgetTester tester) async {
    await tester.pumpWidget(const GameHubApp());

    expect(find.text('GameHub'), findsOneWidget);
    expect(find.text('İstatistik'), findsOneWidget);
    expect(find.text('Harita'), findsOneWidget);
    expect(find.text('Sosyal'), findsOneWidget);
    expect(find.text('Gizlilik'), findsOneWidget);

    await tester.tap(find.text('İstatistik'));
    await tester.pumpAndSettle();
    expect(find.text('Oyun İstatistikleri'), findsOneWidget);
    expect(find.text('Toplam Süre'), findsOneWidget);
  });
}
