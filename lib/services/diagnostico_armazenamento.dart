import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../utils/log_seguro.dart';
import 'cache_local_service.dart';
import 'db_service.dart';
import 'retencao_service.dart';

/// Uma tabela do banco local com contagens e tamanho aproximado.
class TabelaArmazenamento {
  const TabelaArmazenamento({
    required this.nome,
    required this.linhas,
    required this.excluidos,
    required this.pendentes,
    this.bytes,
  });

  final String nome;
  final int linhas;
  final int excluidos;
  final int pendentes;

  /// Tamanho medido pelo `dbstat` ou pela soma dos campos. `null` quando a
  /// medição não está disponível nesta versão do SQLite.
  final int? bytes;
}

/// Um backup diário guardado no aparelho.
class BackupArquivo {
  const BackupArquivo({
    required this.caminho,
    required this.bytes,
    required this.modificadoEm,
  });

  final String caminho;
  final int bytes;
  final DateTime modificadoEm;

  String get nome => p.basename(caminho);
}

/// Retrato completo do armazenamento local, feito no próprio aparelho.
class DiagnosticoArmazenamento {
  const DiagnosticoArmazenamento({
    required this.bancoBytes,
    required this.walBytes,
    required this.shmBytes,
    required this.backupAtualizacaoBytes,
    required this.backupsDiariosBytes,
    required this.cacheBytes,
    required this.cacheArquivos,
    required this.pageCount,
    required this.pageSize,
    required this.freelistCount,
    required this.tabelas,
    required this.backups,
    required this.cache,
    required this.historicoLinhas,
    required this.historicoAntigo,
    required this.historicoMaisAntigo,
    required this.historicoMaisRecente,
    required this.diasHistorico,
    required this.diasMural,
    required this.diasExcluidos,
    required this.ultimaCompactacao,
    required this.atualizadoEm,
  });

  final int bancoBytes;
  final int walBytes;
  final int shmBytes;
  final int backupAtualizacaoBytes;
  final int backupsDiariosBytes;
  final int cacheBytes;
  final int cacheArquivos;

  final int pageCount;
  final int pageSize;
  final int freelistCount;

  final List<TabelaArmazenamento> tabelas;
  final List<BackupArquivo> backups;
  final List<ArquivoCache> cache;

  final int historicoLinhas;
  final int historicoAntigo;
  final DateTime? historicoMaisAntigo;
  final DateTime? historicoMaisRecente;

  final int diasHistorico;
  final int diasMural;
  final int diasExcluidos;
  final DateTime? ultimaCompactacao;
  final DateTime atualizadoEm;

  int get bancoAlocadoBytes => pageCount * pageSize;
  int get espacoLivreBytes => freelistCount * pageSize;
  int get totalBytes =>
      bancoBytes +
      walBytes +
      shmBytes +
      backupAtualizacaoBytes +
      backupsDiariosBytes +
      cacheBytes;

  int get totalLinhas =>
      tabelas.fold(0, (soma, tabela) => soma + tabela.linhas);

  int get totalExcluidos =>
      tabelas.fold(0, (soma, tabela) => soma + tabela.excluidos);

  int get totalPendentes =>
      tabelas.fold(0, (soma, tabela) => soma + tabela.pendentes);
}

/// Mede o que está ocupando espaço no aparelho.
///
/// O diagnóstico roda no próprio celular porque o tamanho real depende do
/// banco local, das fotos temporárias e dos backups. É a primeira etapa antes
/// de aplicar qualquer retenção: primeiro medir, depois limpar.
class DiagnosticoArmazenamentoService {
  DiagnosticoArmazenamentoService._();

  static final DiagnosticoArmazenamentoService instance =
      DiagnosticoArmazenamentoService._();

  Future<DiagnosticoArmazenamento> medir() async {
    final db = await DbService.instance.database;
    final caminho = DbService.instance.caminhoBanco ?? db.path;
    final diretorio = await getApplicationDocumentsDirectory();

    final banco = File(caminho);
    final wal = File('$caminho-wal');
    final shm = File('$caminho-shm');
    final backupAtualizacao = File(
      p.join(diretorio.path, 'producao_calcados.backup.db'),
    );

    final pageSize = await _inteiro(db, 'PRAGMA page_size');
    final pageCount = await _inteiro(db, 'PRAGMA page_count');
    final freelistCount = await _inteiro(db, 'PRAGMA freelist_count');

    final tamanhosDbstat = await _tamanhosDbstat(db);
    final tabelas = <TabelaArmazenamento>[];
    for (final nome in RetencaoService.tabelasDiagnostico) {
      final existe = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
        [nome],
      );
      if (existe.isEmpty) continue;

      final colunas = await _colunas(db, nome);
      final temExcluidos = colunas.contains('deletado_em');
      final temPendentes = colunas.contains('sincronizado');
      final linha = await db.rawQuery(
        'SELECT COUNT(*) AS total'
        '${temExcluidos ? ', SUM(CASE WHEN deletado_em IS NOT NULL THEN 1 ELSE 0 END) AS excluidos' : ''}'
        '${temPendentes ? ', SUM(CASE WHEN sincronizado = 0 THEN 1 ELSE 0 END) AS pendentes' : ''} '
        'FROM "$nome"',
      );
      final dados = linha.isEmpty ? <String, Object?>{} : linha.first;
      var bytes = tamanhosDbstat[nome];
      bytes ??= await _bytesPorColunas(db, nome, colunas);
      tabelas.add(
        TabelaArmazenamento(
          nome: nome,
          linhas: _num(dados['total']),
          excluidos: _num(dados['excluidos']),
          pendentes: _num(dados['pendentes']),
          bytes: bytes,
        ),
      );
    }

    final historico = await db.rawQuery(
      'SELECT COUNT(*) AS total, MIN(data_hora) AS mais_antigo, '
      'MAX(data_hora) AS mais_recente FROM historico WHERE deletado_em IS NULL',
    );
    final dadosHistorico = historico.isEmpty
        ? <String, Object?>{}
        : historico.first;
    final diasHistorico = await RetencaoService.instance.diasHistorico();
    final limiteHistorico = DateTime.now()
        .subtract(Duration(days: diasHistorico))
        .millisecondsSinceEpoch;
    final antigos = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM historico '
      'WHERE deletado_em IS NULL AND data_hora < ?',
      [limiteHistorico],
    );

    final cache = await CacheLocalService.instance.listar();
    final backups = await listarBackups(diretorio);

    final ultimaCompactacao = _dataDoTimestamp(
      int.tryParse(
        await DbService.instance.lerConfiguracao('ultima_compactacao') ?? '',
      ),
    );

    return DiagnosticoArmazenamento(
      bancoBytes: await _tamanho(banco),
      walBytes: await _tamanho(wal),
      shmBytes: await _tamanho(shm),
      backupAtualizacaoBytes: await _tamanho(backupAtualizacao),
      backupsDiariosBytes: backups.fold(0, (soma, b) => soma + b.bytes),
      cacheBytes: cache.fold(0, (soma, c) => soma + c.bytes),
      cacheArquivos: cache.length,
      pageCount: pageCount,
      pageSize: pageSize,
      freelistCount: freelistCount,
      tabelas: List.unmodifiable(tabelas),
      backups: List.unmodifiable(backups),
      cache: List.unmodifiable(cache),
      historicoLinhas: _num(dadosHistorico['total']),
      historicoAntigo: antigos.isEmpty ? 0 : _num(antigos.first['total']),
      historicoMaisAntigo: _dataDoTimestamp(
        _numOuNulo(dadosHistorico['mais_antigo']),
      ),
      historicoMaisRecente: _dataDoTimestamp(
        _numOuNulo(dadosHistorico['mais_recente']),
      ),
      diasHistorico: diasHistorico,
      diasMural: await RetencaoService.instance.diasMural(),
      diasExcluidos: await RetencaoService.instance.diasExcluidos(),
      ultimaCompactacao: ultimaCompactacao,
      atualizadoEm: DateTime.now(),
    );
  }

  /// Lista os backups diários (`.db.gz`) da pasta `backups`.
  Future<List<BackupArquivo>> listarBackups([Directory? diretorio]) async {
    final dir = diretorio ?? await getApplicationDocumentsDirectory();
    final pasta = Directory(p.join(dir.path, 'backups'));
    if (!await pasta.exists()) return const [];
    final arquivos = <BackupArquivo>[];
    await for (final entidade in pasta.list(followLinks: false)) {
      if (entidade is! File) continue;
      if (!entidade.path.toLowerCase().endsWith('.db.gz')) continue;
      try {
        final estatistica = await entidade.stat();
        arquivos.add(
          BackupArquivo(
            caminho: entidade.path,
            bytes: estatistica.size,
            modificadoEm: estatistica.modified,
          ),
        );
      } catch (erro) {
        LogSeguro.erro('Backup não medido (${p.basename(entidade.path)})', erro);
      }
    }
    arquivos.sort((a, b) => b.modificadoEm.compareTo(a.modificadoEm));
    return arquivos;
  }

  Future<Map<String, int>> _tamanhosDbstat(Database db) async {
    try {
      final linhas = await db.rawQuery(
        "SELECT name, SUM(pgsize) AS bytes FROM dbstat "
        "WHERE name NOT LIKE 'sqlite_%' GROUP BY name",
      );
      return {
        for (final linha in linhas)
          if (linha['name'] is String)
            linha['name'] as String: _num(linha['bytes']),
      };
    } catch (_) {
      return const {};
    }
  }

  Future<Set<String>> _colunas(Database db, String tabela) async {
    final linhas = await db.rawQuery('PRAGMA table_info("$tabela")');
    return {
      for (final linha in linhas)
        if (linha['name'] is String) linha['name'] as String,
    };
  }

  Future<int?> _bytesPorColunas(
    Database db,
    String tabela,
    Set<String> colunas,
  ) async {
    if (colunas.isEmpty) return null;
    final expressao = colunas
        .map((coluna) {
          final nome = coluna.replaceAll('"', '""');
          return 'COALESCE(LENGTH(CAST("$nome" AS TEXT)), 0)';
        })
        .join(' + ');
    try {
      final linha = await db.rawQuery(
        'SELECT SUM($expressao) AS bytes FROM "$tabela"',
      );
      if (linha.isEmpty) return null;
      return _numOuNulo(linha.first['bytes']);
    } catch (_) {
      return null;
    }
  }

  Future<int> _inteiro(Database db, String comando) async {
    try {
      final resultado = await db.rawQuery(comando);
      if (resultado.isEmpty) return 0;
      return _num(resultado.first.values.first);
    } catch (_) {
      return 0;
    }
  }

  Future<int> _tamanho(File arquivo) async {
    try {
      if (!await arquivo.exists()) return 0;
      return await arquivo.length();
    } catch (_) {
      return 0;
    }
  }

  int _num(Object? valor) {
    if (valor is num) return valor.toInt();
    return int.tryParse('$valor') ?? 0;
  }

  int? _numOuNulo(Object? valor) {
    if (valor is num) return valor.toInt();
    return int.tryParse('$valor');
  }

  DateTime? _dataDoTimestamp(int? timestamp) {
    if (timestamp == null || timestamp <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(timestamp);
  }
}
