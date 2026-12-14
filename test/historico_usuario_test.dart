import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/services/db_service.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory documentosTemporarios;
  late Database database;

  setUpAll(() async {
    documentosTemporarios = await Directory.systemTemp.createTemp(
      'historico-autor-',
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
  });

  tearDownAll(() async {
    await DbService.instance.fechar();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    await documentosTemporarios.delete(recursive: true);
  });

  setUp(() async {
    await database.delete('historico');
  });

  test('o histórico guarda o autor da conta atual', () async {
    await DbService.instance.definirUsuarioAtual('usuario-a');
    await DbService.instance.adicionarHistorico(
      tipo: 'calcado',
      tabela: 'calcados',
      registroId: 'calcado-1',
      campo: 'criacao',
      valorNovo: '37',
      contexto: 'Modelo 4929',
      nomeUsuario: 'Ana',
    );

    final linha = await database.query('historico');
    expect(linha.single['usuario_id'], 'usuario-a');
    expect(linha.single['nome_usuario'], 'Ana');
  });

  test('trocar de conta não muda o autor dos registros antigos', () async {
    await DbService.instance.definirUsuarioAtual('usuario-a');
    await DbService.instance.adicionarHistorico(
      tipo: 'modelo',
      tabela: 'modelos_sapato',
      registroId: 'modelo-1',
      campo: 'criacao',
      valorNovo: 'Modelo 4929',
      nomeUsuario: 'Ana',
    );

    await DbService.instance.definirUsuarioAtual('usuario-b');
    await DbService.instance.adicionarHistorico(
      tipo: 'modelo',
      tabela: 'modelos_sapato',
      registroId: 'modelo-2',
      campo: 'criacao',
      valorNovo: 'Modelo 5000',
      nomeUsuario: 'Bruno',
    );

    final linhas = await database.query(
      'historico',
      orderBy: 'data_hora ASC',
    );
    expect(linhas, hasLength(2));
    expect(linhas.first['usuario_id'], 'usuario-a');
    expect(linhas.last['usuario_id'], 'usuario-b');
  });

  test('sem conta, o histórico continua funcionando sem autor', () async {
    await DbService.instance.definirUsuarioAtual(null);
    await DbService.instance.adicionarHistorico(
      tipo: 'injetora',
      tabela: 'injetoras',
      registroId: 'injetora-1',
      campo: 'criacao',
      valorNovo: 'Injetora 1',
      nomeUsuario: 'Sem login',
    );

    final linha = await database.query('historico');
    expect(linha.single['usuario_id'], isNull);
  });
}
