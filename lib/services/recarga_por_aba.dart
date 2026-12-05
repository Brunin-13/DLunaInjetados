import 'package:flutter/widgets.dart';

import 'app_tabs.dart';
import 'sync_service.dart';

/// Mantém a tela atualizada sem recarregar listas que estão em segundo plano.
///
/// As abas principais ficam montadas (para trocar de tela na hora). Quando uma
/// sincronização traz mudanças, só a aba visível recarrega; as outras marcam
/// que precisam de recarga e atualizam quando o usuário voltar para elas.
mixin RecargaAoFicarVisivel<T extends StatefulWidget> on State<T> {
  /// Índice da aba principal que esta tela representa.
  int get indiceAba;

  /// Recarrega os dados da tela.
  Future<void> recarregar();

  bool _precisaRecarregar = false;

  @override
  void initState() {
    super.initState();
    SyncService.revisaoDados.addListener(_aoReceberAlteracoes);
    AppTabs.indiceAtivo.addListener(_aoMudarAba);
  }

  @override
  void dispose() {
    SyncService.revisaoDados.removeListener(_aoReceberAlteracoes);
    AppTabs.indiceAtivo.removeListener(_aoMudarAba);
    super.dispose();
  }

  void _aoReceberAlteracoes() {
    if (!mounted) return;
    if (AppTabs.indiceAtivo.value == indiceAba) {
      recarregar();
    } else {
      _precisaRecarregar = true;
    }
  }

  void _aoMudarAba() {
    if (!mounted || !_precisaRecarregar) return;
    if (AppTabs.indiceAtivo.value == indiceAba) {
      _precisaRecarregar = false;
      recarregar();
    }
  }
}
