class DosagemImportada {
  final String numeracao;
  final double dosagemGramas;

  const DosagemImportada({
    required this.numeracao,
    required this.dosagemGramas,
  });
}

class ResultadoImportacaoConfiguracao {
  final String modeloId;
  final bool modeloCriado;
  final int numeracoesCriadas;
  final int dosagensCriadas;
  final int dosagensExistentes;
  final bool fluxoAplicado;
  final bool pressaoAplicada;

  const ResultadoImportacaoConfiguracao({
    required this.modeloId,
    required this.modeloCriado,
    required this.numeracoesCriadas,
    required this.dosagensCriadas,
    required this.dosagensExistentes,
    this.fluxoAplicado = false,
    this.pressaoAplicada = false,
  });
}
