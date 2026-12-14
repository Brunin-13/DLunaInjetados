import 'package:material_ui/material_ui.dart';

import '../services/db_service.dart';

/// Confere a regra "quem adicionou pode excluir" antes de abrir a confirmação.
///
/// Os outros usuários continuam podendo editar, mas não veem o diálogo de
/// exclusão. A mesma regra é reforçada dentro do [DbService] e no RLS do
/// Supabase, então esconder o botão é só a parte visível.
Future<bool> podeExcluirOuAvisar(
  BuildContext context, {
  required String tabela,
  required String id,
}) async {
  final pode = await DbService.instance.podeExcluir(tabela, id);
  if (!pode) {
    if (context.mounted) _avisar(context);
  }
  return pode;
}

/// Versão por chave composta (vínculos de injetora/modelo, aquecimento...).
Future<bool> podeExcluirPorChaveOuAvisar(
  BuildContext context, {
  required String tabela,
  required String where,
  required List<Object?> argumentos,
}) async {
  final pode = await DbService.instance.podeExcluirPorChave(
    tabela,
    where,
    argumentos,
  );
  if (!pode) {
    if (context.mounted) _avisar(context);
  }
  return pode;
}

void _avisar(BuildContext context) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text(
        'Só quem adicionou este registro pode excluí-lo. '
        'Os outros usuários podem editar os dados.',
      ),
    ),
  );
}
