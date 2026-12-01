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

  const ResultadoImportacaoConfiguracao({
    required this.modeloId,
    required this.modeloCriado,
    required this.numeracoesCriadas,
    required this.dosagensCriadas,
    required this.dosagensExistentes,
  });
}
