import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:producao_calcados/screens/manutencao_sync_screen.dart';

void main() {
  testWidgets('reúne os três atalhos de sincronização em uma tela', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: ManutencaoSyncScreen()),
    );

    expect(find.text('Sincronização'), findsOneWidget);
    expect(find.text('Diagnóstico de sincronização'), findsOneWidget);
    expect(find.text('Ver conflitos de sincronização'), findsOneWidget);
    expect(find.text('Limpar registros excluídos'), findsOneWidget);
  });
}
