import 'dart:io';

import '../utils/log_seguro.dart';
import 'db_service.dart';

/// Resultado de uma rodada de limpeza do banco local.
class ResultadoRetencao {
  const ResultadoRetencao({
    this.porTabela = const {},
    this.compactado = false,
    this.espacoCompactadoBytes = 0,
  });

  /// Quantos registros saíram de cada tabela.
  final Map<String, int> porTabela;

  /// Se o `VACUUM` rodou nesta chamada.
  final bool compactado;

  /// Quanto o arquivo do banco encolheu com o `VACUUM` (aproximado).
  final int espacoCompactadoBytes;

  int get total => porTabela.values.fold(0, (soma, valor) => soma + valor);

  int de(String tabela) => porTabela[tabela] ?? 0;
}

/// Guarda e aplica os prazos de retenção do banco local.
///
/// Regra de ouro: nada com alteração pendente (`sincronizado = 0`) é apagado.
/// A limpeza só remove o que já foi confirmado na nuvem. O histórico antigo
/// continua na nuvem e pode ser consultado pela tela de Histórico quando
/// houver conexão.
class RetencaoService {
  RetencaoService._();

  static final RetencaoService instance = RetencaoService._();

  static const String chaveHistorico = 'retencao_historico_dias';
  static const String chaveMural = 'retencao_mural_dias';
  static const String chaveExcluidos = 'retencao_excluidos_dias';

  static const int padraoHistorico = 30;
  static const int padraoMural = 60;
  static const int padraoExcluidos = 30;
  static const int padraoConflitos = 7;

  static const int minimoDias = 1;
  static const int maximoDias = 3650;

  static const String _chaveCompactacao = 'ultima_compactacao';

  /// Tabelas com soft delete (`deletado_em`), filhas antes das mães.
  static const List<String> _tabelasComExclusao = [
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

  /// Tabelas contadas no diagnóstico (inclui histórico e conflitos).
  static const List<String> tabelasDiagnostico = [
    'injetoras',
    'modelos_sapato',
    'materiais',
    'calcados',
    'injetora_modelos',
    'aquecimentos_modelo',
    'configuracoes_injecao',
    'parametros',
    'matriz_qualidade',
    'matrizes',
    'observacoes',
    'categorias_material',
    'subcategorias_material',
    'materias_disponiveis',
    'configuracao_geral',
    'historico',
    'conflitos',
    'configuracao',
  ];

  Future<int> _lerDias(String chave, int padrao) async {
    final salvo = int.tryParse(
      await DbService.instance.lerConfiguracao(chave) ?? '',
    );
    if (salvo == null) return padrao;
    return salvo.clamp(minimoDias, maximoDias);
  }

  Future<int> diasHistorico() => _lerDias(chaveHistorico, padraoHistorico);
  Future<int> diasMural() => _lerDias(chaveMural, padraoMural);
  Future<int> diasExcluidos() => _lerDias(chaveExcluidos, padraoExcluidos);

  Future<void> salvarDias(String chave, int dias) {
    final valor = dias.clamp(minimoDias, maximoDias);
    return DbService.instance.salvarConfiguracao(chave, '$valor');
  }

  /// Aplica os prazos agora.
  ///
  /// [agora] existe para os testes; em produção usa o relógio do aparelho.
  /// [compactar] pode ser falso para apenas medir/limpar sem o `VACUUM`.
  Future<ResultadoRetencao> aplicar({
    DateTime? agora,
    bool compactar = true,
  }) async {
    final momento = agora ?? DateTime.now();
    final historicoDias = await diasHistorico();
    final muralDias = await diasMural();
    final excluidosDias = await diasExcluidos();

    final limiteHistorico = momento
        .subtract(Duration(days: historicoDias))
        .millisecondsSinceEpoch;
    final limiteMural = momento
        .subtract(Duration(days: muralDias))
        .millisecondsSinceEpoch;
    final limiteExcluidos = momento
        .subtract(Duration(days: excluidosDias))
        .millisecondsSinceEpoch;
    final limiteConflitos = momento
        .subtract(const Duration(days: padraoConflitos))
        .millisecondsSinceEpoch;

    final db = await DbService.instance.database;
    final removidos = <String, int>{};

    Future<void> apagar(String tabela, String where, List<Object?> args) async {
      final quantidade = await db.delete(tabela, where: where, whereArgs: args);
      if (quantidade > 0) {
        removidos[tabela] = (removidos[tabela] ?? 0) + quantidade;
      }
    }

    // 1) Histórico antigo que já foi confirmado na nuvem.
    await apagar(
      'historico',
      'sincronizado = 1 AND deletado_em IS NULL AND data_hora < ?',
      [limiteHistorico],
    );

    // 2) Mural antigo: o recado continua na nuvem, mas sai do aparelho. Fixados
    //    ficam para não esconder avisos importantes do chão de fábrica.
    await apagar(
      'observacoes',
      'deletado_em IS NULL AND sincronizado = 1 AND fixado = 0 '
      'AND atualizado_em < ?',
      [limiteMural],
    );

    // 3) Registros excluídos: só depois de confirmados e passado o prazo.
    for (final tabela in _tabelasComExclusao) {
      await apagar(
        tabela,
        'deletado_em IS NOT NULL AND sincronizado = 1 AND deletado_em < ?',
        [limiteExcluidos],
      );
    }

    // 4) Avisos de conflito já resolvidos.
    await apagar(
      'conflitos',
      'deletado_em IS NOT NULL AND deletado_em < ?',
      [limiteConflitos],
    );

    var compactado = false;
    var espacoCompactado = 0;
    final total = removidos.values.fold(0, (soma, valor) => soma + valor);
    if (compactar && total > 0) {
      final agoraMs = momento.millisecondsSinceEpoch;
      final ultima = int.tryParse(
        await DbService.instance.lerConfiguracao(_chaveCompactacao) ?? '',
      );
      final passouUmDia =
          ultima == null ||
          agoraMs - ultima >= const Duration(hours: 24).inMilliseconds;
      if (passouUmDia) {
        final caminho = DbService.instance.caminhoBanco;
        final antes = caminho == null
            ? 0
            : await _tamanho(caminho);
        await db.execute('VACUUM');
        final depois = caminho == null
            ? 0
            : await _tamanho(caminho);
        espacoCompactado = antes > depois ? antes - depois : 0;
        compactado = true;
        await DbService.instance.salvarConfiguracao(
          _chaveCompactacao,
          '$agoraMs',
        );
      }
    }

    return ResultadoRetencao(
      porTabela: Map.unmodifiable(removidos),
      compactado: compactado,
      espacoCompactadoBytes: espacoCompactado,
    );
  }

  /// Executa a limpeza na abertura do app, sem travar a interface.
  Future<void> aplicarNaAbertura() async {
    try {
      await aplicar();
    } catch (erro) {
      LogSeguro.erro('Retenção local ignorada', erro);
    }
  }

  Future<int> _tamanho(String caminho) async {
    try {
      final arquivo = await File(caminho).length();
      return arquivo;
    } catch (_) {
      return 0;
    }
  }
}
