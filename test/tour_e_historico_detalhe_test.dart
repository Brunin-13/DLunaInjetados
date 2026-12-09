import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:producao_calcados/models/historico.dart';
import 'package:producao_calcados/screens/historico_detalhe_screen.dart';
import 'package:producao_calcados/screens/tour_app_screen.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
  });

  testWidgets('tour avança e volta pelas etapas', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: TourAppScreen()));

    expect(find.text('Etapa 1 de 14'), findsOneWidget);
    expect(find.text('Bem-vindo ao DLuna'), findsOneWidget);

    await tester.tap(find.text('Próximo'));
    await tester.pumpAndSettle();

    expect(find.text('Etapa 2 de 14'), findsOneWidget);
    expect(find.text('Conta e código da fábrica'), findsOneWidget);

    await tester.tap(find.text('Anterior'));
    await tester.pumpAndSettle();

    expect(find.text('Etapa 1 de 14'), findsOneWidget);
  });

  testWidgets('detalhe do histórico compara o valor antigo e o novo', (
    tester,
  ) async {
    final registro = RegistroHistorico(
      id: 'historico-1',
      tipo: 'parametro',
      tabela: 'parametros',
      registroId: 'registro-1',
      campo: 'atualizacao',
      valorAntigo: 'dosagem=10.0, fluxo=20.0',
      valorNovo: 'dosagem=12.0, fluxo=20.0',
      contexto: 'Injetora 01 · Modelo X',
      nomeUsuario: 'Ana',
      dataHora: DateTime(2026, 12, 9, 10, 30),
    );

    await tester.pumpWidget(
      MaterialApp(home: HistoricoDetalheScreen(registro: registro)),
    );

    expect(find.text('Detalhe da alteração'), findsOneWidget);
    expect(find.text('O que mudou'), findsOneWidget);
    expect(find.text('Onde aconteceu'), findsOneWidget);
    expect(find.text('Injetora 01 · Modelo X'), findsOneWidget);
    expect(find.text('Dosagem (g)'), findsOneWidget);
    expect(find.text('Fluxo'), findsOneWidget);
    expect(find.text('10.0'), findsOneWidget);
    expect(find.text('12.0'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Detalhes do registro'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Detalhes do registro'), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);
  });
}
