import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:producao_calcados/screens/central_atualizacoes_screen.dart';

void main() {
  testWidgets('reúne instalação e notas de atualização em uma tela', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: CentralAtualizacoesScreen()),
    );

    expect(find.text('Atualizações'), findsOneWidget);
    expect(find.text('Atualizações do aplicativo'), findsOneWidget);
    expect(find.text('Notas de atualização'), findsOneWidget);
  });
}
