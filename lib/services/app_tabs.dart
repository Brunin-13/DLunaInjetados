import 'package:flutter/foundation.dart';

/// Controla qual aba principal está visível na tela inicial.
///
/// As abas principais ficam montadas para a troca ser instantânea. Este aviso
/// permite que cada tela saiba se está visível ou em segundo plano.
class AppTabs {
  AppTabs._();

  static final ValueNotifier<int> indiceAtivo = ValueNotifier<int>(0);
}
