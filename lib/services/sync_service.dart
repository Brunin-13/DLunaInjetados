import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../models/calcado.dart';
import '../models/aquecimento_modelo.dart';
import '../models/material_modelo.dart';
import '../models/configuracao_injecao.dart';
import '../models/configuracao_geral.dart';
import '../models/parametro.dart';
import '../models/registro_matriz.dart';
import '../models/matriz.dart';
import '../models/observacao.dart';
import '../models/categoria_material.dart';
import '../models/historico.dart';
import '../utils/log_seguro.dart';
import 'db_service.dart';
import 'retencao_service.dart';

// Timeout de 10 segundos nas chamadas ao Supabase.
const Duration _supabaseTimeout = Duration(seconds: 10);

const _uuid = Uuid();

const _tabelasSincronizaveis = {
  'injetoras',
  'modelos_sapato',
  'calcados',
  'injetora_modelos',
  'parametros',
  'materiais',
  'aquecimentos_modelo',
  'configuracoes_injecao',
  'configuracao_geral',
  'matriz_qualidade',
  'matrizes',
  'observacoes',
  'categorias_material',
  'subcategorias_material',
  'materias_disponiveis',
};

class SyncService {
  SyncService._privateConstructor();
  static final SyncService instance = SyncService._privateConstructor();

  /// Incrementado sempre que uma sincronização trouxe mudanças da nuvem.
  /// As telas abertas escutam este aviso e recarregam a lista na hora.
  static final ValueNotifier<int> revisaoDados = ValueNotifier<int>(0);

  /// Última sincronização concluída com sucesso, se já houve alguma.
  Future<DateTime?> ultimaSincronizacao() async {
    final valor = await DbService.instance.lerConfiguracao(_chaveUltimoSync);
    final milissegundos = int.tryParse(valor ?? '');
    if (milissegundos == null || milissegundos <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(milissegundos);
  }

  /// Quantidade de registros locais aguardando envio para a nuvem.
  Future<int> contarPendencias() async {
    final db = await DbService.instance.database;
    var total = 0;
    for (final tabela in _tabelasSincronizaveis) {
      final linhas = await db.rawQuery(
        'SELECT COUNT(*) AS total FROM $tabela '
        'WHERE sincronizado = 0 OR deletado_em IS NOT NULL',
      );
      total += (linhas.first['total'] as num?)?.toInt() ?? 0;
    }
    // O histórico usa outra regra: exclusões não são enviadas.
    final historico = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM historico '
      'WHERE sincronizado = 0 AND deletado_em IS NULL',
    );
    total += (historico.first['total'] as num?)?.toInt() ?? 0;
    for (final tabela in const [
      'observacao_votos_pendentes',
      'observacao_comentarios_pendentes',
      'observacao_comentarios_removidos',
    ]) {
      final linhas = await db.rawQuery('SELECT COUNT(*) AS total FROM $tabela');
      total += (linhas.first['total'] as num?)?.toInt() ?? 0;
    }
    return total;
  }

  /// Quantidade de conflitos de sincronização aguardando decisão.
  Future<int> contarConflitos() async {
    final db = await DbService.instance.database;
    final linhas = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM conflitos WHERE deletado_em IS NULL',
    );
    return (linhas.first['total'] as num?)?.toInt() ?? 0;
  }

  bool _alterouDadosLocais = false;

  // Chave usada na tabela configuracao para guardar o último sync.
  static const String _chaveUltimoSync = 'ultimo_sync';

  /// Marcador usado enquanto registros vindos da nuvem são gravados.
  ///
  /// O gatilho local de criador ignora esse período: sem isso, o primeiro
  /// aparelho que baixasse a fábrica apareceria como dono de todos os dados.
  static const String _chaveAplicandoNuvem = 'aplicando_nuvem';

  // Marca que a carga completa (com banco local vazio) já foi tentada.
  static const String _chaveCargaCompleta = 'carga_completa_feita';

  // Versão do mecanismo de download. Subir força uma carga completa única, que
  // recupera linhas que versões antigas perdiam (limite de 1000 do Supabase).
  static const String _chaveVersaoSync = 'sync_versao';
  static const int _versaoSync = 2;

  // O carimbo de tempo dos registros é gerado no relógio de cada aparelho.
  // Uma margem generosa evita perder mudanças feitas por aparelhos com relógio
  // atrasado. O custo é baixar de novo alguns registros já conhecidos, que o
  // `_mesmoConteudo` descarta sem regravar.
  static const Duration _margemRelogioSync = Duration(minutes: 10);

  // Tamanho de cada página ao baixar da nuvem. O Supabase devolve no máximo
  // 1000 linhas por consulta; paginar evita perder registros em silêncio.
  static const int _tamanhoPaginaNuvem = 500;

  // ============================================================================
  // SINCRONIZAÇÃO COMPLETA (duas etapas)
  // Ordem respeita as relações entre tabelas locais e remotas.
  // ============================================================================
  Future<Map<String, dynamic>>? _sincronizacaoEmAndamento;

  Future<Map<String, dynamic>> sincronizar({required String nomeUsuario}) {
    // Evita duas sincronizações ao mesmo tempo (por exemplo, o timer de 30 s
    // disparando enquanto o formulário salva e chama a sincronização).
    final emAndamento = _sincronizacaoEmAndamento;
    if (emAndamento != null) return emAndamento;

    final execucao = _executarSincronizacao(nomeUsuario: nomeUsuario);
    _sincronizacaoEmAndamento = execucao;
    unawaited(
      execucao.whenComplete(() {
        if (identical(_sincronizacaoEmAndamento, execucao)) {
          _sincronizacaoEmAndamento = null;
        }
      }),
    );
    return execucao;
  }

  Future<Map<String, dynamic>> _executarSincronizacao({
    required String nomeUsuario,
  }) async {
    try {
      // Etapa 1: enviar dados locais pendentes para a nuvem
      await _enviarDados();

      // Etapa 2: baixar dados da nuvem para o local
      await _baixarDados(nomeUsuario: nomeUsuario);

      // A carga completa só é marcada depois de concluída; se a rede cair no
      // meio, a próxima sincronização tenta baixar tudo de novo.
      if (_cargaCompletaPendente) {
        _cargaCompletaPendente = false;
        await DbService.instance.salvarConfiguracao(
          _chaveCargaCompleta,
          '${DateTime.now().millisecondsSinceEpoch}',
        );
        await DbService.instance.salvarConfiguracao(
          _chaveVersaoSync,
          '$_versaoSync',
        );
      }

      if (_alterouDadosLocais) {
        revisaoDados.value++;
      }

      // Etapa 3: verificar na nuvem e remover do aparelho apenas o que já foi
      // confirmado e não é mais necessário (excluídos, histórico antigo...).
      await _limparDadosConfirmados();

      // Etapa 4: apagar de vez da nuvem as exclusões antigas. Desativado de
      // propósito: um aparelho que ficou muito tempo sem internet ainda tem o
      // registro ativo no banco local e, sem o aviso de exclusão na nuvem, o
      // enviaria de volta (ressuscitando o registro). O aviso é pequeno e fica
      // guardado; a limpeza manual continua disponível em `limparExclusoesAgora`.

      // Atualiza o carimbo de último sync (com margem para diferenças de
      // relógio entre aparelhos).
      final agora =
          DateTime.now().millisecondsSinceEpoch -
          _margemRelogioSync.inMilliseconds;
      await DbService.instance.salvarConfiguracao(
        _chaveUltimoSync,
        agora.toString(),
      );

      final db = await DbService.instance.database;
      final conflitosPendentes = await db.query(
        'conflitos',
        columns: ['id'],
        where: 'deletado_em IS NULL',
      );
      final quantidadeConflitos = conflitosPendentes.length;
      return {
        'sucesso': true,
        'conflitos': quantidadeConflitos,
        'mensagem': quantidadeConflitos == 0
            ? 'Sincronizado com sucesso'
            : 'Sincronização parcial: $quantidadeConflitos conflito(s) '
                  'aguardando resolução',
      };
    } on Exception catch (e) {
      LogSeguro.erro('Sincronização pendente', e);
      return {'sucesso': false, 'mensagem': _mensagemFalha(e)};
    } catch (e) {
      LogSeguro.erro('Sincronização pendente', e);
      return {'sucesso': false, 'mensagem': _mensagemFalha(e)};
    }
  }

  // Mensagem amigável: o detalhe técnico fica apenas no log do aparelho.
  String _mensagemFalha(Object erro) {
    final texto = erro.toString().toLowerCase();
    if (texto.contains('pares_por_hora') ||
        (texto.contains('column') && texto.contains('does not exist'))) {
      return 'Banco de dados desatualizado: execute a migração de Pares por '
          'hora no Supabase';
    }
    final semConexao =
        texto.contains('socketexception') ||
        texto.contains('clientexception') ||
        texto.contains('failed host lookup') ||
        texto.contains('timeout') ||
        texto.contains('timed out') ||
        texto.contains('network') ||
        texto.contains('connection') ||
        texto.contains('internet');
    return semConexao ? 'Sem conexão' : 'Não foi possível sincronizar agora';
  }

  // ============================================================================
  // ETAPA 1 - ENVIAR DADOS LOCAIS PARA A NUVEM
  // ============================================================================
  Future<void> _enviarDados() async {
    final db = await DbService.instance.database;

    // Se nada mudou no aparelho, evita as consultas de envio. O download
    // continua acontecendo para receber alterações de outros aparelhos.
    if (!await _temDadosPendentes(db)) return;

    // --- Injetoras ---
    final injetorasPendentes = await db.query(
      'injetoras',
      where: 'sincronizado = 0 OR deletado_em IS NOT NULL',
    );
    for (final inv in injetorasPendentes) {
      await _enviarRegistro('injetoras', inv);
    }

    // --- Modelos ---
    final modelosPendentes = await db.query(
      'modelos_sapato',
      where: 'sincronizado = 0 OR deletado_em IS NOT NULL',
    );
    for (final mod in modelosPendentes) {
      await _enviarRegistro('modelos_sapato', mod);
    }

    // --- Materiais por modelo ---
    final materiaisPendentes = await db.query(
      'materiais',
      where: 'sincronizado = 0 OR deletado_em IS NOT NULL',
    );
    for (final material in materiaisPendentes) {
      await _enviarRegistro('materiais', material);
    }

    // --- Calcados ---
    final calcadosPendentes = await db.query(
      'calcados',
      where: 'sincronizado = 0 OR deletado_em IS NOT NULL',
    );
    for (final calc in calcadosPendentes) {
      await _enviarRegistro('calcados', calc);
    }

    // --- Matrizes por modelo ---
    final matrizesPendentes = await db.query(
      'matrizes',
      where: 'sincronizado = 0 OR deletado_em IS NOT NULL',
    );
    for (final matriz in matrizesPendentes) {
      await _enviarRegistro('matrizes', matriz);
    }

    // --- Injetora_Modelos ---
    final vinculosPendentes = await db.query(
      'injetora_modelos',
      where: 'sincronizado = 0 OR deletado_em IS NOT NULL',
    );
    for (final vinc in vinculosPendentes) {
      await _enviarRegistro('injetora_modelos', vinc);
    }

    // --- Configurações por injetora e modelo ---
    final configuracoesPendentes = await db.query(
      'configuracoes_injecao',
      where: 'sincronizado = 0 OR deletado_em IS NOT NULL',
    );
    for (final configuracao in configuracoesPendentes) {
      await _enviarRegistro('configuracoes_injecao', configuracao);
    }

    // --- Ficha geral de parâmetros personalizados ---
    final configuracaoGeralPendente = await db.query(
      'configuracao_geral',
      where: 'sincronizado = 0 OR deletado_em IS NOT NULL',
    );
    for (final configuracao in configuracaoGeralPendente) {
      await _enviarRegistro('configuracao_geral', configuracao);
    }

    // --- Aquecimento por injetora e modelo ---
    final aquecimentosPendentes = await db.query(
      'aquecimentos_modelo',
      where: 'sincronizado = 0 OR deletado_em IS NOT NULL',
    );
    for (final aquecimento in aquecimentosPendentes) {
      await _enviarRegistro('aquecimentos_modelo', aquecimento);
    }

    // --- Parametros ---
    final parametrosPendentes = await db.query(
      'parametros',
      where: 'sincronizado = 0 OR deletado_em IS NOT NULL',
    );
    for (final par in parametrosPendentes) {
      await _enviarRegistro('parametros', par);
    }

    // --- Matriz de qualidade ---
    final matrizPendente = await db.query(
      'matriz_qualidade',
      where: 'sincronizado = 0 OR deletado_em IS NOT NULL',
    );
    for (final registro in matrizPendente) {
      await _enviarRegistro('matriz_qualidade', registro);
    }

    // --- Observações do mural ---
    final observacoesPendentes = await db.query(
      'observacoes',
      where: 'sincronizado = 0 OR deletado_em IS NOT NULL',
    );
    for (final observacao in observacoesPendentes) {
      await _enviarRegistro('observacoes', observacao);
    }

    // Votos e comentários vão por RPC, com autor carimbado no servidor.
    await _sincronizarAcoesMural(db);

    // --- Categorias de materiais ---
    final categoriasPendentes = await db.query(
      'categorias_material',
      where: 'sincronizado = 0 OR deletado_em IS NOT NULL',
    );
    for (final categoria in categoriasPendentes) {
      await _enviarRegistro('categorias_material', categoria);
    }
    final subcategoriasPendentes = await db.query(
      'subcategorias_material',
      where: 'sincronizado = 0 OR deletado_em IS NOT NULL',
    );
    for (final subcategoria in subcategoriasPendentes) {
      await _enviarRegistro('subcategorias_material', subcategoria);
    }
    final materiasPendentes = await db.query(
      'materias_disponiveis',
      where: 'sincronizado = 0 OR deletado_em IS NOT NULL',
    );
    for (final materia in materiasPendentes) {
      await _enviarRegistro('materias_disponiveis', materia);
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

  /// Verifica em uma única consulta se alguma tabela tem dados para enviar.
  Future<bool> _temDadosPendentes(Database db) async {
    final resultado = await db.rawQuery('''
      SELECT
        EXISTS(SELECT 1 FROM injetoras WHERE sincronizado = 0 OR deletado_em IS NOT NULL) OR
        EXISTS(SELECT 1 FROM modelos_sapato WHERE sincronizado = 0 OR deletado_em IS NOT NULL) OR
        EXISTS(SELECT 1 FROM materiais WHERE sincronizado = 0 OR deletado_em IS NOT NULL) OR
        EXISTS(SELECT 1 FROM calcados WHERE sincronizado = 0 OR deletado_em IS NOT NULL) OR
        EXISTS(SELECT 1 FROM matrizes WHERE sincronizado = 0 OR deletado_em IS NOT NULL) OR
        EXISTS(SELECT 1 FROM injetora_modelos WHERE sincronizado = 0 OR deletado_em IS NOT NULL) OR
        EXISTS(SELECT 1 FROM configuracoes_injecao WHERE sincronizado = 0 OR deletado_em IS NOT NULL) OR
        EXISTS(SELECT 1 FROM configuracao_geral WHERE sincronizado = 0 OR deletado_em IS NOT NULL) OR
        EXISTS(SELECT 1 FROM aquecimentos_modelo WHERE sincronizado = 0 OR deletado_em IS NOT NULL) OR
        EXISTS(SELECT 1 FROM parametros WHERE sincronizado = 0 OR deletado_em IS NOT NULL) OR
        EXISTS(SELECT 1 FROM matriz_qualidade WHERE sincronizado = 0 OR deletado_em IS NOT NULL) OR
        EXISTS(SELECT 1 FROM observacoes WHERE sincronizado = 0 OR deletado_em IS NOT NULL) OR
        EXISTS(SELECT 1 FROM categorias_material WHERE sincronizado = 0 OR deletado_em IS NOT NULL) OR
        EXISTS(SELECT 1 FROM subcategorias_material WHERE sincronizado = 0 OR deletado_em IS NOT NULL) OR
        EXISTS(SELECT 1 FROM materias_disponiveis WHERE sincronizado = 0 OR deletado_em IS NOT NULL) OR
        EXISTS(
          SELECT 1 FROM historico
          WHERE sincronizado = 0 AND deletado_em IS NULL
        ) OR
        EXISTS(SELECT 1 FROM observacao_votos_pendentes) OR
        EXISTS(SELECT 1 FROM observacao_comentarios_pendentes) OR
        EXISTS(SELECT 1 FROM observacao_comentarios_removidos) AS pendente
    ''');
    return resultado.first['pendente'] == 1;
  }

  /// Envia um registro e segue adiante quando o problema é o formato dele.
  ///
  /// Um único registro inválido (coluna que não existe na nuvem, valor fora de
  /// uma constraint, etc.) travava a sincronização inteira: o download nunca
  /// rodava e o app ficava vazio. Falhas de rede/permissão continuam subindo
  /// para a tela de status.
  Future<void> _enviarRegistro(
    String tabela,
    Map<String, dynamic> registro,
  ) async {
    try {
      await _upsertNuvem(tabela, registro);
    } on PostgrestException catch (erro) {
      final codigo = erro.code ?? '';
      final dadoInvalido =
          codigo.startsWith('22') ||
          codigo.startsWith('23') ||
          codigo == 'PGRST204' ||
          erro.message.toLowerCase().contains('does not exist');
      if (!dadoInvalido) rethrow;
      LogSeguro.erro('Registro não enviado ()', erro);
    }
  }

  // Upsert genérico em nuvem.
  Future<void> _upsertNuvem(
    String tabela,
    Map<String, dynamic> registro, {
    bool forcar = false,
  }) async {
    final id = registro['id'];
    final db = await DbService.instance.database;

    // Para injetora_modelos, a chave composta é (injetora_id, modelo_id)
    if (tabela == 'injetora_modelos') {
      final injetoraId = registro['injetora_id'];
      final modeloId = registro['modelo_id'];
      if (injetoraId == null || modeloId == null) return;
      final registroId = '$injetoraId-$modeloId';

      if (!forcar && registro['deletado_em'] == null) {
        final conflitoExistente = await _buscarConflitoAtivo(
          tabela,
          registroId,
        );
        final remoto = await _buscarVinculoNuvem(injetoraId, modeloId);
        if (remoto != null) {
          if (_mesmoConteudo(registro, remoto)) {
            await _marcarVinculoSincronizado(
              db,
              injetoraId,
              modeloId,
              remoto['atualizado_em'],
            );
            await _resolverConflitosAtivos(tabela, registroId);
            return;
          }

          if (!_localMaisRecente(registro, remoto)) {
            final ultimoSync = await _lerUltimoSync();
            if (conflitoExistente != null ||
                _atualizadoDesdeUltimoSync(remoto, ultimoSync)) {
              await _registrarConflito(
                tabela,
                registroId,
                valorLocal: registro,
                valorNuvem: remoto,
              );
              return;
            }
          }
        } else if (conflitoExistente != null) {
          await _resolverConflitosAtivos(tabela, registroId);
        }
      }

      final dadosParaNuvem = Map<String, dynamic>.from(registro)
        ..remove('sincronizado')
        ..remove('criado_por');

      try {
        await Supabase.instance.client
            .from(tabela)
            .upsert([dadosParaNuvem], onConflict: 'injetora_id,modelo_id')
            .timeout(_supabaseTimeout);

        // Mantém o carimbo enviado. Trocar por "agora" fazia o aparelho achar
        // que era dono de uma alteração mais nova do que a da nuvem.
        final dadosSync = <String, dynamic>{'sincronizado': 1};
        final atualizadoEm = registro['atualizado_em'];
        if (atualizadoEm is num) {
          dadosSync['atualizado_em'] = atualizadoEm.toInt();
        }
        await db.update(
          tabela,
          dadosSync,
          where: 'injetora_id = ? AND modelo_id = ?',
          whereArgs: [injetoraId, modeloId],
        );
        await _resolverConflitosAtivos(tabela, registroId);
      } on Exception catch (_) {
        rethrow;
      }
      return;
    }

    if (id == null) return;

    final registroId = id.toString();
    if (!forcar && registro['deletado_em'] == null) {
      final conflitoExistente = await _buscarConflitoAtivo(tabela, registroId);
      final remoto = await _buscarRegistroNuvem(tabela, id);
      if (remoto != null) {
        if (_mesmoConteudo(registro, remoto)) {
          await _marcarRegistroSincronizado(
            db,
            tabela,
            id,
            remoto['atualizado_em'],
          );
          await _resolverConflitosAtivos(tabela, registroId);
          return;
        }

        final ultimoSync = await _lerUltimoSync();
        if (!_localMaisRecente(registro, remoto) &&
            (conflitoExistente != null ||
                _atualizadoDesdeUltimoSync(remoto, ultimoSync))) {
          await _registrarConflito(
            tabela,
            registroId,
            valorLocal: registro,
            valorNuvem: remoto,
          );
          return;
        }
      } else if (conflitoExistente != null) {
        await _resolverConflitosAtivos(tabela, registroId);
      }
    }

    // Remove campos internos locais antes de enviar. `criado_por` é carimbado
    // pelo banco (trigger com `auth.uid()`), então nunca sai do aparelho.
    final dadosParaNuvem = Map<String, dynamic>.from(registro)
      ..remove('sincronizado')
      ..remove('criado_por');

    // Votos e comentários não vão no JSON da anotação: o servidor os grava em
    // tabela própria, com autor, pelas RPCs de `_sincronizarAcoesMural`.
    if (tabela == 'observacoes') {
      dadosParaNuvem
        ..remove('votos_usuarios')
        ..remove('votos_positivos')
        ..remove('votos_negativos')
        ..remove('comentarios');
    }

    try {
      Future<void> enviar(Map<String, dynamic> dados) {
        return Supabase.instance.client
            .from(tabela)
            .upsert([dados], onConflict: 'id')
            .timeout(_supabaseTimeout);
      }

      await enviar(dadosParaNuvem);

      // Sucesso: marca como sincronizado localmente e mantém o carimbo que foi
      // para a nuvem (não o horário do envio).
      final dadosSync = <String, dynamic>{'sincronizado': 1};
      final atualizadoEm = registro['atualizado_em'];
      if (atualizadoEm is num) {
        dadosSync['atualizado_em'] = atualizadoEm.toInt();
      }
      await db.update(tabela, dadosSync, where: 'id = ?', whereArgs: [id]);
      await _resolverConflitosAtivos(tabela, registroId);
    } on Exception catch (_) {
      // Falha de rede: deixa pendente (sincronizado = 0) para tentar depois
      rethrow;
    }
  }

  /// Envia votos e comentários pendentes pelas RPCs que carimbam o autor.
  ///
  /// A fila local continua valendo offline. Cada item só sai quando o servidor
  /// confirma; erro definitivo (anotação apagada, comentário que não é seu) sai
  /// também, para não travar a sincronização para sempre.
  Future<void> _sincronizarAcoesMural(Database db) async {
    final cliente = Supabase.instance.client;

    final votos = await db.query('observacao_votos_pendentes');
    for (final voto in votos) {
      final id = voto['observacao_id']?.toString() ?? '';
      if (id.isEmpty) {
        await db.delete('observacao_votos_pendentes');
        continue;
      }
      try {
        await cliente
            .rpc(
              'votar_observacao',
              params: {
                'p_id': id,
                'p_voto': (voto['voto'] as num?)?.toInt() ?? 0,
              },
            )
            .timeout(_supabaseTimeout);
        await db.delete(
          'observacao_votos_pendentes',
          where: 'observacao_id = ?',
          whereArgs: [id],
        );
      } on PostgrestException catch (erro) {
        if (_funcaoMuralAusente(erro)) return;
        if (erro.code == '22023') {
          // A anotação não existe mais na nuvem.
          await db.delete(
            'observacao_votos_pendentes',
            where: 'observacao_id = ?',
            whereArgs: [id],
          );
          continue;
        }
        rethrow;
      }
    }

    final comentarios = await db.query('observacao_comentarios_pendentes');
    for (final comentario in comentarios) {
      final observacaoId = comentario['observacao_id']?.toString() ?? '';
      final comentarioId = comentario['comentario_id']?.toString() ?? '';
      if (observacaoId.isEmpty || comentarioId.isEmpty) {
        await db.delete('observacao_comentarios_pendentes');
        continue;
      }
      try {
        await cliente
            .rpc(
              'comentar_observacao',
              params: {
                'p_id': observacaoId,
                'p_comentario_id': comentarioId,
                'p_texto': comentario['texto']?.toString() ?? '',
              },
            )
            .timeout(_supabaseTimeout);
        await db.delete(
          'observacao_comentarios_pendentes',
          where: 'observacao_id = ? AND comentario_id = ?',
          whereArgs: [observacaoId, comentarioId],
        );
      } on PostgrestException catch (erro) {
        if (_funcaoMuralAusente(erro)) return;
        if (erro.code == '22023') {
          await db.delete(
            'observacao_comentarios_pendentes',
            where: 'observacao_id = ? AND comentario_id = ?',
            whereArgs: [observacaoId, comentarioId],
          );
          continue;
        }
        rethrow;
      }
    }

    final removidos = await db.query('observacao_comentarios_removidos');
    for (final comentario in removidos) {
      final observacaoId = comentario['observacao_id']?.toString() ?? '';
      final comentarioId = comentario['comentario_id']?.toString() ?? '';
      if (observacaoId.isEmpty || comentarioId.isEmpty) {
        await db.delete('observacao_comentarios_removidos');
        continue;
      }
      try {
        await cliente
            .rpc(
              'excluir_comentario',
              params: {'p_id': observacaoId, 'p_comentario_id': comentarioId},
            )
            .timeout(_supabaseTimeout);
        await db.delete(
          'observacao_comentarios_removidos',
          where: 'observacao_id = ? AND comentario_id = ?',
          whereArgs: [observacaoId, comentarioId],
        );
      } on PostgrestException catch (erro) {
        if (_funcaoMuralAusente(erro)) return;
        if (erro.code == '22023' || erro.code == '42501') {
          // Já não existe ou não é seu: insistir não muda o resultado.
          await db.delete(
            'observacao_comentarios_removidos',
            where: 'observacao_id = ? AND comentario_id = ?',
            whereArgs: [observacaoId, comentarioId],
          );
          continue;
        }
        rethrow;
      }
    }
  }

  /// A migration 20261218 ainda não foi executada no Supabase.
  bool _funcaoMuralAusente(PostgrestException erro) {
    final texto = erro.message.toLowerCase();
    return erro.code == 'PGRST202' ||
        erro.code == 'PGRST205' ||
        erro.code == '42883' ||
        erro.code == '42P01' ||
        texto.contains('could not find the function') ||
        texto.contains('does not exist');
  }

  Future<void> resolverConflito(String conflitoId, String acao) async {
    final db = await DbService.instance.database;
    final conflitos = await db.query(
      'conflitos',
      where: 'id = ? AND deletado_em IS NULL',
      whereArgs: [conflitoId],
      limit: 1,
    );
    if (conflitos.isEmpty) {
      throw StateError('O conflito não existe ou já foi resolvido.');
    }

    final conflito = conflitos.first;
    final tabela = conflito['tabela'] as String;
    final registroId = conflito['registro_id'] as String;
    final agora = DateTime.now().millisecondsSinceEpoch;

    if (acao == 'ignorar') {
      final valorLocal = conflito['valor_local'] as String?;
      final dadosLocais = valorLocal == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(valorLocal));
      await _marcarRegistroResolvido(db, tabela, registroId, dadosLocais);
    } else {
      final campo = acao == 'manter_local'
          ? 'valor_local'
          : acao == 'manter_nuvem'
          ? 'valor_nuvem'
          : null;
      if (campo == null) {
        throw ArgumentError.value(acao, 'acao');
      }

      final json = conflito[campo] as String?;
      if (json == null) {
        throw StateError('A versão escolhida não está disponível.');
      }
      final dados = Map<String, dynamic>.from(jsonDecode(json));

      if (acao == 'manter_local') {
        dados['atualizado_em'] = agora;
        dados['sincronizado'] = 0;
        await _upsertNuvem(tabela, dados, forcar: true);
        await _aplicarVersaoNuvemLocal(db, tabela, registroId, dados);
      } else {
        await _aplicarVersaoNuvemLocal(db, tabela, registroId, dados);
      }
    }

    await db.update(
      'conflitos',
      {'deletado_em': agora},
      where: 'id = ?',
      whereArgs: [conflitoId],
    );
  }

  /// Fecha de uma vez todos os avisos de conflito sem alterar os dados do
  /// aparelho nem da nuvem.
  ///
  /// Apenas apagar o aviso não bastava: o registro local continuava pendente e
  /// o conflito voltava na sincronização seguinte. Agora o registro é marcado
  /// como sincronizado; na próxima vez que a nuvem mudar, a versão dela entra.
  Future<int> limparTodosConflitos() async {
    final db = await DbService.instance.database;
    final abertos = await db.query('conflitos', where: 'deletado_em IS NULL');
    for (final conflito in abertos) {
      try {
        final tabela = conflito['tabela'] as String;
        final registroId = conflito['registro_id'] as String;
        final json =
            (conflito['valor_nuvem'] as String?) ??
            (conflito['valor_local'] as String?);
        final dados = <String, dynamic>{};
        if (json != null) {
          final decodificado = jsonDecode(json);
          if (decodificado is Map) {
            dados.addAll(Map<String, dynamic>.from(decodificado));
          }
        }
        await _marcarRegistroResolvido(db, tabela, registroId, dados);
      } catch (erro) {
        // Um aviso quebrado não pode impedir de fechar os demais.
        LogSeguro.erro('Conflito não fechado', erro);
      }
    }

    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update('conflitos', {
      'deletado_em': agora,
    }, where: 'deletado_em IS NULL');
  }

  Future<void> _aplicarVersaoNuvemLocal(
    Database db,
    String tabela,
    String registroId,
    Map<String, dynamic> dados,
  ) async {
    if (!_tabelasSincronizaveis.contains(tabela)) {
      throw ArgumentError.value(tabela, 'tabela');
    }

    final colunas = await db.rawQuery('PRAGMA table_info($tabela)');
    final nomesColunas = colunas
        .map((coluna) => coluna['name'] as String)
        .toSet();
    final dadosLocais = Map<String, dynamic>.fromEntries(
      dados.entries.where((entrada) => nomesColunas.contains(entrada.key)),
    );
    dadosLocais['sincronizado'] = 1;
    dadosLocais['atualizado_em'] ??= DateTime.now().millisecondsSinceEpoch;
    if (nomesColunas.contains('criado_por') &&
        !dadosLocais.containsKey('criado_por')) {
      // Registro antigo da nuvem, sem dono: fica sem dono também aqui em vez
      // de atribuir a quem apenas resolveu o conflito.
      dadosLocais['criado_por'] = '';
    }

    String where;
    List<Object?> whereArgs;
    if (tabela == 'injetora_modelos') {
      final injetoraId = dadosLocais['injetora_id'];
      final modeloId = dadosLocais['modelo_id'];
      if (injetoraId == null || modeloId == null) {
        throw const FormatException('Vínculo de máquina e modelo incompleto.');
      }
      where = 'injetora_id = ? AND modelo_id = ?';
      whereArgs = [injetoraId, modeloId];
    } else {
      dadosLocais['id'] ??= registroId;
      where = 'id = ?';
      whereArgs = [registroId];
    }

    final atualizados = await db.update(
      tabela,
      dadosLocais,
      where: where,
      whereArgs: whereArgs,
    );
    if (atualizados == 0) {
      await db.insert(
        tabela,
        dadosLocais,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await _resolverConflitosAtivos(tabela, registroId);
  }

  Future<void> _marcarRegistroResolvido(
    Database db,
    String tabela,
    String registroId,
    Map<String, dynamic> dados,
  ) async {
    if (!_tabelasSincronizaveis.contains(tabela)) {
      throw ArgumentError.value(tabela, 'tabela');
    }
    if (dados.isEmpty) return;
    if (tabela == 'injetora_modelos') {
      final injetoraId = dados['injetora_id'];
      final modeloId = dados['modelo_id'];
      if (injetoraId == null || modeloId == null) {
        throw const FormatException('Vínculo de máquina e modelo incompleto.');
      }
      await db.update(
        tabela,
        {'sincronizado': 1},
        where: 'injetora_id = ? AND modelo_id = ?',
        whereArgs: [injetoraId, modeloId],
      );
      return;
    }
    await db.update(
      tabela,
      {'sincronizado': 1},
      where: 'id = ?',
      whereArgs: [registroId],
    );
  }

  // Insere histórico na nuvem (sempre insere, nunca sobrescreve)
  Future<void> _inserirNuvemHistorico(Map<String, dynamic> registro) async {
    final id = registro['id'];
    if (id == null) return;

    final dadosParaNuvem = Map<String, dynamic>.from(registro)
      ..remove('sincronizado')
      ..remove('deletado_em');

    // Registros antigos (ou servidor sem a migration de presença) não têm
    // autor. Enviar `usuario_id: null` não ajuda e quebra a coluna ausente.
    if (dadosParaNuvem['usuario_id'] == null) {
      dadosParaNuvem.remove('usuario_id');
    }

    Future<void> inserir() async {
      await Supabase.instance.client
          .from('historico')
          .insert([dadosParaNuvem])
          .timeout(_supabaseTimeout);
    }

    try {
      await inserir();
    } on PostgrestException catch (erro) {
      if (erro.code == '42703' || erro.code == 'PGRST204') {
        // O Supabase ainda não tem `usuario_id`: envia sem o autor.
        dadosParaNuvem.remove('usuario_id');
        try {
          await inserir();
        } on PostgrestException catch (erro2) {
          if (erro2.code == '23505' || _ehDuplicataHistorico(erro2)) {
            // Já existe na nuvem: pode ser ignorado.
          } else {
            rethrow;
          }
        }
      } else if (erro.code == '23505' || _ehDuplicataHistorico(erro)) {
        // O registro já existe na nuvem (reenvio após timeout/falha local).
        // Histórico é append-only, então o duplicado pode ser ignorado.
      } else {
        rethrow;
      }
    }

    final db = await DbService.instance.database;
    await db.update(
      'historico',
      {'sincronizado': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  bool _ehDuplicataHistorico(PostgrestException erro) {
    final texto = '${erro.code ?? ''} ${erro.message} ${erro.details ?? ''}'
        .toLowerCase();
    return texto.contains('23505') ||
        (texto.contains('duplicate key') && texto.contains('historico'));
  }

  // ============================================================================
  // ETAPA 3 - LIMPEZA VERIFICADA (silenciosa)
  // ============================================================================
  // Ordem das tabelas: filhas antes das mães, para respeitar as chaves.
  static const List<String> _ordemLimpeza = [
    'parametros',
    'matriz_qualidade',
    'calcados',
    'matrizes',
    'materiais',
    'aquecimentos_modelo',
    'configuracoes_injecao',
    'injetora_modelos',
    'observacoes',
    'subcategorias_material',
    'categorias_material',
    'materias_disponiveis',
    'configuracao_geral',
    'modelos_sapato',
    'injetoras',
  ];

  /// Remove do aparelho apenas registros que já foram confirmados na nuvem.
  ///
  /// Ficam no aparelho os dados ativos (necessários para o uso offline). Saem
  /// os registros já excluídos pelo usuário, o histórico com mais de 90 dias e
  /// os avisos de conflito já resolvidos. Tudo sem avisar o usuário.
  /// Remove do aparelho apenas registros que já foram confirmados na nuvem.
  ///
  /// Os prazos e a regra "nunca apagar com alteração pendente" ficam em
  /// [RetencaoService], o mesmo usado na abertura do app e na tela de
  /// Armazenamento. Aqui só disparamos a limpeza ao fim da sincronização.
  Future<void> _limparDadosConfirmados() async {
    try {
      await RetencaoService.instance.aplicar();
    } catch (erro) {
      // Limpeza nunca deve impedir a sincronização.
      LogSeguro.erro('Limpeza local ignorada', erro);
    }
  }

  /// Apaga na nuvem, pela função do banco, o que já está excluído.
  ///
  /// A função `limpar_exclusoes_confirmadas()` roda como dona do banco, apaga
  /// registros de qualquer autor (a regra "só quem criou exclui" continua
  /// valendo para o aplicativo) e deixa o resultado em `expurgo_log`.
  ///
  /// Antes, o app apagava em lote direto na API: o gatilho de autoria barrava
  /// a instrução inteira ao encontrar um registro criado por outra conta, e a
  /// limpeza nunca terminava.
  Future<int> _apagarExclusoesNaNuvem() async {
    try {
      final resposta = await Supabase.instance.client
          .rpc('limpar_exclusoes_confirmadas')
          .timeout(const Duration(seconds: 60));
      return (resposta as num?)?.toInt() ?? 0;
    } on PostgrestException catch (erro) {
      // Função ainda não criada no banco (migration pendente).
      if (erro.code == 'PGRST202' || erro.code == '42883') {
        throw StateError(
          'A limpeza na nuvem ainda não está disponível. Peça ao '
          'administrador para rodar a migration 20261216_expurgo_seguro.sql '
          'no Supabase.',
        );
      }
      if (erro.code == '42501') {
        throw StateError(
          'Só o administrador pode apagar registros definitivamente.',
        );
      }
      if (erro.code == '28000') {
        throw StateError('Entre na fábrica antes de limpar registros.');
      }
      rethrow;
    }
  }

  /// Apaga imediatamente da nuvem e do aparelho todos os registros excluídos.
  ///
  /// Use somente depois que os outros aparelhos já sincronizaram; caso
  /// contrário, eles podem continuar mostrando o registro antigo.
  Future<int> limparExclusoesAgora() async {
    final db = await DbService.instance.database;

    // Garante que a nuvem receba o aviso de exclusão antes de apagá-lo. Sem
    // isso, um registro excluído só no aparelho voltaria no próximo sync.
    // `forcar` também corrige exclusões antigas que foram feitas quando o
    // aviso de exclusão ainda não era enviado para a nuvem.
    for (final tabela in _tabelasSincronizaveis) {
      final pendentes = await db.query(
        tabela,
        where: 'deletado_em IS NOT NULL',
      );
      for (final registro in pendentes) {
        await _upsertNuvem(tabela, registro, forcar: true);
      }
    }

    await _apagarExclusoesNaNuvem();

    var removidos = 0;
    for (final tabela in _ordemLimpeza) {
      removidos += await db.delete(tabela, where: 'deletado_em IS NOT NULL');
    }
    if (removidos > 0) revisaoDados.value++;
    return removidos;
  }

  // ============================================================================
  // ETAPA 2 - BAIXAR DADOS DA NUVEM PARA O LOCAL
  // ============================================================================
  Future<void> _baixarDados({required String nomeUsuario}) async {
    final db = await DbService.instance.database;
    final ultimoSync = await _ultimoSyncEfetivo(db);
    _alterouDadosLocais = false;

    // Enquanto a nuvem é aplicada, o gatilho local não carimba este aparelho
    // como criador dos registros que vieram de outra conta.
    await DbService.instance.salvarConfiguracao(_chaveAplicandoNuvem, '1');
    try {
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

      // --- Materiais por modelo ---
      await _baixarTabela<MaterialModelo>(
        tabela: 'materiais',
        ultimoSync: ultimoSync,
        converter: (map) => MaterialModelo.fromMap(map),
        inserirOuAtualizarLocal: (db, material) =>
            _aplicarMaterialLocal(db, material),
      );

      // --- Calcados ---
      await _baixarTabela<Calcado>(
        tabela: 'calcados',
        ultimoSync: ultimoSync,
        converter: (map) => Calcado.fromMap(map),
        inserirOuAtualizarLocal: (db, calc) => _aplicarCalcadoLocal(db, calc),
      );

      // --- Matrizes por modelo ---
      await _baixarTabela<Matriz>(
        tabela: 'matrizes',
        ultimoSync: ultimoSync,
        converter: (map) => Matriz.fromMap(map),
        inserirOuAtualizarLocal: (db, matriz) =>
            _aplicarMatrizLocal(db, matriz),
      );

      // --- Injetora_Modelos ---
      await _baixarInjetoraModelos(ultimoSync: ultimoSync, db: db);

      // --- Configurações por injetora e modelo ---
      await _baixarTabela<ConfiguracaoInjecao>(
        tabela: 'configuracoes_injecao',
        ultimoSync: ultimoSync,
        converter: (map) => ConfiguracaoInjecao.fromMap(map),
        inserirOuAtualizarLocal: (db, configuracao) =>
            _aplicarConfiguracaoInjecaoLocal(db, configuracao),
      );

      // --- Ficha geral de parâmetros personalizados ---
      await _baixarTabela<ConfiguracaoGeral>(
        tabela: 'configuracao_geral',
        ultimoSync: ultimoSync,
        converter: (map) => ConfiguracaoGeral.fromMap(map),
        inserirOuAtualizarLocal: (db, configuracao) =>
            _aplicarConfiguracaoGeralLocal(db, configuracao),
      );

      // --- Aquecimento por injetora e modelo ---
      await _baixarTabela<AquecimentoModelo>(
        tabela: 'aquecimentos_modelo',
        ultimoSync: ultimoSync,
        converter: (map) => AquecimentoModelo.fromMap(map),
        inserirOuAtualizarLocal: (db, aquecimento) =>
            _aplicarAquecimentoModeloLocal(db, aquecimento),
      );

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

      // --- Observações do mural ---
      await _baixarTabela<Observacao>(
        tabela: 'observacoes',
        ultimoSync: ultimoSync,
        converter: (map) => Observacao.fromMap(map),
        inserirOuAtualizarLocal: (db, observacao) =>
            _aplicarObservacaoLocal(db, observacao),
      );

      // --- Categorias de materiais ---
      await _baixarTabela<CategoriaMaterial>(
        tabela: 'categorias_material',
        ultimoSync: ultimoSync,
        converter: (map) => CategoriaMaterial.fromMap(map),
        inserirOuAtualizarLocal: (db, categoria) =>
            _aplicarCategoriaMaterialLocal(db, categoria),
      );
      await _baixarTabela<SubcategoriaMaterial>(
        tabela: 'subcategorias_material',
        ultimoSync: ultimoSync,
        converter: (map) => SubcategoriaMaterial.fromMap(map),
        inserirOuAtualizarLocal: (db, subcategoria) =>
            _aplicarSubcategoriaMaterialLocal(db, subcategoria),
      );
      await _baixarTabela<MateriaDisponivel>(
        tabela: 'materias_disponiveis',
        ultimoSync: ultimoSync,
        converter: (map) => MateriaDisponivel.fromMap(map),
        inserirOuAtualizarLocal: (db, materia) =>
            _aplicarMateriaDisponivelLocal(db, materia),
      );

      // --- Historico (só inserções, nunca sobrescreve) ---
      await _baixarHistorico(nomeUsuario: nomeUsuario, ultimoSync: ultimoSync);
    } finally {
      await DbService.instance.salvarConfiguracao(_chaveAplicandoNuvem, '0');
    }
  }

  // Busca registros na nuvem com atualizado_em maior ou igual ao último sync.
  //
  // A consulta é paginada: sem isso o Supabase devolve no máximo 1000 linhas e
  // o restante seria perdido (o `ultimo_sync` avançaria mesmo assim).
  Future<List<Map<String, dynamic>>> _buscarNuvemDesde(
    String tabela,
    int ultimoSync,
  ) async {
    return _baixarEmPaginas(
      tabela: tabela,
      colunaTempo: 'atualizado_em',
      desde: ultimoSync,
    );
  }

  Future<List<Map<String, dynamic>>> _buscarHistoricoDesde(
    int ultimoSync,
  ) async {
    return _baixarEmPaginas(
      tabela: 'historico',
      colunaTempo: 'data_hora',
      desde: ultimoSync,
    );
  }

  Future<List<Map<String, dynamic>>> _baixarEmPaginas({
    required String tabela,
    required String colunaTempo,
    required int desde,
  }) async {
    final resultado = <Map<String, dynamic>>[];
    var inicio = 0;
    try {
      while (true) {
        PostgrestTransformBuilder<PostgrestList> consulta = Supabase
            .instance
            .client
            .from(tabela)
            .select('*')
            .gte(colunaTempo, desde);
        for (final coluna in _colunasOrdenacao(tabela)) {
          consulta = consulta.order(coluna);
        }
        final resposta = await consulta
            .range(inicio, inicio + _tamanhoPaginaNuvem - 1)
            .timeout(_supabaseTimeout);
        final lote = List<Map<String, dynamic>>.from(resposta);
        resultado.addAll(lote);
        if (lote.length < _tamanhoPaginaNuvem) break;
        inicio += _tamanhoPaginaNuvem;
      }
    } on PostgrestException catch (erro) {
      // Uma tabela que ainda não existe na nuvem (migration pendente) não pode
      // impedir o download das demais.
      if (erro.code == 'PGRST205' || erro.code == '42P01') {
        debugPrint('Tabela $tabela ainda não existe na nuvem');
        return resultado;
      }
      rethrow;
    }
    return resultado;
  }

  /// Ordem estável para a paginação não repetir nem pular registros que têm o
  /// mesmo carimbo de tempo.
  List<String> _colunasOrdenacao(String tabela) {
    if (tabela == 'injetora_modelos') {
      return ['atualizado_em', 'injetora_id', 'modelo_id'];
    }
    if (tabela == 'historico') return ['data_hora', 'id'];
    return ['atualizado_em', 'id'];
  }

  /// Carimbo usado no download. Um banco local vazio é sinal de conta nova (ou
  /// de um sync anterior feito sem acesso): nesse caso baixa tudo de novo em
  /// vez de confiar num `ultimo_sync` adiantado, que deixaria o app vazio.
  ///
  /// A carga completa acontece uma vez só; se a fábrica realmente não tiver
  /// máquinas/modelos, não fica baixando o banco inteiro a cada 30 segundos.
  Future<int> _ultimoSyncEfetivo(Database db) async {
    _cargaCompletaPendente = false;
    final versao = int.tryParse(
      await DbService.instance.lerConfiguracao(_chaveVersaoSync) ?? '',
    );
    // Versões antigas perdiam linhas acima de 1000 por consulta. Uma carga
    // completa única recupera o que ficou para trás.
    if (versao == null || versao < _versaoSync) {
      _cargaCompletaPendente = true;
      return 0;
    }
    final salvo = await _lerUltimoSync();
    if (salvo == null || salvo <= 0) {
      _cargaCompletaPendente = true;
      return 0;
    }
    final linhas = await db.rawQuery(
      'SELECT (SELECT COUNT(*) FROM injetoras) + '
      '(SELECT COUNT(*) FROM modelos_sapato) AS total',
    );
    final total = (linhas.first['total'] as num?)?.toInt() ?? 0;
    if (total > 0) return salvo;
    final agora = DateTime.now().millisecondsSinceEpoch;
    final ultimaCarga = int.tryParse(
      await DbService.instance.lerConfiguracao(_chaveCargaCompleta) ?? '',
    );
    // Evita baixar o banco inteiro a cada 30 s, mas permite tentar de novo
    // mais tarde (ex.: o acesso foi liberado depois de um sync sem permissão).
    if (ultimaCarga != null &&
        agora - ultimaCarga < const Duration(hours: 1).inMilliseconds) {
      return salvo;
    }
    _cargaCompletaPendente = true;
    return 0;
  }

  // Verdadeiro quando esta sincronização está baixando tudo do zero.
  bool _cargaCompletaPendente = false;

  Future<Map<String, dynamic>?> _buscarRegistroNuvem(
    String tabela,
    dynamic id,
  ) async {
    final response = await Supabase.instance.client
        .from(tabela)
        .select('*')
        .eq('id', id)
        .limit(1)
        .timeout(_supabaseTimeout);
    if (response.isEmpty) return null;
    return Map<String, dynamic>.from(response.first);
  }

  Future<Map<String, dynamic>?> _buscarVinculoNuvem(
    String injetoraId,
    String modeloId,
  ) async {
    final response = await Supabase.instance.client
        .from('injetora_modelos')
        .select('*')
        .eq('injetora_id', injetoraId)
        .eq('modelo_id', modeloId)
        .limit(1)
        .timeout(_supabaseTimeout);
    if (response.isEmpty) return null;
    return Map<String, dynamic>.from(response.first);
  }

  bool _atualizadoDesdeUltimoSync(
    Map<String, dynamic> registro,
    int? ultimoSync,
  ) {
    if (ultimoSync == null) return true;
    final atualizadoEm = registro['atualizado_em'];
    return atualizadoEm is num && atualizadoEm >= ultimoSync;
  }

  int _atualizadoEm(Map<String, dynamic> registro) {
    final valor = registro['atualizado_em'];
    return valor is num ? valor.toInt() : 0;
  }

  /// O aparelho só deve abrir conflito quando a nuvem tem uma alteração mais
  /// nova que a local. Sem isso, uma edição feita logo depois de sincronizar
  /// virava conflito, mesmo sendo o aparelho o dono da mudança.
  bool _localMaisRecente(
    Map<String, dynamic> local,
    Map<String, dynamic> remoto,
  ) {
    final localEm = local['atualizado_em'];
    final remotoEm = remoto['atualizado_em'];
    if (localEm is num && remotoEm is num) return localEm >= remotoEm;
    return true;
  }

  /// Compara o conteúdo que os dois lados têm em comum.
  ///
  /// A nuvem manda todas as colunas dela; o banco local pode ter colunas
  /// extras/menos (migrações diferentes). Comparar o tamanho dos mapas dava
  /// "diferente" só por causa disso e criava conflitos falsos.
  bool _mesmoConteudo(Map<String, dynamic> local, Map<String, dynamic> remoto) {
    final conteudoLocal = Map<String, dynamic>.from(local)
      ..remove('sincronizado')
      ..remove('atualizado_em');
    final conteudoRemoto = Map<String, dynamic>.from(remoto)
      ..remove('sincronizado')
      ..remove('atualizado_em');
    for (final entrada in conteudoRemoto.entries) {
      final valorLocal = conteudoLocal[entrada.key];
      final valorRemoto = entrada.value;
      if (valorLocal is num && valorRemoto is num) {
        if (valorLocal != valorRemoto) return false;
      } else if (valorLocal != valorRemoto) {
        return false;
      }
    }
    return true;
  }

  Future<Map<String, dynamic>?> _buscarConflitoAtivo(
    String tabela,
    String registroId,
  ) async {
    final db = await DbService.instance.database;
    final conflitos = await db.query(
      'conflitos',
      where: 'tabela = ? AND registro_id = ? AND deletado_em IS NULL',
      whereArgs: [tabela, registroId],
      orderBy: 'criado_em DESC',
      limit: 1,
    );
    return conflitos.isEmpty ? null : conflitos.first;
  }

  Future<void> _marcarRegistroSincronizado(
    Database db,
    String tabela,
    dynamic id,
    dynamic atualizadoEmRemoto,
  ) async {
    final atualizadoEm = atualizadoEmRemoto is num
        ? atualizadoEmRemoto.toInt()
        : DateTime.now().millisecondsSinceEpoch;
    await db.update(
      tabela,
      {'sincronizado': 1, 'atualizado_em': atualizadoEm},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> _marcarVinculoSincronizado(
    Database db,
    String injetoraId,
    String modeloId,
    dynamic atualizadoEmRemoto,
  ) async {
    final atualizadoEm = atualizadoEmRemoto is num
        ? atualizadoEmRemoto.toInt()
        : DateTime.now().millisecondsSinceEpoch;
    await db.update(
      'injetora_modelos',
      {'sincronizado': 1, 'atualizado_em': atualizadoEm},
      where: 'injetora_id = ? AND modelo_id = ?',
      whereArgs: [injetoraId, modeloId],
    );
  }

  Future<void> _resolverConflitosAtivos(
    String tabela,
    String registroId,
  ) async {
    final db = await DbService.instance.database;
    await db.update(
      'conflitos',
      {'deletado_em': DateTime.now().millisecondsSinceEpoch},
      where: 'tabela = ? AND registro_id = ? AND deletado_em IS NULL',
      whereArgs: [tabela, registroId],
    );
  }

  // Baixa vínculos injetora_modelos da nuvem.
  Future<void> _baixarInjetoraModelos({
    required int? ultimoSync,
    required Database db,
  }) async {
    try {
      final registros = await _buscarNuvemDesde(
        'injetora_modelos',
        ultimoSync ?? 0,
      );
      for (final remoto in registros) {
        final injetoraId = remoto['injetora_id'];
        final modeloId = remoto['modelo_id'];
        if (injetoraId == null || modeloId == null) continue;
        try {
          final registroId = '$injetoraId-$modeloId';
          final locais = await db.query(
            'injetora_modelos',
            where: 'injetora_id = ? AND modelo_id = ?',
            whereArgs: [injetoraId, modeloId],
            limit: 1,
          );
          final local = locais.isEmpty ? null : locais.first;
          final conflitoExistente = await _buscarConflitoAtivo(
            'injetora_modelos',
            registroId,
          );

          if (local != null &&
              local['sincronizado'] != 0 &&
              conflitoExistente == null &&
              _atualizadoEm(local) > _atualizadoEm(remoto)) {
            continue;
          }

          if (local != null && local['sincronizado'] == 0) {
            if (_mesmoConteudo(local, remoto)) {
              await _marcarVinculoSincronizado(
                db,
                injetoraId.toString(),
                modeloId.toString(),
                remoto['atualizado_em'],
              );
              await _resolverConflitosAtivos('injetora_modelos', registroId);
            } else if (!_localMaisRecente(local, remoto)) {
              await _registrarConflito(
                'injetora_modelos',
                registroId,
                valorLocal: local,
                valorNuvem: remoto,
              );
            }
            continue;
          }

          if (conflitoExistente != null) {
            final localSalvo =
                local ??
                Map<String, dynamic>.from(
                  jsonDecode(conflitoExistente['valor_local'] as String),
                );
            if (_mesmoConteudo(localSalvo, remoto)) {
              await _resolverConflitosAtivos('injetora_modelos', registroId);
              if (local != null) {
                await _marcarVinculoSincronizado(
                  db,
                  injetoraId.toString(),
                  modeloId.toString(),
                  remoto['atualizado_em'],
                );
                continue;
              }
            } else {
              await _registrarConflito(
                'injetora_modelos',
                registroId,
                valorLocal: localSalvo,
                valorNuvem: remoto,
              );
              continue;
            }
          }

          final atualizadoEm = remoto['atualizado_em'] != null
              ? (remoto['atualizado_em'] as num).toInt()
              : DateTime.now().millisecondsSinceEpoch;
          if (local != null && _mesmoConteudo(local, remoto)) {
            continue;
          }
          _alterouDadosLocais = true;
          if (local == null) {
            await db.insert('injetora_modelos', {
              ...remoto,
              'atualizado_em': atualizadoEm,
              'sincronizado': 1,
            });
          } else {
            await db.update(
              'injetora_modelos',
              {...remoto, 'atualizado_em': atualizadoEm, 'sincronizado': 1},
              where: 'injetora_id = ? AND modelo_id = ?',
              whereArgs: [injetoraId, modeloId],
            );
          }
        } catch (erro) {
          LogSeguro.erro('Vínculo ignorado (/)', erro);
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
    String tabela,
    String registroId, {
    required Map<String, dynamic> valorLocal,
    required Map<String, dynamic> valorNuvem,
  }) async {
    final db = await DbService.instance.database;
    final existente = await _buscarConflitoAtivo(tabela, registroId);
    final dados = {
      'valor_local': jsonEncode(valorLocal),
      'valor_nuvem': jsonEncode(valorNuvem),
      'deletado_em': null,
    };
    if (existente != null) {
      await db.update(
        'conflitos',
        dados,
        where: 'id = ?',
        whereArgs: [existente['id']],
      );
      return;
    }

    await db.insert('conflitos', {
      'id': _uuid.v4(),
      'tabela': tabela,
      'registro_id': registroId,
      ...dados,
      'criado_em': DateTime.now().millisecondsSinceEpoch,
    });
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
        try {
          final registroId = id.toString();
          final locais = await db.query(
            tabela,
            where: 'id = ?',
            whereArgs: [id],
            limit: 1,
          );
          final local = locais.isEmpty ? null : locais.first;
          final conflitoExistente = await _buscarConflitoAtivo(
            tabela,
            registroId,
          );

          // Nuvem com carimbo mais antigo que o local já sincronizado: não
          // regride um dado mais novo (acontece quando um aparelho com relógio
          // atrasado envia por cima).
          if (local != null &&
              local['sincronizado'] != 0 &&
              conflitoExistente == null &&
              _atualizadoEm(local) > _atualizadoEm(remoto)) {
            continue;
          }

          if (local != null && local['sincronizado'] == 0) {
            if (_mesmoConteudo(local, remoto)) {
              await _marcarRegistroSincronizado(
                db,
                tabela,
                id,
                remoto['atualizado_em'],
              );
              await _resolverConflitosAtivos(tabela, id.toString());
            } else if (!_localMaisRecente(local, remoto)) {
              await _registrarConflito(
                tabela,
                id.toString(),
                valorLocal: local,
                valorNuvem: remoto,
              );
            }
            continue;
          }

          if (conflitoExistente != null) {
            final localSalvo =
                local ??
                Map<String, dynamic>.from(
                  jsonDecode(conflitoExistente['valor_local'] as String),
                );
            if (_mesmoConteudo(localSalvo, remoto)) {
              await _resolverConflitosAtivos(tabela, registroId);
              if (local != null) {
                await _marcarRegistroSincronizado(
                  db,
                  tabela,
                  id,
                  remoto['atualizado_em'],
                );
                await inserirOuAtualizarLocal(db, converter(remoto));
                await _aplicarCriadorLocal(db, tabela, id, remoto);
                continue;
              }
            } else {
              await _registrarConflito(
                tabela,
                registroId,
                valorLocal: localSalvo,
                valorNuvem: remoto,
              );
              continue;
            }
          }

          if (local != null && _mesmoConteudo(local, remoto)) {
            // Já está igual: evita regravar e evita avisar as telas à toa.
            continue;
          }

          await inserirOuAtualizarLocal(db, converter(remoto));
          await _aplicarCriadorLocal(db, tabela, id, remoto);
          _alterouDadosLocais = true;
        } catch (erro) {
          // Um registro inválido não pode travar as demais tabelas nem impedir
          // o `ultimo_sync` de avançar (ficaria tentando para sempre).
          LogSeguro.erro(
            'Registro ignorado em $tabela (${remoto['id']})',
            erro,
          );
        }
      }
    } on Exception catch (_) {
      // Falha de rede: deixa pendente
      rethrow;
    }
  }

  /// Copia o criador gravado no servidor para a linha local.
  ///
  /// Os modelos (`Injetora`, `ModeloSapato`...) não carregam `criado_por`, então
  /// o valor precisa vir do mapa bruto da nuvem. Sem isso, um registro criado
  /// em outro aparelho ficaria sem dono aqui e só o administrador poderia
  /// excluí-lo.
  Future<void> _aplicarCriadorLocal(
    Database db,
    String tabela,
    Object? id,
    Map<String, dynamic> remoto,
  ) async {
    final criador = remoto['criado_por'];
    if (id == null || criador == null || '$criador'.trim().isEmpty) return;
    try {
      await db.update(
        tabela,
        {'criado_por': '$criador'},
        where: 'id = ?',
        whereArgs: [id],
      );
    } catch (_) {
      // Coluna ainda ausente em um banco muito antigo: ignora.
    }
  }

  Future<void> _aplicarInjetoraLocal(Database db, Injetora inv) async {
    final existe = await db.query(
      'injetoras',
      where: 'id = ?',
      whereArgs: [inv.id],
    );
    final atualizadoEm =
        inv.atualizadoEm?.millisecondsSinceEpoch ??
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
        {...inv.toMap(), 'atualizado_em': atualizadoEm, 'sincronizado': 1},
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
    final atualizadoEm =
        mod.atualizadoEm?.millisecondsSinceEpoch ??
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
        {...mod.toMap(), 'atualizado_em': atualizadoEm, 'sincronizado': 1},
        where: 'id = ?',
        whereArgs: [mod.id],
      );
    }
  }

  Future<void> _aplicarMaterialLocal(
    Database db,
    MaterialModelo material,
  ) async {
    final existente = await db.query(
      'materiais',
      where: 'id = ?',
      whereArgs: [material.id],
    );
    final atualizadoEm =
        material.atualizadoEm?.millisecondsSinceEpoch ??
        DateTime.now().millisecondsSinceEpoch;
    final dados = {
      ...material.toMap(),
      'atualizado_em': atualizadoEm,
      'sincronizado': 1,
      'deletado_em': material.deletadoEm?.millisecondsSinceEpoch,
    };
    if (existente.isEmpty) {
      await db.insert('materiais', dados);
    } else {
      await db.update(
        'materiais',
        dados,
        where: 'id = ?',
        whereArgs: [material.id],
      );
    }
  }

  Future<void> _aplicarAquecimentoModeloLocal(
    Database db,
    AquecimentoModelo aquecimento,
  ) async {
    final existente = await db.query(
      'aquecimentos_modelo',
      where: 'id = ?',
      whereArgs: [aquecimento.id],
    );
    final dados = {
      ...aquecimento.toMap(),
      'atualizado_em': aquecimento.atualizadoEm.millisecondsSinceEpoch,
      'sincronizado': 1,
      'deletado_em': aquecimento.deletadoEm?.millisecondsSinceEpoch,
    };
    if (existente.isEmpty) {
      await db.insert('aquecimentos_modelo', dados);
    } else {
      await db.update(
        'aquecimentos_modelo',
        dados,
        where: 'id = ?',
        whereArgs: [aquecimento.id],
      );
    }
  }

  Future<void> _aplicarConfiguracaoInjecaoLocal(
    Database db,
    ConfiguracaoInjecao configuracao,
  ) async {
    final existente = await db.query(
      'configuracoes_injecao',
      where: 'id = ?',
      whereArgs: [configuracao.id],
    );
    final dados = {
      ...configuracao.toMap(),
      'sincronizado': 1,
      'deletado_em': configuracao.deletadoEm?.millisecondsSinceEpoch,
    };
    if (existente.isEmpty) {
      await db.insert('configuracoes_injecao', dados);
    } else {
      await db.update(
        'configuracoes_injecao',
        dados,
        where: 'id = ?',
        whereArgs: [configuracao.id],
      );
    }
  }

  Future<void> _aplicarConfiguracaoGeralLocal(
    Database db,
    ConfiguracaoGeral configuracao,
  ) async {
    final registroId = configuracao.id;
    final existente = await db.query(
      'configuracao_geral',
      where: 'id = ?',
      whereArgs: [registroId],
    );
    final dados = {
      ...configuracao.toMap(),
      'sincronizado': 1,
      'deletado_em': configuracao.deletadoEm?.millisecondsSinceEpoch,
    };
    if (existente.isEmpty) {
      await db.insert('configuracao_geral', dados);
    } else {
      await db.update(
        'configuracao_geral',
        dados,
        where: 'id = ?',
        whereArgs: [registroId],
      );
    }
  }

  Future<void> _aplicarCalcadoLocal(Database db, Calcado calc) async {
    final existe = await db.query(
      'calcados',
      where: 'id = ?',
      whereArgs: [calc.id],
    );
    final atualizadoEm =
        calc.atualizadoEm?.millisecondsSinceEpoch ??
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
        {...calc.toMap(), 'atualizado_em': atualizadoEm, 'sincronizado': 1},
        where: 'id = ?',
        whereArgs: [calc.id],
      );
    }
  }

  Future<void> _aplicarMatrizLocal(Database db, Matriz matriz) async {
    final existe = await db.query(
      'matrizes',
      where: 'id = ?',
      whereArgs: [matriz.id],
    );
    final dados = {
      ...matriz.toMap(),
      'atualizado_em': matriz.atualizadoEm.millisecondsSinceEpoch,
      'sincronizado': 1,
      'deletado_em': matriz.deletadoEm?.millisecondsSinceEpoch,
    };
    if (existe.isEmpty) {
      await db.insert('matrizes', dados);
    } else {
      await db.update(
        'matrizes',
        dados,
        where: 'id = ?',
        whereArgs: [matriz.id],
      );
    }
  }

  Future<void> _aplicarParametroLocal(Database db, Parametro par) async {
    final existe = await db.query(
      'parametros',
      where: 'id = ?',
      whereArgs: [par.id],
    );
    final atualizadoEm =
        par.atualizadoEm?.millisecondsSinceEpoch ??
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
        {...par.toMap(), 'atualizado_em': atualizadoEm, 'sincronizado': 1},
        where: 'id = ?',
        whereArgs: [par.id],
      );
    }
  }

  Future<void> _aplicarObservacaoLocal(
    Database db,
    Observacao observacao,
  ) async {
    final existe = await db.query(
      'observacoes',
      where: 'id = ?',
      whereArgs: [observacao.id],
      limit: 1,
    );
    final dados = {
      ...observacao.toMap(),
      'atualizado_em': observacao.atualizadoEm.millisecondsSinceEpoch,
      'sincronizado': 1,
      'deletado_em': observacao.deletadoEm?.millisecondsSinceEpoch,
    };

    // A nuvem é a dona de votos e comentários (tabelas com autor). O JSON que
    // chega aqui é a cópia montada pelo banco; nada é preservado do local.

    if (existe.isEmpty) {
      await db.insert('observacoes', dados);
    } else {
      await db.update(
        'observacoes',
        dados,
        where: 'id = ?',
        whereArgs: [observacao.id],
      );
    }
  }

  Future<void> _aplicarCategoriaMaterialLocal(
    Database db,
    CategoriaMaterial categoria,
  ) async {
    final existe = await db.query(
      'categorias_material',
      where: 'id = ?',
      whereArgs: [categoria.id],
    );
    final dados = {
      ...categoria.toMap(),
      'atualizado_em': categoria.atualizadoEm.millisecondsSinceEpoch,
      'sincronizado': 1,
      'deletado_em': categoria.deletadoEm?.millisecondsSinceEpoch,
    };
    if (existe.isEmpty) {
      await db.insert('categorias_material', dados);
    } else {
      await db.update(
        'categorias_material',
        dados,
        where: 'id = ?',
        whereArgs: [categoria.id],
      );
    }
  }

  Future<void> _aplicarSubcategoriaMaterialLocal(
    Database db,
    SubcategoriaMaterial subcategoria,
  ) async {
    final existe = await db.query(
      'subcategorias_material',
      where: 'id = ?',
      whereArgs: [subcategoria.id],
    );
    final dados = {
      ...subcategoria.toMap(),
      'atualizado_em': subcategoria.atualizadoEm.millisecondsSinceEpoch,
      'sincronizado': 1,
      'deletado_em': subcategoria.deletadoEm?.millisecondsSinceEpoch,
    };
    if (existe.isEmpty) {
      await db.insert('subcategorias_material', dados);
    } else {
      await db.update(
        'subcategorias_material',
        dados,
        where: 'id = ?',
        whereArgs: [subcategoria.id],
      );
    }
  }

  Future<void> _aplicarMateriaDisponivelLocal(
    Database db,
    MateriaDisponivel materia,
  ) async {
    final existe = await db.query(
      'materias_disponiveis',
      where: 'id = ?',
      whereArgs: [materia.id],
    );
    final dados = {
      ...materia.toMap(),
      'atualizado_em': materia.atualizadoEm.millisecondsSinceEpoch,
      'sincronizado': 1,
      'deletado_em': materia.deletadoEm?.millisecondsSinceEpoch,
    };
    if (existe.isEmpty) {
      await db.insert('materias_disponiveis', dados);
    } else {
      await db.update(
        'materias_disponiveis',
        dados,
        where: 'id = ?',
        whereArgs: [materia.id],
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
        try {
          final existe = await db.query(
            'historico',
            where: 'id = ?',
            whereArgs: [id],
          );
          if (existe.isEmpty) {
            await db.insert('historico', {...remoto, 'sincronizado': 1});
            _alterouDadosLocais = true;
          }
        } catch (erro) {
          LogSeguro.erro('Histórico ignorado ($id)', erro);
        }
      }
    } on Exception catch (_) {
      rethrow;
    }
  }

  /// Busca no servidor o histórico anterior ao que já está no aparelho.
  ///
  /// A retenção local pode tirar do celular os registros antigos, mas eles
  /// continuam na nuvem por até 24 meses. A tela de Histórico usa este método
  /// quando o usuário pede os registros mais antigos e há conexão.
  Future<List<RegistroHistorico>> buscarHistoricoAntigo({
    DateTime? antesDe,
    String? tipo,
    String? contexto,
    int limite = 150,
  }) async {
    if (limite <= 0) return const [];
    try {
      PostgrestFilterBuilder<PostgrestList> consulta = Supabase.instance.client
          .from('historico')
          .select('*');
      if (antesDe != null) {
        consulta = consulta.lt('data_hora', antesDe.millisecondsSinceEpoch);
      }
      if (tipo != null && tipo.isNotEmpty) consulta = consulta.eq('tipo', tipo);
      if (contexto != null && contexto.trim().isNotEmpty) {
        consulta = consulta.ilike('contexto', '%${contexto.trim()}%');
      }
      final resposta = await consulta
          .order('data_hora', ascending: false)
          .limit(limite)
          .timeout(_supabaseTimeout);
      return [
        for (final linha in resposta)
          RegistroHistorico.fromMap(Map<String, dynamic>.from(linha)),
      ];
    } on PostgrestException catch (erro) {
      if (erro.code == 'PGRST205' || erro.code == '42P01') return const [];
      rethrow;
    }
  }
}
