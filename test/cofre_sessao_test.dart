import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/services/cofre_sessao.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  test('guarda, lê e remove a sessão no cofre', () async {
    final cofre = CofreSessao();

    expect(await cofre.hasAccessToken(), isFalse);

    await cofre.persistSession('{"access_token":"x"}');
    expect(await cofre.hasAccessToken(), isTrue);
    expect(await cofre.accessToken(), '{"access_token":"x"}');

    await cofre.removePersistedSession();
    expect(await cofre.hasAccessToken(), isFalse);
  });

  test('apaga a sessão antiga em texto puro do SharedPreferences', () async {
    SharedPreferences.setMockInitialValues({
      'sb-dluna-auth-token': 'token-antigo',
      'outra-chave': 'mantida',
    });

    await CofreSessao().initialize();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('sb-dluna-auth-token'), isFalse);
    expect(prefs.getString('outra-chave'), 'mantida');
  });
}
