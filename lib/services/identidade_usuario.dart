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
  static const _uuid = Uuid();

  static Future<String> obter() async {
    try {
      final id = Supabase.instance.client.auth.currentUser?.id;
      if (id != null && id.isNotEmpty) return id;
    } catch (_) {
      // Supabase indisponível (testes/offline): segue para o id local.
    }

    var local = await DbService.instance.lerConfiguracao(_chaveIdLocal);
    if (local == null || local.isEmpty) {
      local = _uuid.v4();
      await DbService.instance.salvarConfiguracao(_chaveIdLocal, local);
    }
    return local;
  }
}
