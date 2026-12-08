import 'package:supabase_flutter/supabase_flutter.dart';
import 'db_service.dart';

/// Erro de acesso com mensagem já pronta para o usuário.
class AcessoFabricaException implements Exception {
  final String mensagem;

  const AcessoFabricaException(this.mensagem);

  @override
  String toString() => mensagem;
}

/// Código único de acesso à fábrica.
///
/// A checagem de verdade é feita pelo banco (RLS + `entrar_fabrica`). O
/// aplicativo só evita mostrar telas inúteis para quem não é membro.
class AcessoFabrica {
  static const _chaveOk = 'fabrica_acesso_ok';

  /// O usuário logado já entrou na fábrica?
  static Future<bool> souMembro() async {
    final cliente = Supabase.instance.client;
    final usuario = cliente.auth.currentUser;
    if (usuario == null) return false;

    try {
      final linha = await cliente
          .from('membros')
          .select('user_id')
          .eq('user_id', usuario.id)
          .maybeSingle();
      final tem = linha != null;
      await _guardarCache(tem);
      return tem;
    } on PostgrestException catch (erro) {
      // Banco sem a migration (versão antiga): não trava ninguém.
      if (erro.code == 'PGRST205' ||
          erro.message.toLowerCase().contains('membros')) {
        return true;
      }
      // Sem internet ou banco fora do ar: vale o último resultado conhecido.
      return (await DbService.instance.lerConfiguracao(_chaveOk)) == '1';
    } catch (_) {
      return (await DbService.instance.lerConfiguracao(_chaveOk)) == '1';
    }
  }

  /// Confere o código e libera esta conta.
  static Future<void> entrar(String codigo) async {
    try {
      await Supabase.instance.client.rpc(
        'entrar_fabrica',
        params: {'p_codigo': codigo.trim()},
      );
      await _guardarCache(true);
    } on PostgrestException catch (erro) {
      throw AcessoFabricaException(_mensagemDeErro(erro));
    } catch (erro) {
      throw AcessoFabricaException(
        'Não foi possível entrar. Verifique a internet e tente de novo.\n\n'
        '$erro',
      );
    }
  }

  /// Remove o vínculo desta conta com a fábrica.
  static Future<void> sair() async {
    try {
      await Supabase.instance.client.rpc('sair_fabrica');
    } catch (_) {
      // Sem internet: a remoção local abaixo já resolve neste aparelho.
    }
    await _guardarCache(false);
  }

  /// Esquece o acesso guardado (usado ao trocar de conta).
  static Future<void> esquecer() => _guardarCache(false);

  static Future<void> _guardarCache(bool ok) async {
    await DbService.instance.salvarConfiguracao(_chaveOk, ok ? '1' : '0');
  }

  static String _mensagemDeErro(PostgrestException erro) {
    final texto = erro.message.toLowerCase();
    if (erro.code == '28P01' ||
        texto.contains('inválido') ||
        texto.contains('invalido')) {
      return 'Código inválido. Confira com quem administra a fábrica.';
    }
    if (erro.code == '28000' || texto.contains('login')) {
      return 'Sua sessão expirou. Entre de novo na conta.';
    }
    if (erro.code == 'PGRST202' || texto.contains('entrar_fabrica')) {
      return 'Este banco ainda não tem o código de acesso configurado. '
          'Execute a migration 20261208_fabrica_acesso.sql no Supabase.';
    }
    return 'Não foi possível entrar:\n${erro.message}';
  }
}
