import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/services/db_service.dart';
import 'package:producao_calcados/services/retencao_service.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory documentosTemporarios;
  late Database database;

  setUpAll(() async {
    documentosTemporarios = await Directory.systemTemp.createTemp(
      'retencao-local-',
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
    await database.delete('observacoes');
    await database.delete('configuracao_geral');
    await DbService.instance.salvarConfiguracao(
      RetencaoService.chaveHistorico,
      '30',
    );
    await DbService.instance.salvarConfiguracao(
      RetencaoService.chaveMural,
      '60',
    );
    await DbService.instance.salvarConfiguracao(
      RetencaoService.chaveExcluidos,
      '30',
    );
  });

  Future<void> inserirHistorico({
    required String id,
    required DateTime data,
    int sincronizado = 1,
  }) {
    return database.insert('historico', {
      'id': id,
      'tipo': 'injetora',
      'tabela': 'injetoras',
      'registro_id': 'qualquer',
      'campo': 'nome',
      'valor_antigo': 'Antes',
      'valor_novo': 'Depois',
      'nome_usuario': 'Teste',
      'data_hora': data.millisecondsSinceEpoch,
      'sincronizado': sincronizado,
      'deletado_em': null,
    });
  }

  Future<void> inserirObservacao({
    required String id,
    required DateTime atualizadoEm,
    int sincronizado = 1,
    int fixado = 0,
    int? deletadoEm,
  }) {
    final agora = atualizadoEm.millisecondsSinceEpoch;
    return database.insert('observacoes', {
      'id': id,
      'texto': 'Recado',
      'tag': 'Geral',
      'nome_usuario': 'Teste',
      'criado_em': agora,
      'atualizado_em': agora,
      'sincronizado': sincronizado,
      'deletado_em': deletadoEm,
      'fixado': fixado,
      'concluido': 0,
      'votos_positivos': 0,
      'votos_negativos': 0,
      'votos_usuarios': '{}',
      'comentarios': '[]',
    });
  }

  test('remove antigo confirmado e preserva pendente, recente e fixado', () async {
    final agora = DateTime(2026, 12, 14, 12);
    await inserirHistorico(
      id: 'antigo-confirmado',
      data: agora.subtract(const Duration(days: 40)),
    );
    await inserirHistorico(
      id: 'antigo-pendente',
      data: agora.subtract(const Duration(days: 40)),
      sincronizado: 0,
    );
    await inserirHistorico(
      id: 'recente',
      data: agora.subtract(const Duration(days: 2)),
    );
    await inserirObservacao(
      id: 'mural-antigo',
      atualizadoEm: agora.subtract(const Duration(days: 90)),
    );
    await inserirObservacao(
      id: 'mural-antigo-fixado',
      atualizadoEm: agora.subtract(const Duration(days: 90)),
      fixado: 1,
    );
    await inserirObservacao(
      id: 'mural-antigo-pendente',
      atualizadoEm: agora.subtract(const Duration(days: 90)),
      sincronizado: 0,
    );
    await inserirObservacao(
      id: 'excluido-antigo',
      atualizadoEm: agora.subtract(const Duration(days: 90)),
      deletadoEm: agora
          .subtract(const Duration(days: 31))
          .millisecondsSinceEpoch,
    );

    final resultado = await RetencaoService.instance.aplicar(
      agora: agora,
      compactar: false,
    );

    final historico = await database.query('historico', columns: ['id']);
    final idsHistorico = historico.map((linha) => linha['id']).toSet();
    expect(idsHistorico, containsAll(['antigo-pendente', 'recente']));
    expect(idsHistorico, isNot(contains('antigo-confirmado')));

    final observacoes = await database.query('observacoes', columns: ['id']);
    final idsObservacoes = observacoes.map((linha) => linha['id']).toSet();
    expect(
      idsObservacoes,
      containsAll([
        'mural-antigo-fixado',
        'mural-antigo-pendente',
      ]),
    );
    expect(idsObservacoes, isNot(contains('mural-antigo')));
    expect(idsObservacoes, isNot(contains('excluido-antigo')));
    expect(resultado.de('historico'), 1);
    expect(resultado.de('observacoes'), 2);
    expect(resultado.total, greaterThan(0));
  });

  test('não apaga o que está dentro do prazo', () async {
    final agora = DateTime(2026, 12, 14, 12);
    await inserirHistorico(
      id: 'dentro-do-prazo',
      data: agora.subtract(const Duration(days: 10)),
    );

    final resultado = await RetencaoService.instance.aplicar(
      agora: agora,
      compactar: false,
    );

    expect(resultado.total, 0);
    final historico = await database.query('historico', columns: ['id']);
    expect(historico.single['id'], 'dentro-do-prazo');
  });
}
