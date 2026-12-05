import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:producao_calcados/models/observacao.dart';
import 'package:producao_calcados/screens/login_screen.dart';
import 'package:producao_calcados/screens/observacoes_screen.dart';
import 'package:producao_calcados/services/db_service.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory documentosTemporarios;
  late Database database;
  late String observacaoId;

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    documentosTemporarios = await Directory.systemTemp.createTemp(
      'widget-fluxos-test-',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          if (call.method == 'getApplicationDocumentsDirectory') {
            return documentosTemporarios.path;
          }
          return null;
        });

    await DbService.instance.init();
    database = await DbService.instance.database;
    observacaoId = await DbService.instance.inserirObservacao(
      Observacao(
        texto: 'Conferir bico da matriz',
        tag: 'Qualidade',
        nomeUsuario: 'Ana',
      ),
    );
  });

  tearDownAll(() async {
    await database.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    await documentosTemporarios.delete(recursive: true);
  });

  setUp(() async {
    await database.update(
      'observacoes',
      {
        'texto': 'Conferir bico da matriz',
        'votos_positivos': 0,
        'votos_negativos': 0,
        'votos_usuarios': '{}',
        'comentarios': '[]',
      },
      where: 'id = ?',
      whereArgs: [observacaoId],
    );
  });

  /// Avança os relógios falso (timers do sqflite) e real (isolate do FFI),
  /// desenhando um quadro a cada passo.
  Future<void> assentar(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pump();
  }

  /// Espera um widget aparecer, bombeando os relógios até o limite.
  ///
  /// A tela consulta o SQLite em um isolate separado; no CI ele pode demorar
  /// mais que o tempo fixo de [assentar].
  Future<void> esperarPor(
    WidgetTester tester,
    Finder alvo, {
    Duration limite = const Duration(seconds: 20),
  }) async {
    final fim = DateTime.now().add(limite);
    while (DateTime.now().isBefore(fim)) {
      if (alvo.evaluate().isNotEmpty) return;
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
    expect(alvo, findsWidgets);
  }

  Future<void> abrirTela(
    WidgetTester tester,
    Widget tela, {
    double escalaTexto = 1,
  }) async {
    await tester.binding.setSurfaceSize(const Size(500, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(500, 1000),
            disableAnimations: true,
            textScaler: TextScaler.linear(escalaTexto),
          ),
          child: Scaffold(body: tela),
        ),
      ),
    );
    await assentar(tester);
  }

  testWidgets('login avisa quando e-mail e senha estão vazios', (tester) async {
    await abrirTela(tester, const LoginScreen());

    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pump();

    expect(find.text('Informe e-mail e senha.'), findsOneWidget);
  });

  testWidgets('curtir e descurtir na tela de anotações', (tester) async {
    await abrirTela(tester, const ObservacoesScreen());
    await esperarPor(tester, find.text('Conferir bico da matriz'));

    expect(find.byIcon(Icons.thumb_up_alt_outlined), findsOneWidget);

    await tester.tap(find.byTooltip('Curtir'));
    await esperarPor(tester, find.byIcon(Icons.thumb_up_alt));

    await tester.tap(find.byTooltip('Remover: Curtir'));
    await esperarPor(tester, find.byIcon(Icons.thumb_up_alt_outlined));
  });

  testWidgets('trocar de curtir para não curtir na tela', (tester) async {
    await abrirTela(tester, const ObservacoesScreen());
    await esperarPor(tester, find.text('Conferir bico da matriz'));

    await tester.tap(find.byTooltip('Curtir'));
    await esperarPor(tester, find.byIcon(Icons.thumb_up_alt));
    await tester.tap(find.byTooltip('Não curtir'));
    await esperarPor(tester, find.byIcon(Icons.thumb_down_alt));

    expect(find.byIcon(Icons.thumb_up_alt_outlined), findsOneWidget);
  });

  testWidgets('anotações continuam legíveis com fonte grande', (tester) async {
    await abrirTela(tester, const ObservacoesScreen(), escalaTexto: 2);
    await esperarPor(tester, find.text('Conferir bico da matriz'));

    expect(tester.takeException(), isNull);
  });
}
