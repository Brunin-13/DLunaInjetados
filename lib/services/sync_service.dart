import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../models/calcado.dart';
import '../models/parametro.dart';
import '../models/registro_matriz.dart';
import 'db_service.dart';

// Timeout de 10 segundos nas chamadas ao Supabase.
const Duration _supabaseTimeout = Duration(seconds: 10);

final _uuid = Uuid();

class SyncService {
  SyncService._privateConstructor();
  static final SyncService instance = SyncService._privateConstructor();

  // Chave usada na tabela configuracao para guardar o último sync.
  static const String _chaveUltimoSync = 'ultimo_sync';

  // ============================================================================
  // SINCRONIZAÇÃO COMPLETA (duas etapas)
  // Ordem respeita as relações entre tabelas locais e remotas.
  // ============================================================================
  Future<Map<String, dynamic>> sincronizar(
      {required String nomeUsuario}) async {
    try {
      // Etapa 1: enviar dados locais pendentes para a nuvem
      await _enviarDados();

      // Etapa 2: baixar dados da nuvem para o local
      await _baixarDados(nomeUsuario: nomeUsuario);

      // Atualiza o carimbo de último sync
      final agora = DateTime.now().millisecondsSinceEpoch.toString();
      await DbService.instance.salvarConfiguracao(_chaveUltimoSync, agora);

      return {'sucesso': true, 'mensagem': 'Sincronizado com sucesso'};
    } on Exception catch (e) {
      return {
        'sucesso': false,
        'mensagem': 'Sem conexão, salvo no aparelho: $e'
      };
    } catch (e) {
      return {
        'sucesso': false,
        'mensagem': 'Sem conexão, salvo no aparelho: $e'
      };
    }
  }

  // ============================================================================
  // ETAPA 1 - ENVIAR DADOS LOCAIS PARA A NUVEM
  // ============================================================================
  Future<void> _enviarDados() async {
    final db = await DbService.instance.database;

    // --- Injetoras ---
    final injetorasPendentes = await db.query(
      'injetoras',
      where: 'sincronizado = 0',
    );
    for (final inv in injetorasPendentes) {
      await _upsertNuvem('injetoras', inv);
    }

    // --- Modelos ---
    final modelosPendentes = await db.query(
      'modelos_sapato',
      where: 'sincronizado = 0',
    );
    for (final mod in modelosPendentes) {
      await _upsertNuvem('modelos_sapato', mod);
    }

    // --- Calcados ---
    final calcadosPendentes = await db.query(
      'calcados',
      where: 'sincronizado = 0',
    );
    for (final calc in calcadosPendentes) {
      await _upsertNuvem('calcados', calc);
    }

    // --- Injetora_Modelos ---
    final vinculosPendentes = await db.query(
      'injetora_modelos',
      where: 'sincronizado = 0',
    );
    for (final vinc in vinculosPendentes) {
      await _upsertNuvem('injetora_modelos', vinc);
    }

    // --- Parametros ---
    final parametrosPendentes = await db.query(
      'parametros',
      where: 'sincronizado = 0',
    );
    for (final par in parametrosPendentes) {
      await _upsertNuvem('parametros', par);
    }

    // --- Matriz de qualidade ---
    final matrizPendente = await db.query(
      'matriz_qualidade',
      where: 'sincronizado = 0',
    );
    for (final registro in matrizPendente) {
      await _upsertNuvem('matriz_qualidade', registro);
    }

    // --- Historico (só inserções, nunca sobrescreve) ---
    final historicoPendente = await db.query(
      'historico',
      where: 'sincronizado = 0 AND deletado_em IS NULL',
    );
    for (final his in historicoPendente) {
      await _inserirNuvemHistorico(his);
    }
  }

  // Upsert genérico em nuvem.
  Future<void> _upsertNuvem(
      String tabela, Map<String, dynamic> registro) async {
    final id = registro['id'];

    // Para injetora_modelos, a chave composta é (injetora_id, modelo_id)
    if (tabela == 'injetora_modelos') {
      final injetoraId = registro['injetora_id'];
      final modeloId = registro['modelo_id'];
      if (injetoraId == null || modeloId == null) return;

      // Verifica se existe na nuvem e foi modificado desde o último sync
      final ultimoSync = await _lerUltimoSync();
      final existeNaNuvem = await _existeVinculoNaNuvemComId(
        tabela,
        injetoraId,
        modeloId,
        ultimoSync,
      );

      if (existeNaNuvem) {
        // Conflito: registro existe na nuvem e foi alterado desde o último sync.
        await _registrarConflito(tabela, '$injetoraId-$modeloId', registro);
        return;
      }

      final dadosParaNuvem = Map<String, dynamic>.from(registro)
        ..remove('sincronizado');

      try {
        await Supabase.instance.client.from(tabela).upsert([dadosParaNuvem],
            onConflict: 'injetora_id,modelo_id').timeout(_supabaseTimeout);

        final agora = DateTime.now().millisecondsSinceEpoch;
        final db = await DbService.instance.database;
        await db.update(
          tabela,
          {'sincronizado': 1, 'atualizado_em': agora},
          where: 'injetora_id = ? AND modelo_id = ?',
          whereArgs: [injetoraId, modeloId],
        );
      } on Exception catch (_) {
        rethrow;
      }
      return;
    }

    if (id == null) return;

    // Verifica se existe na nuvem e foi modificado desde o último sync
    final ultimoSync = await _lerUltimoSync();
    final existeNaNuvem = await _existeNaNuvemComId(tabela, id, ultimoSync);

    if (existeNaNuvem) {
      // Conflito: registro existe na nuvem e foi alterado desde o último sync.
      await _registrarConflito(tabela, id.toString(), registro);
      return;
    }

    // Remove campos internos locais antes de enviar
    final dadosParaNuvem = Map<String, dynamic>.from(registro)
      ..remove('sincronizado');

    try {
      await Supabase.instance.client
          .from(tabela)
          .upsert([dadosParaNuvem], onConflict: 'id').timeout(_supabaseTimeout);

      // Sucesso: marca como sincronizado localmente
      final agora = DateTime.now().millisecondsSinceEpoch;
      final db = await DbService.instance.database;
      await db.update(
        tabela,
        {'sincronizado': 1, 'atualizado_em': agora},
        where: 'id = ?',
        whereArgs: [id],
      );
    } on Exception catch (_) {
      // Falha de rede: deixa pendente (sincronizado = 0) para tentar depois
      rethrow;
    }
  }

  // Insere histórico na nuvem (sempre insere, nunca sobrescreve)
  Future<void> _inserirNuvemHistorico(Map<String, dynamic> registro) async {
    final id = registro['id'];
    if (id == null) return;

    final dadosParaNuvem = Map<String, dynamic>.from(registro)
      ..remove('sincronizado')
      ..remove('deletado_em');

    try {
      await Supabase.instance.client
          .from('historico')
          .insert([dadosParaNuvem]).timeout(_supabaseTimeout);

      final db = await DbService.instance.database;
      await db.update(
        'historico',
        {'sincronizado': 1},
        where: 'id = ?',
        whereArgs: [id],
      );
    } on Exception catch (_) {
      rethrow;
    }
  }

  // ============================================================================
  // ETAPA 2 - BAIXAR DADOS DA NUVEM PARA O LOCAL
  // ============================================================================
  Future<void> _baixarDados({required String nomeUsuario}) async {
    final db = await DbService.instance.database;
    final ultimoSync = await _lerUltimoSync();

    // Ordem respeitando chaves estrangeiras

    // --- Injetoras ---
    await _baixarTabela<Injetora>(
      tabela: 'injetoras',
      ultimoSync: ultimoSync,
      converter: (map) => Injetora.fromMap(map),
      inserirOuAtualizarLocal: (db, inv) => _aplicarInjetoraLocal(db, inv),
    );

    // --- Modelos ---
    await _baixarTabela<ModeloSapato>(
      tabela: 'modelos_sapato',
      ultimoSync: ultimoSync,
      converter: (map) => ModeloSapato.fromMap(map),
      inserirOuAtualizarLocal: (db, mod) => _aplicarModeloLocal(db, mod),
    );

    // --- Calcados ---
    await _baixarTabela<Calcado>(
      tabela: 'calcados',
      ultimoSync: ultimoSync,
      converter: (map) => Calcado.fromMap(map),
      inserirOuAtualizarLocal: (db, calc) => _aplicarCalcadoLocal(db, calc),
    );

    // --- Injetora_Modelos ---
    await _baixarInjetoraModelos(ultimoSync: ultimoSync, db: db);

    // --- Parametros ---
    await _baixarTabela<Parametro>(
      tabela: 'parametros',
      ultimoSync: ultimoSync,
      converter: (map) => Parametro.fromMap(map),
      inserirOuAtualizarLocal: (db, par) => _aplicarParametroLocal(db, par),
    );

    // --- Matriz de qualidade ---
    await _baixarTabela<RegistroMatriz>(
      tabela: 'matriz_qualidade',
      ultimoSync: ultimoSync,
      converter: (map) => RegistroMatriz.fromMap(map),
      inserirOuAtualizarLocal: (db, registro) =>
          _aplicarRegistroMatrizLocal(db, registro),
    );

    // --- Historico (só inserções, nunca sobrescreve) ---
    await _baixarHistorico(nomeUsuario: nomeUsuario, ultimoSync: ultimoSync);
  }

  // Busca registros na nuvem com atualizado_em maior que o último sync.
  Future<List<Map<String, dynamic>>> _buscarNuvemDesde(
    String tabela,
    int ultimoSync,
  ) async {
    final response = await Supabase.instance.client
        .from(tabela)
        .select('*')
        .gte('atualizado_em', ultimoSync)
        .order('atualizado_em')
        .timeout(_supabaseTimeout);
    return List<Map<String, dynamic>>.from(response);
  }

  Future<List<Map<String, dynamic>>> _buscarHistoricoDesde(
    int ultimoSync,
  ) async {
    final response = await Supabase.instance.client
        .from('historico')
        .select('*')
        .gte('data_hora', ultimoSync)
        .order('data_hora')
        .timeout(_supabaseTimeout);
    return List<Map<String, dynamic>>.from(response);
  }

  // Verifica se um registro com o id existe na nuvem e foi modificado desde o último sync.
  Future<bool> _existeNaNuvemComId(
      String tabela, dynamic id, int? ultimoSync) async {
    final query = Supabase.instance.client
        .from(tabela)
        .select('id, atualizado_em')
        .eq('id', id);

    if (ultimoSync != null) {
      query.gte('atualizado_em', ultimoSync);
    }

    final response = await query.timeout(_supabaseTimeout);
    return response.isNotEmpty;
  }

  // Verifica se um vínculo injetora_modelos existe na nuvem e foi modificado.
  Future<bool> _existeVinculoNaNuvemComId(String tabela, dynamic injetoraId,
      dynamic modeloId, int? ultimoSync) async {
    final query = Supabase.instance.client
        .from(tabela)
        .select('injetora_id, modelo_id, atualizado_em')
        .eq('injetora_id', injetoraId)
        .eq('modelo_id', modeloId);

    if (ultimoSync != null) {
      query.gte('atualizado_em', ultimoSync);
    }

    final response = await query.timeout(_supabaseTimeout);
    return response.isNotEmpty;
  }

  // Baixa vínculos injetora_modelos da nuvem.
  Future<void> _baixarInjetoraModelos({
    required int? ultimoSync,
    required Database db,
  }) async {
    try {
      final registros =
          await _buscarNuvemDesde('injetora_modelos', ultimoSync ?? 0);
      for (final remoto in registros) {
        final injetoraId = remoto['injetora_id'];
        final modeloId = remoto['modelo_id'];
        if (injetoraId == null || modeloId == null) continue;

        // Verifica se existe localmente pendente (conflito)
        final existeLocalPendente = await db.query(
          'injetora_modelos',
          where:
              'injetora_id = ? AND modelo_id = ? AND sincronizado = 0 AND deletado_em IS NULL',
          whereArgs: [injetoraId, modeloId],
        );
        if (existeLocalPendente.isNotEmpty) {
          await _registrarConflito(
            'injetora_modelos',
            '$injetoraId-$modeloId',
            remoto,
          );
          continue;
        }

        final existe = await db.query(
          'injetora_modelos',
          where: 'injetora_id = ? AND modelo_id = ?',
          whereArgs: [injetoraId, modeloId],
        );
        final atualizadoEm = remoto['atualizado_em'] != null
            ? (remoto['atualizado_em'] as num).toInt()
            : DateTime.now().millisecondsSinceEpoch;
        if (existe.isEmpty) {
          await db.insert('injetora_modelos', {
            ...remoto,
            'atualizado_em': atualizadoEm,
            'sincronizado': 1,
          });
        } else {
          await db.update(
            'injetora_modelos',
            {
              ...remoto,
              'atualizado_em': atualizadoEm,
              'sincronizado': 1,
            },
            where: 'injetora_id = ? AND modelo_id = ?',
            whereArgs: [injetoraId, modeloId],
          );
        }
      }
    } on Exception catch (_) {
      rethrow;
    }
  }

  // Lê o último sync salvo localmente.
  Future<int?> _lerUltimoSync() async {
    final valor = await DbService.instance.lerConfiguracao(_chaveUltimoSync);
    if (valor == null || valor.isEmpty) return null;
    return int.tryParse(valor);
  }

  // Registra um conflito na tabela local para revisão posterior.
  Future<void> _registrarConflito(
      String tabela, String registroId, Map<String, dynamic> valorLocal) async {
    final db = await DbService.instance.database;
    final id = _uuid.v4();
    await db.insert(
      'conflitos',
      {
        'id': id,
        'tabela': tabela,
        'registro_id': registroId,
        'valor_local': jsonEncode(valorLocal),
        'valor_nuvem': null,
        'criado_em': DateTime.now().millisecondsSinceEpoch,
        'deletado_em': null,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ============================================================================
  // APLICAÇÃO LOCAL DOS DADOS BAIXADOS
  // ============================================================================
  Future<void> _baixarTabela<T>({
    required String tabela,
    required int? ultimoSync,
    required T Function(Map<String, dynamic>) converter,
    required Future<void> Function(Database, T) inserirOuAtualizarLocal,
  }) async {
    try {
      final registros = await _buscarNuvemDesde(tabela, ultimoSync ?? 0);
      final db = await DbService.instance.database;
      for (final remoto in registros) {
        final id = remoto['id'];
        if (id == null) continue;

        // Verifica se existe localmente e foi modificado sem sincronizar (conflito)
        final existeLocalPendente = await db.query(
          tabela,
          where: 'id = ? AND sincronizado = 0 AND deletado_em IS NULL',
          whereArgs: [id],
        );
        if (existeLocalPendente.isNotEmpty) {
          await _registrarConflito(tabela, id.toString(), remoto);
          continue;
        }

        await inserirOuAtualizarLocal(db, converter(remoto));
      }
    } on Exception catch (_) {
      // Falha de rede: deixa pendente
      rethrow;
    }
  }

  Future<void> _aplicarInjetoraLocal(Database db, Injetora inv) async {
    final existe = await db.query(
      'injetoras',
      where: 'id = ?',
      whereArgs: [inv.id],
    );
    final atualizadoEm = inv.atualizadoEm?.millisecondsSinceEpoch ??
        DateTime.now().millisecondsSinceEpoch;
    if (existe.isEmpty) {
      await db.insert('injetoras', {
        ...inv.toMap(),
        'atualizado_em': atualizadoEm,
        'sincronizado': 1,
      });
    } else {
      await db.update(
        'injetoras',
        {
          ...inv.toMap(),
          'atualizado_em': atualizadoEm,
          'sincronizado': 1,
        },
        where: 'id = ?',
        whereArgs: [inv.id],
      );
    }
  }

  Future<void> _aplicarModeloLocal(Database db, ModeloSapato mod) async {
    final existe = await db.query(
      'modelos_sapato',
      where: 'id = ?',
      whereArgs: [mod.id],
    );
    final atualizadoEm = mod.atualizadoEm?.millisecondsSinceEpoch ??
        DateTime.now().millisecondsSinceEpoch;
    if (existe.isEmpty) {
      await db.insert('modelos_sapato', {
        ...mod.toMap(),
        'atualizado_em': atualizadoEm,
        'sincronizado': 1,
      });
    } else {
      await db.update(
        'modelos_sapato',
        {
          ...mod.toMap(),
          'atualizado_em': atualizadoEm,
          'sincronizado': 1,
        },
        where: 'id = ?',
        whereArgs: [mod.id],
      );
    }
  }

  Future<void> _aplicarCalcadoLocal(Database db, Calcado calc) async {
    final existe = await db.query(
      'calcados',
      where: 'id = ?',
      whereArgs: [calc.id],
    );
    final atualizadoEm = calc.atualizadoEm?.millisecondsSinceEpoch ??
        DateTime.now().millisecondsSinceEpoch;
    if (existe.isEmpty) {
      await db.insert('calcados', {
        ...calc.toMap(),
        'atualizado_em': atualizadoEm,
        'sincronizado': 1,
      });
    } else {
      await db.update(
        'calcados',
        {
          ...calc.toMap(),
          'atualizado_em': atualizadoEm,
          'sincronizado': 1,
        },
        where: 'id = ?',
        whereArgs: [calc.id],
      );
    }
  }

  Future<void> _aplicarParametroLocal(Database db, Parametro par) async {
    final existe = await db.query(
      'parametros',
      where: 'id = ?',
      whereArgs: [par.id],
    );
    final atualizadoEm = par.atualizadoEm?.millisecondsSinceEpoch ??
        DateTime.now().millisecondsSinceEpoch;
    if (existe.isEmpty) {
      await db.insert('parametros', {
        ...par.toMap(),
        'atualizado_em': atualizadoEm,
        'sincronizado': 1,
      });
    } else {
      await db.update(
        'parametros',
        {
          ...par.toMap(),
          'atualizado_em': atualizadoEm,
          'sincronizado': 1,
        },
        where: 'id = ?',
        whereArgs: [par.id],
      );
    }
  }

  Future<void> _aplicarRegistroMatrizLocal(
    Database db,
    RegistroMatriz registro,
  ) async {
    final existe = await db.query(
      'matriz_qualidade',
      where: 'id = ?',
      whereArgs: [registro.id],
    );
    final dados = {
      ...registro.toMap(),
      'atualizado_em': registro.atualizadoEm.millisecondsSinceEpoch,
      'sincronizado': 1,
      'deletado_em': registro.deletadoEm?.millisecondsSinceEpoch,
    };
    if (existe.isEmpty) {
      await db.insert('matriz_qualidade', dados);
    } else {
      await db.update(
        'matriz_qualidade',
        dados,
        where: 'id = ?',
        whereArgs: [registro.id],
      );
    }
  }

  // Baixa histórico: só insere, nunca sobrescreve.
  Future<void> _baixarHistorico({
    required String nomeUsuario,
    required int? ultimoSync,
  }) async {
    try {
      final registros = await _buscarHistoricoDesde(ultimoSync ?? 0);
      final db = await DbService.instance.database;
      for (final remoto in registros) {
        final id = remoto['id'];
        if (id == null) continue;

        final existe = await db.query(
          'historico',
          where: 'id = ?',
          whereArgs: [id],
        );
        if (existe.isEmpty) {
          await db.insert('historico', {
            ...remoto,
            'sincronizado': 1,
          });
        }
      }
    } on Exception catch (_) {
      rethrow;
    }
  }
}
