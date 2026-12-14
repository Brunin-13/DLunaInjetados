import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/models/funcao_membro.dart';
import 'package:producao_calcados/services/db_service.dart';
import 'package:producao_calcados/services/papeis_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory documentosTemporarios;

  setUpAll(() async {
    documentosTemporarios = await Directory.systemTemp.createTemp(
      'papeis-conta-',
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

  test('o papel guardado vale só para a conta que o confirmou', () async {
    await DbService.instance.definirUsuarioAtual('conta-admin');
    await PapeisService.salvarPapel(PapeisService.admin, 'conta-admin');

    expect(await PapeisService.papel(), PapeisService.admin);

    // Outra pessoa entra no mesmo aparelho: não herda o administrador.
    await DbService.instance.definirUsuarioAtual('conta-operador');
    expect(await PapeisService.papel(), PapeisService.operador);
    // A cópia antiga continua identificada como da outra conta.
    expect(
      await PapeisService.papelGuardado('conta-admin'),
      PapeisService.admin,
    );
    expect(await PapeisService.papelGuardado('conta-operador'), isNull);

    // Quando o servidor confirma o operador, o papel dele fica guardado.
    await PapeisService.salvarPapel(PapeisService.operador, 'conta-operador');
    expect(await PapeisService.papel(), PapeisService.operador);
    expect(
      await PapeisService.papelGuardado('conta-operador'),
      PapeisService.operador,
    );
  });

  test('sem conta o app continua liberado (testes e primeiro uso)', () async {
    await DbService.instance.definirUsuarioAtual(null);

    expect(await PapeisService.papel(), PapeisService.admin);
  });

  test(
    'a tag de função guardada vale só para a conta que a confirmou',
    () async {
      await DbService.instance.definirUsuarioAtual('conta-chefe');
      await PapeisService.salvarFuncao(FuncaoMembro.chefe.id, 'conta-chefe');

      expect(await PapeisService.funcao(), FuncaoMembro.chefe.id);

      // Outra pessoa no mesmo aparelho não herda a tag da anterior.
      await DbService.instance.definirUsuarioAtual('conta-auxiliar');
      expect(await PapeisService.funcao(), isNull);

      await PapeisService.salvarFuncao(null, 'conta-auxiliar');
      expect(await PapeisService.funcao(), isNull);
    },
  );

  test('as três tags de função são reconhecidas pelo id', () {
    expect(FuncaoMembro.porId('CHEFE'), FuncaoMembro.chefe);
    expect(FuncaoMembro.porId(' misturador '), FuncaoMembro.misturador);
    expect(FuncaoMembro.porId('auxiliar'), FuncaoMembro.auxiliar);
    expect(FuncaoMembro.porId(null), isNull);
    expect(FuncaoMembro.porId('inventada'), isNull);
  });
}
