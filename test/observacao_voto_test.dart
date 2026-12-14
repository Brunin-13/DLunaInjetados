import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/models/observacao.dart';
import 'package:producao_calcados/services/db_service.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory documentosTemporarios;
  late Database database;
  late String observacaoId;

  setUpAll(() async {
    documentosTemporarios = await Directory.systemTemp.createTemp(
      'observacao-voto-test-',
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
        texto: 'Conferir o bico da matriz 12',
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
        'texto': 'Conferir o bico da matriz 12',
        'votos_positivos': 0,
        'votos_negativos': 0,
        'votos_usuarios': '{}',
        'comentarios': '[]',
      },
      where: 'id = ?',
      whereArgs: [observacaoId],
    );
    await database.delete('observacao_votos_pendentes');
    await database.delete('observacao_comentarios_pendentes');
    await database.delete('observacao_comentarios_removidos');
  });

  Future<Observacao> buscar() async {
    final lista = await DbService.instance.getObservacoes();
    return lista.firstWhere((o) => o.id == observacaoId);
  }

  test('curtir duas vezes remove o voto em vez de somar', () async {
    await DbService.instance.votarObservacao(
      id: observacaoId,
      usuario: 'ana',
      positivo: true,
    );
    var observacao = await buscar();
    expect(observacao.votosPositivos, 1);
    expect(observacao.votosNegativos, 0);
    expect(observacao.votosUsuarios, {'ana': 1});

    await DbService.instance.votarObservacao(
      id: observacaoId,
      usuario: 'ana',
      positivo: true,
    );
    observacao = await buscar();
    expect(observacao.votosPositivos, 0);
    expect(observacao.votosNegativos, 0);
    expect(observacao.votosUsuarios, isEmpty);
  });

  test('trocar de 👍 para 👎 move o voto sem duplicar', () async {
    await DbService.instance.votarObservacao(
      id: observacaoId,
      usuario: 'ana',
      positivo: true,
    );
    await DbService.instance.votarObservacao(
      id: observacaoId,
      usuario: 'ana',
      positivo: false,
    );

    final observacao = await buscar();
    expect(observacao.votosPositivos, 0);
    expect(observacao.votosNegativos, 1);
    expect(observacao.votosUsuarios, {'ana': -1});
  });

  test('voto de outra pessoa soma, mas cada um alterna o próprio', () async {
    await DbService.instance.votarObservacao(
      id: observacaoId,
      usuario: 'ana',
      positivo: true,
    );
    await DbService.instance.votarObservacao(
      id: observacaoId,
      usuario: 'bruno',
      positivo: true,
    );
    var observacao = await buscar();
    expect(observacao.votosPositivos, 2);
    expect(observacao.votosUsuarios, {'ana': 1, 'bruno': 1});

    // Ana desfaz o voto; o de Bruno continua.
    await DbService.instance.votarObservacao(
      id: observacaoId,
      usuario: 'ana',
      positivo: true,
    );
    observacao = await buscar();
    expect(observacao.votosPositivos, 1);
    expect(observacao.votosUsuarios, {'bruno': 1});
  });

  test('editar a anotação preserva votos e comentários', () async {
    await DbService.instance.votarObservacao(
      id: observacaoId,
      usuario: 'ana',
      positivo: true,
    );
    final atual = await buscar();
    await DbService.instance.atualizarObservacao(
      atual.copyWith(
        texto: 'Texto atualizado',
        comentarios: [
          ComentarioObservacao(
            id: 'c1',
            texto: 'Comentário',
            nomeUsuario: 'Bruno',
            criadoEm: DateTime.now(),
          ),
        ],
      ),
    );

    final observacao = await buscar();
    expect(observacao.texto, 'Texto atualizado');
    expect(observacao.votosPositivos, 1);
    expect(observacao.votosUsuarios, {'ana': 1});
    expect(observacao.comentarios, hasLength(1));
  });

  test('voto antigo gravado pelo nome migra para a identidade atual', () async {
    await database.update(
      'observacoes',
      {
        'votos_usuarios': '{"Ana":1}',
        'votos_positivos': 1,
        'votos_negativos': 0,
      },
      where: 'id = ?',
      whereArgs: [observacaoId],
    );

    await DbService.instance.votarObservacao(
      id: observacaoId,
      usuario: 'uuid-ana',
      positivo: false,
      legacyUsuario: 'Ana',
    );

    final observacao = await buscar();
    expect(observacao.votosUsuarios, {'uuid-ana': -1});
    expect(observacao.votosPositivos, 0);
    expect(observacao.votosNegativos, 1);
  });

  group('fila de ações do mural (autor no servidor)', () {
    test('voto fica pendente com o valor final', () async {
      await DbService.instance.votarObservacao(
        id: observacaoId,
        usuario: 'ana',
        positivo: true,
      );
      var fila = await database.query(
        'observacao_votos_pendentes',
        where: 'observacao_id = ?',
        whereArgs: [observacaoId],
      );
      expect(fila.single['voto'], 1);

      // Tocar de novo remove o voto: a fila passa a pedir a remoção.
      await DbService.instance.votarObservacao(
        id: observacaoId,
        usuario: 'ana',
        positivo: true,
      );
      fila = await database.query(
        'observacao_votos_pendentes',
        where: 'observacao_id = ?',
        whereArgs: [observacaoId],
      );
      expect(fila.single['voto'], 0);
    });

    test(
      'voto antigo do id local entra na fila ao migrar para a conta',
      () async {
        await database.update(
          'observacoes',
          {
            'votos_usuarios': '{"local-id":-1}',
            'votos_positivos': 0,
            'votos_negativos': 1,
          },
          where: 'id = ?',
          whereArgs: [observacaoId],
        );

        final alterados = await DbService.instance.migrarVotosDoIdLocal(
          'local-id',
          'cloud-id',
        );
        expect(alterados, 1);

        final fila = await database.query(
          'observacao_votos_pendentes',
          where: 'observacao_id = ?',
          whereArgs: [observacaoId],
        );
        expect(fila.single['voto'], -1);
      },
    );

    test('comentário novo entra na fila', () async {
      final atual = await buscar();
      await DbService.instance.atualizarObservacao(
        atual.copyWith(
          comentarios: [
            ComentarioObservacao(
              id: 'c1',
              texto: 'Comentário',
              nomeUsuario: 'Ana',
              usuarioId: 'ana',
              criadoEm: DateTime.now(),
            ),
          ],
        ),
      );

      final pendentes = await database.query(
        'observacao_comentarios_pendentes',
        where: 'comentario_id = ?',
        whereArgs: ['c1'],
      );
      expect(pendentes, hasLength(1));
      expect(pendentes.single['texto'], 'Comentário');
    });

    test('excluir comentário que nunca foi enviado só limpa a fila', () async {
      final atual = await buscar();
      await DbService.instance.atualizarObservacao(
        atual.copyWith(
          comentarios: [
            ComentarioObservacao(
              id: 'c2',
              texto: 'Some antes do sync',
              nomeUsuario: 'Ana',
              usuarioId: 'ana',
              criadoEm: DateTime.now(),
            ),
          ],
        ),
      );
      final comComentario = await buscar();
      await DbService.instance.atualizarObservacao(
        comComentario.copyWith(comentarios: const []),
      );

      final pendentes = await database.query(
        'observacao_comentarios_pendentes',
        where: 'comentario_id = ?',
        whereArgs: ['c2'],
      );
      final removidos = await database.query(
        'observacao_comentarios_removidos',
        where: 'comentario_id = ?',
        whereArgs: ['c2'],
      );
      expect(pendentes, isEmpty);
      expect(removidos, isEmpty);
    });
  });
}
