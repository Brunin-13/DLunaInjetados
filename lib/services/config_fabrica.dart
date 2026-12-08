import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';

/// Guarda para qual projeto Supabase este aparelho está apontando.
///
/// Por padrão usa a fábrica já configurada no aplicativo (as constantes de
/// `lib/config/supabase_config.dart`). Quem cria a própria empresa salva outra
/// URL/chave no cofre do aparelho, sem alterar a fábrica original.
class ConfigFabrica {
  static const _cofre = FlutterSecureStorage();
  static const _chaveUrl = 'fabrica_supabase_url';
  static const _chaveChave = 'fabrica_supabase_chave';

  static String _url = supabaseUrl;
  static String _chave = supabaseAnonKey;

  static String get url => _url;
  static String get chave => _chave;

  /// `true` quando está usando a fábrica que veio junto com o aplicativo.
  static bool get usandoPadrao => _url == supabaseUrl && _chave == supabaseAnonKey;

  /// Muda de valor quando o projeto Supabase é trocado em tempo de execução.
  /// A raiz do aplicativo escuta para se reconstruir com o cliente novo.
  static final ValueNotifier<int> geracao = ValueNotifier<int>(0);

  /// Lê a configuração salva no aparelho (se houver).
  static Future<void> carregar() async {
    try {
      final url = await _cofre.read(key: _chaveUrl);
      final chave = await _cofre.read(key: _chaveChave);
      if (url != null &&
          url.trim().isNotEmpty &&
          chave != null &&
          chave.trim().isNotEmpty) {
        _url = url.trim();
        _chave = chave.trim();
      }
    } catch (_) {
      // Sem cofre disponível: segue com a fábrica padrão.
    }
  }

  /// Salva a configuração de uma empresa própria (apenas no aparelho).
  static Future<void> salvar({
    required String url,
    required String chave,
  }) async {
    final urlLimpa = url.trim().replaceAll(RegExp(r'/+$'), '');
    final chaveLimpa = chave.trim();
    await _cofre.write(key: _chaveUrl, value: urlLimpa);
    await _cofre.write(key: _chaveChave, value: chaveLimpa);
    _url = urlLimpa;
    _chave = chaveLimpa;
  }

  /// Volta para a fábrica original que veio no aplicativo.
  static Future<void> voltarAoPadrao() async {
    try {
      await _cofre.delete(key: _chaveUrl);
      await _cofre.delete(key: _chaveChave);
    } catch (_) {}
    _url = supabaseUrl;
    _chave = supabaseAnonKey;
  }

  /// Aponta o aplicativo para outro projeto Supabase agora.
  ///
  /// A sessão de login do projeto antigo não vale no novo, então a tela de
  /// login volta a aparecer (é o esperado ao criar a própria empresa).
  static Future<void> trocarProjeto({
    required String url,
    required String chave,
  }) async {
    await Supabase.instance.dispose();
    await Supabase.initialize(url: url, publishableKey: chave);
    _url = url;
    _chave = chave;
    geracao.value++;
  }
}
