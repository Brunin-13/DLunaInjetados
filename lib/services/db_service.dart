import 'dart:io';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../models/calcado.dart';
import '../models/injetora_modelo.dart';
import '../models/parametro.dart';
import '../models/aquecimento_modelo.dart';
import '../models/material_modelo.dart';
import '../models/configuracao_injecao.dart';
import '../models/configuracao_geral.dart';
import '../models/historico.dart';
import '../models/registro_matriz.dart';
import '../models/matriz.dart';
import '../models/observacao.dart';
import '../models/categoria_material.dart';
import '../models/dosagem_importada.dart';
import '../utils/log_seguro.dart';

const _uuid = Uuid();

/// Lançada quando alguém tenta excluir um registro que não adicionou.
class PermissaoExclusaoException implements Exception {
  const PermissaoExclusaoException([
    this.mensagem =
        'Só quem adicionou este registro pode excluí-lo. '
        'Você ainda pode editar os dados.',
  ]);

  final String mensagem;

  @override
  String toString() => mensagem;
}

class DbService {
  DbService._privateConstructor();
  static final DbService instance = DbService._privateConstructor();

  static Database? _database;
  static String? _caminhoBanco;

  /// Caminho do arquivo SQLite principal (útil para backup e diagnóstico).
  String? get caminhoBanco => _caminhoBanco;

  /// Tabelas em que o criador do registro manda na exclusão.
  ///
  /// `configuracao` e `conflitos` não entram: são tabelas internas de
  /// sincronização. `historico` é só inserção e nunca é apagado pelo usuário.
  static const List<String> tabelasComCriador = [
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
  ];

  Future<void> init() async {
    // Inicializa FFI em plataformas desktop (Windows, Linux, macOS)
    if (!Platform.isAndroid && !Platform.isIOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    await database;
    // Uma sincronização interrompida não pode deixar o gatilho de criador
    // desligado para sempre.
    await salvarConfiguracao('aplicando_nuvem', '0');
  }

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  /// Fecha o banco para permitir a restauração de um backup.
  ///
  /// Depois da troca do arquivo, chame [reabrir] antes de usar o banco de novo.
  Future<void> fechar() async {
    final banco = _database;
    _database = null;
    if (banco != null && banco.isOpen) {
      await banco.close();
    }
  }

  /// Reabre o banco principal, recriando as tabelas que faltarem.
  Future<void> reabrir() async {
    await database;
  }

  /// Grava o id da conta logada. Os gatilhos usam esse valor para carimbar
  /// `criado_por` em cada novo registro, inclusive quando o celular está
  /// offline.
  Future<void> definirUsuarioAtual(String? id) async {
    await salvarConfiguracao('id_usuario_atual', id?.trim() ?? '');
  }

  Future<String?> usuarioAtualId() async {
    final id = (await lerConfiguracao('id_usuario_atual'))?.trim() ?? '';
    return id.isEmpty ? null : id;
  }

  /// Confere se a conta logada pode excluir o registro.
  ///
  /// Regra: quem adicionou pode excluir; os demais só podem ler e editar.
  /// Ao excluir uma máquina, modelo, numeração ou categoria, os registros
  /// filhos ativos também precisam ser da mesma pessoa: apagar o pai não pode
  /// levar junto o que outro membro adicionou. Registros antigos sem dono ficam
  /// reservados ao administrador. Em testes ou antes do primeiro login, a
  /// checagem é liberada para não travar o app.
  Future<bool> podeExcluir(String tabela, String id) async {
    if (!await podeExcluirPorChave(tabela, 'id = ?', [id])) return false;

    Future<bool> filhos(String filha, String where, List<Object?> args) {
      return podeExcluirPorChave(filha, where, args);
    }

    switch (tabela) {
      case 'injetoras':
        return await filhos('injetora_modelos', 'injetora_id = ?', [id]) &&
            await filhos('parametros', 'injetora_id = ?', [id]) &&
            await filhos('aquecimentos_modelo', 'injetora_id = ?', [id]) &&
            await filhos('configuracoes_injecao', 'injetora_id = ?', [id]) &&
            await filhos('matriz_qualidade', 'injetora_id = ?', [id]);
      case 'modelos_sapato':
        final calcados = await (await database).query(
          'calcados',
          columns: ['id'],
          where: 'modelo_id = ? AND deletado_em IS NULL',
          whereArgs: [id],
        );
        final ids = calcados
            .map((registro) => registro['id'])
            .whereType<String>()
            .toList();
        var pode =
            await filhos('calcados', 'modelo_id = ?', [id]) &&
            await filhos('matriz_qualidade', 'modelo_id = ?', [id]) &&
            await filhos('injetora_modelos', 'modelo_id = ?', [id]) &&
            await filhos('aquecimentos_modelo', 'modelo_id = ?', [id]) &&
            await filhos('materiais', 'modelo_id = ?', [id]) &&
            await filhos('matrizes', 'modelo_id = ?', [id]) &&
            await filhos('configuracoes_injecao', 'modelo_id = ?', [id]);
        if (pode && ids.isNotEmpty) {
          final marcadores = List.filled(ids.length, '?').join(',');
          pode = await filhos('parametros', 'calcado_id IN ($marcadores)', ids);
        }
        return pode;
      case 'calcados':
        return await filhos('parametros', 'calcado_id = ?', [id]) &&
            await filhos('matriz_qualidade', 'calcado_id = ?', [id]);
      case 'categorias_material':
        return filhos('subcategorias_material', 'categoria_id = ?', [id]);
      default:
        return true;
    }
  }

  /// Versão por chave para tabelas com chave composta (ex.: vínculos).
  Future<bool> podeExcluirPorChave(
    String tabela,
    String where,
    List<Object?> argumentos,
  ) async {
    final db = await database;
    final registros = await db.query(
      tabela,
      columns: ['criado_por'],
      where: '$where AND deletado_em IS NULL',
      whereArgs: argumentos,
    );
    if (registros.isEmpty) return true;
    for (final registro in registros) {
      if (!await _podeExcluirCriador(registro['criado_por'])) return false;
    }
    return true;
  }

  Future<bool> _podeExcluirCriador(Object? criadoPor) async {
    final atual = await usuarioAtualId();
    if (atual == null) return true;
    final criador = criadoPor?.toString().trim() ?? '';
    if (criador.isEmpty) {
      // Dados anteriores à função de criador: só o administrador limpa.
      // O papel guardado precisa ser desta conta: em aparelho compartilhado,
      // a cópia de quem saiu não empresta o "administrador" para outra pessoa.
      final dono = (await lerConfiguracao('papel_usuario_id'))?.trim() ?? '';
      if (dono != atual) return false;
      return (await lerConfiguracao('papel_usuario')) == 'admin';
    }
    return criador == atual;
  }

  Future<void> _exigirExclusao(String tabela, String id) {
    return _exigirExclusaoPorChave(tabela, 'id = ?', [id]);
  }

  Future<void> _exigirExclusaoPorChave(
    String tabela,
    String where,
    List<Object?> argumentos,
  ) async {
    if (!await podeExcluirPorChave(tabela, where, argumentos)) {
      throw const PermissaoExclusaoException();
    }
  }

  /// Garante que todos os registros filhos ativos também pertencem à conta.
  ///
  /// Usado ao excluir um modelo/máquina: apagar o pai não pode levar junto o
  /// que outra pessoa adicionou. Filhos de outro dono bloqueiam a exclusão e
  /// o usuário recebe a explicação.
  Future<void> _exigirExclusaoDosFilhos(
    String tabela,
    String where,
    List<Object?> argumentos,
  ) {
    return _exigirExclusaoPorChave(tabela, where, argumentos);
  }

  /// Lê o criador atual de uma linha, para que um `INSERT OR REPLACE` feito
  /// para editar não troque o dono do registro.
  ///
  /// Devolve `null` quando a linha ainda não existe (registro novo). Quando a
  /// linha existe sem dono (dado antigo), devolve `''`, que o gatilho entende
  /// como "não carimbe": o registro continua reservado ao administrador.
  Future<String?> _criadorParaRegravar(
    Database db,
    String tabela,
    String id,
  ) async {
    final linhas = await db.query(
      tabela,
      columns: ['criado_por'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (linhas.isEmpty) return null;
    return linhas.first['criado_por']?.toString() ?? '';
  }

  Future<void> _aplicarGatilhosDeCriador(Database db) async {
    for (final tabela in tabelasComCriador) {
      final existe = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
        [tabela],
      );
      if (existe.isEmpty) continue;
      try {
        await db.execute('ALTER TABLE $tabela ADD COLUMN criado_por TEXT');
      } catch (_) {
        // A coluna já existe.
      }
      await db.execute('DROP TRIGGER IF EXISTS trg_criador_$tabela');
      await db.execute('''
        CREATE TRIGGER trg_criador_$tabela
        AFTER INSERT ON $tabela
        WHEN NEW.criado_por IS NULL
         AND COALESCE((
               SELECT valor FROM configuracao
                WHERE chave = 'aplicando_nuvem'
             ), '0') <> '1'
        BEGIN
          UPDATE $tabela
             SET criado_por = (
               SELECT valor FROM configuracao
                WHERE chave = 'id_usuario_atual'
             )
           WHERE rowid = NEW.rowid;
        END
      ''');
    }
  }

  Future<Database> _initDatabase() async {
    final dir = await getApplicationDocumentsDirectory();
    final path = join(dir.path, 'producao_calcados.db');
    final caminhoBackup = join(dir.path, 'producao_calcados.backup.db');
    _caminhoBanco = path;

    // Se uma atualização do aplicativo apagou/zerou o banco local (ou o
    // arquivo ficou corrompido), devolve a cópia guardada antes de instalar a
    // nova versão. Assim nenhum dado antigo é perdido no processo.
    await _restaurarBackupSeNecessario(path, caminhoBackup);

    try {
      return await openDatabase(
        path,
        version: 26,
        onCreate: _criarTabelas,
        onUpgrade: _onUpgrade,
      );
    } on DatabaseException {
      // Banco ilegível (por exemplo, interrompido no meio de uma migração).
      // Tenta mais uma vez a partir do backup antes de propagar o erro.
      if (await _restaurarBackup(path, caminhoBackup)) {
        return openDatabase(
          path,
          version: 26,
          onCreate: _criarTabelas,
          onUpgrade: _onUpgrade,
        );
      }
      rethrow;
    }
  }

  /// Devolve o backup apenas quando o banco principal sumiu ou ficou vazio.
  Future<void> _restaurarBackupSeNecessario(
    String caminhoBanco,
    String caminhoBackup,
  ) async {
    final banco = File(caminhoBanco);
    if (await banco.exists() && await banco.length() > 0) return;
    await _restaurarBackup(caminhoBanco, caminhoBackup);
  }

  /// Copia o backup por cima do banco principal. Devolve `false` quando não há
  /// backup válido para restaurar.
  Future<bool> _restaurarBackup(
    String caminhoBanco,
    String caminhoBackup,
  ) async {
    final backup = File(caminhoBackup);
    if (!await backup.exists() || await backup.length() == 0) return false;

    final banco = File(caminhoBanco);
    final temporario = File('$caminhoBanco.restaurando');
    try {
      if (await temporario.exists()) await temporario.delete();
      await backup.copy(temporario.path);
      if (await banco.exists()) await banco.delete();
      await temporario.rename(caminhoBanco);
      // Um WAL antigo do banco substituído não pertence mais ao arquivo novo.
      for (final sufixo in ['-wal', '-shm']) {
        final antigo = File('$caminhoBanco$sufixo');
        if (await antigo.exists()) await antigo.delete();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Guarda uma cópia consistente do banco antes de instalar uma atualização.
  ///
  /// A cópia fica na pasta privada do aplicativo e é restaurada
  /// automaticamente caso a versão nova encontre o banco ausente.
  Future<void> criarBackupAntesDeAtualizar() async {
    final dir = await getApplicationDocumentsDirectory();
    final origem = File(join(dir.path, 'producao_calcados.db'));
    if (!await origem.exists()) return;

    try {
      final db = await database;
      // Grava no arquivo principal tudo o que ainda está no WAL.
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {
      // Banco já fechado ou sem WAL: a cópia direta ainda é válida.
    }

    final destino = File(join(dir.path, 'producao_calcados.backup.db'));
    final temporario = File('${destino.path}.tmp');
    try {
      if (await temporario.exists()) await temporario.delete();
      await origem.copy(temporario.path);
      if (await destino.exists()) await destino.delete();
      await temporario.rename(destino.path);
      // Guarda também o WAL, caso alguma escrita tenha acontecido durante a
      // cópia. O SQLite reconstrói o `-shm` sozinho ao abrir.
      final wal = File('${origem.path}-wal');
      final walDestino = File('${destino.path}-wal');
      if (await wal.exists() && await wal.length() > 0) {
        await wal.copy(walDestino.path);
      } else if (await walDestino.exists()) {
        await walDestino.delete();
      }
    } catch (erro) {
      // Falha de backup nunca pode impedir a atualização.
      LogSeguro.erro('Backup local ignorado', erro);
    }
  }

  Future<void> _criarTabelas(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS configuracao (
        chave TEXT PRIMARY KEY,
        valor TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS injetoras (
        id TEXT PRIMARY KEY,
        nome TEXT NOT NULL,
        fabricante_modelo TEXT,
        observacoes TEXT,
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER,
        sincronizado INTEGER DEFAULT 0,
        deletado_em INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS modelos_sapato (
        id TEXT PRIMARY KEY,
        nome TEXT NOT NULL,
        pares_por_hora TEXT,
        codigo TEXT,
        cor TEXT,
        observacoes TEXT,
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER,
        sincronizado INTEGER DEFAULT 0,
        deletado_em INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS calcados (
        id TEXT PRIMARY KEY,
        modelo_id TEXT NOT NULL,
        numeracao TEXT NOT NULL,
        peso_gramas REAL,
        observacoes TEXT,
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER,
        sincronizado INTEGER DEFAULT 0,
        deletado_em INTEGER,
        FOREIGN KEY (modelo_id) REFERENCES modelos_sapato (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS injetora_modelos (
        injetora_id TEXT NOT NULL,
        modelo_id TEXT NOT NULL,
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER NOT NULL,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        deletado_em INTEGER,
        PRIMARY KEY (injetora_id, modelo_id),
        FOREIGN KEY (injetora_id) REFERENCES injetoras (id),
        FOREIGN KEY (modelo_id) REFERENCES modelos_sapato (id)
      )
    ''');

    await _criarTabelasMateriaisEAquecimento(db);
    await _criarTabelaConfiguracoesInjecao(db);
    await _criarTabelaConfiguracaoGeral(db);

    await db.execute('''
      CREATE TABLE IF NOT EXISTS parametros (
        id TEXT PRIMARY KEY,
        injetora_id TEXT NOT NULL,
        calcado_id TEXT NOT NULL,
        dosagem_gramas REAL,
        fluxo REAL,
        pressao REAL,
        tempo_ciclo_segundos INTEGER,
        observacao TEXT,
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER,
        sincronizado INTEGER DEFAULT 0,
        deletado_em INTEGER,
        FOREIGN KEY (injetora_id) REFERENCES injetoras (id),
        FOREIGN KEY (calcado_id) REFERENCES calcados (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS matriz_qualidade (
        id TEXT PRIMARY KEY,
        injetora_id TEXT,
        modelo_id TEXT NOT NULL,
        calcado_id TEXT NOT NULL,
        classificacao TEXT NOT NULL,
        bico REAL CHECK (bico IS NULL OR bico > 0),
        descricao TEXT,
        nome_usuario TEXT NOT NULL,
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER NOT NULL,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        deletado_em INTEGER,
        FOREIGN KEY (injetora_id) REFERENCES injetoras (id),
        FOREIGN KEY (modelo_id) REFERENCES modelos_sapato (id),
        FOREIGN KEY (calcado_id) REFERENCES calcados (id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_matriz_qualidade_atualizado_em '
      'ON matriz_qualidade(atualizado_em)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_matriz_qualidade_injetora '
      'ON matriz_qualidade(injetora_id)',
    );

    await _criarTabelaMatrizes(db);

    await db.execute('''
      CREATE TABLE IF NOT EXISTS historico (
        id TEXT PRIMARY KEY,
        tipo TEXT NOT NULL,
        tabela TEXT NOT NULL,
        registro_id TEXT NOT NULL,
        campo TEXT NOT NULL,
        valor_antigo TEXT,
        valor_novo TEXT,
        contexto TEXT,
        nome_usuario TEXT NOT NULL,
        data_hora INTEGER NOT NULL,
        sincronizado INTEGER DEFAULT 0,
        deletado_em INTEGER,
        usuario_id TEXT
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_historico_data_hora '
      'ON historico(data_hora DESC)',
    );

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_historico_usuario '
      'ON historico(usuario_id, data_hora DESC)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS conflitos (
        id TEXT PRIMARY KEY,
        tabela TEXT NOT NULL,
        registro_id TEXT NOT NULL,
        valor_local TEXT,
        valor_nuvem TEXT,
        criado_em INTEGER NOT NULL,
        deletado_em INTEGER
      )
    ''');

    await _criarTabelaObservacoes(db);
    await _criarTabelasAcoesMural(db);
    await _criarTabelasCategoriasMaterial(db);
    await _aplicarGatilhosDeCriador(db);
  }

  /// Fila de ações do mural que dependem do servidor (voto e comentário).
  ///
  /// O voto e o comentário agora têm autor no banco, então não podem ir junto
  /// no JSON da anotação. O aparelho guarda a intenção aqui e a sincronização
  /// chama a RPC certa; a fila só é apagada quando o servidor confirma.
  Future<void> _criarTabelasAcoesMural(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS observacao_votos_pendentes (
        observacao_id TEXT PRIMARY KEY,
        voto INTEGER NOT NULL,
        atualizado_em INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS observacao_comentarios_pendentes (
        observacao_id TEXT NOT NULL,
        comentario_id TEXT NOT NULL,
        texto TEXT NOT NULL,
        criado_em INTEGER NOT NULL,
        PRIMARY KEY (observacao_id, comentario_id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS observacao_comentarios_removidos (
        observacao_id TEXT NOT NULL,
        comentario_id TEXT NOT NULL,
        removido_em INTEGER NOT NULL,
        PRIMARY KEY (observacao_id, comentario_id)
      )
    ''');
  }

  Future<void> _criarTabelasCategoriasMaterial(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS categorias_material (
        id TEXT PRIMARY KEY,
        nome TEXT NOT NULL,
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER NOT NULL,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        deletado_em INTEGER
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_categorias_material_atualizado_em '
      'ON categorias_material(atualizado_em)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS subcategorias_material (
        id TEXT PRIMARY KEY,
        categoria_id TEXT NOT NULL,
        nome TEXT NOT NULL,
        percentual REAL,
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER NOT NULL,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        deletado_em INTEGER,
        FOREIGN KEY (categoria_id) REFERENCES categorias_material (id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_subcategorias_material_categoria '
      'ON subcategorias_material(categoria_id)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS materias_disponiveis (
        id TEXT PRIMARY KEY,
        nome TEXT NOT NULL,
        observacao TEXT,
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER NOT NULL,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        deletado_em INTEGER
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_materias_disponiveis_atualizado_em '
      'ON materias_disponiveis(atualizado_em)',
    );
  }

  Future<void> _criarTabelaObservacoes(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS observacoes (
        id TEXT PRIMARY KEY,
        texto TEXT NOT NULL,
        tag TEXT NOT NULL,
        nome_usuario TEXT NOT NULL,
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER NOT NULL,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        deletado_em INTEGER,
        fixado INTEGER NOT NULL DEFAULT 0,
        concluido INTEGER NOT NULL DEFAULT 0,
        cor TEXT,
        votos_positivos INTEGER NOT NULL DEFAULT 0,
        votos_negativos INTEGER NOT NULL DEFAULT 0,
        votos_usuarios TEXT NOT NULL DEFAULT '{}',
        comentarios TEXT NOT NULL DEFAULT '[]'
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_observacoes_atualizado_em '
      'ON observacoes(atualizado_em)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_observacoes_tag ON observacoes(tag)',
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Adiciona colunas de sincronização e soft delete nas tabelas da v1
      await db.execute(
        'ALTER TABLE injetoras ADD COLUMN sincronizado INTEGER DEFAULT 0',
      );
      await db.execute('ALTER TABLE injetoras ADD COLUMN deletado_em INTEGER');
      await db.execute(
        'ALTER TABLE modelos_sapato ADD COLUMN sincronizado INTEGER DEFAULT 0',
      );
      await db.execute(
        'ALTER TABLE modelos_sapato ADD COLUMN deletado_em INTEGER',
      );
      await db.execute(
        'ALTER TABLE dosagens ADD COLUMN sincronizado INTEGER DEFAULT 0',
      );
      await db.execute('ALTER TABLE dosagens ADD COLUMN deletado_em INTEGER');
      await db.execute(
        'ALTER TABLE historico ADD COLUMN sincronizado INTEGER DEFAULT 0',
      );
      await db.execute('ALTER TABLE historico ADD COLUMN deletado_em INTEGER');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS conflitos (
          id TEXT PRIMARY KEY,
          tabela TEXT NOT NULL,
          registro_id TEXT NOT NULL,
          valor_local TEXT,
          valor_nuvem TEXT,
          criado_em INTEGER NOT NULL,
          deletado_em INTEGER
        )
      ''');
    }

    if (oldVersion < 3) {
      // Migração v2 → v3: criar novas tabelas e migrar dosagens para parametros
      await db.execute('''
        CREATE TABLE IF NOT EXISTS calcados (
          id TEXT PRIMARY KEY,
          modelo_id TEXT NOT NULL,
          numeracao TEXT NOT NULL,
          observacoes TEXT,
          criado_em INTEGER NOT NULL,
          atualizado_em INTEGER,
          sincronizado INTEGER DEFAULT 0,
          deletado_em INTEGER,
          FOREIGN KEY (modelo_id) REFERENCES modelos_sapato (id)
        )
      ''');

      await db.execute('''
        CREATE TABLE IF NOT EXISTS injetora_modelos (
          injetora_id TEXT NOT NULL,
          modelo_id TEXT NOT NULL,
          criado_em INTEGER NOT NULL,
          deletado_em INTEGER,
          PRIMARY KEY (injetora_id, modelo_id),
          FOREIGN KEY (injetora_id) REFERENCES injetoras (id),
          FOREIGN KEY (modelo_id) REFERENCES modelos_sapato (id)
        )
      ''');

      await db.execute('''
        CREATE TABLE IF NOT EXISTS parametros (
          id TEXT PRIMARY KEY,
          injetora_id TEXT NOT NULL,
          calcado_id TEXT NOT NULL,
          dosagem_gramas REAL,
          fluxo REAL,
          pressao REAL,
          tempo_ciclo_segundos INTEGER,
          observacao TEXT,
          criado_em INTEGER NOT NULL,
          atualizado_em INTEGER,
          sincronizado INTEGER DEFAULT 0,
          deletado_em INTEGER,
          FOREIGN KEY (injetora_id) REFERENCES injetoras (id),
          FOREIGN KEY (calcado_id) REFERENCES calcados (id)
        )
      ''');

      // Remover coluna numeracoes de modelos_sapato (SQLite não suporta DROP COLUMN direto em versões antigas,
      // mas ignoramos o dado antigo; a coluna fica inutilizada)
      // Criar índices nas novas tabelas
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_calcados_atualizado_em ON calcados(atualizado_em)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_calcados_deletado_em ON calcados(deletado_em)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_calcados_modelo_id ON calcados(modelo_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_injetora_modelos_injetora ON injetora_modelos(injetora_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_injetora_modelos_modelo ON injetora_modelos(modelo_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_injetora_modelos_deletado_em ON injetora_modelos(deletado_em)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_parametros_atualizado_em ON parametros(atualizado_em)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_parametros_deletado_em ON parametros(deletado_em)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_parametros_injetora_id ON parametros(injetora_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_parametros_calcado_id ON parametros(calcado_id)',
      );

      // --- MIGRAÇÃO DOS DADOS EXISTENTES ---
      // 1. Para cada dosagem existente, criar parâmetros em cada calçado do modelo
      //    Se o modelo não tiver calçados, não migra (aviso será mostrado na tela)
      final dosagens = await db.query('dosagens', where: 'deletado_em IS NULL');

      for (final dos in dosagens) {
        final injetoraId = dos['injetora_id'] as String;
        final modeloId = dos['modelo_id'] as String;
        final pesoGramas = (dos['peso_gramas'] as num?)?.toDouble() ?? 0.0;
        final tempoCiclo = dos['tempo_ciclo_segundos'] as int?;
        final observacao = dos['observacao'] as String?;
        final criadoEm = dos['criado_em'] as int? ?? 0;
        final atualizadoEm = dos['atualizado_em'] as int?;

        // Vincula injetora ↔ modelo
        await db.insert('injetora_modelos', {
          'injetora_id': injetoraId,
          'modelo_id': modeloId,
          'criado_em': criadoEm,
          'deletado_em': null,
        }, conflictAlgorithm: ConflictAlgorithm.replace);

        // Busca calçados deste modelo
        final calcados = await db.query(
          'calcados',
          where: 'modelo_id = ? AND deletado_em IS NULL',
          whereArgs: [modeloId],
        );

        for (final calc in calcados) {
          final calcadoId = calc['id'] as String;
          await db.insert('parametros', {
            'id': _uuid.v4(),
            'injetora_id': injetoraId,
            'calcado_id': calcadoId,
            'dosagem_gramas': pesoGramas,
            'fluxo': null,
            'pressao': null,
            'tempo_ciclo_segundos': tempoCiclo,
            'observacao': observacao,
            'criado_em': criadoEm,
            'atualizado_em': atualizadoEm,
            'sincronizado': 0,
            'deletado_em': null,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
    }

    if (oldVersion < 4) {
      for (final tabela in [
        'injetoras',
        'modelos_sapato',
        'calcados',
        'parametros',
      ]) {
        final linhas = await db.query(
          tabela,
          columns: ['rowid'],
          where: 'id IS NULL',
        );
        for (final linha in linhas) {
          await db.update(
            tabela,
            {'id': _uuid.v4(), 'sincronizado': 0},
            where: 'rowid = ?',
            whereArgs: [linha['rowid']],
          );
        }
      }
    }

    if (oldVersion < 5) {
      final colunas = await db.rawQuery('PRAGMA table_info(injetora_modelos)');
      if (!colunas.any((coluna) => coluna['name'] == 'atualizado_em')) {
        await db.execute(
          'ALTER TABLE injetora_modelos ADD COLUMN atualizado_em INTEGER',
        );
      }
      if (!colunas.any((coluna) => coluna['name'] == 'sincronizado')) {
        await db.execute(
          'ALTER TABLE injetora_modelos ADD COLUMN sincronizado INTEGER NOT NULL DEFAULT 0',
        );
      }
      await db.execute(
        'UPDATE injetora_modelos SET atualizado_em = criado_em WHERE atualizado_em IS NULL',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_injetora_modelos_atualizado_em ON injetora_modelos(atualizado_em)',
      );
    }

    if (oldVersion < 6) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS matriz_qualidade (
          id TEXT PRIMARY KEY,
          injetora_id TEXT NOT NULL,
          modelo_id TEXT NOT NULL,
          calcado_id TEXT NOT NULL,
          classificacao TEXT NOT NULL,
          bico REAL CHECK (bico IS NULL OR bico > 0),
          descricao TEXT,
          nome_usuario TEXT NOT NULL,
          criado_em INTEGER NOT NULL,
          atualizado_em INTEGER NOT NULL,
          sincronizado INTEGER NOT NULL DEFAULT 0,
          deletado_em INTEGER,
          FOREIGN KEY (injetora_id) REFERENCES injetoras (id),
          FOREIGN KEY (modelo_id) REFERENCES modelos_sapato (id),
          FOREIGN KEY (calcado_id) REFERENCES calcados (id)
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_matriz_qualidade_atualizado_em '
        'ON matriz_qualidade(atualizado_em)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_matriz_qualidade_injetora '
        'ON matriz_qualidade(injetora_id)',
      );
    }

    if (oldVersion < 7) {
      await db.execute('ALTER TABLE calcados ADD COLUMN peso_gramas REAL');
    }

    if (oldVersion < 9) {
      await _criarTabelasMateriaisEAquecimento(db);
      await _migrarAquecimentoPorNumeracao(db);
    }

    if (oldVersion < 10) {
      final colunas = await db.rawQuery('PRAGMA table_info(matriz_qualidade)');
      if (!colunas.any((coluna) => coluna['name'] == 'bico')) {
        await db.execute(
          'ALTER TABLE matriz_qualidade ADD COLUMN '
          'bico REAL CHECK (bico IS NULL OR bico > 0)',
        );
      }
    }

    if (oldVersion < 11) {
      await _criarTabelaConfiguracoesInjecao(db);
    }

    if (oldVersion < 12) {
      await _criarTabelaConfiguracaoGeral(db);
    }

    if (oldVersion < 13) {
      await _criarTabelaMatrizes(db);
    }

    if (oldVersion < 14) {
      final colunas = await db.rawQuery('PRAGMA table_info(materiais)');
      if (!colunas.any((coluna) => coluna['name'] == 'numeracao')) {
        await db.execute('ALTER TABLE materiais ADD COLUMN numeracao TEXT');
      }
    }

    if (oldVersion < 15) {
      await _criarTabelaObservacoes(db);
    }

    if (oldVersion < 16) {
      final colunas = await db.rawQuery('PRAGMA table_info(observacoes)');
      bool temColuna(String nome) =>
          colunas.any((coluna) => coluna['name'] == nome);
      if (!temColuna('fixado')) {
        await db.execute(
          'ALTER TABLE observacoes ADD COLUMN fixado INTEGER NOT NULL DEFAULT 0',
        );
      }
      if (!temColuna('concluido')) {
        await db.execute(
          'ALTER TABLE observacoes ADD COLUMN concluido INTEGER NOT NULL DEFAULT 0',
        );
      }
      if (!temColuna('cor')) {
        await db.execute('ALTER TABLE observacoes ADD COLUMN cor TEXT');
      }
    }

    if (oldVersion < 17) {
      final colunas = await db.rawQuery('PRAGMA table_info(observacoes)');
      final temComentarios = colunas.any((c) => c['name'] == 'comentarios');
      if (!temComentarios) {
        await db.execute(
          "ALTER TABLE observacoes ADD COLUMN comentarios TEXT NOT NULL DEFAULT '[]'",
        );
      }
    }

    if (oldVersion < 18) {
      final colunas = await db.rawQuery('PRAGMA table_info(modelos_sapato)');
      final temParesPorHora = colunas.any((c) => c['name'] == 'pares_por_hora');
      if (!temParesPorHora) {
        await db.execute(
          'ALTER TABLE modelos_sapato ADD COLUMN pares_por_hora TEXT',
        );
      }
    }

    if (oldVersion < 19) {
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_historico_data_hora '
        'ON historico(data_hora DESC)',
      );
    }

    if (oldVersion < 20) {
      // Migração v19 → v20: adiciona colunas de votação aos recados/anotações
      await db.execute(
        'ALTER TABLE observacoes ADD COLUMN votos_positivos INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute(
        'ALTER TABLE observacoes ADD COLUMN votos_negativos INTEGER NOT NULL DEFAULT 0',
      );
      // Categorias de materiais, subcategorias (%) e matérias disponíveis.
      await _criarTabelasCategoriasMaterial(db);
    }

    if (oldVersion < 21) {
      // Migração v20 → v21: guarda o voto de cada usuário para permitir
      // alternar entre 👍/👎 sem somar votos repetidos.
      final colunas = await db.rawQuery('PRAGMA table_info(observacoes)');
      final temVotosUsuarios = colunas.any(
        (coluna) => coluna['name'] == 'votos_usuarios',
      );
      if (!temVotosUsuarios) {
        await db.execute(
          "ALTER TABLE observacoes ADD COLUMN votos_usuarios TEXT NOT NULL DEFAULT '{}'",
        );
      }
    }

    if (oldVersion < 22) {
      // Migração v21 → v22: recontar os votos a partir do mapa por usuário.
      // Votos antigos que não têm dono (contadores inflados pelo bug) zeram.
      await _recontarVotosObservacoes(db);
    }

    if (oldVersion < 23) {
      // A máquina passou a ser opcional na classificação de peças.
      await _tornarInjetoraOpcionalNaMatriz(db);
    }

    if (oldVersion < 24) {
      // Guarda quem adicionou cada registro: só o criador pode excluir.
      await _aplicarGatilhosDeCriador(db);
    }

    if (oldVersion < 25) {
      // Autor do histórico: a aba Usuários mostra a atividade por pessoa.
      final colunas = await db.rawQuery('PRAGMA table_info(historico)');
      if (!colunas.any((coluna) => coluna['name'] == 'usuario_id')) {
        await db.execute('ALTER TABLE historico ADD COLUMN usuario_id TEXT');
      }
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_historico_usuario '
        'ON historico(usuario_id, data_hora DESC)',
      );
    }

    if (oldVersion < 26) {
      // Voto e comentário passam a ter autor no servidor: o aparelho guarda a
      // intenção numa fila até a RPC confirmar.
      await _criarTabelasAcoesMural(db);
    }

    // Rede de segurança: se alguma migração antiga deixou de criar uma tabela
    // ou índice, o esquema atual é aplicado sem apagar nada do que já existe.
    await _criarTabelas(db, newVersion);
  }

  /// Recria `matriz_qualidade` com `injetora_id` anulável.
  ///
  /// O SQLite não remove o `NOT NULL` com `ALTER TABLE`, então a tabela é
  /// recriada e os registros existentes são copiados antes de trocar.
  Future<void> _tornarInjetoraOpcionalNaMatriz(Database db) async {
    final colunas = await db.rawQuery('PRAGMA table_info(matriz_qualidade)');
    final injetora = colunas.where((c) => c['name'] == 'injetora_id').toList();
    if (injetora.isEmpty || (injetora.first['notnull'] as int? ?? 0) == 0) {
      return;
    }

    await db.execute(
      'ALTER TABLE matriz_qualidade RENAME TO matriz_qualidade_antiga',
    );
    await db.execute('''
      CREATE TABLE matriz_qualidade (
        id TEXT PRIMARY KEY,
        injetora_id TEXT,
        modelo_id TEXT NOT NULL,
        calcado_id TEXT NOT NULL,
        classificacao TEXT NOT NULL,
        bico REAL CHECK (bico IS NULL OR bico > 0),
        descricao TEXT,
        nome_usuario TEXT NOT NULL,
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER NOT NULL,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        deletado_em INTEGER,
        FOREIGN KEY (injetora_id) REFERENCES injetoras (id),
        FOREIGN KEY (modelo_id) REFERENCES modelos_sapato (id),
        FOREIGN KEY (calcado_id) REFERENCES calcados (id)
      )
    ''');
    await db.execute('''
      INSERT INTO matriz_qualidade (
        id, injetora_id, modelo_id, calcado_id, classificacao, bico,
        descricao, nome_usuario, criado_em, atualizado_em, sincronizado,
        deletado_em
      )
      SELECT
        id, injetora_id, modelo_id, calcado_id, classificacao, bico,
        descricao, nome_usuario, criado_em, atualizado_em, sincronizado,
        deletado_em
      FROM matriz_qualidade_antiga
    ''');
    await db.execute('DROP TABLE matriz_qualidade_antiga');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_matriz_qualidade_atualizado_em '
      'ON matriz_qualidade(atualizado_em)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_matriz_qualidade_injetora '
      'ON matriz_qualidade(injetora_id)',
    );
  }

  /// Acerta os contadores de votos de todas as anotações com base no mapa
  /// `votos_usuarios`. Votos legados sem dono deixam de ser contados.
  Future<void> _recontarVotosObservacoes(Database db) async {
    final linhas = await db.query(
      'observacoes',
      columns: ['id', 'votos_usuarios'],
    );
    for (final linha in linhas) {
      final votos = Observacao.decodeVotosUsuarios(linha['votos_usuarios']);
      final positivos = votos.values.where((v) => v == 1).length;
      final negativos = votos.values.where((v) => v == -1).length;
      await db.update(
        'observacoes',
        {'votos_positivos': positivos, 'votos_negativos': negativos},
        where: 'id = ?',
        whereArgs: [linha['id']],
      );
    }
  }

  Future<void> _criarTabelaMatrizes(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS matrizes (
        id TEXT PRIMARY KEY,
        modelo_id TEXT NOT NULL,
        nome TEXT NOT NULL,
        bico_mm REAL NOT NULL CHECK (bico_mm > 0),
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER NOT NULL,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        deletado_em INTEGER,
        FOREIGN KEY (modelo_id) REFERENCES modelos_sapato (id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_matrizes_atualizado_em '
      'ON matrizes(atualizado_em)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_matrizes_modelo_id '
      'ON matrizes(modelo_id)',
    );
  }

  Future<void> _criarTabelaConfiguracaoGeral(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS configuracao_geral (
        id TEXT PRIMARY KEY,
        itens_json TEXT NOT NULL,
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER NOT NULL,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        deletado_em INTEGER
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_configuracao_geral_atualizado_em '
      'ON configuracao_geral(atualizado_em)',
    );
  }

  Future<void> _criarTabelaConfiguracoesInjecao(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS configuracoes_injecao (
        id TEXT PRIMARY KEY,
        injetora_id TEXT NOT NULL,
        modelo_id TEXT NOT NULL,
        resfriamento REAL CHECK (resfriamento IS NULL OR resfriamento > 0),
        temperatura_bico REAL CHECK (temperatura_bico IS NULL OR temperatura_bico > 0),
        zona_1 REAL CHECK (zona_1 IS NULL OR zona_1 > 0),
        zona_2 REAL CHECK (zona_2 IS NULL OR zona_2 > 0),
        zona_3 REAL CHECK (zona_3 IS NULL OR zona_3 > 0),
        fluxo REAL CHECK (fluxo IS NULL OR fluxo > 0),
        pressao REAL CHECK (pressao IS NULL OR pressao > 0),
        dosagem_gramas REAL CHECK (dosagem_gramas IS NULL OR dosagem_gramas > 0),
        peso_gramas REAL CHECK (peso_gramas IS NULL OR peso_gramas > 0),
        descricao TEXT,
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER NOT NULL,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        deletado_em INTEGER,
        UNIQUE (injetora_id, modelo_id),
        FOREIGN KEY (injetora_id) REFERENCES injetoras (id),
        FOREIGN KEY (modelo_id) REFERENCES modelos_sapato (id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_configuracoes_injecao_atualizado_em '
      'ON configuracoes_injecao(atualizado_em)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_configuracoes_injecao_injetora '
      'ON configuracoes_injecao(injetora_id)',
    );
  }

  Future<void> _criarTabelasMateriaisEAquecimento(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS aquecimentos_modelo (
        id TEXT PRIMARY KEY,
        injetora_id TEXT NOT NULL,
        modelo_id TEXT NOT NULL,
        aquecimento REAL NOT NULL CHECK (aquecimento > 0),
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER NOT NULL,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        deletado_em INTEGER,
        UNIQUE (injetora_id, modelo_id),
        FOREIGN KEY (injetora_id) REFERENCES injetoras (id),
        FOREIGN KEY (modelo_id) REFERENCES modelos_sapato (id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_aquecimentos_modelo_atualizado_em '
      'ON aquecimentos_modelo(atualizado_em)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_aquecimentos_modelo_injetora '
      'ON aquecimentos_modelo(injetora_id)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS materiais (
        id TEXT PRIMARY KEY,
        modelo_id TEXT NOT NULL,
        titulo TEXT NOT NULL,
        numeracao TEXT,
        densidade_g_cm3 REAL NOT NULL CHECK (densidade_g_cm3 > 0),
        volume_cm3 REAL NOT NULL CHECK (volume_cm3 > 0),
        peso_gramas REAL NOT NULL CHECK (peso_gramas > 0),
        criado_em INTEGER NOT NULL,
        atualizado_em INTEGER,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        deletado_em INTEGER,
        FOREIGN KEY (modelo_id) REFERENCES modelos_sapato (id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_materiais_atualizado_em '
      'ON materiais(atualizado_em)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_materiais_modelo_id '
      'ON materiais(modelo_id)',
    );
  }

  Future<void> _migrarAquecimentoPorNumeracao(Database db) async {
    final colunas = await db.rawQuery('PRAGMA table_info(parametros)');
    if (!colunas.any((coluna) => coluna['name'] == 'aquecimento')) return;

    final registros = await db.rawQuery('''
      SELECT p.injetora_id, c.modelo_id, p.aquecimento, p.criado_em,
             COALESCE(p.atualizado_em, p.criado_em) AS atualizado_em
      FROM parametros p
      JOIN calcados c ON c.id = p.calcado_id
      JOIN injetora_modelos im
        ON im.injetora_id = p.injetora_id
       AND im.modelo_id = c.modelo_id
       AND im.deletado_em IS NULL
      WHERE p.aquecimento IS NOT NULL
        AND p.aquecimento > 0
        AND p.deletado_em IS NULL
        AND c.deletado_em IS NULL
      ORDER BY COALESCE(p.atualizado_em, p.criado_em) DESC, p.id DESC
    ''');

    final migrados = <String>{};
    for (final registro in registros) {
      final injetoraId = registro['injetora_id'] as String;
      final modeloId = registro['modelo_id'] as String;
      final id = AquecimentoModelo.idPara(injetoraId, modeloId);
      if (!migrados.add(id)) continue;

      final agora = DateTime.now().millisecondsSinceEpoch;
      await db.insert('aquecimentos_modelo', {
        'id': id,
        'injetora_id': injetoraId,
        'modelo_id': modeloId,
        'aquecimento': (registro['aquecimento'] as num).toDouble(),
        'criado_em': (registro['criado_em'] as num?)?.toInt() ?? agora,
        'atualizado_em': (registro['atualizado_em'] as num?)?.toInt() ?? agora,
        'sincronizado': 0,
        'deletado_em': null,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  // ---------- NOME DO USUÁRIO ----------
  Future<String?> getNomeUsuario() async {
    final db = await database;
    final result = await db.query(
      'configuracao',
      where: 'chave = ?',
      whereArgs: ['nome_usuario'],
    );
    if (result.isEmpty) return null;
    return result.first['valor'] as String?;
  }

  Future<void> salvarNomeUsuario(String nome) async {
    final db = await database;
    await db.insert('configuracao', {
      'chave': 'nome_usuario',
      'valor': nome,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> salvarConfiguracao(String chave, String valor) async {
    final db = await database;
    await db.insert('configuracao', {
      'chave': chave,
      'valor': valor,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String?> lerConfiguracao(String chave) async {
    final db = await database;
    final result = await db.query(
      'configuracao',
      where: 'chave = ?',
      whereArgs: [chave],
    );
    if (result.isEmpty) return null;
    return result.first['valor'] as String?;
  }

  Future<int> excluirConfiguracao(String chave) async {
    final db = await database;
    return db.delete('configuracao', where: 'chave = ?', whereArgs: [chave]);
  }

  /// Lê de uma só vez todas as configurações cujo nome começa com [prefixo].
  Future<Map<String, String>> lerConfiguracoesComPrefixo(String prefixo) async {
    final db = await database;
    final result = await db.query(
      'configuracao',
      where: 'chave LIKE ?',
      whereArgs: ['$prefixo%'],
    );
    return {
      for (final linha in result)
        linha['chave'] as String: (linha['valor'] as String?) ?? '',
    };
  }

  // ---------- INJETORAS ----------
  Future<List<Injetora>> getInjetoras() async {
    final db = await database;
    final maps = await db.query(
      'injetoras',
      where: 'deletado_em IS NULL',
      orderBy: 'nome ASC',
    );
    return List.generate(maps.length, (i) => Injetora.fromMap(maps[i]));
  }

  /// Injetoras que já têm vínculo com o modelo, usadas para escolher
  /// automaticamente onde salvar uma configuração lida de imagem.
  Future<List<Injetora>> getInjetorasDoModelo(String modeloId) async {
    final db = await database;
    final maps = await db.rawQuery(
      'SELECT i.* FROM injetoras i '
      'INNER JOIN injetora_modelos im ON im.injetora_id = i.id '
      'WHERE im.modelo_id = ? AND im.deletado_em IS NULL '
      'AND i.deletado_em IS NULL '
      'ORDER BY i.nome ASC',
      [modeloId],
    );
    return List.generate(maps.length, (i) => Injetora.fromMap(maps[i]));
  }

  /// Injetoras que compartilham pelo menos um modelo com esta.
  ///
  /// Usada na cópia de configuração entre máquinas: só faz sentido oferecer
  /// uma máquina se algum modelo das duas estiver vinculado às duas.
  Future<List<Injetora>> getInjetorasQueCompartilhamModelo(
    String injetoraId,
  ) async {
    final db = await database;
    final maps = await db.rawQuery(
      'SELECT DISTINCT i.* FROM injetoras i '
      'INNER JOIN injetora_modelos im ON im.injetora_id = i.id '
      'WHERE i.deletado_em IS NULL AND im.deletado_em IS NULL '
      'AND i.id <> ? '
      'AND im.modelo_id IN ('
      '  SELECT modelo_id FROM injetora_modelos '
      '   WHERE injetora_id = ? AND deletado_em IS NULL'
      ') '
      'ORDER BY i.nome ASC',
      [injetoraId, injetoraId],
    );
    return List.generate(maps.length, (i) => Injetora.fromMap(maps[i]));
  }

  Future<List<ModeloSapato>> getModelosDaInjetora(String injetoraId) async {
    final ids = await getModeloIdsVinculadosAInjetora(injetoraId);
    if (ids.isEmpty) return const [];
    final db = await database;
    final placeholders = List.filled(ids.length, '?').join(',');
    final maps = await db.query(
      'modelos_sapato',
      where: 'id IN ($placeholders) AND deletado_em IS NULL',
      whereArgs: ids,
      orderBy: 'nome ASC',
    );
    return List.generate(maps.length, (i) => ModeloSapato.fromMap(maps[i]));
  }

  Future<List<Calcado>> getCalcadosDoModelo(String modeloId) async {
    final db = await database;
    final maps = await db.query(
      'calcados',
      where: 'modelo_id = ? AND deletado_em IS NULL',
      whereArgs: [modeloId],
      orderBy: 'numeracao ASC',
    );
    return List.generate(maps.length, (i) => Calcado.fromMap(maps[i]));
  }

  Future<void> registrarAberturaInjetora(String injetoraId) async {
    final chave = 'acessos_injetora_$injetoraId';
    final valorAtual = await lerConfiguracao(chave);
    // Um contador corrompido não pode derrubar a tela: recomeça do zero.
    final acessos = int.tryParse(valorAtual ?? '') ?? 0;
    await salvarConfiguracao(chave, '${acessos + 1}');
  }

  Future<Injetora?> getInjetoraMaisAcessada() async {
    final injetoras = await getInjetoras();
    if (injetoras.isEmpty) return null;
    // Lê todos os contadores de uma vez em vez de consultar um por injetora.
    final acessos = await lerConfiguracoesComPrefixo('acessos_injetora_');
    Injetora? maisAcessada;
    var maiorContagem = 0;

    for (final injetora in injetoras) {
      final valor = acessos['acessos_injetora_${injetora.id}'];
      final acessosInjetora = int.tryParse(valor ?? '') ?? 0;
      if (acessosInjetora > maiorContagem) {
        maiorContagem = acessosInjetora;
        maisAcessada = injetora;
      }
    }
    // Se nenhuma foi aberta ainda, usa a primeira em vez de fingir que não
    // existe máquina (o que levava a cadastrar outra sem querer).
    return maisAcessada ?? injetoras.first;
  }

  Future<int> contarModelosPorInjetora(String injetoraId) async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(DISTINCT modelo_id) as total FROM injetora_modelos WHERE injetora_id = ? AND deletado_em IS NULL',
      [injetoraId],
    );
    return result.first['total'] as int? ?? 0;
  }

  /// Resumo usado no painel inicial: totais, pendências do dia e as últimas
  /// peças classificadas.
  Future<Map<String, Object?>> resumoInicio() async {
    final db = await database;
    final agora = DateTime.now();
    final inicioDoDia = DateTime(
      agora.year,
      agora.month,
      agora.day,
    ).millisecondsSinceEpoch;

    final resumo = await db.rawQuery(
      '''
      SELECT
        (SELECT COUNT(*) FROM injetoras WHERE deletado_em IS NULL) AS maquinas,
        (SELECT COUNT(*) FROM modelos_sapato WHERE deletado_em IS NULL) AS modelos,
        (SELECT COUNT(*) FROM matriz_qualidade
          WHERE deletado_em IS NULL AND criado_em >= ?) AS pecas_hoje,
        (SELECT COUNT(*) FROM conflitos WHERE deletado_em IS NULL) AS conflitos,
        (SELECT COUNT(*) FROM injetoras WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM modelos_sapato WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM calcados WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM injetora_modelos WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM materiais WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM aquecimentos_modelo WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM configuracoes_injecao WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM configuracao_geral WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM parametros WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM matriz_qualidade WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM matrizes WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM observacoes WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM categorias_material WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM subcategorias_material WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM materias_disponiveis WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM historico
          WHERE sincronizado = 0 AND deletado_em IS NULL) AS pendencias
      ''',
      [inicioDoDia],
    );

    final ultimas = await db.rawQuery('''
      SELECT
        mq.classificacao,
        mq.criado_em,
        m.nome AS modelo_nome,
        c.numeracao,
        i.nome AS injetora_nome
      FROM matriz_qualidade mq
      JOIN modelos_sapato m ON m.id = mq.modelo_id
      JOIN calcados c ON c.id = mq.calcado_id
      LEFT JOIN injetoras i ON i.id = mq.injetora_id
      WHERE mq.deletado_em IS NULL
      ORDER BY mq.criado_em DESC
      LIMIT 5
    ''');

    return {'resumo': resumo.first, 'ultimas': ultimas};
  }

  Future<String> inserirInjetora(Injetora injetora) async {
    final db = await database;
    final id = injetora.id ?? _uuid.v4();
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.insert('injetoras', {
      ...injetora.toMap(),
      'id': id,
      'criado_por': await _criadorParaRegravar(db, 'injetoras', id),
      'atualizado_em': agora,
      'sincronizado': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return id;
  }

  /// Verifica se já existe uma injetora com esse nome (não excluída).
  /// [excluiId] ignora o próprio registro em edição.
  Future<bool> nomeInjetoraExiste(String nome, {String? excluiId}) async {
    final db = await database;
    final maps = await db.query(
      'injetoras',
      where:
          'LOWER(nome) = LOWER(?) AND deletado_em IS NULL${excluiId != null ? ' AND id <> ?' : ''}',
      whereArgs: excluiId != null ? [nome, excluiId] : [nome],
    );
    return maps.isNotEmpty;
  }

  Future<int> atualizarInjetora(Injetora injetora) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return await db.update(
      'injetoras',
      {...injetora.toMap(), 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ?',
      whereArgs: [injetora.id],
    );
  }

  Future<int> excluirInjetora(String id) async {
    final db = await database;
    await _exigirExclusao('injetoras', id);
    await _exigirExclusaoDosFilhos('injetora_modelos', 'injetora_id = ?', [id]);
    await _exigirExclusaoDosFilhos('parametros', 'injetora_id = ?', [id]);
    await _exigirExclusaoDosFilhos('aquecimentos_modelo', 'injetora_id = ?', [
      id,
    ]);
    await _exigirExclusaoDosFilhos('configuracoes_injecao', 'injetora_id = ?', [
      id,
    ]);
    await _exigirExclusaoDosFilhos('matriz_qualidade', 'injetora_id = ?', [id]);
    final agora = DateTime.now().millisecondsSinceEpoch;
    final dados = {
      'deletado_em': agora,
      'atualizado_em': agora,
      'sincronizado': 0,
    };
    // Soft delete nos vínculos injetora_modelos
    await db.update(
      'injetora_modelos',
      dados,
      where: 'injetora_id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
    // Soft delete nos parametros vinculados
    await db.update(
      'parametros',
      dados,
      where: 'injetora_id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
    await db.update(
      'aquecimentos_modelo',
      dados,
      where: 'injetora_id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
    await db.update(
      'configuracoes_injecao',
      dados,
      where: 'injetora_id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
    await db.update(
      'matriz_qualidade',
      dados,
      where: 'injetora_id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
    // Soft delete na injetora
    return await db.update(
      'injetoras',
      dados,
      where: 'id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
  }

  // ---------- MODELOS ----------
  Future<List<ModeloSapato>> getModelos({String? busca}) async {
    final db = await database;
    if (busca != null && busca.isNotEmpty) {
      final maps = await db.query(
        'modelos_sapato',
        where: 'deletado_em IS NULL AND (nome LIKE ? OR codigo LIKE ?)',
        whereArgs: ['%$busca%', '%$busca%'],
        orderBy: 'nome ASC',
      );
      return List.generate(maps.length, (i) => ModeloSapato.fromMap(maps[i]));
    }
    final maps = await db.query(
      'modelos_sapato',
      where: 'deletado_em IS NULL',
      orderBy: 'nome ASC',
    );
    return List.generate(maps.length, (i) => ModeloSapato.fromMap(maps[i]));
  }

  Future<ModeloSapato?> getModeloPorId(String id) async {
    final db = await database;
    final maps = await db.query(
      'modelos_sapato',
      where: 'id = ? AND deletado_em IS NULL',
      whereArgs: [id],
      limit: 1,
    );
    return maps.isEmpty ? null : ModeloSapato.fromMap(maps.first);
  }

  Future<List<MaterialModelo>> getMateriais({String? modeloId}) async {
    final db = await database;
    final maps = await db.query(
      'materiais',
      where: modeloId == null
          ? 'deletado_em IS NULL'
          : 'deletado_em IS NULL AND modelo_id = ?',
      whereArgs: modeloId == null ? null : [modeloId],
      orderBy: 'titulo COLLATE NOCASE ASC',
    );
    return maps.map(MaterialModelo.fromMap).toList();
  }

  Future<String> inserirMaterial(MaterialModelo material) async {
    _validarMaterial(material);
    final db = await database;
    final id = material.id ?? _uuid.v4();
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.insert('materiais', {
      ...material.toMap(),
      'id': id,
      'criado_por': await _criadorParaRegravar(db, 'materiais', id),
      'atualizado_em': agora,
      'sincronizado': 0,
      'deletado_em': null,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return id;
  }

  Future<int> atualizarMaterial(MaterialModelo material) async {
    _validarMaterial(material);
    final id = material.id;
    if (id == null) {
      throw ArgumentError.value(id, 'material.id', 'Não pode ser nulo');
    }
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'materiais',
      {
        ...material.toMap(),
        'atualizado_em': agora,
        'sincronizado': 0,
        'deletado_em': null,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> excluirMaterial(String id) async {
    final db = await database;
    await _exigirExclusao('materiais', id);
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'materiais',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
  }

  /// Reativa um material removido. Usado pelo botão "Desfazer" do aviso.
  Future<int> restaurarMaterial(String id) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'materiais',
      {'deletado_em': null, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  void _validarMaterial(MaterialModelo material) {
    if (material.modeloId.isEmpty || material.titulo.trim().isEmpty) {
      throw const FormatException(
        'Modelo e título do material são obrigatórios.',
      );
    }
    if (!material.densidadeGcm3.isFinite ||
        material.densidadeGcm3 <= 0 ||
        !material.volumeCm3.isFinite ||
        material.volumeCm3 <= 0 ||
        !material.pesoGramas.isFinite ||
        material.pesoGramas <= 0) {
      throw const FormatException(
        'Densidade, volume e peso devem ser números positivos.',
      );
    }
  }

  Future<String> inserirModelo(ModeloSapato modelo) async {
    final db = await database;
    final id = modelo.id ?? _uuid.v4();
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.insert('modelos_sapato', {
      ...modelo.toMap(),
      'id': id,
      'criado_por': await _criadorParaRegravar(db, 'modelos_sapato', id),
      'atualizado_em': agora,
      'sincronizado': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return id;
  }

  /// Verifica se já existe um modelo com esse nome (não excluído).
  /// [excluiId] ignora o próprio registro em edição.
  Future<bool> nomeModeloExiste(String nome, {String? excluiId}) async {
    final db = await database;
    final maps = await db.query(
      'modelos_sapato',
      where:
          'LOWER(nome) = LOWER(?) AND deletado_em IS NULL${excluiId != null ? ' AND id <> ?' : ''}',
      whereArgs: excluiId != null ? [nome, excluiId] : [nome],
    );
    return maps.isNotEmpty;
  }

  Future<int> atualizarModelo(ModeloSapato modelo) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return await db.update(
      'modelos_sapato',
      {...modelo.toMap(), 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ?',
      whereArgs: [modelo.id],
    );
  }

  Future<int> excluirModelo(String id) async {
    final db = await database;
    await _exigirExclusao('modelos_sapato', id);
    await _exigirExclusaoDosFilhos('calcados', 'modelo_id = ?', [id]);
    await _exigirExclusaoDosFilhos('matriz_qualidade', 'modelo_id = ?', [id]);
    await _exigirExclusaoDosFilhos('injetora_modelos', 'modelo_id = ?', [id]);
    await _exigirExclusaoDosFilhos('aquecimentos_modelo', 'modelo_id = ?', [
      id,
    ]);
    await _exigirExclusaoDosFilhos('materiais', 'modelo_id = ?', [id]);
    await _exigirExclusaoDosFilhos('matrizes', 'modelo_id = ?', [id]);
    await _exigirExclusaoDosFilhos('configuracoes_injecao', 'modelo_id = ?', [
      id,
    ]);
    final calcadosDoModelo = await db.query(
      'calcados',
      columns: ['id'],
      where: 'modelo_id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
    final idsCalcados = calcadosDoModelo
        .map((registro) => registro['id'])
        .whereType<String>()
        .toList();
    if (idsCalcados.isNotEmpty) {
      final marcadores = List.filled(idsCalcados.length, '?').join(',');
      await _exigirExclusaoDosFilhos(
        'parametros',
        'calcado_id IN ($marcadores)',
        idsCalcados,
      );
    }
    final agora = DateTime.now().millisecondsSinceEpoch;
    final dados = {
      'deletado_em': agora,
      'atualizado_em': agora,
      'sincronizado': 0,
    };
    return db.transaction((txn) async {
      // Parâmetros ligados às numerações deste modelo. A consulta precisa ser
      // feita antes de marcar os calçados como excluídos.
      final calcados = await txn.query(
        'calcados',
        columns: ['id'],
        where: 'modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [id],
      );
      final calcadoIds = calcados
          .map((calcado) => calcado['id'] as String)
          .toList();
      if (calcadoIds.isNotEmpty) {
        final placeholders = List.filled(calcadoIds.length, '?').join(',');
        await txn.update(
          'parametros',
          dados,
          where: 'calcado_id IN ($placeholders) AND deletado_em IS NULL',
          whereArgs: calcadoIds,
        );
      }
      await txn.update(
        'matriz_qualidade',
        dados,
        where: 'modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [id],
      );

      await txn.update(
        'injetora_modelos',
        dados,
        where: 'modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [id],
      );
      await txn.update(
        'aquecimentos_modelo',
        dados,
        where: 'modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [id],
      );
      await txn.update(
        'materiais',
        dados,
        where: 'modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [id],
      );
      await txn.update(
        'matrizes',
        dados,
        where: 'modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [id],
      );
      await txn.update(
        'configuracoes_injecao',
        dados,
        where: 'modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [id],
      );
      await txn.update(
        'calcados',
        dados,
        where: 'modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [id],
      );
      // Soft delete no modelo
      return txn.update(
        'modelos_sapato',
        dados,
        where: 'id = ? AND deletado_em IS NULL',
        whereArgs: [id],
      );
    });
  }

  // ---------- CALCADOS ----------
  Future<List<Calcado>> getCalcadosPorModelo(String modeloId) async {
    final db = await database;
    final maps = await db.query(
      'calcados',
      where: 'modelo_id = ? AND deletado_em IS NULL',
      whereArgs: [modeloId],
      orderBy: 'numeracao ASC',
    );
    return List.generate(maps.length, (i) => Calcado.fromMap(maps[i]));
  }

  Future<String> inserirCalcado(Calcado calcado) async {
    final db = await database;
    final id = calcado.id ?? _uuid.v4();
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.insert('calcados', {
      ...calcado.toMap(),
      'id': id,
      'criado_por': await _criadorParaRegravar(db, 'calcados', id),
      'atualizado_em': agora,
      'sincronizado': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return id;
  }

  Future<int> atualizarCalcado(Calcado calcado) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return await db.update(
      'calcados',
      {...calcado.toMap(), 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ?',
      whereArgs: [calcado.id],
    );
  }

  Future<int> excluirCalcado(String id) async {
    final db = await database;
    await _exigirExclusao('calcados', id);
    await _exigirExclusaoDosFilhos('parametros', 'calcado_id = ?', [id]);
    await _exigirExclusaoDosFilhos('matriz_qualidade', 'calcado_id = ?', [id]);
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.transaction((txn) async {
      final dados = {
        'deletado_em': agora,
        'atualizado_em': agora,
        'sincronizado': 0,
      };
      await txn.update(
        'parametros',
        dados,
        where: 'calcado_id = ? AND deletado_em IS NULL',
        whereArgs: [id],
      );
      await txn.update(
        'matriz_qualidade',
        dados,
        where: 'calcado_id = ? AND deletado_em IS NULL',
        whereArgs: [id],
      );
      return txn.update(
        'calcados',
        dados,
        where: 'id = ? AND deletado_em IS NULL',
        whereArgs: [id],
      );
    });
  }

  Future<bool> numeracaoExisteNoModelo(
    String modeloId,
    String numeracao, {
    String? excluiId,
  }) async {
    final db = await database;
    final maps = await db.query(
      'calcados',
      where:
          'modelo_id = ? AND numeracao = ? AND deletado_em IS NULL${excluiId != null ? ' AND id <> ?' : ''}',
      whereArgs: excluiId != null
          ? [modeloId, numeracao, excluiId]
          : [modeloId, numeracao],
    );
    return maps.isNotEmpty;
  }

  // ---------- MATRIZES ----------
  Future<List<Matriz>> getMatrizesPorModelo(String modeloId) async {
    final db = await database;
    final maps = await db.query(
      'matrizes',
      where: 'modelo_id = ? AND deletado_em IS NULL',
      whereArgs: [modeloId],
      orderBy: 'nome COLLATE NOCASE ASC',
    );
    return maps.map(Matriz.fromMap).toList();
  }

  Future<String> inserirMatriz(Matriz matriz) async {
    _validarMatriz(matriz);
    final db = await database;
    final id = matriz.id ?? _uuid.v4();
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.insert('matrizes', {
      ...matriz.toMap(),
      'id': id,
      'criado_por': await _criadorParaRegravar(db, 'matrizes', id),
      'atualizado_em': agora,
      'sincronizado': 0,
      'deletado_em': null,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return id;
  }

  Future<int> atualizarMatriz(Matriz matriz) async {
    _validarMatriz(matriz);
    final id = matriz.id;
    if (id == null) {
      throw ArgumentError.value(id, 'matriz.id', 'Não pode ser nulo');
    }
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'matrizes',
      {
        ...matriz.toMap(),
        'atualizado_em': agora,
        'sincronizado': 0,
        'deletado_em': null,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> excluirMatriz(String id) async {
    final db = await database;
    await _exigirExclusao('matrizes', id);
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'matrizes',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
  }

  Future<bool> matrizNomeExisteNoModelo(
    String modeloId,
    String nome, {
    String? excluiId,
  }) async {
    final db = await database;
    final maps = await db.query(
      'matrizes',
      where:
          'modelo_id = ? AND nome = ? COLLATE NOCASE AND deletado_em IS NULL${excluiId != null ? ' AND id <> ?' : ''}',
      whereArgs: excluiId != null
          ? [modeloId, nome.trim(), excluiId]
          : [modeloId, nome.trim()],
    );
    return maps.isNotEmpty;
  }

  void _validarMatriz(Matriz matriz) {
    if (matriz.modeloId.isEmpty || matriz.nome.trim().isEmpty) {
      throw const FormatException('Modelo e nome da matriz são obrigatórios.');
    }
    if (!matriz.bicoMm.isFinite || matriz.bicoMm <= 0) {
      throw const FormatException('O bico deve ser maior que zero.');
    }
  }

  // ---------- INJETORA_MODELOS ----------
  Future<List<InjetoraModelo>> getInjetoraModelosPorInjetora(
    String injetoraId,
  ) async {
    final db = await database;
    final maps = await db.query(
      'injetora_modelos',
      where: 'injetora_id = ? AND deletado_em IS NULL',
      whereArgs: [injetoraId],
    );
    return List.generate(maps.length, (i) => InjetoraModelo.fromMap(maps[i]));
  }

  Future<List<String>> getModeloIdsVinculadosAInjetora(
    String injetoraId,
  ) async {
    final vinculos = await getInjetoraModelosPorInjetora(injetoraId);
    return vinculos
        .where((v) => v.modeloId != null)
        .map((v) => v.modeloId!)
        .toList();
  }

  Future<void> vincularModeloAInjetora(
    String injetoraId,
    String modeloId,
  ) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    final existente = await db.query(
      'injetora_modelos',
      columns: ['criado_por'],
      where: 'injetora_id = ? AND modelo_id = ?',
      whereArgs: [injetoraId, modeloId],
      limit: 1,
    );
    await db.insert('injetora_modelos', {
      'injetora_id': injetoraId,
      'modelo_id': modeloId,
      'criado_em': agora,
      'atualizado_em': agora,
      'sincronizado': 0,
      'deletado_em': null,
      'criado_por': existente.isEmpty
          ? null
          : (existente.first['criado_por'] ?? ''),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> desvincularModeloDeInjetora(
    String injetoraId,
    String modeloId,
  ) async {
    final db = await database;
    await _exigirExclusaoPorChave(
      'injetora_modelos',
      'injetora_id = ? AND modelo_id = ?',
      [injetoraId, modeloId],
    );
    final agora = DateTime.now().millisecondsSinceEpoch;
    final dados = {
      'deletado_em': agora,
      'atualizado_em': agora,
      'sincronizado': 0,
    };
    // Tudo em uma transação: se algo falhar, o vínculo não fica pela metade.
    return db.transaction((txn) async {
      // Parâmetros das numerações deste modelo na máquina, em uma só consulta
      // (antes era um UPDATE por calçado).
      await txn.rawUpdate(
        'UPDATE parametros SET deletado_em = ?, atualizado_em = ?, '
        'sincronizado = 0 '
        'WHERE injetora_id = ? AND deletado_em IS NULL AND calcado_id IN ('
        'SELECT id FROM calcados WHERE modelo_id = ? AND deletado_em IS NULL)',
        [agora, agora, injetoraId, modeloId],
      );
      await txn.update(
        'aquecimentos_modelo',
        dados,
        where: 'injetora_id = ? AND modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [injetoraId, modeloId],
      );
      await txn.update(
        'configuracoes_injecao',
        dados,
        where: 'injetora_id = ? AND modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [injetoraId, modeloId],
      );
      // Os registros de qualidade daquela máquina + modelo também saem do app.
      await txn.update(
        'matriz_qualidade',
        dados,
        where: 'injetora_id = ? AND modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [injetoraId, modeloId],
      );
      return txn.update(
        'injetora_modelos',
        dados,
        where: 'injetora_id = ? AND modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [injetoraId, modeloId],
      );
    });
  }

  Future<List<AquecimentoModelo>> getAquecimentosModeloPorInjetora(
    String injetoraId,
  ) async {
    final db = await database;
    final maps = await db.query(
      'aquecimentos_modelo',
      where: 'injetora_id = ? AND deletado_em IS NULL',
      whereArgs: [injetoraId],
      orderBy: 'modelo_id ASC',
    );
    return maps.map(AquecimentoModelo.fromMap).toList();
  }

  Future<AquecimentoModelo?> getAquecimentoModelo(
    String injetoraId,
    String modeloId,
  ) async {
    final db = await database;
    final maps = await db.query(
      'aquecimentos_modelo',
      where: 'injetora_id = ? AND modelo_id = ? AND deletado_em IS NULL',
      whereArgs: [injetoraId, modeloId],
      limit: 1,
    );
    return maps.isEmpty ? null : AquecimentoModelo.fromMap(maps.first);
  }

  Future<String> salvarAquecimentoModelo({
    required String injetoraId,
    required String modeloId,
    required double aquecimento,
  }) async {
    if (!aquecimento.isFinite || aquecimento <= 0) {
      throw const FormatException('Informe uma temperatura maior que zero.');
    }

    final db = await database;
    final id = AquecimentoModelo.idPara(injetoraId, modeloId);
    final agora = DateTime.now().millisecondsSinceEpoch;
    final vinculo = await db.query(
      'injetora_modelos',
      columns: ['injetora_id'],
      where: 'injetora_id = ? AND modelo_id = ? AND deletado_em IS NULL',
      whereArgs: [injetoraId, modeloId],
      limit: 1,
    );
    if (vinculo.isEmpty) {
      throw StateError('O modelo não está vinculado a esta injetora.');
    }
    final existente = await db.query(
      'aquecimentos_modelo',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    final criadoEm = existente.isEmpty
        ? agora
        : (existente.first['criado_em'] as num).toInt();
    await db.insert('aquecimentos_modelo', {
      'id': id,
      'injetora_id': injetoraId,
      'modelo_id': modeloId,
      'aquecimento': aquecimento,
      'criado_em': criadoEm,
      'atualizado_em': agora,
      'sincronizado': 0,
      'deletado_em': null,
      'criado_por': existente.isEmpty
          ? null
          : (existente.first['criado_por'] ?? ''),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return id;
  }

  Future<int> excluirAquecimentoModelo(
    String injetoraId,
    String modeloId,
  ) async {
    final db = await database;
    await _exigirExclusaoPorChave(
      'aquecimentos_modelo',
      'injetora_id = ? AND modelo_id = ?',
      [injetoraId, modeloId],
    );
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'aquecimentos_modelo',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'injetora_id = ? AND modelo_id = ? AND deletado_em IS NULL',
      whereArgs: [injetoraId, modeloId],
    );
  }

  Future<List<ConfiguracaoInjecao>> getConfiguracoesInjecaoPorInjetora(
    String injetoraId,
  ) async {
    final db = await database;
    final maps = await db.query(
      'configuracoes_injecao',
      where: 'injetora_id = ? AND deletado_em IS NULL',
      whereArgs: [injetoraId],
      orderBy: 'modelo_id ASC',
    );
    return maps.map(ConfiguracaoInjecao.fromMap).toList();
  }

  Future<String> salvarConfiguracaoInjecao({
    required String injetoraId,
    required String modeloId,
    double? resfriamento,
    double? temperaturaBico,
    double? zona1,
    double? zona2,
    double? zona3,
    double? fluxo,
    double? pressao,
    double? dosagemGramas,
    double? pesoGramas,
    String? descricao,
  }) async {
    final valores = [
      resfriamento,
      temperaturaBico,
      zona1,
      zona2,
      zona3,
      fluxo,
      pressao,
      dosagemGramas,
      pesoGramas,
    ];
    if (valores.any(
      (valor) => valor != null && (!valor.isFinite || valor <= 0),
    )) {
      throw const FormatException('Os parâmetros devem ser maiores que zero.');
    }
    if (valores.every((valor) => valor == null) &&
        (descricao == null || descricao.trim().isEmpty)) {
      throw const FormatException(
        'Informe pelo menos um parâmetro ou uma descrição.',
      );
    }

    final db = await database;
    final vinculo = await db.query(
      'injetora_modelos',
      columns: ['injetora_id'],
      where: 'injetora_id = ? AND modelo_id = ? AND deletado_em IS NULL',
      whereArgs: [injetoraId, modeloId],
      limit: 1,
    );
    if (vinculo.isEmpty) {
      throw StateError('O modelo não está vinculado a esta injetora.');
    }

    final id = ConfiguracaoInjecao.idPara(injetoraId, modeloId);
    final agora = DateTime.now().millisecondsSinceEpoch;
    final existente = await db.query(
      'configuracoes_injecao',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    final criadoEm = existente.isEmpty
        ? agora
        : (existente.first['criado_em'] as num).toInt();
    final descricaoLimpa = descricao?.trim();
    await db.insert('configuracoes_injecao', {
      'id': id,
      'injetora_id': injetoraId,
      'modelo_id': modeloId,
      'resfriamento': resfriamento,
      'temperatura_bico': temperaturaBico,
      'zona_1': zona1,
      'zona_2': zona2,
      'zona_3': zona3,
      'fluxo': fluxo,
      'pressao': pressao,
      'dosagem_gramas': dosagemGramas,
      'peso_gramas': pesoGramas,
      'descricao': descricaoLimpa == null || descricaoLimpa.isEmpty
          ? null
          : descricaoLimpa,
      'criado_em': criadoEm,
      'atualizado_em': agora,
      'sincronizado': 0,
      'deletado_em': null,
      'criado_por': existente.isEmpty
          ? null
          : (existente.first['criado_por'] ?? ''),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return id;
  }

  Future<List<ConfiguracaoGeral>> getConfiguracoesGerais() async {
    final db = await database;
    final registros = await db.query(
      'configuracao_geral',
      where: 'deletado_em IS NULL',
      orderBy: 'criado_em ASC',
    );
    return registros.map(ConfiguracaoGeral.fromMap).toList();
  }

  Future<String> salvarConfiguracaoGeral(
    List<CampoConfiguracaoGeral> campos, {
    String? id,
  }) async {
    final camposLimpos = campos
        .map(
          (campo) => CampoConfiguracaoGeral(
            nome: campo.nome.trim(),
            texto: campo.texto.trim(),
          ),
        )
        .toList();
    if (camposLimpos.isEmpty ||
        camposLimpos.any(
          (campo) => campo.nome.isEmpty || campo.texto.isEmpty,
        )) {
      throw const FormatException(
        'Cada parâmetro precisa de um nome e de um texto/valor.',
      );
    }

    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    final registroId = id ?? _uuid.v4();
    final existentes = await db.query(
      'configuracao_geral',
      where: 'id = ?',
      whereArgs: [registroId],
      limit: 1,
    );
    final criadoEm = existentes.isEmpty
        ? agora
        : (existentes.first['criado_em'] as num).toInt();
    final configuracao = ConfiguracaoGeral(
      id: registroId,
      campos: camposLimpos,
      criadoEm: DateTime.fromMillisecondsSinceEpoch(criadoEm),
      atualizadoEm: DateTime.fromMillisecondsSinceEpoch(agora),
    );
    await db.insert('configuracao_geral', {
      ...configuracao.toMap(),
      'sincronizado': 0,
      'deletado_em': null,
      'criado_por': existentes.isEmpty
          ? null
          : (existentes.first['criado_por'] ?? ''),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return registroId;
  }

  Future<int> excluirConfiguracaoGeral(String id) async {
    final db = await database;
    await _exigirExclusao('configuracao_geral', id);
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'configuracao_geral',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
  }

  // ---------- PARAMETROS ----------
  Future<List<Parametro>> getParametrosPorInjetora(String injetoraId) async {
    final db = await database;
    final maps = await db.query(
      'parametros',
      where: 'injetora_id = ? AND deletado_em IS NULL',
      whereArgs: [injetoraId],
      orderBy: 'calcado_id ASC',
    );
    return List.generate(maps.length, (i) => Parametro.fromMap(maps[i]));
  }

  Future<Parametro?> getParametro(String injetoraId, String calcadoId) async {
    final db = await database;
    final maps = await db.query(
      'parametros',
      where: 'injetora_id = ? AND calcado_id = ? AND deletado_em IS NULL',
      whereArgs: [injetoraId, calcadoId],
    );
    if (maps.isEmpty) return null;
    return Parametro.fromMap(maps.first);
  }

  Future<String> inserirParametro(Parametro parametro) async {
    final db = await database;
    final id = parametro.id ?? _uuid.v4();
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.insert('parametros', {
      ...parametro.toMap(),
      'id': id,
      'criado_por': await _criadorParaRegravar(db, 'parametros', id),
      'atualizado_em': agora,
      'sincronizado': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return id;
  }

  Future<ResultadoImportacaoConfiguracao> importarModeloComDosagens({
    required String nomeModelo,
    required String injetoraId,
    required List<DosagemImportada> dosagens,
    required String nomeUsuario,
    double? fluxo,
    double? pressao,
    String? modeloId,
  }) async {
    final nome = nomeModelo.trim();
    final temModeloEscolhido = modeloId != null && modeloId.isNotEmpty;
    if (nome.isEmpty && !temModeloEscolhido) {
      throw ArgumentError.value(nomeModelo, 'nomeModelo', 'Não pode ser vazio');
    }
    if (dosagens.isEmpty) {
      throw ArgumentError.value(dosagens, 'dosagens', 'Lista vazia');
    }
    for (final valor in [fluxo, pressao]) {
      if (valor != null && (!valor.isFinite || valor <= 0)) {
        throw const FormatException(
          'Fluxo e pressão devem ser maiores que zero.',
        );
      }
    }

    String normalizarNumeracao(String valor) => valor
        .trim()
        .replaceAll(RegExp(r'\s*r\s*1$', caseSensitive: false), ' R1')
        .replaceAll(RegExp(r'\s+'), ' ')
        .toLowerCase();
    String normalizarNome(String valor) {
      final minusculo = valor.trim().toLowerCase();
      const comAcento = 'áàâãäéèêëíìîïóòôõöúùûüç';
      const semAcento = 'aaaaaeeeeiiiiooooouuuuc';
      final buffer = StringBuffer();
      for (final caractere in minusculo.split('')) {
        final indice = comAcento.indexOf(caractere);
        buffer.write(indice >= 0 ? semAcento[indice] : caractere);
      }
      return buffer.toString().replaceAll(RegExp(r'\s+'), ' ');
    }

    final numeracoes = <String>{};
    for (final dosagem in dosagens) {
      final numeracao = dosagem.numeracao.trim();
      if (numeracao.isEmpty ||
          !dosagem.dosagemGramas.isFinite ||
          dosagem.dosagemGramas <= 0) {
        throw const FormatException('Numeração ou dosagem inválida.');
      }
      if (!numeracoes.add(normalizarNumeracao(numeracao))) {
        throw FormatException(
          'A numeração $numeracao aparece mais de uma vez.',
        );
      }
    }

    final db = await database;
    final usuarioId = await usuarioAtualId();
    return db.transaction((txn) async {
      final injetoras = await txn.query(
        'injetoras',
        columns: ['nome'],
        where: 'id = ? AND deletado_em IS NULL',
        whereArgs: [injetoraId],
        limit: 1,
      );
      if (injetoras.isEmpty) {
        throw StateError('A injetora selecionada não está mais disponível.');
      }
      final nomeInjetora = injetoras.first['nome']?.toString() ?? '';

      final modelos = await txn.query(
        'modelos_sapato',
        where: 'deletado_em IS NULL',
        orderBy: 'criado_em ASC',
      );
      Map<String, dynamic>? modeloExistente;
      if (modeloId != null && modeloId.isNotEmpty) {
        // O modelo escolhido na tela manda: nada de criar um parecido.
        for (final modelo in modelos) {
          if (modelo['id']?.toString() == modeloId) {
            modeloExistente = modelo;
            break;
          }
        }
        if (modeloExistente == null) {
          throw StateError('O modelo selecionado não está mais disponível.');
        }
      } else {
        for (final modelo in modelos) {
          if (normalizarNome(modelo['nome']?.toString() ?? '') ==
              normalizarNome(nome)) {
            modeloExistente = modelo;
            break;
          }
        }
      }

      final agora = DateTime.now().millisecondsSinceEpoch;
      final modeloCriado = modeloExistente == null;
      final modeloIdFinal = modeloExistente?['id']?.toString() ?? _uuid.v4();

      if (modeloCriado) {
        await txn.insert('modelos_sapato', {
          'id': modeloIdFinal,
          'nome': nome,
          'criado_em': agora,
          'atualizado_em': agora,
          'sincronizado': 0,
        });
        await _adicionarHistoricoNaTransacao(
          txn,
          tipo: 'modelo',
          tabela: 'modelos_sapato',
          registroId: modeloIdFinal,
          campo: 'criacao',
          valorNovo: nome,
          contexto: 'Importado de uma imagem',
          nomeUsuario: nomeUsuario,
          usuarioId: usuarioId,
          dataHora: agora,
        );
      }

      final vinculos = await txn.query(
        'injetora_modelos',
        columns: ['injetora_id'],
        where: 'injetora_id = ? AND modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [injetoraId, modeloIdFinal],
        limit: 1,
      );
      if (vinculos.isEmpty) {
        await txn.insert('injetora_modelos', {
          'injetora_id': injetoraId,
          'modelo_id': modeloIdFinal,
          'criado_em': agora,
          'atualizado_em': agora,
          'sincronizado': 0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }

      final calcados = await txn.query(
        'calcados',
        where: 'modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [modeloIdFinal],
      );
      final calcadoIds = <String, String>{};
      for (final calcado in calcados) {
        final numeracao = normalizarNumeracao(
          calcado['numeracao']?.toString() ?? '',
        );
        calcadoIds.putIfAbsent(numeracao, () => calcado['id'].toString());
      }

      var numeracoesCriadas = 0;
      var dosagensCriadas = 0;
      var dosagensExistentes = 0;
      for (final item in dosagens) {
        final chaveNumeracao = normalizarNumeracao(item.numeracao);
        var calcadoId = calcadoIds[chaveNumeracao];
        if (calcadoId == null) {
          calcadoId = _uuid.v4();
          await txn.insert('calcados', {
            'id': calcadoId,
            'modelo_id': modeloIdFinal,
            'numeracao': item.numeracao.trim(),
            'criado_em': agora,
            'atualizado_em': agora,
            'sincronizado': 0,
          });
          calcadoIds[chaveNumeracao] = calcadoId;
          numeracoesCriadas++;
          await _adicionarHistoricoNaTransacao(
            txn,
            tipo: 'calcado',
            tabela: 'calcados',
            registroId: calcadoId,
            campo: 'criacao',
            valorNovo: item.numeracao.trim(),
            contexto: nome,
            nomeUsuario: nomeUsuario,
            usuarioId: usuarioId,
            dataHora: agora,
          );
        }

        final parametros = await txn.query(
          'parametros',
          columns: ['id'],
          where: 'injetora_id = ? AND calcado_id = ? AND deletado_em IS NULL',
          whereArgs: [injetoraId, calcadoId],
          limit: 1,
        );
        if (parametros.isNotEmpty) {
          dosagensExistentes++;
          continue;
        }

        final parametroId = _uuid.v4();
        await txn.insert('parametros', {
          'id': parametroId,
          'injetora_id': injetoraId,
          'calcado_id': calcadoId,
          'dosagem_gramas': item.dosagemGramas,
          'criado_em': agora,
          'atualizado_em': agora,
          'sincronizado': 0,
        });
        dosagensCriadas++;
        await _adicionarHistoricoNaTransacao(
          txn,
          tipo: 'parametro',
          tabela: 'parametros',
          registroId: parametroId,
          campo: 'criacao',
          valorNovo: 'dosagem=${item.dosagemGramas}',
          contexto: '$nomeInjetora · $nome · Calçado ${item.numeracao.trim()}',
          nomeUsuario: nomeUsuario,
          usuarioId: usuarioId,
          dataHora: agora,
        );
      }

      var fluxoAplicado = false;
      var pressaoAplicada = false;
      if (fluxo != null || pressao != null) {
        final todosCalcados = await txn.query(
          'calcados',
          columns: ['id'],
          where: 'modelo_id = ? AND deletado_em IS NULL',
          whereArgs: [modeloIdFinal],
        );
        for (final calcado in todosCalcados) {
          final calcadoId = calcado['id'].toString();
          final existentes = await txn.query(
            'parametros',
            where: 'injetora_id = ? AND calcado_id = ? AND deletado_em IS NULL',
            whereArgs: [injetoraId, calcadoId],
            limit: 1,
          );
          if (existentes.isEmpty) {
            await txn.insert('parametros', {
              'id': _uuid.v4(),
              'injetora_id': injetoraId,
              'calcado_id': calcadoId,
              'dosagem_gramas': null,
              'fluxo': fluxo,
              'pressao': pressao,
              'criado_em': agora,
              'atualizado_em': agora,
              'sincronizado': 0,
            });
            if (fluxo != null) fluxoAplicado = true;
            if (pressao != null) pressaoAplicada = true;
            continue;
          }

          final parametro = existentes.first;
          final valores = <String, Object?>{};
          final fluxoAtual = (parametro['fluxo'] as num?)?.toDouble();
          if (fluxo != null && (fluxoAtual == null || fluxoAtual <= 0)) {
            valores['fluxo'] = fluxo;
            fluxoAplicado = true;
          }
          final pressaoAtual = (parametro['pressao'] as num?)?.toDouble();
          if (pressao != null && (pressaoAtual == null || pressaoAtual <= 0)) {
            valores['pressao'] = pressao;
            pressaoAplicada = true;
          }
          if (valores.isNotEmpty) {
            valores['atualizado_em'] = agora;
            valores['sincronizado'] = 0;
            await txn.update(
              'parametros',
              valores,
              where: 'id = ?',
              whereArgs: [parametro['id']],
            );
          }
        }
      }

      return ResultadoImportacaoConfiguracao(
        modeloId: modeloIdFinal,
        modeloCriado: modeloCriado,
        numeracoesCriadas: numeracoesCriadas,
        dosagensCriadas: dosagensCriadas,
        dosagensExistentes: dosagensExistentes,
        fluxoAplicado: fluxoAplicado,
        pressaoAplicada: pressaoAplicada,
      );
    });
  }

  Future<void> _adicionarHistoricoNaTransacao(
    Transaction txn, {
    required String tipo,
    required String tabela,
    required String registroId,
    required String campo,
    required String valorNovo,
    required String contexto,
    required String nomeUsuario,
    required int dataHora,
    String? usuarioId,
  }) async {
    await txn.insert('historico', {
      'id': _uuid.v4(),
      'tipo': tipo,
      'tabela': tabela,
      'registro_id': registroId,
      'campo': campo,
      'valor_novo': valorNovo,
      'contexto': contexto,
      'nome_usuario': nomeUsuario,
      'usuario_id': usuarioId,
      'data_hora': dataHora,
      'sincronizado': 0,
    });
  }

  Future<int> atualizarParametro(Parametro parametro) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return await db.update(
      'parametros',
      {...parametro.toMap(), 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ?',
      whereArgs: [parametro.id],
    );
  }

  Future<int> excluirParametro(String id) async {
    final db = await database;
    await _exigirExclusao('parametros', id);
    final agora = DateTime.now().millisecondsSinceEpoch;
    return await db.update(
      'parametros',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
  }

  Future<int> aplicarParametroCategoriaAoModelo({
    required String injetoraId,
    required String modeloId,
    required String categoria,
    required double valor,
  }) async {
    final coluna = switch (categoria) {
      'fluxo' => 'fluxo',
      'pressao' => 'pressao',
      _ => throw ArgumentError.value(categoria, 'categoria'),
    };
    if (!valor.isFinite || valor <= 0) {
      throw const FormatException('O valor deve ser maior que zero.');
    }

    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.transaction((txn) async {
      final vinculo = await txn.query(
        'injetora_modelos',
        columns: ['injetora_id'],
        where: 'injetora_id = ? AND modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [injetoraId, modeloId],
        limit: 1,
      );
      if (vinculo.isEmpty) {
        throw StateError('O modelo não está vinculado a esta injetora.');
      }

      final calcados = await txn.query(
        'calcados',
        columns: ['id'],
        where: 'modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [modeloId],
      );
      for (final calcado in calcados) {
        final calcadoId = calcado['id'] as String;
        final atualizados = await txn.update(
          'parametros',
          {coluna: valor, 'atualizado_em': agora, 'sincronizado': 0},
          where: 'injetora_id = ? AND calcado_id = ? AND deletado_em IS NULL',
          whereArgs: [injetoraId, calcadoId],
        );
        if (atualizados == 0) {
          await txn.insert('parametros', {
            'id': _uuid.v4(),
            'injetora_id': injetoraId,
            'calcado_id': calcadoId,
            'dosagem_gramas': null,
            'fluxo': categoria == 'fluxo' ? valor : null,
            'pressao': categoria == 'pressao' ? valor : null,
            'tempo_ciclo_segundos': null,
            'observacao': null,
            'criado_em': agora,
            'atualizado_em': agora,
            'sincronizado': 0,
            'deletado_em': null,
          });
        }
      }
      return calcados.length;
    });
  }

  /// Copia dosagem, fluxo, pressão e tempo de ciclo de uma numeração para
  /// outras — na mesma máquina ou em outra máquina vinculada ao mesmo modelo.
  ///
  /// Campos vazios na origem não apagam nada no destino. Sem `sobrescrever`,
  /// só preenche o que ainda está vazio em cada numeração de destino.
  /// Devolve quantas numerações foram gravadas.
  Future<int> copiarParametros({
    required String injetoraOrigemId,
    required String calcadoOrigemId,
    required String injetoraDestinoId,
    required Iterable<String> calcadoDestinoIds,
    required Set<String> campos,
    bool sobrescrever = false,
    String nomeUsuario = '',
  }) async {
    final destinos = calcadoDestinoIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    if (injetoraOrigemId == injetoraDestinoId) {
      destinos.remove(calcadoOrigemId);
    }
    if (destinos.isEmpty) {
      throw const FormatException(
        'Escolha pelo menos uma numeração de destino.',
      );
    }

    return _copiarParametros(
      injetoraOrigemId: injetoraOrigemId,
      injetoraDestinoId: injetoraDestinoId,
      pares: {calcadoOrigemId: destinos},
      campos: campos,
      sobrescrever: sobrescrever,
      nomeUsuario: nomeUsuario,
      ignorarOrigemVazia: false,
    );
  }

  /// Copia cada numeração para ela mesma em outra máquina.
  ///
  /// Serve para levar a configuração toda de uma máquina para outra: 33 vai
  /// para 33, 34 para 34, e assim por diante. Numerações sem valores na
  /// origem são ignoradas. Devolve quantas foram gravadas no destino.
  Future<int> copiarParametrosPorNumeracao({
    required String injetoraOrigemId,
    required String injetoraDestinoId,
    required Iterable<String> calcadoIds,
    required Set<String> campos,
    bool sobrescrever = false,
    String nomeUsuario = '',
  }) async {
    if (injetoraOrigemId == injetoraDestinoId) {
      throw const FormatException(
        'Escolha uma máquina de destino diferente da origem.',
      );
    }
    final ids = calcadoIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    if (ids.isEmpty) {
      throw const FormatException('Escolha pelo menos uma numeração.');
    }

    return _copiarParametros(
      injetoraOrigemId: injetoraOrigemId,
      injetoraDestinoId: injetoraDestinoId,
      pares: {
        for (final id in ids) id: {id},
      },
      campos: campos,
      sobrescrever: sobrescrever,
      nomeUsuario: nomeUsuario,
      ignorarOrigemVazia: true,
    );
  }

  Future<int> _copiarParametros({
    required String injetoraOrigemId,
    required String injetoraDestinoId,
    required Map<String, Set<String>> pares,
    required Set<String> campos,
    required bool sobrescrever,
    required String nomeUsuario,
    required bool ignorarOrigemVazia,
  }) async {
    const colunas = <String, String>{
      'dosagem': 'dosagem_gramas',
      'fluxo': 'fluxo',
      'pressao': 'pressao',
      'tempo': 'tempo_ciclo_segundos',
    };
    if (campos.isEmpty) {
      throw const FormatException('Escolha pelo menos um valor para copiar.');
    }
    for (final campo in campos) {
      if (!colunas.containsKey(campo)) {
        throw ArgumentError.value(campo, 'campos');
      }
    }

    final db = await database;
    final usuarioId = await usuarioAtualId();
    final agora = DateTime.now().millisecondsSinceEpoch;

    return db.transaction((txn) async {
      final primeiraOrigem = pares.keys.first;
      final calcadoOrigem = await txn.query(
        'calcados',
        columns: ['modelo_id'],
        where: 'id = ?',
        whereArgs: [primeiraOrigem],
        limit: 1,
      );
      if (calcadoOrigem.isEmpty) {
        throw StateError('Numeração de origem não encontrada.');
      }
      final modeloId = calcadoOrigem.first['modelo_id'] as String;

      // Copiar para uma máquina onde o modelo não está vinculado criaria
      // parâmetros que ninguém vê na tela daquela máquina.
      final vinculo = await txn.query(
        'injetora_modelos',
        columns: ['injetora_id'],
        where: 'injetora_id = ? AND modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [injetoraDestinoId, modeloId],
        limit: 1,
      );
      if (vinculo.isEmpty) {
        throw StateError('O modelo não está vinculado à máquina de destino.');
      }

      final destinos = <String>{for (final lista in pares.values) ...lista};
      final numeracoes = <String, String>{};
      final calcados = await txn.query(
        'calcados',
        columns: ['id', 'numeracao'],
        where: 'id IN (${List.filled(destinos.length, '?').join(', ')})',
        whereArgs: destinos.toList(),
      );
      for (final calcado in calcados) {
        numeracoes[calcado['id'] as String] =
            calcado['numeracao'] as String? ?? '';
      }

      final injetoraLinhas = await txn.query(
        'injetoras',
        columns: ['nome'],
        where: 'id = ?',
        whereArgs: [injetoraDestinoId],
        limit: 1,
      );
      final modeloLinhas = await txn.query(
        'modelos_sapato',
        columns: ['nome'],
        where: 'id = ?',
        whereArgs: [modeloId],
        limit: 1,
      );
      final nomeInjetora = injetoraLinhas.isEmpty
          ? null
          : injetoraLinhas.first['nome'] as String?;
      final nomeModelo = modeloLinhas.isEmpty
          ? null
          : modeloLinhas.first['nome'] as String?;

      var gravadas = 0;

      for (final entrada in pares.entries) {
        final origem = await txn.query(
          'parametros',
          where: 'injetora_id = ? AND calcado_id = ? AND deletado_em IS NULL',
          whereArgs: [injetoraOrigemId, entrada.key],
          limit: 1,
        );
        if (origem.isEmpty) {
          if (ignorarOrigemVazia) continue;
          throw StateError('A numeração de origem ainda não tem valores.');
        }

        final valores = <String, Object?>{};
        for (final campo in campos) {
          final coluna = colunas[campo]!;
          final valor = origem.first[coluna];
          if (valor != null && (valor is! num || valor > 0)) {
            valores[coluna] = valor;
          }
        }
        if (valores.isEmpty) {
          if (ignorarOrigemVazia) continue;
          throw StateError('A numeração de origem ainda não tem valores.');
        }

        final resumo = valores.entries
            .map((item) => '${item.key}=${item.value}')
            .join(', ');

        for (final calcadoDestinoId in entrada.value) {
          final contexto = [
            if (nomeInjetora != null && nomeInjetora.isNotEmpty) nomeInjetora,
            if (nomeModelo != null && nomeModelo.isNotEmpty) nomeModelo,
            'Calçado ${numeracoes[calcadoDestinoId] ?? ''}',
          ].join(' · ');

          final atual = await txn.query(
            'parametros',
            where: 'injetora_id = ? AND calcado_id = ? AND deletado_em IS NULL',
            whereArgs: [injetoraDestinoId, calcadoDestinoId],
            limit: 1,
          );

          if (atual.isEmpty) {
            final id = _uuid.v4();
            await txn.insert('parametros', {
              'id': id,
              'injetora_id': injetoraDestinoId,
              'calcado_id': calcadoDestinoId,
              ...valores,
              'criado_em': agora,
              'atualizado_em': agora,
              'sincronizado': 0,
              'deletado_em': null,
            });
            gravadas++;
            await _adicionarHistoricoNaTransacao(
              txn,
              tipo: 'parametro',
              tabela: 'parametros',
              registroId: id,
              campo: 'copia_configuracao',
              valorNovo: resumo,
              contexto: contexto,
              nomeUsuario: nomeUsuario,
              dataHora: agora,
              usuarioId: usuarioId,
            );
            continue;
          }

          final alteracoes = <String, Object?>{};
          for (final entrada in valores.entries) {
            final valorAtual = atual.first[entrada.key];
            final vazio =
                valorAtual == null || (valorAtual is num && valorAtual <= 0);
            if (sobrescrever || vazio) {
              alteracoes[entrada.key] = entrada.value;
            }
          }
          if (alteracoes.isEmpty) continue;

          alteracoes['atualizado_em'] = agora;
          alteracoes['sincronizado'] = 0;
          await txn.update(
            'parametros',
            alteracoes,
            where: 'id = ?',
            whereArgs: [atual.first['id']],
          );
          gravadas++;
          await _adicionarHistoricoNaTransacao(
            txn,
            tipo: 'parametro',
            tabela: 'parametros',
            registroId: atual.first['id'] as String,
            campo: 'copia_configuracao',
            valorNovo: resumo,
            contexto: contexto,
            nomeUsuario: nomeUsuario,
            dataHora: agora,
            usuarioId: usuarioId,
          );
        }
      }

      return gravadas;
    });
  }

  Future<String> inserirRegistroMatriz(RegistroMatriz registro) async {
    final db = await database;
    final id = registro.id ?? _uuid.v4();
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.insert('matriz_qualidade', {
      ...registro.toMap(),
      'id': id,
      'criado_por': await _criadorParaRegravar(db, 'matriz_qualidade', id),
      'atualizado_em': agora,
      'sincronizado': 0,
      'deletado_em': null,
    });
    return id;
  }

  Future<int> excluirRegistroMatriz(String id) async {
    final db = await database;
    await _exigirExclusao('matriz_qualidade', id);
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'matriz_qualidade',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
  }

  // ---------- HISTÓRICO ----------
  Future<void> adicionarHistorico({
    required String tipo,
    required String tabela,
    required String registroId,
    required String campo,
    String? valorAntigo,
    String? valorNovo,
    String? contexto,
    required String nomeUsuario,
  }) async {
    final db = await database;
    final id = _uuid.v4();
    await db.insert('historico', {
      'id': id,
      'tipo': tipo,
      'tabela': tabela,
      'registro_id': registroId,
      'campo': campo,
      'valor_antigo': valorAntigo,
      'valor_novo': valorNovo,
      'contexto': contexto,
      'nome_usuario': nomeUsuario,
      'usuario_id': await usuarioAtualId(),
      'data_hora': DateTime.now().millisecondsSinceEpoch,
      'sincronizado': 0,
    });
  }

  Future<List<RegistroHistorico>> getHistorico({
    String? tipo,
    String? tabela,
    String? registroId,
    String? contexto,
    int limite = 150,
  }) async {
    final db = await database;
    List<String> whereClauses = [];
    List<dynamic> whereArgs = [];

    whereClauses.add('deletado_em IS NULL');
    if (tipo != null) {
      whereClauses.add('tipo = ?');
      whereArgs.add(tipo);
    }
    if (tabela != null) {
      whereClauses.add('tabela = ?');
      whereArgs.add(tabela);
    }
    if (registroId != null) {
      whereClauses.add('registro_id = ?');
      whereArgs.add(registroId);
    }
    if (contexto != null && contexto.trim().isNotEmpty) {
      whereClauses.add('contexto LIKE ?');
      whereArgs.add('%${contexto.trim()}%');
    }

    final maps = await db.query(
      'historico',
      where: whereClauses.isNotEmpty ? whereClauses.join(' AND ') : null,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      orderBy: 'data_hora DESC',
      limit: limite,
    );
    return List.generate(
      maps.length,
      (i) => RegistroHistorico.fromMap(maps[i]),
    );
  }

  Future<int> limparHistorico() async {
    final db = await database;
    return await db.delete('historico');
  }

  // ---------- OBSERVAÇÕES ----------
  void _validarObservacao(Observacao observacao) {
    if (observacao.texto.trim().isEmpty) {
      throw const FormatException('Escreva uma observação antes de salvar.');
    }
    if (!Observacao.tags.contains(observacao.tag)) {
      throw const FormatException('Escolha uma tag válida.');
    }
  }

  Future<List<Observacao>> getObservacoes({String? tag, String? busca}) async {
    final db = await database;
    final clausulas = <String>['deletado_em IS NULL'];
    final argumentos = <Object?>[];

    if (tag != null && tag.isNotEmpty && tag != 'Todas') {
      clausulas.add('tag = ?');
      argumentos.add(tag);
    }

    final termo = busca?.trim() ?? '';
    if (termo.isNotEmpty) {
      clausulas.add('(texto LIKE ? OR nome_usuario LIKE ?)');
      argumentos
        ..add('%$termo%')
        ..add('%$termo%');
    }

    final maps = await db.query(
      'observacoes',
      where: clausulas.join(' AND '),
      whereArgs: argumentos.isEmpty ? null : argumentos,
      orderBy: 'fixado DESC, criado_em DESC',
    );
    return maps.map(Observacao.fromMap).toList();
  }

  Future<String> inserirObservacao(Observacao observacao) async {
    _validarObservacao(observacao);
    final db = await database;
    final id = observacao.id ?? _uuid.v4();
    final agora = DateTime.now().millisecondsSinceEpoch;
    final nova = Observacao(
      id: id,
      texto: observacao.texto.trim(),
      tag: observacao.tag,
      nomeUsuario: observacao.nomeUsuario.trim(),
      criadoEm: DateTime.fromMillisecondsSinceEpoch(agora),
      atualizadoEm: DateTime.fromMillisecondsSinceEpoch(agora),
      fixado: observacao.fixado,
      concluido: observacao.concluido,
      cor: observacao.cor,
      comentarios: observacao.comentarios,
    );
    final criadoPor = await _criadorParaRegravar(db, 'observacoes', id);
    await db.transaction((txn) async {
      await txn.insert('observacoes', {
        ...nova.toMap(),
        'criado_por': criadoPor,
        'sincronizado': 0,
        'deletado_em': null,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await _registrarAcoesDeComentarios(
        txn,
        id,
        const <ComentarioObservacao>[],
        nova.comentarios,
      );
    });
    return id;
  }

  Future<int> atualizarObservacao(Observacao observacao) async {
    _validarObservacao(observacao);
    final id = observacao.id;
    if (id == null) {
      throw ArgumentError.value(id, 'observacao.id', 'Não pode ser nulo');
    }
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.transaction((txn) async {
      final linhas = await txn.query(
        'observacoes',
        columns: ['comentarios'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      final antes = linhas.isEmpty
          ? const <ComentarioObservacao>[]
          : Observacao.decodeComentarios(linhas.first['comentarios']);
      final quantidade = await txn.update(
        'observacoes',
        {
          ...observacao.toMap(),
          'texto': observacao.texto.trim(),
          'nome_usuario': observacao.nomeUsuario.trim(),
          'atualizado_em': agora,
          'sincronizado': 0,
          'deletado_em': null,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await _registrarAcoesDeComentarios(
        txn,
        id,
        antes,
        observacao.comentarios,
      );
      return quantidade;
    });
  }

  /// Compara a lista de comentários antes e depois e guarda o que precisa ir
  /// para o servidor.
  ///
  /// O comentário em si continua na anotação local (para funcionar offline),
  /// mas o autor só é carimbado quando a RPC `comentar_observacao` recebe o
  /// texto. Excluir um comentário que ainda não chegou ao servidor só limpa a
  /// fila; excluir um que já chegou agenda a remoção.
  Future<void> _registrarAcoesDeComentarios(
    DatabaseExecutor db,
    String observacaoId,
    List<ComentarioObservacao> antes,
    List<ComentarioObservacao> depois,
  ) async {
    final idsAntes = {for (final c in antes) c.id};
    final idsDepois = {for (final c in depois) c.id};
    final agora = DateTime.now().millisecondsSinceEpoch;

    for (final comentario in depois) {
      if (idsAntes.contains(comentario.id)) continue;
      if (comentario.texto.trim().isEmpty) continue;
      await db.insert('observacao_comentarios_pendentes', {
        'observacao_id': observacaoId,
        'comentario_id': comentario.id,
        'texto': comentario.texto.trim(),
        'criado_em': comentario.criadoEm.millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await db.delete(
        'observacao_comentarios_removidos',
        where: 'observacao_id = ? AND comentario_id = ?',
        whereArgs: [observacaoId, comentario.id],
      );
    }

    for (final comentario in antes) {
      if (idsDepois.contains(comentario.id)) continue;
      final pendente = await db.query(
        'observacao_comentarios_pendentes',
        columns: ['comentario_id'],
        where: 'observacao_id = ? AND comentario_id = ?',
        whereArgs: [observacaoId, comentario.id],
        limit: 1,
      );
      if (pendente.isNotEmpty) {
        await db.delete(
          'observacao_comentarios_pendentes',
          where: 'observacao_id = ? AND comentario_id = ?',
          whereArgs: [observacaoId, comentario.id],
        );
        continue;
      }
      await db.insert('observacao_comentarios_removidos', {
        'observacao_id': observacaoId,
        'comentario_id': comentario.id,
        'removido_em': agora,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<int> excluirObservacao(String id) async {
    final db = await database;
    await _exigirExclusao('observacoes', id);
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'observacoes',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
  }

  /// Reativa uma anotação removida. Usado pelo botão "Desfazer" do aviso.
  Future<int> restaurarObservacao(String id) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'observacoes',
      {'deletado_em': null, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Registra ou alterna o voto de [usuario] em uma anotação.
  ///
  /// Tocar de novo no mesmo botão remove o voto; tocar no botão oposto troca
  /// 👍 por 👎 (ou vice-versa) sem somar dois votos para a mesma pessoa.
  /// Retorna o voto resultante: 1 (👍), -1 (👎) ou 0 (sem voto).
  ///
  /// [legacyUsuario] permite migrar um voto antigo gravado pelo nome de exibição
  /// para a identidade atual (id do Supabase).
  Future<int> votarObservacao({
    required String id,
    required String usuario,
    required bool positivo,
    String? legacyUsuario,
  }) async {
    final db = await database;
    final voto = positivo ? 1 : -1;
    return db.transaction((txn) async {
      final linhas = await txn.query(
        'observacoes',
        columns: ['votos_usuarios'],
        where: 'id = ? AND deletado_em IS NULL',
        whereArgs: [id],
      );
      if (linhas.isEmpty) return 0;

      final votos = Map<String, int>.from(
        Observacao.decodeVotosUsuarios(linhas.first['votos_usuarios']),
      );

      // Voto gravado antes desta versão usando o nome de exibição.
      final legado = legacyUsuario;
      if (legado != null &&
          legado.isNotEmpty &&
          legado != usuario &&
          votos.containsKey(legado)) {
        final votoLegado = votos.remove(legado)!;
        votos.putIfAbsent(usuario, () => votoLegado);
      }

      final anterior = votos[usuario] ?? 0;
      final int novoVoto;
      if (anterior == voto) {
        votos.remove(usuario);
        novoVoto = 0;
      } else {
        votos[usuario] = voto;
        novoVoto = voto;
      }

      // Os contadores são derivados do mapa: nunca ficam dessincronizados.
      final positivos = votos.values.where((v) => v == 1).length;
      final negativos = votos.values.where((v) => v == -1).length;

      final agora = DateTime.now().millisecondsSinceEpoch;
      await txn.update(
        'observacoes',
        {
          'votos_positivos': positivos,
          'votos_negativos': negativos,
          'votos_usuarios': Observacao.encodeVotosUsuarios(votos),
          'atualizado_em': agora,
          'sincronizado': 0,
        },
        where: 'id = ?',
        whereArgs: [id],
      );

      // O voto do usuário é aplicado na cópia local na hora (funciona offline)
      // e fica na fila para a RPC carimbar o autor no servidor.
      await txn.insert('observacao_votos_pendentes', {
        'observacao_id': id,
        'voto': novoVoto,
        'atualizado_em': agora,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      return novoVoto;
    });
  }

  /// Move os votos gravados com o id local do aparelho para o id do Supabase.
  ///
  /// Quem votou sem login tinha o voto guardado no UUID do aparelho. Sem esta
  /// migração, ao entrar na conta a pessoa podia votar de novo e apareciam dois
  /// votos dela na mesma anotação.
  Future<int> migrarVotosDoIdLocal(String de, String para) async {
    if (de.isEmpty || para.isEmpty || de == para) return 0;
    final db = await database;
    var alterados = 0;
    await db.transaction((txn) async {
      final linhas = await txn.query(
        'observacoes',
        columns: ['id', 'votos_usuarios'],
        where: 'votos_usuarios LIKE ?',
        whereArgs: ['%"$de"%'],
      );
      for (final linha in linhas) {
        final votos = Map<String, int>.from(
          Observacao.decodeVotosUsuarios(linha['votos_usuarios']),
        );
        final votoLocal = votos.remove(de);
        if (votoLocal == null) continue;
        votos.putIfAbsent(para, () => votoLocal);
        final positivos = votos.values.where((v) => v == 1).length;
        final negativos = votos.values.where((v) => v == -1).length;
        await txn.update(
          'observacoes',
          {
            'votos_positivos': positivos,
            'votos_negativos': negativos,
            'votos_usuarios': Observacao.encodeVotosUsuarios(votos),
            'atualizado_em': DateTime.now().millisecondsSinceEpoch,
            'sincronizado': 0,
          },
          where: 'id = ?',
          whereArgs: [linha['id']],
        );
        // O voto antigo também precisa chegar ao servidor, que agora é dono da
        // contagem. Sem isso, o próximo download apagaria o voto local.
        final votoFinal = votos[para];
        if (votoFinal == 1 || votoFinal == -1) {
          await txn.insert('observacao_votos_pendentes', {
            'observacao_id': linha['id'],
            'voto': votoFinal,
            'atualizado_em': DateTime.now().millisecondsSinceEpoch,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        alterados++;
      }
    });
    return alterados;
  }

  // ---------- CATEGORIAS DE MATERIAIS ----------

  Future<List<CategoriaMaterial>> getCategoriasMaterial() async {
    final db = await database;
    final maps = await db.query(
      'categorias_material',
      where: 'deletado_em IS NULL',
      orderBy: 'nome COLLATE NOCASE ASC',
    );
    return maps.map(CategoriaMaterial.fromMap).toList();
  }

  Future<String> inserirCategoriaMaterial(CategoriaMaterial categoria) async {
    final db = await database;
    final id = categoria.id ?? _uuid.v4();
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.insert('categorias_material', {
      ...categoria.toMap(),
      'id': id,
      'criado_por': await _criadorParaRegravar(db, 'categorias_material', id),
      'atualizado_em': agora,
      'sincronizado': 0,
      'deletado_em': null,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return id;
  }

  Future<int> atualizarCategoriaMaterial(CategoriaMaterial categoria) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'categorias_material',
      {...categoria.toMap(), 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ?',
      whereArgs: [categoria.id],
    );
  }

  Future<int> excluirCategoriaMaterial(String id) async {
    final db = await database;
    await _exigirExclusao('categorias_material', id);
    await _exigirExclusaoDosFilhos(
      'subcategorias_material',
      'categoria_id = ?',
      [id],
    );
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.update(
      'subcategorias_material',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'categoria_id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
    return db.update(
      'categorias_material',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Reativa uma categoria removida e as subcategorias que foram removidas
  /// junto com ela (o "Desfazer" restaura o bloco inteiro).
  Future<int> restaurarCategoriaMaterial(String id) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.update(
      'subcategorias_material',
      {'deletado_em': null, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'categoria_id = ?',
      whereArgs: [id],
    );
    return db.update(
      'categorias_material',
      {'deletado_em': null, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<SubcategoriaMaterial>> getSubcategoriasMaterial(
    String categoriaId,
  ) async {
    final db = await database;
    final maps = await db.query(
      'subcategorias_material',
      where: 'categoria_id = ? AND deletado_em IS NULL',
      whereArgs: [categoriaId],
      orderBy: 'nome COLLATE NOCASE ASC',
    );
    return maps.map(SubcategoriaMaterial.fromMap).toList();
  }

  Future<String> inserirSubcategoriaMaterial(
    SubcategoriaMaterial subcategoria,
  ) async {
    final db = await database;
    final id = subcategoria.id ?? _uuid.v4();
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.insert('subcategorias_material', {
      ...subcategoria.toMap(),
      'id': id,
      'criado_por': await _criadorParaRegravar(
        db,
        'subcategorias_material',
        id,
      ),
      'atualizado_em': agora,
      'sincronizado': 0,
      'deletado_em': null,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return id;
  }

  Future<int> atualizarSubcategoriaMaterial(
    SubcategoriaMaterial subcategoria,
  ) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'subcategorias_material',
      {...subcategoria.toMap(), 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ?',
      whereArgs: [subcategoria.id],
    );
  }

  Future<int> excluirSubcategoriaMaterial(String id) async {
    final db = await database;
    await _exigirExclusao('subcategorias_material', id);
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'subcategorias_material',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Reativa uma subcategoria removida. Usado pelo botão "Desfazer".
  Future<int> restaurarSubcategoriaMaterial(String id) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'subcategorias_material',
      {'deletado_em': null, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ---------- MATÉRIAS DISPONÍVEIS NA EMPRESA ----------

  Future<List<MateriaDisponivel>> getMateriasDisponiveis() async {
    final db = await database;
    final maps = await db.query(
      'materias_disponiveis',
      where: 'deletado_em IS NULL',
      orderBy: 'nome COLLATE NOCASE ASC',
    );
    return maps.map(MateriaDisponivel.fromMap).toList();
  }

  Future<String> inserirMateriaDisponivel(MateriaDisponivel materia) async {
    final db = await database;
    final id = materia.id ?? _uuid.v4();
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.insert('materias_disponiveis', {
      ...materia.toMap(),
      'id': id,
      'criado_por': await _criadorParaRegravar(db, 'materias_disponiveis', id),
      'atualizado_em': agora,
      'sincronizado': 0,
      'deletado_em': null,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return id;
  }

  Future<int> atualizarMateriaDisponivel(MateriaDisponivel materia) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'materias_disponiveis',
      {...materia.toMap(), 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ?',
      whereArgs: [materia.id],
    );
  }

  Future<int> excluirMateriaDisponivel(String id) async {
    final db = await database;
    await _exigirExclusao('materias_disponiveis', id);
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'materias_disponiveis',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Reativa uma matéria-prima removida. Usado pelo botão "Desfazer".
  Future<int> restaurarMateriaDisponivel(String id) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'materias_disponiveis',
      {'deletado_em': null, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
