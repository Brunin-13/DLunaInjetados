import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'db_service.dart';

/// Identidade usada para registrar votos e outras ações por pessoa.
///
/// Quando há sessão no Supabase, usa o id do usuário autenticado. Offline ou
/// sem sessão, usa um id local persistente — assim o voto continua único por
/// aparelho e não depende do nome de exibição.
class IdentidadeUsuario {
  IdentidadeUsuario._();

  static const _chaveIdLocal = 'id_usuario_local';
  static const _chaveMigracaoVotos = 'votos_migrados';
  static const _uuid = Uuid();

  static Future<String> obter() async {
    String? idNuvem;
    try {
      final id = Supabase.instance.client.auth.currentUser?.id;
      if (id != null && id.isNotEmpty) idNuvem = id;
    } catch (_) {
      // Supabase indisponível (testes/offline): segue para o id local.
    }

    final local = await _lerIdLocal(criar: idNuvem == null);
    if (idNuvem == null) return local!;

    // Votos feitos sem login ficaram no id local. Ao entrar, eles passam para
    // o id do Supabase — senão a mesma pessoa apareceria votando duas vezes.
    if (local != null && local != idNuvem && local.isNotEmpty) {
      final chaveMigracao = '${_chaveMigracaoVotos}_$idNuvem';
      final jaMigrou = await DbService.instance.lerConfiguracao(chaveMigracao);
      if (jaMigrou != '1') {
        try {
          await DbService.instance.migrarVotosDoIdLocal(local, idNuvem);
          await DbService.instance.salvarConfiguracao(chaveMigracao, '1');
        } catch (_) {
          // Sem o banco local pronto: tenta de novo na próxima chamada.
        }
      }
    }
    return idNuvem;
  }

  static Future<String?> _lerIdLocal({required bool criar}) async {
    final salvo = await DbService.instance.lerConfiguracao(_chaveIdLocal);
    if (salvo != null && salvo.isNotEmpty) return salvo;
    if (!criar) return null;
    final novo = _uuid.v4();
    await DbService.instance.salvarConfiguracao(_chaveIdLocal, novo);
    return novo;
  }
}
