import 'package:supabase_flutter/supabase_flutter.dart';

/// Uma linha da trilha de ações administrativas (`log_admin`).
class AcaoAdmin {
  const AcaoAdmin({
    required this.quando,
    required this.autorId,
    required this.autorNome,
    required this.acao,
    required this.alvoId,
    required this.alvoNome,
    required this.detalhe,
  });

  final DateTime quando;
  final String autorId;
  final String autorNome;
  final String acao;
  final String alvoId;
  final String alvoNome;
  final String detalhe;

  /// Título curto e legível para a ação gravada no banco.
  String get titulo {
    switch (acao) {
      case 'papel_alterado':
        return 'Papel alterado';
      case 'membro_removido':
        return 'Membro removido';
      case 'aparelho_revogado':
        return 'Aparelho revogado';
      case 'aparelho_autorizado':
        return 'Aparelho autorizado';
      default:
        return acao.isEmpty ? 'Ação administrativa' : acao;
    }
  }
}

/// Lê a trilha de ações administrativas. Só o administrador enxerga as linhas
/// (a policy de `log_admin` usa `eh_admin()`); ninguém escreve pela API.
class LogAdminService {
  LogAdminService._();

  static final LogAdminService instance = LogAdminService._();

  Future<List<AcaoAdmin>> listar({int limite = 200}) async {
    final cliente = Supabase.instance.client;
    final linhas = await cliente
        .from('log_admin')
        .select('quando, autor, acao, alvo, detalhe')
        .order('quando', ascending: false)
        .limit(limite.clamp(1, 500));

    // Nome de quem fez e de quem recebeu a ação. A tabela guarda ids; sem
    // isso o log seria uma lista de UUIDs.
    final perfis = await cliente.from('perfis').select('id, nome');
    final nomes = <String, String>{};
    for (final perfil in perfis) {
      final id = perfil['id']?.toString() ?? '';
      final nome = (perfil['nome'] as String?)?.trim() ?? '';
      if (id.isNotEmpty) nomes[id] = nome;
    }

    String nomeDe(Object? id) {
      final chave = id?.toString() ?? '';
      if (chave.isEmpty) return '';
      return nomes[chave] ?? '';
    }

    return [
      for (final linha in linhas)
        AcaoAdmin(
          quando:
              DateTime.tryParse('${linha['quando'] ?? ''}')?.toLocal() ??
              DateTime.fromMillisecondsSinceEpoch(0),
          autorId: linha['autor']?.toString() ?? '',
          autorNome: nomeDe(linha['autor']),
          acao: linha['acao']?.toString() ?? '',
          alvoId: linha['alvo']?.toString() ?? '',
          alvoNome: nomeDe(linha['alvo']),
          detalhe: linha['detalhe']?.toString() ?? '',
        ),
    ];
  }
}
