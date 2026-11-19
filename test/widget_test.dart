import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meepleeye/main.dart';

void main() {
  testWidgets('Teste basico de renderizacao da tela inicial MeepleEye', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: AplicativoMeepleEye(),
      ),
    );

    expect(find.text('MeepleEye'), findsOneWidget);
    expect(find.text('Reinos de Dominó'), findsOneWidget);
  });
}
