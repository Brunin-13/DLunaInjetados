import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Guarda a sessão do Supabase no cofre do sistema (Android Keystore,
/// Keychain, Credential Manager), em vez do SharedPreferences.
///
/// O token de sessão vale como a conta: quem lê o arquivo entra sem senha.
/// Como o `supabase_flutter` usa SharedPreferences por padrão — texto puro e
/// incluído no backup do Android —, o app passa esta implementação em
/// `Supabase.initialize`. A limpeza em [initialize] apaga o token antigo que
/// versões anteriores deixaram em texto puro.
class CofreSessao extends LocalStorage {
  CofreSessao({
    FlutterSecureStorage? cofre,
    Future<SharedPreferences> Function()? preferencias,
  }) : _cofre = cofre ?? const FlutterSecureStorage(),
       _preferencias = preferencias ?? SharedPreferences.getInstance;

  /// Chave usada dentro do cofre. O valor é o JSON da sessão.
  static const String chaveSessao = 'supabase_sessao';

  final FlutterSecureStorage _cofre;
  final Future<SharedPreferences> Function() _preferencias;

  @override
  Future<void> initialize() async {
    try {
      final prefs = await _preferencias();
      final antigas = prefs
          .getKeys()
          .where(
            (chave) =>
                chave.startsWith('sb-') && chave.endsWith('-auth-token'),
          )
          .toList();
      for (final chave in antigas) {
        await prefs.remove(chave);
      }
    } catch (_) {
      // Sem SharedPreferences, o token antigo continua lá; a sessão nova já
      // nasce no cofre. O backup do Android está desligado no manifesto.
    }
  }

  @override
  Future<bool> hasAccessToken() async {
    final sessao = await accessToken();
    return sessao != null && sessao.isNotEmpty;
  }

  @override
  Future<String?> accessToken() => _cofre.read(key: chaveSessao);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _cofre.write(key: chaveSessao, value: persistSessionString);

  @override
  Future<void> removePersistedSession() => _cofre.delete(key: chaveSessao);
}
