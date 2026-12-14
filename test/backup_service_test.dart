import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/models/injetora.dart';
import 'package:producao_calcados/services/backup_service.dart';
import 'package:producao_calcados/services/db_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory documentosTemporarios;

  setUpAll(() async {
    documentosTemporarios = await Directory.systemTemp.createTemp(
      'backup-diario-',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          if (call.method == 'getApplicationDocumentsDirectory') {
            return documentosTemporarios.path;
          }
          return null;
        });

    await DbService.instance.init();
  });

  tearDownAll(() async {
    await DbService.instance.fechar();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    await documentosTemporarios.delete(recursive: true);
  });

  test('backup diário cria arquivo compactado e lista', () async {
    await DbService.instance.salvarConfiguracao('ultimo_backup_diario', '');
    final resultado = await BackupService.instance.backupDiario(forcar: true);

    expect(resultado, isNotNull);
    final arquivo = File(resultado!.caminho);
    expect(await arquivo.exists(), isTrue);
    expect(arquivo.path, endsWith('.db.gz'));
    expect(resultado.bytes, greaterThan(0));

    final backups = await BackupService.instance.listar();
    expect(
      backups.any((item) => item.caminho == resultado.caminho),
      isTrue,
    );
  });

  test('restaura o conteúdo e passa no teste de restauração', () async {
    await DbService.instance.salvarConfiguracao('ultimo_backup_diario', '');
    await DbService.instance.salvarConfiguracao('nome_usuario', 'Antes');

    final id = await DbService.instance.inserirInjetora(
      Injetora(nome: 'Injetora do backup'),
    );
    final backup = await BackupService.instance.backupDiario(forcar: true);
    expect(backup, isNotNull);

    final db = await DbService.instance.database;
    await DbService.instance.atualizarInjetora(
      Injetora(id: id, nome: 'Injetora alterada depois'),
    );
    expect(
      (await db.query('injetoras', where: 'id = ?', whereArgs: [id])).single['nome'],
      'Injetora alterada depois',
    );

    await BackupService.instance.restaurar(
      (await BackupService.instance.listar()).firstWhere(
        (item) => item.caminho == backup!.caminho,
      ),
    );

    final restaurado = await (await DbService.instance.database).query(
      'injetoras',
      where: 'id = ?',
      whereArgs: [id],
    );
    expect(restaurado.single['nome'], 'Injetora do backup');

    final teste = await BackupService.instance.testarRestauracao(
      (await BackupService.instance.listar()).firstWhere(
        (item) => item.caminho == backup!.caminho,
      ),
    );
    expect(teste.ok, isTrue);
    expect(teste.tabelas, greaterThan(0));
  });
}
