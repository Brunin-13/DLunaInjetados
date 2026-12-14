import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/models/calcado.dart';
import 'package:producao_calcados/models/injetora.dart';
import 'package:producao_calcados/models/modelo_sapato.dart';
import 'package:producao_calcados/models/parametro.dart';
import 'package:producao_calcados/services/db_service.dart';
import 'package:sqflite/sqflite.dart';

typedef Cenario = ({
  String maquinaA,
  String maquinaB,
  String modelo,
  String calcado33,
  String calcado34,
  String calcado35,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory documentosTemporarios;
  late Database database;

  setUpAll(() async {
    documentosTemporarios = await Directory.systemTemp.createTemp(
      'copiar-parametros-test-',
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
    await database.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    await documentosTemporarios.delete(recursive: true);
  });

  setUp(() async {
    for (final tabela in [
      'parametros',
      'historico',
      'calcados',
      'injetora_modelos',
      'modelos_sapato',
      'injetoras',
    ]) {
      await database.delete(tabela);
    }
  });

  Future<Cenario> montarCenario() async {
    final maquinaA = await DbService.instance.inserirInjetora(
      Injetora(nome: 'Máquina A'),
    );
    final maquinaB = await DbService.instance.inserirInjetora(
      Injetora(nome: 'Máquina B'),
    );
    final modelo = await DbService.instance.inserirModelo(
      ModeloSapato(nome: '2321'),
    );
    await DbService.instance.vincularModeloAInjetora(maquinaA, modelo);
    await DbService.instance.vincularModeloAInjetora(maquinaB, modelo);
    final calcado33 = await DbService.instance.inserirCalcado(
      Calcado(modeloId: modelo, numeracao: '33'),
    );
    final calcado34 = await DbService.instance.inserirCalcado(
      Calcado(modeloId: modelo, numeracao: '34'),
    );
    final calcado35 = await DbService.instance.inserirCalcado(
      Calcado(modeloId: modelo, numeracao: '35'),
    );
    return (
      maquinaA: maquinaA,
      maquinaB: maquinaB,
      modelo: modelo,
      calcado33: calcado33,
      calcado34: calcado34,
      calcado35: calcado35,
    );
  }

  Future<void> criarOrigem(Cenario cenario) async {
    await DbService.instance.inserirParametro(
      Parametro(
        injetoraId: cenario.maquinaA,
        calcadoId: cenario.calcado33,
        dosagemGramas: 61.5,
        fluxo: 45,
        pressao: 80,
        tempoCicloSegundos: 30,
      ),
    );
  }

  test('copia só o que falta e cria a numeração sem valores', () async {
    final cenario = await montarCenario();
    await criarOrigem(cenario);
    await DbService.instance.inserirParametro(
      Parametro(
        injetoraId: cenario.maquinaA,
        calcadoId: cenario.calcado34,
        fluxo: 50,
      ),
    );

    final total = await DbService.instance.copiarParametros(
      injetoraOrigemId: cenario.maquinaA,
      calcadoOrigemId: cenario.calcado33,
      injetoraDestinoId: cenario.maquinaA,
      calcadoDestinoIds: [cenario.calcado34, cenario.calcado35],
      campos: {'dosagem', 'fluxo', 'pressao', 'tempo'},
      nomeUsuario: 'Ana',
    );
    expect(total, 2);

    final destino34 = await DbService.instance.getParametro(
      cenario.maquinaA,
      cenario.calcado34,
    );
    expect(destino34!.dosagemGramas, 61.5);
    expect(destino34.fluxo, 50, reason: 'valor já preenchido é mantido');
    expect(destino34.pressao, 80);
    expect(destino34.tempoCicloSegundos, 30);

    final destino35 = await DbService.instance.getParametro(
      cenario.maquinaA,
      cenario.calcado35,
    );
    expect(destino35!.dosagemGramas, 61.5);
    expect(destino35.fluxo, 45);
    expect(destino35.pressao, 80);
    expect(destino35.tempoCicloSegundos, 30);

    final historico = await database.query(
      'historico',
      where: 'campo = ?',
      whereArgs: ['copia_configuracao'],
    );
    expect(historico, hasLength(2));
    expect(
      historico.map((linha) => linha['contexto']).join(' | '),
      allOf(contains('Calçado 34'), contains('Calçado 35')),
    );
  });

  test('substituir troca o valor existente', () async {
    final cenario = await montarCenario();
    await criarOrigem(cenario);
    await DbService.instance.inserirParametro(
      Parametro(
        injetoraId: cenario.maquinaA,
        calcadoId: cenario.calcado34,
        fluxo: 50,
      ),
    );

    await DbService.instance.copiarParametros(
      injetoraOrigemId: cenario.maquinaA,
      calcadoOrigemId: cenario.calcado33,
      injetoraDestinoId: cenario.maquinaA,
      calcadoDestinoIds: [cenario.calcado34],
      campos: {'fluxo'},
      sobrescrever: true,
    );

    final destino = await DbService.instance.getParametro(
      cenario.maquinaA,
      cenario.calcado34,
    );
    expect(destino!.fluxo, 45);
  });

  test('copia para outra máquina do mesmo modelo', () async {
    final cenario = await montarCenario();
    await criarOrigem(cenario);

    final total = await DbService.instance.copiarParametros(
      injetoraOrigemId: cenario.maquinaA,
      calcadoOrigemId: cenario.calcado33,
      injetoraDestinoId: cenario.maquinaB,
      calcadoDestinoIds: [cenario.calcado34],
      campos: {'dosagem', 'fluxo', 'pressao'},
    );
    expect(total, 1);

    final naB = await DbService.instance.getParametro(
      cenario.maquinaB,
      cenario.calcado34,
    );
    expect(naB!.dosagemGramas, 61.5);
    expect(naB.fluxo, 45);
    expect(naB.pressao, 80);

    final naA = await DbService.instance.getParametro(
      cenario.maquinaA,
      cenario.calcado34,
    );
    expect(naA, isNull, reason: 'a máquina de origem não é alterada');
  });

  test('recusa máquina sem vínculo com o modelo', () async {
    final cenario = await montarCenario();
    await criarOrigem(cenario);
    final maquinaC = await DbService.instance.inserirInjetora(
      Injetora(nome: 'Máquina C'),
    );

    await expectLater(
      DbService.instance.copiarParametros(
        injetoraOrigemId: cenario.maquinaA,
        calcadoOrigemId: cenario.calcado33,
        injetoraDestinoId: maquinaC,
        calcadoDestinoIds: [cenario.calcado34],
        campos: {'dosagem'},
      ),
      throwsA(isA<StateError>()),
    );
    final nada = await DbService.instance.getParametro(
      maquinaC,
      cenario.calcado34,
    );
    expect(nada, isNull);
  });

  test('recusa origem sem valores', () async {
    final cenario = await montarCenario();

    await expectLater(
      DbService.instance.copiarParametros(
        injetoraOrigemId: cenario.maquinaA,
        calcadoOrigemId: cenario.calcado33,
        injetoraDestinoId: cenario.maquinaA,
        calcadoDestinoIds: [cenario.calcado34],
        campos: {'dosagem', 'fluxo', 'pressao'},
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('não copia a numeração para ela mesma', () async {
    final cenario = await montarCenario();
    await criarOrigem(cenario);

    await expectLater(
      DbService.instance.copiarParametros(
        injetoraOrigemId: cenario.maquinaA,
        calcadoOrigemId: cenario.calcado33,
        injetoraDestinoId: cenario.maquinaA,
        calcadoDestinoIds: [cenario.calcado33],
        campos: {'dosagem'},
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('copia várias numerações por número para outra máquina', () async {
    final cenario = await montarCenario();
    await criarOrigem(cenario);

    final total = await DbService.instance.copiarParametrosPorNumeracao(
      injetoraOrigemId: cenario.maquinaA,
      injetoraDestinoId: cenario.maquinaB,
      calcadoIds: [cenario.calcado33, cenario.calcado34],
      campos: {'dosagem', 'fluxo', 'pressao'},
    );
    expect(total, 1, reason: 'a numeração 34 não tem valores na origem');

    final naB33 = await DbService.instance.getParametro(
      cenario.maquinaB,
      cenario.calcado33,
    );
    expect(naB33!.dosagemGramas, 61.5);
    expect(naB33.fluxo, 45);

    final naB34 = await DbService.instance.getParametro(
      cenario.maquinaB,
      cenario.calcado34,
    );
    expect(naB34, isNull);
  });

  test('cópia por número exige máquina de destino diferente', () async {
    final cenario = await montarCenario();
    await criarOrigem(cenario);

    await expectLater(
      DbService.instance.copiarParametrosPorNumeracao(
        injetoraOrigemId: cenario.maquinaA,
        injetoraDestinoId: cenario.maquinaA,
        calcadoIds: [cenario.calcado33],
        campos: {'dosagem'},
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test(
    'lista modelos, numerações e máquinas que compartilham modelo',
    () async {
      final cenario = await montarCenario();

      final modelos = await DbService.instance.getModelosDaInjetora(
        cenario.maquinaA,
      );
      expect(modelos.map((modelo) => modelo.nome), ['2321']);

      final calcados = await DbService.instance.getCalcadosDoModelo(
        cenario.modelo,
      );
      expect(calcados.map((calcado) => calcado.numeracao), ['33', '34', '35']);

      final outras = await DbService.instance.getInjetorasQueCompartilhamModelo(
        cenario.maquinaA,
      );
      expect(outras.map((maquina) => maquina.id), [cenario.maquinaB]);
    },
  );

  test('campo desconhecido é recusado', () async {
    final cenario = await montarCenario();
    await criarOrigem(cenario);

    await expectLater(
      DbService.instance.copiarParametros(
        injetoraOrigemId: cenario.maquinaA,
        calcadoOrigemId: cenario.calcado33,
        injetoraDestinoId: cenario.maquinaA,
        calcadoDestinoIds: [cenario.calcado34],
        campos: {'peso'},
      ),
      throwsA(isA<ArgumentError>()),
    );
  });
}
