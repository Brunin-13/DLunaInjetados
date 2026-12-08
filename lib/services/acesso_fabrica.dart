import 'package:supabase_flutter/supabase_flutter.dart';
import 'db_service.dart';

/// Dados da fábrica à qual a conta está vinculada.
class FabricaInfo {
  final String nome;
  final String papel;

  const FabricaInfo({required this.nome, required this.papel});

  bool get admin => papel == 'admin';

  @override
  String toString() => '$nome ($papel)';
}

/// Erro de acesso com mensagem já pronta para o usuário.
class AcessoFabricaException implements Exception {
  final String mensagem;

  const AcessoFabricaException(this.mensagem);

  @override
  String toString() => mensagem;
}

/// Controla a entrada na fábrica (ID/código) e a checagem de membro.
///
/// A checagem de verdade é feita pelo banco (RLS + `entrar_fabrica`). O
/// aplicativo só evita mostrar telas inúteis para quem não é membro.
class AcessoFabrica {
  static const _chaveOk = 'fabrica_acesso_ok';
  static const _chaveNome = 'fabrica_nome';
  static const _chavePapel = 'fabrica_papel';

  /// O usuário logado é membro desta fábrica?
  static Future<bool> souMembro() async {
    final cliente = Supabase.instance.client;
    final usuario = cliente.auth.currentUser;
    if (usuario == null) return false;

    try {
      final linha = await cliente
          .from('membros')
          .select('papel')
          .eq('user_id', usuario.id)
          .maybeSingle();
      final tem = linha != null;
      await _guardarCache(tem, papel: linha?['papel'] as String?);
      return tem;
    } on PostgrestException catch (erro) {
      // Banco sem a migration de fábrica (versão antiga): não trava ninguém.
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

  /// Entra na fábrica com o ID/código informado.
  static Future<FabricaInfo> entrar(String codigo) async {
    try {
      final resposta = await Supabase.instance.client.rpc(
        'entrar_fabrica',
        params: {'p_codigo': codigo.trim()},
      );
      final mapa = resposta is Map ? resposta : const {};
      final info = FabricaInfo(
        nome: (mapa['nome'] ?? 'Minha fábrica').toString(),
        papel: (mapa['papel'] ?? 'operador').toString(),
      );
      await _guardarCache(true, nome: info.nome, papel: info.papel);
      return info;
    } on PostgrestException catch (erro) {
      throw AcessoFabricaException(_mensagemDeErro(erro));
    } catch (erro) {
      throw AcessoFabricaException(
        'Não foi possível entrar na fábrica. Verifique a internet e tente '
        'de novo.\n\n$erro',
      );
    }
  }

  /// Nome e papel salvos no aparelho (para mostrar sem internet).
  static Future<FabricaInfo?> infoSalva() async {
    final nome = await DbService.instance.lerConfiguracao(_chaveNome);
    if (nome == null || nome.isEmpty) return null;
    final papel = await DbService.instance.lerConfiguracao(_chavePapel);
    return FabricaInfo(nome: nome, papel: papel ?? 'operador');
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

  /// Esquece o acesso guardado (usado ao trocar de projeto Supabase).
  static Future<void> esquecer() => _guardarCache(false);

  static Future<void> _guardarCache(
    bool ok, {
    String? nome,
    String? papel,
  }) async {
    await DbService.instance.salvarConfiguracao(_chaveOk, ok ? '1' : '0');
    if (nome != null) {
      await DbService.instance.salvarConfiguracao(_chaveNome, nome);
    }
    if (papel != null) {
      await DbService.instance.salvarConfiguracao(_chavePapel, papel);
    }
  }

  static String _mensagemDeErro(PostgrestException erro) {
    final texto = erro.message.toLowerCase();
    if (erro.code == '28P01' || texto.contains('inválido') || texto.contains('invalido')) {
      return 'ID da fábrica inválido. Confira com quem administra a fábrica.';
    }
    if (erro.code == '28000' || texto.contains('login')) {
      return 'Sua sessão expirou. Entre de novo na conta.';
    }
    if (erro.code == 'PGRST202' || texto.contains('entrar_fabrica')) {
      return 'Este banco ainda não tem a configuração de fábrica. '
          'Execute a migration 20261208_fabrica_acesso.sql no Supabase.';
    }
    return 'Não foi possível entrar na fábrica:\n${erro.message}';
  }
}
