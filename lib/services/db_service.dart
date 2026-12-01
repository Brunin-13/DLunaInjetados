import 'dart:io';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../models/calcado.dart';
import '../models/injetora_modelo.dart';
import '../models/parametro.dart';
import '../models/historico.dart';
import '../models/registro_matriz.dart';
import '../models/dosagem_importada.dart';

final _uuid = Uuid();

class DbService {
  DbService._privateConstructor();
  static final DbService instance = DbService._privateConstructor();

  static Database? _database;

  Future<void> init() async {
    // Inicializa FFI em plataformas desktop (Windows, Linux, macOS)
    if (!Platform.isAndroid && !Platform.isIOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    await database;
  }

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dir = await getApplicationDocumentsDirectory();
    final path = join(dir.path, 'producao_calcados.db');
    return await openDatabase(
      path,
      version: 7,
      onCreate: _criarTabelas,
      onUpgrade: _onUpgrade,
    );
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
        injetora_id TEXT NOT NULL,
        modelo_id TEXT NOT NULL,
        calcado_id TEXT NOT NULL,
        classificacao TEXT NOT NULL,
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
        deletado_em INTEGER
      )
    ''');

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

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Adiciona colunas de sincronização e soft delete nas tabelas da v1
      await db.execute(
          'ALTER TABLE injetoras ADD COLUMN sincronizado INTEGER DEFAULT 0');
      await db.execute('ALTER TABLE injetoras ADD COLUMN deletado_em INTEGER');
      await db.execute(
          'ALTER TABLE modelos_sapato ADD COLUMN sincronizado INTEGER DEFAULT 0');
      await db
          .execute('ALTER TABLE modelos_sapato ADD COLUMN deletado_em INTEGER');
      await db.execute(
          'ALTER TABLE dosagens ADD COLUMN sincronizado INTEGER DEFAULT 0');
      await db.execute('ALTER TABLE dosagens ADD COLUMN deletado_em INTEGER');
      await db.execute(
          'ALTER TABLE historico ADD COLUMN sincronizado INTEGER DEFAULT 0');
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
          'CREATE INDEX IF NOT EXISTS idx_calcados_atualizado_em ON calcados(atualizado_em)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_calcados_deletado_em ON calcados(deletado_em)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_calcados_modelo_id ON calcados(modelo_id)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_injetora_modelos_injetora ON injetora_modelos(injetora_id)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_injetora_modelos_modelo ON injetora_modelos(modelo_id)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_injetora_modelos_deletado_em ON injetora_modelos(deletado_em)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_parametros_atualizado_em ON parametros(atualizado_em)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_parametros_deletado_em ON parametros(deletado_em)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_parametros_injetora_id ON parametros(injetora_id)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_parametros_calcado_id ON parametros(calcado_id)');

      // --- MIGRAÇÃO DOS DADOS EXISTENTES ---
      // 1. Para cada dosagem existente, criar parâmetros em cada calçado do modelo
      //    Se o modelo não tiver calçados, não migra (aviso será mostrado na tela)
      final dosagens = await db.query(
        'dosagens',
        where: 'deletado_em IS NULL',
      );

      for (final dos in dosagens) {
        final injetoraId = dos['injetora_id'] as String;
        final modeloId = dos['modelo_id'] as String;
        final pesoGramas = (dos['peso_gramas'] as num?)?.toDouble() ?? 0.0;
        final tempoCiclo = dos['tempo_ciclo_segundos'] as int?;
        final observacao = dos['observacao'] as String?;
        final criadoEm = dos['criado_em'] as int? ?? 0;
        final atualizadoEm = dos['atualizado_em'] as int?;

        // Vincula injetora ↔ modelo
        await db.insert(
          'injetora_modelos',
          {
            'injetora_id': injetoraId,
            'modelo_id': modeloId,
            'criado_em': criadoEm,
            'deletado_em': null,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        // Busca calçados deste modelo
        final calcados = await db.query(
          'calcados',
          where: 'modelo_id = ? AND deletado_em IS NULL',
          whereArgs: [modeloId],
        );

        for (final calc in calcados) {
          final calcadoId = calc['id'] as String;
          await db.insert(
            'parametros',
            {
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
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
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

      if (oldVersion < 5) {
        final colunas =
            await db.rawQuery('PRAGMA table_info(injetora_modelos)');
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
    }

    if (oldVersion < 6) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS matriz_qualidade (
          id TEXT PRIMARY KEY,
          injetora_id TEXT NOT NULL,
          modelo_id TEXT NOT NULL,
          calcado_id TEXT NOT NULL,
          classificacao TEXT NOT NULL,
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
      await db.execute(
        'ALTER TABLE calcados ADD COLUMN peso_gramas REAL',
      );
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
    await db.insert(
      'configuracao',
      {'chave': 'nome_usuario', 'valor': nome},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> salvarConfiguracao(String chave, String valor) async {
    final db = await database;
    await db.insert(
      'configuracao',
      {'chave': chave, 'valor': valor},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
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

  Future<void> registrarAberturaInjetora(String injetoraId) async {
    final chave = 'acessos_injetora_$injetoraId';
    final valorAtual = await lerConfiguracao(chave);
    final acessos = valorAtual == null ? 0 : int.tryParse(valorAtual);
    if (acessos == null) {
      throw FormatException('Contador de acessos inválido para $injetoraId');
    }
    await salvarConfiguracao(chave, '${acessos + 1}');
  }

  Future<Injetora?> getInjetoraMaisAcessada() async {
    final injetoras = await getInjetoras();
    Injetora? maisAcessada;
    var maiorContagem = 0;

    for (final injetora in injetoras) {
      final valor = await lerConfiguracao('acessos_injetora_${injetora.id}');
      final acessos = valor == null ? 0 : int.tryParse(valor);
      if (acessos == null) {
        throw FormatException(
          'Contador de acessos inválido para ${injetora.id}',
        );
      }
      if (acessos > maiorContagem) {
        maiorContagem = acessos;
        maisAcessada = injetora;
      }
    }
    return maisAcessada;
  }

  Future<int> contarModelosPorInjetora(String injetoraId) async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(DISTINCT modelo_id) as total FROM injetora_modelos WHERE injetora_id = ? AND deletado_em IS NULL',
      [injetoraId],
    );
    return result.first['total'] as int? ?? 0;
  }

  Future<String> inserirInjetora(Injetora injetora) async {
    final db = await database;
    final id = injetora.id ?? _uuid.v4();
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.insert(
      'injetoras',
      {
        ...injetora.toMap(),
        'id': id,
        'atualizado_em': agora,
        'sincronizado': 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return id;
  }

  Future<int> atualizarInjetora(Injetora injetora) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return await db.update(
      'injetoras',
      {
        ...injetora.toMap(),
        'atualizado_em': agora,
        'sincronizado': 0,
      },
      where: 'id = ?',
      whereArgs: [injetora.id],
    );
  }

  Future<int> excluirInjetora(String id) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    // Soft delete nos vínculos injetora_modelos
    await db.update(
      'injetora_modelos',
      {
        'deletado_em': agora,
        'atualizado_em': agora,
        'sincronizado': 0,
      },
      where: 'injetora_id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
    // Soft delete nos parametros vinculados
    await db.update(
      'parametros',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'injetora_id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
    // Soft delete na injetora
    return await db.update(
      'injetoras',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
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

  Future<String> inserirModelo(ModeloSapato modelo) async {
    final db = await database;
    final id = modelo.id ?? _uuid.v4();
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.insert(
      'modelos_sapato',
      {
        ...modelo.toMap(),
        'id': id,
        'atualizado_em': agora,
        'sincronizado': 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return id;
  }

  Future<int> atualizarModelo(ModeloSapato modelo) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return await db.update(
      'modelos_sapato',
      {
        ...modelo.toMap(),
        'atualizado_em': agora,
        'sincronizado': 0,
      },
      where: 'id = ?',
      whereArgs: [modelo.id],
    );
  }

  Future<int> excluirModelo(String id) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    // Soft delete nos vínculos injetora_modelos
    await db.update(
      'injetora_modelos',
      {
        'deletado_em': agora,
        'atualizado_em': agora,
        'sincronizado': 0,
      },
      where: 'modelo_id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
    // Soft delete nos calcados vinculados
    await db.update(
      'calcados',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'modelo_id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
    // Soft delete nos parametros vinculados (via calcados)
    // Primeiro pega os calcados deste modelo
    final calcados = await db.query(
      'calcados',
      where: 'modelo_id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
    for (final calc in calcados) {
      await db.update(
        'parametros',
        {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
        where: 'calcado_id = ? AND deletado_em IS NULL',
        whereArgs: [calc['id']],
      );
    }
    // Soft delete no modelo
    return await db.update(
      'modelos_sapato',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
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
    await db.insert(
      'calcados',
      {
        ...calcado.toMap(),
        'id': id,
        'atualizado_em': agora,
        'sincronizado': 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return id;
  }

  Future<int> atualizarCalcado(Calcado calcado) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return await db.update(
      'calcados',
      {
        ...calcado.toMap(),
        'atualizado_em': agora,
        'sincronizado': 0,
      },
      where: 'id = ?',
      whereArgs: [calcado.id],
    );
  }

  Future<int> excluirCalcado(String id) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return await db.update(
      'calcados',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
  }

  Future<bool> numeracaoExisteNoModelo(String modeloId, String numeracao,
      {String? excluiId}) async {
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

  // ---------- INJETORA_MODELOS ----------
  Future<List<InjetoraModelo>> getInjetoraModelosPorInjetora(
      String injetoraId) async {
    final db = await database;
    final maps = await db.query(
      'injetora_modelos',
      where: 'injetora_id = ? AND deletado_em IS NULL',
      whereArgs: [injetoraId],
    );
    return List.generate(maps.length, (i) => InjetoraModelo.fromMap(maps[i]));
  }

  Future<List<String>> getModeloIdsVinculadosAInjetora(
      String injetoraId) async {
    final vinculos = await getInjetoraModelosPorInjetora(injetoraId);
    return vinculos
        .where((v) => v.modeloId != null)
        .map((v) => v.modeloId!)
        .toList();
  }

  Future<void> vincularModeloAInjetora(
      String injetoraId, String modeloId) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.insert(
      'injetora_modelos',
      {
        'injetora_id': injetoraId,
        'modelo_id': modeloId,
        'criado_em': agora,
        'atualizado_em': agora,
        'sincronizado': 0,
        'deletado_em': null,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> desvincularModeloDeInjetora(
      String injetoraId, String modeloId) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    // Soft delete nos parametros deste vínculo (via calcados do modelo)
    final calcados = await db.query(
      'calcados',
      where: 'modelo_id = ? AND deletado_em IS NULL',
      whereArgs: [modeloId],
    );
    for (final calc in calcados) {
      await db.update(
        'parametros',
        {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
        where: 'injetora_id = ? AND calcado_id = ? AND deletado_em IS NULL',
        whereArgs: [injetoraId, calc['id']],
      );
    }
    return await db.update(
      'injetora_modelos',
      {
        'deletado_em': agora,
        'atualizado_em': agora,
        'sincronizado': 0,
      },
      where: 'injetora_id = ? AND modelo_id = ? AND deletado_em IS NULL',
      whereArgs: [injetoraId, modeloId],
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
    await db.insert(
      'parametros',
      {
        ...parametro.toMap(),
        'id': id,
        'atualizado_em': agora,
        'sincronizado': 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return id;
  }

  Future<ResultadoImportacaoConfiguracao> importarModeloComDosagens({
    required String nomeModelo,
    required String injetoraId,
    required List<DosagemImportada> dosagens,
    required String nomeUsuario,
  }) async {
    final nome = nomeModelo.trim();
    if (nome.isEmpty) {
      throw ArgumentError.value(nomeModelo, 'nomeModelo', 'Não pode ser vazio');
    }
    if (dosagens.isEmpty) {
      throw ArgumentError.value(dosagens, 'dosagens', 'Lista vazia');
    }

    String normalizarNumeracao(String valor) => valor
        .trim()
        .replaceAll(RegExp(r'\s*r\s*1$', caseSensitive: false), ' R1')
        .replaceAll(RegExp(r'\s+'), ' ')
        .toLowerCase();
    String normalizarNome(String valor) => valor.trim().toLowerCase();
    final numeracoes = <String>{};
    for (final dosagem in dosagens) {
      final numeracao = dosagem.numeracao.trim();
      if (numeracao.isEmpty ||
          !dosagem.dosagemGramas.isFinite ||
          dosagem.dosagemGramas <= 0) {
        throw FormatException('Numeração ou dosagem inválida.');
      }
      if (!numeracoes.add(normalizarNumeracao(numeracao))) {
        throw FormatException('A numeração $numeracao aparece mais de uma vez.');
      }
    }

    final db = await database;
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
      for (final modelo in modelos) {
        if (normalizarNome(modelo['nome']?.toString() ?? '') ==
            normalizarNome(nome)) {
          modeloExistente = modelo;
          break;
        }
      }

      final agora = DateTime.now().millisecondsSinceEpoch;
      final modeloCriado = modeloExistente == null;
      final modeloId = modeloExistente?['id']?.toString() ?? _uuid.v4();

      if (modeloCriado) {
        await txn.insert('modelos_sapato', {
          'id': modeloId,
          'nome': nome,
          'criado_em': agora,
          'atualizado_em': agora,
          'sincronizado': 0,
        });
        await _adicionarHistoricoNaTransacao(
          txn,
          tipo: 'modelo',
          tabela: 'modelos_sapato',
          registroId: modeloId,
          campo: 'criacao',
          valorNovo: nome,
          contexto: 'Importado de uma imagem',
          nomeUsuario: nomeUsuario,
          dataHora: agora,
        );
      }

      final vinculos = await txn.query(
        'injetora_modelos',
        columns: ['injetora_id'],
        where: 'injetora_id = ? AND modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [injetoraId, modeloId],
        limit: 1,
      );
      if (vinculos.isEmpty) {
        await txn.insert(
          'injetora_modelos',
          {
            'injetora_id': injetoraId,
            'modelo_id': modeloId,
            'criado_em': agora,
            'atualizado_em': agora,
            'sincronizado': 0,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      final calcados = await txn.query(
        'calcados',
        where: 'modelo_id = ? AND deletado_em IS NULL',
        whereArgs: [modeloId],
      );
      final calcadoIds = <String, String>{};
      for (final calcado in calcados) {
        final numeracao = normalizarNumeracao(
          calcado['numeracao']?.toString() ?? '',
        );
        calcadoIds.putIfAbsent(
          numeracao,
          () => calcado['id'].toString(),
        );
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
            'modelo_id': modeloId,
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
            dataHora: agora,
          );
        }

        final parametros = await txn.query(
          'parametros',
          columns: ['id'],
          where:
              'injetora_id = ? AND calcado_id = ? AND deletado_em IS NULL',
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
          contexto:
              '$nomeInjetora · $nome · Calçado ${item.numeracao.trim()}',
          nomeUsuario: nomeUsuario,
          dataHora: agora,
        );
      }

      return ResultadoImportacaoConfiguracao(
        modeloId: modeloId,
        modeloCriado: modeloCriado,
        numeracoesCriadas: numeracoesCriadas,
        dosagensCriadas: dosagensCriadas,
        dosagensExistentes: dosagensExistentes,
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
      'data_hora': dataHora,
      'sincronizado': 0,
    });
  }

  Future<int> atualizarParametro(Parametro parametro) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return await db.update(
      'parametros',
      {
        ...parametro.toMap(),
        'atualizado_em': agora,
        'sincronizado': 0,
      },
      where: 'id = ?',
      whereArgs: [parametro.id],
    );
  }

  Future<int> excluirParametro(String id) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return await db.update(
      'parametros',
      {'deletado_em': agora, 'atualizado_em': agora, 'sincronizado': 0},
      where: 'id = ? AND deletado_em IS NULL',
      whereArgs: [id],
    );
  }

  Future<String> inserirRegistroMatriz(RegistroMatriz registro) async {
    final db = await database;
    final id = registro.id ?? _uuid.v4();
    final agora = DateTime.now().millisecondsSinceEpoch;
    await db.insert(
      'matriz_qualidade',
      {
        ...registro.toMap(),
        'id': id,
        'atualizado_em': agora,
        'sincronizado': 0,
        'deletado_em': null,
      },
    );
    return id;
  }

  Future<int> excluirRegistroMatriz(String id) async {
    final db = await database;
    final agora = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      'matriz_qualidade',
      {
        'deletado_em': agora,
        'atualizado_em': agora,
        'sincronizado': 0,
      },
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
    await db.insert(
      'historico',
      {
        'id': id,
        'tipo': tipo,
        'tabela': tabela,
        'registro_id': registroId,
        'campo': campo,
        'valor_antigo': valorAntigo,
        'valor_novo': valorNovo,
        'contexto': contexto,
        'nome_usuario': nomeUsuario,
        'data_hora': DateTime.now().millisecondsSinceEpoch,
        'sincronizado': 0,
      },
    );
  }

  Future<List<RegistroHistorico>> getHistorico({
    String? tipo,
    String? tabela,
    String? registroId,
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

    final maps = await db.query(
      'historico',
      where: whereClauses.isNotEmpty ? whereClauses.join(' AND ') : null,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      orderBy: 'data_hora DESC',
    );
    return List.generate(
        maps.length, (i) => RegistroHistorico.fromMap(maps[i]));
  }

  Future<int> limparHistorico() async {
    final db = await database;
    return await db.delete('historico');
  }
}
