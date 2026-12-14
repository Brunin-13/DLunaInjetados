import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/models/injetora.dart';
import 'package:producao_calcados/services/db_service.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory documentosTemporarios;
  late Database database;

  setUpAll(() async {
    documentosTemporarios = await Directory.systemTemp.createTemp(
      'quem-pode-excluir-',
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
    await database.delete('injetoras');
    await DbService.instance.salvarConfiguracao('papel_usuario', 'operador');
    await DbService.instance.salvarConfiguracao('papel_usuario_id', '');
  });

  test('quem adicionou pode excluir', () async {
    await DbService.instance.definirUsuarioAtual('usuario-a');
    final id = await DbService.instance.inserirInjetora(
      Injetora(nome: 'Injetora da Ana'),
    );

    final linha = await database.query(
      'injetoras',
      columns: ['criado_por'],
      where: 'id = ?',
      whereArgs: [id],
    );
    expect(linha.single['criado_por'], 'usuario-a');
    expect(await DbService.instance.podeExcluir('injetoras', id), isTrue);

    await DbService.instance.definirUsuarioAtual('usuario-b');
    expect(await DbService.instance.podeExcluir('injetoras', id), isFalse);
    await expectLater(
      DbService.instance.excluirInjetora(id),
      throwsA(isA<PermissaoExclusaoException>()),
    );
    final aindaAtiva = await DbService.instance.getInjetoras();
    expect(aindaAtiva.single.id, id);
  });

  test('regravar pelo mesmo id não troca o dono', () async {
    await DbService.instance.definirUsuarioAtual('usuario-a');
    final id = await DbService.instance.inserirInjetora(
      Injetora(nome: 'Injetora original'),
    );

    await DbService.instance.definirUsuarioAtual('usuario-b');
    await DbService.instance.inserirInjetora(
      Injetora(id: id, nome: 'Injetora regravada pelo Bruno'),
    );

    final linha = await database.query(
      'injetoras',
      columns: ['nome', 'criado_por'],
      where: 'id = ?',
      whereArgs: [id],
    );
    expect(linha.single['nome'], 'Injetora regravada pelo Bruno');
    expect(linha.single['criado_por'], 'usuario-a');
    expect(await DbService.instance.podeExcluir('injetoras', id), isFalse);
  });

  test('os outros continuam podendo editar', () async {
    await DbService.instance.definirUsuarioAtual('usuario-a');
    final id = await DbService.instance.inserirInjetora(
      Injetora(nome: 'Injetora compartilhada'),
    );

    await DbService.instance.definirUsuarioAtual('usuario-b');
    final atualizados = await DbService.instance.atualizarInjetora(
      Injetora(id: id, nome: 'Injetora editada pelo Bruno'),
    );

    expect(atualizados, 1);
    final linha = await database.query(
      'injetoras',
      columns: ['nome', 'criado_por'],
      where: 'id = ?',
      whereArgs: [id],
    );
    expect(linha.single['nome'], 'Injetora editada pelo Bruno');
    // Editar não rouba a autoria: a exclusão continua com quem adicionou.
    expect(linha.single['criado_por'], 'usuario-a');
    expect(await DbService.instance.podeExcluir('injetoras', id), isFalse);
  });

  test('registro antigo sem dono fica com o administrador', () async {
    await database.insert('injetoras', {
      'id': 'legado',
      'nome': 'Injetora antiga',
      'criado_em': DateTime.now().millisecondsSinceEpoch,
      'criado_por': '',
    });

    await DbService.instance.definirUsuarioAtual('usuario-b');
    expect(await DbService.instance.podeExcluir('injetoras', 'legado'), isFalse);

    await DbService.instance.salvarConfiguracao('papel_usuario', 'admin');
    // O papel só vale para a conta que o confirmou (aparelho compartilhado).
    await DbService.instance.salvarConfiguracao(
      'papel_usuario_id',
      'usuario-b',
    );
    expect(await DbService.instance.podeExcluir('injetoras', 'legado'), isTrue);

    // Trocando de conta, o "administrador" guardado não é herdado.
    await DbService.instance.definirUsuarioAtual('usuario-a');
    expect(await DbService.instance.podeExcluir('injetoras', 'legado'), isFalse);
  });
}
