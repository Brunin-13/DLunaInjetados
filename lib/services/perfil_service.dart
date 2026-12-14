import 'package:supabase_flutter/supabase_flutter.dart';

import 'db_service.dart';

/// Nome de exibição da conta, guardado no Supabase (tabela `perfis`).
///
/// A tabela é a fonte da verdade: o administrador pode ajustar o nome pelo SQL
/// Editor e o app passa a usá-lo no próximo acesso. Quando o aparelho está sem
/// internet, o nome fica guardado como pendente e é enviado na próxima
/// sincronização — sem sobrescrever a escolha local com o valor antigo.
class PerfilService {
  PerfilService._();

  static const tabela = 'perfis';
  static String _chavePendente(String userId) =>
      'perfil_nome_pendente_$userId';

  static User? _usuarioAtual() {
    try {
      return Supabase.instance.client.auth.currentUser;
    } catch (_) {
      // Supabase indisponível (testes/offline).
      return null;
    }
  }

  /// Grava o nome da conta no servidor. Se a rede falhar, deixa pendente.
  static Future<bool> salvarNome(String nome) async {
    final usuario = _usuarioAtual();
    final limpo = nome.trim();
    if (usuario == null || limpo.isEmpty) return false;
    try {
      await _enviar(usuario, limpo);
      await _limparPendente(usuario);
      return true;
    } catch (_) {
      await DbService.instance.salvarConfiguracao(
        _chavePendente(usuario.id),
        limpo,
      );
      return false;
    }
  }

  /// Tenta enviar um nome que ficou guardado por falta de conexão.
  ///
  /// Devolve `true` quando não há nada pendente ou quando o envio terminou.
  static Future<bool> enviarPendente() async {
    final usuario = _usuarioAtual();
    if (usuario == null) return false;
    final pendente =
        (await DbService.instance.lerConfiguracao(
          _chavePendente(usuario.id),
        ))?.trim() ??
        '';
    if (pendente.isEmpty) return true;
    try {
      await _enviar(usuario, pendente);
      await _limparPendente(usuario);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> temPendente() async {
    final usuario = _usuarioAtual();
    if (usuario == null) return false;
    final pendente = (await DbService.instance.lerConfiguracao(
      _chavePendente(usuario.id),
    ))?.trim();
    return pendente != null && pendente.isNotEmpty;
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
      // Primeiro tenta subir uma escolha feita offline. Se ainda não der,
      // mantém o nome local em vez de trocar pelo valor antigo do servidor.
      if (await temPendente()) {
        final enviou = await enviarPendente();
        if (!enviou) return null;
      }
      final nome = await buscarNome().timeout(const Duration(seconds: 8));
      if (nome == null) return null;
      await DbService.instance.salvarNomeUsuario(nome);
      return nome;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _enviar(User usuario, String nome) async {
    await Supabase.instance.client.from(tabela).upsert({
      'id': usuario.id,
      'nome': nome,
      'atualizado_em': DateTime.now().toUtc().toIso8601String(),
    });
  }

  static Future<void> _limparPendente(User usuario) {
    return DbService.instance.excluirConfiguracao(_chavePendente(usuario.id));
  }
}
