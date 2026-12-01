class Dosagem {
  final String? id;
  final String injetoraId;
  final String injetoraNome;
  final String modeloId;
  final String modeloNome;
  final double pesoGramas;
  final int? tempoCicloSegundos;
  final String? observacao;
  final DateTime criadoEm;
  final DateTime? atualizadoEm;

  Dosagem({
    this.id,
    required this.injetoraId,
    required this.injetoraNome,
    required this.modeloId,
    required this.modeloNome,
    required this.pesoGramas,
    this.tempoCicloSegundos,
    this.observacao,
    DateTime? criadoEm,
    this.atualizadoEm,
  }) : criadoEm = criadoEm ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'injetora_id': injetoraId,
      'injetora_nome': injetoraNome,
      'modelo_id': modeloId,
      'modelo_nome': modeloNome,
      'peso_gramas': pesoGramas,
      'tempo_ciclo_segundos': tempoCicloSegundos,
      'observacao': observacao,
      'criado_em': criadoEm.millisecondsSinceEpoch,
      'atualizado_em': atualizadoEm?.millisecondsSinceEpoch,
    };
  }

  factory Dosagem.fromMap(Map<String, dynamic> map) {
    return Dosagem(
      id: map['id']?.toString(),
      injetoraId: map['injetora_id'] ?? '',
      injetoraNome: map['injetora_nome'] ?? '',
      modeloId: map['modelo_id'] ?? '',
      modeloNome: map['modelo_nome'] ?? '',
      pesoGramas: (map['peso_gramas'] ?? 0).toDouble(),
      tempoCicloSegundos: map['tempo_ciclo_segundos'],
      observacao: map['observacao'],
      criadoEm: DateTime.fromMillisecondsSinceEpoch(map['criado_em'] ?? 0),
      atualizadoEm: map['atualizado_em'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['atualizado_em'])
          : null,
    );
  }

  Dosagem copyWith({
    String? id,
    String? injetoraId,
    String? injetoraNome,
    String? modeloId,
    String? modeloNome,
    double? pesoGramas,
    int? tempoCicloSegundos,
    String? observacao,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
  }) {
    return Dosagem(
      id: id ?? this.id,
      injetoraId: injetoraId ?? this.injetoraId,
      injetoraNome: injetoraNome ?? this.injetoraNome,
      modeloId: modeloId ?? this.modeloId,
      modeloNome: modeloNome ?? this.modeloNome,
      pesoGramas: pesoGramas ?? this.pesoGramas,
      tempoCicloSegundos: tempoCicloSegundos ?? this.tempoCicloSegundos,
      observacao: observacao ?? this.observacao,
      criadoEm: criadoEm ?? this.criadoEm,
      atualizadoEm: atualizadoEm ?? this.atualizadoEm,
    );
  }
}
