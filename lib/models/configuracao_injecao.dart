class ConfiguracaoInjecao {
  final String id;
  final String injetoraId;
  final String modeloId;
  final double? resfriamento;
  final double? temperaturaBico;
  final double? zona1;
  final double? zona2;
  final double? zona3;
  final double? fluxo;
  final double? pressao;
  final double? dosagemGramas;
  final double? pesoGramas;
  final String? descricao;
  final DateTime criadoEm;
  final DateTime atualizadoEm;
  final DateTime? deletadoEm;

  const ConfiguracaoInjecao({
    required this.id,
    required this.injetoraId,
    required this.modeloId,
    this.resfriamento,
    this.temperaturaBico,
    this.zona1,
    this.zona2,
    this.zona3,
    this.fluxo,
    this.pressao,
    this.dosagemGramas,
    this.pesoGramas,
    this.descricao,
    required this.criadoEm,
    required this.atualizadoEm,
    this.deletadoEm,
  });

  static String idPara(String injetoraId, String modeloId) =>
      '$injetoraId:$modeloId';

  Map<String, dynamic> toMap() => {
    'id': id,
    'injetora_id': injetoraId,
    'modelo_id': modeloId,
    'resfriamento': resfriamento,
    'temperatura_bico': temperaturaBico,
    'zona_1': zona1,
    'zona_2': zona2,
    'zona_3': zona3,
    'fluxo': fluxo,
    'pressao': pressao,
    'dosagem_gramas': dosagemGramas,
    'peso_gramas': pesoGramas,
    'descricao': descricao,
    'criado_em': criadoEm.millisecondsSinceEpoch,
    'atualizado_em': atualizadoEm.millisecondsSinceEpoch,
    'deletado_em': deletadoEm?.millisecondsSinceEpoch,
  };

  factory ConfiguracaoInjecao.fromMap(Map<String, dynamic> map) {
    double? numero(String chave) => (map[chave] as num?)?.toDouble();
    int timestamp(String chave) => (map[chave] as num?)?.toInt() ?? 0;

    return ConfiguracaoInjecao(
      id: map['id'].toString(),
      injetoraId: map['injetora_id'].toString(),
      modeloId: map['modelo_id'].toString(),
      resfriamento: numero('resfriamento'),
      temperaturaBico: numero('temperatura_bico'),
      zona1: numero('zona_1'),
      zona2: numero('zona_2'),
      zona3: numero('zona_3'),
      fluxo: numero('fluxo'),
      pressao: numero('pressao'),
      dosagemGramas: numero('dosagem_gramas'),
      pesoGramas: numero('peso_gramas'),
      descricao: map['descricao'] as String?,
      criadoEm: DateTime.fromMillisecondsSinceEpoch(timestamp('criado_em')),
      atualizadoEm: DateTime.fromMillisecondsSinceEpoch(
        timestamp('atualizado_em'),
      ),
      deletadoEm: map['deletado_em'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(timestamp('deletado_em')),
    );
  }
}
