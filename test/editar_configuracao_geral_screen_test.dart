import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/models/configuracao_geral.dart';
import 'package:producao_calcados/screens/editar_configuracao_geral_screen.dart';

void main() {
  testWidgets('cria uma nova ficha com os parâmetros padrão em branco', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: EditarConfiguracaoGeralScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nova configuração'), findsOneWidget);
    expect(find.text('Modelo ou ficha'), findsOneWidget);
    expect(find.text('Resfriamento'), findsOneWidget);
    expect(find.text('Temperatura Bico'), findsOneWidget);
    expect(find.text('Zona 1'), findsOneWidget);
    expect(find.text('Zona 2'), findsOneWidget);
    expect(find.text('Zona 3'), findsOneWidget);

    final campos = tester
        .widgetList<TextFormField>(find.byType(TextFormField))
        .toList();
    // Modelo + 5 parâmetros (nome e valor).
    expect(campos.length, 11);
    expect((campos.first.controller?.text ?? ''), isEmpty);
    for (var indice = 2; indice < campos.length; indice += 2) {
      expect(campos[indice].controller?.text ?? '', isEmpty);
    }
  });

  testWidgets('carrega os valores de uma ficha existente', (tester) async {
    final agora = DateTime(2026, 12, 1);
    final configuracao = ConfiguracaoGeral(
      id: 'ficha-6607',
      campos: const [
        CampoConfiguracaoGeral(nome: 'Modelo', texto: '6607'),
        CampoConfiguracaoGeral(nome: 'resfriamento', texto: '8'),
        CampoConfiguracaoGeral(nome: 'Temperatura do bico', texto: '55 °C'),
        CampoConfiguracaoGeral(nome: 'Zona 1', texto: '170°'),
        CampoConfiguracaoGeral(nome: 'Zona 2', texto: '172°'),
        CampoConfiguracaoGeral(nome: 'Pressão', texto: '99'),
      ],
      criadoEm: agora,
      atualizadoEm: agora,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: EditarConfiguracaoGeralScreen(configuracao: configuracao),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Editar configuração'), findsOneWidget);
    expect(find.text('6607'), findsOneWidget);
    expect(find.text('55'), findsOneWidget);
    expect(find.text('170'), findsOneWidget);
    expect(find.text('172'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Pressão'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('99'), findsOneWidget);
  });

  testWidgets('permite adicionar quantos parâmetros quiser', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: EditarConfiguracaoGeralScreen()),
    );
    await tester.pumpAndSettle();

    final antes = tester
        .widgetList<TextFormField>(find.byType(TextFormField))
        .length;

    await tester.tap(find.text('Adicionar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Adicionar'));
    await tester.pumpAndSettle();

    expect(
      tester.widgetList<TextFormField>(find.byType(TextFormField)).length,
      antes + 4,
    );
  });

  testWidgets('não estoura o layout em tela de celular', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: EditarConfiguracaoGeralScreen()),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Zona 3'), findsOneWidget);
  });
}
