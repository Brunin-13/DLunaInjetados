import 'package:supabase_flutter/supabase_flutter.dart';

import 'db_service.dart';

/// Nome de exibição da conta, guardado no Supabase (tabela `perfis`).
///
/// A tabela é a fonte da verdade: o administrador pode ajustar o nome pelo SQL
/// Editor e o app passa a usá-lo no próximo acesso.
class PerfilService {
  PerfilService._();

  static const tabela = 'perfis';

  static User? _usuarioAtual() {
    try {
      return Supabase.instance.client.auth.currentUser;
    } catch (_) {
      // Supabase indisponível (testes/offline).
      return null;
    }
  }

  /// Grava o nome da conta no servidor. Falhas de rede são ignoradas.
  static Future<bool> salvarNome(String nome) async {
    final usuario = _usuarioAtual();
    final limpo = nome.trim();
    if (usuario == null || limpo.isEmpty) return false;
    try {
      await Supabase.instance.client.from(tabela).upsert({
        'id': usuario.id,
        'nome': limpo,
        'atualizado_em': DateTime.now().toUtc().toIso8601String(),
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> buscarNome() async {
    final usuario = _usuarioAtual();
    if (usuario == null) return null;
    final linha = await Supabase.instance.client
        .from(tabela)
        .select('nome')
        .eq('id', usuario.id)
        .maybeSingle();
    final nome = (linha?['nome'] as String?)?.trim();
    return (nome == null || nome.isEmpty) ? null : nome;
  }

  /// Traz o nome do banco para o aparelho. Falhas de rede são ignoradas.
  static Future<String?> sincronizar() async {
    try {
      final nome = await buscarNome().timeout(const Duration(seconds: 8));
      if (nome == null) return null;
      await DbService.instance.salvarNomeUsuario(nome);
      return nome;
    } catch (_) {
      return null;
    }
  }
}
