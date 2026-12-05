class Parametro {
  final String? id;
  final String injetoraId;
  final String calcadoId;
  final double? dosagemGramas;
  final double? fluxo;
  final double? pressao;
  final int? tempoCicloSegundos;
  final String? observacao;
  final DateTime criadoEm;
  final DateTime? atualizadoEm;
  final DateTime? deletadoEm;

  Parametro({
    this.id,
    required this.injetoraId,
    required this.calcadoId,
    this.dosagemGramas,
    this.fluxo,
    this.pressao,
    this.tempoCicloSegundos,
    this.observacao,
    DateTime? criadoEm,
    this.atualizadoEm,
    this.deletadoEm,
  }) : criadoEm = criadoEm ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'injetora_id': injetoraId,
      'calcado_id': calcadoId,
      'dosagem_gramas': dosagemGramas,
      'fluxo': fluxo,
      'pressao': pressao,
      'tempo_ciclo_segundos': tempoCicloSegundos,
      'observacao': observacao,
      'criado_em': criadoEm.millisecondsSinceEpoch,
      'atualizado_em': atualizadoEm?.millisecondsSinceEpoch,
      'deletado_em': deletadoEm?.millisecondsSinceEpoch,
    };
  }

  factory Parametro.fromMap(Map<String, dynamic> map) {
    return Parametro(
      id: map['id']?.toString(),
      injetoraId: map['injetora_id'] ?? '',
      calcadoId: map['calcado_id'] ?? '',
      dosagemGramas: (map['dosagem_gramas'] ?? 0).toDouble(),
      fluxo: map['fluxo'] != null ? (map['fluxo'] as num).toDouble() : null,
      pressao: map['pressao'] != null
          ? (map['pressao'] as num).toDouble()
          : null,
      tempoCicloSegundos: map['tempo_ciclo_segundos'],
      observacao: map['observacao'],
      criadoEm: DateTime.fromMillisecondsSinceEpoch(map['criado_em'] ?? 0),
      atualizadoEm: map['atualizado_em'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['atualizado_em'])
          : null,
      deletadoEm: map['deletado_em'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['deletado_em'])
          : null,
    );
  }

  Parametro copyWith({
    String? id,
    String? injetoraId,
    String? calcadoId,
    double? dosagemGramas,
    double? fluxo,
    double? pressao,
    int? tempoCicloSegundos,
    String? observacao,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
    DateTime? deletadoEm,
  }) {
    return Parametro(
      id: id ?? this.id,
      injetoraId: injetoraId ?? this.injetoraId,
      calcadoId: calcadoId ?? this.calcadoId,
      dosagemGramas: dosagemGramas ?? this.dosagemGramas,
      fluxo: fluxo ?? this.fluxo,
      pressao: pressao ?? this.pressao,
      tempoCicloSegundos: tempoCicloSegundos ?? this.tempoCicloSegundos,
      observacao: observacao ?? this.observacao,
      criadoEm: criadoEm ?? this.criadoEm,
      atualizadoEm: atualizadoEm ?? this.atualizadoEm,
      deletadoEm: deletadoEm ?? this.deletadoEm,
    );
  }
}
