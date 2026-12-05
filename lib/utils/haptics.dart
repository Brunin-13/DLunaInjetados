import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Vibração leve em ações importantes (salvar, excluir, confirmar).
///
/// Em desktop e web não existe vibração real; nesses casos a chamada é
/// ignorada para não gerar ruído. Em celular usa o retorno tátil nativo.
class Haptico {
  Haptico._();

  static bool get _suportado =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Toque curto: seleção de item, abertura de aba, alternância de filtro.
  static Future<void> selecao() async {
    if (!_suportado) return;
    try {
      await HapticFeedback.selectionClick();
    } catch (_) {
      // Plataforma sem suporte: segue sem vibração.
    }
  }

  /// Impacto leve: botão de salvar, confirmar uma ação simples.
  static Future<void> leve() async {
    if (!_suportado) return;
    try {
      await HapticFeedback.lightImpact();
    } catch (_) {}
  }

  /// Impacto médio: excluir, erro de validação, ação destrutiva.
  static Future<void> medio() async {
    if (!_suportado) return;
    try {
      await HapticFeedback.mediumImpact();
    } catch (_) {}
  }
}
