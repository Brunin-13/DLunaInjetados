import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/models/configuracao_geral.dart';
import 'package:producao_calcados/models/dosagem_importada.dart';
import 'package:producao_calcados/models/material_modelo.dart';
import 'package:producao_calcados/models/matriz.dart';
import 'package:producao_calcados/models/calcado.dart';
import 'package:producao_calcados/models/categoria_material.dart';
import 'package:producao_calcados/models/modelo_sapato.dart';
import 'package:producao_calcados/models/configuracao_injecao.dart';
import 'package:producao_calcados/models/registro_matriz.dart';
import 'package:producao_calcados/services/db_service.dart';
import 'package:producao_calcados/services/sync_service.dart';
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
          fluxo: 55,
          pressao: 120,
          dosagens: const [
            DosagemImportada(numeracao: '34', dosagemGramas: 999),
            DosagemImportada(numeracao: '35', dosagemGramas: 170),
          ],
        );

    expect(segundaImportacao.modeloCriado, isFalse);
    expect(segundaImportacao.numeracoesCriadas, 1);
    expect(segundaImportacao.dosagensCriadas, 1);
    expect(segundaImportacao.dosagensExistentes, 1);
    expect(segundaImportacao.fluxoAplicado, isTrue);
    expect(segundaImportacao.pressaoAplicada, isTrue);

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

    for (final parametro in parametros) {
      expect((parametro['fluxo'] as num).toDouble(), 55);
      expect((parametro['pressao'] as num).toDouble(), 120);
    }

    final terceiraImportacao = await DbService.instance
        .importarModeloComDosagens(
          nomeModelo: 'BOTA 42',
          injetoraId: 'injetora-1',
          nomeUsuario: 'Operador',
          fluxo: 99,
          pressao: 150,
          dosagens: const [
            DosagemImportada(numeracao: '34', dosagemGramas: 165),
          ],
        );
    expect(terceiraImportacao.modeloCriado, isFalse);
    expect(terceiraImportacao.fluxoAplicado, isFalse);
    expect(terceiraImportacao.pressaoAplicada, isFalse);
    final parametrosPreservados = await database.query(
      'parametros',
      where: 'injetora_id = ? AND deletado_em IS NULL',
      whereArgs: ['injetora-1'],
    );
    for (final parametro in parametrosPreservados) {
      expect((parametro['fluxo'] as num).toDouble(), 55);
      expect((parametro['pressao'] as num).toDouble(), 120);
    }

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

  test('saves materials against a model and supports soft deletion', () async {
    final modeloId = (await DbService.instance.getModelos()).single.id!;
    final material = MaterialModelo(
      modeloId: modeloId,
      titulo: 'EVA',
      densidadeGcm3: 0.18,
      volumeCm3: 240,
      pesoGramas: 43.2,
    );

    final id = await DbService.instance.inserirMaterial(material);
    final salvo = (await DbService.instance.getMateriais(
      modeloId: modeloId,
    )).single;

    expect(salvo.id, id);
    expect(salvo.titulo, 'EVA');
    expect(salvo.densidadeGcm3, 0.18);
    expect(salvo.volumeCm3, 240);
    expect(salvo.pesoGramas, 43.2);

    await DbService.instance.atualizarMaterial(
      MaterialModelo(
        id: id,
        modeloId: modeloId,
        titulo: 'EVA expandido',
        densidadeGcm3: 0.2,
        volumeCm3: 250,
        pesoGramas: 50,
        criadoEm: salvo.criadoEm,
      ),
    );
    expect(
      (await DbService.instance.getMateriais(modeloId: modeloId)).single.titulo,
      'EVA expandido',
    );

    await DbService.instance.excluirMaterial(id);
    expect(await DbService.instance.getMateriais(modeloId: modeloId), isEmpty);

    // "Desfazer": o material volta a aparecer na lista do modelo.
    await DbService.instance.restaurarMaterial(id);
    expect(
      (await DbService.instance.getMateriais(modeloId: modeloId)).single.id,
      id,
    );
  });

  test(
    'restores categories, subcategories and raw materials after undo',
    () async {
      final categoriaId = await DbService.instance.inserirCategoriaMaterial(
        CategoriaMaterial(nome: 'Composição'),
      );
      final subcategoriaId = await DbService.instance
          .inserirSubcategoriaMaterial(
            SubcategoriaMaterial(
              categoriaId: categoriaId,
              nome: 'Pigmento',
              percentual: 2.5,
            ),
          );
      final materiaId = await DbService.instance.inserirMateriaDisponivel(
        MateriaDisponivel(nome: 'EVA'),
      );

      expect(await DbService.instance.getCategoriasMaterial(), hasLength(1));
      expect(
        await DbService.instance.getSubcategoriasMaterial(categoriaId),
        hasLength(1),
      );

      // Excluir a categoria também esconde as subcategorias.
      await DbService.instance.excluirCategoriaMaterial(categoriaId);
      expect(await DbService.instance.getCategoriasMaterial(), isEmpty);
      expect(
        await DbService.instance.getSubcategoriasMaterial(categoriaId),
        isEmpty,
      );

      // O desfazer restaura o bloco inteiro.
      await DbService.instance.restaurarCategoriaMaterial(categoriaId);
      expect(await DbService.instance.getCategoriasMaterial(), hasLength(1));
      expect(
        await DbService.instance.getSubcategoriasMaterial(categoriaId),
        hasLength(1),
      );

      await DbService.instance.excluirSubcategoriaMaterial(subcategoriaId);
      expect(
        await DbService.instance.getSubcategoriasMaterial(categoriaId),
        isEmpty,
      );
      await DbService.instance.restaurarSubcategoriaMaterial(subcategoriaId);
      expect(
        await DbService.instance.getSubcategoriasMaterial(categoriaId),
        hasLength(1),
      );

      await DbService.instance.excluirMateriaDisponivel(materiaId);
      expect(await DbService.instance.getMateriasDisponiveis(), isEmpty);
      await DbService.instance.restaurarMateriaDisponivel(materiaId);
      expect(await DbService.instance.getMateriasDisponiveis(), hasLength(1));
    },
  );

  test(
    'stores many general configurations with their own parameters',
    () async {
      expect(await DbService.instance.getConfiguracoesGerais(), isEmpty);

      final id6607 = await DbService.instance.salvarConfiguracaoGeral(const [
        CampoConfiguracaoGeral(nome: 'Modelo', texto: '6607'),
        CampoConfiguracaoGeral(nome: 'Resfriamento', texto: '8'),
        CampoConfiguracaoGeral(
          nome: 'Observação',
          texto: 'Usar com solas mais claras',
        ),
      ]);
      final id4929 = await DbService.instance.salvarConfiguracaoGeral(const [
        CampoConfiguracaoGeral(nome: 'Modelo', texto: '4929'),
        CampoConfiguracaoGeral(nome: 'Pressão', texto: '99'),
        CampoConfiguracaoGeral(nome: 'Fluxo', texto: '95'),
      ]);
      final linha = await database.query(
        'configuracao_geral',
        where: 'id = ?',
        whereArgs: [id6607],
      );

      expect(id6607, isNot(id4929));
      expect(linha.single['sincronizado'], 0);

      var configuracoes = await DbService.instance.getConfiguracoesGerais();
      expect(configuracoes, hasLength(2));
      expect(
        configuracoes.map((item) => item.id),
        containsAll([id6607, id4929]),
      );
      expect(
        configuracoes
            .firstWhere((item) => item.id == id6607)
            .campos
            .first
            .texto,
        '6607',
      );
      expect(
        configuracoes
            .firstWhere((item) => item.id == id4929)
            .campos
            .map((campo) => campo.nome),
        ['Modelo', 'Pressão', 'Fluxo'],
      );

      await DbService.instance.salvarConfiguracaoGeral(const [
        CampoConfiguracaoGeral(nome: 'Modelo', texto: '6607 A'),
      ], id: id6607);
      configuracoes = await DbService.instance.getConfiguracoesGerais();
      expect(configuracoes, hasLength(2));
      expect(
        configuracoes
            .firstWhere((item) => item.id == id6607)
            .campos
            .single
            .texto,
        '6607 A',
      );

      await expectLater(
        DbService.instance.salvarConfiguracaoGeral(const []),
        throwsFormatException,
      );

      expect(await DbService.instance.excluirConfiguracaoGeral(id6607), 1);
      expect(
        (await DbService.instance.getConfiguracoesGerais()).single.id,
        id4929,
      );
      expect(await DbService.instance.excluirConfiguracaoGeral(id4929), 1);
      expect(await DbService.instance.getConfiguracoesGerais(), isEmpty);
    },
  );

  test('stores matrices per model with bico in mm', () async {
    final modeloId = (await DbService.instance.getModelos()).single.id!;

    final id = await DbService.instance.inserirMatriz(
      Matriz(modeloId: modeloId, nome: 'Matriz 1', bicoMm: 2.5),
    );
    await DbService.instance.inserirMatriz(
      Matriz(modeloId: modeloId, nome: 'Matriz 2', bicoMm: 3),
    );

    final matrizes = await DbService.instance.getMatrizesPorModelo(modeloId);
    expect(matrizes.length, 2);
    expect(matrizes.first.nome, 'Matriz 1');
    expect(matrizes.first.bicoMm, 2.5);

    final atualizados = await DbService.instance.atualizarMatriz(
      Matriz(
        id: matrizes.first.id,
        modeloId: modeloId,
        nome: 'Matriz 1',
        bicoMm: 3.25,
      ),
    );
    expect(atualizados, 1);
    final atualizada = (await DbService.instance.getMatrizesPorModelo(
      modeloId,
    )).firstWhere((item) => item.id == matrizes.first.id);
    expect(atualizada.bicoMm, 3.25);

    expect(
      await DbService.instance.matrizNomeExisteNoModelo(modeloId, 'matriz 2'),
      isTrue,
    );
    expect(await DbService.instance.excluirMatriz(id), 1);
    expect((await DbService.instance.getMatrizesPorModelo(modeloId)).length, 1);
    await expectLater(
      DbService.instance.inserirMatriz(
        Matriz(modeloId: modeloId, nome: 'Inválida', bicoMm: 0),
      ),
      throwsFormatException,
    );
  });

  test('stores one heating value per injector and model', () async {
    final modeloId = (await DbService.instance.getModelos()).single.id!;
    await DbService.instance.salvarAquecimentoModelo(
      injetoraId: 'injetora-1',
      modeloId: modeloId,
      aquecimento: 175,
    );

    await database.insert('injetoras', {
      'id': 'injetora-2',
      'nome': 'Injetora 2',
      'criado_em': DateTime.now().millisecondsSinceEpoch,
    });
    await DbService.instance.vincularModeloAInjetora('injetora-2', modeloId);
    await DbService.instance.salvarAquecimentoModelo(
      injetoraId: 'injetora-2',
      modeloId: modeloId,
      aquecimento: 190,
    );

    expect(
      (await DbService.instance.getAquecimentoModelo(
        'injetora-1',
        modeloId,
      ))?.aquecimento,
      175,
    );
    expect(
      (await DbService.instance.getAquecimentoModelo(
        'injetora-2',
        modeloId,
      ))?.aquecimento,
      190,
    );
  });

  test(
    'stores injection settings independently per injector and model',
    () async {
      final modeloId = (await DbService.instance.getModelos()).single.id!;
      expect(
        await DbService.instance.getConfiguracoesInjecaoPorInjetora(
          'injetora-1',
        ),
        isEmpty,
      );

      await DbService.instance.salvarConfiguracaoInjecao(
        injetoraId: 'injetora-1',
        modeloId: modeloId,
        resfriamento: 8,
        temperaturaBico: 55,
        zona1: 168,
        zona2: 170,
        zona3: 170,
        fluxo: 20,
        pressao: 90,
        dosagemGramas: 76,
        pesoGramas: 117,
        descricao: 'Solas mais claras',
      );
      await DbService.instance.salvarConfiguracaoInjecao(
        injetoraId: 'injetora-2',
        modeloId: modeloId,
        resfriamento: 12,
        descricao: 'Outra configuração',
      );

      final configuracaoMaquina1 =
          (await DbService.instance.getConfiguracoesInjecaoPorInjetora(
            'injetora-1',
          )).single;
      final configuracaoMaquina2 =
          (await DbService.instance.getConfiguracoesInjecaoPorInjetora(
            'injetora-2',
          )).single;
      final linhaLocal = await database.query(
        'configuracoes_injecao',
        where: 'id = ?',
        whereArgs: [configuracaoMaquina1.id],
      );

      expect(configuracaoMaquina1.resfriamento, 8);
      expect(configuracaoMaquina1.temperaturaBico, 55);
      expect(configuracaoMaquina1.zona1, 168);
      expect(configuracaoMaquina1.zona2, 170);
      expect(configuracaoMaquina1.zona3, 170);
      expect(configuracaoMaquina1.fluxo, 20);
      expect(configuracaoMaquina1.pressao, 90);
      expect(configuracaoMaquina1.dosagemGramas, 76);
      expect(configuracaoMaquina1.pesoGramas, 117);
      expect(configuracaoMaquina1.descricao, 'Solas mais claras');
      expect(configuracaoMaquina2.resfriamento, 12);
      expect(configuracaoMaquina2.temperaturaBico, isNull);
      expect(
        configuracaoMaquina1.id,
        ConfiguracaoInjecao.idPara('injetora-1', modeloId),
      );
      expect(linhaLocal.single['sincronizado'], 0);

      await expectLater(
        DbService.instance.salvarConfiguracaoInjecao(
          injetoraId: 'injetora-1',
          modeloId: modeloId,
          fluxo: 0,
        ),
        throwsFormatException,
      );
    },
  );

  test(
    'resolves a sync conflict by applying the cloud version locally',
    () async {
      final local = (await database.query('parametros')).first;
      final remoto = Map<String, dynamic>.from(local)
        ..['fluxo'] = 99
        ..['atualizado_em'] = DateTime.now().millisecondsSinceEpoch;
      await database.insert('conflitos', {
        'id': 'conflito-teste',
        'tabela': 'parametros',
        'registro_id': local['id'],
        'valor_local': jsonEncode(local),
        'valor_nuvem': jsonEncode(remoto),
        'criado_em': DateTime.now().millisecondsSinceEpoch,
      });

      await SyncService.instance.resolverConflito(
        'conflito-teste',
        'manter_nuvem',
      );

      final atualizado = await database.query(
        'parametros',
        where: 'id = ?',
        whereArgs: [local['id']],
      );
      final conflito = await database.query(
        'conflitos',
        where: 'id = ?',
        whereArgs: ['conflito-teste'],
      );
      expect((atualizado.single['fluxo'] as num).toDouble(), 99);
      expect(atualizado.single['sincronizado'], 1);
      expect(conflito.single['deletado_em'], isNotNull);
    },
  );

  test(
    'applies flow and pressure to every size and deletes sizes safely',
    () async {
      final modeloId = (await DbService.instance.getModelos()).single.id!;
      final fluxoAfetados = await DbService.instance
          .aplicarParametroCategoriaAoModelo(
            injetoraId: 'injetora-1',
            modeloId: modeloId,
            categoria: 'fluxo',
            valor: 12.5,
          );
      final pressaoAfetados = await DbService.instance
          .aplicarParametroCategoriaAoModelo(
            injetoraId: 'injetora-1',
            modeloId: modeloId,
            categoria: 'pressao',
            valor: 80,
          );
      final calcados = await DbService.instance.getCalcadosPorModelo(modeloId);

      expect(fluxoAfetados, 3);
      expect(pressaoAfetados, 3);
      for (final calcado in calcados) {
        final parametro = await DbService.instance.getParametro(
          'injetora-1',
          calcado.id!,
        );
        expect(parametro?.fluxo, 12.5);
        expect(parametro?.pressao, 80);
      }

      final excluido = calcados.first;
      await DbService.instance.excluirCalcado(excluido.id!);
      expect(
        await DbService.instance.getCalcadosPorModelo(modeloId),
        hasLength(2),
      );
      expect(
        await database.query(
          'parametros',
          where: 'calcado_id = ? AND deletado_em IS NULL',
          whereArgs: [excluido.id],
        ),
        isEmpty,
      );
    },
  );

  test(
    'records and reads history entries by record, type and context',
    () async {
      await DbService.instance.adicionarHistorico(
        tipo: 'modelo',
        tabela: 'modelos_sapato',
        registroId: 'historico-teste',
        campo: 'criacao',
        valorNovo: 'Bota 42',
        contexto: 'Injetora 1 · Bota 42',
        nomeUsuario: 'Operador',
      );

      final porRegistro = await DbService.instance.getHistorico(
        registroId: 'historico-teste',
      );
      expect(porRegistro, hasLength(1));
      final registro = porRegistro.single;
      expect(registro.tipo, 'modelo');
      expect(registro.campo, 'criacao');
      expect(registro.valorNovo, 'Bota 42');
      expect(registro.contexto, 'Injetora 1 · Bota 42');
      expect(registro.nomeUsuario, 'Operador');

      final porContexto = await DbService.instance.getHistorico(
        contexto: 'Bota 42',
      );
      expect(
        porContexto.map((item) => item.registroId),
        contains('historico-teste'),
      );

      final porTipo = await DbService.instance.getHistorico(tipo: 'modelo');
      expect(
        porTipo.map((item) => item.registroId),
        contains('historico-teste'),
      );

      expect(
        await DbService.instance.getHistorico(tipo: 'inexistente'),
        isEmpty,
      );
    },
  );

  test(
    'deleting a model also hides its sizes, parameters and settings',
    () async {
      final modeloId = await DbService.instance.inserirModelo(
        ModeloSapato(nome: 'Modelo Excluir'),
      );
      final calcadoId = await DbService.instance.inserirCalcado(
        Calcado(modeloId: modeloId, numeracao: '39'),
      );
      await DbService.instance.vincularModeloAInjetora('injetora-1', modeloId);
      await DbService.instance.salvarConfiguracaoInjecao(
        injetoraId: 'injetora-1',
        modeloId: modeloId,
        fluxo: 10,
      );
      await DbService.instance.salvarAquecimentoModelo(
        injetoraId: 'injetora-1',
        modeloId: modeloId,
        aquecimento: 170,
      );
      await DbService.instance.inserirMatriz(
        Matriz(modeloId: modeloId, nome: 'M1', bicoMm: 2),
      );
      final registroMatrizId = await DbService.instance.inserirRegistroMatriz(
        RegistroMatriz(
          injetoraId: 'injetora-1',
          modeloId: modeloId,
          calcadoId: calcadoId,
          classificacao: 'Aprovada',
          nomeUsuario: 'Teste',
        ),
      );

      expect(
        await DbService.instance.getModelos(busca: 'Modelo Excluir'),
        hasLength(1),
      );
      expect(
        await DbService.instance.getCalcadosPorModelo(modeloId),
        hasLength(1),
      );
      expect(
        (await DbService.instance.getConfiguracoesInjecaoPorInjetora(
          'injetora-1',
        )).where((item) => item.modeloId == modeloId),
        hasLength(1),
      );

      expect(await DbService.instance.excluirModelo(modeloId), 1);

      expect(
        await DbService.instance.getModelos(busca: 'Modelo Excluir'),
        isEmpty,
      );
      expect(await DbService.instance.getCalcadosPorModelo(modeloId), isEmpty);
      expect(await DbService.instance.getMatrizesPorModelo(modeloId), isEmpty);
      expect(
        (await DbService.instance.getConfiguracoesInjecaoPorInjetora(
          'injetora-1',
        )).where((item) => item.modeloId == modeloId),
        isEmpty,
      );
      expect(
        await DbService.instance.getModeloIdsVinculadosAInjetora('injetora-1'),
        isNot(contains(modeloId)),
      );
      expect(
        await DbService.instance.getAquecimentoModelo('injetora-1', modeloId),
        isNull,
      );
      expect(
        await DbService.instance.getParametro('injetora-1', calcadoId),
        isNull,
      );
      final registroMatriz = await database.query(
        'matriz_qualidade',
        where: 'id = ?',
        whereArgs: [registroMatrizId],
      );
      expect(registroMatriz.single['deletado_em'], isNotNull);
    },
  );
}
