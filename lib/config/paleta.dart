import 'package:material_ui/material_ui.dart';

/// Paleta única do aplicativo.
///
/// Toda cor que não vem direto do tema do MaterialApp é declarada aqui, para
/// que as mesmas cores apareçam em todas as telas. Se precisar mudar uma cor
/// do app inteiro, mude só este arquivo.
class Paleta {
  Paleta._();

  // --- Cores do tema (também usadas em main.dart) ---
  static const Color temaClaro = Color(0xFF155E75);
  static const Color temaClaroSecundaria = Color(0xFF0F8B8D);
  static const Color temaClaroTerciaria = Color(0xFFE7A83E);
  static const Color temaEscuro = Color(0xFF54C5C2);
  static const Color temaEscuroPrimaria = Color(0xFF75D4D0);
  static const Color temaEscuroSecundaria = Color(0xFF8DD9C5);
  static const Color temaEscuroTerciaria = Color(0xFFF1C36D);

  // --- Categorias de parâmetro (dosagem / fluxo / pressão) ---
  // As três categorias usadas em todo o app, em um lugar só.
  static const Color dosagem = Color(0xFFF57C00);
  static const Color fluxo = Color(0xFF2E7D32);
  static const Color pressao = Color(0xFF1F6FEB);
  static const Color tempoCiclo = Color(0xFF6A1B9A);
  static const Color peso = Color(0xFF00897B);

  // --- Status ---
  static const Color sucesso = Color(0xFF2E7D32);
  static const Color pendente = Color(0xFFF57C00);
  static const Color erro = Color(0xFFC62828);

  /// Cor da categoria de parâmetro, usada em campos, pílulas e gráficos.
  static Color corCategoria(String? categoria) {
    switch (categoria) {
      case 'dosagem':
        return dosagem;
      case 'fluxo':
        return fluxo;
      case 'pressao':
        return pressao;
      default:
        return tempoCiclo;
    }
  }

  /// Cor de status: completo (verde) ou pendente (laranja).
  static Color corStatus(bool completo) => completo ? sucesso : pendente;
}
