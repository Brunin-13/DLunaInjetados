import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../utils/log_seguro.dart';
import 'db_service.dart';
import 'diagnostico_armazenamento.dart';

/// Resultado de um backup diário criado no aparelho.
class ResultadoBackup {
  const ResultadoBackup({required this.caminho, required this.bytes});

  final String caminho;
  final int bytes;

  String get nome => p.basename(caminho);
}

/// Resultado do teste de restauração.
class ResultadoTesteRestauracao {
  const ResultadoTesteRestauracao({
    required this.ok,
    required this.tabelas,
    required this.registros,
    this.mensagem,
  });

  final bool ok;
  final int tabelas;
  final int registros;
  final String? mensagem;
}

/// Backup diário do banco local, com compactação e teste de restauração.
///
/// A cópia é feita com `VACUUM INTO` (um banco consistente, sem precisar
/// fechar o app), comprimida em gzip e guardada em `backups/`. Ficam os últimos
/// arquivos, com limite de espaço. Restaurar sempre cria antes uma cópia do
/// estado atual, para não perder o que existia se o arquivo estiver ruim.
class BackupService {
  BackupService._();

  static final BackupService instance = BackupService._();

  static const String _chaveUltimoDia = 'ultimo_backup_diario';
  static const String _chaveUltimoEm = 'ultimo_backup_em';
  static const int _manter = 7;
  static const int _limiteBytes = 150 * 1024 * 1024;

  Future<Directory> _pastaBackups() async {
    final documentos = await getApplicationDocumentsDirectory();
    final pasta = Directory(p.join(documentos.path, 'backups'));
    if (!await pasta.exists()) await pasta.create(recursive: true);
    return pasta;
  }

  Future<List<BackupArquivo>> listar() =>
      DiagnosticoArmazenamentoService.instance.listarBackups();

  /// Cria o backup do dia, se ainda não houver um. [forcar] ignora a data.
  Future<ResultadoBackup?> backupDiario({bool forcar = false}) async {
    final agora = DateTime.now();
    final dia = _dia(agora);
    if (!forcar) {
      final ultimo = await DbService.instance.lerConfiguracao(_chaveUltimoDia);
      if (ultimo == dia) return null;
    }

    try {
      final pasta = await _pastaBackups();
      final temporario = File(
        p.join(
          pasta.path,
          'copia_${agora.microsecondsSinceEpoch}.db',
        ),
      );
      await _copiarBanco(temporario);

      final bytes = await temporario.readAsBytes();
      final comprimido = gzip.encode(bytes);
      final destino = File(
        p.join(
          pasta.path,
          'producao_calcados_${_carimbo(agora)}.db.gz',
        ),
      );
      await destino.writeAsBytes(comprimido, flush: true);
      await temporario.delete();

      await DbService.instance.salvarConfiguracao(_chaveUltimoDia, dia);
      await DbService.instance.salvarConfiguracao(
        _chaveUltimoEm,
        '${agora.millisecondsSinceEpoch}',
      );
      await _podar();
      return ResultadoBackup(caminho: destino.path, bytes: comprimido.length);
    } catch (erro) {
      LogSeguro.erro('Backup diário ignorado', erro);
      return null;
    }
  }

  /// Data do último backup concluído, se houver.
  Future<DateTime?> ultimoBackup() async {
    final valor = int.tryParse(
      await DbService.instance.lerConfiguracao(_chaveUltimoEm) ?? '',
    );
    if (valor == null || valor <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(valor);
  }

  /// Restaura um arquivo `.db.gz`, preservando uma cópia do banco atual.
  Future<void> restaurar(BackupArquivo arquivo) async {
    final bytes = gzip.decode(await File(arquivo.caminho).readAsBytes());
    if (!_pareceSqlite(bytes)) {
      throw const FormatException('O arquivo de backup não é um banco válido.');
    }

    // Uma cópia do estado atual antes de trocar o arquivo. Se a restauração
    // não servir, o administrador ainda consegue voltar.
    await backupDiario(forcar: true);

    final caminhoBanco = DbService.instance.caminhoBanco;
    if (caminhoBanco == null) {
      throw StateError('Banco local ainda não inicializado.');
    }

    final diretorio = Directory(p.dirname(caminhoBanco));
    final temporario = File(p.join(diretorio.path, 'restauracao.db.tmp'));
    final atual = File(caminhoBanco);

    await DbService.instance.fechar();
    try {
      await temporario.writeAsBytes(bytes, flush: true);
      final antes = File(p.join(diretorio.path, 'antes_restauracao.db'));
      if (await atual.exists()) {
        await atual.copy(antes.path);
        await atual.delete();
      }
      for (final sufixo in ['-wal', '-shm', '-journal']) {
        final extra = File('$caminhoBanco$sufixo');
        if (await extra.exists()) await extra.delete();
      }
      await temporario.rename(caminhoBanco);
    } finally {
      if (await temporario.exists()) {
        try {
          await temporario.delete();
        } catch (_) {
          // A pasta temporária do app pode ser limpa depois.
        }
      }
      await DbService.instance.reabrir();
    }
  }

  /// Abre o backup mais recente em uma cópia temporária e confere as tabelas.
  ///
  /// Não toca no banco em uso. É o teste periódico que garante que o arquivo
  /// de backup realmente restaura, em vez de só existir.
  Future<ResultadoTesteRestauracao> testarRestauracao([
    BackupArquivo? escolhido,
  ]) async {
    final backups = await listar();
    final arquivo = escolhido ?? (backups.isEmpty ? null : backups.first);
    if (arquivo == null) {
      return const ResultadoTesteRestauracao(
        ok: false,
        tabelas: 0,
        registros: 0,
        mensagem: 'Nenhum backup para testar.',
      );
    }

    final pasta = await _pastaBackups();
    final temporario = File(
      p.join(pasta.path, 'teste_${DateTime.now().microsecondsSinceEpoch}.db'),
    );
    Database? banco;
    try {
      final bytes = gzip.decode(await File(arquivo.caminho).readAsBytes());
      if (!_pareceSqlite(bytes)) {
        return const ResultadoTesteRestauracao(
          ok: false,
          tabelas: 0,
          registros: 0,
          mensagem: 'O backup está corrompido.',
        );
      }
      await temporario.writeAsBytes(bytes, flush: true);
      banco = await databaseFactory.openDatabase(
        temporario.path,
        options: OpenDatabaseOptions(readOnly: true),
      );

      final tabelas = await banco.rawQuery(
        "SELECT COUNT(*) AS total FROM sqlite_master "
        "WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
      );
      final injetoras = await banco.rawQuery(
        'SELECT COUNT(*) AS total FROM injetoras',
      );
      final registros = await banco.rawQuery(
        'SELECT COUNT(*) AS total FROM historico',
      );
      final totalTabelas = _inteiro(tabelas);
      return ResultadoTesteRestauracao(
        ok: totalTabelas > 0,
        tabelas: totalTabelas,
        registros:
            _inteiro(injetoras) +
            _inteiro(registros),
        mensagem: totalTabelas > 0
            ? 'Backup abre e as tabelas estão legíveis.'
            : 'O backup abriu vazio.',
      );
    } catch (erro) {
      LogSeguro.erro('Teste de restauração falhou', erro);
      return ResultadoTesteRestauracao(
        ok: false,
        tabelas: 0,
        registros: 0,
        mensagem: 'Não foi possível abrir o backup: $erro',
      );
    } finally {
      try {
        await banco?.close();
      } catch (_) {
        // Ignora: o temporário será apagado de qualquer forma.
      }
      if (await temporario.exists()) {
        try {
          await temporario.delete();
        } catch (_) {
          // Pasta temporária: o sistema também pode limpar.
        }
      }
    }
  }

  /// Copia o banco de forma consistente para [destino].
  Future<void> _copiarBanco(File destino) async {
    if (await destino.exists()) await destino.delete();
    final db = await DbService.instance.database;
    try {
      // Não depende das permissões do sistema de arquivos e já compacta.
      final caminho = destino.path.replaceAll("'", "''");
      await db.execute("VACUUM INTO '$caminho'");
      return;
    } catch (_) {
      // SQLite antigo sem VACUUM INTO: grava o WAL e copia o arquivo.
    }

    await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    final origem = DbService.instance.caminhoBanco ?? db.path;
    await File(origem).copy(destino.path);
  }

  Future<void> _podar() async {
    final backups = await listar();
    if (backups.length <= 1) return;

    var total = backups.fold<int>(0, (soma, arquivo) => soma + arquivo.bytes);
    // A lista vem do mais novo para o mais antigo.
    for (var indice = backups.length - 1; indice >= 0; indice--) {
      final arquivo = backups[indice];
      final excedeuQuantidade = indice >= _manter;
      final excedeuTamanho = total > _limiteBytes && indice > 0;
      if (!excedeuQuantidade && !excedeuTamanho) continue;
      try {
        final file = File(arquivo.caminho);
        if (await file.exists()) await file.delete();
        total -= arquivo.bytes;
      } catch (erro) {
        LogSeguro.erro('Backup antigo não apagado (${arquivo.nome})', erro);
      }
    }
  }

  bool _pareceSqlite(List<int> bytes) {
    if (bytes.length < 16) return false;
    const assinatura = 'SQLite format 3';
    for (var i = 0; i < assinatura.length; i++) {
      if (bytes[i] != assinatura.codeUnitAt(i)) return false;
    }
    return true;
  }

  String _dia(DateTime data) {
    return '${data.year}${_dois(data.month)}${_dois(data.day)}';
  }

  String _carimbo(DateTime data) {
    return '${_dia(data)}_${_dois(data.hour)}${_dois(data.minute)}'
        '${_dois(data.second)}';
  }

  String _dois(int valor) => valor.toString().padLeft(2, '0');

  int _inteiro(List<Map<String, Object?>> linhas) {
    if (linhas.isEmpty) return 0;
    final valor = linhas.first['total'];
    if (valor is num) return valor.toInt();
    return int.tryParse('$valor') ?? 0;
  }
}
