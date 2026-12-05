import 'package:material_ui/material_ui.dart';

/// Escala única de espaçamento e raios do aplicativo (grid de 8 px).
///
/// Use estas constantes em telas novas para manter o mesmo ritmo visual em
/// todo o app. Valores fora da escala devem ser exceção.
class Espacos {
  Espacos._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Raios de canto padronizados.
  static const double raioSm = 12;
  static const double raioMd = 16;
  static const double raioLg = 20;
  static const double raioXl = 24;

  /// Largura máxima do conteúdo em telas grandes, para o texto não esticar
  /// demais em monitores largos.
  static const double larguraMaximaConteudo = 1240;

  /// Padding padrão de uma tela.
  static const EdgeInsets pagina = EdgeInsets.all(lg);
}
