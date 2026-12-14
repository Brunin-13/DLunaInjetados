import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/funcao_membro.dart';
import '../utils/log_seguro.dart';
import 'db_service.dart';

/// Um membro da fábrica, como aparece na aba Usuários.
class MembroFabrica {
  const MembroFabrica({
    required this.userId,
    required this.nome,
    required this.papel,
    this.funcao,
    this.criadoEm,
  });

  final String userId;
  final String nome;
  final String papel;

  /// Tag de função (`chefe`, `misturador`, `auxiliar`) ou `null`.
  final String? funcao;
  final DateTime? criadoEm;

  bool get admin => papel == 'admin';

  FuncaoMembro? get funcaoMembro => FuncaoMembro.porId(funcao);
}

/// Papéis da fábrica: administrador e operador.
///
/// O papel de verdade é gravado em `membros.papel` no Supabase e protegido por
/// RLS/RPC. O aparelho guarda uma cópia em `configuracao` para continuar
/// abrindo as telas certas quando estiver sem internet.
class PapeisService {
  PapeisService._();

  static const String chave = 'papel_usuario';

  /// Conta dona do papel guardado em [chave].
  ///
  /// Sem isso, em um aparelho usado por duas pessoas, a segunda herdaria o
  /// "administrador" da primeira ao entrar sem internet.
  static const String chaveDono = 'papel_usuario_id';

  static const String chaveFuncao = 'funcao_usuario';
  static const String chaveFuncaoDono = 'funcao_usuario_id';

  static const String admin = 'admin';
  static const String operador = 'operador';

  static Future<String> papel() async {
    // Sem login (testes e primeiro uso): libera, como já acontece na exclusão.
    final atual = await DbService.instance.usuarioAtualId();
    if (atual == null) return admin;

    final salvo = await DbService.instance.lerConfiguracao(chave);
    if (salvo != admin && salvo != operador) return operador;
    if (await donoEh(atual)) return salvo!;
    return operador;
  }

  /// Papel confirmado para [userId], ou `null` quando a cópia é de outra conta.
  static Future<String?> papelGuardado(String userId) async {
    if (!await donoEh(userId)) return null;
    final salvo = await DbService.instance.lerConfiguracao(chave);
    return salvo == admin || salvo == operador ? salvo : null;
  }

  static Future<bool> donoEh(String userId) async {
    final dono = await DbService.instance.lerConfiguracao(chaveDono);
    return dono != null && dono.trim() == userId;
  }

  /// Grava o papel junto com a conta dona dele.
  static Future<void> salvarPapel(String papel, String userId) async {
    final valor = papel == admin ? admin : operador;
    await DbService.instance.salvarConfiguracao(chave, valor);
    await DbService.instance.salvarConfiguracao(chaveDono, userId);
  }

  /// Tag de função confirmada para a conta atual, ou `null`.
  ///
  /// Como o papel, a cópia local é amarrada à conta: em aparelho compartilhado,
  /// ninguém herda a tag da pessoa anterior.
  static Future<String?> funcao() async {
    final atual = await DbService.instance.usuarioAtualId();
    if (atual == null) return null;
    if (!await donoFuncaoEh(atual)) return null;
    final salvo = await DbService.instance.lerConfiguracao(chaveFuncao);
    return FuncaoMembro.porId(salvo)?.id;
  }

  static Future<bool> donoFuncaoEh(String userId) async {
    final dono = await DbService.instance.lerConfiguracao(chaveFuncaoDono);
    return dono != null && dono.trim() == userId;
  }

  /// Grava a tag junto com a conta dona dela. `null` limpa a tag.
  static Future<void> salvarFuncao(String? funcao, String userId) async {
    final valor = FuncaoMembro.porId(funcao)?.id ?? '';
    await DbService.instance.salvarConfiguracao(chaveFuncao, valor);
    await DbService.instance.salvarConfiguracao(chaveFuncaoDono, userId);
  }

  static Future<bool> souAdmin() async => (await papel()) == admin;

  /// Reconfirma o papel no servidor e atualiza a cópia local.
  ///
  /// Sem internet ou antes da migration de papéis, mantém o valor conhecido.
  static Future<String> atualizarDoServidor() async {
    final usuario = Supabase.instance.client.auth.currentUser;
    if (usuario == null) return papel();

    try {
      Map<String, dynamic>? linha;
      try {
        linha = await Supabase.instance.client
            .from('membros')
            .select('papel, funcao')
            .eq('user_id', usuario.id)
            .maybeSingle();
      } on PostgrestException catch (erro) {
        // Coluna `funcao` ainda não existe: confirma só o papel.
        if (erro.code != 'PGRST204' && erro.code != '42703') rethrow;
        linha = await Supabase.instance.client
            .from('membros')
            .select('papel')
            .eq('user_id', usuario.id)
            .maybeSingle();
      }
      if (linha != null) {
        final valor = linha['papel'] == admin ? admin : operador;
        await salvarPapel(valor, usuario.id);
        if (linha.containsKey('funcao')) {
          await salvarFuncao(linha['funcao']?.toString(), usuario.id);
        }
        return valor;
      }
    } on PostgrestException catch (erro) {
      // Coluna `papel` ainda não existe: mantém a cópia local.
      if (erro.code != 'PGRST204' && erro.code != '42703') {
        LogSeguro.erro('Papel não confirmado', erro);
      }
    } catch (erro) {
      LogSeguro.erro('Papel não confirmado', erro);
    }
    return papel();
  }

  /// Lista os membros com nome de exibição (`perfis`), para a aba Usuários.
  static Future<List<MembroFabrica>> listarMembros() async {
    final cliente = Supabase.instance.client;
    List<Map<String, dynamic>> membros;
    try {
      membros = List<Map<String, dynamic>>.from(
        await cliente
            .from('membros')
            .select('user_id, papel, funcao, criado_em')
            .order('criado_em'),
      );
    } on PostgrestException catch (erro) {
      if (erro.code == 'PGRST204' || erro.code == '42703') {
        try {
          membros = List<Map<String, dynamic>>.from(
            await cliente
                .from('membros')
                .select('user_id, papel, criado_em')
                .order('criado_em'),
          );
        } on PostgrestException catch (erroPapel) {
          if (erroPapel.code == 'PGRST204' || erroPapel.code == '42703') {
            membros = List<Map<String, dynamic>>.from(
              await cliente.from('membros').select('user_id, criado_em'),
            );
          } else {
            rethrow;
          }
        }
      } else {
        rethrow;
      }
    }

    final nomes = <String, String>{};
    try {
      final perfis = await cliente.from('perfis').select('id, nome');
      for (final perfil in perfis) {
        final id = perfil['id']?.toString();
        final nome = (perfil['nome'] as String?)?.trim();
        if (id != null && nome != null && nome.isNotEmpty) nomes[id] = nome;
      }
    } catch (erro) {
      LogSeguro.erro('Nomes da equipe não carregados', erro);
    }

    final lista = membros.map((linha) {
      final id = linha['user_id']?.toString() ?? '';
      final nome = nomes[id] ?? 'Sem nome';
      return MembroFabrica(
        userId: id,
        nome: nome,
        papel: linha['papel'] == admin ? admin : operador,
        funcao: FuncaoMembro.porId(linha['funcao']?.toString())?.id,
        criadoEm: DateTime.tryParse('${linha['criado_em'] ?? ''}')?.toLocal(),
      );
    }).toList();

    lista.sort((a, b) {
      if (a.admin != b.admin) return a.admin ? -1 : 1;
      return a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
    });
    return lista;
  }

  /// Promove ou rebaixa um membro. Só o administrador consegue.
  static Future<void> alterarPapel(String userId, String novoPapel) async {
    await Supabase.instance.client.rpc(
      'definir_papel',
      params: {
        'p_user': userId,
        'p_papel': novoPapel == admin ? admin : operador,
      },
    );
  }

  /// Define a tag de função (`chefe`, `misturador`, `auxiliar`) do membro.
  ///
  /// `null` remove a tag. Só o administrador consegue; a regra vale no RPC.
  static Future<void> alterarFuncao(String userId, String? funcao) async {
    final valor = FuncaoMembro.porId(funcao)?.id;
    await Supabase.instance.client.rpc(
      'definir_funcao',
      params: {'p_user': userId, 'p_funcao': valor},
    );
  }

  /// Remove o acesso de uma conta à fábrica (não apaga os dados dela).
  static Future<void> removerMembro(String userId) async {
    await Supabase.instance.client.rpc(
      'remover_membro',
      params: {'p_user': userId},
    );
  }
}
