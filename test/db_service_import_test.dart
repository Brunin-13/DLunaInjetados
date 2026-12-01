import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/models/dosagem_importada.dart';
import 'package:producao_calcados/services/db_service.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory documentosTemporarios;
  late Database database;

  setUpAll(() async {
    documentosTemporarios = await Directory.systemTemp.createTemp(
      'import-config-test-',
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
    await database.insert('injetoras', {
      'id': 'injetora-1',
      'nome': 'Injetora 1',
      'criado_em': DateTime.now().millisecondsSinceEpoch,
    });
  });

  tearDownAll(() async {
    await database.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    await documentosTemporarios.delete(recursive: true);
  });

  test('adds only missing data and rejects duplicate sizes', () async {
    final primeiraImportacao = await DbService.instance
        .importarModeloComDosagens(
          nomeModelo: 'Bota 42',
          injetoraId: 'injetora-1',
          nomeUsuario: 'Operador',
          dosagens: const [
            DosagemImportada(numeracao: '34', dosagemGramas: 165),
            DosagemImportada(numeracao: '34 R1', dosagemGramas: 168.5),
          ],
        );

    expect(primeiraImportacao.modeloCriado, isTrue);
    expect(primeiraImportacao.numeracoesCriadas, 2);
    expect(primeiraImportacao.dosagensCriadas, 2);
    expect(primeiraImportacao.dosagensExistentes, 0);

    final segundaImportacao = await DbService.instance
        .importarModeloComDosagens(
          nomeModelo: 'bota 42',
          injetoraId: 'injetora-1',
          nomeUsuario: 'Operador',
          dosagens: const [
            DosagemImportada(numeracao: '34', dosagemGramas: 999),
            DosagemImportada(numeracao: '35', dosagemGramas: 170),
          ],
        );

    expect(segundaImportacao.modeloCriado, isFalse);
    expect(segundaImportacao.numeracoesCriadas, 1);
    expect(segundaImportacao.dosagensCriadas, 1);
    expect(segundaImportacao.dosagensExistentes, 1);

    final modelos = await database.query('modelos_sapato');
    final calcados = await database.query('calcados');
    final parametros = await database.query(
      'parametros',
      where: 'injetora_id = ? AND deletado_em IS NULL',
      whereArgs: ['injetora-1'],
    );
    final vinculos = await database.query('injetora_modelos');

    expect(modelos, hasLength(1));
    expect(calcados, hasLength(3));
    expect(parametros, hasLength(3));
    expect(vinculos, hasLength(1));
    expect(
      (parametros.firstWhere(
                (parametro) =>
                    calcados.firstWhere(
                      (calcado) => calcado['id'] == parametro['calcado_id'],
                    )['numeracao'] ==
                    '34',
              )['dosagem_gramas']
              as num)
          .toDouble(),
      165,
    );

    await expectLater(
      DbService.instance.importarModeloComDosagens(
        nomeModelo: 'Sandália',
        injetoraId: 'injetora-1',
        nomeUsuario: 'Operador',
        dosagens: const [
          DosagemImportada(numeracao: '36 r1', dosagemGramas: 150),
          DosagemImportada(numeracao: '36 R1', dosagemGramas: 151),
        ],
      ),
      throwsFormatException,
    );

    expect(await database.query('modelos_sapato'), hasLength(1));
    expect(await database.query('calcados'), hasLength(3));
    expect(await database.query('parametros'), hasLength(3));
  });
}
