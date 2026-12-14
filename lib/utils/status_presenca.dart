/// Status de presença usados na aba Usuários.
///
/// O cálculo oficial é feito no servidor (função `listar_usuarios`). Esta
/// classe repete a mesma regra no aparelho para os testes e para explicar a
/// tela sem depender da nuvem.
class StatusPresenca {
  StatusPresenca._();

  static const String disponivel = 'disponivel';
  static const String ausente = 'ausente';
  static const String naoPerturbar = 'nao_perturbar';
  static const String invisivel = 'invisivel';
  static const String offline = 'offline';

  static const List<String> escolhas = [
    disponivel,
    ausente,
    naoPerturbar,
    invisivel,
  ];

  static const Duration tempoSemUso = Duration(minutes: 10);
  static const Duration tempoSemSinal = Duration(minutes: 10);

  static String rotulo(String status) {
    switch (status) {
      case disponivel:
        return 'Disponível';
      case ausente:
        return 'Ausente';
      case naoPerturbar:
        return 'Não perturbar';
      case invisivel:
        return 'Invisível';
      default:
        return 'Offline';
    }
  }

  static String descricao(String status) {
    switch (status) {
      case disponivel:
        return 'Aparece ativo para a equipe.';
      case ausente:
        return 'Fica amarelo para avisar que você está longe agora.';
      case naoPerturbar:
        return 'Fica vermelho. A equipe evita interromper você.';
      case invisivel:
        return 'Você usa o app normalmente, mas os outros veem Offline.';
      default:
        return 'Sem sinal há mais de 10 minutos.';
    }
  }

  /// Reproduz a regra do servidor.
  static String efetivo({
    required String escolhido,
    required DateTime? ultimoSinal,
    required DateTime? ultimoUso,
    required bool souEu,
    DateTime? agora,
  }) {
    final momento = agora ?? DateTime.now();
    if (ultimoSinal == null ||
        momento.difference(ultimoSinal) > tempoSemSinal) {
      return offline;
    }
    if (escolhido == invisivel) return souEu ? invisivel : offline;
    if (escolhido == naoPerturbar) return naoPerturbar;
    if (escolhido == ausente) return ausente;
    if (ultimoUso == null || momento.difference(ultimoUso) > tempoSemUso) {
      return ausente;
    }
    return disponivel;
  }
}
