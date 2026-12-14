import 'package:supabase_flutter/supabase_flutter.dart';
import 'db_service.dart';
import 'papeis_service.dart';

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

    await registrarContaAtual();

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
      // Banco sem a migration (versão antiga): não trava ninguém. Só a tabela
      // realmente ausente indica isso — uma falha de permissão NÃO pode virar
      // "tem acesso", senão o app abre vazio para quem não é membro.
      if (_tabelaAusente(erro)) return true;
      // Sem internet ou banco fora do ar: vale o último resultado conhecido.
      return (await DbService.instance.lerConfiguracao(_chaveOk)) == '1';
    } catch (_) {
      return (await DbService.instance.lerConfiguracao(_chaveOk)) == '1';
    }
  }

  static bool _tabelaAusente(PostgrestException erro) {
    final texto = erro.message.toLowerCase();
    return erro.code == 'PGRST205' ||
        erro.code == '42P01' ||
        (texto.contains('could not find the table') &&
            texto.contains('membros')) ||
        (texto.contains('relation') && texto.contains('membros'));
  }

  /// Confere o código e libera esta conta.
  static Future<void> entrar(String codigo) async {
    try {
      await Supabase.instance.client.rpc(
        'entrar_fabrica',
        params: {'p_codigo': codigo.trim()},
      );
    } on PostgrestException catch (erro) {
      throw AcessoFabricaException(_mensagemDeErro(erro));
    } catch (erro) {
      throw AcessoFabricaException(
        'Não foi possível entrar. Verifique a internet e tente de novo.\n\n'
        '$erro',
      );
    }

    // O RPC pode responder "ok" sem ter gravado o vínculo (policy/trigger
    // antiga). Confere de verdade antes de liberar o app, senão a tela abre
    // sem dados e parece que a fábrica está vazia.
    final entrou = await _conferirMembro();
    if (!entrou) {
      throw const AcessoFabricaException(
        'O código foi aceito, mas a conta não entrou na fábrica. '
        'Confira se a migration 20261208_fabrica_acesso.sql foi executada '
        'no Supabase.',
      );
    }
    await _guardarCache(true);
    await registrarContaAtual();
    // Conta nova (ou que já sincronizou sem acesso) pode ter um `ultimo_sync`
    // adiantado: zera para baixar todo o banco da fábrica agora.
    await DbService.instance.salvarConfiguracao('ultimo_sync', '0');
    await DbService.instance.salvarConfiguracao('carga_completa_feita', '0');
  }

  /// Grava no banco local quem está logado e qual é o papel da conta.
  ///
  /// O id alimenta o gatilho que carimba `criado_por` em cada registro novo,
  /// inclusive offline. O papel vem de `membros.papel` quando essa migration já
  /// rodou; sem ela, a conta entra como operador — o que só a impede de limpar
  /// registros antigos que não têm dono.
  static Future<void> registrarContaAtual() async {
    final cliente = Supabase.instance.client;
    final usuario = cliente.auth.currentUser;
    if (usuario == null) return;

    await DbService.instance.definirUsuarioAtual(usuario.id);

    // Papel já confirmado para esta conta: vale mesmo sem internet. Antes, um
    // administrador que abrisse o app offline caía para operador e perdia a
    // Área Admin até a próxima sincronização.
    var papel = await PapeisService.papelGuardado(usuario.id) ?? 'operador';
    try {
      final linha = await cliente
          .from('membros')
          .select('papel')
          .eq('user_id', usuario.id)
          .maybeSingle();
      // Conta sem vínculo com a fábrica não é administradora.
      papel = linha != null && linha['papel'] == 'admin'
          ? 'admin'
          : 'operador';
    } catch (_) {
      // Coluna `papel` ainda não existe (ou sem internet): mantém o conhecido.
    }
    await PapeisService.salvarPapel(papel, usuario.id);
  }

  static Future<bool> _conferirMembro() async {
    final cliente = Supabase.instance.client;
    final usuario = cliente.auth.currentUser;
    if (usuario == null) return false;
    try {
      final linha = await cliente
          .from('membros')
          .select('user_id')
          .eq('user_id', usuario.id)
          .maybeSingle();
      return linha != null;
    } catch (_) {
      // Não deu para confirmar agora (rede): o RPC já respondeu "ok".
      return true;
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
