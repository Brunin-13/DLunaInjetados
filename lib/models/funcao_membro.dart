import 'package:material_ui/material_ui.dart';

/// Tag de função de um membro da fábrica.
///
/// É separada do [papel] de permissão (administrador/operador): a tag diz o
/// que a pessoa faz no dia a dia e aparece no Meu Perfil e na lista de membros.
enum FuncaoMembro {
  chefe('chefe', 'Chefe', Icons.workspace_premium_outlined, Color(0xFFF9A825)),
  misturador(
    'misturador',
    'Misturador',
    Icons.science_outlined,
    Color(0xFF26A69A),
  ),
  auxiliar('auxiliar', 'Auxiliar', Icons.handyman_outlined, Color(0xFF7E57C2));

  const FuncaoMembro(this.id, this.rotulo, this.icone, this.cor);

  /// Valor gravado em `membros.funcao` no Supabase.
  final String id;

  /// Texto exibido na interface.
  final String rotulo;

  final IconData icone;
  final Color cor;

  /// Converte o valor do banco, aceitando maiúsculas e espaços.
  static FuncaoMembro? porId(String? id) {
    final chave = id?.trim().toLowerCase();
    if (chave == null || chave.isEmpty) return null;
    for (final funcao in values) {
      if (funcao.id == chave) return funcao;
    }
    return null;
  }

  static String rotuloDe(String? id) => porId(id)?.rotulo ?? 'Sem tag';
}
