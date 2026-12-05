class Calcado {
  final String? id;
  final String modeloId;
  final String numeracao;
  final double? pesoGramas;
  final String? observacoes;
  final DateTime criadoEm;
  final DateTime? atualizadoEm;
  final DateTime? deletadoEm;

  Calcado({
    this.id,
    required this.modeloId,
    required this.numeracao,
    this.pesoGramas,
    this.observacoes,
    DateTime? criadoEm,
    this.atualizadoEm,
    this.deletadoEm,
  }) : criadoEm = criadoEm ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'modelo_id': modeloId,
      'numeracao': numeracao,
      'peso_gramas': pesoGramas,
      'observacoes': observacoes,
      'criado_em': criadoEm.millisecondsSinceEpoch,
      'atualizado_em': atualizadoEm?.millisecondsSinceEpoch,
      'deletado_em': deletadoEm?.millisecondsSinceEpoch,
    };
  }

  factory Calcado.fromMap(Map<String, dynamic> map) {
    return Calcado(
      id: map['id']?.toString(),
      modeloId: map['modelo_id'] ?? '',
      numeracao: map['numeracao'] ?? '',
      pesoGramas: (map['peso_gramas'] as num?)?.toDouble(),
      observacoes: map['observacoes'],
      criadoEm: DateTime.fromMillisecondsSinceEpoch(map['criado_em'] ?? 0),
      atualizadoEm: map['atualizado_em'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['atualizado_em'])
          : null,
      deletadoEm: map['deletado_em'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['deletado_em'])
          : null,
    );
  }

  Calcado copyWith({
    String? id,
    String? modeloId,
    String? numeracao,
    double? pesoGramas,
    bool limparPeso = false,
    String? observacoes,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
    DateTime? deletadoEm,
  }) {
    return Calcado(
      id: id ?? this.id,
      modeloId: modeloId ?? this.modeloId,
      numeracao: numeracao ?? this.numeracao,
      pesoGramas: limparPeso ? null : pesoGramas ?? this.pesoGramas,
      observacoes: observacoes ?? this.observacoes,
      criadoEm: criadoEm ?? this.criadoEm,
      atualizadoEm: atualizadoEm ?? this.atualizadoEm,
      deletadoEm: deletadoEm ?? this.deletadoEm,
    );
  }
}
